# Denial Shell

面向 [Denial](https://github.com/denialwm/denial) 桌面合成器的一体化模块化桌面外壳插件，完整集成 macOS Tahoe 风格菜单栏、灵动岛、液态玻璃控制中心、通知中心与小组件、工作区总览、波浪放大程序坞、声明式多风格预设包以及统一外壳工作室（Shell Studio）。

对外以**单一插件**（`plugins/denial_shell`）发布与安装；对内按**严格五层单向依赖 DAG** 拆分为独立 Dart 包，并配有全自动架构与隐私守卫脚本。

## 核心特性

- **macOS Tahoe 黄金基线（`mac` 预设）**：连续无级通透↔磨砂液态玻璃光学曲线、行内托盘折叠与快捷搜索、物理弹簧灵动岛、控制中心、通知中心与小组件、波浪放大程序坞与文件夹堆叠。
- **统一声明式模块引擎**：内置能力原子、全部非 macOS 预设面板（Windows 11、GNOME、Plasma、HyprPanel、Material、Noctalia、Caelestia、Ax-Shell、Omarchy、COSMIC、Cutefish）以及用户自定义模块全部共享同一套 Schema、渲染器、外观 Token、实时数据总线与动作注册表。
- **统一外壳工作室（Shell Studio）**：一个可全文搜索的现代化设置与定制窗口，涵盖预设与外观（含 1:1 macOS 连续液态玻璃滑块）、外观工坊、可视化模块工坊（支持一键克隆并自由编辑任意内置组件或预设控制中心/通知中心面板）、实时桌面布局编辑模式、右键动作 / 事件自动化钩子 / IPC 接口。
- **单插件一体协同**：菜单栏、程序坞、多边 `ShellWorkArea` 避让与全部快捷键 `ShellAction` 均在 `plugins/denial_shell` 中统一提供，配置与动效零割裂同步。

## 仓库架构

| 层级 | 包名 | 路径 | 职责 |
| --- | --- | --- | --- |
| 1 | `denial_design` | [`packages/denial_design`](packages/denial_design) | 设计 Token、`KitLook`、`KitStyle`、`KitGlass`、着色器、弹簧动效、内嵌 `CupertinoIcons` 与 `Inter` 字体、`KitControls`、`TileGrid` 及设置窗口壳体。 |
| 2 | `denial_services` | [`packages/denial_services`](packages/denial_services) | 无头 Linux 与 Denial 系统服务：系统监测、防休眠、夜览、剪贴板、Wi-Fi/热点探测、PipeWire 实时音频频谱、媒体封面、统一动作表（`kitActions`）、事件钩子与 Unix Socket IPC。 |
| 3 | `denial_module_engine` | [`packages/denial_module_engine`](packages/denial_module_engine) | 纯 Dart 声明式 `ShellModule` Schema、模板/表达式求值器、蓝图、原生渲染器（`KitModRenderer`）、原生原子协议、声明式预设面板包（`PresetPanelPacks`）、`ShellPreset` 与表面协调总线。 |
| 4 | `denial_studio_ui` | [`packages/denial_studio_ui`](packages/denial_studio_ui) | 统一外壳工作室：可视化模块工坊、一键预设面板克隆器与动作/钩子/IPC 自动化设置页。 |
| 4 | `denial_topbar_ui` | [`packages/denial_topbar_ui`](packages/denial_topbar_ui) | 菜单栏、托盘折叠与搜索、灵动岛、控制中心、通知中心、小组件、工作区总览、皮肤自适应一等原子及外观/菜单栏设置页。 |
| 4 | `denial_dock_ui` | [`packages/denial_dock_ui`](packages/denial_dock_ui) | 悬浮程序坞 / 任务栏、波浪放大、文件夹堆叠（扇形/网格/列表）、实时窗口预览与程序坞设置页。 |
| 5 | `denial_shell` | [`plugins/denial_shell`](plugins/denial_shell) | 极薄的 Denial `@Plugin()` 入口，声明全部 `ShellSurface`、`ShellWorkArea` 与 `ShellAction` 提供者。 |

[`plugins.yaml`](plugins.yaml) 为 Denial 插件管理器提供标准 `schema: 1` 插件清单。

## 安装方式

由于 `denial_shell` 声明了顶栏边缘的 `ShellWorkArea`，应用前需先移除 Denial 自带的 `denial_top_bar`：

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

若此前安装过旧版双插件（`denial_topbar` + `denial_dock`），先移除旧插件再安装新版即可（`~/.config/denial/plugins/` 下的历史配置会自动保留并静默迁移）：

```sh
denial-plugins remove denial_topbar denial_dock denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

随时可执行 `denial-plugins undo` 回退到之前的插件组合。

## 配置与本地 IPC 控制

- **全局共享配置**：`~/.config/denial/plugins/denial_shell_kit.json`（外观预设、自定义 Look、液态玻璃连续参数、声明式自定义模块、事件钩子、右键动作、全局缩放）。
- **表面布局配置**：`~/.config/denial/plugins/denial_topbar.json` 与 `denial_dock.json`（菜单栏与程序坞分区、隐藏规则、托盘折叠、固定应用与文件夹）。
- **本地 IPC 套接字**：`$XDG_RUNTIME_DIR/denial-shell.sock`（同时支持命令文件 `~/.config/denial/plugins/denial_shell.ipc`）：

```sh
# 查询运行状态或列出全部已注册动作
printf 'status\n' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/denial-shell.sock"
printf 'list-actions\n' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/denial-shell.sock"

# 触发动作、切换预设或开关实时桌面编辑模式
printf 'action panel.control_center\n' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/denial-shell.sock"
printf 'preset mac\n' > ~/.config/denial/plugins/denial_shell.ipc
printf 'editmode toggle\n' > ~/.config/denial/plugins/denial_shell.ipc
```

## 本地开发与验证

```sh
# 1. 运行自动化架构、分层依赖与隐私守卫检查
dart tools/check_arch.dart

# 2. 对所有内部包与插件执行静态分析
for d in packages/* plugins/*; do
  (cd "$d" && dart analyze lib $([ -d test ] && echo test))
done

# 3. 运行全部纯 Dart 单元测试（无需 Wayland 会话）
for d in packages/*; do
  [ -d "$d/test" ] || continue
  for t in "$d"/test/*_test.dart; do (cd "$d" && dart "$t"); done
done
```

## 文档索引

- 架构与分层规范：[ARCHITECTURE.md](ARCHITECTURE.md)
- 插件契约与功能说明：[中文](plugins/denial_shell/README.zh-CN.md) · [English](plugins/denial_shell/README.md)
- English Overview：[README.md](README.md)

## 许可证

GPL-3.0-or-later。详见 [LICENSE](LICENSE) 与 [LICENSES/GPL-3.0-only.txt](LICENSES/GPL-3.0-only.txt)。
