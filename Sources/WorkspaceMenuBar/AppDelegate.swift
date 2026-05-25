import AppKit
import WorkspaceCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: WorkspaceStore?
    private var permissionManager: AccessibilityPermissionManager?
    private var switchingService: SpaceSwitchingService?
    private var missionControlService: MissionControlAutomationService?
    private var workspaceManager: WorkspaceManager?
    private var menuBarController: MenuBarController?
    private var settingsWindowController: SettingsWindowController?
    private var shortcutManager: ShortcutManager?
    private var overlayController: MissionControlOverlayController?
    private var switchHUDController: SwitchHUDController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupMainMenu()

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
        let settingsWindowController = SettingsWindowController(manager: manager)

        manager.onRequestSettings = { [weak settingsWindowController] in
            settingsWindowController?.showWindow(nil)
        }

        self.store = store
        self.permissionManager = permissionManager
        self.switchingService = switchingService
        self.missionControlService = missionControlService
        self.workspaceManager = manager
        self.settingsWindowController = settingsWindowController
        self.menuBarController = MenuBarController(manager: manager)
        self.shortcutManager = ShortcutManager(store: store, manager: manager)

        let overlayController = MissionControlOverlayController(
            store: store,
            automationService: missionControlService
        )
        self.overlayController = overlayController
        overlayController.start()

        let switchHUDController = SwitchHUDController(
            store: store,
            automationService: missionControlService
        )
        self.switchHUDController = switchHUDController
        manager.switchHUDController = switchHUDController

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
        overlayController?.stop()
        workspaceManager?.stopCurrentSpaceSync()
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

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Spaceman", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Spaceman", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redoItem = editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
    }
}
