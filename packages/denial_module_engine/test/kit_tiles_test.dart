import 'package:denial_module_engine/kit_tiles.dart';

void _expect(bool condition, String label) {
  if (!condition) throw StateError('FAIL: $label');
}

void main() {
  // Tile size parsing & dims lookup.
  for (final size in KitTileSize.values) {
    _expect(
      KitTileSize.tryParse(size.code) == size,
      'tryParse code ${size.code}',
    );
    _expect(
      KitTileSize.tryParse(size.gridLabel) == size,
      'tryParse gridLabel ${size.gridLabel}',
    );
    _expect(
      KitTileSize.fromDims(size.w, size.h) == size,
      'fromDims ${size.code}',
    );
  }
  _expect(KitTileSize.tryParse('3x3') == null, 'invalid tile size');

  // Built-in tiles registered.
  final reg = KitTileRegistry();
  for (final id in <String>[
    'wifi',
    'bluetooth',
    'media',
    'focus',
    'caffeine',
    'dark',
    'night',
    'screenshot',
    'colorpicker',
    'clipboard',
    'wallpaper',
    'power',
    'powermode',
    'recording',
    'rotateLock',
    'input',
    'display',
    'sound',
    'battery',
    'lock',
    'desktop',
    'search',
    'settings',
    'timer',
    'session',
    'vitals',
    'vitals_graph',
    'vitals_bars',
    'vitals_rings',
    'media_waveform',
  ]) {
    _expect(reg.byId(id) != null, 'builtin tile $id registered');
  }

  // Size cycling & clamping.
  final wifi = reg.byId('wifi')!;
  _expect(
    wifi.nextSize(KitTileSize.s1x1) == KitTileSize.s2x1,
    '1x1 -> 2x1 cycle',
  );
  _expect(
    wifi.nextSize(KitTileSize.s2x1) == KitTileSize.s2x2,
    '2x1 -> 2x2 cycle',
  );
  _expect(
    wifi.clampSize(4, 1) == KitTileSize.s2x1,
    'unsupported size falls back to defaultSize',
  );

  // Declarative / custom tile registration via unified register/unregister.
  var notified = 0;
  void onChange() => notified++;
  reg.addListener(onChange);

  reg.register(
    const KitTileSpec(
      id: 'mod.tile_tailscale',
      title: 'Tailscale VPN',
      description: 'Toggle mesh VPN',
      iconName: 'network.badge.shield.half.filled',
      category: KitTileCategory.custom,
      supportedSizes: <KitTileSize>[
        KitTileSize.s1x1,
        KitTileSize.s2x1,
        KitTileSize.s2x2,
      ],
      defaultSize: KitTileSize.s2x1,
    ),
  );
  _expect(notified == 1, 'register notifies listeners');
  _expect(reg.byId('mod.tile_tailscale')?.isCustom == true, 'custom tile present');
  reg.unregister('mod.tile_tailscale');
  _expect(reg.byId('mod.tile_tailscale') == null, 'custom tile unregistered');

  // Plugin tile with optionsSchema.
  reg.register(
    const KitTileSpec(
      id: 'plugin.fan_curve',
      title: 'Fan Curve',
      category: KitTileCategory.power,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s1x1,
      optionsSchema: <KitPartOption>[
        KitPartOption.choice(
          key: 'profile',
          label: 'Profile',
          defaultValue: 'quiet',
          choices: <KitOptionChoice>[
            KitOptionChoice(value: 'quiet', label: 'Quiet'),
            KitOptionChoice(value: 'turbo', label: 'Turbo'),
          ],
        ),
      ],
    ),
  );
  _expect(
    reg.byId('plugin.fan_curve')!.resolveOptions()['profile'] == 'quiet',
    'plugin tile default option resolves',
  );
  reg.unregister('plugin.fan_curve');
  _expect(reg.byId('plugin.fan_curve') == null, 'plugin tile unregistered');
  reg.removeListener(onChange);
}
