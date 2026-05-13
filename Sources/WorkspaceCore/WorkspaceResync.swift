import Foundation

public enum WorkspaceResync {
    public static func resync(existing: [Workspace], desiredCount: Int) -> [Workspace] {
        let count = max(1, desiredCount)
        let existingByIndex = Dictionary(uniqueKeysWithValues: existing.map { ($0.index, $0) })

        return (1...count).map { index in
            if var workspace = existingByIndex[index] {
                workspace.index = index
                if workspace.name.nilIfBlank == nil {
                    workspace.name = Workspace.defaultName(for: index)
                }
                return workspace
            }

            return Workspace(index: index, name: Workspace.defaultName(for: index))
        }
    }

    public static func renumber(_ workspaces: [Workspace]) -> [Workspace] {
        workspaces.enumerated().map { offset, workspace in
            var updated = workspace
            updated.index = offset + 1
            if updated.name.nilIfBlank == nil {
                updated.name = Workspace.defaultName(for: updated.index)
            }
            return updated
        }
    }
}
