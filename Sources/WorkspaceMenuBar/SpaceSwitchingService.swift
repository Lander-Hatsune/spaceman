import AppKit
import ApplicationServices
import Foundation

@_silgen_name("CGSMainConnectionID")
private func SwitcherCGSMainConnectionID() -> Int32

@_silgen_name("CGSCopyWindowsWithOptionsAndTags")
private func CGSCopyWindowsWithOptionsAndTags(
    _ connection: Int32,
    _ owner: UInt32,
    _ spaces: CFArray,
    _ options: UInt32,
    _ setTags: UnsafeMutablePointer<UInt64>,
    _ clearTags: UnsafeMutablePointer<UInt64>
) -> CFArray?

final class SpaceSwitchingService {
    private let permissionManager: AccessibilityPermissionManager
    private let configurationReader: SpaceConfigurationReader

    init(permissionManager: AccessibilityPermissionManager, configurationReader: SpaceConfigurationReader = SpaceConfigurationReader()) {
        self.permissionManager = permissionManager
        self.configurationReader = configurationReader
    }

    func switchToWorkspace(index: Int) throws {
        if try switchUsingHelper(index: index) {
            return
        }
        throw AutomationError.workspaceSwitchFailed(index)
    }

    func switchUsingKeyboardShortcut(index: Int) -> Bool {
        guard index >= 1, index <= 9,
              let snapshot = configurationReader.snapshot(),
              snapshot.spaceIDs.indices.contains(index - 1) else {
            return false
        }

        if snapshot.currentIndex == index {
            return true
        }

        postKey(Self.numberKeyCodes[index - 1], flags: .maskControl)

        let deadline = Date().addingTimeInterval(0.5)
        while Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))
            if configurationReader.snapshot()?.currentIndex == index {
                return true
            }
        }
        return false
    }

    private static let numberKeyCodes: [CGKeyCode] = [18, 19, 20, 21, 23, 22, 26, 28, 25]

    func openMissionControl() throws {
        guard permissionManager.refresh() else {
            throw AutomationError.accessibilityPermissionMissing
        }
        postKey(126, flags: .maskControl)
    }

    func closeMissionControl() {
        postKey(53, flags: [])
    }

    private func postKey(_ keyCode: CGKeyCode, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .combinedSessionState)
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        keyDown?.flags = flags
        keyUp?.flags = flags
        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)
    }

    private func switchUsingHelper(index: Int) throws -> Bool {
        guard let snapshot = configurationReader.snapshot(),
              snapshot.spaceIDs.indices.contains(index - 1) else {
            return false
        }

        if snapshot.currentIndex == index {
            return true
        }
        let targetSpaceID = snapshot.spaceIDs[index - 1]

        guard let helperURL = Bundle.main.executableURL?
            .deletingLastPathComponent()
            .appendingPathComponent("WorkspaceSwitcherHelper"),
              FileManager.default.isExecutableFile(atPath: helperURL.path) else {
            return false
        }

        let process = Process()
        process.executableURL = helperURL
        process.arguments = [String(index)]
        try process.run()

        let deadline = Date().addingTimeInterval(3)
        while process.isRunning && Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
        if process.isRunning {
            process.terminate()
            return false
        }

        guard process.terminationStatus == EXIT_SUCCESS else {
            return false
        }
        activateFrontmostApplication(onSpaceID: targetSpaceID)
        return true
    }

    private func activateFrontmostApplication(onSpaceID spaceID: UInt64) {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let deadline = Date().addingTimeInterval(0.5)

        while Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))

            let targetWindowIDs = Set(windowIDs(onSpaceID: spaceID))
            guard !targetWindowIDs.isEmpty,
                  let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
                continue
            }

            for window in windows {
                guard let windowID = (window[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                      targetWindowIDs.contains(windowID),
                      (window[kCGWindowLayer as String] as? Int ?? 0) == 0,
                      let pid = window[kCGWindowOwnerPID as String] as? pid_t,
                      pid != ownPID,
                      let bounds = window[kCGWindowBounds as String] as? [String: Any],
                      let width = bounds["Width"] as? CGFloat,
                      let height = bounds["Height"] as? CGFloat,
                      width * height > 10_000,
                      let app = NSRunningApplication(processIdentifier: pid),
                      app.activationPolicy == .regular,
                      !Self.ignoredOwners.contains(window[kCGWindowOwnerName as String] as? String ?? "") else {
                    continue
                }

                if permissionManager.refresh() {
                    let axApp = AXUIElementCreateApplication(pid)
                    AXUIElementSetAttributeValue(axApp, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
                    AXUIElementPerformAction(axApp, kAXRaiseAction as CFString)
                }
                app.activate(options: [.activateAllWindows])
                waitForFrontmostApplication(pid: pid)
                return
            }
        }
    }

    private func waitForFrontmostApplication(pid: pid_t) {
        let deadline = Date().addingTimeInterval(0.8)
        while Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == pid {
                return
            }
        }
    }

    private func windowIDs(onSpaceID spaceID: UInt64) -> [UInt32] {
        let spaces = [NSNumber(value: spaceID)] as CFArray
        var setTags: UInt64 = 0
        var clearTags: UInt64 = 0x4000_0000_00
        guard let windows = CGSCopyWindowsWithOptionsAndTags(
            SwitcherCGSMainConnectionID(),
            0,
            spaces,
            2,
            &setTags,
            &clearTags
        ) as? [NSNumber] else {
            return []
        }
        return windows.map(\.uint32Value)
    }

    private static let ignoredOwners: Set<String> = [
        "Dock",
        "SystemUIServer",
        "Control Center",
        "Notification Center",
        "Spaceman",
        "Window Server"
    ]
}
