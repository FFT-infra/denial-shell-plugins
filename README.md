# Denial Shell

English | [简体中文](README.zh-CN.md)

Unified modular desktop shell plugin for [Denial](https://github.com/denialwm/denial) (`plugins/denial_shell`). See [ARCHITECTURE.md](ARCHITECTURE.md) for the internal 5-layer package layout and automated enforcement.

## Requirements

- [Denial](https://github.com/denialwm/denial) `>= 0.7.0` (minimum `0.6.14`) with `denial-plugin-manager` installed (e.g. `sudo pacman -S denial-plugin-manager` on Arch-based distros, or `programs.denial.plugins.enable = true` on NixOS).
- Keep built-in `denial_desktop` enabled (`denial_shell` layers onto `denial_desktop` and does not replace `ShellApplication`).
- Remove built-in `denial_top_bar` to avoid duplicate top bars, and remove `denial_window_frames` if previously installed (mutually exclusive with `denial_shell`'s `ShellWindowFrame`).

## Install

### Option A: Denial Settings (GUI)

1. Open Denial **Settings -> Plugins -> Add plugin**.
2. Paste `https://github.com/FFT-infra/denial-shell-plugins.git`, click **Find plugins**, and select `denial_shell`.
3. Disable `denial_top_bar` (and `denial_window_frames` if enabled), keep `denial_desktop` enabled, then click **Apply**.

### Option B: CLI (Direct from GitHub)

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
# Optional desktop pack plugins (install only what you want):
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_classic_shells
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/dux_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/gnome_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/plasma_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/omarchy_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/cosmic_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/noctalia_shell
denial-plugins apply
```

### Option C: Local Clone

```sh
git clone https://github.com/FFT-infra/denial-shell-plugins.git
denial-plugins remove denial_top_bar
denial-plugins add ./denial-shell-plugins/plugins/denial_shell
denial-plugins apply
```

> **Upgrading from retired split plugins (`denial_topbar` / `denial_dock`)**: remove them individually before applying: `denial-plugins remove denial_topbar` and `denial-plugins remove denial_dock`.

Use `denial-plugins undo` at any time to roll back.

## Optional Runtime Dependencies

Core desktop controls (volume, Bluetooth, Wi-Fi, power profiles, media, notifications, brightness, wallpaper, launcher, windows) use Denial SDK APIs directly. The following external utilities enable optional features and degrade cleanly when absent:

- Screenshots and color picker: `grim`, `slurp`, `magick` (or `convert`), `wl-copy`
- Audio spectrum and mic monitor: `pw-cat` (or `parec`), `pw-dump`, `pactl`, `pw-play` (or `paplay`)
- File operations, search, and thumbnails: `gio`, `xdg-open`, `fd`, `ffmpeg`, `mutool` (or `gs`), `zenity` (or `kdialog`)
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
dart tools/check_arch.dart
dart tools/check_arch_test.dart
for d in packages/* plugins/*; do (cd "$d" && dart analyze lib $([ -d test ] && echo test)); done
for d in packages/*; do [ -d "$d/test" ] || continue; for t in "$d"/test/*_test.dart; do case "$t" in *_widget_test.dart) (cd "$d" && flutter test "$t") ;; *) (cd "$d" && dart "$t") ;; esac; done; done
```

## Docs & License

- [ARCHITECTURE.md](ARCHITECTURE.md) | [Plugin README](plugins/denial_shell/README.md)
- GPL-3.0-or-later ([LICENSE](LICENSE))
