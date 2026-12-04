import 'dart:io';

import 'package:denial_design/kit_color_math.dart';
import 'package:denial_design/kit_look.dart';
import 'package:denial_design/kit_settings_order.dart';
import 'package:denial_module_engine/shell_preset.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('Architecture guard failed: $message');
}

/// Enforces `denial_shell_kit` architectural invariants:
/// 1. Every [KitShellArchetype] has valid canonical capabilities, labels, and
///    matching built-in [KitLook] + [ShellPreset] entries (SSOT).
/// 2. [kitRec709Luminance], [kitDesaturateMatrix], [kitTintMatrix], and
///    [kitMonochromeTintMatrix] produce valid normalized outputs.
/// 3. Legacy settings page aliases resolve cleanly through [kitPageIndex].
/// 4. `denial_shell_kit` never depends on plugin packages (`denial_topbar` or
///    `denial_dock`).
/// 5. `pubspec.yaml` stays pinned at `version: 0.0.0`.
void main() {
  final libDir = Directory('lib');
  if (!libDir.existsSync()) {
    throw StateError('Run from packages/denial_shell_kit');
  }

  // 1. Exhaustive archetype SSOT capability & look/preset matrix.
  for (final arch in KitShellArchetype.values) {
    _expect(
      arch.label.trim().isNotEmpty,
      '${arch.name}.label must not be empty',
    );
    _expect(
      arch.controlCenterWidth >= 300 && arch.controlCenterWidth <= 560,
      '${arch.name}.controlCenterWidth out of bounds: ${arch.controlCenterWidth}',
    );
    _expect(
      KitShellArchetype.tryParse(arch.name) == arch,
      '${arch.name} round-trips through tryParse',
    );
    if (arch.usesCustomControlCenter) {
      _expect(
        !arch.usesFloatingControlCenter(KitPanelStyle.floating),
        'custom CC archetype ${arch.name} must not report floating mode',
      );
    }
    _expect(
      KitLook.builtins.any((look) => look.archetype == arch),
      'KitLook.builtins missing a look for archetype ${arch.name}',
    );
    _expect(
      ShellPreset.all.any(
        (preset) => KitLook.builtin(preset.look)?.archetype == arch,
      ),
      'ShellPreset.all missing a preset for archetype ${arch.name}',
    );
  }
  _expect(
    !KitShellArchetype.macos.usesCustomControlCenter &&
        !KitShellArchetype.denial.usesCustomControlCenter,
    'macos and denial use the native Control Centre',
  );
  _expect(
    KitShellArchetype.macos.usesFloatingControlCenter(KitPanelStyle.floating),
    'macos floating panelStyle reports floating Control Centre',
  );
  _expect(
    !KitShellArchetype.windows.anchorsControlCenterAtTrigger(
      KitPanelStyle.anchored,
    ),
    'windows keeps trailing-edge Control Centre placement',
  );

  // 2. Canonical color math invariants.
  _expect(kitRec709Luminance(0, 0, 0) == 0, 'black luminance is 0');
  _expect(
    (kitRec709Luminance(1, 1, 1) - 1.0).abs() < 1e-9,
    'white luminance is 1',
  );
  _expect(kitDesaturateMatrix(1.0).length == 20, 'desaturate matrix length 20');
  _expect(
    kitTintMatrix(tintR: 0.2, tintG: 0.5, tintB: 1.0, amount: 1.0).length == 20,
    'tint matrix length 20',
  );
  _expect(
    kitMonochromeTintMatrix(r: 0.2, g: 0.5, b: 1.0, accentTint: true).length ==
        20,
    'monochrome tint matrix length 20',
  );

  // 3. Settings page alias resolution.
  const canonicalIds = <String>[
    'bar.appearance',
    'bar.look',
    'bar.layout',
    'bar.items',
    'bar.island',
    'bar.workspaces',
    'dock.behavior',
    'dock.style',
    'dock.content',
  ];
  for (final entry in kitSettingsPageAliases.entries) {
    final targetIndex = canonicalIds.indexOf(entry.value);
    _expect(
      targetIndex >= 0 && kitPageIndex(canonicalIds, entry.key) == targetIndex,
      'alias ${entry.key} must resolve to ${entry.value}',
    );
  }

  // 4. Module engine must never import Layer 4 UI or Layer 5 plugin packages.
  final forbidden = RegExp(
    r'package:(denial_topbar_ui|denial_dock_ui|denial_studio_ui|denial_shell|denial_topbar|denial_dock)/',
  );
  for (final entity in libDir.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final text = entity.readAsStringSync();
    _expect(
      !forbidden.hasMatch(text),
      '${entity.path} must not import a UI or plugin package',
    );
  }

  // 5. Version pin.
  final pubspec = File('pubspec.yaml').readAsStringSync();
  _expect(
    RegExp(r'^version:\s*0\.0\.0\s*$', multiLine: true).hasMatch(pubspec),
    'packages/denial_module_engine/pubspec.yaml must keep version: 0.0.0',
  );

  // 6. Repo hygiene: forbid personal machine paths or private tunnel IPs.
  final leakPattern = RegExp(
    r'/Users/[A-Za-z0-9._-]+/|/Volumes/[A-Za-z0-9._-]+/|'
    r'\b100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.(?!0\.[12]\b)\d+\.\d+\b',
  );
  final repoRoot = Directory('../..');
  for (final sub in const <String>[
    'packages/denial_design',
    'packages/denial_services',
    'packages/denial_module_engine',
    'packages/denial_studio_ui',
    'packages/denial_topbar_ui',
    'packages/denial_dock_ui',
    'plugins/denial_shell',
  ]) {
    final dir = Directory('${repoRoot.path}/$sub');
    if (!dir.existsSync()) continue;
    for (final entity in dir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (entity.path.endsWith('architecture_guard_test.dart')) continue;
      final text = entity.readAsStringSync();
      _expect(
        !leakPattern.hasMatch(text),
        '${entity.path} must not contain personal local paths or private IPs',
      );
    }
  }

  // 7. No BackdropFilter inside FadeTransition or Opacity in kit_glass.dart.
  final kitGlass = File('../denial_design/lib/kit_glass.dart').readAsStringSync();
  final backdropIdx = kitGlass.indexOf('BackdropFilter(');
  _expect(backdropIdx > 0, 'kit_glass.dart must construct BackdropFilter');
  final postBackdropTail = kitGlass.substring(
    backdropIdx,
    kitGlass.indexOf('Path _shape('),
  );
  _expect(
    !postBackdropTail.contains('FadeTransition('),
    'kit_glass.dart must never wrap BackdropFilter or plate in FadeTransition()',
  );
  _expect(
    !postBackdropTail.contains('Opacity('),
    'kit_glass.dart must never wrap BackdropFilter or plate in Opacity()',
  );

  // 8. No conditional Transform.scale tree-depth swap in any lib/*.dart (eats taps).
  final conditionalScaleExact = RegExp(
    r'(?<!\.)\b(value|scale)\s*==\s*1(\.0)?\s*\?[^;]*Transform\.scale',
  );
  final conditionalScaleEps = RegExp(
    r'\([^)]*-\s*1(\.0)?\)\.abs\(\)\s*<[^;]*\?[^;]*Transform\.scale',
  );
  for (final sub in const <String>[
    'packages/denial_design/lib',
    'packages/denial_services/lib',
    'packages/denial_module_engine/lib',
    'packages/denial_studio_ui/lib',
    'packages/denial_topbar_ui/lib',
    'packages/denial_dock_ui/lib',
    'plugins/denial_shell/lib',
  ]) {
    final dir = Directory('${repoRoot.path}/$sub');
    if (!dir.existsSync()) continue;
    for (final entity in dir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final text = entity.readAsStringSync();
      _expect(
        !conditionalScaleExact.hasMatch(text) &&
            !conditionalScaleEps.hasMatch(text),
        '${entity.path} must keep Transform.scale unconditionally in the widget tree',
      );
    }
  }

  // 9. KitMorph retains ClipRRect/Transform layers and uses one unified
  // floating detailShell paint path before _arrived so settle cannot flash.
  final kitMorph = File('../denial_design/lib/kit_morph.dart').readAsStringSync();
  _expect(
    kitMorph.contains('LayerHandle<ClipRRectLayer>'),
    'kit_morph.dart must retain ClipRRectLayer via LayerHandle',
  );
  _expect(
    kitMorph.contains('oldLayer:'),
    'kit_morph.dart must pass oldLayer to retained pushClipRRect/pushTransform calls',
  );
  _expect(
    kitMorph.contains('void dispose()') &&
        kitMorph.contains('_detailClipLayer.layer = null;'),
    'kit_morph.dart must clear retained LayerHandles in dispose()',
  );
  final floatingIdx = kitMorph.indexOf('if (!_fadeChildren && shell != null)');
  final arrivedIdx = kitMorph.indexOf('if (_arrived)');
  _expect(
    floatingIdx > 0 && arrivedIdx > floatingIdx,
    'kit_morph.dart must handle floating detailShell before _arrived to prevent branch-swap flash',
  );
}
