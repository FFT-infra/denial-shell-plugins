# Denial Shell Plugin (`denial_shell`)

Thin unified `@Plugin()` entrypoint declared in [`pubspec.yaml`](pubspec.yaml) and wired in [`lib/denial_shell.dart`](lib/denial_shell.dart).

`denial_shell` ships all 8 official desktops inside one Denial plugin while keeping each desktop pack cleanly decoupled under `../../packs/`:

- **Built-in desktops**: `mac`, Windows 11 (`packs/windows_shell`), Dux (`packs/dux_shell`, also covering `material` / `dms`), GNOME Adwaita (`packs/gnome_shell`), KDE Plasma Breeze (`packs/plasma_shell`), Omarchy (`packs/omarchy_shell`), COSMIC (`packs/cosmic_shell`), and Noctalia (`packs/noctalia_shell`).
- **Optional custom window frames**: `plugins/denial_shell_window_frames` (opt-in only; `denial_shell` leaves window frames untouched by default).
- **Third-party plugins and user JSON skins**: External `@Provides(ShellNativeExtension)` plugins (such as `examples/plugins/denial_shader_pack`) and zero-code 4-JSON skins under `~/.config/denial/plugins/shells/<id>/` load alongside built-in desktops.

## Install

Requires Denial `>= 0.7.0` (minimum `0.6.14`) with `denial-plugin-manager`. Keep built-in `denial_desktop` enabled and remove `denial_top_bar`. `denial_shell` does not modify window frames by default and coexists with official `denial_window_frames`:

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

All UI, design tokens, headless services, declarative modules, and desktop packs live under `../../packages/` and `../../packs/`. See [ARCHITECTURE.md](../../ARCHITECTURE.md) and [docs/desktop-pack-spec.md](../../docs/desktop-pack-spec.md).
