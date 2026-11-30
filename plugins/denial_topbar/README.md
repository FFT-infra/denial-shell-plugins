# Denial Top Bar

A modular, customizable menu bar plugin for [Denial](https://github.com/denialwm/denial), featuring a spring-driven Dynamic Island, floating Liquid Glass Control Centre, interactive Notification Centre & Widgets, Command Palette, Workspace Overview, and visual Custom Module Studio.

## Features

- **Menu Bar & Part Composition**:
  - Supports top, bottom, left, and right edges, attached or floating strip modes, directional arrow-cap or pill segments, per-part styling, and empty-space gestures (overview, command palette, control centre, notifications, dock/tray actions, wheel volume/workspace switching).
  - Configurable left/center/right zones with system menu, active application title/icon, workspace indicator styles, system vitals (CPU, memory, GPU, temperature, network), keyboard layout switcher, collapsible frequency-aware system tray, privacy indicators (screen recording pill & microphone dot), and clock/calendar.
- **Dynamic Island**:
  - Hosts live activities including Now Playing (artwork, equalizer, track controls, local `.lrc` & optional online lyrics, plus optional compact-pill rolling lyrics), volume/brightness HUDs with boundary bounce, charging/battery alerts, notifications, active timers, screen recording duration, and Unity `LauncherEntry` progress.
  - Supports cursor hover absorption & micro-tilt, idle fade, dual-activity split bubble, horizontal page swipe, and customizable quick actions on the home card.
- **Control Centre & Two-Column Control Gallery**:
  - Choose between independent floating Liquid Glass modules or framed/anchored/attached panel layouts, all customizable in Contrast, Slider Reading visibility, and Popover vs. In-Place detail transitions.
  - Live-editable 4-column grid supporting long-press to edit, magnetic drop slots, corner-drag resizing (`1x1`, `2x1`, `2x2`, `4x1`), interactive detail pages (Wi-Fi networks/passwords, Bluetooth pairing/forget, Display controls, Sound output mixer & per-app volumes, Power profiles, Battery, Night Light, Caffeine, Touchpad), custom command/shortcut tiles, and a side-by-side two-column Control Gallery.
- **Notification Centre & Widgets Gallery**:
  - Grouped notifications with inline sender action buttons, Do Not Disturb toggle, and optional search/app filter bar.
  - Multi-column resizable Widget Grid (`S`, `M`, `L`) including World Clock, Calendar, Weather, Battery, CPU/Memory System Monitor, Now Playing, Pomodoro/Timer, Notes, Calculator, Todo List, and custom command/shortcut/note widgets with a side-by-side two-column Widget Gallery (`Glass` / `Color` style switcher).
- **Command Palette & Workspace Overview**:
  - Search applications, open windows, shell actions, math calculations, clipboard history, and shell commands (`>` prefix).
  - Live multi-workspace window grid overview with configurable card sizes, wallpaper toggle, and workspace renaming.
- **Settings, Look Presets & Custom Module Studio**:
  - Resizable settings window with live search, built-in desktop style presets, Look Studio palette/geometry editor, 5 surface material modes, per-preset change memory, and a declarative Custom Module Studio for building reusable bar, control centre, dock, or widget modules.

Settings are stored in `~/.config/denial/plugins/denial_topbar.json`, while shared look, scale, motion speed, and custom modules live in `~/.config/denial/plugins/denial_shell_kit.json`.

## Requirements

- Denial Flutter 3.47.5 / Dart 3.13 plugin runtime.
- `denial_topbar` declares `ShellWorkArea`; remove Denial's built-in bar (`denial-plugins remove denial_top_bar`) before applying.
- Optional runtime tools for extra tiles/indicators: `pactl` / `pw-dump` (audio streams & microphone indicator), `wl-paste` (clipboard history), `xdg-open` / `gio` (links & files).

## Install

```sh
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_topbar
denial-plugins apply
```

## Known Limitations

- Toggling Night Light triggers a full shell interface reload while Denial applies or clears the display LUT.
- Native Denial notification banners appear alongside Dynamic Island notification banners unless the island's notification activity toggle is disabled.
- Application menu bar submenus behind the focused application name depend on future Denial compositor bus metadata.

## License

GPL-3.0-or-later. Bundled Inter fonts are licensed under the SIL Open Font License (`assets/Inter-OFL.txt`). Bundled CupertinoIcons glyphs are licensed under the MIT license (`assets/CupertinoIcons-LICENSE.txt`).

[中文说明](README.zh-CN.md)
