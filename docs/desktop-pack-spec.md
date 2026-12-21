# Desktop Pack Specification (Single-Folder Shell Pack Standard)

Every official built-in desktop style under `shells/<id>/` and every user-authored style under `~/.config/denial/plugins/shells/<id>/` follows the exact same single-folder Desktop Pack contract and loads through the same `parseDesktopPackFromJsonStrings` pipeline.

---

## 1. Directory Contract (4 JSON Files)

A valid Desktop Pack is a single directory containing 4 JSON files:

```text
<pack-id>/
  pack.json           # Identity, metadata, slot list, composer defaults
  look.json           # Dynamic light/dark palette, surface frost, chrome tokens
  window_frame.json   # Window borders, corner radii, titlebar mode, gradient border
  manifest.json       # Surfaces (bar, dock, panels, notifications, OSD) + atomOptions
```

### Strict Responsibility Split

| File | Owns | Forbidden Elsewhere |
|---|---|---|
| `window_frame.json` | Border thickness, corner radii, `titleBarHeight` (including `0` borderless CSD mode), button layout, `darkActive`/`lightActive` colors and `borderGradient` (`colors`, `stops`, `angleDeg`) | UI surfaces must never branch on preset ID to paint custom borders |
| `look.json` | Light and dark appearance, accent color and wallpaper HCT derivation, surface blur/frost opacity, borderless vs outlined surface chrome, typography/motion tokens | Generic atoms must never hardcode dark-only backgrounds (`0xD8141820` etc.) bypassing `KitStyle` / `ShellThemeData` |
| `manifest.json` | Surface declarations (`primaryBar`, `primaryDock`, `primaryPanel`, `notificationPanel`, `primaryOsd`, etc.), placement, layer, and **all layout/widget lists via `KitModNode` trees and `atomOptions`** | Generic bar/panel atoms must never lock widget order, counts, or metrics in Dart constants without honoring `atomOptions` |
| `pack.json` | Pack `id`, localized `name` / `zhName`, `version`, `slots`, and `composer` summary | Never duplicate full surface trees inside `pack.json` |

---

## 2. Engine Atoms vs. Desktop Pack Data

Denial Shell separates **reusable engine capabilities** (Dart atoms registered in `KitModAtomRegistry`) from **desktop pack compositions** (JSON files inside `<pack-id>/`):

1. **Capability-Oriented Naming**:
   - Generic engine capabilities must be named by what they do, not locked to one third-party shell name:
     - `bar.strip` (classic strip/floating top bar)
     - `bar.pills` (independent translucent capsule/segment/minimal bar with JSON-configured `leftWidgets`, `centerWidgets`, `rightWidgets`, `pillHeight`, `pillGap`, `borderless`, `frostOpacity`, `launcherIcon`, `workspaceStyle`)
     - `panel.tile_grid_2d` (fractional-column Control Center grid with JSON-configured `columns`, default `widgets: [{id, w, h, small}]`, inline accordion detail views, and live tile editor)
     - `panel.bento_dash` (multi-tab Bento dashboard: Overview, Media, Notifications, Weather, Wallpaper)
     - `panel.notifications_grouped` (grouped notification center with Active/History tabs, `DndPresets` timed menu, and swipe-to-dismiss cards)
     - `osd.capsule` (interactive floating capsule OSD with level drag/wheel, expandable output switcher sheet, and status indicators)
   - Legacy aliases (`dux.bar`, `dux.control_center`, `dux.notifications`, `dux.osd`) remain registered strictly for backwards compatibility with existing user manifests.

2. **Copy-and-Customize Portability Rule**:
   - Copying any official `shells/<id>/` directory into `~/.config/denial/plugins/shells/<custom-id>/` and editing **only its 4 JSON files** (zero Dart edits) must allow changing:
     - Bar zone widget lists, order, merged vs split telemetry pills (`systemMonitor` vs `cpu` + `ram`), launcher icon, workspace indicator style, height, gaps, borderless/outlined mode, and frost opacity;
     - Light/dark appearance, accent palette, and surface translucency;
     - Window frame border width (`1px` to `6px`), corner radius, gradient stops/angle, and borderless titlebar mode (`titleBarHeight: 0`);
     - Control Center column count and default widget tiles.

3. **Single Schema for Defaults and User Tweaks**:
   - `manifest.json` `atomOptions` define the pack's shipped defaults.
   - User overrides persisted in `kitStore` layer cleanly on top of `atomOptions` and reset back to the pack's `atomOptions` on Restore Defaults.

---

## 3. Mechanical Enforcement

`dart run tools/check_arch.dart` enforces the Desktop Pack contract automatically:

1. Every directory under `shells/<id>/` contains valid JSON objects for `pack.json`, `look.json`, `window_frame.json`, and `manifest.json` with matching `id`.
2. Every `atomId` referenced anywhere in `shells/<id>/manifest.json` matches a registered `KitModAtomSpec` in the repository.
3. Every `shells/<id>/` directory is synchronized with `packages/denial_module_engine/lib/src/builtin_shell_packs.g.dart` (regenerate via `cd packages/denial_module_engine && dart run tool/sync_builtin_shells.dart`).
4. Zero preset-ID hardcoding (`kitPreset.value == ...`) inside core engine, surface hosts, dock, island, desktop, or generic pill/panel atoms (`packages/denial_topbar_ui/lib/src/dux/`).
