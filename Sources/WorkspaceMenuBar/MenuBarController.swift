import AppKit
import Combine
import WorkspaceCore

@MainActor
final class MenuBarController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let manager: WorkspaceManager
    private var cancellables: Set<AnyCancellable> = []

    init(manager: WorkspaceManager) {
        self.manager = manager
        super.init()
        configure()
    }

    private func configure() {
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemClicked)
        }

        manager.store.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.refresh()
                }
            }
            .store(in: &cancellables)

        manager.permissionManager.$isTrusted
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)

        refresh()
    }

    func refresh() {
        manager.syncCurrentWorkspaceIndex()
        updateTitle()
        statusItem.menu = buildMenu()
    }

    private func updateTitle() {
        guard let button = statusItem.button else {
            return
        }

        let workspace = manager.store.currentWorkspace
        button.toolTip = "Spaceman"
        button.setAccessibilityLabel("Spaceman: \(workspace.displayName)")
        switch manager.store.settings.titleStyle {
        case .iconOnly:
            button.title = "▣"
        case .currentWorkspaceName:
            button.title = workspace.displayName
        case .indexAndCurrentWorkspaceName:
            button.title = "\(workspace.index): \(workspace.displayName)"
        }
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        let hasPermission = manager.permissionManager.refresh()

        if !hasPermission {
            let item = NSMenuItem(title: "Accessibility permission required", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
            menu.addItem(NSMenuItem(title: "Open Accessibility Settings", action: #selector(openAccessibilitySettings), keyEquivalent: ""))
            menu.addItem(NSMenuItem(title: "Explain Permission", action: #selector(explainPermission), keyEquivalent: ""))
            menu.addItem(.separator())
        }

        for workspace in manager.store.workspaces {
            let title = workspace.index == manager.store.currentIndex
                ? "✓ \(workspace.index). \(workspace.displayName)"
                : "\(workspace.index). \(workspace.displayName)"
            let item = NSMenuItem(title: title, action: #selector(switchWorkspace(_:)), keyEquivalent: "")
            item.target = self
            item.tag = workspace.index
            item.isEnabled = workspace.index <= 9
            menu.addItem(item)
        }

        menu.addItem(.separator())
        menu.addItem(menuItem("Rename Current Workspace", #selector(renameCurrent), enabled: true))

        let renameMenu = NSMenu()
        for workspace in manager.store.workspaces {
            let item = NSMenuItem(title: "\(workspace.index). \(workspace.displayName)", action: #selector(renameWorkspace(_:)), keyEquivalent: "")
            item.target = self
            item.tag = workspace.index
            renameMenu.addItem(item)
        }
        let renameAny = NSMenuItem(title: "Rename Workspace", action: nil, keyEquivalent: "")
        menu.setSubmenu(renameMenu, for: renameAny)
        menu.addItem(renameAny)

        menu.addItem(.separator())
        menu.addItem(menuItem("Add Workspace", #selector(addWorkspace), enabled: hasPermission))
        menu.addItem(menuItem("Delete Current Workspace", #selector(deleteCurrentWorkspace), enabled: hasPermission && manager.store.workspaces.count > 1))
        menu.addItem(menuItem("Resync Workspaces", #selector(resyncWorkspaces), enabled: true))
        menu.addItem(menuItem("Open Mission Control", #selector(openMissionControl), enabled: hasPermission))

        menu.addItem(.separator())
        menu.addItem(menuItem("Settings...", #selector(openSettings), enabled: true))
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q"))

        menu.items.forEach { item in
            if item.target == nil && item.action != nil {
                item.target = self
            }
        }

        return menu
    }

    private func menuItem(_ title: String, _ action: Selector, enabled: Bool) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.isEnabled = enabled
        return item
    }

    @objc private func statusItemClicked() {
        refresh()
    }

    @objc private func switchWorkspace(_ sender: NSMenuItem) {
        let index = sender.tag
        performAfterMenuTracking { [weak self] in
            self?.manager.switchToWorkspace(index: index)
        }
    }

    @objc private func renameCurrent() {
        manager.renameCurrentWorkspace()
    }

    @objc private func renameWorkspace(_ sender: NSMenuItem) {
        manager.renameWorkspace(index: sender.tag)
    }

    @objc private func addWorkspace() {
        performAfterMenuTracking { [weak self] in
            self?.manager.addWorkspace()
        }
    }

    @objc private func deleteCurrentWorkspace() {
        performAfterMenuTracking { [weak self] in
            self?.manager.deleteCurrentWorkspace()
        }
    }

    @objc private func resyncWorkspaces() {
        performAfterMenuTracking { [weak self] in
            self?.manager.resyncWorkspaces()
        }
    }

    @objc private func openMissionControl() {
        performAfterMenuTracking { [weak self] in
            self?.manager.openMissionControl()
        }
    }

    @objc private func openSettings() {
        manager.showSettings()
    }

    @objc private func explainPermission() {
        manager.showMissingPermissionMessage()
    }

    @objc private func openAccessibilitySettings() {
        manager.permissionManager.openAccessibilitySettings()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func performAfterMenuTracking(_ action: @escaping @MainActor () -> Void) {
        RunLoop.main.perform(inModes: [.default]) {
            MainActor.assumeIsolated {
                action()
            }
        }
    }
}
