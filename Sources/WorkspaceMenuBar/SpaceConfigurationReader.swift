import Foundation

@_silgen_name("CGSMainConnectionID")
private func ReaderCGSMainConnectionID() -> Int32

@_silgen_name("CGSCopyManagedDisplaySpaces")
private func ReaderCGSCopyManagedDisplaySpaces(_ connection: Int32) -> CFArray?

struct SpaceConfigurationSnapshot: Equatable {
    let count: Int
    let currentIndex: Int
    let displayIdentifier: String
    let spaceIDs: [UInt64]
}

final class SpaceConfigurationReader {
    private let plistURL: URL

    init(plistURL: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Preferences/com.apple.spaces.plist")) {
        self.plistURL = plistURL
    }

    func snapshot() -> SpaceConfigurationSnapshot? {
        if let liveSnapshot = liveSnapshot() {
            return liveSnapshot
        }

        guard let root = NSDictionary(contentsOf: plistURL),
              let configuration = root["SpacesDisplayConfiguration"] as? [String: Any],
              let managementData = configuration["Management Data"] as? [String: Any],
              let monitors = managementData["Monitors"] as? [[String: Any]] else {
            return nil
        }

        let monitor = monitors.first { ($0["Display Identifier"] as? String) == "Main" }
            ?? monitors.max { lhs, rhs in
                Self.userSpaces(in: lhs).count < Self.userSpaces(in: rhs).count
            }

        guard let monitor else {
            return nil
        }

        let spaces = Self.userSpaces(in: monitor)
        guard !spaces.isEmpty else {
            return nil
        }

        let currentID = (monitor["Current Space"] as? [String: Any]).flatMap(Self.spaceID)
        let currentIndex = currentID.flatMap { id in
            spaces.firstIndex { Self.spaceID($0) == id }.map { $0 + 1 }
        } ?? 1

        return SpaceConfigurationSnapshot(
            count: spaces.count,
            currentIndex: currentIndex,
            displayIdentifier: monitor["Display Identifier"] as? String ?? "Main",
            spaceIDs: spaces.compactMap(Self.numericSpaceID)
        )
    }

    private func liveSnapshot() -> SpaceConfigurationSnapshot? {
        guard let displays = ReaderCGSCopyManagedDisplaySpaces(ReaderCGSMainConnectionID()) as? [[String: Any]] else {
            return nil
        }

        let display = displays.max { lhs, rhs in
            Self.userSpaces(in: lhs).count < Self.userSpaces(in: rhs).count
        }
        guard let display else {
            return nil
        }

        let spaces = Self.userSpaces(in: display)
        guard !spaces.isEmpty else {
            return nil
        }

        let spaceIDs = spaces.compactMap(Self.numericSpaceID)
        guard !spaceIDs.isEmpty else {
            return nil
        }

        let currentID = (display["Current Space"] as? [String: Any]).flatMap(Self.numericSpaceID)
        let currentIndex = currentID.flatMap { id in
            spaceIDs.firstIndex(of: id).map { $0 + 1 }
        } ?? 1

        return SpaceConfigurationSnapshot(
            count: spaceIDs.count,
            currentIndex: currentIndex,
            displayIdentifier: display["Display Identifier"] as? String ?? "Main",
            spaceIDs: spaceIDs
        )
    }

    private static func userSpaces(in monitor: [String: Any]) -> [[String: Any]] {
        guard let spaces = monitor["Spaces"] as? [[String: Any]] else {
            return []
        }
        return spaces.filter { space in
            (space["type"] as? Int ?? 0) == 0
        }
    }

    private static func spaceID(_ space: [String: Any]) -> String? {
        if let uuid = space["uuid"] as? String {
            return uuid
        }
        if let id64 = space["id64"] {
            return String(describing: id64)
        }
        if let id = space["ManagedSpaceID"] {
            return String(describing: id)
        }
        return nil
    }

    private static func numericSpaceID(_ space: [String: Any]) -> UInt64? {
        if let id64 = space["id64"] as? NSNumber {
            return id64.uint64Value
        }
        if let id64 = space["id64"] as? UInt64 {
            return id64
        }
        if let id = space["ManagedSpaceID"] as? NSNumber {
            return id.uint64Value
        }
        if let id = space["ManagedSpaceID"] as? UInt64 {
            return id
        }
        return nil
    }
}
