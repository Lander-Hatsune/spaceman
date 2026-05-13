import Foundation

enum AutomationError: LocalizedError {
    case accessibilityPermissionMissing
    case unsupportedWorkspaceIndex(Int)
    case missionControlElementNotFound(String)
    case hotKeyRegistrationFailed(String)
    case workspaceSwitchFailed(Int)

    var errorDescription: String? {
        switch self {
        case .accessibilityPermissionMissing:
            "Accessibility permission is required for this action."
        case .unsupportedWorkspaceIndex(let index):
            "Workspace \(index) cannot be switched with the built-in 1-9 shortcut automation."
        case .missionControlElementNotFound(let element):
            "Could not find \(element) in Mission Control."
        case .hotKeyRegistrationFailed(let shortcut):
            "Could not register shortcut \(shortcut)."
        case .workspaceSwitchFailed(let index):
            "Could not switch to workspace \(index)."
        }
    }
}
