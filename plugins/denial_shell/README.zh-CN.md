# Denial Shell 插件（`denial_shell`）

统一 `@Plugin()` 入口插件，契约声明见 [`pubspec.yaml`](pubspec.yaml)，装配代码见 [`lib/denial_shell.dart`](lib/denial_shell.dart)。

## 安装

需要 Denial `>= 0.7.0`（最低 `0.6.14`）及 `denial-plugin-manager`。保留内置 `denial_desktop`，移除 `denial_top_bar`（若已安装 `denial_window_frames` 也需先移除）：

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

如需启用可选的 QuickJS-ng 脚本包（`shells/` 与 `extensions/`），克隆仓库后编译安装一次原生 FFI 动态库即可：

```sh
git clone https://github.com/FFT-infra/denial-shell-plugins.git
cd denial-shell-plugins && sh tools/build_qjs.sh
```

所有视觉系统、无头服务、声明式模块引擎与 UI 均严格分层存放在 `../../packages/`，详见 [ARCHITECTURE.md](../../ARCHITECTURE.md)。
