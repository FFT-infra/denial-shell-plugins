# Denial Shell

Unified modular desktop shell plugin for [Denial](https://github.com/denialwm/denial) (`plugins/denial_shell`). See [ARCHITECTURE.md](ARCHITECTURE.md) for the internal 5-layer package layout and automated enforcement.

## Install

```sh
denial-plugins remove denial_topbar denial_dock denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

Use `denial-plugins undo` at any time to roll back.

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
for d in packages/*; do [ -d "$d/test" ] || continue; for t in "$d"/test/*_test.dart; do (cd "$d" && dart "$t"); done; done
```

## Docs & License

- [ARCHITECTURE.md](ARCHITECTURE.md) · [Plugin README](plugins/denial_shell/README.md) · [中文总览](README.zh-CN.md)
- GPL-3.0-or-later ([LICENSE](LICENSE), [LICENSES/GPL-3.0-only.txt](LICENSES/GPL-3.0-only.txt))
