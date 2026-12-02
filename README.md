# Denial Shell Plugins

Modular desktop shell plugins for [Denial](https://github.com/denialwm/denial), providing a macOS-inspired Menu Bar, Dynamic Island, Control Centre, Notification Centre & Widgets, Workspace Overview, and a wave-magnified Dock.

Each plugin is an independent Dart package backed by a shared UI/look kit, so you can install either plugin alone or run both together as one cohesive desktop shell.

| Package | Path | Purpose |
| --- | --- | --- |
| `denial_topbar` | [`plugins/denial_topbar`](plugins/denial_topbar) | Configurable Menu Bar (all four edges, floating/attached), Dynamic Island with live activities, modular Liquid Glass Control Centre with two-column gallery, Notification Centre & interactive Widgets, and Workspace Overview. |
| `denial_dock` | [`plugins/denial_dock`](plugins/denial_dock) | Floating Dock with smootherstep wave magnification, window previews & stack switcher, minimized window live thumbnails, pinned/running/recents slots, folder stacks (Fan/Grid/List with thumbnails), file pins, and smart auto-hide. |
| `denial_shell_kit` | [`packages/denial_shell_kit`](packages/denial_shell_kit) | Shared kit: 5 surface material modes (Follow System, Liquid Glass, Glass, Blur, Solid), adaptive presets & Look Studio, single-clock motion springs, popup/dialog layer manager, declarative Custom Module Studio, and shared storage. |

`plugins.yaml` lists the installable plugins for Denial's Plugin Manager.

## Shared Architecture

Both plugins run inside Denial's shell process and share `denial_shell_kit`, so look, material, scale, and motion changes synchronize live across the entire desktop:

- **Native work area ownership**: `denial_topbar` provides `ShellWorkArea` on whichever edge it occupies (Denial allows one provider per edge), and `denial_dock` provides `DockWorkArea` while automatically avoiding the bar's edge (`avoidReservedEdge`).
- **Shared configuration**: Appearance presets, palette tokens, surface material overrides, Liquid Glass parameters, custom declarative modules, and motion speed live in `~/.config/denial/plugins/denial_shell_kit.json`. Per-plugin layout and feature toggles stay in `denial_topbar.json` and `denial_dock.json`.
- **Modular presets without lock-in**: Built-in presets apply cohesive geometry, chrome, and palette tokens while leaving every module toggle, slider style, Control Centre layout, and Custom Module Studio building block independently customizable.

## Install

```sh
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_topbar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_dock
denial-plugins apply
```

Because `denial_topbar` provides `ShellWorkArea`, remove Denial's built-in top bar before applying:

```sh
denial-plugins remove denial_top_bar
```

Use `denial-plugins undo` at any time to revert to your previous plugin selection.

## Local IPC Control

`denial_topbar` exposes a zero-polling Unix domain socket at `$XDG_RUNTIME_DIR/denial-shell.sock` (and a drop-in command file at `~/.config/denial/plugins/denial_shell.ipc`) so keybindings and scripts can drive any registered shell action:

```sh
# Query status or list all registered actions
printf 'status\n' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/denial-shell.sock"
printf 'list-actions\n' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/denial-shell.sock"

# Trigger actions, presets, panels, or Live Desktop Edit Mode
printf 'action panel.control_center\n' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/denial-shell.sock"
printf 'preset mac\n' > ~/.config/denial/plugins/denial_shell.ipc
printf 'editmode toggle\n' > ~/.config/denial/plugins/denial_shell.ipc
```

## Documentation

- Top Bar: [English](plugins/denial_topbar/README.md) · [中文](plugins/denial_topbar/README.zh-CN.md)
- Dock: [English](plugins/denial_dock/README.md) · [中文](plugins/denial_dock/README.zh-CN.md)
- Overview in Chinese: [README.zh-CN.md](README.zh-CN.md)

## License

GPL-3.0-or-later. See [LICENSE](LICENSE) and [LICENSES/GPL-3.0-only.txt](LICENSES/GPL-3.0-only.txt).
