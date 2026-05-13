import Foundation

public final class WorkspaceStore: ObservableObject {
    @Published public private(set) var workspaces: [Workspace]
    @Published public private(set) var settings: WorkspaceSettings
    @Published public private(set) var currentIndex: Int

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private enum Keys {
        static let workspaces = "workspaces"
        static let settings = "settings"
        static let currentIndex = "currentIndex"
        static let didSeed = "didSeed"
    }

    public init(defaults: UserDefaults = .standard, initialWorkspaceCount: Int = 4) {
        self.defaults = defaults
        self.settings = Self.loadSettings(defaults: defaults) ?? WorkspaceSettings()
        self.workspaces = Self.loadWorkspaces(defaults: defaults)
            ?? (1...max(1, initialWorkspaceCount)).map {
                Workspace(index: $0, name: Workspace.defaultName(for: $0))
            }
        self.currentIndex = max(1, defaults.integer(forKey: Keys.currentIndex))

        if defaults.object(forKey: Keys.currentIndex) == nil {
            self.currentIndex = 1
        }

        self.workspaces = WorkspaceResync.renumber(self.workspaces)
        if self.currentIndex > self.workspaces.count {
            self.currentIndex = self.workspaces.count
        }

        save()
    }

    public var currentWorkspace: Workspace {
        workspace(for: currentIndex) ?? workspaces.first ?? Workspace(index: 1, name: Workspace.defaultName(for: 1))
    }

    public func workspace(for index: Int) -> Workspace? {
        workspaces.first { $0.index == index }
    }

    public func updateWorkspace(_ workspace: Workspace) {
        guard let offset = workspaces.firstIndex(where: { $0.id == workspace.id || $0.index == workspace.index }) else {
            return
        }

        var updated = workspace
        updated.index = workspaces[offset].index
        if updated.name.nilIfBlank == nil {
            updated.name = Workspace.defaultName(for: updated.index)
        }
        workspaces[offset] = updated
        save()
    }

    public func renameWorkspace(index: Int, to name: String) {
        guard let offset = workspaces.firstIndex(where: { $0.index == index }) else {
            return
        }
        workspaces[offset].name = name.nilIfBlank ?? Workspace.defaultName(for: index)
        save()
    }

    public func setCurrentIndex(_ index: Int) {
        currentIndex = min(max(1, index), max(1, workspaces.count))
        save()
    }

    public func addWorkspace(named name: String? = nil) -> Workspace {
        let index = workspaces.count + 1
        let workspace = Workspace(index: index, name: name?.nilIfBlank ?? Workspace.defaultName(for: index))
        workspaces.append(workspace)
        save()
        return workspace
    }

    @discardableResult
    public func deleteWorkspace(index: Int) -> Workspace? {
        guard workspaces.count > 1, let offset = workspaces.firstIndex(where: { $0.index == index }) else {
            return nil
        }

        let removed = workspaces.remove(at: offset)
        workspaces = WorkspaceResync.renumber(workspaces)
        currentIndex = min(max(1, currentIndex), workspaces.count)
        save()
        return removed
    }

    public func resync(systemSpaceIDs: [UInt64]) {
        workspaces = WorkspaceResync.resync(existing: workspaces, systemSpaceIDs: systemSpaceIDs)
        currentIndex = min(max(1, currentIndex), max(1, workspaces.count))
        save()
    }

    public func updateSettings(_ newSettings: WorkspaceSettings) {
        settings = newSettings
        save()
    }

    public func updateShortcut(action: ShortcutAction, shortcut: String) {
        settings.shortcuts[action] = shortcut
        save()
    }

    public func save() {
        defaults.set(currentIndex, forKey: Keys.currentIndex)
        if let data = try? encoder.encode(workspaces) {
            defaults.set(data, forKey: Keys.workspaces)
        }
        if let data = try? encoder.encode(settings) {
            defaults.set(data, forKey: Keys.settings)
        }
    }

    private static func loadWorkspaces(defaults: UserDefaults) -> [Workspace]? {
        guard let data = defaults.data(forKey: Keys.workspaces) else {
            return nil
        }
        return try? JSONDecoder().decode([Workspace].self, from: data)
    }

    private static func loadSettings(defaults: UserDefaults) -> WorkspaceSettings? {
        guard let data = defaults.data(forKey: Keys.settings) else {
            return nil
        }
        return try? JSONDecoder().decode(WorkspaceSettings.self, from: data)
    }
}
