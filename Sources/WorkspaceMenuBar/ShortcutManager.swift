import AppKit
import Carbon.HIToolbox
import Combine
import Foundation
import WorkspaceCore

@MainActor
final class ShortcutManager {
    private let store: WorkspaceStore
    private let manager: WorkspaceManager
    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var idToAction: [UInt32: ShortcutAction] = [:]
    private var actionShortcuts: [ShortcutAction: ParsedShortcut] = [:]
    private var cancellables: Set<AnyCancellable> = []
    private var eventHandler: EventHandlerRef?
    private var localMonitor: Any?
    private var globalMonitor: Any?
    private var lastHandledAt: Date = .distantPast

    init(store: WorkspaceStore, manager: WorkspaceManager) {
        self.store = store
        self.manager = manager
        installEventHandler()
        installEventMonitors()
        registerAll()

        store.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.registerAll()
                }
            }
            .store(in: &cancellables)
    }

    private func installEventHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPointer = Unmanaged.passUnretained(self).toOpaque()

        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else {
                    return noErr
                }

                let manager = Unmanaged<ShortcutManager>.fromOpaque(userData).takeUnretainedValue()
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )

                if status == noErr {
                    Task { @MainActor in
                        manager.handleHotKey(id: hotKeyID.id)
                    }
                }
                return noErr
            },
            1,
            &eventType,
            selfPointer,
            &eventHandler
        )
    }

    private func registerAll() {
        unregisterAll()

        var nextID: UInt32 = 1
        for action in ShortcutAction.allCases {
            guard let shortcut = store.settings.shortcuts[action]?.nilIfBlank,
                  let parsed = ShortcutParser.parse(shortcut) else {
                continue
            }
            actionShortcuts[action] = parsed

            var hotKeyRef: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: fourCharCode("WSPM"), id: nextID)
            let status = RegisterEventHotKey(
                UInt32(parsed.keyCode),
                parsed.carbonModifiers,
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &hotKeyRef
            )

            if status == noErr {
                hotKeyRefs.append(hotKeyRef)
                idToAction[nextID] = action
                nextID += 1
            }
        }
    }

    private func unregisterAll() {
        for ref in hotKeyRefs {
            if let ref {
                UnregisterEventHotKey(ref)
            }
        }
        hotKeyRefs.removeAll()
        idToAction.removeAll()
        actionShortcuts.removeAll()
    }

    private func handleHotKey(id: UInt32) {
        guard let action = idToAction[id] else {
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            self?.handle(action: action)
        }
    }

    private func handle(event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard let action = actionShortcuts.first(where: { _, shortcut in
            shortcut.keyCode == event.keyCode && shortcut.eventModifiers == modifiers
        })?.key else {
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            self?.handle(action: action)
        }
    }

    private func handle(action: ShortcutAction) {
        let now = Date()
        guard now.timeIntervalSince(lastHandledAt) > 0.25 else {
            return
        }
        lastHandledAt = now

        if let index = action.workspaceIndex {
            manager.switchToWorkspace(index: index)
            return
        }

        switch action {
        case .renameCurrentWorkspace:
            manager.renameCurrentWorkspace()
        case .openMissionControl:
            manager.openMissionControl()
        case .resyncWorkspaces:
            manager.resyncWorkspaces()
        default:
            break
        }
    }

    private func fourCharCode(_ value: String) -> OSType {
        value.utf8.reduce(0) { ($0 << 8) + OSType($1) }
    }

    private func installEventMonitors() {
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            Task { @MainActor in
                self?.handle(event: event)
            }
            return event
        }

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            Task { @MainActor in
                self?.handle(event: event)
            }
        }
    }
}

private struct ParsedShortcut {
    let keyCode: CGKeyCode
    let carbonModifiers: UInt32
    let eventModifiers: NSEvent.ModifierFlags
}

private enum ShortcutParser {
    static func parse(_ rawValue: String) -> ParsedShortcut? {
        let parts = rawValue
            .lowercased()
            .replacingOccurrences(of: " ", with: "")
            .split(separator: "+")
            .map(String.init)

        guard let key = parts.last, let keyCode = keyCodes[key] else {
            return nil
        }

        var modifiers: UInt32 = 0
        var eventModifiers: NSEvent.ModifierFlags = []
        for part in parts.dropLast() {
            switch part {
            case "cmd", "command":
                modifiers |= UInt32(cmdKey)
                eventModifiers.insert(.command)
            case "ctrl", "control":
                modifiers |= UInt32(controlKey)
                eventModifiers.insert(.control)
            case "opt", "option", "alt":
                modifiers |= UInt32(optionKey)
                eventModifiers.insert(.option)
            case "shift":
                modifiers |= UInt32(shiftKey)
                eventModifiers.insert(.shift)
            default:
                return nil
            }
        }

        guard modifiers != 0 else {
            return nil
        }

        return ParsedShortcut(keyCode: keyCode, carbonModifiers: modifiers, eventModifiers: eventModifiers)
    }

    private static let keyCodes: [String: CGKeyCode] = [
        "1": 18,
        "2": 19,
        "3": 20,
        "4": 21,
        "5": 23,
        "6": 22,
        "7": 26,
        "8": 28,
        "9": 25,
        "0": 29,
        "a": 0,
        "s": 1,
        "d": 2,
        "f": 3,
        "h": 4,
        "g": 5,
        "z": 6,
        "x": 7,
        "c": 8,
        "v": 9,
        "b": 11,
        "q": 12,
        "w": 13,
        "e": 14,
        "r": 15,
        "y": 16,
        "t": 17,
        "o": 31,
        "u": 32,
        "i": 34,
        "p": 35,
        "l": 37,
        "j": 38,
        "k": 40,
        "n": 45,
        "m": 46
    ]
}
