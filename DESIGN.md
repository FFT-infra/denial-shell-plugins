# Denial Shell Settings - Design System (`DESIGN.md`)

> Flagship desktop settings architecture for Denial Shell.
> Synthesizes **Apple macOS Tahoe Two-Layer Material Discipline**, **Linear 4-Step Luminance & 1px Hairline Precision**, and **Raycast Keyboard-First Command Craft** into one cohesive, customizable Flutter token system.

---

## 1. Visual Philosophy & Customizable Skins

Denial Shell Settings is rendered natively inside `denial_design` (`_KitSettingsWindow`). Rather than locking users into muddy semi-transparent boxes, the window exposes a single **Settings Appearance Token Layer (`KitSettingsVisualStyle` + `KitSettingsDensity`)** backed by `KitStore` and included in single-file JSON profiles:

| Style Token | Character | Sidebar Surface | Content Canvas & Cards | Best For |
| --- | --- | --- | --- | --- |
| `tahoeGlass` (Default) | **Apple Tahoe Two-Layer** | `regular` frosted vibrancy glass (`sidebarUsesGlass: true`) | Crisp matte elevated surfaces (zero glass-on-glass stacking), soft 1px hairlines, wallpaper HCT or system accent | Flagship macOS Liquid Glass cohesion in both Light and Dark mode |
| `linearCraft` | **Linear Precision** | Opaque Level 1 stepped slate (`#0F1012` dark / `#F5F6F8` light) | 4-step luminance ladder (`Level 0 -> 1 -> 2 -> 3`) + sharp 1px hairlines, zero blur, restrained accent | Maximum legibility, razor-sharp contrast, low GPU cost |
| `raycastDark` | **Raycast Command** | Deep obsidian (`#090A0C`) with crisp `hairline-strong` separator | Tight high-contrast dark cards (`#111214` -> `#17181B`), physical keycap badges, elevated active row stepping | Keyboard-driven power users |

### Density Ladder (`KitSettingsDensity`)
- `compact`: `rowVerticalPadding: 7px`, `sectionGap: 12px`, `cardPadding: 10px`
- `standard` (Default): `rowVerticalPadding: 10px`, `sectionGap: 16px`, `cardPadding: 12px`
- `airy`: `rowVerticalPadding: 13px`, `sectionGap: 20px`, `cardPadding: 14px`

---

## 2. Surface & Elevation Ladder

No muddy drop shadows on cards. Depth is communicated strictly through surface luminance stepping and 1px hairlines (matching Apple HIG two-layer separation and Linear elevation discipline):

1. **Level 0 - Window / Reading Canvas (`canvasBg`)**
   - Dark: `#0E1013` (`tahoeGlass` translucent matte) / `#0B0C0E` (`linearCraft`) / `#07080A` (`raycastDark`)
   - Light: `#F6F7F9` (`tahoeGlass` / `linearCraft`)
2. **Level 1 - Section Card (`cardBg`)** + `1px` `hairline`
   - Dark: `#16181D` / `#121316` / `#0F1012`
   - Light: `#FFFFFF`
3. **Level 2 - Interactive Row Hover / Nested Inspector / Active Tab (`cardElevatedBg`)** + `1px` `hairlineStrong`
   - Dark: `#1E2128` / `#18191D` / `#15161A`
   - Light: `#F0F2F5`
4. **Level 3 - Floating Command Palette & Undo Bar (`overlayBg`)** + `1px` `hairlineStrong`
   - Centered floating overlay with crisp keyboard focus ring (`2px` accent at 50% opacity)

---

## 3. Typography & Radius Grammar

- **Primary Sans**: Active shell font (`KitStyle.fontFamily`, fallback `Source Han Sans CN` / `Noto Sans CJK SC`). Never exceed `FontWeight.w700`; section titles use `w600` with tight negative tracking (`-0.2px`).
- **Numeric & Technical Values**: `FontFeature.tabularFigures()` for sliders, Kelvin values, percentages, and counts so numbers never jitter during drags.
- **Radius Scale**:
  - `4px`: Physical keycaps (`Ctrl+K`, `Ctrl+Z`, `Esc`, `Enter`), micro badges
  - `6px`: Inline chips, inputs, search bars
  - `8px`: Buttons, sidebar rows, segmented options
  - `12px`: Section cards, collapsible progressive drawers, empty states
  - `16px`: Floating `Ctrl+K` Command Palette modal
  - `20px`: Outer Settings window frame

---

## 4. Nine Non-Negotiable UX Principles (Mechanically Enforced)

1. **Self-Explanatory (自解释)**
   - Every control pairs a plain-language title with a semantic live readout (`4200K 暖白`, `100% 标准`, `1.0x 标准`) and concise 1-line subtitle.
   - Zero internal engineering terms (`Hub`, `Manifest`, `Blueprint`, `Atom`, `SurfaceSpec`, `Studio`) in user-facing copy.
2. **Progressive Disclosure (渐进式披露)**
   - Primary canvas shows the highest-frequency 4 to 6 controls plus live interactive previews immediately.
   - Fine-grained tuning (optical glass multipliers, advanced tray rules, 3D LUT calibration, event hooks) collapses inside `KitProgressiveDrawer` with a summary count badge of customized items inside.
3. **Spatial Continuity (空间连续性)**
   - Switching among the 9 flat sections uses a gentle directional fade + 8px vertical slide (`AnimatedSwitcher`, disabled when `Reduce Motion` is active).
   - Scroll positions persist per section (`PageStorageKey`); jumping from search pulses the target row via `KitSettingsAnchor`.
4. **Keyboard-First & Command-Driven (键盘优先与指令化)**
   - `Ctrl+K` opens a centered floating Intent & Search Command Palette (never squeezed into the 210px sidebar).
   - Full keyboard traversal: `Up`/`Down` move highlight, `Enter` executes intent or toggles switch inline or jumps to row, `Esc` dismisses layer by layer, `Ctrl+1..9` switches sections directly, `Ctrl+Z` / `Ctrl+Shift+Z` undoes/redoes settings changes.
   - Tactile `KitKeycap` glyphs subtly reveal shortcuts without clutter.
5. **Optimistic Updates (乐观更新)**
   - Every switch, slider, skin switch, and profile change reflects instantaneously in UI and desktop surfaces; disk persistence and host commands run asynchronously with clean error rollback if rejected.
6. **Undo Over Confirmation (撤销优于确认)**
   - Reversible actions (single-item reset, section reset, reset all, profile switch, JSON profile import) execute immediately with zero blocking confirmation dialogs.
   - A floating bottom `KitSettingsUndoBar` appears for 8 seconds offering 1-click Undo (`Ctrl+Z`), backed by `KitSettingsUndoStack`.
7. **Equal Polish for Edge States (边缘状态的同等打磨)**
   - Zero-result searches, empty "Modified Only" filters, zero installed script packs, missing `libdenial_qjs.so`, and narrow `<840px` drawer windows each render dedicated `KitSettingsEmptyState` views with clear recovery actions (never raw FFI/Dart exception strings or blank screens).
8. **Context-Aware (上下文感知)**
   - Live `KitSettingsContext` tracks `activePresetId`, `monitorCount`, `hasBattery`, and `isDark`.
   - Desktop machines without a battery hide battery-saver glass controls; single-monitor sessions fold multi-monitor overrides; non-macOS profiles adapt contextual hints automatically.
9. **Intent-Driven (意图驱动)**
   - `KitSettingsIntentRegistry` maps real human intents in Chinese and English ("太亮了 / 护眼", "省电 / 卡顿", "看不清 / 实色", "备份 / 换电脑", "调乱了 / 恢复", "换 Linear 风格") directly to 1-click executable actions inside the `Ctrl+K` palette.

---

## 5. Hard Anti-Patterns (Never Ship)

- Never stack Liquid Glass on top of Liquid Glass inside the Settings content pane.
- Never show raw native loader exceptions or file-system stack traces in Settings rows.
- Never gate reversible resets or profile switches behind "Are you sure?" modal dialogs.
- Never use middle dot (`U+00B7`) in docs, comments, or UI titles; use natural punctuation (spaces, colons, `/`, `-`, parentheses).
- Never modify macOS Control Center visual appearance (`cc_*`, `mac_shell_manifest.dart` CC tiles, `kit_convex_glass`).
