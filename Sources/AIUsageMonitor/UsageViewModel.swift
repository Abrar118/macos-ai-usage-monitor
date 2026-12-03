import Foundation
import AppKit
import SwiftUI
import AIUsageCore

@MainActor
final class UsageViewModel: ObservableObject {
    @AppStorage("displayMode") var displayModeRaw: String = DisplayMode.remaining.rawValue
    @AppStorage("barStyle") var barStyleRaw: String = BarStyle.compact.rawValue
    @AppStorage("refreshInterval") var refreshIntervalMinutes: Int = 10
    @AppStorage("showClaude") var showClaude: Bool = true
    @AppStorage("showAgy") var showAgy: Bool = true
    @AppStorage("showAgents") var showAgents: Bool = true
    @AppStorage("claudePanelWindow") var claudePanelWindowRaw: String = PanelWindowMode.both.rawValue
    @AppStorage("agyPanelWindow") var agyPanelWindowRaw: String = PanelWindowMode.fiveHour.rawValue
    @AppStorage("agyBinaryPath") var agyBinaryPath: String = ""

    @AppStorage("showDynamicIsland") var showDynamicIsland: Bool = true
    @AppStorage("notchPlacement") var notchPlacementRaw: String = NotchPlacement.auto.rawValue
    @AppStorage("expandIslandOnHover") var expandIslandOnHover: Bool = false
    @AppStorage("menuBarIconOnly") var menuBarIconOnly: Bool = true
    @AppStorage("showMenuBarWhenNotchActive") var showMenuBarWhenNotchActive: Bool = false

    @Published var claudeLoading: Bool = true
    @Published var claudeData: ClaudeUsageData?
    @Published var claudeError: String?
    @Published var claudeUpdatedAt: Date?

    @Published var agyLoading: Bool = true
    @Published var agyData: AgyUsageData?
    @Published var agyError: String?
    @Published var agyUpdatedAt: Date?

    @Published var agents: [RunningAgent] = []
    @Published var isRefreshing: Bool = false
    @Published var isPopoverOpen: Bool = false
    @Published var isIslandExpanded: Bool = false
    @Published var now: Date = Date()

    var openSettingsAction: (() -> Void)?

    private let claudeClient = ClaudeClient()
    private let agyClient: AgyClient
    private let agentsClient = AgentsClient()

    private var quotaTimer: Timer?
    private var agentsTimer: Timer?
    private var lastQuotaRefresh: Date = .distantPast
    private var agentsInFlight: Bool = false

    var displayMode: DisplayMode {
        get { DisplayMode(rawValue: displayModeRaw) ?? .remaining }
        set { displayModeRaw = newValue.rawValue }
    }

    var barStyle: BarStyle {
        get { BarStyle(rawValue: barStyleRaw) ?? .compact }
        set { barStyleRaw = newValue.rawValue }
    }

    var claudePanelWindow: PanelWindowMode {
        get { PanelWindowMode(rawValue: claudePanelWindowRaw) ?? .both }
        set { claudePanelWindowRaw = newValue.rawValue }
    }

    var agyPanelWindow: PanelWindowMode {
        get { PanelWindowMode(rawValue: agyPanelWindowRaw) ?? .fiveHour }
        set { agyPanelWindowRaw = newValue.rawValue }
    }

    var notchPlacement: NotchPlacement {
        get { NotchPlacement(rawValue: notchPlacementRaw) ?? .auto }
        set { notchPlacementRaw = newValue.rawValue }
    }

    var isDetailVisible: Bool {
        isPopoverOpen || isIslandExpanded
    }

    init() {
        let initialAgyPath = UserDefaults.standard.string(forKey: "agyBinaryPath") ?? ""
        self.agyClient = AgyClient(customBinaryPath: initialAgyPath)
        startQuotaTimer()
        startAgentsTimer(open: false)
        Task {
            await refreshAll(force: true)
            await refreshAgents()
        }
    }

    func onPopoverOpenChanged(_ open: Bool) {
        isPopoverOpen = open
        handleDetailVisibilityChanged(opened: open)
    }

    func onIslandExpandedChanged(_ open: Bool) {
        isIslandExpanded = open
        handleDetailVisibilityChanged(opened: open)
    }

    private func handleDetailVisibilityChanged(opened: Bool) {
        now = Date()
        startAgentsTimer(open: isDetailVisible)
        if opened {
            Task {
                await refreshAgents()
                if Date().timeIntervalSince(lastQuotaRefresh) >= 45 {
                    await refreshAll(force: false)
                }
            }
        }
    }

    func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        if let openSettingsAction {
            openSettingsAction()
        } else {
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        }
    }

    func updateAgyBinaryPath(_ path: String) {
        agyBinaryPath = path
        Task {
            await agyClient.setCustomBinaryPath(path)
            await refreshAll(force: true)
        }
    }

    func restartQuotaTimer() {
        startQuotaTimer()
    }

    private func startQuotaTimer() {
        quotaTimer?.invalidate()
        let mins = max(1, refreshIntervalMinutes)
        quotaTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(mins * 60), repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refreshAll(force: false)
            }
        }
    }

    private func startAgentsTimer(open: Bool) {
        agentsTimer?.invalidate()
        let interval: TimeInterval = open ? 5 : 15
        agentsTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.now = Date()
                await self?.refreshAgents()
            }
        }
    }

    func refreshAll(force: Bool = false) async {
        if isRefreshing { return }
        if !force && Date().timeIntervalSince(lastQuotaRefresh) < 10 { return }

        isRefreshing = true
        lastQuotaRefresh = Date()
        let path = agyBinaryPath
        await agyClient.setCustomBinaryPath(path)

        async let claudeTask: Void = refreshClaude()
        async let agyTask: Void = refreshAgy()

        _ = await (claudeTask, agyTask)
        now = Date()
        isRefreshing = false
    }

    private func refreshClaude() async {
        guard showClaude else { return }
        do {
            let data = try await claudeClient.fetchUsage()
            claudeData = data
            claudeError = nil
            claudeUpdatedAt = Date()
        } catch {
            claudeError = error.localizedDescription
        }
        claudeLoading = false
    }

    private func refreshAgy() async {
        guard showAgy else { return }
        do {
            let data = try await agyClient.fetchUsage()
            agyData = data
            agyError = nil
            agyUpdatedAt = Date()
        } catch {
            agyError = error.localizedDescription
        }
        agyLoading = false
    }

    func refreshAgents() async {
        guard showAgents, !agentsInFlight else { return }
        agentsInFlight = true
        defer { agentsInFlight = false }
        if let list = try? await agentsClient.fetchAgents() {
            agents = list
        }
    }

    var latestUpdatedAt: Date? {
        let dates = [
            showClaude ? claudeUpdatedAt : nil,
            showAgy ? agyUpdatedAt : nil,
        ].compactMap { $0 }
        return dates.max()
    }

    var hasAnyError: Bool {
        (showClaude && claudeError != nil) || (showAgy && agyError != nil)
    }

    var overallSeverity: Severity {
        var severities: [Severity] = []
        if showClaude {
            severities.append(contentsOf: selectClaudePanelWindows(claudeData, mode: claudePanelWindow).map(\.severity))
        }
        if showAgy {
            severities.append(contentsOf: selectAgyPanelBuckets(agyData, mode: agyPanelWindow).map(\.bucket.severity))
        }
        if severities.contains(.crit) { return .crit }
        if severities.contains(.warn) { return .warn }
        if severities.contains(.ok) { return .ok }
        return hasAnyError ? .crit : .muted
    }
}
