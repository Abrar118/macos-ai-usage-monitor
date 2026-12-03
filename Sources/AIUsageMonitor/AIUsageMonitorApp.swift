import SwiftUI

@main
struct AIUsageMonitorApp: App {
    @StateObject private var vm = UsageViewModel()

    var body: some Scene {
        MenuBarExtra {
            PopoverView(vm: vm)
        } label: {
            MenuBarLabelView(vm: vm)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(vm: vm)
        }
    }
}
