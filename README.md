# Workspace Manager

Workspace Manager is a native macOS 14+ menu-bar app for keeping your own names, emoji, and colors for macOS Desktops / Spaces. It does not modify macOS internal Space names.

## Build

```sh
make build
```

The build creates and signs:

```text
build/WorkspaceManager.app
```

`make build` creates a local self-signed code-signing identity under `.codesign/` and reuses it for later builds. This keeps macOS Accessibility/TCC authorization stable across rebuilds. If you previously granted permission to an ad-hoc signed build, remove or toggle the old WorkspaceManager entry once after rebuilding with the stable local identity.

Run the unit tests:

```sh
make test
```

## Run and Install

Run from the build directory:

```sh
make run
```

Install to `/Applications`:

```sh
make install
```

Clean generated output:

```sh
make clean
```

## Required Permissions

Workspace Manager runs as `LSUIElement`, so it appears only in the menu bar and has no Dock icon.

On first launch, macOS may prompt for Accessibility permission. You can also open it from:

```text
System Settings > Privacy & Security > Accessibility
```

Accessibility permission is required for:

- opening Mission Control
- adding or deleting Spaces through Mission Control
- Mission Control overlay detection
- focus restoration after Space switching
- global shortcuts that perform automation

If permission is missing, the app keeps persistence, naming, switching, resync, settings, and quit actions available where the live Spaces snapshot is available, but disables Mission Control automation menu items and shows a permission explanation.

## Features

- Persistent workspace list with index, name, optional emoji, and optional color.
- Menu-bar title styles: icon only, current workspace name, or index plus current workspace name.
- Menu actions for switching, renaming, adding, deleting, resyncing, settings, and quit.
- Settings window for workspace labels, emoji, colors, overlay toggle, title style, shortcuts, resync, and Accessibility status.
- Mission Control overlay using transparent, borderless, non-activating `NSPanel` windows.
- Configurable global shortcuts using strings such as `control+option+1`, `control+option+r`, and `control+option+m`.
- Unit coverage for workspace persistence, deletion renumbering, and resync behavior.

## Known Limitations

macOS does not provide a public API for enumerating, naming, reordering, creating, deleting, or identifying Spaces. This app intentionally avoids private Space-name modification and keeps its own labels.

Current workspace tracking is read from macOS' live Spaces snapshot when available. If macOS changes that private data shape in a future release, the app falls back to its persisted workspace list and resync behavior.

Switching to workspaces 1-9 uses the current system Spaces list and a signed helper executable inside the app bundle. The helper performs the actual Space switch outside menu tracking so the menu-bar process does not leave stale menus or overlays behind. Accessibility permission is used afterward, when available, to restore focus to a window on the destination Space.

Resync uses the live Spaces snapshot when available. Add and delete still use Mission Control Accessibility automation. Apple may change Mission Control's accessibility element labels between macOS releases or localizations, so add/delete are best effort.

The overlay is positioned near the top of each display and shown above Mission Control using non-activating panels. Multiple displays are supported by creating one overlay panel per visible screen, but exact placement can vary with Mission Control layout.

## Manual Test Checklist

- Build with `make build` and confirm `build/WorkspaceManager.app` is signed.
- Launch with `make run`; confirm no Dock icon appears.
- Grant Accessibility permission and refresh status in Settings.
- Rename the current workspace from the menu and confirm the menu-bar title updates.
- Rename several workspaces in Settings; quit and relaunch; confirm values persist.
- Change emoji and color in Settings; open Mission Control overlay; confirm labels render and current workspace is highlighted.
- Change menu-bar title style and confirm icon/name/index modes.
- Switch to workspaces 1-9 from the menu and configured shortcuts.
- Add a Space from the menu, then resync and confirm the new default workspace appears.
- Delete the current Space from the menu, then resync and confirm the list shrinks without crashing.
- Add/delete/reorder Spaces manually in Mission Control, run Resync, and confirm existing names are preserved by index where possible.
- Remove Accessibility permission and relaunch; confirm automation actions are disabled and the app does not crash.
