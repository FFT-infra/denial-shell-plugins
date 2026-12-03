# Denial Shell 插件（`denial_shell`）

Denial Shell 模块化桌面外壳的统一 `@Plugin()` 入口插件。

## 提供的 Denial 契约（`schema: 1`）

在 [`pubspec.yaml`](pubspec.yaml) 中声明，并于 [`lib/denial_shell.dart`](lib/denial_shell.dart) 中装配：

- **`ShellSurface`**：
  - `denial_shell.topbar`（`DenialTopBarSurface`）：四边可配置菜单栏、行内托盘折叠与搜索、灵动岛、控制中心、通知中心、小组件与工作区总览。
  - `denial_shell.dock`（`DenialDockSurface`）：波浪放大悬浮程序坞 / 任务栏，支持固定应用、实时窗口预览、最小化缩略图与文件夹堆叠。
- **`ShellWorkArea`**：
  - `DenialTopBarWorkArea`：为菜单栏所在屏幕边缘预留窗口工作区避让空间。
  - `DenialDockWorkArea`：在 Denial 0.6.11+ 多边工作区上为常驻程序坞提供独立边缘避让。
- **`ShellAction`**：
  - 面板与设置：`ToggleControlCentre`、`ToggleNotificationCentre`、`OpenShellSettings`、`OpenWidgetGallery`。
  - 工作区：`ToggleWorkspaceOverview`、`NextWorkspace`、`PrevWorkspace`、`SwitchWorkspaceOne`–`Nine`。
  - 灵动岛与托盘：`ToggleIsland`、`ToggleTrayFold`、`ToggleTrayAlwaysHidden`、`SearchTrayItems`、`ToggleTrayAutoRehide`、`ToggleBarAutoHide`。
  - 实用工具：`ToggleClipboard`、`ToggleCaffeine`、`ToggleDnd`、`ToggleNightLight`、`PickColor`、`TakeScreenshot`。
  - 程序坞：`ActivateDockAppOne`–`Nine`、`ToggleDockVisibility`、`ToggleDockAutoHide`。

## 安装

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

## 架构说明

`plugins/denial_shell` 仅作为极薄的插件装配入口；所有视觉系统、无头服务、声明式模块引擎与特性 UI 均严格分层存放在 `../../packages/` 下的 6 个内部包中，详见 [ARCHITECTURE.md](../../ARCHITECTURE.md)。
