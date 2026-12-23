# Denial Shell 插件（`denial_shell`）

统一 `@Plugin()` 入口插件，契约声明见 [`pubspec.yaml`](pubspec.yaml)，装配代码见 [`lib/denial_shell.dart`](lib/denial_shell.dart)。

Denial Shell 默认仅在 `plugins/denial_shell` 内置 `mac`，其余桌面风格按需安装：

- **核心插件（`plugins/denial_shell`）**：默认仅内置 `mac` 桌面风格。
- **经典风格合集包（`plugins/denial_classic_shells`）**：可选纯 Dart 清单合集包，提供 Windows 11（`taskbar` / `windows`）及 `gnome`、`plasma`、`cosmic`、`omarchy`、`capsule` 的轻量回退定义。
- **独立 Flutter UI 风格包**：`plugins/dux_shell`（覆盖 `material` / `dms`）、`plugins/gnome_shell`、`plugins/plasma_shell`、`plugins/omarchy_shell`、`plugins/cosmic_shell`、`plugins/noctalia_shell`，以及 `examples/plugins/denial_shader_pack` 和第三方 `@Provides(ShellNativeExtension)` 插件。
- **用户纯 JSON 皮肤（`~/.config/denial/plugins/shells/<id>/`）**：零代码 4-JSON 皮肤，可在设置内克隆混搭，或通过 `denial-shell pack` 命令管理。

## 安装核心插件

需要 Denial `>= 0.7.0`（最低 `0.6.14`）及 `denial-plugin-manager`。保留内置 `denial_desktop`，移除 `denial_top_bar`。`denial_shell` 默认不修改窗口边框，可与官方 `denial_window_frames` 共存（如需自定义边框请选装 `plugins/denial_shell_window_frames`）：

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

## 可选桌面风格包插件

```sh
# 经典风格合集包（Windows 11 及轻量回退定义）
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_classic_shells

# 独立 Flutter UI 风格包（按需选择安装）
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/dux_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/gnome_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/plasma_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/omarchy_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/cosmic_shell
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/noctalia_shell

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
