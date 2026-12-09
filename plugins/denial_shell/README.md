# Denial Shell Plugin (`denial_shell`)

Thin unified `@Plugin()` entrypoint declared in [`pubspec.yaml`](pubspec.yaml) and wired in [`lib/denial_shell.dart`](lib/denial_shell.dart).

## Install

```sh
denial-plugins remove denial_topbar denial_dock denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

To enable QuickJS-ng JavaScript script packs (`shells/` and `extensions/`), also build and install the native FFI runtime once:

```sh
sh ../../tools/build_qjs.sh
```

All UI, design tokens, headless services, and declarative modules live under `../../packages/`. See [ARCHITECTURE.md](../../ARCHITECTURE.md).
