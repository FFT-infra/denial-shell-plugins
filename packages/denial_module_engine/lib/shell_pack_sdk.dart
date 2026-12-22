/// Pure-Dart L1-L3 SDK barrel for standalone native Denial desktop pack
/// plugins (`@Plugin()` + `@Provides(ShellNativeExtension)`).
///
/// Strictly free of `package:flutter` and `dart:ui` imports so pack specs,
/// looks, presets, manifests, and settings blueprints can be compiled and
/// tested with plain `dart`.
library;

export 'package:denial_design/kit_chrome_spec.dart';
export 'package:denial_design/kit_look.dart';
export 'package:denial_design/kit_material.dart';
export 'package:denial_design/kit_palette.dart';
export 'package:denial_design/kit_panel_style.dart';
export 'package:denial_design/kit_settings_blueprint.dart';
export 'package:denial_design/kit_window_frame_spec.dart';

export 'desktop_icons_spec.dart';
export 'mod_schema.dart';
export 'shell_manifest_chrome.dart';
export 'shell_manifest_subpages.dart';
export 'shell_native_extensions.dart';
export 'shell_preset.dart';
export 'shell_preset_catalog.dart';
export 'shell_settings_blueprint.dart';
export 'shell_surface_manifest.dart';
