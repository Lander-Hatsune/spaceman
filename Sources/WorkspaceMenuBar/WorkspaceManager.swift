import AppKit
import Foundation
import WorkspaceCore

@MainActor
final class WorkspaceManager: ObservableObject {
    let store: WorkspaceStore
    let permissionManager: AccessibilityPermissionManager
    let switchingService: SpaceSwitchingService
    let missionControlService: MissionControlAutomationService

    var onRequestSettings: (() -> Void)?
    private var currentSpaceSyncTimer: Timer?
    private var lastSeenSpaceIDs: [UInt64] = []

    init(
        store: WorkspaceStore,
        permissionManager: AccessibilityPermissionManager,
        switchingService: SpaceSwitchingService,
        missionControlService: MissionControlAutomationService
    ) {
        self.store = store
        self.permissionManager = permissionManager
        self.switchingService = switchingService
        self.missionControlService = missionControlService
    }

    func switchToWorkspace(index: Int) {
        do {
            switch store.settings.switchingStrategy {
            case .keyboardShortcut:
                guard switchingService.switchUsingKeyboardShortcut(index: index) else {
                    throw AutomationError.keyboardShortcutSwitchFailed(index)
                }
            case .missionControl:
                try missionControlService.switchToWorkspace(index: index)
            }
            syncCurrentWorkspaceIndex()
        } catch {
            showAutomationError(error)
        }
    }

    func startCurrentSpaceSync() {
        currentSpaceSyncTimer?.invalidate()
        syncCurrentWorkspaceIndex()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.syncCurrentWorkspaceIndex()
        }

        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.syncCurrentWorkspaceIndex()
            }
        }
        currentSpaceSyncTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func stopCurrentSpaceSync() {
        currentSpaceSyncTimer?.invalidate()
        currentSpaceSyncTimer = nil
    }

    func syncCurrentWorkspaceIndex() {
        guard let snapshot = missionControlService.detectedSpaceSnapshot() else {
            return
        }

        if !snapshot.spaceIDs.isEmpty && snapshot.spaceIDs != lastSeenSpaceIDs {
            lastSeenSpaceIDs = snapshot.spaceIDs
            store.resync(systemSpaceIDs: snapshot.spaceIDs)
        }

        if snapshot.currentIndex != store.currentIndex,
           (1...max(1, store.workspaces.count)).contains(snapshot.currentIndex) {
            store.setCurrentIndex(snapshot.currentIndex)
        }
    }

    func renameCurrentWorkspace() {
        renameWorkspace(index: store.currentIndex)
    }

    func renameWorkspace(index: Int) {
        guard let workspace = store.workspace(for: index) else {
            return
        }

        let alert = NSAlert()
        alert.messageText = "Rename Workspace \(index)"
        alert.informativeText = "This changes Spaceman's label only. It does not modify macOS internal Space names."
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")

        let textField = NSTextField(frame: CGRect(x: 0, y: 0, width: 280, height: 24))
        textField.stringValue = workspace.name
        alert.accessoryView = textField

        let wasAccessory = NSApp.activationPolicy() == .accessory
        if wasAccessory { NSApp.setActivationPolicy(.regular) }
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        if wasAccessory { NSApp.setActivationPolicy(.accessory) }
        if response == .alertFirstButtonReturn {
            store.renameWorkspace(index: index, to: textField.stringValue)
        }
    }

    func addWorkspace() {
        do {
            try missionControlService.addWorkspace()
            _ = store.addWorkspace()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                self?.resyncWorkspaces(showFallbackAlert: false)
            }
        } catch {
            showAutomationError(error)
        }
    }

    func deleteCurrentWorkspace() {
        guard store.workspaces.count > 1 else {
            showMessage(title: "Cannot Delete Workspace", message: "At least one workspace must remain.")
            return
        }

        do {
            try missionControlService.deleteCurrentWorkspace()
            store.deleteWorkspace(index: store.currentIndex)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                self?.resyncWorkspaces(showFallbackAlert: false)
            }
        } catch {
            showAutomationError(error)
        }
    }

    func resyncWorkspaces(showFallbackAlert: Bool = true) {
        if let snapshot = missionControlService.detectedSpaceSnapshot() {
            lastSeenSpaceIDs = snapshot.spaceIDs
            store.resync(systemSpaceIDs: snapshot.spaceIDs)
            store.setCurrentIndex(snapshot.currentIndex)
        } else if showFallbackAlert {
            showMessage(
                title: "Could Not Detect Spaces",
                message: "Spaceman kept the current workspace list. Enable Accessibility permission, then open Mission Control and try Resync again."
            )
        }
    }

    func openMissionControl() {
        do {
            try missionControlService.openMissionControl()
        } catch {
            showAutomationError(error)
        }
    }

    func showSettings() {
        onRequestSettings?()
    }

    func showMissingPermissionMessage() {
        showMessage(
            title: "Accessibility Permission Required",
            message: "Adding or deleting Spaces, opening Mission Control, overlay detection, and global shortcuts need Accessibility permission. Open System Settings > Privacy & Security > Accessibility and enable Spaceman."
        )
    }

    private func showAutomationError(_ error: Error) {
        if case AutomationError.accessibilityPermissionMissing = error {
            showMissingPermissionMessage()
            return
        }
        showMessage(title: "Workspace Action Failed", message: error.localizedDescription)
    }

    private func showMessage(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        let wasAccessory = NSApp.activationPolicy() == .accessory
        if wasAccessory { NSApp.setActivationPolicy(.regular) }
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
        if wasAccessory { NSApp.setActivationPolicy(.accessory) }
    }
}
