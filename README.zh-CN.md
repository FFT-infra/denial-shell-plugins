# Denial Shell 插件集

面向 [Denial](https://github.com/denialwm/denial) 桌面合成器的模块化外壳插件套装，包含菜单栏、灵动岛、液态玻璃控制中心、通知中心与桌面小组件、工作区总览以及带波浪放大和文件夹堆叠的程序坞。

每个插件均为独立的 Dart 包并共用底层的共享 UI 组件库，可按需单独安装，也可成套启用并实时联动。

| 包 | 路径 | 说明 |
| --- | --- | --- |
| `denial_topbar` | [`plugins/denial_topbar`](plugins/denial_topbar) | 四边可停靠/悬浮菜单栏、多活动灵动岛、模块化液态玻璃控制中心与双栏控制库、通知中心与可交互小组件画廊及工作区总览。 |
| `denial_dock` | [`plugins/denial_dock`](plugins/denial_dock) | 悬浮程序坞：波浪放大、实时窗口预览与最小化缩略图、固定/运行/最近分区、文件夹堆叠（扇形/网格/列表及多类型文件封面）与智能避让隐藏。 |
| `denial_shell_kit` | [`packages/denial_shell_kit`](packages/denial_shell_kit) | 共享核心库：五档表面材质（跟随系统 / 液态玻璃 / 玻璃 / 单纯模糊 / 实底）、多套外壳预设与外观工坊、统一动效时钟、弹层管理、自定义模块工坊及共享配置存储。 |

`plugins.yaml` 为 Denial 插件管理器提供可安装插件清单。

## 协同架构

两个插件均运行于 Denial 的同一 shell 进程内并共享 `denial_shell_kit`，外观、材质、缩放比例与动效倍速在一侧调整后会立即同步至全局：

- **工作区边界（Work Area）**：`denial_topbar` 实现 `ShellWorkArea` 并负责为所在边缘预留窗口避让区域；`denial_dock` 实现 `DockWorkArea` 并支持同边自动避让（`avoidReservedEdge`）。
- **共享配置与独立配置**：全局外观预设、配色微调、材质档位、液态玻璃参数、自定义模块和动效速度保存在 `~/.config/denial/plugins/denial_shell_kit.json`；顶栏与程序坞各自的排布及交互设置分别存储在 `denial_topbar.json` 与 `denial_dock.json`。
- **模块化不锁死**：任意预设下均可独立调整部件排布、开关与滑块形态、控制中心铺排方式，以及通过自定义模块工坊拼装自定义组件。

## 安装

```sh
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_topbar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_dock
denial-plugins apply
```

由于顶栏声明了独占的 `ShellWorkArea`，应用前请先移除 Denial 自带顶栏：

```sh
denial-plugins remove denial_top_bar
```

如需回退至之前的插件组合，可执行 `denial-plugins undo`。

## 本地 IPC 控制通道

`denial_topbar` 默认提供零轮询本地 Unix 套接字 `$XDG_RUNTIME_DIR/denial-shell.sock`（同时支持命令文件 `~/.config/denial/plugins/denial_shell.ipc`），可直接绑定系统快捷键或脚本驱动任意外壳动作：

```sh
# 查询状态或列出全部可用动作
printf 'status\n' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/denial-shell.sock"
printf 'list-actions\n' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/denial-shell.sock"

# 触发动作、切换预设、打开面板或进入实时桌面编辑模式
printf 'action panel.control_center\n' | socat - UNIX-CONNECT:"$XDG_RUNTIME_DIR/denial-shell.sock"
printf 'preset mac\n' > ~/.config/denial/plugins/denial_shell.ipc
printf 'editmode toggle\n' > ~/.config/denial/plugins/denial_shell.ipc
```

## 详细文档

- 顶栏文档：[中文](plugins/denial_topbar/README.zh-CN.md) · [English](plugins/denial_topbar/README.md)
- 程序坞文档：[中文](plugins/denial_dock/README.zh-CN.md) · [English](plugins/denial_dock/README.md)
- English Overview: [README.md](README.md)

## 许可证

GPL-3.0-or-later。详见 [LICENSE](LICENSE) 与 [LICENSES/GPL-3.0-only.txt](LICENSES/GPL-3.0-only.txt)。
