# Denial Shell Plugin (`denial_shell`)

Thin unified `@Plugin()` entrypoint declared in [`pubspec.yaml`](pubspec.yaml) and wired in [`lib/denial_shell.dart`](lib/denial_shell.dart).

Denial Shell uses a **1 + 1 + N + Pure-JSON User Skins** model with zero QuickJS runtime:

- **Core (`plugins/denial_shell`)**: Ships only `mac` as the built-in default desktop shell.
- **Classic bundle (`plugins/denial_classic_shells`)**: One optional pure-Dart `@Plugin()` bundle with 7 classic styles (`taskbar`, `gnome`, `plasma`, `cosmic`, `omarchy`, `capsule`, `material`).
- **Standalone native packs (`plugins/dux_shell`, `examples/plugins/denial_shader_pack`, third-party plugins)**: Equal on-demand `@Plugin()` packs injected via `@Provides(ShellNativeExtension)`.
- **User pure-JSON skins (`~/.config/denial/plugins/shells/<id>/`)**: Zero-code 4-JSON skins you can clone, remix, and share directly from Settings or `denial-shell pack`.

## Install Core Shell

Requires Denial `>= 0.7.0` (minimum `0.6.14`) with `denial-plugin-manager`. Keep built-in `denial_desktop` enabled, remove `denial_top_bar`, and remove `denial_window_frames` if installed:

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

## Optional Desktop Pack Plugins

```sh
# Classic 7-style bundle (taskbar/windows, gnome, plasma, cosmic, omarchy, capsule, material)
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_classic_shells

# Standalone Dux Shell (capsule pill bar, 7-column Control Center, grouped notifications, interactive OSD, Niri gradient border)
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/dux_shell

denial-plugins apply
```

Or install from a local clone with the helper script:

```sh
sh tools/install_packs.sh denial_classic_shells
sh tools/install_packs.sh dux_shell
sh tools/install_packs.sh --all
```

To remove a pack without touching `denial_shell`:

```sh
denial-plugins remove dux_shell
denial-plugins apply
```

All UI, design tokens, headless services, and declarative modules live under `../../packages/`. See [ARCHITECTURE.md](../../ARCHITECTURE.md) and [docs/desktop-pack-spec.md](../../docs/desktop-pack-spec.md).
