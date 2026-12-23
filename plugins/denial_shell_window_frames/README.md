# Denial Shell Window Frames

Optional companion plugin providing persona-adaptive server-side window frames (`ShellWindowFrame`) that switch live with the active `denial_shell` preset (macOS traffic lights, Windows 11 Fluent caption bar, Omarchy monochrome frame, etc.).

- **Default behavior**: `denial_shell` does NOT modify window frames on its own. Omit this plugin to keep Denial's built-in window frames or official `denial_window_frames`.
- **Opt-in install**: Remove `denial_window_frames` first if enabled (Denial only allows one `ShellWindowFrame` provider), then add `plugins/denial_shell_window_frames` and run `denial-plugins apply`.
