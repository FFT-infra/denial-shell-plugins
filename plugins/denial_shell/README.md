# Denial Shell Plugin (`denial_shell`)

Official unified `@Plugin()` entrypoint for the Denial Shell desktop environment.

## Provided Denial Contracts (`schema: 1`)

Declared in [`pubspec.yaml`](pubspec.yaml) and wired in [`lib/denial_shell.dart`](lib/denial_shell.dart):

- **`ShellSurface`**:
  - `denial_shell.topbar` (`DenialTopBarSurface`): Configurable edge menu bar, inline tray fold/search, Dynamic Island, Control Centre, Notification Centre, Widgets, and Workspace Overview.
  - `denial_shell.dock` (`DenialDockSurface`): Floating wave-magnified Dock / taskbar with pinned apps, running previews, minimized thumbnails, and folder stacks.
- **`ShellWorkArea`**:
  - `DenialTopBarWorkArea`: Reserves exclusive desktop work area along the menu bar's edge.
  - `DenialDockWorkArea`: Independent work-area reservation on multi-edge Denial 0.6.11+ hosts when Dock is pinned.
- **`ShellAction`**:
  - Shell & panels: `ToggleControlCentre`, `ToggleNotificationCentre`, `OpenShellSettings`, `OpenWidgetGallery`.
  - Workspaces: `ToggleWorkspaceOverview`, `NextWorkspace`, `PrevWorkspace`, `SwitchWorkspaceOne`–`Nine`.
  - Dynamic Island & Tray: `ToggleIsland`, `ToggleTrayFold`, `ToggleTrayAlwaysHidden`, `SearchTrayItems`, `ToggleTrayAutoRehide`, `ToggleBarAutoHide`.
  - Utilities: `ToggleClipboard`, `ToggleCaffeine`, `ToggleDnd`, `ToggleNightLight`, `PickColor`, `TakeScreenshot`.
  - Dock: `ActivateDockAppOne`–`Nine`, `ToggleDockVisibility`, `ToggleDockAutoHide`.

## Installation

```sh
denial-plugins remove denial_top_bar
denial-plugins add https://github.com/FFT-infra/denial-shell-plugins.git --path plugins/denial_shell
denial-plugins apply
```

## Architecture Note

`plugins/denial_shell` is intentionally kept as a thin composition shell; all UI, design tokens, headless services, and declarative module logic live in the 6 layered packages under `../../packages/`. See [ARCHITECTURE.md](../../ARCHITECTURE.md).
