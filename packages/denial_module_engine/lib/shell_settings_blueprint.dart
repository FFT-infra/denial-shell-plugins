/// `ShellSettingsBlueprint` engine integration, sanitization, and built-in
/// preset blueprints.
library;

import 'package:denial_design/kit_settings_blueprint.dart';

import 'shell_preset.dart';
import 'shell_surface_manifest.dart';

export 'package:denial_design/kit_settings_blueprint.dart';
export 'preset_settings_blueprints.dart';

/// Authentic Windows 11 settings layout blueprint:
/// - `shell.bar` adapts to "任务栏与桌面" (`Taskbar & Desktop`) and hides the
///   macOS-oriented Dynamic Island tab (`island`) by default.
/// - `shell.dock` adapts to "任务栏与开始菜单" (`Taskbar & Start Menu`) and
///   folds macOS-only wave magnification (`waveMagnification`) by default.
/// Power users can reveal all folded tabs/sections anytime via the bottom
/// "显示全部底层选项" (`Show all underlying options`) toggle.
const ShellSettingsBlueprint kWindowsSettingsBlueprint = ShellSettingsBlueprint(
  hubOverrides: <String, ShellSettingsHubOverride>{
    'shell.bar': ShellSettingsHubOverride(
      title: 'Taskbar & Desktop',
      zhTitle: '任务栏与桌面',
      subtitle:
          'Manage desktop widgets, displays, status items, and taskbar tray overflow.',
      zhSubtitle: '管理桌面小组件、多屏布局与任务栏托盘溢出收纳。',
      hiddenTabs: <String>['island'],
      preferredTab: 'surfaces',
    ),
    'shell.dock': ShellSettingsHubOverride(
      title: 'Taskbar & Start Menu',
      zhTitle: '任务栏与开始菜单',
      subtitle:
          'Configure taskbar edge & behavior, icon style, Start menu, and pinned apps.',
      zhSubtitle: '调整任务栏停靠位置、交互方式、图标样式与固定应用分区。',
      hiddenSections: <String>['waveMagnification'],
      preferredTab: 'behavior',
    ),
  },
);

/// Resolves the merged effective [ShellSettingsBlueprint] for the active
/// [manifest] and [preset]. User preset overrides take precedence over manifest
/// defaults so custom presets can further refine the settings layout.
ShellSettingsBlueprint resolveEffectiveSettingsBlueprint({
  ShellManifest? manifest,
  ShellPreset? preset,
}) {
  final base = manifest?.settingsBlueprint ?? ShellSettingsBlueprint.empty;
  final userBp = preset?.settingsBlueprint;
  if (userBp == null || userBp.isEmpty) return base;
  return base.merge(userBp);
}

/// Validates and bounds a raw `settingsBlueprint` payload emitted by a
/// QuickJS-ng pack (`settings.defineLayout(blueprint)` or `manifest.settingsBlueprint`).
ShellSettingsBlueprint? sanitizeScriptSettingsBlueprint(
  Object? raw,
  List<String> diagnostics,
) {
  if (raw == null) return null;
  if (raw is! Map) {
    diagnostics.add('Ignored non-object settingsBlueprint payload');
    return null;
  }
  final parsed = ShellSettingsBlueprint.fromJson(raw);
  if (parsed == null || parsed.isEmpty) return null;

  final boundedPages = parsed.customPages.length > 8
      ? parsed.customPages.sublist(0, 8)
      : parsed.customPages;
  if (parsed.customPages.length > 8) {
    diagnostics.add('Truncated settingsBlueprint.customPages to 8 entries');
  }
  final boundedSections = parsed.customSections.length > 24
      ? parsed.customSections.sublist(0, 24)
      : parsed.customSections;
  if (parsed.customSections.length > 24) {
    diagnostics.add('Truncated settingsBlueprint.customSections to 24 entries');
  }

  return ShellSettingsBlueprint(
    hubOverrides: parsed.hubOverrides,
    customPages: List<ShellSettingsPageSpec>.unmodifiable(boundedPages),
    customSections: List<ShellSettingsSectionSpec>.unmodifiable(boundedSections),
    hubOrder: parsed.hubOrder,
  );
}
