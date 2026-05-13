import Foundation

public struct Workspace: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var index: Int
    public var name: String
    public var spaceID: UInt64?

    public init(
        id: UUID = UUID(),
        index: Int,
        name: String,
        spaceID: UInt64? = nil
    ) {
        self.id = id
        self.index = index
        self.name = name
        self.spaceID = spaceID
    }

    public var displayName: String {
        name
    }

    public static func defaultName(for index: Int) -> String {
        "Workspace \(index)"
    }
}

public enum MenuBarTitleStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case currentWorkspaceName
    case indexAndCurrentWorkspaceName

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .currentWorkspaceName:
            "Current workspace name"
        case .indexAndCurrentWorkspaceName:
            "Index + current workspace name"
        }
    }
}

public enum ShortcutAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case renameCurrentWorkspace
    case openMissionControl
    case resyncWorkspaces

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .renameCurrentWorkspace: "Rename current workspace"
        case .openMissionControl: "Open Mission Control"
        case .resyncWorkspaces: "Resync workspaces"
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
    public var switchingStrategy: SwitchingStrategy
    public var shortcuts: [ShortcutAction: String]

    public init(
        titleStyle: MenuBarTitleStyle = .indexAndCurrentWorkspaceName,
        switchingStrategy: SwitchingStrategy = .missionControl,
        shortcuts: [ShortcutAction: String] = WorkspaceSettings.defaultShortcuts
    ) {
        self.titleStyle = titleStyle
        self.switchingStrategy = switchingStrategy
        self.shortcuts = shortcuts
    }

    public static let defaultShortcuts: [ShortcutAction: String] = [
        .renameCurrentWorkspace: "control+option+r",
        .openMissionControl: "control+option+m",
        .resyncWorkspaces: "control+option+s"
    ]
}

extension String {
    public var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
