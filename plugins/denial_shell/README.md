# Denial Shell Plugin (`denial_shell`)

Thin unified `@Plugin()` entrypoint declared in [`pubspec.yaml`](pubspec.yaml) and wired in [`lib/denial_shell.dart`](lib/denial_shell.dart).

## Install

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

All UI, design tokens, headless services, and declarative modules live under `../../packages/`. See [ARCHITECTURE.md](../../ARCHITECTURE.md).
