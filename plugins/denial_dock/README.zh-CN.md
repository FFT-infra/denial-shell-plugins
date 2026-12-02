# Denial 程序坞 (`denial_dock`)

面向 [Denial](https://github.com/denialwm/denial) 的模块化悬浮程序坞插件，集成波浪放大动画、实时窗口预览与最小化缩略图、文件夹堆叠及多格式文件封面预览、智能避让收起，并与顶栏共用一套材质与动效体系。

## 功能概览

- **波浪放大与多边停靠**：
  - 支持底边、左边、右边停靠，可在外观设置中调节距屏幕边缘距离（`floatingMarginOverride`，同时兼容 `edgeDistance`）；启用 `avoidReservedEdge` 后，仅当同一屏幕的同一条边上有系统面板时才额外避开面板厚度。
  - 指针经过时触发 smootherstep 波浪放大并真实推开两侧槽位；底边停靠时，鼠标停在 Dock 与屏幕底边之间的缝隙乃至最底边时也会保持展开并随鼠标横向移动放大上方图标；拖动分隔线可按整像素步进实时缩放 Dock 尺寸。
- **分区编排与交互定制**：
  - 清晰划分启动台、固定应用、运行中应用、最近使用应用（退出保留槽位机制）、应用分组、文件夹与单文件快捷项、最小化窗口缩略图（紧邻废纸篓前，最多展示 6 个实时缩略图）与废纸篓，相邻非空区之间自动绘制发丝分隔线。
  - 支持可配置的左键（最小化 / 切换 / 预览 / 置顶）、中键与滚轮行为，左键横向拖拽排序与拖离取消固定，启动弹跳/脉冲反馈、Unity `LauncherEntry` 进度与提醒角标、`desktop` 快捷操作、通知未读角标、发声指示以及 9 组 `激活 Dock 第 1–9 个应用` 快捷键动作。
- **窗口预览与上下文菜单**：
  - 支持横排缩略图卡片与竖排锚点窗口列表两种预览形式，支持悬停淡化其余窗口、切窗前置与单行关闭按钮。
  - 应用右键与触控长按菜单内置该应用的当前窗口列表、异步读取 `~/.local/share/recently-used.xbel` 的最近文档及固定/关闭选项；最小化窗口缩略图同样支持右键或触控长按触发“恢复窗口 / 前移一位 / 后移一位 / 关闭窗口”。
- **文件夹堆叠、单文件固定与沙箱缩略图**：
  - 通过内置目录选择器固定文件夹或单个文件，支持 `自动 / 扇形 / 网格 / 列表` 四种展开视图及多种排序策略与手动拖拽排序。
  - 网格视图支持点击子目录原地钻取与返回、一键在系统文件管理器中打开；扇形视图沿弧线优雅展开自然比例预览与自适应标签宽度。
  - 通过 `bwrap` 沙箱按系统 `.thumbnailer` 登记表、视频 `ffmpeg`、PDF `mutool`/`gs` 及代码/文本迷你预览异步生成缩略图并共享 freedesktop 缓存与失败记忆。
- **智能隐藏与视觉融合**：
  - 提供 `始终显示`、`智能隐藏`（当浮动/活动/最大化窗口触及 Dock 时滑出避让；鼠标停在屏幕最底一行 1 个逻辑像素处按延迟拉出，触控/手写笔则沿边缘轻点或上滑拉出）与 `自动隐藏` 三种策略。
  - 与 `denial_topbar` 共享 `denial_shell_kit` 外观预设、五档材质模式、液态玻璃折射参数、图标滤镜着染及统一动效时钟。

程序坞偏好保存在 `~/.config/denial/plugins/denial_dock.json`，全局共享样式保存在同目录的 `denial_shell_kit.json`。

## 运行前提

- Denial 0.6.8+（Flutter 3.47.5 / Dart 3.13 插件运行时）。
- Dock 注册 `ShellWorkArea`，在 Denial 的多插件工作区集合机制下与顶栏各自保留对应屏幕边缘。
- 缩略图与桌面打开可选依赖：`bwrap`（沙箱隔离生成）、`ffmpeg`（视频封面）、`mutool` 或 `gs` / `papers-thumbnailer`（PDF 封面）、`xdg-open` / `gio`。

## 安装

```sh
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_dock
denial-plugins apply
```

如需退回上一个插件集配置，运行 `denial-plugins undo`。

## 开发测试

```sh
cd plugins/denial_dock
dart format --output=none --set-exit-if-changed lib test
dart analyze lib test
for test in test/*_test.dart; do dart run "$test" || exit 1; done
```

## 许可证

GPL-3.0-or-later。见 [LICENSE](LICENSE) 与 [LICENSES/GPL-3.0-only.txt](../../LICENSES/GPL-3.0-only.txt)。

[English](README.md)
