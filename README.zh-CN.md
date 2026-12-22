# Denial Shell

[English](README.md) | 简体中文

面向 [Denial](https://github.com/denialwm/denial) 的一体化模块化桌面外壳插件（`plugins/denial_shell`），内部包分层与自动化守卫见 [ARCHITECTURE.md](ARCHITECTURE.md)。

## 环境要求

- [Denial](https://github.com/denialwm/denial) `>= 0.7.0`（最低 `0.6.14`），并已安装 `denial-plugin-manager`（Arch 系可执行 `sudo pacman -S denial-plugin-manager`，NixOS 可启用 `programs.denial.plugins.enable = true`）。
- **必须保留内置的 `denial_desktop`**（`denial_shell` 叠加在 `denial_desktop` 之上，不替代 `ShellApplication`）。
- 移除内置的 `denial_top_bar` 以免顶栏重叠；如果之前装过官方 `denial_window_frames`，也需先移除（两者都提供 `ShellWindowFrame`，互斥）。

## 安装

### 方式一：Denial 系统设置（图形界面）

1. 打开 Denial **设置 -> 插件 -> 添加插件**。
2. 粘贴 `https://github.com/FFT-infra/denial-shell-plugins.git`，点击查找并勾选 `denial_shell`。
3. 关闭 `denial_top_bar`（若已启用 `denial_window_frames` 一并关闭），保留 `denial_desktop`，点击 **应用**。

### 方式二：CLI 直接从 GitHub 安装

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
# 可选桌面包插件（按需安装）：
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_classic_shells
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/dux_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/gnome_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/plasma_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/omarchy_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/cosmic_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/noctalia_shell
denial-plugins apply
```

### 方式三：本地克隆安装

```sh
git clone https://github.com/FFT-infra/denial-shell-plugins.git
denial-plugins remove denial_top_bar
denial-plugins add ./denial-shell-plugins/plugins/denial_shell
denial-plugins apply
```

> **从旧版拆分插件（`denial_topbar` / `denial_dock`）升级**：请分别单条移除后再应用，即 `denial-plugins remove denial_topbar` 与 `denial-plugins remove denial_dock`。

随时可用 `denial-plugins undo` 回退。

## 可选运行时依赖

核心能力（音量、蓝牙、Wi-Fi、电源模式、媒体、通知、亮度、壁纸、启动器、窗口管理）均直连 Denial 原生 SDK；以下外部工具仅用于对应可选特性，缺少时会优雅降级不会崩溃：

- 截图与取色：`grim`、`slurp`、`magick`（或 `convert`）、`wl-copy`
- 音频频谱与麦克风监听：`pw-cat`（或 `parec`）、`pw-dump`、`pactl`、`pw-play`（或 `paplay`）
- 文件操作、检索与缩略图：`gio`、`xdg-open`、`fd`、`ffmpeg`、`mutool`（或 `gs`）、`zenity`（或 `kdialog`）
- 系统扩展：`denialctl`、`nmcli`、`tailscale`、`fcitx5-remote`（或 `ibus`）、`socat`（本地 IPC）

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
for d in packages/*; do [ -d "$d/test" ] || continue; for t in "$d"/test/*_test.dart; do case "$t" in *_widget_test.dart) (cd "$d" && flutter test "$t") ;; *) (cd "$d" && dart "$t") ;; esac; done; done
```

## 文档与许可证

- [ARCHITECTURE.md](ARCHITECTURE.md) | [插件说明](plugins/denial_shell/README.zh-CN.md)
- GPL-3.0-or-later（[LICENSE](LICENSE)）
