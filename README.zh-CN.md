# Denial Shell

[English](README.md) | 简体中文

面向 [Denial](https://github.com/denialwm/denial) 的模块化桌面外壳插件套件。安装核心插件与全部 7 个桌面风格包后，即可完整使用 8 套原生桌面环境（`mac`、Windows 11、GNOME Adwaita、KDE Plasma Breeze、Omarchy、COSMIC、Dux、Noctalia），并支持跨桌面任意混搭槽位组件。内部 5 层架构与自动守卫见 [ARCHITECTURE.md](ARCHITECTURE.md)。

## 环境要求

- [Denial](https://github.com/denialwm/denial) `>= 0.7.0`（最低 `0.6.14`），并已安装 `denial-plugin-manager`（Arch 系可执行 `sudo pacman -S denial-plugin-manager`，NixOS 可启用 `programs.denial.plugins.enable = true`）。
- **必须保留内置的 `denial_desktop`**（`denial_shell` 叠加在 `denial_desktop` 之上，不替代 `ShellApplication`）。
- 移除内置的 `denial_top_bar` 以免顶栏重叠。
- **默认不修改窗口边框**：`denial_shell` 默认不接管窗口装饰，可与 Denial 原生窗口边框或官方 `denial_window_frames` 和平共存；如需按桌面主题接管窗口边框，可按需安装可选插件 `plugins/denial_shell_window_frames`。

## 推荐安装：全套桌面套件

安装 `denial_shell` 与 7 个桌面包即可解锁全部 8 套桌面，并支持跨桌面自由组合顶栏、底坞、控制中心、启动器与 OSD。

### 方式一：Denial 系统设置（图形界面）

1. 打开 Denial **设置 -> 插件 -> 添加插件**。
2. 粘贴一次 `https://github.com/FFT-infra/denial-shell-plugins.git`，点击查找插件。
3. 勾选 `denial_shell` 与需要使用的桌面包（默认不建议勾选 `denial_shell_window_frames`，除非明确希望自定义窗口边框）。
4. 关闭 `denial_top_bar`，保留 `denial_desktop`，点击 **应用**。

### 方式二：命令行一键安装（克隆 + 安装脚本）

```sh
git clone https://github.com/FFT-infra/denial-shell-plugins.git
cd denial-shell-plugins
./tools/install_packs.sh --with-core --all --apply
```

如需同时启用自定义窗口边框，可追加 `--with-window-frames`（若已安装官方 `denial_window_frames` 需先移除）。

### 轻量安装（仅 macOS 桌面）

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

> **从旧版拆分插件（`denial_topbar` / `denial_dock`）升级**：请分别单条移除后再应用（`denial-plugins remove denial_topbar` 与 `denial-plugins remove denial_dock`）。

随时可用 `denial-plugins undo` 回退。

## 插件列表

| 插件 | 路径 | 包含在 `--all` | 说明 |
|---|---|---|---|
| `denial_shell` | `plugins/denial_shell` | 由 `--with-core` 安装 | 核心模块化外壳运行时与内置 `mac` 桌面（不修改窗口边框） |
| `denial_classic_shells` | `plugins/denial_classic_shells` | 是 | Windows 11（`taskbar` / `windows`）Fluent 2 桌面与轻量回退清单 |
| `dux_shell` | `plugins/dux_shell` | 是 | Dux 桌面（`dux` / `material` / `dms`）：胶囊顶栏、控制中心、DDash、应用抽屉、底坞、通知与 OSD |
| `gnome_shell` | `plugins/gnome_shell` | 是 | GNOME Adwaita：活动顶栏、快捷设置、日期与通知、活动概览、Dash、OSD |
| `plasma_shell` | `plugins/plasma_shell` | 是 | KDE Plasma Breeze：悬浮底部面板、任务栏、系统托盘、Kickoff、KRunner、通知与 OSD |
| `omarchy_shell` | `plugins/omarchy_shell` | 是 | Omarchy 极简平铺：等宽 Waybar、10 套配色、Walker 菜单、通知与 OSD |
| `cosmic_shell` | `plugins/cosmic_shell` | 是 | Pop!_OS COSMIC：顶部面板、Applets 面板、日期与通知、应用库、底坞与 OSD |
| `noctalia_shell` | `plugins/noctalia_shell` | 是 | Noctalia / Capsule（`capsule`）：凹角融合胶囊顶栏、右侧抽屉、启动器、通知与 OSD |
| `denial_shell_window_frames` | `plugins/denial_shell_window_frames` | 否（按需选装） | 可选自定义窗口边框（`ShellWindowFrame`），与官方 `denial_window_frames` 互斥 |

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
for d in packages/* plugins/*; do (cd "$d" && dart analyze lib $([ -d test ] && echo test)); done
for d in packages/* plugins/*; do [ -d "$d/test" ] || continue; for t in "$d"/test/*_test.dart; do case "$t" in *_widget_test.dart) (cd "$d" && flutter test "$t") ;; *) (cd "$d" && dart "$t") ;; esac; done; done
```

## 文档与许可证

- [ARCHITECTURE.md](ARCHITECTURE.md) | [核心插件说明](plugins/denial_shell/README.zh-CN.md) | [桌面包规范](docs/desktop-pack-spec.md)
- GPL-3.0-or-later（[LICENSE](LICENSE)）
