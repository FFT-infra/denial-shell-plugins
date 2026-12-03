# Denial Shell

A unified, modular desktop shell plugin for [Denial](https://github.com/denialwm/denial) featuring a macOS Tahoe-inspired Menu Bar, Dynamic Island, Liquid Glass Control Centre, Notification Centre & Widgets, Workspace Overview, Wave-Magnified Dock, Declarative Preset Packs, and Shell Studio.

Externally distributed as a **single cohesive Denial plugin** (`plugins/denial_shell`); internally structured as **strictly layered Dart packages** with zero circular dependencies and automated architecture enforcement.

## Highlights

- **macOS Tahoe Golden Baseline (`mac` preset)**: Continuous Clear-to-Tinted Liquid Glass optics, menu bar with inline tray fold & quick search, spring-calibrated Dynamic Island, Control Centre, Notification Centre & Widgets, and smootherstep wave Dock with folder stacks and live previews.
- **Unified Declarative Module Engine**: Built-in modules, Control Centre / Notification Centre preset packs (Windows 11, GNOME, Plasma, HyprPanel, Material, Noctalia, Caelestia, Ax-Shell, Omarchy, COSMIC, Cutefish), and user-authored modules share one schema, renderer, look-token system, live telemetry bus, and action registry.
- **Shell Studio**: One unified searchable settings & customization studio covering Presets & Appearance (with continuous Liquid Glass slider), Look Studio, WYSIWYG Module Studio (with one-click cloning of any built-in module or preset panel), Live Desktop Edit Mode, and Actions / Event Hooks / IPC Automation.
- **Single-Plugin Simplicity**: Top Bar, Dock, multi-edge `ShellWorkArea` reservations, and all keyboard `ShellAction`s ship together in `plugins/denial_shell` with seamless state synchronization.

## Repository Layout

| Layer | Package | Path | Responsibility |
| --- | --- | --- | --- |
| 1 | `denial_design` | [`packages/denial_design`](packages/denial_design) | Design tokens, `KitLook`, `KitStyle`, `KitGlass`, shaders, springs/motion, vendored `CupertinoIcons` & `Inter` fonts, `KitControls`, `TileGrid`, and Shell Settings window chrome. |
| 2 | `denial_services` | [`packages/denial_services`](packages/denial_services) | Headless Linux & Denial services: system telemetry, caffeine, night light, clipboard, Wi-Fi/hotspot, PipeWire audio spectrum, media art, action registry (`kitActions`), event hooks, and Unix-socket IPC. |
| 3 | `denial_module_engine` | [`packages/denial_module_engine`](packages/denial_module_engine) | Pure-Dart `ShellModule` schema, template/expression evaluator, blueprints, native renderer (`KitModRenderer`), native atom protocol, declarative `PresetPanelPacks`, `ShellPreset`, and surface coordination. |
| 4 | `denial_studio_ui` | [`packages/denial_studio_ui`](packages/denial_studio_ui) | Unified Shell Studio: WYSIWYG Module Studio, Built-in Panel Cloner, and Actions / Event Hooks / IPC Automation page. |
| 4 | `denial_topbar_ui` | [`packages/denial_topbar_ui`](packages/denial_topbar_ui) | Menu Bar, Tray Fold & Search, Dynamic Island, Control Centre, Notification Centre, Widgets, Workspace Overview, first-class skin-aware atoms, and Appearance / Look / Bar settings. |
| 4 | `denial_dock_ui` | [`packages/denial_dock_ui`](packages/denial_dock_ui) | Floating Dock / taskbar surface, wave magnification, folder stacks (Fan/Grid/List), window previews, and Dock settings. |
| 5 | `denial_shell` | [`plugins/denial_shell`](plugins/denial_shell) | Thin Denial `@Plugin()` entrypoint exporting `ShellSurface`, `ShellWorkArea`, and `ShellAction` providers. |

[`plugins.yaml`](plugins.yaml) declares the installable plugin catalog entry (`schema: 1`) for Denial's Plugin Manager.

## Install

Because `denial_shell` provides `ShellWorkArea` for the top bar edge, disable Denial's built-in `denial_top_bar` before applying:

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

If upgrading from the legacy dual-plugin layout (`denial_topbar` + `denial_dock`), remove the old entries first (existing user preferences in `~/.config/denial/plugins/` are preserved and migrated automatically):

```sh
denial-plugins remove denial_topbar denial_dock denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

Use `denial-plugins undo` at any time to roll back to your previous plugin set.

## Configuration & Local IPC

- **Shared Shell Config**: `~/.config/denial/plugins/denial_shell_kit.json` (presets, looks, Liquid Glass optics, declarative modules, event hooks, context-menu actions, UI scale).
- **Surface Preferences**: `~/.config/denial/plugins/denial_topbar.json` and `denial_dock.json` (bar & dock geometry, zones, tray fold rules, pinned items).
- **Local IPC Socket**: `$XDG_RUNTIME_DIR/denial-shell.sock` (plus drop-in command file `~/.config/denial/plugins/denial_shell.ipc`):

```sh
# Query status or list all registered actions
printf 'status\n' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/denial-shell.sock"
printf 'list-actions\n' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/denial-shell.sock"

# Trigger actions, switch presets, or toggle Live Desktop Edit Mode
printf 'action panel.control_center\n' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/denial-shell.sock"
printf 'preset mac\n' > ~/.config/denial/plugins/denial_shell.ipc
printf 'editmode toggle\n' > ~/.config/denial/plugins/denial_shell.ipc
```

## Development & Verification

```sh
# 1. Automated architecture, dependency-layer, and privacy guard
dart tools/check_arch.dart

# 2. Static analysis across every internal package and plugin
for d in packages/* plugins/*; do
  (cd "$d" && dart analyze lib $([ -d test ] && echo test))
done

# 3. Pure-Dart unit test suite (runs in seconds without a Wayland display)
for d in packages/*; do
  [ -d "$d/test" ] || continue
  for t in "$d"/test/*_test.dart; do (cd "$d" && dart "$t"); done
done
```

## Documentation

- Architecture & Layer Contracts: [ARCHITECTURE.md](ARCHITECTURE.md)
- Plugin Reference: [English](plugins/denial_shell/README.md) · [中文](plugins/denial_shell/README.zh-CN.md)
- 中文总览: [README.zh-CN.md](README.zh-CN.md)

## License

GPL-3.0-or-later. See [LICENSE](LICENSE) and [LICENSES/GPL-3.0-only.txt](LICENSES/GPL-3.0-only.txt).
