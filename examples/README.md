# Denial Shell Plugin Examples (`examples/`)

This directory contains minimal standalone Denial `@Plugin()` examples demonstrating how to extend Denial Shell at 120Hz via `@Provides(ShellNativeExtension)` without modifying `plugins/denial_shell`.

## Available Examples

| Example | Path | Demonstrates |
| --- | --- | --- |
| Ambient Shader Pack | `examples/plugins/denial_shader_pack` | Minimal ~35-line `@Plugin()` providing a custom GLSL `.frag` shader asset via `ShellNativeExtension` |

For full production desktop pack plugins in this repository:
- `plugins/denial_classic_shells`: Optional pure-Dart collection plugin contributing 7 classic styles (`taskbar`, `gnome`, `plasma`, `cosmic`, `omarchy`, `capsule`, `material`) using `package:denial_module_engine/shell_pack_sdk.dart`.
- `plugins/dux_shell`: Standalone 120Hz native Flutter desktop environment plugin using `package:denial_module_engine/shell_pack_ui_sdk.dart`.
- User-directory pure-JSON skins (`~/.config/denial/plugins/shells/<id>/`): See [`docs/desktop-pack-spec.md`](../docs/desktop-pack-spec.md).

## Installing an Example Plugin

```bash
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path examples/plugins/denial_shader_pack
denial-plugins apply
```

Remove it anytime:

```bash
denial-plugins remove denial_shader_pack
denial-plugins apply
```
