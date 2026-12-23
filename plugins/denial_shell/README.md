# Denial Shell Plugin (`denial_shell`)

Thin unified `@Plugin()` entrypoint declared in [`pubspec.yaml`](pubspec.yaml) and wired in [`lib/denial_shell.dart`](lib/denial_shell.dart).

Denial Shell ships `mac` inside `plugins/denial_shell`, with additional styles installed on demand:

- **Core (`plugins/denial_shell`)**: Ships only `mac` as the built-in desktop shell.
- **Classic bundle (`plugins/denial_classic_shells`)**: Optional pure-Dart manifest bundle for Windows 11 (`taskbar` / `windows`) and lightweight fallbacks for `gnome`, `plasma`, `cosmic`, `omarchy`, and `capsule`.
- **Standalone Flutter UI packs**: `plugins/dux_shell` (also covers `material` / `dms`), `plugins/gnome_shell`, `plugins/plasma_shell`, `plugins/omarchy_shell`, `plugins/cosmic_shell`, `plugins/noctalia_shell`, plus `examples/plugins/denial_shader_pack` and third-party `@Provides(ShellNativeExtension)` plugins.
- **User pure-JSON skins (`~/.config/denial/plugins/shells/<id>/`)**: Zero-code 4-JSON skins you can clone, remix, and share from Settings or `denial-shell pack`.

## Install Core Shell

Requires Denial `>= 0.7.0` (minimum `0.6.14`) with `denial-plugin-manager`. Keep built-in `denial_desktop` enabled and remove `denial_top_bar`. `denial_shell` does not modify window frames by default and coexists with official `denial_window_frames` (custom frames live in the optional `plugins/denial_shell_window_frames` plugin):

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

## Optional Desktop Pack Plugins

```sh
# Classic bundle (taskbar/windows plus lightweight fallbacks)
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_classic_shells

# Standalone Flutter UI packs (install any subset you want)
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/dux_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/gnome_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/plasma_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/omarchy_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/cosmic_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/noctalia_shell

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
