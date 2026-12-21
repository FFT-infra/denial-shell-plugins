# Denial 0.7.5 / 0.7.6 运行时补丁说明

本目录保存 `denial-shell-plugins` 在 **Denial 0.7.6**（兼容 **0.7.5**）上启用插件窗口框平滑 4 角 GPU-SDF 圆角与 `Super+W` 最大化保圆角所需的 3 处最小临时运行时补丁。

## 补丁清单

- `denial-0.7.6-window-frame-corners.patch`（当前主用，适配 `0.7.6` 的 `borderWidth`/`borderColor` 重构与 direct-layers `WindowPlane` 路径）
- `denial-0.7.5-window-frame-corners.patch`（保留用于 `0.7.5` 主机兼容）

1. `runtime/plugins/denial_desktop/lib/src/features/default_shell/panel_composition.dart`
   - 给 `desktopWindowFrameProvider` 补上 `dependencies: [pluginWindowFrameProvider]`，避免插件提供的 `DenialShellWindowFrame` 在子作用域内被回退成内置 `BuiltInWindowFrame`。
2. `runtime/packages/denial_flutter_sdk/lib/src/widgets/window_plane.dart`
   - 为 `WindowPlane` / `RenderWindowPlane` / `_WindowPlaneLayer` 增加 `squareTopCorners` 参数（通过 `pushClipRect(content)` 配合顶边上扩 `radius` 的 `pushWindowSurface` 实现），让带服务端标题栏的 SSD 窗口顶角与标题栏平齐贴合、零凹陷缺口，同时保留底部 GPU-SDF 8-bit 抗锯齿圆角。
3. `runtime/plugins/denial_desktop/lib/src/desktop/desktop_window_frame.dart`
   - 允许插件 `ShellWindowFrame` 继承系统 GPU-SDF `windowRadius` 圆角；
   - 仅在带服务端标题栏的 SSD 窗口 (`drawnMargins.top > drawnMargins.left`) 上开启 `squareTopCorners`，保留无标题栏 CSD 窗口（如 `kitty`）的完整 4 角圆角；
   - 增加 `keepMaximizedCorners: !window.fullscreen`，使 `Super+W` 最大化窗口保留圆角，仅 `Super+F` 真全屏变为直角。

## 使用方法（在目标 Linux 主机上执行）

```bash
# 检查补丁状态（幂等，不改文件）
./patches/apply_denial_runtime_patches.sh --check

# 应用补丁（已应用时自动跳过；首次应用会保留 .orig 备份）
./patches/apply_denial_runtime_patches.sh

# 回滚补丁
./patches/apply_denial_runtime_patches.sh --revert
```

应用补丁后执行 `tools/apply.sh` 重新编译并激活插件即可生效。后续 Denial 上游合入对应改动后，本目录补丁可直接移除。
