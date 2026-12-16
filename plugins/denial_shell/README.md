# Denial Shell Plugin (`denial_shell`)

Thin unified `@Plugin()` entrypoint declared in [`pubspec.yaml`](pubspec.yaml) and wired in [`lib/denial_shell.dart`](lib/denial_shell.dart).

## Install

Requires Denial `>= 0.7.0` (minimum `0.6.14`) with `denial-plugin-manager`. Keep built-in `denial_desktop` enabled, remove `denial_top_bar`, and remove `denial_window_frames` if installed:

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

To enable optional QuickJS-ng JavaScript script packs (`shells/` and `extensions/`), clone the repository and build the native FFI runtime once:

```sh
git clone https://github.com/FFT-infra/denial-shell-plugins.git
cd denial-shell-plugins && sh tools/build_qjs.sh
```

All UI, design tokens, headless services, and declarative modules live under `../../packages/`. See [ARCHITECTURE.md](../../ARCHITECTURE.md).
