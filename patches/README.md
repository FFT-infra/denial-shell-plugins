# Denial 0.7.5 / 0.7.6 Runtime Patches / 运行时补丁说明

[中文](#中文) | [English](#english)

---

<a id="中文"></a>
## 中文

本目录存放 `denial-shell-plugins` 在 **Denial 0.7.6**（兼容 **0.7.5**）上的 3 处最小临时运行时补丁，用于启用插件窗口框的 GPU-SDF 平滑 4 角圆角、SSD 标题栏顶角零缺口贴合，以及 `Super+W` 最大化保圆角。

### 补丁清单

- `denial-0.7.6-window-frame-corners.patch`（当前主用，适配 `0.7.6` 的 `borderWidth`/`borderColor` 重构与 direct-layers `WindowPlane` 路径）
- `denial-0.7.5-window-frame-corners.patch`（保留用于 `0.7.5` 主机兼容）

### 修改范围

1. `runtime/plugins/denial_desktop/lib/src/features/default_shell/panel_composition.dart`
   - 为 `desktopWindowFrameProvider` 补上 `dependencies: [pluginWindowFrameProvider]`，避免插件提供的 `ShellWindowFrame` 在子作用域内回退成内置 `BuiltInWindowFrame`。
2. `runtime/packages/denial_flutter_sdk/lib/src/widgets/window_plane.dart`
   - 为 `WindowPlane` / `RenderWindowPlane` / `_WindowPlaneLayer` 增加 `squareTopCorners` 参数，让带服务端标题栏的 SSD 窗口顶角与标题栏平齐贴合、零凹陷缺口，同时保留底部 GPU-SDF 抗锯齿圆角。
3. `runtime/plugins/denial_desktop/lib/src/desktop/desktop_window_frame.dart`
   - 允许插件 `ShellWindowFrame` 使用系统 GPU-SDF `windowRadius` 圆角；
   - 仅在带服务端标题栏的 SSD 窗口 (`drawnMargins.top > drawnMargins.left`) 上开启 `squareTopCorners`，保留无标题栏 CSD 窗口（如 `kitty`）的完整 4 角圆角；
   - 增加 `keepMaximizedCorners: !window.fullscreen`，使 `Super+W` 最大化窗口保留圆角，仅 `Super+F` 真全屏恢复直角。

### 使用方法（在目标 Linux 主机上执行）

```bash
# 检查补丁状态（幂等，不改文件）
./patches/apply_denial_runtime_patches.sh --check

# 应用补丁（自动匹配 0.7.6 或 0.7.5；首次应用保留 .orig 备份）
./patches/apply_denial_runtime_patches.sh

# 回滚补丁
./patches/apply_denial_runtime_patches.sh --revert
```

应用补丁后执行 `tools/apply.sh` 重新编译并激活插件即可生效。待 Denial 上游合入对应 `ShellWindowFrame` 能力后，本目录可直接移除。

---

<a id="english"></a>
## English

This directory holds 3 minimal, temporary runtime patches for **Denial 0.7.6** (with **0.7.5** fallback) so `denial-shell-plugins` can use GPU-SDF rounded corners, flush SSD titlebar top-corner joins, and rounded maximized windows (`Super+W`) on plugin-provided window frames.

### Patch Files

- `denial-0.7.6-window-frame-corners.patch` (primary; adapted to 0.7.6's `borderWidth`/`borderColor` refactor and direct-layers `WindowPlane` path)
- `denial-0.7.5-window-frame-corners.patch` (retained for 0.7.5 compatibility)

### What It Changes

1. `runtime/plugins/denial_desktop/lib/src/features/default_shell/panel_composition.dart`
   - Adds `dependencies: [pluginWindowFrameProvider]` to `desktopWindowFrameProvider` so scoped lookups do not fall back to `BuiltInWindowFrame`.
2. `runtime/packages/denial_flutter_sdk/lib/src/widgets/window_plane.dart`
   - Adds `squareTopCorners` to `WindowPlane` / `RenderWindowPlane` / `_WindowPlaneLayer` so SSD client surfaces join flush with the plugin titlebar (zero concave corner notches) while keeping GPU-SDF anti-aliased bottom corners.
3. `runtime/plugins/denial_desktop/lib/src/desktop/desktop_window_frame.dart`
   - Allows plugin `ShellWindowFrame` instances to reuse the theme's GPU-SDF `windowRadius`;
   - Enables `squareTopCorners` only on SSD windows with a top titlebar (`drawnMargins.top > drawnMargins.left`), preserving full 4-corner rounding on CSD windows (such as `kitty`);
   - Adds `keepMaximizedCorners: !window.fullscreen` so `Super+W` maximized windows keep rounded corners while `Super+F` fullscreen windows remain square.

### Usage (on target Linux hosts)

```bash
# Check status without modifying files (idempotent)
./patches/apply_denial_runtime_patches.sh --check

# Apply patch (auto-selects 0.7.6 or 0.7.5; creates .orig backups)
./patches/apply_denial_runtime_patches.sh

# Revert patch
./patches/apply_denial_runtime_patches.sh --revert
```

Run `tools/apply.sh` after applying to rebuild and activate the plugin bundle. Once Denial supports these options upstream on `ShellWindowFrame`, this directory can be removed.
