import SwiftUI
import AppKit
import AIUsageCore

struct NotchIslandShape: Shape {
    var tl: CGFloat
    var tr: CGFloat
    var bl: CGFloat
    var br: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(tl, tr), AnimatablePair(bl, br)) }
        set {
            tl = newValue.first.first
            tr = newValue.first.second
            bl = newValue.second.first
            br = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let maxR = min(w / 2, h / 2)
        let ctl = min(tl, maxR)
        let ctr = min(tr, maxR)
        let cbl = min(bl, maxR)
        let cbr = min(br, maxR)

        var path = Path()
        path.move(to: CGPoint(x: 0, y: 0))
        if ctl > 0 {
            path.addQuadCurve(to: CGPoint(x: ctl, y: ctl), control: CGPoint(x: ctl, y: 0))
        }
        path.addLine(to: CGPoint(x: ctl, y: h - cbl))
        if cbl > 0 {
            path.addQuadCurve(to: CGPoint(x: ctl + cbl, y: h), control: CGPoint(x: ctl, y: h))
        }
        path.addLine(to: CGPoint(x: w - ctr - cbr, y: h))
        if cbr > 0 {
            path.addQuadCurve(to: CGPoint(x: w - ctr, y: h - cbr), control: CGPoint(x: w - ctr, y: h))
        }
        path.addLine(to: CGPoint(x: w - ctr, y: ctr))
        if ctr > 0 {
            path.addQuadCurve(to: CGPoint(x: w, y: 0), control: CGPoint(x: w - ctr, y: 0))
        }
        path.closeSubpath()
        return path
    }
}

struct LeftWingWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct RightWingWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct ExpandedContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct NotchIslandView: View {
    @ObservedObject var vm: UsageViewModel
    @ObservedObject var controller: NotchIslandController
    @Environment(\.colorScheme) private var colorScheme
    @State private var isPressed: Bool = false

    static let expandedContentWidth: CGFloat = 400
    static let shadowMargin: CGFloat = 16


    var body: some View {
        ZStack(alignment: .top) {
            if controller.isExpanded {
                expandedView
                    .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
            } else {
                collapsedView
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func islandShape(_ placement: NotchPlacement) -> NotchIslandShape {
        switch placement {
        case .left: return NotchIslandShape(tl: 0, tr: 0, bl: 11, br: 0)
        case .right: return NotchIslandShape(tl: 0, tr: 0, bl: 0, br: 11)
        case .full, .auto: return NotchIslandShape(tl: 0, tr: 0, bl: 11, br: 11)
        }
    }

    /// Shared chrome: exactly notch-height black pill; the whole panel (notch + spill) is one hit area.
    private func island<Content: View>(_ content: Content, hovered: Bool) -> some View {
        let shape = islandShape(controller.effectivePlacement)
        return content
            .frame(maxWidth: .infinity)
            .frame(height: max(28, controller.notchHeight))
            .background(
                ZStack {
                    shape.fill(Color.black)
                    shape.fill(Color.white.opacity(hovered ? 0.10 : 0))
                }
            )
            .overlay(shape.stroke(Color.white.opacity(hovered ? 0.22 : 0.08), lineWidth: 0.5))
            .clipShape(shape)
            .preferredColorScheme(.dark)
            .animation(.spring(response: 0.30, dampingFraction: 0.68), value: hovered)
            .animation(.easeOut(duration: 0.12), value: isPressed)
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !isPressed { isPressed = true }
                    }
                    .onEnded { _ in
                        isPressed = false
                        controller.toggle()
                    }
            )
    }

    @ViewBuilder
    private var collapsedView: some View {
        let placement = controller.effectivePlacement
        let hovered = controller.isHovered
        let notchW = max(140, controller.notchWidth)
        let leftHalf = floor(notchW / 2)
        let rightHalf = notchW - leftHalf
        let contentScale: CGFloat = isPressed ? 0.96 : (hovered ? 1.06 : 1.0)

        island(
            HStack(spacing: 0) {
                switch placement {
                case .left:
                    wing(halfNotchContent, key: LeftWingWidthKey.self, scale: contentScale)
                    Spacer().frame(width: leftHalf)
                case .right:
                    Spacer().frame(width: rightHalf)
                    wing(halfNotchContent, key: RightWingWidthKey.self, scale: contentScale)
                case .full, .auto:
                    wing(wrapLeftWing, key: LeftWingWidthKey.self, scale: contentScale)
                    Spacer().frame(width: notchW)
                    wing(wrapRightWing, key: RightWingWidthKey.self, scale: contentScale)
                }
            },
            hovered: hovered
        )
    }

    private func wing<C: View, K: PreferenceKey>(_ content: C, key: K.Type, scale: CGFloat = 1) -> some View where K.Value == CGFloat {
        content
            .fixedSize()
            .background(widthReader(key: key))
            .scaleEffect(scale)
            .frame(minWidth: 44, maxWidth: .infinity)
    }

    private var halfNotchContent: some View {
        HStack(spacing: 10) {
            if vm.showClaude { claudeCompactBadge }
            if vm.showAgy { agyCompactBadge }
            if vm.showAgents && !vm.agents.isEmpty { agentsDotBadge }
            if !vm.showClaude && !vm.showAgy && (!vm.showAgents || vm.agents.isEmpty) {
                Image(nsImage: RingRenderer.menuBarStatusIcon(severity: vm.overallSeverity, hasBusyAgents: false, size: 13))
            }
        }
        .padding(.horizontal, 8)
    }

    @ViewBuilder
    private var wrapLeftWing: some View {
        HStack(spacing: 5) {
            if vm.showClaude {
                claudeCompactBadge
            } else {
                Image(nsImage: RingRenderer.menuBarStatusIcon(severity: vm.overallSeverity, hasBusyAgents: false, size: 14))
            }
        }
        .padding(.horizontal, 8)
    }

    @ViewBuilder
    private var wrapRightWing: some View {
        HStack(spacing: 5) {
            if vm.showAgy {
                agyCompactBadge
            }
            if vm.showAgents && !vm.agents.isEmpty {
                agentsDotBadge
            }
            if !vm.showAgy && (!vm.showAgents || vm.agents.isEmpty) {
                Text("AI")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
    }

    private func windowChip(tag: String, percent: Int, severity: Severity) -> some View {
        HStack(spacing: 3) {
            Text(tag)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
            Image(nsImage: RingRenderer.ringImage(percent: percent, severity: severity, size: 11))
            Text("\(percent)%")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(.white.opacity(0.92))
                .monospacedDigit()
        }
    }

    /// Claude: 5h + weekly.
    @ViewBuilder
    private var claudeCompactBadge: some View {
        let windows = selectClaudePanelWindows(vm.claudeData, mode: .both)
            .filter { $0.role == "session" || $0.role == "weekly" }
        HStack(spacing: 6) {
            Image(nsImage: RingRenderer.claudeIcon(size: 14))
            if !windows.isEmpty {
                ForEach(windows) { win in
                    windowChip(
                        tag: win.tag,
                        percent: shownPercent(remainingPct: win.remainingPct, usedPct: win.usedPct, mode: vm.displayMode),
                        severity: win.severity
                    )
                }
            } else {
                Image(nsImage: RingRenderer.ringImage(percent: 0, severity: vm.claudeError != nil ? .crit : .muted, size: 11))
                Text(vm.claudeLoading ? "…" : (vm.claudeError != nil ? "!" : "—"))
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.78))
            }
        }
    }

    /// AGY: 5h + weekly for the Gemini models only (falls back to the first group if none is named Gemini).
    @ViewBuilder
    private var agyCompactBadge: some View {
        let all = selectAgyPanelBuckets(vm.agyData, mode: .both)
        let gemini = all.filter { $0.groupName.localizedCaseInsensitiveContains("gemini") }
        let items = (gemini.isEmpty ? Array(all.prefix(while: { $0.groupName == all.first?.groupName })) : gemini)
            .sorted { ($0.bucket.window == "5h" ? 0 : 1) < ($1.bucket.window == "5h" ? 0 : 1) }
        HStack(spacing: 6) {
            Image(nsImage: RingRenderer.agyIcon(size: 14))
            if !items.isEmpty {
                ForEach(items) { item in
                    windowChip(
                        tag: item.bucket.tag,
                        percent: shownPercent(remainingPct: item.bucket.remainingPct, usedPct: item.bucket.usedPct, mode: vm.displayMode),
                        severity: item.bucket.severity
                    )
                }
            } else {
                Image(nsImage: RingRenderer.ringImage(percent: 0, severity: vm.agyError != nil ? .crit : .muted, size: 11))
                Text(vm.agyLoading ? "…" : (vm.agyError != nil ? "!" : "—"))
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.78))
            }
        }
    }

    private var agentsDotBadge: some View {
        let anyBusy = vm.agents.contains { $0.isBusy }
        let dotColor = anyBusy
            ? NSColor(red: 0.204, green: 0.827, blue: 0.600, alpha: 1.0)
            : NSColor(red: 0.376, green: 0.647, blue: 0.980, alpha: 1.0)
        return HStack(spacing: 3) {
            Image(nsImage: RingRenderer.dotImage(color: dotColor, size: 6))
            Text("\(vm.agents.count)")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(.white.opacity(0.88))
                .monospacedDigit()
        }
    }

    private var expandedView: some View {
        let shape = NotchIslandShape(tl: 10, tr: 10, bl: 28, br: 28)
        let notchH = max(28, controller.notchHeight)

        // Always dark: it grows out of the black hardware notch, so no grey seam.
        let rimGradient = LinearGradient(
            colors: [Color.white.opacity(0.30), Color.white.opacity(0.05), Color.white.opacity(0.14)],
            startPoint: .top,
            endPoint: .bottom
        )

        return VStack(spacing: 0) {
            Color.clear
                .frame(height: notchH)

            PopoverView(vm: vm, embeddedInIsland: true) {
                controller.collapse()
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 8)
            .background(
                GeometryReader { geo in
                    Color.clear.preference(key: ExpandedContentHeightKey.self, value: geo.size.height)
                }
            )
        }
        .frame(width: Self.expandedContentWidth)
        .background(
            ZStack(alignment: .top) {
                GlassBlurView(material: .hudWindow, blendingMode: .behindWindow)
                Color.black.opacity(0.78)
                LinearGradient(
                    colors: [Color.white.opacity(0.09), .clear],
                    startPoint: .topLeading,
                    endPoint: UnitPoint(x: 0.7, y: 0.45)
                )
                VStack(spacing: 0) {
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0.0),
                            .init(color: .black, location: 0.6),
                            .init(color: .black.opacity(0.0), location: 1.0),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: notchH + 16)
                    Spacer(minLength: 0)
                }
            }
        )
        .overlay(shape.stroke(rimGradient, lineWidth: 0.9))
        .clipShape(shape)
        .shadow(color: Color.black.opacity(0.55), radius: 22, x: 0, y: 10)
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, Self.shadowMargin)
        .padding(.bottom, Self.shadowMargin)
    }

    private func widthReader<K: PreferenceKey>(key: K.Type) -> some View where K.Value == CGFloat {
        GeometryReader { geo in
            Color.clear.preference(key: key, value: geo.size.width)
        }
    }
}
