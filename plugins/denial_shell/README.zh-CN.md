# Denial Shell 插件（`denial_shell`）

统一 `@Plugin()` 入口插件，契约声明见 [`pubspec.yaml`](pubspec.yaml)，装配代码见 [`lib/denial_shell.dart`](lib/denial_shell.dart)。

`denial_shell` 将全部 8 套官方桌面打包在同一个 Denial 插件内，同时在代码层通过 `../../packs/` 保持严格模块解耦：

- **内置桌面**：`mac`、Windows 11（`packs/windows_shell`）、Dux（`packs/dux_shell`，覆盖 `material` / `dms`）、GNOME Adwaita（`packs/gnome_shell`）、KDE Plasma Breeze（`packs/plasma_shell`）、Omarchy（`packs/omarchy_shell`）、COSMIC（`packs/cosmic_shell`）与 Noctalia（`packs/noctalia_shell`）。
- **可选自定义窗口边框**：`plugins/denial_shell_window_frames`（按需选装，`denial_shell` 默认不修改窗口边框）。
- **第三方扩展与用户纯 JSON 皮肤**：支持外部 `@Provides(ShellNativeExtension)` 插件（如 `examples/plugins/denial_shader_pack`）以及 `~/.config/denial/plugins/shells/<id>/` 下的零代码 4-JSON 皮肤。

## 安装

需要 Denial `>= 0.7.0`（最低 `0.6.14`）及 `denial-plugin-manager`。保留内置 `denial_desktop`，移除 `denial_top_bar`。`denial_shell` 默认不修改窗口边框，可与官方 `denial_window_frames` 共存：

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

所有视觉系统、无头服务、声明式模块引擎、UI 与桌面包均严格分层存放在 `../../packages/` 与 `../../packs/`，详见 [ARCHITECTURE.md](../../ARCHITECTURE.md) 与 [docs/desktop-pack-spec.md](../../docs/desktop-pack-spec.md)。
