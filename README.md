# Denial Shell

English | [简体中文](README.zh-CN.md)

Modular desktop shell plugin suite for [Denial](https://github.com/denialwm/denial). Installing the core shell plus all 7 desktop packs unlocks 8 native desktop environments (`mac`, Windows 11, GNOME Adwaita, KDE Plasma Breeze, Omarchy, COSMIC, Dux, and Noctalia) and full cross-desktop slot mix-and-match. See [ARCHITECTURE.md](ARCHITECTURE.md) for the internal 5-layer package layout and automated enforcement.

## Requirements

- [Denial](https://github.com/denialwm/denial) `>= 0.7.0` (minimum `0.6.14`) with `denial-plugin-manager` installed (e.g. `sudo pacman -S denial-plugin-manager` on Arch-based distros, or `programs.denial.plugins.enable = true` on NixOS).
- Keep built-in `denial_desktop` enabled (`denial_shell` layers onto `denial_desktop` and does not replace `ShellApplication`).
- Remove built-in `denial_top_bar` to avoid duplicate top bars.
- **Window frames stay untouched by default**: `denial_shell` does not modify window borders and coexists with Denial's default frames or official `denial_window_frames`. Custom per-desktop frames are opt-in via `plugins/denial_shell_window_frames`.

## Install (Recommended: Full Suite)

Installing `denial_shell` together with the 7 desktop packs unlocks all 8 desktops and lets you mix any bar, dock, control center, launcher, or OSD across presets.

### Option A: Denial Settings (GUI)

1. Open Denial **Settings -> Plugins -> Add plugin**.
2. Paste `https://github.com/FFT-infra/denial-shell-plugins.git` once and click **Find plugins**.
3. Check `denial_shell` and the desktop packs you want (leave `denial_shell_window_frames` unchecked unless you want custom window borders).
4. Disable `denial_top_bar`, keep `denial_desktop` enabled, then click **Apply**.

### Option B: CLI One-Liner (Clone + Installer)

```sh
git clone https://github.com/FFT-infra/denial-shell-plugins.git
cd denial-shell-plugins
./tools/install_packs.sh --with-core --all --apply
```

Add `--with-window-frames` if you also want to opt in to custom window frames (remove `denial_window_frames` first if installed).

### Lightweight Install (macOS Desktop Only)

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

> **Upgrading from retired split plugins (`denial_topbar` / `denial_dock`)**: remove them individually before applying (`denial-plugins remove denial_topbar` and `denial-plugins remove denial_dock`).

Use `denial-plugins undo` at any time to roll back.

## Available Plugins

| Plugin | Path | Included in `--all` | Description |
|---|---|---|---|
| `denial_shell` | `plugins/denial_shell` | via `--with-core` | Core modular shell runtime and built-in `mac` desktop (does not modify window frames) |
| `denial_classic_shells` | `plugins/denial_classic_shells` | Yes | Windows 11 (`taskbar` / `windows`) Fluent 2 shell plus lightweight fallbacks |
| `dux_shell` | `plugins/dux_shell` | Yes | Dux desktop (`dux` / `material` / `dms`): capsule bar, Control Center, DDash, App Drawer, Dock, notifications, OSD |
| `gnome_shell` | `plugins/gnome_shell` | Yes | GNOME Adwaita: Activities bar, Quick Settings, Date & Notifications, Activities Overview, Dash, OSD |
| `plasma_shell` | `plugins/plasma_shell` | Yes | KDE Plasma Breeze: floating panel, Task Manager, System Tray, Kickoff, KRunner, notifications, OSD |
| `omarchy_shell` | `plugins/omarchy_shell` | Yes | Omarchy tiling shell: monospace Waybar, 10 themes, Walker menu, notifications, OSD |
| `cosmic_shell` | `plugins/cosmic_shell` | Yes | Pop!_OS COSMIC: top panel, Applets panel, Date & Notifications, Applications Library, dock, OSD |
| `noctalia_shell` | `plugins/noctalia_shell` | Yes | Noctalia / Capsule (`capsule`): concave capsule bar, right drawer, launcher, notifications, OSD |
| `denial_shell_window_frames` | `plugins/denial_shell_window_frames` | No (opt-in) | Optional custom `ShellWindowFrame` borders (mutually exclusive with official `denial_window_frames`) |

## Optional Runtime Dependencies

Core desktop controls (volume, Bluetooth, Wi-Fi, power profiles, media, notifications, brightness, wallpaper, launcher, windows) use Denial SDK APIs directly. The following external utilities enable optional features and degrade cleanly when absent:

- Screenshots and color picker: `grim`, `slurp`, `magick` (or `convert`), `wl-copy`
- Audio spectrum and mic monitor: `pw-cat` (or `parec`), `pw-dump`, `pactl`, `pw-play` (or `paplay`)
- File operations, search, thumbnails, and Quick Look PDF preview: `gio`, `xdg-open`, `fd`, `ffmpeg`, `poppler` / `poppler-utils` (`pdftoppm`, `pdfinfo`), `mutool` (or `gs`), `zenity` (or `kdialog`)
- System helpers: `denialctl`, `nmcli`, `tailscale`, `fcitx5-remote` (or `ibus`), `socat` (for IPC)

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
for d in packages/* plugins/*; do (cd "$d" && dart analyze lib $([ -d test ] && echo test)); done
for d in packages/* plugins/*; do [ -d "$d/test" ] || continue; for t in "$d"/test/*_test.dart; do case "$t" in *_widget_test.dart) (cd "$d" && flutter test "$t") ;; *) (cd "$d" && dart "$t") ;; esac; done; done
```

## Docs & License

- [ARCHITECTURE.md](ARCHITECTURE.md) | [Plugin README](plugins/denial_shell/README.md) | [Desktop Pack Spec](docs/desktop-pack-spec.md)
- GPL-3.0-or-later ([LICENSE](LICENSE))
