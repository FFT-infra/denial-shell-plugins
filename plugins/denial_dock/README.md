# Denial Dock

A modular floating dock plugin for [Denial](https://github.com/denialwm/denial), combining smootherstep wave magnification, interactive live window previews, minimized window tiles, folder stacks with rich file thumbnails, and smart auto-hide.

## Features

- **Wave Magnification & Multi-Edge Placement**:
  - Floats along the bottom, left, or right screen edges with adjustable distance from the screen edge (`floatingMarginOverride`; legacy `edgeDistance` is also accepted). When `avoidReservedEdge` is enabled, only a system panel occupying the same edge on the same display offsets the dock.
  - Icons scale smoothly with real layout displacement so neighbours part cleanly without overlapping. On a bottom dock, the area between the capsule and the bottom screen edge keeps the dock open and magnifies the icons above the pointer all the way to the screen edge. Divider bars support pointer resizing with 1 px steps.
- **Structured Dock Sections & Gestures**:
  - Organizes applications cleanly into Launcher, Pinned Apps, Running Apps, Recent Applications (quit-persisted slot model), App Groups, Pinned Folders & Files, Minimized Windows (up to 6 live aspect-ratio thumbnails beside the Trash), and Trash—separated automatically by hairline dividers when neighbouring sections are non-empty.
  - Supports click-to-minimize / cycle / previews / raise, customizable middle-click and wheel actions, primary-drag reordering and tear-off removal, launch bounce/pulse feedback, Unity `LauncherEntry` progress & attention badges, desktop actions, unread notification counts, audio-playing indicators, and `Activates dock item 1–9` global hotkeys.
- **Window Previews & Context Menus**:
  - Choose between horizontal thumbnail card rows or vertical anchored stack lists with hover window dimming/focusing and per-window close buttons.
  - Application right-click / touch long-press menus list open windows, per-app recent documents parsed asynchronously from `~/.local/share/recently-used.xbel`, Dock options (pin/unpin, minimize, close, open new window). Minimized window tiles also support restore, close, and in-place earlier/later reordering.
- **Folder Stacks, Single-File Pins & Sandboxed Thumbnails**:
  - Pin folders or individual files via the built-in browser; customize view mode (`Auto`, `Fan`, `Grid`, `List`), sort mode (`Added`, `Modified`, `Name`, `Kind`, `Manual`), and custom order.
  - Grid mode supports in-place subfolder drill-down with Back navigation and opening the active directory in the system file manager; Fan mode curves rows cleanly with crisp natural-aspect previews and adaptive pill width.
  - Generates thumbnails asynchronously in sandboxed `bwrap` jobs via system `.thumbnailer` descriptors, `ffmpeg` (video), `mutool`/`gs` (PDF), and text/code mini-previews with shared freedesktop cache lookup and negative failure memory.
- **Smart Auto-Hide & Visual Integration**:
  - Choose `Always`, `Smart` (retracts when floating/active/maximized windows touch the dock strip; resting the pointer on the last logical pixel at the bottom edge reveals it after `revealDelayMs`, while touch/stylus input taps or swipes from the edge), or `Persistent` auto-hide.
  - Shares `denial_shell_kit` look presets, surface materials, Liquid Glass refraction/tint, icon filtering modes, and motion clock speed with `denial_topbar`.

Settings live in `~/.config/denial/plugins/denial_dock.json`; shared shell kit styling lives beside it in `denial_shell_kit.json`.

## Requirements

- Denial 0.6.8+ / Flutter 3.47.5 / Dart 3.13 plugin runtime.
- `denial_dock` provides `ShellWorkArea` to reserve its active edge alongside `denial_topbar` under Denial's multi-plugin work-area collection.
- Optional runtime utilities for folder/file features: `bwrap` (sandboxed thumbnail generation), `ffmpeg` (video covers), `mutool` or `gs` / `papers-thumbnailer` (PDF previews), `xdg-open` / `gio`.

## Install

```sh
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_dock
denial-plugins apply
```

Use `denial-plugins undo` to revert to the previous configuration.

## Development

```sh
cd plugins/denial_dock
dart format --output=none --set-exit-if-changed lib test
dart analyze lib test
for test in test/*_test.dart; do dart run "$test" || exit 1; done
```

## License

GPL-3.0-or-later. See [LICENSE](LICENSE) and [LICENSES/GPL-3.0-only.txt](../../LICENSES/GPL-3.0-only.txt).

[中文说明](README.zh-CN.md)
