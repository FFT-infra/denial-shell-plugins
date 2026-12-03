# Architecture

This repository builds a modular, themeable Wayland desktop shell for [Denial](https://github.com/denialwm/denial).

## Design Goals

1. **Pixel-faithful `mac` golden baseline**: The default `mac` preset (menu bar layout, Liquid Glass materials, Dynamic Island springs & cursor absorption, inline tray folding, Control Centre, Notification Centre & Widgets, floating wave Dock) is the golden baseline and must never regress visually or interactively.
2. **One unified module & preset system**: Built-in modules and user-created modules share the same schema, registry, look tokens, data bindings, and action bus. Alternative desktop presets (e.g., Windows 11, GNOME, HyprPanel, Material/Noctalia, Omarchy) are expressed declaratively through Look tokens, container placement, and module trees—not hardcoded parallel UI forks.
3. **Headless services, customizable UI**: System state, D-Bus/IPC probes, and control commands live in headless services; visible surfaces (including Wi-Fi, Bluetooth, audio, notifications, Control Centre, Dock styles, and top bar popovers) consume look tokens and declarative/composable layouts.
4. **Single unified plugin externally, strict multi-package modularity internally**: Internally split into strictly layered Dart packages with unidirectional dependencies; externally assembled as one cohesive shell plugin (`plugins/denial_shell`) so presets, unified settings, and surface toggles work seamlessly together.
5. **Zero remnants & Agent-friendly engineering**: No dead code, no parallel legacy V1/V2 registries, no God files, pure-Dart testable core logic, and automated architecture checks in `tools/check_arch.dart`.

## Package Dependency Layers (Strict Top-Down DAG)

Lower layers MUST NEVER import higher layers. Cross-package imports must use public package entrypoints, never internal `src/` paths.

```text
Layer 1 — packages/denial_design
  Pure visual system & primitives: KitLook, KitStyle, KitMaterial, KitGlass,
  shaders, KitSprings, KitMotion, KitCachedVector, KitLayer, KitControls,
  KitIcons (Cupertino/SF icon font + Inter typography), EditableGrid.
  Depends on: flutter, denial_flutter_sdk (theme/surfaces only).

Layer 2 — packages/denial_services
  Headless Linux & Denial system services + unified bidirectional actions/bindings:
  audio, brightness, Wi-Fi, Bluetooth, battery, media/MPRIS, telemetry,
  notifications, workspaces, caffeine, night light, clipboard, screen tools,
  external data source runner (shell poll/stream, HTTP, persistent state),
  single KitActionRegistry (kitActions), KitEventHooks, KitIpcServer, KitStore.
  Depends on: denial_design (tokens/l10n only where needed), dbus, flutter_riverpod, denial_flutter_sdk.

Layer 3 — packages/denial_module_engine
  Single unified ShellModule protocol, multi-host registry (Bar, Dock,
  Control Centre, Widget Board), declarative node schema & native-grade renderer
  (using KitGlass/KitMaterial, KitIcons, KitLayer, KitCachedVector, list/subpage/tabs),
  skin-aware headless atoms, and declarative Preset Pack schema & loader.
  Depends on: denial_design, denial_services.

Layer 4 — Feature UI Packages
  - packages/denial_topbar_ui   : Menu bar container, tray fold/search, Dynamic Island engine.
  - packages/denial_dock_ui     : Dock/taskbar container, wave magnification, folder stacks.
  - packages/denial_panels_ui   : Control Centre, Notification Centre, Widget Board, Workspace Overview.
  - packages/denial_studio_ui   : Unified Shell Studio (Presets & Look, Surfaces, Module Studio, Actions/Hooks).
  Depends on: denial_design, denial_services, denial_module_engine.

Layer 5 — Plugin Entrypoint
  - plugins/denial_shell        : Thin Denial @Plugin() wiring layer exposing
                                  ShellSurface, ShellWorkArea, and ShellAction providers.
  Depends on: Layer 1–4 packages, denial_sdk, denial_flutter_sdk.
```

> **Migration note**: While refactoring on `refactor/modular-shell`, legacy packages (`denial_shell_kit`, `denial_topbar`, `denial_dock`) are dismantled phase by phase into the layers above until zero legacy remnants remain.

## Hard Invariants (Enforced by `tools/check_arch.dart`)

1. **Zero Personal / Machine Data Leaks**: No personal usernames, home/volume absolute paths (`/Users/...`, `/home/...`, `/Volumes/...`), local machine hostnames, LAN IPs, or passwords anywhere in the repository.
2. **BackdropFilter Safety**: Never wrap a `BackdropFilter` inside `Opacity`, `FadeTransition`, or `ImageFiltered`—use `ShellBackdropBlur.opacity` or material alpha channels.
3. **Crisp Icon Rendering**: Static vector icons on Denial's single-sample root surface must use the vendored icon font (`KitIcons`/`BarIcons`) or `KitCachedVector` (2x/4x MSAA cache), never raw uncached `CustomPaint`.
4. **Pure-Dart Core Tests**: Schema models, binding evaluators, layout/grid math, preset serialization, action routing, and migration helpers must stay free of Flutter imports so `dart test` runs in under a second.
5. **Zero Remnants**: When replacing a legacy subsystem, remove its old code, registry, settings fields, and UI entrypoints completely—retain only minimal one-shot config migration helpers at the persistence boundary.

## Verification Commands

```sh
# 1. Automated architecture, privacy, and hygiene guard
dart tools/check_arch.dart

# 2. Static analysis across all packages & plugins
for d in packages/* plugins/*; do (cd "$d" && dart analyze lib test); done

# 3. Run all pure-Dart unit tests
for d in packages/* plugins/*; do
  if [ -d "$d/test" ]; then
    for t in "$d"/test/*_test.dart; do (cd "$d" && dart "$t"); done
  fi
done
```
