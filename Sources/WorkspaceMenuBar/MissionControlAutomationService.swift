import AppKit
import ApplicationServices
import Foundation

final class MissionControlAutomationService {
    private let permissionManager: AccessibilityPermissionManager
    private let switchingService: SpaceSwitchingService
    private let configurationReader: SpaceConfigurationReader

    init(
        permissionManager: AccessibilityPermissionManager,
        switchingService: SpaceSwitchingService,
        configurationReader: SpaceConfigurationReader = SpaceConfigurationReader()
    ) {
        self.permissionManager = permissionManager
        self.switchingService = switchingService
        self.configurationReader = configurationReader
    }

    func openMissionControl() throws {
        guard permissionManager.refresh() else {
            throw AutomationError.accessibilityPermissionMissing
        }

        guard !isMissionControlVisible() else {
            return
        }

        try switchingService.openMissionControl()
        waitForMissionControlTransition()
        guard !isMissionControlVisible() else {
            return
        }

        let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
        _ = NSWorkspace.shared.open(url)
        waitForMissionControlTransition()
        guard !isMissionControlVisible() else {
            return
        }

        DistributedNotificationCenter.default().post(name: Notification.Name("com.apple.expose.awake"), object: nil)
        waitForMissionControlTransition()
    }

    func switchToWorkspace(index: Int) throws {
        guard permissionManager.refresh() else {
            throw AutomationError.accessibilityPermissionMissing
        }
        guard index > 0 else {
            throw AutomationError.workspaceSwitchFailed(index)
        }
        if configurationReader.snapshot()?.currentIndex == index {
            return
        }

        try openMissionControl()

        guard let button = desktopButton(for: index) else {
            switchingService.closeMissionControl()
            throw AutomationError.missionControlElementNotFound("desktop \(index)")
        }

        AXUIElementPerformAction(button.element, kAXPressAction as CFString)
        guard waitForCurrentWorkspace(index: index) else {
            throw AutomationError.workspaceSwitchFailed(index)
        }
    }

    func addWorkspace() throws {
        guard permissionManager.refresh() else {
            throw AutomationError.accessibilityPermissionMissing
        }

        try openMissionControl()

        guard let button = findFirstElement(where: { node in
            node.role.localizedCaseInsensitiveContains("button")
                && node.accessibleText.containsAny(Self.addSpaceLabels)
        }) else {
            throw AutomationError.missionControlElementNotFound("the add desktop button")
        }

        AXUIElementPerformAction(button.element, kAXPressAction as CFString)
    }

    func detectedSpaceCount() -> Int? {
        if let snapshot = detectedSpaceSnapshot() {
            return snapshot.count
        }
        return nil
    }

    func detectedSpaceSnapshot() -> SpaceConfigurationSnapshot? {
        if let snapshot = configurationReader.snapshot() {
            return snapshot
        }

        guard permissionManager.refresh() else {
            return nil
        }

        do {
            try openMissionControl()
            let labels = desktopLabels()
            let count = labels.count
            switchingService.closeMissionControl()
            if count > 0 {
                return SpaceConfigurationSnapshot(count: count, currentIndex: 1, displayIdentifier: "Main", spaceIDs: [])
            }
        } catch {
            switchingService.closeMissionControl()
        }

        return nil
    }

    private static let dockOwnerNames: Set<String> = ["Dock", "程序坞"]

    func isMissionControlVisible() -> Bool {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
            return false
        }

        var dockPositiveLayerCount = 0
        for info in windows {
            let owner = info[kCGWindowOwnerName as String] as? String ?? ""
            guard Self.dockOwnerNames.contains(owner) else { continue }

            if let name = info[kCGWindowName as String] as? String,
               name.containsAny(Self.missionControlWindowLabels) {
                return true
            }

            let layer = info[kCGWindowLayer as String] as? Int ?? Int.min
            if layer >= 0 {
                dockPositiveLayerCount += 1
            }
        }

        // Idle: 0 Dock windows at positive layers. MC open: 9+.
        return dockPositiveLayerCount > 2
    }

    func spaceBarFrames() -> [CGRect] {
        guard permissionManager.refresh() else {
            return []
        }

        return allNodes().compactMap { node -> CGRect? in
            guard node.accessibleText.containsAny(Self.spaceBarLabels) else {
                return nil
            }
            return node.frame
        }
    }

    private func desktopLabels() -> Set<String> {
        let pattern = #"^(Desktop|Space|桌面|空间)\s*\d+$"#
        return Set(allNodes().compactMap { node in
            let text = node.accessibleText
            guard text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil else {
                return nil
            }
            return text
        })
    }

    private func desktopButton(for index: Int) -> AXNode? {
        let labels = [
            "desktop\(index)",
            "desktop \(index)",
            "space\(index)",
            "space \(index)",
            "桌面\(index)",
            "桌面 \(index)",
            "空间\(index)",
            "空间 \(index)"
        ].map(normalizedDesktopLabel)

        return findFirstNode { node in
            guard node.role.localizedCaseInsensitiveContains("button") else {
                return false
            }
            let text = normalizedDesktopLabel(node.accessibleText)
            return labels.contains { text.contains($0) }
        }
    }

    private func normalizedDesktopLabel(_ text: String) -> String {
        text
            .lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "“", with: "")
            .replacingOccurrences(of: "”", with: "")
            .replacingOccurrences(of: "\"", with: "")
    }

    private func waitForCurrentWorkspace(index: Int) -> Bool {
        let deadline = Date().addingTimeInterval(2.0)
        while Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.08))
            if configurationReader.snapshot()?.currentIndex == index {
                return true
            }
        }
        return false
    }

    private func waitForMissionControlTransition() {
        let deadline = Date().addingTimeInterval(0.5)
        while Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))
            if isMissionControlVisible() {
                return
            }
        }
    }

    private func findFirstElement(where predicate: (AXNode) -> Bool) -> AXNode? {
        findFirstNode(where: predicate)
    }

    private func findFirstNode(where predicate: (AXNode) -> Bool) -> AXNode? {
        guard let dock = dockApplicationElement() else {
            return nil
        }
        var visited = Set<UInt>()
        return traverseFirst(element: dock, visited: &visited, predicate: predicate)
    }

    private func allNodes() -> [AXNode] {
        guard let dock = dockApplicationElement() else {
            return []
        }

        var visited = Set<UInt>()
        var nodes: [AXNode] = []
        traverse(element: dock, visited: &visited, nodes: &nodes)
        return nodes
    }

    private func dockApplicationElement() -> AXUIElement? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            return nil
        }
        return AXUIElementCreateApplication(dock.processIdentifier)
    }

    private func traverse(element: AXUIElement, visited: inout Set<UInt>, nodes: inout [AXNode]) {
        let key = CFHash(element)
        guard !visited.contains(key) else {
            return
        }
        visited.insert(key)

        let node = AXNode(element: element)
        nodes.append(node)

        for attribute in [kAXChildrenAttribute, kAXVisibleChildrenAttribute] {
            guard let children = copyAttribute(element, attribute) as? [AXUIElement] else {
                continue
            }
            for child in children {
                traverse(element: child, visited: &visited, nodes: &nodes)
            }
        }
    }

    private func traverseFirst(element: AXUIElement, visited: inout Set<UInt>, predicate: (AXNode) -> Bool) -> AXNode? {
        let key = CFHash(element)
        guard !visited.contains(key) else {
            return nil
        }
        visited.insert(key)

        let node = AXNode(element: element)
        if predicate(node) {
            return node
        }

        for attribute in [kAXChildrenAttribute, kAXVisibleChildrenAttribute] {
            guard let children = copyAttribute(element, attribute) as? [AXUIElement] else {
                continue
            }
            for child in children {
                if let found = traverseFirst(element: child, visited: &visited, predicate: predicate) {
                    return found
                }
            }
        }
        return nil
    }

    private func copyAttribute(_ element: AXUIElement, _ attribute: String) -> Any? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard result == .success else {
            return nil
        }
        return value
    }

    private static let addSpaceLabels = [
        "add desktop",
        "new desktop",
        "add space",
        "添加桌面",
        "新建桌面",
        "添加空间",
        "新建空间"
    ]

    private static let missionControlWindowLabels = [
        "Mission Control",
        "Desktop Bar",
        "Spaces",
        "调度中心",
        "桌面栏",
        "空间"
    ]

    private static let spaceBarLabels = [
        "desktop bar",
        "spaces bar",
        "mission control",
        "桌面栏",
        "空间栏",
        "调度中心"
    ]

    struct DesktopLabelFrame {
        let index: Int
        let frame: CGRect
    }

    func desktopLabelFrames() -> [DesktopLabelFrame] {
        let pattern = #"(?:Desktop|Space|桌面|空间)\s*(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return []
        }

        var byIndex: [Int: DesktopLabelFrame] = [:]

        for node in allNodes() {
            guard node.role.localizedCaseInsensitiveContains("button") else {
                continue
            }
            let text = node.accessibleText
            let range = NSRange(text.startIndex..., in: text)
            if let match = regex.firstMatch(in: text, options: [], range: range),
               let indexRange = Range(match.range(at: 1), in: text),
               let index = Int(text[indexRange]),
               let frame = node.frame {
                if let existing = byIndex[index] {
                    if frame.height > existing.frame.height {
                        byIndex[index] = DesktopLabelFrame(index: index, frame: frame)
                    }
                } else {
                    byIndex[index] = DesktopLabelFrame(index: index, frame: frame)
                }
            }
        }

        return Array(byIndex.values).sorted { $0.index < $1.index }
    }
}

private struct AXNode {
    let element: AXUIElement
    let role: String
    let title: String
    let description: String
    let value: String

    init(element: AXUIElement) {
        self.element = element
        self.role = Self.stringAttribute(element, kAXRoleAttribute)
        self.title = Self.stringAttribute(element, kAXTitleAttribute)
        self.description = Self.stringAttribute(element, kAXDescriptionAttribute)
        self.value = Self.stringAttribute(element, kAXValueAttribute)
    }

    var accessibleText: String {
        [role, title, description, value].filter { !$0.isEmpty }.joined(separator: " ")
    }

    var frame: CGRect? {
        Self.frameAttribute(element)
    }

    private static func stringAttribute(_ element: AXUIElement, _ attribute: String) -> String {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
            return ""
        }
        return value as? String ?? ""
    }

    private static func frameAttribute(_ element: AXUIElement) -> CGRect? {
        var positionRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let positionRef,
              let sizeRef,
              CFGetTypeID(positionRef) == AXValueGetTypeID(),
              CFGetTypeID(sizeRef) == AXValueGetTypeID() else {
            return nil
        }

        let positionValue = positionRef as! AXValue
        let sizeValue = sizeRef as! AXValue
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(positionValue, .cgPoint, &point),
              AXValueGetValue(sizeValue, .cgSize, &size) else {
            return nil
        }

        return CGRect(origin: point, size: size)
    }
}

private extension String {
    func containsAny(_ needles: [String]) -> Bool {
        needles.contains { localizedCaseInsensitiveContains($0) }
    }
}
