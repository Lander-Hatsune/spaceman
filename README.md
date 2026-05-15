# Spaceman

A macOS 14+ menu-bar app that gives your Desktops / Spaces custom names.

## Features

- Name each desktop and persist across restarts
- Menu-bar title shows the current desktop name (name only or index + name)
- Switch desktops from the menu
- Add desktops and resync the workspace list from the menu
- Mission Control overlay: display custom names on desktop thumbnails (dark pill / text only / glass styles)
- Configurable global shortcuts for rename, open Mission Control, and resync

## Build & Install

```sh
make build       # → build/Spaceman.app (auto local-signed)
make run         # build and launch
make install     # copy to /Applications
make test        # run unit tests
make clean       # remove build artifacts
```

## Permissions

On first launch macOS will prompt for **Accessibility** permission (System Settings > Privacy & Security > Accessibility).

Required for Mission Control automation, overlay detection, focus restoration after switching, and global shortcuts. Without it, naming and basic switching still work.

## Known Limitations

- macOS has no public API for managing Spaces — this app maintains its own labels without modifying system internals.
- Add / delete desktops relies on Mission Control accessibility elements, which Apple may change across versions or locales.
- Overlay positioning may vary with Mission Control layout.
