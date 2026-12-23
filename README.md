# Denial Shell

English | [简体中文](README.zh-CN.md)

Unified modular desktop shell plugin for [Denial](https://github.com/denialwm/denial). A single `denial_shell` plugin ships 8 native desktop environments (`mac`, Windows 11, GNOME Adwaita, KDE Plasma Breeze, Omarchy, COSMIC, Dux, and Noctalia) with full cross-desktop slot mix-and-match and zero idle overhead for inactive desktops. See [ARCHITECTURE.md](ARCHITECTURE.md) for the internal 5-layer package layout and automated enforcement.

## Requirements

- [Denial](https://github.com/denialwm/denial) `>= 0.7.0` (minimum `0.6.14`) with `denial-plugin-manager` installed (e.g. `sudo pacman -S denial-plugin-manager` on Arch-based distros, or `programs.denial.plugins.enable = true` on NixOS).
- Keep built-in `denial_desktop` enabled (`denial_shell` layers onto `denial_desktop` and does not replace `ShellApplication`).
- Remove built-in `denial_top_bar` to avoid duplicate top bars.
- **Window frames stay untouched by default**: `denial_shell` does not modify window borders and coexists with Denial's default frames or official `denial_window_frames`. Custom per-desktop frames are opt-in via `plugins/denial_shell_window_frames`.

## Install

### Option A: Denial Settings (GUI)

1. Open Denial **Settings -> Plugins -> Add plugin**.
2. Paste `https://github.com/FFT-infra/denial-shell-plugins.git` and click **Find plugins**.
3. Check `denial_shell` (leave `denial_shell_window_frames` unchecked unless you explicitly want custom window borders).
4. Disable `denial_top_bar`, keep `denial_desktop` enabled, then click **Apply**.

### Option B: CLI (Direct from GitHub)

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

### Option C: Local Clone

```sh
git clone https://github.com/FFT-infra/denial-shell-plugins.git
denial-plugins remove denial_top_bar
denial-plugins add ./denial-shell-plugins --path plugins/denial_shell
denial-plugins apply
```

### Optional: Custom Per-Desktop Window Frames

Omit this plugin to keep Denial's native window frames or official `denial_window_frames`. To opt in (remove `denial_window_frames` first if installed):

```sh
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell_window_frames
denial-plugins apply
```

> **Upgrading from earlier split plugins**: if you previously installed older split sub-plugins (such as `denial_topbar`, `denial_dock`, or standalone desktop-pack plugins), remove them first with `denial-plugins remove <name>`; all 8 desktops are now built directly into `denial_shell`.

Use `denial-plugins undo` at any time to roll back.

## Included Desktops

All 8 desktops live inside the single `denial_shell` plugin and switch live from Settings:

| Desktop | Preset ID | Highlights |
|---|---|---|
| macOS Liquid Glass | `mac` | Liquid Glass menu bar, Dynamic Island, Control & Notification Centres, Spotlight with Quick Look, Wave Dock, Stage Manager |
| Windows 11 Fluent 2 | `taskbar` | Bottom Fluent 2 taskbar, Start menu, Quick Settings, hover window previews, bottom-right Fluent banners, OSD |
| Dux Shell | `dux` | Floating capsule bar, 7-column Control Center, DDash, App Drawer, capsule Dock, notifications, OSD (also covers `material` / `dms`) |
| GNOME Adwaita | `gnome` | Solid 32px Activities bar, Quick Settings, centered Date & Notifications, Activities Overview, Adwaita Dash, top-center banners, OSD |
| KDE Plasma Breeze | `plasma` | Floating bottom panel, Task Manager, System Tray, Kickoff, KRunner, bottom-right Breeze banners, OSD |
| Omarchy | `omarchy` | Monospace Waybar, 10 official themes, Walker menu, sharp 0px Mako banners, OSD |
| Pop!_OS COSMIC | `cosmic` | Top system panel, Applets panel, Date & Notifications, Applications Library, dock, OSD |
| Noctalia / Capsule | `capsule` | Concave fused capsule bar, right-edge drawer, launcher, notifications, OSD |

## Optional Runtime Dependencies

Core desktop controls (volume, Bluetooth, Wi-Fi, power profiles, media, notifications, brightness, wallpaper, launcher, windows) use Denial SDK APIs directly. The following external utilities enable optional features and degrade cleanly when absent:

- Screenshots and color picker: `grim`, `slurp`, `magick` (or `convert`), `wl-copy`
- Audio spectrum and mic monitor: `pw-cat` (or `parec`), `pw-dump`, `pactl`, `pw-play` (or `paplay`)
- File operations, search, thumbnails, and Quick Look PDF preview: `gio`, `xdg-open`, `fd`, `ffmpeg`, `poppler` / `poppler-utils` (`pdftoppm`, `pdfinfo`), `mutool` (or `gs`), `zenity` (or `kdialog`)
- System helpers: `denialctl`, `nmcli`, `fcitx5-remote` (or `ibus`), `socat` (for IPC)

## Config & IPC

- Shared shell config: `~/.config/denial/plugins/denial_shell_kit.json`
- Surface config: `~/.config/denial/plugins/denial_topbar.json`, `denial_dock.json`
- IPC socket: `$XDG_RUNTIME_DIR/denial-shell.sock` (or drop-in `~/.config/denial/plugins/denial_shell.ipc`)

```sh
printf 'status\n' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/denial-shell.sock"
printf 'action panel.control_center\n' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/denial-shell.sock"
```

## Verify

```sh
dart tools/check_arch.dart --strict
dart tools/check_arch_test.dart
for d in packages/* packs/* plugins/*; do (cd "$d" && dart analyze lib $([ -d test ] && echo test)); done
for d in packages/* packs/* plugins/*; do [ -d "$d/test" ] || continue; for t in "$d"/test/*_test.dart; do case "$t" in *_widget_test.dart) (cd "$d" && flutter test "$t") ;; *) (cd "$d" && dart "$t") ;; esac; done; done
```

## Docs & License

- [ARCHITECTURE.md](ARCHITECTURE.md) | [Plugin README](plugins/denial_shell/README.md) | [Desktop Pack Spec](docs/desktop-pack-spec.md)
- GPL-3.0-or-later ([LICENSE](LICENSE))
