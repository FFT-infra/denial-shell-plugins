# Desktop Pack Specification

Denial Shell bundles all 8 official desktops inside the single `plugins/denial_shell` plugin via decoupled packages under `packs/`. Third-party and user desktop styles can be added in two ways:

1. **External native Dart `@Plugin()` desktop packs** (`ShellNativeExtension` / `ShellNativeUiExtension`) installed via `denial-plugins`.
2. **User-directory pure-JSON 4-JSON skins** under `~/.config/denial/plugins/shells/<id>/` loaded and remixed at runtime by `desktop_pack_loader.dart` and `desktop_pack_composer.dart`.

---

## 1. Repository Layout

| Role | Package | Pack IDs / Aliases |
|---|---|---|
| Main plugin | `plugins/denial_shell` | Built-in `mac` plus all 7 bundled `packs/*` desktops |
| Optional window frames plugin | `plugins/denial_shell_window_frames` | Opt-in `ShellWindowFrame` provider (omitted by default) |
| Bundled pack (pure Dart) | `packs/windows_shell` | `taskbar` (`windows`, `windows_shell`) |
| Bundled UI pack | `packs/dux_shell` | `dux` (`dux_shell`, `material`, `dms`) |
| Bundled UI pack | `packs/gnome_shell` | `gnome` (`adwaita`, `gnome_shell`) |
| Bundled UI pack | `packs/plasma_shell` | `plasma` (`kde`, `breeze`, `plasma_shell`) |
| Bundled UI pack | `packs/omarchy_shell` | `omarchy` (`waybar`, `hyprland`, `omarchy_shell`) |
| Bundled UI pack | `packs/cosmic_shell` | `cosmic` (`pop_os`, `cosmic_shell`) |
| Bundled UI pack | `packs/noctalia_shell` | `capsule` (`noctalia`, `caelestia`, `hyprpanel`, `axshell`, `clavis`, `noctalia_shell`) |
| External shader plugin example | `examples/plugins/denial_shader_pack` | `denial_shader_pack` (minimal GLSL `.frag` `@Plugin()` example) |

`denial_shell` persists raw `kitStyle` and `kitPreset` IDs across cold boot and resolves them automatically via `KitLook.addBuiltinChangedListener` and `ShellPreset.addBuiltinChangedListener` when installed plugins or user JSON skins register. Unknown/uninstalled IDs fall back cleanly to `mac`.

---

## 2. Native Dart `@Plugin()` SDK

### SDK Entrypoints

| Barrel | Runtime | Purpose |
|---|---|---|
| `package:denial_module_engine/shell_pack_sdk.dart` | Pure Dart (zero `package:flutter` or `dart:ui` imports) | Re-exports design tokens (`KitChromeSpec`, `KitLook`, `KitMaterial`, `KitPalette`, `KitPanelStyle`, `KitSettingsBlueprint`, `KitWindowFrameSpec`) and engine schemas/registries (`mod_schema.dart`, `shell_manifest_chrome.dart`, `shell_manifest_subpages.dart`, `shell_native_extensions.dart`, `shell_preset.dart`, `shell_preset_catalog.dart`, `shell_settings_blueprint.dart`, `shell_surface_manifest.dart`) |
| `package:denial_module_engine/shell_pack_ui_sdk.dart` | Flutter UI | Re-exports all of `shell_pack_sdk.dart` plus `mod_atoms.dart`, `shell_native_ui_extensions.dart`, and `shell_surface_host_scope.dart` for custom Flutter Widget atoms, window frame painters, and settings hub sections |

### Package Layout and `pubspec.yaml` Contract

```text
plugins/<pack_id>/
  pubspec.yaml                  # version: 0.0.0 + denial_plugin ShellNativeExtension contract
  lib/<pack_id>.dart            # @Plugin() library with @Provides(ShellNativeExtension)
  test/<pack_id>_pack_test.dart # Pure-Dart registration and manifest round-trip test
```

Required `pubspec.yaml` fields:

```yaml
name: my_shell
version: 0.0.0
publish_to: none

environment:
  sdk: ^3.13.0

dependencies:
  denial_design:
    path: ../../packages/denial_design
  denial_module_engine:
    path: ../../packages/denial_module_engine
  denial_sdk: '0.0.0'
  # Optional for ShellNativeUiExtension packs:
  # denial_services:
  #   path: ../../packages/denial_services
  # denial_flutter_sdk: '0.0.0'
  # flutter:
  #   sdk: flutter

denial_plugin:
  schema: 1
  name: My Shell
  provides:
    - contract: package:denial_module_engine/shell_native_extensions.dart#ShellNativeExtension
```

### Dependency Boundary Rules

- Allowed internal repo packages: Layers 1-3 only (`denial_design`, `denial_services`, `denial_module_engine`).
- Forbidden internal repo packages: `denial_topbar_ui`, `denial_dock_ui`, and `denial_shell` (both in `pubspec.yaml` and in Dart `import`/`export` statements inside `lib/` and `test/`).
- Do not import internal `src/` paths from another package.
- Keep `version: 0.0.0` pinned for monorepo plugins.

When publishing a third-party pack in a separate Git repository, all plugins in the same Denial Pub workspace must resolve `denial_design`, `denial_services`, and `denial_module_engine` from the exact same package source (matching `git:` ref or versioned constraint).

### Pure-Dart Pack: `ShellNativeExtension`

```dart
@Plugin()
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';
import 'package:denial_sdk/composition.dart';

@Provides(ShellNativeExtension)
final class MyShellNativeExtension implements ShellNativeExtension {
  const MyShellNativeExtension();

  @override
  String get id => 'my_shell';

  @override
  String get name => 'My Shell';

  @override
  String get version => '1.0.0';

  @override
  int get priority => 10;

  @override
  List<String> get shaderAssets => const <String>[];

  @override
  void register(ShellNativeExtensionContext context) {
    // context.registerWindowFrame(myFrameSpec);
    // context.registerLook(myLook);
    // context.registerPreset(myPreset); // supports optional zhLabel
    // context.manifests
    //   ..registerBuiltin(myManifest)
    //   ..registerAlias('my_shell', 'my');
  }
}
```

### Flutter UI Pack: `ShellNativeUiExtension`

Use `ShellNativeUiExtension` (extends `ShellNativeExtension`) to register custom Flutter Widget atoms, window frame painters, or settings hub sections:

```dart
@Plugin()
library;

import 'package:denial_module_engine/shell_pack_ui_sdk.dart';
import 'package:denial_sdk/composition.dart';

@Provides(ShellNativeExtension)
final class MyRichShellExtension implements ShellNativeUiExtension {
  const MyRichShellExtension();

  // Implement id, name, version, priority, shaderAssets, register(...)

  @override
  void registerUi(ShellNativeUiContext context) {
    // context.registerAtoms(<KitModAtomSpec>[...]);
    // context.registerWindowFrameBuilder('my_frame', (ctx, {required frame, required spec}) => ...);
    // context.registerSettingsSection('bar', 'my.bar_section', (ctx, {required hubId, required primaryBar}) => ...);
  }
}
```

Registration runs in ascending `priority` order (tie-broken by `id`). Higher priorities win intentional overrides.

### Manifest Capabilities and Standard Overlay Slots

A `ShellManifest` can declare desktop feature gates and icon policy directly in data:

- `capabilities` (`ShellManifestCapabilities`): `desktopWidgets`, `desktopRevealOnClick`, `stageManager`, `launchpad`, `hotCorners`.
- `desktopIconsPolicy` (`DesktopIconsPresetPolicy`): default visibility, flow direction, visual style, and grid spacing.
- Standard declarative slots claimed by a pack:
  - `omniLauncher`: native global launcher bound to `omni_launcher.toggle` (`Super+Space`).
  - `primaryOsd`, `imeHud`, `notificationBanner`, `windowSwitcher`: when enabled on the active manifest, `BaseOverlayFallbackPolicy` automatically suppresses the corresponding base macOS overlay.

---

## 3. User-Directory Pure-JSON Skins (4-JSON Format)

Users can author, clone, remix, and share zero-code skins directly under `~/.config/denial/plugins/shells/<id>/` without compiling Dart:

```text
~/.config/denial/plugins/shells/<id>/
  pack.json           # Identity, metadata, slot summary
  look.json           # Light/dark palette, surface frost, chrome tokens (including desktopIconCornerRadius)
  window_frame.json   # Border width, corner radii, titlebar mode, gradient border
  manifest.json       # Surface declarations and atomOptions
```

| Module | Responsibility |
|---|---|
| `packages/denial_module_engine/lib/desktop_pack_loader.dart` | Pure-data scanner, parser, validator, activation/deactivation manager for 4-JSON user packs (`desktopPackRuntime`). Resolves base manifests and looks dynamically via `shellManifestRegistry.resolve(...)` and `KitLook.byId(...)`. |
| `packages/denial_module_engine/lib/desktop_pack_composer.dart` | Pure-data slot remixer (`composeDesktopPackFromRecipe`) that clones and combines `mac` or any installed plugin preset into a new 4-JSON user skin. |

In the UI, user skins appear under "My Styles" alongside installed `@Plugin()` packs, and can also be managed via IPC (`denial-shell pack list|status|activate|deactivate|reload`).

---

## 4. Installing, Removing, and Applying External Packs

Official desktops are already built into `plugins/denial_shell`. To install a third-party `@Plugin()` pack or shader pack alongside `denial_shell`:

```sh
denial-plugins add <external-pack-repo-or-path>
denial-plugins apply
```

Remove an external pack without touching `denial_shell`:

```sh
denial-plugins remove <pack_name>
denial-plugins apply
```

---

## 5. Testing and Mechanical Enforcement

Pure-Dart pack packages should include a `test/<pack_id>_test.dart` test verifying:

- Look, preset, manifest, and alias registration via `ShellNativeExtensionContext`
- Manifest JSON round-trip via `ShellManifestGuard.parseJsonString(manifest.toJsonString(), ...)`
- Clean teardown via `unregisterBuiltin`

`dart tools/check_arch.dart --strict` mechanically verifies:

1. Bundled packages under `packs/*`: `version: 0.0.0`, zero `denial_plugin:` / `@Plugin()` / `@Provides(...)` markers, and L1-L3-only dependencies (no imports from `denial_topbar_ui`, `denial_dock_ui`, `denial_shell`, or peer packs).
2. External standalone pack plugins under `examples/plugins/*` (or extra `plugins/*`): `version: 0.0.0`, `denial_plugin:` declaring `package:denial_module_engine/shell_native_extensions.dart#ShellNativeExtension`, `@Plugin()` + `@Provides(...)` entrypoint, and L1-L3-only dependencies.
3. Layer hygiene, subprocess routing, Stagecraft/BackdropFilter safety, and file/class/build LOC thresholds.
