/// `ShellSettingsBlueprint` engine integration, sanitization, and built-in
/// preset blueprints.
library;

import 'package:denial_design/kit_chrome_spec.dart' show KitDockTerminology;
import 'package:denial_design/kit_look.dart' show KitLook;
import 'package:denial_design/kit_settings_blueprint.dart';

import 'mod_node.dart' show KitModNode, KitModNodeKind;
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
    'bar': ShellSettingsHubOverride(
      title: 'Top Bar (Hidden)',
      zhTitle: '顶部栏（已隐藏）',
      subtitle:
          'Optional extra top bar; Windows 11 uses the bottom Taskbar by default.',
      zhSubtitle: '可选扩展顶栏，Windows 11 默认仅使用底部任务栏。',
      hidden: true,
      hiddenTabs: <String>['island'],
      preferredTab: 'surfaces',
    ),
    'dock': ShellSettingsHubOverride(
      title: 'Taskbar & Start Menu',
      zhTitle: '任务栏与开始菜单',
      subtitle:
          'Configure taskbar edge and behavior, icon style, Start menu, and pinned apps.',
      zhSubtitle: '调整任务栏停靠位置、交互方式、图标样式与固定应用分区。',
      hiddenSections: <String>['waveMagnification'],
      preferredTab: 'behavior',
    ),
  },
);

/// Returns true when [node] or any descendant / `itemTemplate` renders [atomId].
bool modTreeContainsAtom(KitModNode node, String atomId) {
  if (node.kind == KitModNodeKind.atom && node.atomId == atomId) return true;
  if (node.itemTemplate != null &&
      modTreeContainsAtom(node.itemTemplate!, atomId)) {
    return true;
  }
  for (final child in node.children) {
    if (modTreeContainsAtom(child, atomId)) return true;
  }
  return false;
}

/// Returns true when [manifest]'s active surface for [slot] renders the
/// built-in [atomId] (e.g. `'bar.strip'` or `'dock.surface'`).
bool manifestSlotUsesBuiltinAtom(
  ShellManifest? manifest,
  String slot,
  String atomId,
) {
  final surface = manifest?.surfaceBySlot(slot);
  if (surface == null) return false;
  return modTreeContainsAtom(surface.root, atomId);
}

/// Automatically derives structural Settings hub overrides from [manifest]'s
/// actual enabled surface slots and [look]'s `chrome.dockTerminology` so
/// external pure-JSON desktop packs adapt the Settings sidebar automatically
/// without having to hand-author boilerplate `settingsBlueprint` entries.
ShellSettingsBlueprint deriveAutoSettingsBlueprint({
  ShellManifest? manifest,
  KitLook? look,
}) {
  if (manifest == null) return ShellSettingsBlueprint.empty;
  final explicitHubs =
      manifest.settingsBlueprint?.hubOverrides ??
      const <String, ShellSettingsHubOverride>{};
  final autoHubs = <String, ShellSettingsHubOverride>{};

  final primaryBar = manifest.surfaceBySlot('primaryBar');
  if (!explicitHubs.containsKey('bar') && primaryBar == null) {
    autoHubs['bar'] = const ShellSettingsHubOverride(
      title: 'Top Bar (Hidden)',
      zhTitle: '顶部栏（已隐藏）',
      subtitle: 'Top bar is disabled by the active desktop pack.',
      zhSubtitle: '当前桌面包未启用顶部栏。',
      hidden: true,
      hiddenTabs: <String>['island'],
    );
  }

  final primaryDock = manifest.surfaceBySlot('primaryDock');
  if (!explicitHubs.containsKey('dock')) {
    if (primaryDock == null) {
      autoHubs['dock'] = const ShellSettingsHubOverride(
        title: 'Dock (Hidden)',
        zhTitle: '程序坞（已隐藏）',
        subtitle: 'Dock / Taskbar is disabled by the active desktop pack.',
        zhSubtitle: '当前桌面包未启用程序坞或任务栏。',
        hidden: true,
      );
    } else {
      final resolvedLook =
          look ??
          (manifest.look != null ? KitLook.builtin(manifest.look!) : null);
      final term =
          resolvedLook?.effectiveChrome.dockTerminology ??
          KitDockTerminology.dock;
      final usesBuiltinDock = modTreeContainsAtom(
        primaryDock.root,
        'dock.surface',
      );
      if (term == KitDockTerminology.taskbar) {
        autoHubs['dock'] = ShellSettingsHubOverride(
          title: 'Taskbar',
          zhTitle: '任务栏',
          subtitle: usesBuiltinDock
              ? 'Configure taskbar edge, icons, and pinned apps.'
              : 'Managed by the active desktop pack declarative taskbar layout.',
          zhSubtitle: usesBuiltinDock
              ? '调整任务栏停靠位置、图标与常驻应用。'
              : '当前任务栏由桌面包声明式布局接管。',
          hiddenSections: const <String>['waveMagnification'],
          preferredTab: 'behavior',
        );
      } else if (term == KitDockTerminology.panel) {
        autoHubs['dock'] = ShellSettingsHubOverride(
          title: 'Panel',
          zhTitle: '面板',
          subtitle: usesBuiltinDock
              ? 'Configure panel placement and task manager.'
              : 'Managed by the active desktop pack declarative panel layout.',
          zhSubtitle: usesBuiltinDock
              ? '调整面板位置与任务管理器行为。'
              : '当前面板由桌面包声明式布局接管。',
          hiddenSections: const <String>['waveMagnification'],
          preferredTab: 'behavior',
        );
      } else if (term == KitDockTerminology.dash) {
        autoHubs['dock'] = const ShellSettingsHubOverride(
          title: 'Dash',
          zhTitle: 'Dash 扩展坞',
          hiddenSections: <String>['waveMagnification'],
        );
      } else if (!usesBuiltinDock) {
        autoHubs['dock'] = const ShellSettingsHubOverride(
          subtitle: 'Managed by the active desktop pack declarative layout.',
          zhSubtitle: '当前底栏由桌面包声明式布局接管。',
          hiddenSections: <String>['waveMagnification'],
        );
      }
    }
  }

  if (autoHubs.isEmpty) return ShellSettingsBlueprint.empty;
  return ShellSettingsBlueprint(
    hubOverrides: Map<String, ShellSettingsHubOverride>.unmodifiable(autoHubs),
  );
}

/// Resolves the merged effective [ShellSettingsBlueprint] for the active
/// [manifest] and [preset], layering auto-derived slot adaptations beneath
/// explicit manifest and user preset overrides.
ShellSettingsBlueprint resolveEffectiveSettingsBlueprint({
  ShellManifest? manifest,
  ShellPreset? preset,
  KitLook? look,
}) {
  final auto = deriveAutoSettingsBlueprint(manifest: manifest, look: look);
  final base = manifest?.settingsBlueprint ?? ShellSettingsBlueprint.empty;
  var merged = auto.merge(base);
  final userBp = preset?.settingsBlueprint;
  if (userBp != null && !userBp.isEmpty) {
    merged = merged.merge(userBp);
  }
  return merged;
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

  final boundedSections = parsed.customSections.length > 24
      ? parsed.customSections.sublist(0, 24)
      : parsed.customSections;
  if (parsed.customSections.length > 24) {
    diagnostics.add('Truncated settingsBlueprint.customSections to 24 entries');
  }

  return ShellSettingsBlueprint(
    hubOverrides: parsed.hubOverrides,
    customSections: List<ShellSettingsSectionSpec>.unmodifiable(boundedSections),
    hubOrder: parsed.hubOrder,
  );
}
