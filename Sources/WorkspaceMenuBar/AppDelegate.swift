import AppKit
import WorkspaceCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: WorkspaceStore?
    private var permissionManager: AccessibilityPermissionManager?
    private var switchingService: SpaceSwitchingService?
    private var missionControlService: MissionControlAutomationService?
    private var workspaceManager: WorkspaceManager?
    private var menuBarController: MenuBarController?
    private var overlayController: OverlayWindowController?
    private var settingsWindowController: SettingsWindowController?
    private var shortcutManager: ShortcutManager?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let store = WorkspaceStore()
        let permissionManager = AccessibilityPermissionManager()
        let switchingService = SpaceSwitchingService(permissionManager: permissionManager)
        let missionControlService = MissionControlAutomationService(
            permissionManager: permissionManager,
            switchingService: switchingService
        )
        let manager = WorkspaceManager(
            store: store,
            permissionManager: permissionManager,
            switchingService: switchingService,
            missionControlService: missionControlService
        )
        let overlayController = OverlayWindowController(store: store, automationService: missionControlService)
        let settingsWindowController = SettingsWindowController(manager: manager)

        manager.overlayController = overlayController
        manager.onRequestSettings = { [weak settingsWindowController] in
            settingsWindowController?.showWindow(nil)
        }

        self.store = store
        self.permissionManager = permissionManager
        self.switchingService = switchingService
        self.missionControlService = missionControlService
        self.workspaceManager = manager
        self.overlayController = overlayController
        self.settingsWindowController = settingsWindowController
        self.menuBarController = MenuBarController(manager: manager)
        self.shortcutManager = ShortcutManager(store: store, manager: manager)

        // Keep the Mission Control overlay disabled during the MenuBar-only switching phase.
        // The transparent high-level panel can visually collide with Mission Control's own Spaces strip.
        manager.startCurrentSpaceSync()
        if ProcessInfo.processInfo.arguments.contains("--show-settings") {
            settingsWindowController.showWindow(nil)
        }
        if ProcessInfo.processInfo.arguments.contains("--open-mission-control") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                manager.openMissionControl()
            }
        }
        if let switchIndex = Self.switchToWorkspaceArgument() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                manager.switchToWorkspace(index: switchIndex)
            }
        }
        if !ProcessInfo.processInfo.arguments.contains("--skip-accessibility-prompt") {
            permissionManager.requestPermissionOnFirstLaunch()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        workspaceManager?.stopCurrentSpaceSync()
        overlayController?.stop()
    }

    private static func switchToWorkspaceArgument() -> Int? {
        let arguments = ProcessInfo.processInfo.arguments
        if let value = arguments.first(where: { $0.hasPrefix("--switch-to=") })?.split(separator: "=").last {
            return Int(value)
        }
        if let index = arguments.firstIndex(of: "--switch-to"), arguments.indices.contains(index + 1) {
            return Int(arguments[index + 1])
        }
        return nil
    }
}
