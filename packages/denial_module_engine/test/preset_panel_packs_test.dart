import 'dart:io';

import 'package:denial_design/kit_panel_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/preset_panel_packs.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('PresetPanelPacks test failed: $message');
}

void main() {
  kitModules.persistToStore = false;
  kitModules.loadJson(null, persist: false);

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
      ccRound != null &&
          ccRound.id == cc.id &&
          ccRound.root.children.length == cc.root.children.length,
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
    PresetPanelPacks.builtinNotificationCenter(KitShellArchetype.gnome)
            .placement ==
        PresetNcPlacement.centred,
    'GNOME dual-pane date menu centers below top bar',
  );
  _expect(
    PresetPanelPacks.builtinNotificationCenter(KitShellArchetype.windows)
        .frameless,
    'Windows 11 notification centre uses frameless stacked Fluent cards',
  );
  _expect(
    PresetPanelPacks.builtinNotificationCenter(KitShellArchetype.caelestia)
            .placement ==
        PresetNcPlacement.sideDrawer &&
        PresetPanelPacks.builtinNotificationCenter(KitShellArchetype.clavis)
            .spec
            .hosts
            .contains(KitModHost.drawer),
    'Caelestia & Clavis notification centres open as trailing side drawers',
  );

  // Guard: every non-macOS/non-Denial CC carries core connectivity, sliders,
  // and media controls while macOS / Denial keep cc.tile_grid intact.
  Iterable<String> collectAtoms(KitModNode node) sync* {
    if (node.kind == KitModNodeKind.atom && node.atomId.isNotEmpty) {
      yield node.atomId;
    }
    for (final child in node.children) {
      yield* collectAtoms(child);
    }
  }

  for (final arch in KitShellArchetype.values) {
    final atoms = collectAtoms(
      PresetPanelPacks.builtinControlCenter(arch).root,
    ).toSet();
    if (!arch.usesCustomControlCenter) {
      _expect(
        atoms.contains('cc.tile_grid'),
        '${arch.name} keeps native cc.tile_grid untouched',
      );
      continue;
    }
    for (final req in const <String>[
      'wifi.toggle',
      'audio.slider',
      'display.slider',
      'media.player',
    ]) {
      _expect(
        atoms.contains(req),
        '${arch.name} CC includes required atom $req',
      );
    }
  }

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

  // 4. All 13 detail popovers across all 13 archetypes resolve, round-trip,
  //    and honor per-preset > global > built-in precedence.
  _expect(
    KitPopoverKind.values.length == 13,
    'Expected 13 KitPopoverKind surfaces (including timer, caffeine, clipboard, input, shortcuts, vitals)',
  );
  for (final arch in KitShellArchetype.values) {
    for (final kind in KitPopoverKind.values) {
      final pack = PresetPopoverPacks.builtin(kind, arch);
      _expect(
        pack.spec.id == 'panel.popover.${kind.name}.${arch.name}',
        'Popover id matches convention for ${kind.name}/${arch.name}',
      );
      _expect(
        pack.width >= 260 && pack.width <= 420,
        'Popover width in bounds for ${kind.name}/${arch.name}',
      );
      _expect(
        pack.spec.root.children.isNotEmpty,
        'Popover tree non-empty for ${kind.name}/${arch.name}',
      );
      final round = KitModSpec.fromJson(pack.spec.toJson());
      _expect(
        round != null &&
            round.id == pack.spec.id &&
            round.root.children.length == pack.spec.root.children.length,
        'Popover JSON round-trip succeeds for ${kind.name}/${arch.name}',
      );
    }
  }

  final macMediaAtoms = PresetPopoverPacks.builtin(
    KitPopoverKind.media,
    KitShellArchetype.macos,
  ).spec.root.children.map((n) => n.atomId).toList(growable: false);
  _expect(
    !macMediaAtoms.contains('media.header') &&
        macMediaAtoms.contains('media.players'),
    'macOS media popover omits media.header and includes media.players',
  );
  for (final desktopArch in <KitShellArchetype>[
    KitShellArchetype.windows,
    KitShellArchetype.omarchy,
  ]) {
    final atoms = PresetPopoverPacks.builtin(
      KitPopoverKind.media,
      desktopArch,
    ).spec.root.children.map((n) => n.atomId).toList(growable: false);
    _expect(
      atoms.length >= 2 &&
          atoms[0] == 'media.header' &&
          atoms.contains('media.players'),
      '${desktopArch.name} media popover includes media.header and media.players',
    );
  }

  final globalWifi =
      PresetPopoverPacks.builtin(
        KitPopoverKind.wifi,
        KitShellArchetype.macos,
      ).spec.copyWith(
        id: PresetPopoverPacks.globalModuleId(KitPopoverKind.wifi),
        name: 'Global Custom Wi-Fi',
      );
  kitModules.upsert(globalWifi);
  _expect(
    PresetPopoverPacks.resolve(
          KitPopoverKind.wifi,
          KitShellArchetype.gnome,
        ).spec.name ==
        'Global Custom Wi-Fi',
    'Global popover override applies across archetypes',
  );
  final perGnomeWifi = PresetPopoverPacks.cloneToUser(
    KitPopoverKind.wifi,
    KitShellArchetype.gnome,
  ).copyWith(name: 'GNOME Custom Wi-Fi');
  kitModules.upsert(perGnomeWifi);
  _expect(
    PresetPopoverPacks.resolve(
          KitPopoverKind.wifi,
          KitShellArchetype.gnome,
        ).spec.name ==
        'GNOME Custom Wi-Fi',
    'Per-archetype popover override wins over global override',
  );
  PresetPopoverPacks.resetUserOverride(
    KitPopoverKind.wifi,
    KitShellArchetype.gnome,
  );
  kitModules.remove(globalWifi.id);
  _expect(
    !PresetPopoverPacks.hasUserOverride(
      KitPopoverKind.wifi,
      KitShellArchetype.gnome,
    ),
    'Clearing overrides restores built-in popover pack',
  );

  // 5. Pure-Dart KitModAtomOption metadata constructs cleanly for all 4 types.
  const schemaSamples = <KitModAtomOption>[
    KitModAtomOption(
      key: 'layout',
      label: 'Layout',
      zhLabel: '布局',
      type: KitModAtomOptionType.choice,
      defaultValue: 'accordion',
      choices: <KitModAtomChoice>[
        KitModAtomChoice(value: 'accordion', label: 'Accordion', zhLabel: '手风琴'),
        KitModAtomChoice(value: 'expanded', label: 'Expanded', zhLabel: '展开'),
      ],
    ),
    KitModAtomOption(
      key: 'showProgress',
      label: 'Progress',
      zhLabel: '进度条',
      type: KitModAtomOptionType.toggle,
      defaultValue: true,
    ),
    KitModAtomOption(
      key: 'maxPlayers',
      label: 'Max Players',
      zhLabel: '上限',
      type: KitModAtomOptionType.number,
      defaultValue: 8,
      min: 1,
      max: 12,
      step: 1,
    ),
    KitModAtomOption(
      key: 'emptyText',
      label: 'Placeholder',
      zhLabel: '占位',
      type: KitModAtomOptionType.text,
      defaultValue: '',
    ),
  ];
  _expect(
    schemaSamples.length == KitModAtomOptionType.values.length &&
        schemaSamples.first.choices.length == 2 &&
        schemaSamples[2].max == 12,
    'Atom option schema metadata covers all 4 control types cleanly',
  );

  stdout.writeln('All PresetPanelPacks tests passed.');
}
