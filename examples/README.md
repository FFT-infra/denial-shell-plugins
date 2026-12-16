# Denial Shell QuickJS-ng Script Packs (`examples/`)

Denial Shell runs modular CommonJS (`require('./...')`) JavaScript packs inside isolated background Dart Isolates backed by QuickJS-ng (`libdenial_qjs.so`). Packs can replace the entire desktop shell (`shells/`), mount borderless ambient widgets or dashboard tabs onto any active desktop (`extensions/`), or run headless background services and launcher search sources (`extensions/`).

## Directory Layout

At runtime, Denial scans two subdirectories under `~/.config/denial/plugins/`:

```text
~/.config/denial/plugins/
  shells/
    bento_dash/
      package.json
      index.js
      bar.js
      dashboard.js
      notifications.js
    side_rail/
      package.json
      index.js
      rail.js
      drawer.js
      frame.js
  extensions/
    desktop_ambient_suite/
      package.json
      index.js
      clock_canvas.js
      lyrics_spectrum.js
      drop_shelf.js
    pomodoro_dashtab/
      package.json
      index.js
      ring.js
    quick_calc_launcher/
      package.json
      index.js
      evaluator.js
```

## Pack Anatomy (`package.json` + CommonJS)

Every pack directory contains a `package.json` manifest and a CommonJS entry file (default `index.js`). Relative imports (`require('./module.js')` or `require('./data.json')`) are resolved strictly inside the pack root.

```json
{
  "id": "my_extension",
  "name": "My Extension",
  "zhName": "我的扩展",
  "mode": "widget",
  "main": "index.js",
  "enabled": true,
  "permissions": [],
  "contributes": {
    "modes": ["widget"]
  }
}
```

### Three Execution Modes

- `shell`: Returns `ui.manifest({ ... })` (`ShellManifest` v1). Replaces bars, docks, panels, screen corners, and 4-edge `screenFrame` while keeping full native atoms and Settings integration.
- `widget`: Returns `{ surfaces: [...], dashTabs: [...] }` (or a single surface / `ui.*` node). Mounts borderless desktop widgets (`desktopLayer`), overlays, or injects tabs into any dashboard whose `ui.tabs` sets `atomOptions: { acceptExtensionDashTabs: true }`.
- `service`: Headless background pack that publishes `script.<packId>.*` topics to `ShellDataBus`, registers `script.<packId>.*` actions, or provides `launcher.register(...)` search results without mounting surfaces.

### TypeScript IntelliSense

Full ambient declarations live at [`docs/script-sdk/denial-shell.d.ts`](../docs/script-sdk/denial-shell.d.ts). Add a triple-slash reference at the top of any `.js` file (or include it in `jsconfig.json`) for complete autocompletion of `ui.*`, `bus`, `actions`, `settings`, `state`, `storage`, `timers`, `proc`, `http`, `fs`, `dbus`, and `launcher`:

```js
/// <reference path="../../docs/script-sdk/denial-shell.d.ts" />
```

## Permissions & Live Sandbox Controls

Every pack runs read-only by default (only `state.*`, `media.*`, `workspace.*`, `surface.{open,close,toggle,push_subpage,pop_subpage,set_editing,hide,show}`, `notifications.{dismiss,dismiss_group,mark_all_read}`, `lyrics.refresh`, `weather.refresh`, and the pack's own `script.<packId>.*` namespace are allowed without explicit permissions).

Declare minimal host capabilities in `package.json` `"permissions"`:

- `network.http`: Outbound HTTP/HTTPS fetch & SSE streams (SSRF-guarded)
- `network.localhost`: Required in addition to `network.http` to reach `localhost` / `127.0.0.1` / `::1`
- `system.exec`: Bounded subprocess execution via `proc.exec` / `proc.spawn`
- `system.dbus`: DBus method calls and signal monitors
- `system.notify`: Sending desktop notifications
- `fs.read` / `fs.write`: Reading or writing outside `<root>/script_data/<packId>/`
- `clipboard.read` / `clipboard.write`: Reading clipboard history or writing / starting Wayland drags

Users can grant or revoke any declared permission live inside **Settings -> Extensions & Studio -> Extensions & Services (`shell.extensions#packs`)**. Revoking a permission immediately tears down active handles and re-sanitizes live surfaces.

## Hot Reload & 15-Second Safe Try-On

- Saving any `.js` or `package.json` file inside `~/.config/denial/plugins/{shells,extensions}/<id>/` triggers debounced hot reload while preserving volatile `state` across reloads.
- Activating a `mode: "shell"` pack from Settings enters a **15-second Safe Try-On** window with **Keep** / **Revert** controls. If a shell script faults or times out, Denial automatically falls back to `fallbackManifestId` (default `mac`).

## Included Example Packs

| Pack | Directory | Mode | Highlights |
| --- | --- | --- | --- |
| Desktop Ambient Suite | `examples/extensions/desktop_ambient_suite` | `widget` | Giant borderless clock + 120fps `ui.canvas` ambient arc + live ICS next event + synced LRC lyrics & radial/bar spectrum + Wayland native `ui.dropZone` / `dragSource` drop shelf |
| Bento Dash | `examples/shells/bento_dash` | `shell` | Modular floating/flush top bar + 3-column Bento dashboard (`acceptExtensionDashTabs: true`) + notifications & clipboard drawer |
| Side Rail | `examples/shells/side_rail` | `shell` | Continuous 4-edge `screenFrame` + concave corners + 46px left vertical rail + left slide-out tabbed drawer |
| Pomodoro DashTab | `examples/extensions/pomodoro_dashtab` | `widget` | Zero-surface `dashTabs` + `timers` + `storage` interactive 25/5 Pomodoro timer injected into any dashboard with `acceptExtensionDashTabs: true` (including `bento_dash` and `side_rail`) |
| Quick Calc Launcher | `examples/extensions/quick_calc_launcher` | `service` | `=` prefix calculator & unit converter in Denial's native launcher with one-click copy to clipboard |

## Installing & Testing Packs

### Option A: Settings UI

1. Open **Settings -> Extensions & Studio (`shell.extensions#packs`)**.
2. Paste a local pack folder path (for example `/path/to/repo/examples/extensions/desktop_ambient_suite`) into **Install Local Pack** and click **Install & Reload**.
3. Click **Open Packs Folder** to inspect `~/.config/denial/plugins/` in your file manager.

### Option B: CLI / Shell

```sh
mkdir -p ~/.config/denial/plugins/extensions ~/.config/denial/plugins/shells
cp -r examples/extensions/desktop_ambient_suite ~/.config/denial/plugins/extensions/
cp -r examples/shells/bento_dash ~/.config/denial/plugins/shells/
```

Then trigger a live reload or inspect pack status via IPC:

```sh
printf 'script reload\n' | nc -U "${XDG_RUNTIME_DIR}/denial-shell.sock"
printf 'script status\n' | nc -U "${XDG_RUNTIME_DIR}/denial-shell.sock"
printf 'script activate bento_dash\n' | nc -U "${XDG_RUNTIME_DIR}/denial-shell.sock"
printf 'script deactivate\n' | nc -U "${XDG_RUNTIME_DIR}/denial-shell.sock"
```

## Building `libdenial_qjs.so`

QuickJS-ng script packs require the native FFI bridge shared library (`libdenial_qjs.so` on Linux, `libdenial_qjs.dylib` on macOS). Build and install it once into `~/.config/denial/plugins/libs/libdenial_qjs.so`:

```sh
sh tools/build_qjs.sh
```
