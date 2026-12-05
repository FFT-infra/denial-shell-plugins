/// Pure-Dart declarative Detail Popover Packs for Wi-Fi, Bluetooth, Audio,
/// Display, Battery, Power, and Now Playing Media across every [KitShellArchetype].
///
/// Every detail popover is composed from first-class interactive system atoms
/// (`wifi.header`, `wifi.networks`, `wifi.footer`, `bluetooth.header`,
/// `bluetooth.devices`, `bluetooth.footer`, `audio.master`, `audio.outputs`,
/// `audio.streams`, `audio.footer`, `display.brightness`, `display.controls`,
/// `display.footer`, `battery.summary`, `battery.profiles`, `battery.health`,
/// `battery.footer`, `power.profiles`, `media.header`, `media.players`) so users
/// can clone, reorder, prune, or augment any secondary popover with custom
/// modules in Module Studio.
library;

import 'package:denial_design/kit_panel_style.dart';

import 'mod_registry.dart';
import 'mod_schema.dart';

/// Canonical detail popover surfaces customizable via declarative [KitModSpec].
enum KitPopoverKind {
  wifi('Wi-Fi', 'Wi-Fi', 'wifi', 284),
  bluetooth('Bluetooth', '蓝牙', 'bluetooth', 284),
  audio('Sound', '声音', 'speaker.wave.3', 284),
  display('Display', '显示器', 'display', 284),
  battery('Battery', '电池', 'battery.100', 284),
  power('Power', '电源', 'bolt.fill', 284),
  media('Now Playing', '正在播放', 'play.circle.fill', 320),
  timer('Timer', '计时器', 'timer', 284),
  caffeine('Keep Awake', '保持亮屏', 'cup.and.saucer.fill', 284),
  clipboard('Clipboard', '剪贴板', 'clipboard', 300),
  input('Touchpad', '触控板', 'hand.tap.fill', 284),
  shortcuts('Shortcuts', '快捷键', 'keyboard', 320),
  vitals('System Vitals', '系统监测', 'cpu', 320);

  const KitPopoverKind(this.label, this.zhLabel, this.icon, this.defaultWidth);

  final String label;
  final String zhLabel;
  final String icon;
  final double defaultWidth;

  static KitPopoverKind? tryParse(Object? value) {
    if (value is! String) return null;
    for (final item in values) {
      if (item.name == value) return item;
    }
    return null;
  }
}

/// Complete declarative specification for a preset's detail popover.
class PresetPopoverPack {
  const PresetPopoverPack({required this.spec, required this.width});

  final KitModSpec spec;
  final double width;
}

/// Pure-Dart catalog & override resolver for all 13 declarative detail popovers.
abstract final class PresetPopoverPacks {
  static String moduleId(KitPopoverKind kind, KitShellArchetype arch) =>
      'panel.popover.${kind.name}.${arch.name}';

  static String globalModuleId(KitPopoverKind kind) =>
      'panel.popover.${kind.name}';

  /// Resolves the active declarative spec for [kind] under [arch].
  ///
  /// Precedence:
  /// 1. Per-preset user override (`panel.popover.<kind>.<arch>`)
  /// 2. Global user override (`panel.popover.<kind>`)
  /// 3. Built-in archetype pack
  static PresetPopoverPack resolve(
    KitPopoverKind kind,
    KitShellArchetype arch,
  ) {
    final base = builtin(kind, arch);
    final perArch = kitModules.byId(moduleId(kind, arch));
    if (perArch != null) {
      return PresetPopoverPack(spec: perArch, width: base.width);
    }
    final global = kitModules.byId(globalModuleId(kind));
    if (global != null) {
      return PresetPopoverPack(spec: global, width: base.width);
    }
    return base;
  }

  /// Whether the user has saved either a per-preset or global override for
  /// [kind] under [arch].
  static bool hasUserOverride(KitPopoverKind kind, KitShellArchetype arch) =>
      kitModules.byId(moduleId(kind, arch)) != null ||
      kitModules.byId(globalModuleId(kind)) != null;

  /// Clones the built-in popover pack for [kind] + [arch] into [kitModules]
  /// so the user can edit it live in Module Studio.
  static KitModSpec cloneToUser(KitPopoverKind kind, KitShellArchetype arch) {
    final id = moduleId(kind, arch);
    final existing = kitModules.byId(id);
    if (existing != null) return existing;
    final copy = builtin(kind, arch).spec;
    kitModules.upsert(copy);
    return copy;
  }

  /// Removes any per-preset override for [kind] + [arch], restoring the
  /// built-in pack (or global override if present).
  static void resetUserOverride(KitPopoverKind kind, KitShellArchetype arch) {
    kitModules.remove(moduleId(kind, arch));
  }

  /// Built-in declarative popover pack for [kind] + [arch].
  static PresetPopoverPack builtin(
    KitPopoverKind kind,
    KitShellArchetype arch,
  ) {
    final id = moduleId(kind, arch);
    final width = switch (arch) {
      KitShellArchetype.windows => 320.0,
      KitShellArchetype.gnome ||
      KitShellArchetype.plasma ||
      KitShellArchetype.hyprpanel ||
      KitShellArchetype.noctalia ||
      KitShellArchetype.caelestia =>
        kind == KitPopoverKind.media ? 320.0 : 304.0,
      _ => kind.defaultWidth,
    };
    final root = switch (kind) {
      KitPopoverKind.wifi => _wifiTree(arch),
      KitPopoverKind.bluetooth => _bluetoothTree(arch),
      KitPopoverKind.audio => _audioTree(arch),
      KitPopoverKind.display => _displayTree(arch),
      KitPopoverKind.battery => _batteryTree(arch),
      KitPopoverKind.power => _powerTree(arch),
      KitPopoverKind.media => _mediaTree(arch),
      KitPopoverKind.timer => _timerTree(arch),
      KitPopoverKind.caffeine => _caffeineTree(arch),
      KitPopoverKind.clipboard => _clipboardTree(arch),
      KitPopoverKind.input => _inputTree(arch),
      KitPopoverKind.shortcuts => _shortcutsTree(arch),
      KitPopoverKind.vitals => _vitalsTree(arch),
    };
    return PresetPopoverPack(
      width: width,
      spec: KitModSpec(
        id: id,
        name: '${arch.label} ${kind.label} Popover',
        description:
            'Declarative ${kind.label} detail popover for ${arch.label}.',
        icon: kind.icon,
        hosts: const <KitModHost>{KitModHost.controlCenter},
        root: root,
      ),
    );
  }

  static KitModNode _wifiTree(KitShellArchetype arch) {
    final compactFooter =
        arch == KitShellArchetype.windows || arch == KitShellArchetype.omarchy;
    final showVitals =
        arch == KitShellArchetype.hyprpanel ||
        arch == KitShellArchetype.caelestia ||
        arch == KitShellArchetype.noctalia;
    return KitModNode(
      id: 'wifi_root',
      kind: KitModNodeKind.column,
      gap: 0,
      align: 'stretch',
      children: <KitModNode>[
        const KitModNode(
          id: 'wifi_header',
          kind: KitModNodeKind.atom,
          atomId: 'wifi.header',
        ),
        if (showVitals)
          const KitModNode(
            id: 'wifi_net_vitals',
            kind: KitModNodeKind.atom,
            atomId: 'vitals.strip',
            atomOptions: <String, Object?>{'compact': true},
          ),
        const KitModNode(
          id: 'wifi_networks',
          kind: KitModNodeKind.atom,
          atomId: 'wifi.networks',
        ),
        KitModNode(
          id: 'wifi_footer',
          kind: KitModNodeKind.atom,
          atomId: 'wifi.footer',
          atomOptions: <String, Object?>{'compact': compactFooter},
        ),
      ],
    );
  }

  static KitModNode _bluetoothTree(KitShellArchetype arch) {
    final compactFooter =
        arch == KitShellArchetype.windows || arch == KitShellArchetype.omarchy;
    return KitModNode(
      id: 'bt_root',
      kind: KitModNodeKind.column,
      gap: 0,
      align: 'stretch',
      children: <KitModNode>[
        const KitModNode(
          id: 'bt_header',
          kind: KitModNodeKind.atom,
          atomId: 'bluetooth.header',
        ),
        const KitModNode(
          id: 'bt_devices',
          kind: KitModNodeKind.atom,
          atomId: 'bluetooth.devices',
        ),
        KitModNode(
          id: 'bt_footer',
          kind: KitModNodeKind.atom,
          atomId: 'bluetooth.footer',
          atomOptions: <String, Object?>{'compact': compactFooter},
        ),
      ],
    );
  }

  static KitModNode _audioTree(KitShellArchetype arch) {
    final streamsFirst = arch == KitShellArchetype.plasma;
    return KitModNode(
      id: 'audio_root',
      kind: KitModNodeKind.column,
      gap: 0,
      align: 'stretch',
      children: <KitModNode>[
        const KitModNode(
          id: 'audio_master',
          kind: KitModNodeKind.atom,
          atomId: 'audio.master',
        ),
        if (streamsFirst) ...const <KitModNode>[
          KitModNode(
            id: 'audio_streams',
            kind: KitModNodeKind.atom,
            atomId: 'audio.streams',
          ),
          KitModNode(
            id: 'audio_outputs',
            kind: KitModNodeKind.atom,
            atomId: 'audio.outputs',
          ),
        ] else ...const <KitModNode>[
          KitModNode(
            id: 'audio_outputs',
            kind: KitModNodeKind.atom,
            atomId: 'audio.outputs',
          ),
          KitModNode(
            id: 'audio_streams',
            kind: KitModNodeKind.atom,
            atomId: 'audio.streams',
          ),
        ],
        const KitModNode(
          id: 'audio_footer',
          kind: KitModNodeKind.atom,
          atomId: 'audio.footer',
        ),
      ],
    );
  }

  static KitModNode _displayTree(KitShellArchetype arch) {
    return const KitModNode(
      id: 'display_root',
      kind: KitModNodeKind.column,
      gap: 0,
      align: 'stretch',
      children: <KitModNode>[
        KitModNode(
          id: 'display_brightness',
          kind: KitModNodeKind.atom,
          atomId: 'display.brightness',
        ),
        KitModNode(
          id: 'display_controls',
          kind: KitModNodeKind.atom,
          atomId: 'display.controls',
        ),
        KitModNode(
          id: 'display_footer',
          kind: KitModNodeKind.atom,
          atomId: 'display.footer',
        ),
      ],
    );
  }

  static KitModNode _batteryTree(KitShellArchetype arch) {
    final compactHealthFirst =
        arch == KitShellArchetype.hyprpanel ||
        arch == KitShellArchetype.omarchy;
    return KitModNode(
      id: 'battery_root',
      kind: KitModNodeKind.column,
      gap: 0,
      align: 'stretch',
      children: <KitModNode>[
        const KitModNode(
          id: 'battery_summary',
          kind: KitModNodeKind.atom,
          atomId: 'battery.summary',
        ),
        if (compactHealthFirst) ...const <KitModNode>[
          KitModNode(
            id: 'battery_health',
            kind: KitModNodeKind.atom,
            atomId: 'battery.health',
          ),
          KitModNode(
            id: 'battery_profiles',
            kind: KitModNodeKind.atom,
            atomId: 'battery.profiles',
          ),
        ] else ...const <KitModNode>[
          KitModNode(
            id: 'battery_profiles',
            kind: KitModNodeKind.atom,
            atomId: 'battery.profiles',
          ),
          KitModNode(
            id: 'battery_health',
            kind: KitModNodeKind.atom,
            atomId: 'battery.health',
          ),
        ],
        const KitModNode(
          id: 'battery_footer',
          kind: KitModNodeKind.atom,
          atomId: 'battery.footer',
        ),
      ],
    );
  }

  static KitModNode _powerTree(KitShellArchetype arch) {
    final includeSessionBar =
        arch != KitShellArchetype.macos && arch != KitShellArchetype.denial;
    return KitModNode(
      id: 'power_root',
      kind: KitModNodeKind.column,
      gap: 4,
      align: 'stretch',
      children: <KitModNode>[
        const KitModNode(
          id: 'power_profiles',
          kind: KitModNodeKind.atom,
          atomId: 'power.profiles',
        ),
        if (includeSessionBar)
          const KitModNode(
            id: 'power_session_bar',
            kind: KitModNodeKind.atom,
            atomId: 'power.bar',
          ),
      ],
    );
  }

  static KitModNode _mediaTree(KitShellArchetype arch) {
    final includeHeader = arch != KitShellArchetype.macos;
    return KitModNode(
      id: 'media_root',
      kind: KitModNodeKind.column,
      gap: 2,
      align: 'stretch',
      children: <KitModNode>[
        if (includeHeader)
          const KitModNode(
            id: 'media_header',
            kind: KitModNodeKind.atom,
            atomId: 'media.header',
          ),
        const KitModNode(
          id: 'media_players',
          kind: KitModNodeKind.atom,
          atomId: 'media.players',
        ),
      ],
    );
  }

  static KitModNode _timerTree(KitShellArchetype arch) => _singleAtomTree(
    rootId: 'timer_root',
    nodeId: 'timer_panel',
    atomId: 'timer.panel',
  );

  static KitModNode _caffeineTree(KitShellArchetype arch) => _singleAtomTree(
    rootId: 'caffeine_root',
    nodeId: 'caffeine_panel',
    atomId: 'caffeine.panel',
  );

  static KitModNode _clipboardTree(KitShellArchetype arch) => _singleAtomTree(
    rootId: 'clipboard_root',
    nodeId: 'clipboard_feed',
    atomId: 'clipboard.feed',
  );

  static KitModNode _inputTree(KitShellArchetype arch) => _singleAtomTree(
    rootId: 'input_root',
    nodeId: 'input_touchpad',
    atomId: 'input.touchpad',
  );

  static KitModNode _shortcutsTree(KitShellArchetype arch) => _singleAtomTree(
    rootId: 'shortcuts_root',
    nodeId: 'shortcuts_list',
    atomId: 'shortcuts.list',
  );

  static KitModNode _vitalsTree(KitShellArchetype arch) => _singleAtomTree(
    rootId: 'vitals_root',
    nodeId: 'vitals_monitor',
    atomId: 'vitals.monitor',
  );

  static KitModNode _singleAtomTree({
    required String rootId,
    required String nodeId,
    required String atomId,
  }) => KitModNode(
    id: rootId,
    kind: KitModNodeKind.column,
    gap: 0,
    align: 'stretch',
    children: <KitModNode>[
      KitModNode(id: nodeId, kind: KitModNodeKind.atom, atomId: atomId),
    ],
  );
}
