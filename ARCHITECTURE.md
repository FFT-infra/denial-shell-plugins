# Architecture

Denial Shell (`plugins/denial_shell`) is one external Denial plugin backed internally by a strict top-down DAG: a package at Layer N may only import public entrypoints of packages at Layer `< N`.

| Layer | Package / Plugin | Responsibility |
|---:|---|---|
| 1 | `denial_design` | Look/style tokens, glass & shaders, springs/morphs, vendored icons/fonts, canonical UI controls, single-schema Settings core |
| 2 | `denial_services` | Headless probes, telemetry, audio spectrum, `detached_run`, `KitRequests`, `kitActions`, hooks, IPC |
| 3 | `denial_module_engine` | Pure-Dart `KitModSpec` schema, expression evaluator, blueprints, native renderer, 5 curated profiles (`mac`, `taskbar`, `omarchy`, `capsule`, `material`), QuickJS-ng FFI script runtime |
| 4 | `denial_topbar_ui` | Menu Bar, Tray Fold, Dynamic Island, Control/Notification Centres, Widgets, Overview, flat 9-section Settings UI |
| 4 | `denial_dock_ui` | Wave-magnified Dock, folder stacks, live window previews, Dock settings |
| 5 | `denial_shell` | Thin `@Plugin()` entrypoint (`ShellSurface`, `ShellWorkArea`, `ShellAction`), consuming injected `List<ShellNativeExtension>` desktop pack plugins |
| 5 | `dux_shell` | Standalone installable Denial plugin (`@Provides(ShellNativeExtension)`) providing the 120Hz Dux Shell desktop pack with zero hard dependency from `denial_shell` |

## Judgment Calls

- **`mac` golden baseline**: Keep the default `mac` preset visually and interactively faithful.
- **Single-folder Desktop Pack contract**: Every official and user pure-JSON desktop style under `shells/<id>/` follows `docs/desktop-pack-spec.md` (4 JSON files driving generic capability atoms with zero preset hardcoding).
- **Composable native desktop plugins**: Full 120Hz custom desktop environments (such as `plugins/dux_shell` or third-party themes) implement `@Provides(ShellNativeExtension)` / `ShellNativeUiExtension` and are installed or removed directly through `denial-plugins add / remove / apply` without modifying `denial_shell`.
- **Crisp cached vectors**: Use `KitIcons` or `KitCachedVector` for static icons; reserve `CustomPaint` for continuous procedural or animated rendering.

## Enforcement

All structural invariants (layer DAG, zero privacy leaks, `detached_run` subprocess routing, Stagecraft `ImageFilterConfig.compose` ban, `BackdropFilter` safety, pure-Dart testability, `version: 0.0.0`, zero retired remnants) are enforced mechanically by `dart tools/check_arch.dart`.
