# Denial Shell

面向 [Denial](https://github.com/denialwm/denial) 的一体化模块化桌面外壳插件（`plugins/denial_shell`），内部包分层与自动化守卫见 [ARCHITECTURE.md](ARCHITECTURE.md)。

## 安装

```sh
denial-plugins remove denial_topbar denial_dock denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

随时可用 `denial-plugins undo` 回退。

## 配置与本地 IPC

- 全局共享配置：`~/.config/denial/plugins/denial_shell_kit.json`
- 表面布局配置：`~/.config/denial/plugins/denial_topbar.json`、`denial_dock.json`
- IPC 套接字：`$XDG_RUNTIME_DIR/denial-shell.sock`（或命令文件 `~/.config/denial/plugins/denial_shell.ipc`）

```sh
printf 'status\n' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/denial-shell.sock"
printf 'action panel.control_center\n' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/denial-shell.sock"
```

## 验证

```sh
dart tools/check_arch.dart
dart tools/check_arch_test.dart
for d in packages/* plugins/*; do (cd "$d" && dart analyze lib $([ -d test ] && echo test)); done
for d in packages/*; do [ -d "$d/test" ] || continue; for t in "$d"/test/*_test.dart; do (cd "$d" && dart "$t"); done; done
```

## 文档与许可证

- [ARCHITECTURE.md](ARCHITECTURE.md) · [插件说明](plugins/denial_shell/README.zh-CN.md) · [English](README.md)
- GPL-3.0-or-later（[LICENSE](LICENSE)、[LICENSES/GPL-3.0-only.txt](LICENSES/GPL-3.0-only.txt)）
