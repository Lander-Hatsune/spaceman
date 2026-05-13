import CoreGraphics
import Foundation

@_silgen_name("CGSMainConnectionID")
private func CGSMainConnectionID() -> Int32

@_silgen_name("CGSCopyManagedDisplaySpaces")
private func CGSCopyManagedDisplaySpaces(_ connection: Int32) -> CFArray?

@_silgen_name("CGSManagedDisplaySetCurrentSpace")
private func CGSManagedDisplaySetCurrentSpace(_ connection: Int32, _ display: CFString, _ spaceID: UInt64) -> CGError

private struct SpacesSnapshot {
    let displayIdentifier: String
    let currentIndex: Int
    let spaceIDs: [UInt64]
}

private enum ExitCode {
    static let invalidArguments: Int32 = 64
    static let noSpaces: Int32 = 65
    static let invalidIndex: Int32 = 66
    static let switchFailed: Int32 = 70
    static let confirmationFailed: Int32 = 75
}

private func snapshot() -> SpacesSnapshot? {
    guard let displays = CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] else {
        return nil
    }

    guard let display = displays.max(by: { userSpaces(in: $0).count < userSpaces(in: $1).count }) else {
        return nil
    }

    let spaces = userSpaces(in: display)
    let spaceIDs = spaces.compactMap(numericSpaceID)
    guard !spaceIDs.isEmpty else {
        return nil
    }

    let currentID = (display["Current Space"] as? [String: Any]).flatMap(numericSpaceID)
    let currentIndex = currentID.flatMap { id in
        spaceIDs.firstIndex(of: id).map { $0 + 1 }
    } ?? 1

    return SpacesSnapshot(
        displayIdentifier: display["Display Identifier"] as? String ?? "Main",
        currentIndex: currentIndex,
        spaceIDs: spaceIDs
    )
}

private func userSpaces(in display: [String: Any]) -> [[String: Any]] {
    guard let spaces = display["Spaces"] as? [[String: Any]] else {
        return []
    }
    return spaces.filter { ($0["type"] as? Int ?? 0) == 0 }
}

private func numericSpaceID(_ space: [String: Any]) -> UInt64? {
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

private func confirmedSwitch(to index: Int) -> Bool {
    for _ in 0..<20 {
        Thread.sleep(forTimeInterval: 0.08)
        if snapshot()?.currentIndex == index {
            return true
        }
    }
    return false
}

guard CommandLine.arguments.count >= 2, let index = Int(CommandLine.arguments[1]), index > 0 else {
    exit(ExitCode.invalidArguments)
}

guard let before = snapshot() else {
    exit(ExitCode.noSpaces)
}

guard before.spaceIDs.indices.contains(index - 1) else {
    exit(ExitCode.invalidIndex)
}

if before.currentIndex == index {
    exit(EXIT_SUCCESS)
}

let targetSpaceID = before.spaceIDs[index - 1]
let result = CGSManagedDisplaySetCurrentSpace(CGSMainConnectionID(), before.displayIdentifier as CFString, targetSpaceID)
guard result == .success else {
    exit(ExitCode.switchFailed)
}

exit(confirmedSwitch(to: index) ? EXIT_SUCCESS : ExitCode.confirmationFailed)
