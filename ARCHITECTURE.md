# Architecture

Denial Shell (`plugins/denial_shell`) is an external Denial plugin backed internally by a strict top-down DAG: a package at Layer N may only import public entrypoints of packages at Layer `< N`.

## Layer Map

| Layer | Package / Plugin | Responsibility |
|---:|---|---|
| 1 | `denial_design` | Look/style tokens, glass and shaders, springs/morphs, vendored icons/fonts, canonical UI controls, single-schema Settings core, and default `KitLook.mac` |
| 2 | `denial_services` | Headless probes, telemetry, audio spectrum, audio/brightness/weather pack helpers (`shell_pack_helpers.dart`), `detached_run`, `KitRequests`, `kitActions`, hooks, IPC |
| 3 | `denial_module_engine` | Pure-Dart `KitModSpec` schema, expression evaluator, blueprints, native renderer, default `mac` profile, pure-JSON user pack loader/composer (`desktop_pack_loader.dart`, `desktop_pack_composer.dart`), `@ExtensionPoint` `ShellNativeExtension` and `ShellNativeUiExtension` registries, and Desktop Pack SDK barrels (`shell_pack_sdk.dart`, `shell_pack_ui_sdk.dart`) |
| 4 | `denial_topbar_ui` | Menu Bar, Tray Fold, Dynamic Island, Control/Notification Centres, Widgets, Overview, flat Settings UI |
| 4 | `denial_dock_ui` | Wave-magnified Dock, folder stacks, live window previews, Dock settings |
| 5 | `denial_shell` | Thin `@Plugin()` entrypoint (`ShellSurface`, `ShellWorkArea`, `ShellAction`), shipping only `mac` as the built-in default desktop shell and consuming Denial-DI-injected `List<ShellNativeExtension>` desktop pack plugins |

## 1 + 1 + N + Pure-JSON User Skins Model

Denial Shell keeps the core lean while offering full extensibility without QuickJS:

1. **Core shell (`plugins/denial_shell`)**: Ships only `mac` as the built-in default desktop shell.
2. **Optional classic bundle (`plugins/denial_classic_shells`)**: One pure-Dart `@Plugin()` bundle providing the 7 classic desktop styles (`taskbar`, `gnome`, `plasma`, `cosmic`, `omarchy`, `capsule`, `material`) and legacy aliases.
3. **Standalone native packs (`plugins/dux_shell`, `examples/plugins/denial_shader_pack`, third-party plugins)**: Equal on-demand `@Plugin()` folders implementing `@Provides(ShellNativeExtension)` (or `ShellNativeUiExtension` for custom Flutter widget atoms, window frames, and settings sections).
4. **User-directory pure-JSON skins (`~/.config/denial/plugins/shells/<id>/`)**: Zero-code 4-JSON desktop packs (`pack.json`, `look.json`, `window_frame.json`, `manifest.json`) loaded and remixed through `desktop_pack_loader.dart` and `desktop_pack_composer.dart` with zero QuickJS runtime.

| Plugin | Path | Description |
|---|---|---|
| `denial_classic_shells` | `plugins/denial_classic_shells` | Optional pure-Dart bundle with 7 classic styles: `taskbar` (alias `windows`), `gnome`, `plasma`, `cosmic`, `omarchy`, `capsule` (aliases `noctalia`, `caelestia`, `hyprpanel`, `axshell`, `clavis`), and `material` (alias `dms`) |
| `dux_shell` | `plugins/dux_shell` | Standalone Flutter UI pack: independent capsule pill bar, 7-column Control Center, grouped notifications, interactive OSD, Niri gradient focus border |
| `denial_shader_pack` | `examples/plugins/denial_shader_pack` | Minimal standalone GLSL `.frag` shader pack example |

Every standalone plugin depends only on Layers 1-3 plus `denial_sdk` (and `denial_flutter_sdk` when providing UI), with zero dependency on `denial_topbar_ui`, `denial_dock_ui`, or `denial_shell`.

See [docs/desktop-pack-spec.md](docs/desktop-pack-spec.md) for both the Native Dart `@Plugin()` SDK and the User-Directory Pure-JSON Skin contract. Install optional packs with `tools/install_packs.sh` or directly via `denial-plugins add / remove / apply`.

## Judgment Calls

- **`mac` golden baseline**: Keep the built-in default `mac` preset visually and interactively faithful. All other official desktop styles ship as optional installable plugins.
- **No QuickJS runtime**: The QuickJS-ng FFI script runtime, `native/denial_qjs/`, `examples/shells/`, `examples/extensions/`, `tools/build_qjs.sh`, `docs/script-sdk/`, and duplicate repo-level `shells/` / `builtin_shell_packs.g.dart` sync pipeline are retired.
- **Data-driven preset metadata**: Presets carry optional `zhLabel` directly on `ShellPreset`, and chrome details such as `desktopIconCornerRadius` live on `KitChromeSpec` rather than hardcoded preset-ID switches in UI code.
- **Lean L1-L3 surface for external plugins**: Standalone `@Plugin()` desktop packs may only import `denial_design`, `denial_services`, `denial_module_engine`, `denial_sdk`, and (for UI packs) `denial_flutter_sdk`, never `denial_topbar_ui`, `denial_dock_ui`, or `denial_shell`.
- **Order-independent cold boot**: `kitStyle` and `kitPreset` retain their raw persisted ID across cold boot and auto-resolve via `KitLook.addBuiltinChangedListener` and `ShellPreset.addBuiltinChangedListener` the moment injected native plugins or user pure-JSON packs register.
- **Pub same-source constraint for third-party Git repositories**: Inside this monorepo, `plugins/denial_shell` and standalone pack plugins share `path: ../../packages/...` dependencies cleanly. When publishing a standalone third-party `@Provides(ShellNativeExtension)` plugin in a separate Git repository, all plugins in the same Denial Pub workspace must resolve `denial_design`, `denial_services`, and `denial_module_engine` from the exact same package source (matching `git:` ref or versioned SDK constraint, never mixing `path:` and `git:` for the same package name).
- **Crisp cached vectors**: Use `KitIcons` or `KitCachedVector` for static icons; reserve `CustomPaint` for continuous procedural or animated rendering.

## Enforcement

All structural invariants (layer DAG, standalone plugin boundaries and contracts, zero privacy leaks, `detached_run` subprocess routing, Stagecraft `ImageFilterConfig.compose` ban, `BackdropFilter` safety, pure-Dart testability, `version: 0.0.0`, zero retired remnants, and zero middle-dot typography in docs/comments) are enforced mechanically by `dart tools/check_arch.dart --strict` and verified by `dart tools/check_arch_test.dart`.
