# Architecture

Denial Shell (`plugins/denial_shell`) is an external Denial plugin organized as a top-down package DAG: a package at Layer N may only import public entrypoints from Layer `< N`.

## Package Layers

| Layer | Package / Plugin | Scope |
|---:|---|---|
| 1 | `denial_design` | Theme tokens, glass and shaders, motion curves, vendored icons and fonts, shared controls, settings core, default `KitLook.mac` |
| 2 | `denial_services` | Headless probes, telemetry, audio spectrum, shared file thumbnails (`file_thumbs.dart`), pack helpers (`shell_pack_helpers.dart`), read-only evdev modifier probe (`evdev_modifier_probe.dart`), `detached_run`, `KitRequests`, `kitActions`, hooks, IPC |
| 3 | `denial_module_engine` | Pure-Dart `KitModSpec` schema, expression evaluator, renderer, default `mac` manifest, JSON user-pack loader/composer, `@ExtensionPoint` `ShellNativeExtension` / `ShellNativeUiExtension` registries, pack SDK barrels (`shell_pack_sdk.dart`, `shell_pack_ui_sdk.dart`) |
| 3 | `denial_window_frame_ui` | Lightweight persona-adaptive decorated window frame widgets, traffic light controls, quick-tile popovers, and window edge color probe (depends only on L1-L2 and `denial_flutter_sdk`) |
| 4 | `denial_topbar_ui` | Menu Bar, Dynamic Island, Control and Notification Centres, Spotlight, Widgets, Overview, built-in Windows 11 Fluent 2 atoms, fallback overlay host (`BaseOverlayFallbackPolicy`), Settings UI |
| 4 | `denial_dock_ui` | Dock, folder stacks, live window previews, Dock settings |
| 4 | `packs/*` | Bundled desktop pack packages compiled into `denial_shell` with strict L1-L3 boundaries (no peer imports, no `@Plugin()` / `denial_plugin:` declarations) |
| 5 | `denial_shell` | Unified `@Plugin()` entrypoint (`ShellSurface`, `ShellWorkArea`, `ShellAction`), bundling all 8 official desktops (`mac` + 7 `packs/*`) and also accepting external DI-injected `List<ShellNativeExtension>` plugins (leaves window frames untouched by default) |
| 5 | `denial_shell_window_frames` | Optional opt-in `@Plugin()` providing `@Provides(ShellWindowFrame)` for per-desktop custom window borders via `denial_window_frame_ui` (mutually exclusive with official `denial_window_frames`; no dependency on `denial_topbar_ui` or `packs/*`) |

## Bundled Desktop Packs and External Extensions

All 8 official desktops ship inside the single `plugins/denial_shell` plugin so Denial's Plugins UI stays clean. Unused desktops mount zero widgets, timers, or subscriptions at runtime.

| Package | Path | Scope |
|---|---|---|
| `windows_shell` | `packs/windows_shell` | Pure-Dart Windows 11 (`taskbar` / `windows`) look, preset, blueprint, and Fluent 2 surface manifest |
| `dux_shell` | `packs/dux_shell` | Flutter UI pack for Dux (also covers `material` / `dms`): capsule bar, Control Center, DDash, App Drawer, Dock, notifications, OSD |
| `gnome_shell` | `packs/gnome_shell` | Flutter UI pack for GNOME Adwaita: Activities bar and hot corner, Quick Settings, Date and Notifications, Activities Overview, OSD |
| `plasma_shell` | `packs/plasma_shell` | Flutter UI pack for KDE Plasma Breeze: floating panel, task manager, System Tray, Kickoff, KRunner, notifications, OSD |
| `omarchy_shell` | `packs/omarchy_shell` | Flutter UI pack for Omarchy: monospace Waybar, 10 color themes, `omarchy-menu` / Walker, notifications, OSD |
| `cosmic_shell` | `packs/cosmic_shell` | Flutter UI pack for Pop!_OS COSMIC: top panel, Applets panel, Date and Notifications, Applications Library, OSD |
| `noctalia_shell` | `packs/noctalia_shell` | Flutter UI pack for Noctalia / Capsule (`capsule`): capsule bar, right drawer, launcher, notifications, OSD |
| `denial_shader_pack` | `examples/plugins/denial_shader_pack` | Minimal external `@Plugin()` GLSL `.frag` shader pack example |

Bundled packages under `packs/*` and external standalone pack plugins may depend only on Layers 1-3, and (for UI packs) `denial_flutter_sdk`, not on `denial_topbar_ui`, `denial_dock_ui`, `denial_shell`, or peer packs.

Third-party developers can still ship standalone `@Plugin()` + `@Provides(ShellNativeExtension)` plugins or zero-code 4-JSON user skins under `~/.config/denial/plugins/shells/<id>/`. See [docs/desktop-pack-spec.md](docs/desktop-pack-spec.md).

## Design Notes

- **Data-driven presets and slot takeovers**: Preset labels (`ShellPreset.zhLabel`), chrome tokens (`KitChromeSpec`), desktop capabilities (`ShellManifestCapabilities`), and desktop icon policies (`DesktopIconsPresetPolicy`) are declared in data. Packs can claim standard slots (`omniLauncher`, `primaryOsd`, `imeHud`, `notificationBanner`, `windowSwitcher`) so `BaseOverlayFallbackPolicy` suppresses base macOS overlays without preset-ID branches in core UI.
- **Order-independent cold boot**: `kitStyle` and `kitPreset` keep their persisted IDs during startup and resolve via `KitLook.addBuiltinChangedListener` and `ShellPreset.addBuiltinChangedListener` once bundled or external packs register.
- **Pub source alignment for external repos**: Within this repository, packages share `path: ../../packages/...`. For standalone plugins published in separate Git repositories, all plugins in the same Denial Pub workspace must resolve `denial_design`, `denial_services`, and `denial_module_engine` from the same package source (matching `git:` ref or SDK version, without mixing `path:` and `git:`).
- **Vector rendering**: Prefer `KitIcons` or `KitCachedVector` for static icons; use `CustomPaint` for procedural or animated graphics.

## Verification

Package layers, bundled pack and standalone plugin boundaries, subprocess routing, filter safety, and repository conventions are checked by `dart tools/check_arch.dart --strict` and tested by `dart tools/check_arch_test.dart`.
