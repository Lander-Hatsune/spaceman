import AppKit
import ApplicationServices
import Foundation

final class AccessibilityPermissionManager: ObservableObject {
    @Published private(set) var isTrusted: Bool

    private let defaults: UserDefaults
    private let didRequestPromptKey = "didRequestAccessibilityPrompt"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.isTrusted = AXIsProcessTrusted()
    }

    @discardableResult
    func refresh() -> Bool {
        let trusted = AXIsProcessTrusted()
        if trusted != isTrusted {
            isTrusted = trusted
        }
        return trusted
    }

    func requestPermissionOnFirstLaunch() {
        guard !refresh() else {
            return
        }
        guard !defaults.bool(forKey: didRequestPromptKey) else {
            return
        }

        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [promptKey: true] as CFDictionary
        isTrusted = AXIsProcessTrustedWithOptions(options)
        defaults.set(true, forKey: didRequestPromptKey)
    }

    func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }
}
