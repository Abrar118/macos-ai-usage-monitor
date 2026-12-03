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

    static let concaveShoulder: CGFloat = 8
    static let seamOverlap: CGFloat = 14
    static let chinHeight: CGFloat = 24
    static let topOverlap: CGFloat = 8
    static let scaleMargin: CGFloat = 6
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

    @ViewBuilder
    private var collapsedView: some View {
        let placement = controller.effectivePlacement
        let hovered = controller.isHovered
        let notchW = max(140, controller.notchWidth)
        let leftHalf = floor(notchW / 2)
        let rightHalf = notchW - leftHalf
        let chinH = Self.topOverlap + Self.chinHeight
        let washOpacity = hovered ? 0.08 : 0.0
        let hairlineOpacity = hovered ? 0.22 : 0.08

        let scaleFactor: CGFloat = {
            if isPressed { return 0.97 }
            if hovered { return (placement == .left || placement == .right) ? 1.045 : 1.035 }
            return 1.0
        }()

        let scaleAnchor: UnitPoint = {
            switch placement {
            case .left: return .topTrailing
            case .right: return .topLeading
            case .full, .auto, .wrap: return .top
            }
        }()

        Group {
            switch placement {
            case .left:
                let shape = NotchIslandShape(tl: 0, tr: 0, bl: 11, br: 0)
                ZStack(alignment: .bottom) {
                    shape.fill(Color.black)
                    shape.fill(Color.white.opacity(washOpacity))
                    halfNotchContent
                        .padding(.top, Self.topOverlap)
                        .frame(width: leftHalf, height: chinH)
                }
                .frame(width: leftHalf, height: chinH)
                .overlay(shape.stroke(Color.white.opacity(hairlineOpacity), lineWidth: 0.5))
                .overlay(alignment: .trailing) {
                    Rectangle()
                        .fill(Color.white.opacity(0.14))
                        .frame(width: 0.5, height: max(10, Self.chinHeight - 4))
                        .padding(.top, Self.topOverlap)
                }
                .clipShape(shape)
                .scaleEffect(scaleFactor, anchor: scaleAnchor)
                .padding(.leading, Self.scaleMargin)
                .padding(.bottom, Self.scaleMargin)

            case .right:
                let shape = NotchIslandShape(tl: 0, tr: 0, bl: 0, br: 11)
                ZStack(alignment: .bottom) {
                    shape.fill(Color.black)
                    shape.fill(Color.white.opacity(washOpacity))
                    halfNotchContent
                        .padding(.top, Self.topOverlap)
                        .frame(width: rightHalf, height: chinH)
                }
                .frame(width: rightHalf, height: chinH)
                .overlay(shape.stroke(Color.white.opacity(hairlineOpacity), lineWidth: 0.5))
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(Color.white.opacity(0.14))
                        .frame(width: 0.5, height: max(10, Self.chinHeight - 4))
                        .padding(.top, Self.topOverlap)
                }
                .clipShape(shape)
                .scaleEffect(scaleFactor, anchor: scaleAnchor)
                .padding(.trailing, Self.scaleMargin)
                .padding(.bottom, Self.scaleMargin)

            case .full, .auto:
                let shape = NotchIslandShape(tl: 0, tr: 0, bl: 12, br: 12)
                ZStack(alignment: .bottom) {
                    shape.fill(Color.black)
                    shape.fill(Color.white.opacity(washOpacity))
                    fullNotchContent
                        .padding(.top, Self.topOverlap)
                        .frame(width: notchW, height: chinH)
                }
                .frame(width: notchW, height: chinH)
                .overlay(shape.stroke(Color.white.opacity(hairlineOpacity), lineWidth: 0.5))
                .clipShape(shape)
                .scaleEffect(scaleFactor, anchor: scaleAnchor)
                .padding(.horizontal, Self.scaleMargin)
                .padding(.bottom, Self.scaleMargin)

            case .wrap:
                let h = max(28, controller.notchHeight)
                let shape = NotchIslandShape(tl: Self.concaveShoulder, tr: Self.concaveShoulder, bl: 11, br: 11)
                HStack(spacing: 0) {
                    Spacer().frame(width: Self.concaveShoulder)
                    wrapLeftWing
                        .frame(minWidth: 44)
                        .background(widthReader(key: LeftWingWidthKey.self))
                    Spacer().frame(width: notchW)
                    wrapRightWing
                        .frame(minWidth: 44)
                        .background(widthReader(key: RightWingWidthKey.self))
                    Spacer().frame(width: Self.concaveShoulder)
                }
                .frame(height: h)
                .background(
                    ZStack {
                        shape.fill(Color.black)
                        shape.fill(Color.white.opacity(washOpacity))
                    }
                )
                .overlay(shape.stroke(Color.white.opacity(hairlineOpacity), lineWidth: 0.5))
                .clipShape(shape)
                .scaleEffect(scaleFactor, anchor: scaleAnchor)
                .padding(.horizontal, Self.scaleMargin)
                .padding(.bottom, Self.scaleMargin)
            }
        }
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

    private var halfNotchContent: some View {
        HStack(spacing: 6) {
            if vm.showClaude {
                let win = selectClaudePanelWindows(vm.claudeData, mode: vm.claudePanelWindow).first
                HStack(spacing: 2.5) {
                    Image(nsImage: RingRenderer.claudeIcon(size: 10))
                    if let win {
                        let val = shownPercent(remainingPct: win.remainingPct, usedPct: win.usedPct, mode: vm.displayMode)
                        Text("\(val)%")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Theme.color(for: win.severity, in: .dark))
                            .monospacedDigit()
                    } else {
                        Text(vm.claudeLoading ? "…" : (vm.claudeError != nil ? "!" : "—"))
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(vm.claudeError != nil ? Theme.critColor : .white.opacity(0.72))
                    }
                }
            }

            if vm.showAgy {
                let bucket = selectAgyPanelBuckets(vm.agyData, mode: vm.agyPanelWindow).first?.bucket
                HStack(spacing: 2.5) {
                    Image(nsImage: RingRenderer.agyIcon(size: 10))
                    if let bucket {
                        let val = shownPercent(remainingPct: bucket.remainingPct, usedPct: bucket.usedPct, mode: vm.displayMode)
                        Text("\(val)%")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Theme.color(for: bucket.severity, in: .dark))
                            .monospacedDigit()
                    } else {
                        Text(vm.agyLoading ? "…" : (vm.agyError != nil ? "!" : "—"))
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(vm.agyError != nil ? Theme.critColor : .white.opacity(0.72))
                    }
                }
            }

            if vm.showAgents && !vm.agents.isEmpty {
                let anyBusy = vm.agents.contains { $0.isBusy }
                Circle()
                    .fill(anyBusy ? Theme.okColor : Theme.agyAccent)
                    .frame(width: 5, height: 5)
            }

            if !vm.showClaude && !vm.showAgy && (!vm.showAgents || vm.agents.isEmpty) {
                Image(nsImage: RingRenderer.menuBarStatusIcon(severity: vm.overallSeverity, hasBusyAgents: false, size: 13))
            }
        }
        .padding(.horizontal, 5)
    }

    private var fullNotchContent: some View {
        HStack(spacing: 8) {
            if vm.showClaude {
                claudeCompactBadge
            }
            if vm.showAgy {
                agyCompactBadge
            }
            if vm.showAgents && !vm.agents.isEmpty {
                agentsDotBadge
            }
            if !vm.showClaude && !vm.showAgy && (!vm.showAgents || vm.agents.isEmpty) {
                Image(nsImage: RingRenderer.menuBarStatusIcon(severity: vm.overallSeverity, hasBusyAgents: false, size: 14))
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

    @ViewBuilder
    private var claudeCompactBadge: some View {
        let windows = selectClaudePanelWindows(vm.claudeData, mode: vm.claudePanelWindow)
        let primary = windows.first
        HStack(spacing: 3) {
            Image(nsImage: RingRenderer.claudeIcon(size: 11))
            if let win = primary {
                let val = shownPercent(remainingPct: win.remainingPct, usedPct: win.usedPct, mode: vm.displayMode)
                Image(nsImage: RingRenderer.ringImage(percent: val, severity: win.severity, size: 11))
                Text("\(val)%")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.92))
                    .monospacedDigit()
            } else {
                Image(nsImage: RingRenderer.ringImage(percent: 0, severity: vm.claudeError != nil ? .crit : .muted, size: 11))
                Text(vm.claudeLoading ? "…" : (vm.claudeError != nil ? "!" : "—"))
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.78))
            }
        }
    }

    @ViewBuilder
    private var agyCompactBadge: some View {
        let buckets = selectAgyPanelBuckets(vm.agyData, mode: vm.agyPanelWindow)
        let primary = buckets.first?.bucket
        HStack(spacing: 3) {
            Image(nsImage: RingRenderer.agyIcon(size: 11))
            if let b = primary {
                let val = shownPercent(remainingPct: b.remainingPct, usedPct: b.usedPct, mode: vm.displayMode)
                Image(nsImage: RingRenderer.ringImage(percent: val, severity: b.severity, size: 11))
                Text("\(val)%")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.92))
                    .monospacedDigit()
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
        let shape = NotchIslandShape(tl: 10, tr: 10, bl: 24, br: 24)
        let notchH = max(28, controller.notchHeight)

        let glassTint = colorScheme == .dark
            ? Color(red: 0.075, green: 0.082, blue: 0.114).opacity(0.54)
            : Color.white.opacity(0.52)

        let rimGradient = LinearGradient(
            colors: colorScheme == .dark
                ? [Color.white.opacity(0.24), Color.white.opacity(0.08)]
                : [Color.white.opacity(0.92), Color.black.opacity(0.12)],
            startPoint: .top,
            endPoint: .bottom
        )

        let dropShadow = colorScheme == .dark
            ? Color.black.opacity(0.50)
            : Color.black.opacity(0.20)

        return VStack(spacing: 0) {
            Color.clear
                .frame(height: notchH)

            PopoverView(vm: vm, embeddedInIsland: true) {
                controller.collapse()
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 6)
            .background(
                GeometryReader { geo in
                    Color.clear.preference(key: ExpandedContentHeightKey.self, value: geo.size.height)
                }
            )
        }
        .frame(width: Self.expandedContentWidth)
        .background(
            ZStack(alignment: .top) {
                GlassBlurView(material: .popover, blendingMode: .behindWindow)
                glassTint
                VStack(spacing: 0) {
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0.0),
                            .init(color: .black.opacity(0.92), location: 0.72),
                            .init(color: .clear, location: 1.0),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: notchH + 10)
                    Spacer(minLength: 0)
                }
            }
        )
        .overlay(shape.stroke(rimGradient, lineWidth: 0.9))
        .clipShape(shape)
        .shadow(color: dropShadow, radius: 18, x: 0, y: 8)
        .padding(.horizontal, Self.shadowMargin)
        .padding(.bottom, Self.shadowMargin)
    }

    private func widthReader<K: PreferenceKey>(key: K.Type) -> some View where K.Value == CGFloat {
        GeometryReader { geo in
            Color.clear.preference(key: key, value: geo.size.width)
        }
    }
}
