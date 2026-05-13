import Foundation
import WorkspaceCore

@discardableResult
func expect(_ condition: @autoclosure () -> Bool, _ message: String, file: StaticString = #file, line: UInt = #line) -> Bool {
    guard condition() else {
        FileHandle.standardError.write("Assertion failed: \(message) at \(file):\(line)\n".data(using: .utf8)!)
        exit(1)
    }
    return true
}

func require<T>(_ value: T?, _ message: String, file: StaticString = #file, line: UInt = #line) -> T {
    guard let value else {
        FileHandle.standardError.write("Required value missing: \(message) at \(file):\(line)\n".data(using: .utf8)!)
        exit(1)
    }
    return value
}

func testPersistsWorkspacesSettingsAndCurrentIndex() {
    let suiteName = "WorkspaceStoreTests.\(UUID().uuidString)"
    let defaults = require(UserDefaults(suiteName: suiteName), "UserDefaults suite")
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let store = WorkspaceStore(defaults: defaults, initialWorkspaceCount: 2)
    store.renameWorkspace(index: 1, to: "Writing")
    store.setCurrentIndex(2)
    var settings = store.settings
    settings.titleStyle = .currentWorkspaceName
    store.updateSettings(settings)

    let reloaded = WorkspaceStore(defaults: defaults, initialWorkspaceCount: 9)

    expect(reloaded.workspaces.count == 2, "workspace count persisted")
    expect(reloaded.workspace(for: 1)?.name == "Writing", "name persisted")
    expect(reloaded.currentIndex == 2, "current index persisted")
    expect(reloaded.settings.titleStyle == .currentWorkspaceName, "title style persisted")
}

func testResyncPreservesExistingNamesAndAddsDefaults() {
    let workspaces = [
        Workspace(index: 1, name: "Mail", spaceID: 100),
        Workspace(index: 2, name: "Code", spaceID: 200)
    ]

    let synced = WorkspaceResync.resync(existing: workspaces, systemSpaceIDs: [100, 200, 300, 400])

    expect(synced.map(\.index) == [1, 2, 3, 4], "indexes are sequential")
    expect(synced[0].name == "Mail", "first name preserved")
    expect(synced[1].name == "Code", "second name preserved")
    expect(synced[2].name == "Workspace 3", "third default added")
    expect(synced[3].name == "Workspace 4", "fourth default added")
}

func testResyncTruncatesDeletedSpacesAndClampsCurrentIndex() {
    let suiteName = "WorkspaceStoreTests.\(UUID().uuidString)"
    let defaults = require(UserDefaults(suiteName: suiteName), "UserDefaults suite")
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let store = WorkspaceStore(defaults: defaults, initialWorkspaceCount: 5)
    store.renameWorkspace(index: 4, to: "Deep Work")
    store.setCurrentIndex(5)
    store.resync(systemSpaceIDs: [100, 200, 300])

    expect(store.workspaces.map(\.index) == [1, 2, 3], "resync truncates")
    expect(store.currentIndex == 3, "current index clamped")
    expect(store.workspace(for: 4) == nil, "deleted workspace absent")
}

func testDeleteWorkspaceRenumbersRemainingItems() {
    let suiteName = "WorkspaceStoreTests.\(UUID().uuidString)"
    let defaults = require(UserDefaults(suiteName: suiteName), "UserDefaults suite")
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let store = WorkspaceStore(defaults: defaults, initialWorkspaceCount: 3)
    store.renameWorkspace(index: 2, to: "Design")

    let removed = store.deleteWorkspace(index: 1)

    expect(removed?.index == 1, "deleted workspace returned")
    expect(store.workspaces.map(\.index) == [1, 2], "remaining workspaces renumbered")
    expect(store.workspace(for: 1)?.name == "Design", "name moved with workspace")
}

func testResyncMatchesBySpaceIDWhenMiddleSpaceDeleted() {
    let workspaces = [
        Workspace(index: 1, name: "Mail", spaceID: 100),
        Workspace(index: 2, name: "Code", spaceID: 200),
        Workspace(index: 3, name: "Music", spaceID: 300)
    ]

    let synced = WorkspaceResync.resync(existing: workspaces, systemSpaceIDs: [100, 300])

    expect(synced.count == 2, "two workspaces remain")
    expect(synced[0].name == "Mail", "first name preserved via spaceID")
    expect(synced[0].spaceID == 100, "first spaceID correct")
    expect(synced[1].name == "Music", "third workspace kept, not second")
    expect(synced[1].spaceID == 300, "third spaceID correct")
    expect(synced.map(\.index) == [1, 2], "indexes renumbered")
}

func testResyncMatchesBySpaceIDWhenReordered() {
    let workspaces = [
        Workspace(index: 1, name: "Mail", spaceID: 100),
        Workspace(index: 2, name: "Code", spaceID: 200),
        Workspace(index: 3, name: "Music", spaceID: 300)
    ]

    let synced = WorkspaceResync.resync(existing: workspaces, systemSpaceIDs: [300, 100, 200])

    expect(synced.count == 3, "three workspaces")
    expect(synced[0].name == "Music", "Music moved to first")
    expect(synced[1].name == "Mail", "Mail moved to second")
    expect(synced[2].name == "Code", "Code moved to third")
    expect(synced.map(\.index) == [1, 2, 3], "indexes sequential")
}

func testResyncFallsBackToCountWhenSpaceIDsEmpty() {
    let workspaces = [
        Workspace(index: 1, name: "Mail", spaceID: 100),
        Workspace(index: 2, name: "Code", spaceID: 200),
        Workspace(index: 3, name: "Music", spaceID: 300)
    ]

    let synced = WorkspaceResync.resync(existing: workspaces, systemSpaceIDs: [])

    expect(synced.count == 3, "preserves existing count when spaceIDs empty")
    expect(synced[0].name == "Mail", "names preserved by index")
    expect(synced[1].name == "Code", "names preserved by index")
    expect(synced[2].name == "Music", "names preserved by index")
}

let tests: [(String, () -> Void)] = [
    ("persists workspaces/settings/current index", testPersistsWorkspacesSettingsAndCurrentIndex),
    ("resync preserves names and adds defaults", testResyncPreservesExistingNamesAndAddsDefaults),
    ("resync truncates and clamps current index", testResyncTruncatesDeletedSpacesAndClampsCurrentIndex),
    ("delete workspace renumbers", testDeleteWorkspaceRenumbersRemainingItems),
    ("resync matches by spaceID when middle space deleted", testResyncMatchesBySpaceIDWhenMiddleSpaceDeleted),
    ("resync matches by spaceID when reordered", testResyncMatchesBySpaceIDWhenReordered),
    ("resync falls back to count when spaceIDs empty", testResyncFallsBackToCountWhenSpaceIDsEmpty)
]

for (name, test) in tests {
    test()
    print("ok - \(name)")
}

print("All WorkspaceCore unit tests passed.")
