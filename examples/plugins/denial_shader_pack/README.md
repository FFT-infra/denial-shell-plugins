# Denial Ambient Shader Pack (Example Plugin)

Minimal 35-line example showing how to package a custom GLSL `.frag` shader (or a full 120Hz native desktop pack) as an installable Denial `@Plugin()` providing `@Provides(ShellNativeExtension)` without modifying `plugins/denial_shell`.

## Install / Remove

```bash
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path examples/plugins/denial_shader_pack
denial-plugins apply

# Remove when no longer needed:
denial-plugins remove denial_shader_pack
denial-plugins apply
```

For a full 120Hz desktop environment plugin (`ShellNativeUiExtension` with custom atoms, manifests, and settings sections), see `plugins/dux_shell/`.
