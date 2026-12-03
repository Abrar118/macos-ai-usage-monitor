import SwiftUI
import AppKit
import AIUsageCore

struct MenuBarLabelView: View {
    @ObservedObject var vm: UsageViewModel
    @Environment(\.openSettings) private var openSettings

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
        .onAppear {
            vm.openSettingsAction = { openSettings() }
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
                let anyBusy = vm.agents.contains { $0.isBusy }
                let dotColor = anyBusy
                    ? NSColor(red: 0.204, green: 0.827, blue: 0.600, alpha: 1.0)
                    : NSColor(red: 0.376, green: 0.647, blue: 0.980, alpha: 1.0)
                HStack(spacing: 3) {
                    Image(nsImage: RingRenderer.dotImage(color: dotColor, size: 6))
                    Text(vm.barStyle == .detailed
                        ? "\(vm.agents.count) agent\(vm.agents.count == 1 ? "" : "s")"
                        : "\(vm.agents.count)")
                        .font(.system(size: 11, weight: .bold))
                        .monospacedDigit()
                }
            }
        }
    }

    @ViewBuilder
    private var claudeStrip: some View {
        HStack(spacing: 4) {
            Image(nsImage: RingRenderer.claudeIcon())

            let windows = selectClaudePanelWindows(vm.claudeData, mode: vm.claudePanelWindow)
            if vm.barStyle == .detailed, let tier = vm.claudeData?.tierLabel {
                Text(tier)
                    .font(.system(size: 9.5, weight: .bold))
            }

            if !windows.isEmpty {
                ForEach(windows) { win in
                    let val = shownPercent(remainingPct: win.remainingPct, usedPct: win.usedPct, mode: vm.displayMode)
                    let cd = vm.barStyle == .detailed
                        ? formatCountdown(win.resetsAt, now: vm.now)?.replacingOccurrences(of: " ", with: "")
                        : nil
                    HStack(spacing: 3) {
                        if vm.barStyle == .detailed || vm.claudePanelWindow == .both {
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
                    let cd = vm.barStyle == .detailed
                        ? formatCountdown(b.resetsAt, now: vm.now)?.replacingOccurrences(of: " ", with: "")
                        : nil
                    let tag: String = {
                        if vm.agyPanelWindow == .both {
                            return item.isFirstInGroup ? "\(item.shortName) \(b.tag)" : b.tag
                        }
                        return vm.barStyle == .detailed ? "\(item.shortName) \(b.tag)" : item.shortName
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
        .preferredColorScheme(.dark)

        if embeddedInIsland {
            content
        } else {
            content
                .background(.ultraThinMaterial)
                .onAppear { vm.onPopoverOpenChanged(true) }
                .onDisappear { vm.onPopoverOpenChanged(false) }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(vm.hasAnyError ? Theme.warnColor : (vm.latestUpdatedAt != nil ? Theme.okColor : Theme.mutedColor))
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
                    .background(Theme.chipFill, in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.cardBorder, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Refresh now")

            if embeddedInIsland {
                Button {
                    onClose?()
                    vm.openSettings()
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(Theme.chipFill, in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.cardBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .help("Settings")
            } else {
                SettingsLink {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(Theme.chipFill, in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.cardBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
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
                        .background(Theme.chipFill, in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.cardBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .help("Collapse")
            }

            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .background(Theme.chipFill, in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.cardBorder, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Quit")
        }
    }

    private var claudeCard: some View {
        CardBox {
            HStack(spacing: 8) {
                Circle()
                    .fill(Theme.claudeAccent)
                    .frame(width: 8, height: 8)
                Text("Claude")
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                if let badge = vm.claudeData?.tierLabel ?? (vm.claudeLoading ? "SYNC" : nil) {
                    BadgePill(
                        text: badge,
                        foreground: Theme.claudeBadgeText,
                        background: Theme.claudeAccent.opacity(0.16),
                        border: Theme.claudeAccent.opacity(0.30)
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
        CardBox {
            HStack(spacing: 8) {
                Circle()
                    .fill(Theme.agyAccent)
                    .frame(width: 8, height: 8)
                Text("Antigravity")
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                Button {
                    vm.agyPanelWindow = vm.agyPanelWindow.next()
                } label: {
                    Text(vm.agyPanelWindow.agyChipLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.82))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.chipFill, in: Capsule())
                        .overlay(Capsule().stroke(Theme.cardBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)

                BadgePill(
                    text: "AGY",
                    foreground: Theme.agyBadgeText,
                    background: Theme.agyAccent.opacity(0.16),
                    border: Theme.agyAccent.opacity(0.30)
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
                Text("Running agy usage --json…")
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

        return CardBox {
            HStack(spacing: 8) {
                Circle()
                    .fill(busyCount > 0 ? Theme.okColor : Theme.agyAccent)
                    .frame(width: 8, height: 8)
                Text("Running Agents")
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                BadgePill(
                    text: badgeText,
                    foreground: busyCount > 0 ? Theme.okColor : .secondary,
                    background: busyCount > 0 ? Theme.okColor.opacity(0.16) : Theme.chipFill,
                    border: busyCount > 0 ? Theme.okColor.opacity(0.30) : Theme.cardBorder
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
                                .fill(agent.isBusy ? Theme.okColor : Theme.mutedColor)
                                .frame(width: 7, height: 7)
                            Text(agent.project)
                                .font(.system(size: 12, weight: .semibold))
                                .lineLimit(1)
                            Spacer()
                            let isClaude = agent.provider == .claude
                            BadgePill(
                                text: "\(agent.provider.displayName) · \(agent.source)",
                                foreground: isClaude ? Theme.claudeBadgeText : Theme.agyBadgeText,
                                background: (isClaude ? Theme.claudeAccent : Theme.agyAccent).opacity(0.16),
                                border: (isClaude ? Theme.claudeAccent : Theme.agyAccent).opacity(0.30)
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
                    .background(Theme.chipFill, in: Capsule())
                    .overlay(Capsule().stroke(Theme.cardBorder, lineWidth: 1))
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                vm.barStyle = vm.barStyle == .compact ? .detailed : .compact
            } label: {
                Text(vm.barStyle == .detailed ? "Bar: Detailed" : "Bar: Compact")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Theme.chipFill, in: Capsule())
                    .overlay(Capsule().stroke(Theme.cardBorder, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }
}

private struct CardBox<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardFill, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardBorder, lineWidth: 1))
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
            .overlay(Capsule().stroke(border, lineWidth: 1))
    }
}

private struct ErrorBanner: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(Color(red: 0.988, green: 0.647, blue: 0.647))
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.critColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.critColor.opacity(0.24), lineWidth: 1))
    }
}

private struct MetricBarRow: View {
    let label: String
    let percent: Int
    let severity: Severity
    let displayMode: DisplayMode
    let resetsAt: Date?
    let totalSeconds: TimeInterval?
    let isIdle: Bool
    let now: Date

    var body: some View {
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
                        .background(Theme.chipFill, in: RoundedRectangle(cornerRadius: 5))
                } else if isIdle {
                    Text("Idle")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Theme.okColor.opacity(0.9))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Theme.okColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 5))
                }

                Text("\(percent)%\(displayMode == .used ? " used" : " left")")
                    .font(.system(size: 12, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.color(for: severity))
            }

            GeometryReader { geo in
                let width = max(0, geo.size.width)
                let fillWidth = percent > 0 ? max(7, width * CGFloat(min(100, percent)) / 100.0) : 0
                let pace = pacePercent(resetsAt: resetsAt, totalSeconds: totalSeconds, mode: displayMode, now: now)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.10))
                    if fillWidth > 0 {
                        Capsule()
                            .fill(Theme.color(for: severity))
                            .frame(width: min(width, fillWidth))
                    }
                    if let pace, width > 12 {
                        let px = max(2, min(width - 2, width * CGFloat(pace) / 100.0))
                        Rectangle()
                            .fill(Color.white.opacity(0.6))
                            .frame(width: 1.5, height: 7)
                            .offset(x: px - 0.75)
                    }
                }
            }
            .frame(height: 7)
        }
    }
}
