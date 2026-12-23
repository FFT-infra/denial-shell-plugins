# Denial Shell

[English](README.md) | 简体中文

面向 [Denial](https://github.com/denialwm/denial) 的一体化模块化桌面外壳插件。只需安装单个 `denial_shell` 插件，即可直接使用全部 8 套原生桌面环境（`mac`、Windows 11、GNOME Adwaita、KDE Plasma Breeze、Omarchy、COSMIC、Dux、Noctalia）以及跨桌面槽位混搭；未激活的桌面零运行时挂载开销。内部 5 层架构与自动守卫见 [ARCHITECTURE.md](ARCHITECTURE.md)。

## 环境要求

- [Denial](https://github.com/denialwm/denial) `>= 0.7.0`（最低 `0.6.14`），并已安装 `denial-plugin-manager`（Arch 系可执行 `sudo pacman -S denial-plugin-manager`，NixOS 可启用 `programs.denial.plugins.enable = true`）。
- **必须保留内置的 `denial_desktop`**（`denial_shell` 叠加在 `denial_desktop` 之上，不替代 `ShellApplication`）。
- 移除内置的 `denial_top_bar` 以免顶栏重叠。
- **默认不修改窗口边框**：`denial_shell` 默认不接管窗口装饰，可与 Denial 原生窗口边框或官方 `denial_window_frames` 和平共存；如需按桌面主题接管窗口边框，可按需安装可选插件 `plugins/denial_shell_window_frames`。

## 安装

### 方式一：Denial 系统设置（图形界面）

1. 打开 Denial **设置 -> 插件 -> 添加插件**。
2. 粘贴 `https://github.com/FFT-infra/denial-shell-plugins.git`，点击查找插件。
3. 勾选 `denial_shell`（默认不建议勾选 `denial_shell_window_frames`，除非明确希望自定义窗口边框）。
4. 关闭 `denial_top_bar`，保留 `denial_desktop`，点击 **应用**。

### 方式二：CLI 直接从 GitHub 安装

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

### 方式三：本地克隆安装

```sh
git clone https://github.com/FFT-infra/denial-shell-plugins.git
denial-plugins remove denial_top_bar
denial-plugins add ./denial-shell-plugins --path plugins/denial_shell
denial-plugins apply
```

### 可选：按桌面主题自定义窗口边框

默认不需要安装此插件，以保留 Denial 原生窗口边框或官方 `denial_window_frames`。如需启用（若已装 `denial_window_frames` 请先移除）：

```sh
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell_window_frames
denial-plugins apply
```

> **从旧版拆分插件（`denial_topbar` / `denial_dock` / `denial_classic_shells` / `dux_shell`）升级**：应用前请先逐个移除这些旧插件（`denial-plugins remove <名称>`），全部 8 套桌面现已整合进单个 `denial_shell` 插件中。

随时可用 `denial-plugins undo` 回退。

## 内置桌面环境

以下 8 套桌面全部内置在 `denial_shell` 单一插件内，可在桌面设置里随时实时切换与混搭：

| 桌面环境 | 预设 ID | 特性概要 |
|---|---|---|
| macOS 液态玻璃 | `mac` | 液态玻璃顶栏、灵动岛、控制与通知中心、支持 Quick Look 的 Spotlight、波浪程序坞、台前调度 |
| Windows 11 Fluent 2 | `taskbar` | 底部 Fluent 2 任务栏、开始菜单、快捷设置、窗口实时预览、右下角 Fluent 通知横幅与 OSD |
| Dux 桌面 | `dux` | 悬浮胶囊顶栏、7 列网格控制中心、DDash 仪表盘、应用抽屉、胶囊程序坞、通知与 OSD（覆盖 `material` / `dms`） |
| GNOME Adwaita | `gnome` | 32px 纯黑活动顶栏、快捷设置、居中日期与通知双栏、活动概览、纯色 Dash、顶部居中通知横幅与 OSD |
| KDE Plasma Breeze | `plasma` | 悬浮底部面板、任务管理器、系统托盘、Kickoff、KRunner、右下角 Breeze 通知横幅与 OSD |
| Omarchy 极简平铺 | `omarchy` | 等宽 Waybar 状态栏、10 套官方配色、Walker 菜单、0px 锐利通知横幅与 OSD |
| Pop!_OS COSMIC | `cosmic` | 顶部系统面板、Applets 快捷面板、日期与通知、应用库、底坞与 OSD |
| Noctalia 胶囊桌面 | `capsule` | 凹角融合胶囊顶栏、右侧抽屉、悬浮启动器、通知与 OSD |

## 可选运行时依赖

核心能力（音量、蓝牙、Wi-Fi、电源模式、媒体、通知、亮度、壁纸、启动器、窗口管理）均直连 Denial 原生 SDK；以下外部工具仅用于对应可选特性，缺少时会优雅降级不会崩溃：

- 截图与取色：`grim`、`slurp`、`magick`（或 `convert`）、`wl-copy`
- 音频频谱与麦克风监听：`pw-cat`（或 `parec`）、`pw-dump`、`pactl`、`pw-play`（或 `paplay`）
- 文件操作、检索、缩略图与 Quick Look PDF 预览：`gio`、`xdg-open`、`fd`、`ffmpeg`、`poppler` / `poppler-utils`（`pdftoppm`、`pdfinfo`）、`mutool`（或 `gs`）、`zenity`（或 `kdialog`）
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
dart tools/check_arch.dart --strict
dart tools/check_arch_test.dart
for d in packages/* packs/* plugins/*; do (cd "$d" && dart analyze lib $([ -d test ] && echo test)); done
for d in packages/* packs/* plugins/*; do [ -d "$d/test" ] || continue; for t in "$d"/test/*_test.dart; do case "$t" in *_widget_test.dart) (cd "$d" && flutter test "$t") ;; *) (cd "$d" && dart "$t") ;; esac; done; done
```

## 文档与许可证

- [ARCHITECTURE.md](ARCHITECTURE.md) | [核心插件说明](plugins/denial_shell/README.zh-CN.md) | [桌面包规范](docs/desktop-pack-spec.md)
- GPL-3.0-or-later（[LICENSE](LICENSE)）
