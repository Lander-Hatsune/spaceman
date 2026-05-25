# Switch HUD: Show Workspace Name on Desktop Switch

## Overview

Display the current workspace name briefly in the center of the screen when the user switches desktops via three-finger swipe or keyboard shortcut. Does not show when Mission Control is visible.

Optional feature, enabled by default.

## Architecture

### New file: `Sources/WorkspaceMenuBar/SwitchHUDController.swift`

A controller that manages a single NSPanel for showing workspace names on switch.

**Responsibilities:**
- Create and manage a centered NSPanel (borderless, non-activating, ignores mouse, screen-saver level, joins all spaces)
- Show the workspace name with a fade-in, hold 0.7s, then 0.3s fade-out
- On rapid successive switches: cancel pending dismiss timer, update text, restart timer
- Check `isMissionControlVisible()` before showing — suppress if MC is open

**Panel styling:**
- Reuses `store.settings.overlayStyle` (Dark Pill / Glass / Text Only)
- Reuses `store.settings.overlayFontSize` but doubled for screen-center readability
- Width: auto-sized to text + horizontal padding (~40pt each side)
- Height: auto-sized to font + vertical padding (~16pt each side)
- Position: centered on the main screen

### Settings change: `WorkspaceCore/Workspace.swift`

Add to `WorkspaceSettings`:
```swift
public var switchHUDEnabled: Bool  // default: true
```

### Settings UI: `SettingsView.swift`

Add a Toggle in the Display section:
```
Toggle("Show workspace name on switch", isOn: settingsBinding(\.switchHUDEnabled))
```

Placed after the existing "Mission Control Overlay" section, under a new "Switch HUD" sub-heading.

### Trigger: `WorkspaceManager.syncCurrentWorkspaceIndex()`

After `store.setCurrentIndex(snapshot.currentIndex)`, call:
```swift
switchHUDController.show(name: workspace.displayName)
```

The controller itself checks `switchHUDEnabled` and `isMissionControlVisible()` internally.

## Behavior Details

- **Timing:** Appear instantly (no fade-in needed), hold 0.7s, fade out over 0.3s
- **Rapid switching:** Each new switch resets the 0.7s timer and updates the displayed name
- **MC suppression:** If `automationService.isMissionControlVisible()` returns true, do not show
- **Multi-monitor:** Show on the main screen (where the menu bar is)

## Non-goals

- Per-HUD style/font settings independent from MC overlay
- Configurable duration (hardcoded for now)
- Showing on secondary monitors
