import Foundation

public struct Workspace: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var index: Int
    public var name: String
    public var emoji: String?
    public var colorHex: String?

    public init(
        id: UUID = UUID(),
        index: Int,
        name: String,
        emoji: String? = nil,
        colorHex: String? = nil
    ) {
        self.id = id
        self.index = index
        self.name = name
        self.emoji = emoji?.nilIfBlank
        self.colorHex = colorHex?.nilIfBlank
    }

    public var displayName: String {
        [emoji, name].compactMap { $0?.nilIfBlank }.joined(separator: " ")
    }

    public static func defaultName(for index: Int) -> String {
        "Workspace \(index)"
    }
}

public enum MenuBarTitleStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case iconOnly
    case currentWorkspaceName
    case indexAndCurrentWorkspaceName

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .iconOnly:
            "Icon only"
        case .currentWorkspaceName:
            "Current workspace name"
        case .indexAndCurrentWorkspaceName:
            "Index + current workspace name"
        }
    }
}

public enum ShortcutAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case switchWorkspace1
    case switchWorkspace2
    case switchWorkspace3
    case switchWorkspace4
    case switchWorkspace5
    case switchWorkspace6
    case switchWorkspace7
    case switchWorkspace8
    case switchWorkspace9
    case renameCurrentWorkspace
    case openMissionControl
    case resyncWorkspaces

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .switchWorkspace1: "Switch to workspace 1"
        case .switchWorkspace2: "Switch to workspace 2"
        case .switchWorkspace3: "Switch to workspace 3"
        case .switchWorkspace4: "Switch to workspace 4"
        case .switchWorkspace5: "Switch to workspace 5"
        case .switchWorkspace6: "Switch to workspace 6"
        case .switchWorkspace7: "Switch to workspace 7"
        case .switchWorkspace8: "Switch to workspace 8"
        case .switchWorkspace9: "Switch to workspace 9"
        case .renameCurrentWorkspace: "Rename current workspace"
        case .openMissionControl: "Open Mission Control"
        case .resyncWorkspaces: "Resync workspaces"
        }
    }

    public var workspaceIndex: Int? {
        switch self {
        case .switchWorkspace1: 1
        case .switchWorkspace2: 2
        case .switchWorkspace3: 3
        case .switchWorkspace4: 4
        case .switchWorkspace5: 5
        case .switchWorkspace6: 6
        case .switchWorkspace7: 7
        case .switchWorkspace8: 8
        case .switchWorkspace9: 9
        default: nil
        }
    }
}

public enum SwitchingStrategy: String, Codable, CaseIterable, Identifiable, Sendable {
    case keyboardShortcut
    case missionControl

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .keyboardShortcut:
            "Keyboard shortcut (Ctrl+Number)"
        case .missionControl:
            "Mission Control"
        }
    }

    public var hint: String {
        switch self {
        case .keyboardShortcut:
            "Fastest. Requires enabling \"Switch to Desktop N\" in System Settings → Keyboard → Keyboard Shortcuts → Mission Control."
        case .missionControl:
            "Opens Mission Control and clicks the target desktop. Works out of the box but slower."
        }
    }
}

public struct WorkspaceSettings: Codable, Equatable, Sendable {
    public var titleStyle: MenuBarTitleStyle
    public var missionControlOverlayEnabled: Bool
    public var switchingStrategy: SwitchingStrategy
    public var shortcuts: [ShortcutAction: String]

    public init(
        titleStyle: MenuBarTitleStyle = .indexAndCurrentWorkspaceName,
        missionControlOverlayEnabled: Bool = true,
        switchingStrategy: SwitchingStrategy = .missionControl,
        shortcuts: [ShortcutAction: String] = WorkspaceSettings.defaultShortcuts
    ) {
        self.titleStyle = titleStyle
        self.missionControlOverlayEnabled = missionControlOverlayEnabled
        self.switchingStrategy = switchingStrategy
        self.shortcuts = shortcuts
    }

    public static let defaultShortcuts: [ShortcutAction: String] = {
        var values: [ShortcutAction: String] = [
            .renameCurrentWorkspace: "control+option+r",
            .openMissionControl: "control+option+m",
            .resyncWorkspaces: "control+option+s"
        ]
        for index in 1...9 {
            if let action = ShortcutAction.allCases.first(where: { $0.workspaceIndex == index }) {
                values[action] = "control+option+\(index)"
            }
        }
        return values
    }()
}

extension String {
    public var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
