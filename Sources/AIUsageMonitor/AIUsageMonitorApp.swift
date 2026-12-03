import SwiftUI

@main
struct AIUsageMonitorApp: App {
    @StateObject private var vm: UsageViewModel
    @StateObject private var islandController: NotchIslandController
    private let settingsController: SettingsWindowController

    init() {
        let viewModel = UsageViewModel()
        let settings = SettingsWindowController(vm: viewModel)
        viewModel.openSettingsAction = { settings.show() }
        _vm = StateObject(wrappedValue: viewModel)
        _islandController = StateObject(wrappedValue: NotchIslandController(vm: viewModel))
        self.settingsController = settings
    }

    var body: some Scene {
        MenuBarExtra(
            isInserted: Binding(
                get: { !islandController.isNotchActive || vm.showMenuBarWhenNotchActive },
                set: { _ in }
            )
        ) {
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
