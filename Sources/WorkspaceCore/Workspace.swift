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

public enum OverlayStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case darkPill
    case textOnly
    case glass

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .darkPill: "Dark Pill"
        case .textOnly: "Text Only"
        case .glass: "Glass"
        }
    }
}

public enum OverlayFontSize: String, Codable, CaseIterable, Identifiable, Sendable {
    case small
    case medium
    case large

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        }
    }

    public var pointSize: CGFloat {
        switch self {
        case .small: 10
        case .medium: 12
        case .large: 15
        }
    }

    public var panelHeight: CGFloat {
        switch self {
        case .small: 20
        case .medium: 24
        case .large: 28
        }
    }
}

public struct WorkspaceSettings: Codable, Equatable, Sendable {
    public var titleStyle: MenuBarTitleStyle
    public var switchingStrategy: SwitchingStrategy
    public var shortcuts: [ShortcutAction: String]
    public var overlayEnabled: Bool
    public var overlayStyle: OverlayStyle
    public var overlayFontSize: OverlayFontSize
    public var switchHUDEnabled: Bool

    public init(
        titleStyle: MenuBarTitleStyle = .indexAndCurrentWorkspaceName,
        switchingStrategy: SwitchingStrategy = .missionControl,
        shortcuts: [ShortcutAction: String] = WorkspaceSettings.defaultShortcuts,
        overlayEnabled: Bool = true,
        overlayStyle: OverlayStyle = .darkPill,
        overlayFontSize: OverlayFontSize = .medium,
        switchHUDEnabled: Bool = true
    ) {
        self.titleStyle = titleStyle
        self.switchingStrategy = switchingStrategy
        self.shortcuts = shortcuts
        self.overlayEnabled = overlayEnabled
        self.overlayStyle = overlayStyle
        self.overlayFontSize = overlayFontSize
        self.switchHUDEnabled = switchHUDEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case titleStyle
        case switchingStrategy
        case shortcuts
        case overlayEnabled
        case overlayStyle
        case overlayFontSize
        case switchHUDEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        titleStyle = try container.decodeIfPresent(MenuBarTitleStyle.self, forKey: .titleStyle) ?? .indexAndCurrentWorkspaceName
        switchingStrategy = try container.decodeIfPresent(SwitchingStrategy.self, forKey: .switchingStrategy) ?? .missionControl
        shortcuts = try container.decodeIfPresent([ShortcutAction: String].self, forKey: .shortcuts) ?? WorkspaceSettings.defaultShortcuts
        overlayEnabled = try container.decodeIfPresent(Bool.self, forKey: .overlayEnabled) ?? true
        overlayStyle = try container.decodeIfPresent(OverlayStyle.self, forKey: .overlayStyle) ?? .darkPill
        overlayFontSize = try container.decodeIfPresent(OverlayFontSize.self, forKey: .overlayFontSize) ?? .medium
        switchHUDEnabled = try container.decodeIfPresent(Bool.self, forKey: .switchHUDEnabled) ?? true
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
