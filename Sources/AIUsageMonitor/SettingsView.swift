import SwiftUI
import AIUsageCore

struct SettingsView: View {
    @ObservedObject var vm: UsageViewModel

    var body: some View {
        Form {
            Section("Dynamic Island (Notch)") {
                Toggle("Show Dynamic Island at Camera Notch", isOn: $vm.showDynamicIsland)

                Picker("Notch Placement", selection: $vm.notchPlacementRaw) {
                    ForEach(NotchPlacement.allCases, id: \.rawValue) { placement in
                        Text(placement.displayName).tag(placement.rawValue)
                    }
                }

                Toggle("Expand Island on Hover", isOn: $vm.expandIslandOnHover)
                Toggle("Also Show Icon in Menu Bar", isOn: $vm.showMenuBarWhenNotchActive)
                if vm.showMenuBarWhenNotchActive || !vm.showDynamicIsland {
                    Toggle("Menu Bar Icon Only", isOn: $vm.menuBarIconOnly)
                }
            }

            Section("Menu Bar and Display") {
                Picker("Percentage Mode", selection: $vm.displayModeRaw) {
                    Text("Remaining quota (%)").tag(DisplayMode.remaining.rawValue)
                    Text("Used quota (%)").tag(DisplayMode.used.rawValue)
                }

                Picker("Menu Bar Density", selection: $vm.barStyleRaw) {
                    Text("Compact (rings + percentages)").tag(BarStyle.compact.rawValue)
                    Text("Detailed (tags + reset countdowns)").tag(BarStyle.detailed.rawValue)
                }

                Stepper(
                    "Refresh Interval: \(vm.refreshIntervalMinutes) min",
                    value: $vm.refreshIntervalMinutes,
                    in: 1...30
                )
                .onChange(of: vm.refreshIntervalMinutes) { _, _ in
                    vm.restartQuotaTimer()
                }
            }

            Section("Providers") {
                Toggle("Claude Usage", isOn: $vm.showClaude)

                Picker("Claude Menu Bar Window", selection: $vm.claudePanelWindowRaw) {
                    Text("Both (5h + 7d)").tag(PanelWindowMode.both.rawValue)
                    Text("5-Hour limit").tag(PanelWindowMode.fiveHour.rawValue)
                    Text("7-Day limit").tag(PanelWindowMode.weekly.rawValue)
                    Text("Most constrained").tag(PanelWindowMode.lowest.rawValue)
                }

                Toggle("Antigravity (AGY) Usage", isOn: $vm.showAgy)

                Picker("AGY Menu Bar Window", selection: $vm.agyPanelWindowRaw) {
                    Text("5-Hour limit").tag(PanelWindowMode.fiveHour.rawValue)
                    Text("Weekly limit").tag(PanelWindowMode.weekly.rawValue)
                    Text("Both (5h + Weekly)").tag(PanelWindowMode.both.rawValue)
                    Text("Most constrained").tag(PanelWindowMode.lowest.rawValue)
                }

                TextField("Custom agy binary path (optional)", text: Binding(
                    get: { vm.agyBinaryPath },
                    set: { vm.updateAgyBinaryPath($0) }
                ))

                Toggle("Running Agents (Claude and AGY)", isOn: $vm.showAgents)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 510)
    }
}
