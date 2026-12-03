import 'dart:io';

import 'package:denial_design/kit_panel_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/preset_panel_packs.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('PresetPanelPacks test failed: $message');
}

void main() {
  // 1. Every archetype has a valid declarative Control Centre & Notification
  //    Centre pack that round-trips cleanly through JSON.
  for (final arch in KitShellArchetype.values) {
    final cc = PresetPanelPacks.builtinControlCenter(arch);
    _expect(
      cc.id == 'panel.cc.${arch.name}',
      'CC id matches convention for ${arch.name}',
    );
    _expect(
      cc.hosts.contains(KitModHost.controlCenter),
      'CC pack targets controlCenter host for ${arch.name}',
    );
    _expect(
      cc.root.children.isNotEmpty,
      'CC pack has non-empty root tree for ${arch.name}',
    );
    final ccRound = KitModSpec.fromJson(cc.toJson());
    _expect(
      ccRound != null && ccRound.id == cc.id && ccRound.root.children.length == cc.root.children.length,
      'CC pack JSON round-trip succeeds for ${arch.name}',
    );

    final nc = PresetPanelPacks.builtinNotificationCenter(arch);
    _expect(
      nc.spec.id == 'panel.nc.${arch.name}',
      'NC id matches convention for ${arch.name}',
    );
    _expect(
      nc.width >= 300 && nc.width <= 700,
      'NC width in sane bounds for ${arch.name}: ${nc.width}',
    );
    _expect(
      nc.spec.root.children.isNotEmpty,
      'NC pack has non-empty root tree for ${arch.name}',
    );
    final ncRound = KitModSpec.fromJson(nc.spec.toJson());
    _expect(
      ncRound != null && ncRound.id == nc.spec.id,
      'NC pack JSON round-trip succeeds for ${arch.name}',
    );
  }

  // 2. Placement fidelity for key desktop archetypes.
  _expect(
    PresetPanelPacks.builtinNotificationCenter(KitShellArchetype.gnome).placement ==
        PresetNcPlacement.centred,
    'GNOME dual-pane date menu centers below top bar',
  );
  _expect(
    PresetPanelPacks.builtinNotificationCenter(KitShellArchetype.windows).frameless,
    'Windows 11 notification centre uses frameless stacked Fluent cards',
  );
  _expect(
    PresetPanelPacks.builtinNotificationCenter(KitShellArchetype.caelestia).placement ==
        PresetNcPlacement.sideDrawer,
    'Caelestia notification centre opens as trailing side drawer',
  );

  // 3. User override precedence & clone-to-studio workflow.
  _expect(
    !PresetPanelPacks.hasUserControlCenterOverride(KitShellArchetype.windows),
    'Windows CC starts without user override',
  );
  final cloned = PresetPanelPacks.cloneControlCenterToUser(
    KitShellArchetype.windows,
  );
  _expect(
    PresetPanelPacks.hasUserControlCenterOverride(KitShellArchetype.windows),
    'Cloning creates active user CC override',
  );
  final custom = cloned.copyWith(name: 'My Custom Fluent CC');
  kitModules.upsert(custom);
  _expect(
    PresetPanelPacks.resolveControlCenter(KitShellArchetype.windows).name ==
        'My Custom Fluent CC',
    'Saved user override takes precedence over built-in preset pack',
  );
  kitModules.remove(custom.id);
  _expect(
    !PresetPanelPacks.hasUserControlCenterOverride(KitShellArchetype.windows),
    'Removing override cleanly restores built-in preset pack',
  );

  stdout.writeln('All PresetPanelPacks tests passed.');
}
