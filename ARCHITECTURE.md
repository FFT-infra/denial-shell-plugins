# Architecture

Denial Shell (`plugins/denial_shell`) is an external Denial plugin backed internally by a strict top-down DAG: a package at Layer N may only import public entrypoints of packages at Layer `< N`.

| Layer | Package / Plugin | Responsibility |
|---:|---|---|
| 1 | `denial_design` | Look/style tokens, glass & shaders, springs/morphs, vendored icons/fonts, canonical UI controls, single-schema Settings core |
| 2 | `denial_services` | Headless probes, telemetry, audio spectrum, audio/brightness/weather pack helpers (`shell_pack_helpers.dart`), `detached_run`, `KitRequests`, `kitActions`, hooks, IPC |
| 3 | `denial_module_engine` | Pure-Dart `KitModSpec` schema, expression evaluator, blueprints, native renderer, curated profiles (`mac`, `taskbar`, `omarchy`, `capsule`, `material`), QuickJS-ng FFI script runtime, `@ExtensionPoint` `ShellNativeExtension` & `ShellNativeUiExtension` registries |
| 4 | `denial_topbar_ui` | Menu Bar, Tray Fold, Dynamic Island, Control/Notification Centres, Widgets, Overview, flat 9-section Settings UI |
| 4 | `denial_dock_ui` | Wave-magnified Dock, folder stacks, live window previews, Dock settings |
| 5 | `denial_shell` | Thin `@Plugin()` entrypoint (`ShellSurface`, `ShellWorkArea`, `ShellAction`), consuming Denial-DI-injected `List<ShellNativeExtension>` desktop pack plugins |
| 5 | `dux_shell` | Standalone installable Denial `@Plugin()` (`@Provides(ShellNativeExtension)`) providing the 120Hz Dux Shell desktop pack; depends only on Layers 1–3 (`denial_design`, `denial_services`, `denial_module_engine`) with zero dependency on `denial_topbar_ui` or `denial_shell` |

## Three-Tier Extensibility Model

1. **4-JSON Desktop Packs (`shells/<id>/`)**: Zero-code skinning and layout composition following `docs/desktop-pack-spec.md`, driving generic capability atoms with zero preset hardcoding.
2. **QuickJS-ng Scripts (`examples/shells/`)**: Lightweight hot-reload widgets, launcher sources, and small shell tweaks without recompiling.
3. **Standalone 120Hz Native Dart Plugins (`plugins/<id>/`, `examples/plugins/denial_shader_pack/`)**: Full compiled Flutter desktop environments or GLSL `.frag` shader packs implementing `@Plugin()` + `@Provides(ShellNativeExtension)` / `ShellNativeUiExtension`, installed and removed directly via `denial-plugins add / remove / apply` with zero edits to `denial_shell`.

## Judgment Calls

- **`mac` golden baseline**: Keep the default `mac` preset visually and interactively faithful.
- **Lean L1–L3 surface for external desktop plugins**: Standalone `@Plugin()` desktop packs depend only on `denial_design`, `denial_services` (including `shell_pack_helpers.dart`), and `denial_module_engine` — never on `denial_topbar_ui`.
- **Order-independent cold boot**: `kitStyle` and `kitPreset` retain their raw persisted ID across cold boot and auto-resolve via `KitLook.addBuiltinChangedListener` / `ShellPreset.addBuiltinChangedListener` the moment injected native plugins register.
- **Pub same-source constraint for third-party Git repositories**: Inside this monorepo, `plugins/denial_shell` and `plugins/dux_shell` share `path: ../../packages/...` dependencies cleanly. When publishing a standalone third-party `@Provides(ShellNativeExtension)` plugin in a separate Git repository, all plugins in the same Denial Pub workspace must resolve `denial_design`, `denial_services`, and `denial_module_engine` from the exact same package source (matching `git:` ref or versioned SDK constraint, never mixing `path:` and `git:` for the same package name).
- **Crisp cached vectors**: Use `KitIcons` or `KitCachedVector` for static icons; reserve `CustomPaint` for continuous procedural or animated rendering.

## Enforcement

All structural invariants (layer DAG, zero privacy leaks, `detached_run` subprocess routing, Stagecraft `ImageFilterConfig.compose` ban, `BackdropFilter` safety, pure-Dart testability, `version: 0.0.0`, zero retired remnants) are enforced mechanically by `dart tools/check_arch.dart --strict`.
