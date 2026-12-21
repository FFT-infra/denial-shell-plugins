# Denial Shell 插件（`denial_shell`）

统一 `@Plugin()` 入口插件，契约声明见 [`pubspec.yaml`](pubspec.yaml)，装配代码见 [`lib/denial_shell.dart`](lib/denial_shell.dart)。

Denial Shell 采用 **1 + 1 + N + 纯 JSON 用户皮肤** 架构（无 QuickJS 运行时）：

- **核心插件（`plugins/denial_shell`）**：默认仅内置 `mac` 桌面风格。
- **经典风格合集包（`plugins/denial_classic_shells`）**：一个可选的纯 Dart `@Plugin()` 合集包，提供 7 套经典桌面风格（`taskbar`、`gnome`、`plasma`、`cosmic`、`omarchy`、`capsule`、`material`）。
- **独立原生风格包（`plugins/dux_shell`、`examples/plugins/denial_shader_pack` 及第三方插件）**：按需安装的独立 `@Plugin()` 包，通过 `@Provides(ShellNativeExtension)` 动态注入。
- **用户纯 JSON 皮肤（`~/.config/denial/plugins/shells/<id>/`）**：零代码 4-JSON 皮肤，可在设置内克隆混搭，或通过 `denial-shell pack` 命令管理。

## 安装核心插件

需要 Denial `>= 0.7.0`（最低 `0.6.14`）及 `denial-plugin-manager`。保留内置 `denial_desktop`，移除 `denial_top_bar`（若已安装 `denial_window_frames` 也需先移除）：

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

## 可选桌面风格包插件

```sh
# 7 套经典风格合集包（taskbar/windows、gnome、plasma、cosmic、omarchy、capsule、material）
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_classic_shells

# 独立 Dux Shell（独立胶囊顶栏、7 列控制中心、分组通知中心、交互式 OSD、Niri 渐变边框）
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/dux_shell

denial-plugins apply
```

或在本地克隆仓库后通过辅助脚本安装：

```sh
sh tools/install_packs.sh denial_classic_shells
sh tools/install_packs.sh dux_shell
sh tools/install_packs.sh --all
```

卸载某个风格包（无需改动 `denial_shell`）：

```sh
denial-plugins remove dux_shell
denial-plugins apply
```

所有视觉系统、无头服务、声明式模块引擎与 UI 均严格分层存放在 `../../packages/`，详见 [ARCHITECTURE.md](../../ARCHITECTURE.md) 与 [docs/desktop-pack-spec.md](../../docs/desktop-pack-spec.md)。
