import SwiftUI
import AppKit
import AIUsageCore

struct MenuBarLabelView: View {
    @ObservedObject var vm: UsageViewModel
    private var isDetailed: Bool { vm.barStyle == .detailed }

    var body: some View {
        Group {
            if vm.menuBarIconOnly {
                let anyBusy = vm.showAgents && vm.agents.contains { $0.isBusy }
                Image(nsImage: RingRenderer.menuBarStatusIcon(severity: vm.overallSeverity, hasBusyAgents: anyBusy, size: 16))
                    .help("AI Usage Monitor")
            } else {
                fullStrip
            }
        }
    }

    private var fullStrip: some View {
        HStack(spacing: 6) {
            if vm.showClaude {
                claudeStrip
            }

            if vm.showClaude && vm.showAgy {
                Text("|")
                    .font(.system(size: 11, weight: .light))
                    .foregroundStyle(.secondary.opacity(0.6))
            }

            if vm.showAgy {
                agyStrip
            }

            if vm.showAgents && !vm.agents.isEmpty {
                agentsChip
            }
        }
    }

    private var agentsChip: some View {
        let anyBusy = vm.agents.contains { $0.isBusy }
        let dotColor = anyBusy
            ? NSColor(red: 0.204, green: 0.827, blue: 0.600, alpha: 1.0)
            : NSColor(red: 0.376, green: 0.647, blue: 0.980, alpha: 1.0)
        return HStack(spacing: 3) {
            Image(nsImage: RingRenderer.dotImage(color: dotColor, size: 6))
            Text(isDetailed
                ? "\(vm.agents.count) agent\(vm.agents.count == 1 ? "" : "s")"
                : "\(vm.agents.count)")
                .font(.system(size: 11, weight: .bold))
                .monospacedDigit()
        }
    }

    @ViewBuilder
    private var claudeStrip: some View {
        HStack(spacing: 4) {
            Image(nsImage: RingRenderer.claudeIcon())

            let windows = selectClaudePanelWindows(vm.claudeData, mode: vm.claudePanelWindow)
            if isDetailed, let tier = vm.claudeData?.tierLabel {
                Text(tier)
                    .font(.system(size: 9.5, weight: .bold))
            }

            if !windows.isEmpty {
                ForEach(windows) { win in
                    let val = shownPercent(remainingPct: win.remainingPct, usedPct: win.usedPct, mode: vm.displayMode)
                    let cd = isDetailed
                        ? formatCountdown(win.resetsAt, now: vm.now)?.replacingOccurrences(of: " ", with: "")
                        : nil
                    HStack(spacing: 3) {
                        if isDetailed || vm.claudePanelWindow == .both {
                            Text(win.tag)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        Image(nsImage: RingRenderer.ringImage(percent: val, severity: win.severity))
                        Text("\(val)%")
                            .font(.system(size: 11.5, weight: .bold))
                            .monospacedDigit()
                        if let cd {
                            Text(cd)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
            } else {
                HStack(spacing: 3) {
                    Image(nsImage: RingRenderer.ringImage(percent: 0, severity: vm.claudeError != nil ? .crit : .muted))
                    Text(vm.claudeLoading ? "…" : (vm.claudeError != nil ? "!" : "—"))
                        .font(.system(size: 11.5, weight: .bold))
                }
            }
        }
    }

    @ViewBuilder
    private var agyStrip: some View {
        HStack(spacing: 4) {
            Image(nsImage: RingRenderer.agyIcon())

            let buckets = selectAgyPanelBuckets(vm.agyData, mode: vm.agyPanelWindow)
            if !buckets.isEmpty {
                ForEach(buckets) { item in
                    let b = item.bucket
                    let val = shownPercent(remainingPct: b.remainingPct, usedPct: b.usedPct, mode: vm.displayMode)
                    let cd = isDetailed
                        ? formatCountdown(b.resetsAt, now: vm.now)?.replacingOccurrences(of: " ", with: "")
                        : nil
                    let tag: String = {
                        if vm.agyPanelWindow == .both {
                            return item.isFirstInGroup ? "\(item.shortName) \(b.tag)" : b.tag
                        }
                        return isDetailed ? "\(item.shortName) \(b.tag)" : item.shortName
                    }()

                    HStack(spacing: 3) {
                        Text(tag)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Image(nsImage: RingRenderer.ringImage(percent: val, severity: b.severity))
                        Text("\(val)%")
                            .font(.system(size: 11.5, weight: .bold))
                            .monospacedDigit()
                        if let cd {
                            Text(cd)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
            } else {
                HStack(spacing: 3) {
                    Image(nsImage: RingRenderer.ringImage(percent: 0, severity: vm.agyError != nil ? .crit : .muted))
                    Text(vm.agyLoading ? "…" : (vm.agyError != nil ? "!" : "—"))
                        .font(.system(size: 11.5, weight: .bold))
                }
            }
        }
    }
}

struct PopoverView: View {
    @ObservedObject var vm: UsageViewModel
    var embeddedInIsland: Bool = false
    var onClose: (() -> Void)? = nil
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let content = VStack(alignment: .leading, spacing: 11) {
            headerBar

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    if vm.showClaude {
                        claudeCard
                    }
                    if vm.showAgy {
                        agyCard
                    }
                    if vm.showAgents {
                        agentsCard
                    }
                    if !vm.showClaude && !vm.showAgy && !vm.showAgents {
                        Text("All sections are hidden. Open Settings to enable Claude, AGY, or Running Agents.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 8)
                    }
                }
            }
            .frame(maxHeight: embeddedInIsland ? 460 : 500)

            footerBar
        }
        .padding(14)
        .frame(width: 380)

        if embeddedInIsland {
            content
        } else {
            content
                .background(
                    ZStack {
                        GlassBlurView(material: .popover, blendingMode: .behindWindow)
                        (colorScheme == .dark
                            ? Color.black.opacity(0.18)
                            : Color.white.opacity(0.24))
                    }
                )
                .onAppear { vm.onPopoverOpenChanged(true) }
                .onDisappear { vm.onPopoverOpenChanged(false) }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(vm.hasAnyError
                            ? Theme.color(for: .warn, in: colorScheme)
                            : (vm.latestUpdatedAt != nil
                                ? Theme.color(for: .ok, in: colorScheme)
                                : Theme.color(for: .muted, in: colorScheme)))
                        .frame(width: 7, height: 7)
                    Text("AI Usage")
                        .font(.system(size: 14, weight: .bold))
                }
                Text(vm.latestUpdatedAt.map { "Updated \(formatRelativeTime($0, now: vm.now))" } ?? "Waiting for data…")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                Task { await vm.refreshAll(force: true); await vm.refreshAgents() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .background(Theme.chipFill(for: colorScheme), in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.cardBorder(for: colorScheme), lineWidth: 0.75))
            }
            .buttonStyle(VorssaintButtonStyle(cornerRadius: 7))
            .help("Refresh now")

            if embeddedInIsland {
                Button {
                    onClose?()
                    vm.openSettings()
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(Theme.chipFill(for: colorScheme), in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.cardBorder(for: colorScheme), lineWidth: 0.75))
                }
                .buttonStyle(VorssaintButtonStyle(cornerRadius: 7))
                .help("Settings")
            } else {
                SettingsLink {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(Theme.chipFill(for: colorScheme), in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.cardBorder(for: colorScheme), lineWidth: 0.75))
                }
                .buttonStyle(VorssaintButtonStyle(cornerRadius: 7))
                .simultaneousGesture(TapGesture().onEnded {
                    NSApp.activate(ignoringOtherApps: true)
                })
                .help("Settings")
            }

            if embeddedInIsland, let onClose {
                Button {
                    onClose()
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(Theme.chipFill(for: colorScheme), in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.cardBorder(for: colorScheme), lineWidth: 0.75))
                }
                .buttonStyle(VorssaintButtonStyle(cornerRadius: 7))
                .help("Collapse")
            }

            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .background(Theme.chipFill(for: colorScheme), in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.cardBorder(for: colorScheme), lineWidth: 0.75))
            }
            .buttonStyle(VorssaintButtonStyle(cornerRadius: 7))
            .help("Quit")
        }
    }

    private var claudeCard: some View {
        let accent = Theme.claudeAccent(for: colorScheme)
        return CardBox {
            HStack(spacing: 8) {
                Image(nsImage: RingRenderer.claudeIcon(size: 17))
                Text("Claude")
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                if let badge = vm.claudeData?.tierLabel ?? (vm.claudeLoading ? "SYNC" : nil) {
                    BadgePill(
                        text: badge,
                        foreground: Theme.claudeBadgeText(for: colorScheme),
                        background: accent.opacity(colorScheme == .dark ? 0.16 : 0.12),
                        border: accent.opacity(0.32)
                    )
                }
            }

            if let data = vm.claudeData, !data.windows.isEmpty {
                ForEach(data.windows) { win in
                    MetricBarRow(
                        label: win.label,
                        percent: shownPercent(remainingPct: win.remainingPct, usedPct: win.usedPct, mode: vm.displayMode),
                        severity: win.severity,
                        displayMode: vm.displayMode,
                        resetsAt: win.resetsAt,
                        totalSeconds: win.totalSeconds,
                        isIdle: false,
                        now: vm.now
                    )
                }
                if let xu = data.extraUsage {
                    Divider().opacity(0.25)
                    let txt: String = {
                        if let limit = xu.limit, let used = xu.used {
                            let pct = xu.percent.map { " (\($0)%)" } ?? ""
                            return "Extra usage: \(used) / \(limit)\(pct)"
                        }
                        return "Extra usage: \(xu.used ?? "enabled")"
                    }()
                    Text(txt)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            } else if vm.claudeLoading {
                Text("Fetching Claude quota…")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            if let err = vm.claudeError {
                ErrorBanner(text: err)
            }
        }
    }

    private var agyCard: some View {
        let accent = Theme.agyAccent(for: colorScheme)
        return CardBox {
            HStack(spacing: 8) {
                Image(nsImage: RingRenderer.agyIcon(size: 17))
                Text("Antigravity")
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                Button {
                    vm.agyPanelWindow = vm.agyPanelWindow.next()
                } label: {
                    Text(vm.agyPanelWindow.agyChipLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.84))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.chipFill(for: colorScheme), in: Capsule())
                        .overlay(Capsule().stroke(Theme.cardBorder(for: colorScheme), lineWidth: 0.75))
                }
                .buttonStyle(VorssaintButtonStyle(cornerRadius: 12))

                BadgePill(
                    text: "AGY",
                    foreground: Theme.agyBadgeText(for: colorScheme),
                    background: accent.opacity(colorScheme == .dark ? 0.16 : 0.12),
                    border: accent.opacity(0.32)
                )
            }

            if let data = vm.agyData, !data.groups.isEmpty {
                ForEach(Array(data.groups.enumerated()), id: \.element.id) { idx, group in
                    if idx > 0 {
                        Divider().opacity(0.25)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(group.name)
                            .font(.system(size: 12, weight: .bold))
                        if let sub = group.modelsSubtitle {
                            Text(sub)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        ForEach(group.buckets) { bucket in
                            MetricBarRow(
                                label: bucket.label,
                                percent: shownPercent(remainingPct: bucket.remainingPct, usedPct: bucket.usedPct, mode: vm.displayMode),
                                severity: bucket.severity,
                                displayMode: vm.displayMode,
                                resetsAt: bucket.resetsAt,
                                totalSeconds: bucket.totalSeconds,
                                isIdle: bucket.isIdle,
                                now: vm.now
                            )
                        }
                    }
                }
            } else if vm.agyLoading {
                Text("Fetching Antigravity quota…")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            if let err = vm.agyError {
                ErrorBanner(text: err)
            }
        }
    }

    private var agentsCard: some View {
        let busyCount = vm.agents.filter { $0.isBusy }.count
        let badgeText = vm.agents.isEmpty
            ? "0"
            : (busyCount > 0 ? "\(busyCount) active" : "\(vm.agents.count) idle")
        let ok = Theme.color(for: .ok, in: colorScheme)
        let agy = Theme.agyAccent(for: colorScheme)

        return CardBox {
            HStack(spacing: 8) {
                Circle()
                    .fill(busyCount > 0 ? ok : agy)
                    .frame(width: 8, height: 8)
                Text("Running Agents")
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                BadgePill(
                    text: badgeText,
                    foreground: busyCount > 0 ? ok : .secondary,
                    background: busyCount > 0 ? ok.opacity(0.15) : Theme.chipFill(for: colorScheme),
                    border: busyCount > 0 ? ok.opacity(0.32) : Theme.cardBorder(for: colorScheme)
                )
            }

            if vm.agents.isEmpty {
                Text("No active Claude or AGY sessions.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(vm.agents.enumerated()), id: \.element.id) { idx, agent in
                    if idx > 0 {
                        Divider().opacity(0.25)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 7) {
                            Circle()
                                .fill(agent.isBusy ? ok : Theme.color(for: .muted, in: colorScheme))
                                .frame(width: 7, height: 7)
                            Text(agent.project)
                                .font(.system(size: 12, weight: .semibold))
                                .lineLimit(1)
                            Spacer()
                            let isClaude = agent.provider == .claude
                            let pillAccent = isClaude ? Theme.claudeAccent(for: colorScheme) : agy
                            BadgePill(
                                text: "\(agent.provider.displayName) · \(agent.source)",
                                foreground: isClaude ? Theme.claudeBadgeText(for: colorScheme) : Theme.agyBadgeText(for: colorScheme),
                                background: pillAccent.opacity(colorScheme == .dark ? 0.16 : 0.12),
                                border: pillAccent.opacity(0.32)
                            )
                        }
                        let metaParts = [
                            String(format: "CPU %.1f%%", agent.cpuPct),
                            agent.memLabel,
                            "Up \(agent.uptimeLabel)",
                            agent.cwd,
                        ].compactMap { $0 }
                        Text(metaParts.joined(separator: " · "))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }
            }
        }
    }

    private var footerBar: some View {
        HStack {
            Button {
                vm.displayMode = vm.displayMode == .remaining ? .used : .remaining
            } label: {
                Text(vm.displayMode == .used ? "Mode: Used" : "Mode: Remaining")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Theme.chipFill(for: colorScheme), in: Capsule())
                    .overlay(Capsule().stroke(Theme.cardBorder(for: colorScheme), lineWidth: 0.75))
            }
            .buttonStyle(VorssaintButtonStyle(cornerRadius: 12))

            Spacer()

            Button {
                vm.barStyle = vm.barStyle == .compact ? .detailed : .compact
            } label: {
                Text(vm.barStyle == .detailed ? "Bar: Detailed" : "Bar: Compact")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Theme.chipFill(for: colorScheme), in: Capsule())
                    .overlay(Capsule().stroke(Theme.cardBorder(for: colorScheme), lineWidth: 0.75))
            }
            .buttonStyle(VorssaintButtonStyle(cornerRadius: 12))
        }
    }
}

private struct CardBox<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardFill(for: colorScheme), in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            // Liquid-glass sheen: a soft highlight pooling at the top edge.
            RoundedRectangle(cornerRadius: 16)
                .fill(LinearGradient(
                    colors: [Color.white.opacity(colorScheme == .dark ? 0.07 : 0.28), .clear],
                    startPoint: .top,
                    endPoint: .center
                ))
                .allowsHitTesting(false)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(
                    LinearGradient(
                        colors: [Theme.cardHighlight(for: colorScheme), Theme.cardBorder(for: colorScheme)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
        )
    }
}

private struct BadgePill: View {
    let text: String
    let foreground: Color
    let background: Color
    let border: Color

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(background, in: Capsule())
            .overlay(Capsule().stroke(border, lineWidth: 0.75))
    }
}

private struct ErrorBanner: View {
    @Environment(\.colorScheme) private var colorScheme
    let text: String

    var body: some View {
        let crit = Theme.color(for: .crit, in: colorScheme)
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(Theme.errorText(for: colorScheme))
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(crit.opacity(colorScheme == .dark ? 0.14 : 0.10), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(crit.opacity(0.28), lineWidth: 0.75))
    }
}

private struct MetricBarRow: View {
    @Environment(\.colorScheme) private var colorScheme
    let label: String
    let percent: Int
    let severity: Severity
    let displayMode: DisplayMode
    let resetsAt: Date?
    let totalSeconds: TimeInterval?
    let isIdle: Bool
    let now: Date

    var body: some View {
        let sevColor = Theme.color(for: severity, in: colorScheme)
        let okColor = Theme.color(for: .ok, in: colorScheme)

        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                if let cd = formatCountdown(resetsAt, now: now) {
                    Text("↻ \(cd)")
                        .font(.system(size: 10.5))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Theme.chipFill(for: colorScheme), in: RoundedRectangle(cornerRadius: 5))
                } else if isIdle {
                    Text("Idle")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(okColor.opacity(0.92))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(okColor.opacity(0.13), in: RoundedRectangle(cornerRadius: 5))
                }

                Text("\(percent)%\(displayMode == .used ? " used" : " left")")
                    .font(.system(size: 12, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(sevColor)
            }

            GeometryReader { geo in
                let width = max(0, geo.size.width)
                let fillWidth = percent > 0 ? max(7, width * CGFloat(min(100, percent)) / 100.0) : 0
                let pace = pacePercent(resetsAt: resetsAt, totalSeconds: totalSeconds, mode: displayMode, now: now)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Theme.trackFill(for: colorScheme))
                    if fillWidth > 0 {
                        Capsule()
                            .fill(sevColor)
                            .frame(width: min(width, fillWidth))
                    }
                    if let pace, width > 12 {
                        let px = max(2, min(width - 2, width * CGFloat(pace) / 100.0))
                        Rectangle()
                            .fill(Theme.paceMarker(for: colorScheme))
                            .frame(width: 1.5, height: 7)
                            .offset(x: px - 0.75)
                    }
                }
            }
            .frame(height: 7)
        }
    }
}
