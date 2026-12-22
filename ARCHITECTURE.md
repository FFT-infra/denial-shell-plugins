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
2. **Optional classic bundle (`plugins/denial_classic_shells`)**: One pure-Dart `@Plugin()` bundle providing Windows 11 (`taskbar`) plus lightweight pure-Dart fallbacks for `gnome`, `plasma`, `cosmic`, `omarchy`, and `capsule` (`material` / `dms` merged into `dux_shell`).
3. **Standalone flagship native packs (`plugins/dux_shell`, `plugins/gnome_shell`, `plugins/plasma_shell`, `plugins/omarchy_shell`, `plugins/cosmic_shell`, `plugins/noctalia_shell`, `examples/plugins/denial_shader_pack`, third-party plugins)**: Equal on-demand `@Plugin()` folders implementing `@Provides(ShellNativeExtension)` / `ShellNativeUiExtension` with 120Hz custom Flutter widget atoms, window frames, launchers, OSDs, and settings sections.
4. **User-directory pure-JSON skins (`~/.config/denial/plugins/shells/<id>/`)**: Zero-code 4-JSON desktop packs (`pack.json`, `look.json`, `window_frame.json`, `manifest.json`) loaded and remixed through `desktop_pack_loader.dart` and `desktop_pack_composer.dart` with zero QuickJS runtime.

| Plugin | Path | Description |
|---|---|---|
| `denial_classic_shells` | `plugins/denial_classic_shells` | Optional pure-Dart bundle providing Windows 11 Fluent 2 (`taskbar`, alias `windows`) and lightweight fallback definitions for `gnome`, `plasma`, `cosmic`, `omarchy`, and `capsule` |
| `dux_shell` | `plugins/dux_shell` | Standalone 120Hz Flutter UI pack (absorbs `material` / `dms`): independent capsule pill bar, 7-column Control Center, DDash, App Drawer, floating Dock, grouped notifications, interactive OSD, Niri gradient focus border |
| `gnome_shell` | `plugins/gnome_shell` | Standalone 120Hz GNOME 46/47/48 Adwaita pack: Activities dynamic workspace pills, inline accordion Quick Settings, centered dual-pane Date and Notifications popover, Activities Overview launcher, Adwaita OSD |
| `plasma_shell` | `plugins/plasma_shell` | Standalone 120Hz KDE Plasma 6 Breeze pack: floating `defloatOnTouch` bottom panel, Icon-Only Task Manager, multi-tab Breeze System Tray applet, Kickoff launcher, Calendar and Notifications popover, Breeze OSD |
| `omarchy_shell` | `plugins/omarchy_shell` | Standalone 120Hz Omarchy pack: 0px sharp monospace Waybar, 10 official live-switching color themes, keyboard-first `omarchy-menu` and Walker launcher, Mako notifications, SwayOSD |
| `cosmic_shell` | `plugins/cosmic_shell` | Standalone 120Hz Pop!_OS COSMIC pack: libcosmic slate/teal top panel, multi-tab COSMIC Applets panel, Date and Notifications popover, Applications Library launcher, COSMIC OSD |
| `noctalia_shell` | `plugins/noctalia_shell` | Standalone 120Hz Noctalia / Capsule (`capsule`) pack: concave-corner capsule bar, 396px full-height right drawer with live HCT wallpaper accents, audio spectrum visualizer, vitals rings, launcher, glowing capsule OSD |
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
