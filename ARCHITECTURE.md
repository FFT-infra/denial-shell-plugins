# Architecture

Denial Shell (`plugins/denial_shell`) is an external Denial plugin organized as a top-down package DAG: a package at Layer N may only import public entrypoints from Layer `< N`.

## Package Layers

| Layer | Package / Plugin | Scope |
|---:|---|---|
| 1 | `denial_design` | Theme tokens, glass and shaders, motion curves, vendored icons and fonts, shared controls, settings core, default `KitLook.mac` |
| 2 | `denial_services` | Headless probes, telemetry, audio spectrum, shared file thumbnails (`file_thumbs.dart`), pack helpers (`shell_pack_helpers.dart`), `detached_run`, `KitRequests`, `kitActions`, hooks, IPC |
| 3 | `denial_module_engine` | Pure-Dart `KitModSpec` schema, expression evaluator, renderer, default `mac` manifest, JSON user-pack loader/composer, `@ExtensionPoint` `ShellNativeExtension` / `ShellNativeUiExtension` registries, pack SDK barrels (`shell_pack_sdk.dart`, `shell_pack_ui_sdk.dart`) |
| 4 | `denial_topbar_ui` | Menu Bar, Dynamic Island, Control and Notification Centres, Spotlight, Widgets, Overview, built-in Windows 11 Fluent 2 atoms, fallback overlay host (`BaseOverlayFallbackPolicy`), Settings UI |
| 4 | `denial_dock_ui` | Dock, folder stacks, live window previews, Dock settings |
| 5 | `denial_shell` | `@Plugin()` entrypoint (`ShellSurface`, `ShellWorkArea`, `ShellAction`), shipping `mac` as the built-in shell and loading injected `List<ShellNativeExtension>` packs (leaves window frames untouched by default) |
| 5 | `denial_shell_window_frames` | Optional opt-in `@Plugin()` providing `@Provides(ShellWindowFrame)` for per-desktop custom window borders (mutually exclusive with official `denial_window_frames`) |

## Desktop Packs and User Skins

`plugins/denial_shell` ships only `mac`. Additional desktop styles are installed on demand as plugins implementing `@Provides(ShellNativeExtension)` / `ShellNativeUiExtension`, or as pure-JSON packs under `~/.config/denial/plugins/shells/<id>/` (`pack.json`, `look.json`, `window_frame.json`, `manifest.json`).

| Plugin | Path | Scope |
|---|---|---|
| `denial_classic_shells` | `plugins/denial_classic_shells` | Pure-Dart manifest bundle for Windows 11 (`taskbar` / `windows`, using built-in Fluent 2 atoms in `denial_topbar_ui`) and lightweight fallbacks for `gnome`, `plasma`, `cosmic`, `omarchy`, and `capsule` |
| `dux_shell` | `plugins/dux_shell` | Flutter UI pack for Dux (also covers `material` / `dms`): capsule bar, Control Center, DDash, App Drawer, Dock, notifications, OSD |
| `gnome_shell` | `plugins/gnome_shell` | Flutter UI pack for GNOME Adwaita: Activities bar and hot corner, Quick Settings, Date and Notifications, Activities Overview, OSD |
| `plasma_shell` | `plugins/plasma_shell` | Flutter UI pack for KDE Plasma Breeze: floating panel, task manager, System Tray, Kickoff, KRunner, notifications, OSD |
| `omarchy_shell` | `plugins/omarchy_shell` | Flutter UI pack for Omarchy: monospace Waybar, 10 color themes, `omarchy-menu` / Walker, notifications, OSD |
| `cosmic_shell` | `plugins/cosmic_shell` | Flutter UI pack for Pop!_OS COSMIC: top panel, Applets panel, Date and Notifications, Applications Library, OSD |
| `noctalia_shell` | `plugins/noctalia_shell` | Flutter UI pack for Noctalia / Capsule (`capsule`): capsule bar, right drawer, launcher, notifications, OSD |
| `denial_shader_pack` | `examples/plugins/denial_shader_pack` | Minimal GLSL `.frag` shader pack example |

Standalone pack plugins may depend only on Layers 1-3, `denial_sdk`, and (for UI packs) `denial_flutter_sdk`, not on `denial_topbar_ui`, `denial_dock_ui`, or `denial_shell`.

See [docs/desktop-pack-spec.md](docs/desktop-pack-spec.md) for the Native Dart plugin SDK and JSON skin contract. Optional packs can be installed via `tools/install_packs.sh` or `denial-plugins add / remove / apply`.

## Design Notes

- **Data-driven presets and slot takeovers**: Preset labels (`ShellPreset.zhLabel`), chrome tokens (`KitChromeSpec`), desktop capabilities (`ShellManifestCapabilities`), and desktop icon policies (`DesktopIconsPresetPolicy`) are declared in data. Packs can claim standard slots (`omniLauncher`, `primaryOsd`, `imeHud`, `notificationBanner`, `windowSwitcher`) so `BaseOverlayFallbackPolicy` suppresses base macOS overlays without preset-ID branches in core UI.
- **Order-independent cold boot**: `kitStyle` and `kitPreset` keep their persisted IDs during startup and resolve via `KitLook.addBuiltinChangedListener` and `ShellPreset.addBuiltinChangedListener` once injected plugins or JSON packs register.
- **Pub source alignment for external repos**: Within this repository, plugins share `path: ../../packages/...`. For standalone plugins published in separate Git repositories, all plugins in the same Denial Pub workspace must resolve `denial_design`, `denial_services`, and `denial_module_engine` from the same package source (matching `git:` ref or SDK version, without mixing `path:` and `git:`).
- **Vector rendering**: Prefer `KitIcons` or `KitCachedVector` for static icons; use `CustomPaint` for procedural or animated graphics.

## Verification

Package layers, standalone plugin boundaries, subprocess routing, filter safety, and repository conventions are checked by `dart tools/check_arch.dart --strict` and tested by `dart tools/check_arch_test.dart`.
