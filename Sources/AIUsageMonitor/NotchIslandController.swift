import AppKit
import SwiftUI
import AIUsageCore

private final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class TrackingHostingView<Content: View>: NSHostingView<Content> {
    var onHoverChanged: ((Bool) -> Void)?
    var trackingInsets: NSEdgeInsets = NSEdgeInsetsZero {
        didSet {
            if abs(oldValue.left - trackingInsets.left) > 0.5 ||
                abs(oldValue.right - trackingInsets.right) > 0.5 ||
                abs(oldValue.top - trackingInsets.top) > 0.5 ||
                abs(oldValue.bottom - trackingInsets.bottom) > 0.5 {
                updateTrackingAreas()
            }
        }
    }
    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let targetRect = NSRect(
            x: bounds.minX + trackingInsets.left,
            y: bounds.minY + trackingInsets.bottom,
            width: max(1, bounds.width - trackingInsets.left - trackingInsets.right),
            height: max(1, bounds.height - trackingInsets.top - trackingInsets.bottom)
        )
        let area = NSTrackingArea(
            rect: targetRect,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        self.trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHoverChanged?(false)
    }
}

@MainActor
final class SettingsWindowController {
    private let vm: UsageViewModel
    private var window: NSWindow?

    init(vm: UsageViewModel) {
        self.vm = vm
    }

    func show() {
        if window == nil {
            let hosting = NSHostingView(rootView: SettingsView(vm: vm))
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 460, height: 520),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            win.title = "AI Usage Monitor Settings"
            win.isReleasedWhenClosed = false
            win.contentView = hosting
            win.center()
            self.window = win
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

@MainActor
final class NotchIslandController: ObservableObject {
    @Published private(set) var isExpanded: Bool = false
    @Published private(set) var isHovered: Bool = false
    @Published private(set) var isNotchActive: Bool = false
    @Published private(set) var effectivePlacement: NotchPlacement = .full
    @Published private(set) var notchWidth: CGFloat = 220
    @Published private(set) var notchHeight: CGFloat = 38

    private let vm: UsageViewModel
    private let myBundleId: String
    private let peerBundleId = "dev.abrar.docker-monitor"
    private static let didExpandNotification = Notification.Name("dev.abrar.notchIsland.didExpand")

    private var started: Bool = false
    private var panel: NotchPanel?
    private var hostingView: TrackingHostingView<AnyView>?
    private var currentGeometry: NotchGeometry?
    private var leftWingWidth: CGFloat = 68
    private var rightWingWidth: CGFloat = 84
    private var expandedContentHeight: CGFloat = 460
    private var collapseWorkItem: DispatchWorkItem?
    private var hoverExpandWorkItem: DispatchWorkItem?

    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var observers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObserver: NSObjectProtocol?

    private let collapsedLevel = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
    private let expandedLevel = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)

    init(vm: UsageViewModel) {
        self.vm = vm
        self.myBundleId = Bundle.main.bundleIdentifier ?? "dev.abrar.ai-usage-monitor"
        DispatchQueue.main.async { [weak self] in
            self?.start()
        }
    }

    deinit {
        for token in observers {
            NotificationCenter.default.removeObserver(token)
        }
        for token in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(token)
        }
        if let distributedObserver {
            DistributedNotificationCenter.default().removeObserver(distributedObserver)
        }
    }

    private func start() {
        guard !started else { return }
        started = true
        setupObservers()
        refreshDisplayAndPlacement()
    }

    func toggle() {
        if isExpanded {
            collapse()
        } else {
            expand()
        }
    }

    func expand() {
        guard vm.showDynamicIsland, let geometry = currentGeometry else { return }
        hoverExpandWorkItem?.cancel()
        hoverExpandWorkItem = nil
        isHovered = false
        NSCursor.arrow.set()

        let target = NotchLayoutCalculator.expandedFrame(
            geometry: geometry,
            contentWidth: NotchIslandView.expandedContentWidth,
            contentHeight: expandedContentHeight,
            shadowMargin: NotchIslandView.shadowMargin
        )
        ensurePanel(initialFrame: target)
        guard let panel else { return }

        collapseWorkItem?.cancel()
        collapseWorkItem = nil

        hostingView?.trackingInsets = NSEdgeInsetsZero
        panel.level = expandedLevel
        panel.setFrame(target, display: true)
        panel.orderFrontRegardless()

        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
            isExpanded = true
        }
        vm.onIslandExpandedChanged(true)
        installDismissMonitors()

        DistributedNotificationCenter.default().postNotificationName(
            Self.didExpandNotification,
            object: myBundleId,
            userInfo: nil,
            deliverImmediately: true
        )
    }

    func collapse() {
        removeDismissMonitors()
        hoverExpandWorkItem?.cancel()
        hoverExpandWorkItem = nil
        guard isExpanded else { return }

        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
            isExpanded = false
        }
        vm.onIslandExpandedChanged(false)

        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.isExpanded, let panel = self.panel else { return }
            panel.level = self.collapsedLevel
            self.updateTrackingInsets()
            self.updatePanelFrameIfNeeded()
        }
        collapseWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26, execute: work)
    }

    private func handleHoverChanged(_ hovering: Bool) {
        guard !isExpanded else { return }

        hoverExpandWorkItem?.cancel()
        hoverExpandWorkItem = nil

        withAnimation(.spring(response: 0.30, dampingFraction: 0.68)) {
            isHovered = hovering
        }

        if hovering {
            NSCursor.pointingHand.set()
            if vm.expandIslandOnHover {
                let expandWork = DispatchWorkItem { [weak self] in
                    guard let self, self.isHovered, !self.isExpanded else { return }
                    self.expand()
                }
                hoverExpandWorkItem = expandWork
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: expandWork)
            }
        } else {
            NSCursor.arrow.set()
        }
    }

    private func setupObservers() {
        let screenObs = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.async { [weak self] in
                self?.refreshDisplayAndPlacement()
            }
        }
        observers.append(screenObs)

        let launchObs = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.async { [weak self] in
                self?.refreshDisplayAndPlacement()
            }
        }
        workspaceObservers.append(launchObs)

        let termObs = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.async { [weak self] in
                self?.refreshDisplayAndPlacement()
            }
        }
        workspaceObservers.append(termObs)

        let defaultsObs = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.async { [weak self] in
                self?.refreshDisplayAndPlacement()
            }
        }
        observers.append(defaultsObs)

        distributedObserver = DistributedNotificationCenter.default().addObserver(
            forName: Self.didExpandNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let sender = note.object as? String
            DispatchQueue.main.async { [weak self] in
                guard let self, sender != self.myBundleId, self.isExpanded else { return }
                self.collapse()
            }
        }
    }

    private func detectBuiltInNotchGeometry() -> NotchGeometry? {
        for screen in NSScreen.screens {
            let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) ?? 0
            guard CGDisplayIsBuiltin(id) != 0, screen.safeAreaInsets.top > 0 else { continue }

            let notchH = screen.safeAreaInsets.top
            let notchW: CGFloat
            let notchMinX: CGFloat

            if let left = screen.auxiliaryTopLeftArea,
               let right = screen.auxiliaryTopRightArea,
               right.minX > left.maxX {
                notchMinX = left.maxX
                notchW = right.minX - left.maxX
            } else {
                notchW = 210
                notchMinX = round(screen.frame.midX - notchW / 2)
            }

            let notchRect = CGRect(
                x: notchMinX,
                y: screen.frame.maxY - notchH,
                width: notchW,
                height: notchH
            )
            return NotchGeometry(screenFrame: screen.frame, notchRect: notchRect)
        }
        return nil
    }

    private func isPeerRunning() -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == peerBundleId }
    }

    private func refreshDisplayAndPlacement() {
        guard vm.showDynamicIsland, let geometry = detectBuiltInNotchGeometry() else {
            currentGeometry = nil
            if isNotchActive { isNotchActive = false }
            if isHovered { isHovered = false }
            if isExpanded { collapse() }
            panel?.orderOut(nil)
            return
        }

        currentGeometry = geometry
        if !isNotchActive { isNotchActive = true }
        notchWidth = geometry.notchRect.width
        notchHeight = geometry.notchRect.height

        let resolved = NotchLayoutCalculator.resolveEffectivePlacement(
            preference: vm.notchPlacement,
            peerRunning: isPeerRunning(),
            defaultPairedSide: .left
        )
        if effectivePlacement != resolved {
            effectivePlacement = resolved
        }

        let initial = targetFrame(for: geometry)
        ensurePanel(initialFrame: initial)
        updateTrackingInsets()
        updatePanelFrameIfNeeded()
        panel?.orderFrontRegardless()
    }

    private func updateTrackingInsets() {
        guard let hostingView else { return }
        if isExpanded {
            hostingView.trackingInsets = NSEdgeInsetsZero
            return
        }
        let m = NotchIslandView.scaleMargin
        switch effectivePlacement {
        case .left:
            hostingView.trackingInsets = NSEdgeInsets(top: 0, left: m, bottom: m, right: 0)
        case .right:
            hostingView.trackingInsets = NSEdgeInsets(top: 0, left: 0, bottom: m, right: m)
        case .full, .auto, .wrap:
            hostingView.trackingInsets = NSEdgeInsets(top: 0, left: m, bottom: m, right: m)
        }
    }

    private func targetFrame(for geometry: NotchGeometry) -> CGRect {
        if isExpanded {
            return NotchLayoutCalculator.expandedFrame(
                geometry: geometry,
                contentWidth: NotchIslandView.expandedContentWidth,
                contentHeight: expandedContentHeight,
                shadowMargin: NotchIslandView.shadowMargin
            )
        }
        return NotchLayoutCalculator.collapsedFrame(
            geometry: geometry,
            placement: effectivePlacement,
            leftWidth: leftWingWidth,
            rightWidth: rightWingWidth,
            concaveShoulder: NotchIslandView.concaveShoulder,
            seamOverlap: NotchIslandView.seamOverlap,
            chinHeight: NotchIslandView.chinHeight,
            topOverlap: NotchIslandView.topOverlap,
            scaleMargin: NotchIslandView.scaleMargin
        )
    }

    private func ensurePanel(initialFrame: CGRect) {
        if panel != nil { return }

        let p = NotchPanel(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.appearance = nil
        p.isFloatingPanel = true
        p.becomesKeyOnlyIfNeeded = true
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = collapsedLevel
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]

        let rootView = NotchIslandView(vm: vm, controller: self)
            .onPreferenceChange(LeftWingWidthKey.self) { [weak self] width in
                guard width > 1 else { return }
                DispatchQueue.main.async { [weak self] in
                    guard let self, abs(self.leftWingWidth - width) > 1 else { return }
                    self.leftWingWidth = width
                    self.updatePanelFrameIfNeeded()
                }
            }
            .onPreferenceChange(RightWingWidthKey.self) { [weak self] width in
                guard width > 1 else { return }
                DispatchQueue.main.async { [weak self] in
                    guard let self, abs(self.rightWingWidth - width) > 1 else { return }
                    self.rightWingWidth = width
                    self.updatePanelFrameIfNeeded()
                }
            }
            .onPreferenceChange(ExpandedContentHeightKey.self) { [weak self] height in
                guard height > 10 else { return }
                DispatchQueue.main.async { [weak self] in
                    guard let self, abs(self.expandedContentHeight - height) > 1 else { return }
                    self.expandedContentHeight = height
                    self.updatePanelFrameIfNeeded()
                }
            }

        let host = TrackingHostingView(rootView: AnyView(rootView))
        host.sizingOptions = []
        host.translatesAutoresizingMaskIntoConstraints = true
        host.onHoverChanged = { [weak self] hovering in
            DispatchQueue.main.async { [weak self] in
                self?.handleHoverChanged(hovering)
            }
        }
        p.contentView = host
        self.panel = p
        self.hostingView = host
    }

    private func updatePanelFrameIfNeeded() {
        guard let panel, let geometry = currentGeometry else { return }

        let target = targetFrame(for: geometry)
        let cur = panel.frame
        if abs(cur.origin.x - target.origin.x) > 1 ||
            abs(cur.origin.y - target.origin.y) > 1 ||
            abs(cur.width - target.width) > 1 ||
            abs(cur.height - target.height) > 1 {
            panel.setFrame(target, display: true)
        }
    }

    private func installDismissMonitors() {
        removeDismissMonitors()

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isExpanded else { return }
                if let panel = self.panel, !panel.frame.contains(NSEvent.mouseLocation) {
                    self.collapse()
                }
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isExpanded else { return }
                if let panel = self.panel, event.window !== panel {
                    self.collapse()
                }
            }
            return event
        }

        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                DispatchQueue.main.async { [weak self] in
                    self?.collapse()
                }
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                DispatchQueue.main.async { [weak self] in
                    self?.collapse()
                }
                return nil
            }
            return event
        }
    }

    private func removeDismissMonitors() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }
}
