# Architecture

This repository implements **Denial Shell** (`plugins/denial_shell`), a unified, modular, themeable Wayland desktop shell plugin for [Denial](https://github.com/denialwm/denial).

## Design Principles

1. **Pixel-faithful `mac` golden baseline**: The default `mac` preset (menu bar layout, continuous Clear-to-Tinted Liquid Glass optics, Dynamic Island springs & cursor absorption, inline tray fold, Control Centre, Notification Centre & Widgets, and smootherstep wave Dock) is the golden baseline and must never regress visually or interactively.
2. **One unified declarative module & preset engine**: Built-in capability atoms, alternative desktop presets (Windows 11, GNOME, Plasma, HyprPanel, Material, Noctalia, Caelestia, Ax-Shell, Omarchy, COSMIC, Cutefish), and user-created modules share one `KitModSpec` schema, one native `KitModRenderer`, one Look token system, and one bidirectional `kitActions` registry—eliminating parallel hardcoded shell forks.
3. **Headless services, skin-aware UI**: System probes, D-Bus/MPRIS/PipeWire feeds, clipboard, caffeine, night light, telemetry, IPC, and event hooks live in `denial_services`. Visible controls and panels consume `KitStyle` / `KitLook` tokens and declarative `PresetPanelPacks`.
4. **Single plugin externally, strict layered DAG internally**: Externally assembled as one cohesive Denial plugin (`plugins/denial_shell`); internally split into 6 strictly layered Dart packages with zero circular dependencies and zero cross-package `src/` imports.
5. **Zero remnants & automated enforcement**: Legacy V1 custom registries, hardcoded multi-shell forks, and transitional dual-plugin wrappers are completely removed and permanently locked out by `tools/check_arch.dart`.

## Package Dependency Layers (Strict Top-Down DAG)

A package at Layer N may only import packages at Layer < N, and cross-package imports must target public library entrypoints (never another package's `src/` internals).

```text
Layer 1 — packages/denial_design
  Visual system & UI primitives: KitLook, KitStyle, KitMaterial, KitGlass,
  kit_rrect_surface.frag shader, KitSprings, KitMotion, KitCachedVector,
  KitLayer, KitControls (continuous macOS Liquid Glass slider & archetype controls),
  KitIcons (vendored CupertinoIcons.ttf), KitTypography (vendored Inter),
  KitGlyphs, MacKit, TileGrid, KitStore, KitSettings window chrome.
  Depends on: flutter, flutter_riverpod, denial_flutter_sdk.

Layer 2 — packages/denial_services
  Headless Linux & Denial system services + unified bidirectional actions/automation:
  system telemetry, caffeine, night light, clipboard history, Wi-Fi/hotspot probe,
  PipeWire AudioSpectrumFeed, media art & color extraction, mic usage watcher,
  screen tools, recent items, kitActions registry, KitEventHooks, KitIpcServer.
  Depends on: denial_design, dbus, flutter, flutter_riverpod, denial_flutter_sdk.

Layer 3 — packages/denial_module_engine
  Unified declarative module & preset engine:
  pure-Dart mod_schema, mod_eval, mod_blueprints, mod_registry, PresetPanelPacks,
  ShellPreset, KitOptions, KitPart, KitTiles, KitWidgets, KitReserve,
  native KitModRenderer (GlassCard, KitIcons, list/expandable/tabs/input/popover/atom),
  KitModAtomRegistry, KitModPanelScope, KitOptionsUI, and surface coordination bus.
  Depends on: denial_design, denial_services, flutter, flutter_riverpod, denial_flutter_sdk.

Layer 4 — Feature UI Packages (strictly independent peers, zero cross-imports)
  - packages/denial_studio_ui  : Unified Shell Studio (WYSIWYG Module Studio, Built-in
                                 Panel Cloner, Actions/Hooks/IPC Automation page).
  - packages/denial_topbar_ui  : Menu Bar, Tray Fold & Search, Dynamic Island
                                 (island_blob.frag), Control Centre, Notification Centre,
                                 Widgets, Workspace Overview, first-class skin-aware
                                 shell atoms, Appearance / Look / Bar settings.
  - packages/denial_dock_ui    : Floating Dock / taskbar container, wave magnification,
                                 folder stacks, live window previews, Dock settings.
  Depends on: denial_design, denial_services, denial_module_engine.

Layer 5 — Unified Plugin Entrypoint
  - plugins/denial_shell       : Thin Denial @Plugin() entrypoint declaring
                                 DenialTopBarSurface, DenialDockSurface,
                                 DenialTopBarWorkArea, DenialDockWorkArea, and all
                                 Bar & Dock ShellAction providers.
  Depends on: Layer 1–4 packages, denial_sdk, denial_flutter_sdk.
```

## Hard Invariants (Enforced by `tools/check_arch.dart` & Guard Tests)

1. **Zero Personal / Machine Data Leaks**: No personal usernames, `/Users/...`, `/Volumes/...`, non-synthetic `/home/<user>/`, private tunnel/proxy IPs, or SSH targets anywhere in committed files.
2. **BackdropFilter Safety**: Never wrap a `BackdropFilter` inside `Opacity`, `FadeTransition`, or `ImageFiltered`; fade glass through `ShellBackdropBlur.opacity` or material alpha channels.
3. **Crisp Single-Sample AA Rendering**: Static icons must use the vendored icon font (`KitIcons`) or `KitCachedVector` (cached multisampled raster), never raw uncached `CustomPaint`.
4. **No Raw `Process.*` in UI Packages**: All subprocess invocations must route through `packages/denial_services/lib/detached_run.dart`.
5. **Pure-Dart Core Testability**: Schema, expression evaluator, preset packs, layout/grid math, action routing, and telemetry parsers remain free of Flutter imports so the full unit suite runs directly under `dart`.
6. **Zero Remnants**: Retired files and directories (`packages/denial_shell_kit`, `plugins/denial_topbar`, `plugins/denial_dock`, legacy V1 custom modules, hardcoded `cc_shells/` and `nc_shell_views.dart`) are permanently forbidden by `tools/check_arch.dart`.

## Verification Commands

```sh
# 1. Automated architecture, layer DAG, retired-path, and privacy guard
dart tools/check_arch.dart

# 2. Static analysis across every package and plugin
for d in packages/* plugins/*; do
  (cd "$d" && dart analyze lib $([ -d test ] && echo test))
done

# 3. Full pure-Dart unit test suite (106+ tests)
for d in packages/*; do
  [ -d "$d/test" ] || continue
  for t in "$d"/test/*_test.dart; do (cd "$d" && dart "$t"); done
done
```
