import 'dart:io';

import 'package:denial_design/kit_panel_style.dart';
import 'package:denial_module_engine/preset_panel_packs.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('Architecture guard failed: $message');
}

/// Enforces `denial_topbar_ui` runtime & widget invariants (repo-wide layer
/// DAG, raw `Process.*`, `ref.read` in `dispose()`, retired paths, and version
/// pins run in `tools/check_arch.dart`):
/// 1. No duplicate `useCustomShell` capability checks outside SSOT.
/// 2. Every [KitShellArchetype] has built-in CC & NC trees in [PresetPanelPacks].
/// 3. Canonical `CompactMonthCalendar`, `MacRow`, `Reveal`, and `_Capsule`
///    focus/clip invariants remain intact.
void main() {
  final libDir = Directory('lib');
  if (!libDir.existsSync()) {
    throw StateError('Run from packages/denial_topbar_ui');
  }

  final duplicateCustomCheck = RegExp(
    r'archetype\s*!=\s*KitShellArchetype\.macos\s*&&\s*archetype\s*!=\s*KitShellArchetype\.denial',
  );

  for (final entity in libDir.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final text = entity.readAsStringSync();
    _expect(
      !duplicateCustomCheck.hasMatch(text),
      '${entity.path} must use KitShellArchetype.usesCustomControlCenter',
    );
  }

  for (final arch in KitShellArchetype.values) {
    final cc = PresetPanelPacks.builtinControlCenter(arch);
    final nc = PresetPanelPacks.builtinNotificationCenter(arch);
    _expect(
      cc.root.children.isNotEmpty,
      'PresetPanelPacks.builtinControlCenter missing tree for ${arch.name}',
    );
    _expect(
      nc.spec.root.children.isNotEmpty,
      'PresetPanelPacks.builtinNotificationCenter missing tree for ${arch.name}',
    );
  }

  final ncFile = File('lib/src/panels/notification_center.dart').readAsStringSync();
  _expect(
    !ncFile.contains('_CompactMonthCalendar') && !ncFile.contains('_enMonths'),
    'notification_center.dart must use canonical CompactMonthCalendar from calendar_widget.dart',
  );

  final macKit = File('../denial_design/lib/mac_kit.dart').readAsStringSync();
  _expect(
    macKit.contains('shape: rowRadius') && macKit.contains('ringInside: true'),
    'MacRow must pass shape: rowRadius and ringInside: true to Pressable so focus rings never clip in Reveal/_Scroll',
  );
  _expect(
    macKit.contains('clipBehavior: _settledOpen ? Clip.none : Clip.hardEdge'),
    'Reveal must stop clipping once settled open so focus rings are not chopped off',
  );

  final ccTiles = File('lib/src/panels/cc_tiles.dart').readAsStringSync();
  _expect(
    !ccTiles.contains('BorderRadius.horizontal('),
    '_Capsule must not split keyboard focus into a clipped half-pill Pressable inside _Tile',
  );
  _expect(
    ccTiles.contains('focusable: false'),
    'Nested pointer-only Pressable sub-targets inside _Capsule and _SliderTile must set focusable: false',
  );
}
