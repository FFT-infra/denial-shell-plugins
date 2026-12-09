# Denial Shell 插件（`denial_shell`）

统一 `@Plugin()` 入口插件，契约声明见 [`pubspec.yaml`](pubspec.yaml)，装配代码见 [`lib/denial_shell.dart`](lib/denial_shell.dart)。

## 安装

```sh
denial-plugins remove denial_topbar denial_dock denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

如需启用 QuickJS-ng 脚本包（`shells/` 与 `extensions/`），请额外编译安装一次原生 FFI 动态库：

```sh
sh ../../tools/build_qjs.sh
```

所有视觉系统、无头服务、声明式模块引擎与 UI 均严格分层存放在 `../../packages/`，详见 [ARCHITECTURE.md](../../ARCHITECTURE.md)。
