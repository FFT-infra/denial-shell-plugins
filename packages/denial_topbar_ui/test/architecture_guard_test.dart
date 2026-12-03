import 'dart:io';

import 'package:denial_design/kit_panel_style.dart';
import 'package:denial_module_engine/preset_panel_packs.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('Architecture guard failed: $message');
}

/// Checks whether any `dispose()` method body in [source] invokes `ref.read(`.
bool _hasRefReadInDispose(String source) {
  final disposePattern = RegExp(r'\bvoid\s+dispose\s*\(\s*\)\s*\{');
  for (final match in disposePattern.allMatches(source)) {
    var depth = 0;
    var index = match.end - 1;
    final start = index;
    while (index < source.length) {
      final ch = source.codeUnitAt(index);
      if (ch == 0x7b /* { */) {
        depth++;
      } else if (ch == 0x7d /* } */) {
        depth--;
        if (depth == 0) {
          final body = source.substring(start, index + 1);
          if (body.contains('ref.read(')) return true;
          break;
        }
      }
      index++;
    }
  }
  return false;
}

/// Enforces `denial_topbar` architectural invariants:
/// 1. No cross-plugin imports (`package:denial_dock/`).
/// 2. No raw `Process.run`, `Process.runSync`, or `Process.start` in `lib/`
///    (all subprocesses must go through `denial_shell_kit/detached_run.dart`).
/// 3. No `ref.read(` inside `dispose()` (throws on unmounted ConsumerState).
/// 4. No duplicate `useCustomShell` capability checks outside SSOT.
/// 5. No deleted legacy settings widget files (`setting_bits.dart`,
///    `bar_settings_widgets.dart`, `tethered.dart`).
/// 6. Every `usesCustomControlCenter` archetype has a handler in
///    `control_center_shells.dart`.
/// 7. `pubspec.yaml` stays pinned at `version: 0.0.0`.
void main() {
  final libDir = Directory('lib');
  if (!libDir.existsSync()) {
    throw StateError('Run from plugins/denial_topbar');
  }

  final dockImport = RegExp(r'package:(denial_dock|denial_dock_ui)/');
  final rawProcess = RegExp(r'\bProcess\.(run|runSync|start)\s*\(');
  final duplicateCustomCheck = RegExp(
    r'archetype\s*!=\s*KitShellArchetype\.macos\s*&&\s*archetype\s*!=\s*KitShellArchetype\.denial',
  );

  for (final entity in libDir.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final text = entity.readAsStringSync();
    _expect(
      !dockImport.hasMatch(text),
      '${entity.path} must not import denial_dock_ui directly',
    );
    _expect(
      !rawProcess.hasMatch(text),
      '${entity.path} must use denial_services/detached_run.dart instead of raw Process.*',
    );
    _expect(
      !_hasRefReadInDispose(text),
      '${entity.path} must not call ref.read() inside dispose()',
    );
    _expect(
      !duplicateCustomCheck.hasMatch(text),
      '${entity.path} must use KitShellArchetype.usesCustomControlCenter',
    );
  }

  for (final removed in const <String>[
    'lib/src/panels/setting_bits.dart',
    'lib/src/panels/bar_settings_widgets.dart',
    'lib/src/tethered.dart',
    'lib/src/panels/control_center_shells.dart',
    'lib/src/panels/nc_shell_views.dart',
    'lib/src/mod_atoms.dart',
  ]) {
    _expect(
      !File(removed).existsSync(),
      'Deleted duplicate file $removed must not return',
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

  final pubspec = File('pubspec.yaml').readAsStringSync();
  _expect(
    RegExp(r'^version:\s*0\.0\.0\s*$', multiLine: true).hasMatch(pubspec),
    'plugins/denial_topbar/pubspec.yaml must keep version: 0.0.0',
  );
}
