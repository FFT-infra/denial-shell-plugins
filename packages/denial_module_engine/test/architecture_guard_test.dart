import 'dart:io';

import 'package:denial_design/kit_color_math.dart';
import 'package:denial_design/kit_look.dart';
import 'package:denial_design/kit_settings_order.dart';
import 'package:denial_module_engine/shell_preset.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('Architecture guard failed: $message');
}

/// Enforces `denial_module_engine` & `denial_design` runtime & structural
/// invariants (static layer DAG, version pins, privacy leaks, BackdropFilter,
/// and Transform.scale guards run repo-wide in `tools/check_arch.dart`):
/// 1. Every [KitShellArchetype] has valid canonical capabilities, labels, and
///    matching built-in [KitLook] + [ShellPreset] entries (SSOT).
/// 2. [kitRec709Luminance], [kitDesaturateMatrix], [kitTintMatrix], and
///    [kitMonochromeTintMatrix] produce valid normalized outputs.
/// 3. Legacy settings page aliases resolve cleanly through [kitPageIndex].
/// 4. [KitMorph] retains ClipRRect/Transform layers and uses one unified
///    floating detailShell paint path before `_arrived`.
void main() {
  final libDir = Directory('lib');
  if (!libDir.existsSync()) {
    throw StateError('Run from packages/denial_module_engine');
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
      ShellPreset.legacyAliases.containsKey(arch.name) ||
          ShellPreset.all.any(
            (preset) => KitLook.builtin(preset.look)?.archetype == arch,
          ),
      'ShellPreset.all or legacyAliases missing a preset for archetype ${arch.name}',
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

  // 3. Settings page alias resolution against the 8 canonical hubs.
  _expect(
    kitCanonicalSettingsHubIds.length == 8,
    'expected 8 canonical settings hubs',
  );
  for (final entry in kitSettingsPageAliases.entries) {
    final targetIndex = kitCanonicalSettingsHubIds.indexOf(entry.value);
    _expect(
      targetIndex >= 0 &&
          kitPageIndex(kitCanonicalSettingsHubIds, entry.key) == targetIndex,
      'alias ${entry.key} must resolve to ${entry.value}',
    );
    final resolved = kitResolveSettingsTarget(entry.key);
    _expect(
      resolved != null && resolved.pageId == entry.value,
      'kitResolveSettingsTarget(${entry.key}) must resolve to ${entry.value}',
    );
  }

  // 4. KitMorph retains ClipRRect/Transform layers and uses one unified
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
