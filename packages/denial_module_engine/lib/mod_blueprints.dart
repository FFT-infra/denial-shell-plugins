/// Built-in declarative module blueprints and idempotent V1 legacy migration.
library;

import 'kit_tiles.dart' show KitTileSize;
import 'kit_widgets.dart' show KitWidgetSize;
import 'mod_schema.dart';

/// Built-in, cloneable starter blueprints spanning shell host surfaces and
/// widget/control families.
abstract final class KitModBlueprints {
  static const KitModSpec batteryRing = KitModSpec(
    id: 'blueprint.battery_ring',
    name: 'Battery Ring Card',
    description: 'High-contrast macOS-style battery ring and status card.',
    icon: 'battery.full',
    category: 'Essentials',
    hosts: <KitModHost>{KitModHost.widget, KitModHost.controlCenter},
    tileSize: KitTileSize.s1x1,
    widgetSize: KitWidgetSize.small,
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'surface',
      padding: 12,
      radius: 18,
      gap: 6,
      children: <KitModNode>[
        KitModNode(
          id: 'ring',
          kind: KitModNodeKind.ring,
          valueExpr: '{{battery.percent}}',
          maxValue: 100,
          text: '{{battery.percent}}%',
          width: 64,
          height: 64,
          colorRole: 'accent',
        ),
        KitModNode(
          id: 'status',
          kind: KitModNodeKind.text,
          text: '{{battery.status}}',
          fontSize: 11.5,
          colorRole: 'secondary',
        ),
      ],
    ),
  );

  static const KitModSpec systemVitals = KitModSpec(
    id: 'blueprint.system_vitals',
    name: 'System Vitals',
    description:
        'CPU & Memory progress bars paired with a live sparkline chart.',
    icon: 'cpu',
    category: 'System',
    hosts: <KitModHost>{KitModHost.widget, KitModHost.controlCenter},
    tileSize: KitTileSize.s2x2,
    widgetSize: KitWidgetSize.medium,
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'dark',
      padding: 14,
      radius: 18,
      gap: 8,
      children: <KitModNode>[
        KitModNode(
          id: 'hdr',
          kind: KitModNodeKind.row,
          gap: 6,
          children: <KitModNode>[
            KitModNode(
              id: 'ic',
              kind: KitModNodeKind.icon,
              icon: 'cpu',
              fontSize: 15,
              colorRole: 'accent',
            ),
            KitModNode(
              id: 'title',
              kind: KitModNodeKind.text,
              text: 'CPU {{system.cpu}}% · RAM {{system.ram}}%',
              fontSize: 12.5,
              fontWeight: 'semibold',
              colorRole: 'primary',
            ),
          ],
        ),
        KitModNode(
          id: 'cpu_bar',
          kind: KitModNodeKind.bar,
          valueExpr: '{{system.cpu}}',
          maxValue: 100,
          height: 6,
          colorRole: 'accent',
        ),
        KitModNode(
          id: 'chart',
          kind: KitModNodeKind.chart,
          seriesExpr: '{{system.cpuHistory}}',
          height: 40,
          colorRole: 'accent',
        ),
      ],
    ),
  );

  static const KitModSpec mediaCard = KitModSpec(
    id: 'blueprint.media_card',
    name: 'Now Playing Card',
    description: 'Media track info, progress bar, and playback action buttons.',
    icon: 'play.fill',
    category: 'Media',
    hosts: <KitModHost>{KitModHost.widget, KitModHost.controlCenter},
    tileSize: KitTileSize.s2x2,
    widgetSize: KitWidgetSize.medium,
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'glass',
      padding: 14,
      radius: 20,
      gap: 8,
      children: <KitModNode>[
        KitModNode(
          id: 'track',
          kind: KitModNodeKind.text,
          text: '{{media.title}}',
          fontSize: 14,
          fontWeight: 'semibold',
        ),
        KitModNode(
          id: 'artist',
          kind: KitModNodeKind.text,
          text: '{{media.artist}}',
          fontSize: 12,
          colorRole: 'secondary',
        ),
        KitModNode(
          id: 'prog',
          kind: KitModNodeKind.bar,
          valueExpr: '{{media.progress}}',
          maxValue: 100,
          height: 4,
          colorRole: 'primary',
        ),
        KitModNode(
          id: 'controls',
          kind: KitModNodeKind.row,
          gap: 12,
          children: <KitModNode>[
            KitModNode(
              id: 'prev',
              kind: KitModNodeKind.button,
              icon: 'backward',
              onTap: KitModAction(
                kind: KitModActionKind.shellAction,
                target: 'media.prev',
              ),
            ),
            KitModNode(
              id: 'play',
              kind: KitModNodeKind.button,
              icon: 'play.fill',
              bgRole: 'accent',
              colorRole: 'onAccent',
              onTap: KitModAction(
                kind: KitModActionKind.shellAction,
                target: 'media.play_pause',
              ),
            ),
            KitModNode(
              id: 'next',
              kind: KitModNodeKind.button,
              icon: 'forward',
              onTap: KitModAction(
                kind: KitModActionKind.shellAction,
                target: 'media.next',
              ),
            ),
          ],
        ),
      ],
    ),
  );

  static const KitModSpec clockCard = KitModSpec(
    id: 'blueprint.clock_card',
    name: 'Paper Calendar Card',
    description: 'Bright high-contrast date & clock widget card.',
    icon: 'calendar',
    category: 'Essentials',
    hosts: <KitModHost>{KitModHost.widget},
    widgetSize: KitWidgetSize.small,
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'light',
      padding: 14,
      radius: 20,
      gap: 4,
      children: <KitModNode>[
        KitModNode(
          id: 'day',
          kind: KitModNodeKind.text,
          text: '{{time.day}}',
          fontSize: 34,
          fontWeight: 'bold',
        ),
        KitModNode(
          id: 'wk',
          kind: KitModNodeKind.text,
          text: '{{time.weekday}} · {{time.hhmm}}',
          fontSize: 12,
          colorRole: 'secondary',
        ),
      ],
    ),
  );

  static const KitModSpec ccToggle = KitModSpec(
    id: 'blueprint.cc_toggle',
    name: 'Focus Toggle Tile',
    description: 'Control Centre 2x1 capsule tile with local or shell toggle.',
    icon: 'moon',
    category: 'Controls',
    hosts: <KitModHost>{KitModHost.controlCenter},
    tileSize: KitTileSize.s2x1,
    initialState: <String, Object?>{'active': false},
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'glass',
      padding: 12,
      radius: 18,
      onTap: KitModAction(
        kind: KitModActionKind.shellAction,
        target: 'system.dnd',
      ),
      children: <KitModNode>[
        KitModNode(
          id: 'row',
          kind: KitModNodeKind.row,
          gap: 10,
          children: <KitModNode>[
            KitModNode(
              id: 'ic',
              kind: KitModNodeKind.icon,
              icon: 'moon',
              fontSize: 18,
              colorRole: 'accent',
            ),
            KitModNode(
              id: 'col',
              kind: KitModNodeKind.column,
              gap: 2,
              children: <KitModNode>[
                KitModNode(
                  id: 'title',
                  kind: KitModNodeKind.text,
                  text: 'Focus Mode',
                  fontSize: 13,
                  fontWeight: 'semibold',
                ),
                KitModNode(
                  id: 'sub',
                  kind: KitModNodeKind.text,
                  text: 'Unread: {{notifications.unread}}',
                  fontSize: 11,
                  colorRole: 'secondary',
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  );

  static const KitModSpec ccSlider = KitModSpec(
    id: 'blueprint.cc_slider',
    name: 'Audio Slider Tile',
    description: 'Interactive 4x1 slider row displaying live percentage.',
    icon: 'speaker.wave.3.fill',
    category: 'Controls',
    hosts: <KitModHost>{KitModHost.controlCenter, KitModHost.widget},
    tileSize: KitTileSize.s4x1,
    widgetSize: KitWidgetSize.medium,
    initialState: <String, Object?>{'level': 65},
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'glass',
      padding: 12,
      radius: 18,
      gap: 6,
      children: <KitModNode>[
        KitModNode(
          id: 'top',
          kind: KitModNodeKind.row,
          gap: 6,
          children: <KitModNode>[
            KitModNode(
              id: 'ic',
              kind: KitModNodeKind.icon,
              icon: 'speaker.wave.3.fill',
              fontSize: 15,
            ),
            KitModNode(
              id: 'lbl',
              kind: KitModNodeKind.text,
              text: 'Volume {{audio.volume}}%',
              fontSize: 12.5,
              fontWeight: 'medium',
            ),
          ],
        ),
        KitModNode(
          id: 'slider',
          kind: KitModNodeKind.slider,
          valueExpr: '{{audio.volume}}',
          maxValue: 100,
          onChanged: KitModAction(
            kind: KitModActionKind.shellAction,
            target: 'system.volume_set',
            arg: '{{value}}',
          ),
        ),
      ],
    ),
  );

  static const KitModSpec barCapsule = KitModSpec(
    id: 'blueprint.bar_capsule',
    name: 'Bar Live Pill',
    description:
        'Compact Top Bar or Dock capsule showing CPU and network rate.',
    icon: 'cpu',
    category: 'Top Bar',
    hosts: <KitModHost>{KitModHost.bar, KitModHost.dock},
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.row,
      gap: 5,
      onTap: KitModAction(
        kind: KitModActionKind.shellAction,
        target: 'panel.control_center',
      ),
      children: <KitModNode>[
        KitModNode(
          id: 'ic',
          kind: KitModNodeKind.icon,
          icon: 'cpu',
          fontSize: 13,
        ),
        KitModNode(
          id: 'txt',
          kind: KitModNodeKind.text,
          text: '{{system.cpu}}% · {{system.netRx}}',
          fontSize: 12,
          fontWeight: 'medium',
        ),
      ],
    ),
  );

  static const KitModSpec barPopover = KitModSpec(
    id: 'blueprint.bar_popover',
    name: 'Bar Popover Menu',
    description: 'Menu bar pill that opens a multi-action glass popover card.',
    icon: 'camera',
    category: 'Top Bar',
    hosts: <KitModHost>{KitModHost.bar, KitModHost.dock},
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.popover,
      gap: 5,
      children: <KitModNode>[
        KitModNode(
          id: 'trigger_icon',
          kind: KitModNodeKind.icon,
          icon: 'camera',
          fontSize: 13.5,
        ),
        KitModNode(
          id: 'trigger_label',
          kind: KitModNodeKind.text,
          text: 'Tools',
          fontSize: 12,
          fontWeight: 'medium',
        ),
      ],
      popoverContent: KitModNode(
        id: 'pop',
        kind: KitModNodeKind.column,
        padding: 10,
        gap: 8,
        children: <KitModNode>[
          KitModNode(
            id: 'pop_title',
            kind: KitModNodeKind.text,
            text: 'Quick Capture',
            fontSize: 13,
            fontWeight: 'bold',
          ),
          KitModNode(
            id: 'shot_region',
            kind: KitModNodeKind.button,
            icon: 'camera',
            text: 'Screenshot Region',
            onTap: KitModAction(
              kind: KitModActionKind.shellAction,
              target: 'capture.region',
            ),
          ),
          KitModNode(
            id: 'pick_color',
            kind: KitModNodeKind.button,
            icon: 'paintbrush',
            text: 'Color Picker',
            onTap: KitModAction(
              kind: KitModActionKind.shellAction,
              target: 'capture.color_picker',
            ),
          ),
        ],
      ),
    ),
  );

  static const KitModSpec quickCounter = KitModSpec(
    id: 'blueprint.quick_counter',
    name: 'Interactive Counter',
    description:
        'Stateful card using persistent local counter buttons (- / +).',
    icon: 'bolt',
    category: 'Productivity',
    hosts: <KitModHost>{KitModHost.widget, KitModHost.controlCenter},
    tileSize: KitTileSize.s2x1,
    widgetSize: KitWidgetSize.small,
    initialState: <String, Object?>{'count': 0},
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'surface',
      padding: 14,
      radius: 18,
      gap: 8,
      children: <KitModNode>[
        KitModNode(
          id: 'lbl',
          kind: KitModNodeKind.text,
          text: 'Counter',
          fontSize: 12,
          colorRole: 'secondary',
        ),
        KitModNode(
          id: 'val',
          kind: KitModNodeKind.text,
          text: '{{state.count}}',
          fontSize: 28,
          fontWeight: 'bold',
        ),
        KitModNode(
          id: 'btns',
          kind: KitModNodeKind.row,
          gap: 8,
          children: <KitModNode>[
            KitModNode(
              id: 'dec',
              kind: KitModNodeKind.button,
              text: '-1',
              onTap: KitModAction(
                kind: KitModActionKind.incrementState,
                key: 'count',
                delta: -1,
              ),
            ),
            KitModNode(
              id: 'inc',
              kind: KitModNodeKind.button,
              text: '+1',
              bgRole: 'accent',
              colorRole: 'onAccent',
              onTap: KitModAction(
                kind: KitModActionKind.incrementState,
                key: 'count',
                delta: 1,
              ),
            ),
          ],
        ),
      ],
    ),
  );

  static const KitModSpec shellMonitor = KitModSpec(
    id: 'blueprint.shell_monitor',
    name: 'Script / API Monitor',
    description:
        'Runs a shell script or HTTP API and renders text + progress bar.',
    icon: 'terminal',
    category: 'Custom',
    hosts: <KitModHost>{KitModHost.bar, KitModHost.widget},
    widgetSize: KitWidgetSize.medium,
    dataSources: <KitModDataSource>[
      KitModDataSource(
        id: 'source',
        kind: KitModDataSourceKind.shell,
        command: 'echo \'{"text":"Disk OK","percentage":42}\'',
        intervalSeconds: 30,
        defaultValue: 'Ready',
      ),
    ],
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'glass',
      padding: 12,
      radius: 16,
      gap: 6,
      children: <KitModNode>[
        KitModNode(
          id: 'hdr',
          kind: KitModNodeKind.row,
          gap: 6,
          children: <KitModNode>[
            KitModNode(
              id: 'ic',
              kind: KitModNodeKind.icon,
              icon: 'terminal',
              fontSize: 14,
              colorRole: 'accent',
            ),
            KitModNode(
              id: 'txt',
              kind: KitModNodeKind.text,
              text: '{{source.text}}',
              fontSize: 13,
              fontWeight: 'semibold',
            ),
          ],
        ),
        KitModNode(
          id: 'bar',
          kind: KitModNodeKind.bar,
          valueExpr: '{{source.percentage}}',
          maxValue: 100,
          height: 5,
          colorRole: 'accent',
        ),
      ],
    ),
  );

  static const KitModSpec audioDisplayDeck = KitModSpec(
    id: 'blueprint.audio_display_deck',
    name: 'Live Audio & Display Deck',
    description: 'Composes native bidirectional Sound & Display sliders for Control Centre or Widgets.',
    icon: 'speaker.wave.3.fill',
    category: 'System',
    hosts: <KitModHost>{KitModHost.widget, KitModHost.controlCenter},
    tileSize: KitTileSize.s2x2,
    widgetSize: KitWidgetSize.medium,
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'surface',
      padding: 12,
      radius: 18,
      gap: 10,
      children: <KitModNode>[
        KitModNode(
          id: 'snd_atom',
          kind: KitModNodeKind.atom,
          atomId: 'audio.slider',
        ),
        KitModNode(
          id: 'disp_atom',
          kind: KitModNodeKind.atom,
          atomId: 'display.slider',
        ),
      ],
    ),
  );

  static const KitModSpec mediaMultiSurface = KitModSpec(
    id: 'blueprint.media_multi_surface',
    name: 'Adaptive Now Playing',
    description: 'Multi-variant module: compact pill on Menu Bar + full native player card in Widgets.',
    icon: 'play.fill',
    category: 'Media',
    hosts: <KitModHost>{KitModHost.bar, KitModHost.widget},
    tileSize: KitTileSize.s2x2,
    widgetSize: KitWidgetSize.medium,
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.atom,
      atomId: 'media.player',
    ),
    variants: <KitModHost, KitModNode>{
      KitModHost.bar: KitModNode(
        id: 'bar_root',
        kind: KitModNodeKind.row,
        bgRole: 'pill',
        padding: 4,
        gap: 6,
        onTap: KitModAction(
          kind: KitModActionKind.shellAction,
          target: 'media.play_pause',
        ),
        onScrollUp: KitModAction(
          kind: KitModActionKind.shellAction,
          target: 'media.prev',
        ),
        onScrollDown: KitModAction(
          kind: KitModActionKind.shellAction,
          target: 'media.next',
        ),
        children: <KitModNode>[
          KitModNode(
            id: 'bar_ic',
            kind: KitModNodeKind.icon,
            icon: 'play.fill',
            fontSize: 13,
            colorRole: 'accent',
          ),
          KitModNode(
            id: 'bar_txt',
            kind: KitModNodeKind.text,
            text: '{{media.title | default:Paused}}',
            fontSize: 12,
            fontWeight: 'medium',
          ),
        ],
      ),
    },
  );

  static const KitModSpec customMediaDeck = KitModSpec(
    id: 'blueprint.custom_media_deck',
    name: 'Composable Media Deck',
    description: 'Modular media player built from artwork, title, transport, and scrubber atoms.',
    icon: 'play.circle.fill',
    category: 'Media',
    hosts: <KitModHost>{KitModHost.controlCenter, KitModHost.widget},
    tileSize: KitTileSize.s2x2,
    widgetSize: KitWidgetSize.medium,
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'glass',
      padding: 12,
      radius: 20,
      gap: 10,
      children: <KitModNode>[
        KitModNode(
          id: 'top_row',
          kind: KitModNodeKind.row,
          gap: 12,
          align: 'center',
          children: <KitModNode>[
            KitModNode(
              id: 'art',
              kind: KitModNodeKind.atom,
              atomId: 'media.artwork',
              atomOptions: <String, Object?>{
                'size': 64,
                'radius': 12,
                'badgeSize': 20,
                'showBadge': true,
              },
            ),
            KitModNode(
              id: 'right_col',
              kind: KitModNodeKind.column,
              flex: 1,
              gap: 8,
              align: 'stretch',
              children: <KitModNode>[
                KitModNode(
                  id: 'meta',
                  kind: KitModNodeKind.atom,
                  atomId: 'media.meta',
                ),
                KitModNode(
                  id: 'transport',
                  kind: KitModNodeKind.atom,
                  atomId: 'media.transport',
                ),
              ],
            ),
          ],
        ),
        KitModNode(
          id: 'scrubber',
          kind: KitModNodeKind.atom,
          atomId: 'media.progress',
          atomOptions: <String, Object?>{
            'showTimestamps': true,
            'accentFill': true,
          },
        ),
      ],
    ),
  );

  static const List<KitModSpec> all = <KitModSpec>[
    batteryRing,
    systemVitals,
    mediaCard,
    clockCard,
    ccToggle,
    ccSlider,
    barCapsule,
    barPopover,
    quickCounter,
    shellMonitor,
    audioDisplayDeck,
    mediaMultiSurface,
    customMediaDeck,
  ];
}

/// Lossless, pure-Dart migrators from legacy V1 custom JSON definitions
/// (`customBarModules`, `ccCustomTiles`, `customWidgets`) to V2 [KitModSpec].
abstract final class KitModLegacyMigrator {
  static String _str(Map raw, String key, [String fallback = '']) {
    final v = raw[key];
    return v is String ? v.trim() : fallback;
  }

  static int _int(Map raw, String key, int fallback) {
    final v = raw[key];
    return v is num && v.isFinite ? v.round() : fallback;
  }

  static bool _bool(Map raw, String key, bool fallback) {
    final v = raw[key];
    return v is bool ? v : fallback;
  }

  static String _v2Id(String rawId, String prefix) {
    final cleaned = rawId.trim().toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9._-]+'),
      '_',
    );
    if (cleaned.isEmpty) return '';
    return cleaned.startsWith('mod.') ? cleaned : 'mod.${prefix}_$cleaned';
  }

  /// Converts a legacy V1 `customBarModules` map into a bar-hosted [KitModSpec].
  static KitModSpec? fromBarModuleJson(Object? raw) {
    if (raw is! Map) return null;
    final rawId = _str(raw, 'id');
    final label = _str(raw, 'label');
    if (rawId.isEmpty || label.isEmpty) return null;
    final id = _v2Id(rawId, 'bar');
    final cmd = _str(raw, 'command');
    final interval = _int(raw, 'intervalSeconds', 5).clamp(1, 3600);
    final fmt = _str(raw, 'format');
    final isJson = fmt == 'waybarJson' || fmt == 'json' || fmt == 'waybar';
    final prefix = _str(raw, 'prefix');
    final suffix = _str(raw, 'suffix');
    final icon = _str(raw, 'iconName', 'terminal');
    final showIcon = _bool(raw, 'showIcon', true);
    final onClick = _str(raw, 'onClickCommand');
    final onRight = _str(raw, 'onRightClickCommand');
    final onUp = _str(raw, 'onScrollUpCommand');
    final onDown = _str(raw, 'onScrollDownCommand');
    final hasAccent = raw['accentRgb'] is int;
    final textExpr = cmd.isEmpty
        ? '$prefix$label$suffix'
        : '$prefix{{src.text | default:$label}}$suffix';

    return KitModSpec(
      id: id,
      name: label,
      description: 'Migrated from legacy custom bar module ($rawId)',
      icon: icon.isEmpty ? 'terminal' : icon,
      category: 'Custom',
      hosts: const <KitModHost>{KitModHost.bar},
      dataSources: <KitModDataSource>[
        if (cmd.isNotEmpty)
          KitModDataSource(
            id: 'src',
            kind: KitModDataSourceKind.shell,
            command: cmd,
            intervalSeconds: interval,
            format: isJson ? 'waybarJson' : 'plain',
          ),
      ],
      root: KitModNode(
        id: 'root',
        kind: KitModNodeKind.row,
        bgRole: 'pill',
        padding: 4,
        gap: 5,
        onTap: onClick.isNotEmpty
            ? KitModAction(kind: KitModActionKind.shellCommand, target: onClick)
            : null,
        onSecondaryTap: onRight.isNotEmpty
            ? KitModAction(kind: KitModActionKind.shellCommand, target: onRight)
            : null,
        onScrollUp: onUp.isNotEmpty
            ? KitModAction(kind: KitModActionKind.shellCommand, target: onUp)
            : null,
        onScrollDown: onDown.isNotEmpty
            ? KitModAction(kind: KitModActionKind.shellCommand, target: onDown)
            : null,
        children: <KitModNode>[
          if (showIcon)
            KitModNode(
              id: 'ic',
              kind: KitModNodeKind.icon,
              icon: icon.isEmpty ? 'terminal' : icon,
              fontSize: 13,
              colorRole: hasAccent ? 'accent' : 'primary',
            ),
          KitModNode(
            id: 'txt',
            kind: KitModNodeKind.text,
            text: textExpr,
            fontSize: 12,
            fontWeight: 'medium',
          ),
        ],
      ),
    );
  }

  /// Converts a legacy V1 `ccCustomTiles` map into a Control Centre [KitModSpec].
  static KitModSpec? fromCcTileJson(Object? raw) {
    if (raw is! Map) return null;
    final rawId = _str(raw, 'id');
    final title = _str(raw, 'title');
    if (rawId.isEmpty || title.isEmpty) return null;
    final id = _v2Id(rawId, 'tile');
    final subtitle = _str(raw, 'subtitle');
    final icon = _str(raw, 'iconName', 'terminal');
    final cmd = _str(raw, 'command');
    final statusCmd = _str(raw, 'statusCommand');
    final isToggle = _bool(raw, 'isToggle', false);
    final sizeName = _str(raw, 'defaultSize', 's2x1');
    final tileSize = KitTileSize.values.firstWhere(
      (s) => s.name == sizeName,
      orElse: () => KitTileSize.s2x1,
    );

    return KitModSpec(
      id: id,
      name: title,
      description: subtitle.isNotEmpty
          ? subtitle
          : 'Migrated from legacy Control Centre tile ($rawId)',
      icon: icon.isEmpty ? 'terminal' : icon,
      category: 'Custom',
      hosts: const <KitModHost>{KitModHost.controlCenter},
      tileSize: tileSize,
      initialState: <String, Object?>{'active': false},
      dataSources: <KitModDataSource>[
        if (statusCmd.isNotEmpty)
          KitModDataSource(
            id: 'status',
            kind: KitModDataSourceKind.shell,
            command: statusCmd,
            intervalSeconds: 10,
            format: 'plain',
          ),
      ],
      root: KitModNode(
        id: 'root',
        kind: KitModNodeKind.card,
        bgRole: 'surface',
        padding: 10,
        radius: 16,
        onTap: cmd.isNotEmpty
            ? KitModAction(kind: KitModActionKind.shellCommand, target: cmd)
            : isToggle
            ? const KitModAction(
                kind: KitModActionKind.toggleState,
                key: 'active',
              )
            : null,
        children: <KitModNode>[
          KitModNode(
            id: 'row',
            kind: KitModNodeKind.row,
            gap: 8,
            children: <KitModNode>[
              KitModNode(
                id: 'ic',
                kind: KitModNodeKind.icon,
                icon: icon.isEmpty ? 'terminal' : icon,
                fontSize: 16,
                colorRole: 'accent',
              ),
              KitModNode(
                id: 'col',
                kind: KitModNodeKind.column,
                gap: 2,
                children: <KitModNode>[
                  KitModNode(
                    id: 'title',
                    kind: KitModNodeKind.text,
                    text: title,
                    fontSize: 13,
                    fontWeight: 'semibold',
                  ),
                  if (subtitle.isNotEmpty || statusCmd.isNotEmpty)
                    KitModNode(
                      id: 'sub',
                      kind: KitModNodeKind.text,
                      text: statusCmd.isNotEmpty
                          ? '{{status.text | default:$subtitle}}'
                          : subtitle,
                      fontSize: 11,
                      colorRole: 'secondary',
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Converts a legacy V1 `customWidgets` map into a Widget-hosted [KitModSpec].
  static KitModSpec? fromWidgetJson(Object? raw) {
    if (raw is! Map) return null;
    final rawId = _str(raw, 'id');
    final title = _str(raw, 'title');
    if (rawId.isEmpty || title.isEmpty) return null;
    final id = _v2Id(rawId, 'widget');
    final subtitle = _str(raw, 'subtitle');
    final icon = _str(raw, 'iconName', 'sparkles');
    final cmd = _str(raw, 'command');
    final noteText = _str(raw, 'noteText');
    final kind = _str(raw, 'kind', 'command');
    final format = _str(raw, 'format', 'text');
    final unit = _str(raw, 'unit');
    final refresh = _int(raw, 'refreshSeconds', 30).clamp(2, 3600);
    final sizeName = _str(raw, 'defaultSize', 'medium');
    final widgetSize = KitWidgetSize.values.firstWhere(
      (s) => s.name == sizeName,
      orElse: () => KitWidgetSize.medium,
    );

    final bodyNode = switch (format) {
      'ring' => const KitModNode(
        id: 'body',
        kind: KitModNodeKind.ring,
        valueExpr: '{{src.percentage | default:0}}',
        colorRole: 'accent',
      ),
      'bar' => const KitModNode(
        id: 'body',
        kind: KitModNodeKind.bar,
        valueExpr: '{{src.percentage | default:0}}',
        colorRole: 'accent',
      ),
      _ => KitModNode(
        id: 'body',
        kind: KitModNodeKind.text,
        text: kind == 'note'
            ? (noteText.isNotEmpty ? noteText : subtitle)
            : cmd.isNotEmpty
            ? '{{src.text | default:$subtitle}}$unit'
            : subtitle,
        fontSize: 13,
      ),
    };

    return KitModSpec(
      id: id,
      name: title,
      description: subtitle.isNotEmpty
          ? subtitle
          : 'Migrated from legacy custom widget ($rawId)',
      icon: icon.isEmpty ? 'sparkles' : icon,
      category: 'Custom',
      hosts: const <KitModHost>{KitModHost.widget},
      widgetSize: widgetSize,
      dataSources: <KitModDataSource>[
        if (cmd.isNotEmpty && kind == 'command')
          KitModDataSource(
            id: 'src',
            kind: KitModDataSourceKind.shell,
            command: cmd,
            intervalSeconds: refresh,
            format: format == 'ring' || format == 'bar'
                ? 'waybarJson'
                : 'plain',
          ),
      ],
      root: KitModNode(
        id: 'root',
        kind: KitModNodeKind.card,
        bgRole: 'surface',
        padding: 12,
        radius: 18,
        gap: 8,
        onTap: kind == 'shortcut' && cmd.isNotEmpty
            ? KitModAction(kind: KitModActionKind.shellCommand, target: cmd)
            : null,
        children: <KitModNode>[
          KitModNode(
            id: 'hdr',
            kind: KitModNodeKind.row,
            gap: 6,
            children: <KitModNode>[
              KitModNode(
                id: 'ic',
                kind: KitModNodeKind.icon,
                icon: icon.isEmpty ? 'sparkles' : icon,
                fontSize: 15,
                colorRole: 'accent',
              ),
              KitModNode(
                id: 'title',
                kind: KitModNodeKind.text,
                text: title,
                fontSize: 13,
                fontWeight: 'semibold',
              ),
            ],
          ),
          bodyNode,
        ],
      ),
    );
  }

  /// Converts a legacy V1 `quickActionsCustom` map into a Widget/CC shortcut
  /// [KitModSpec].
  static KitModSpec? fromQuickActionJson(Object? raw) {
    if (raw is! Map) return null;
    final rawId = _str(raw, 'id');
    final label = _str(raw, 'label');
    final cmd = _str(raw, 'command');
    if (rawId.isEmpty || label.isEmpty || cmd.isEmpty) return null;
    final id = _v2Id(rawId, 'action');
    final icon = _str(raw, 'iconName', 'bolt');
    return KitModSpec(
      id: id,
      name: label,
      description: 'Migrated from legacy quick action ($rawId)',
      icon: icon.isEmpty ? 'bolt' : icon,
      category: 'Custom',
      hosts: const <KitModHost>{KitModHost.controlCenter, KitModHost.widget},
      tileSize: KitTileSize.s1x1,
      widgetSize: KitWidgetSize.small,
      root: KitModNode(
        id: 'root',
        kind: KitModNodeKind.card,
        bgRole: 'surface',
        padding: 10,
        radius: 16,
        onTap: KitModAction(kind: KitModActionKind.shellCommand, target: cmd),
        children: <KitModNode>[
          KitModNode(
            id: 'row',
            kind: KitModNodeKind.row,
            gap: 8,
            children: <KitModNode>[
              KitModNode(
                id: 'ic',
                kind: KitModNodeKind.icon,
                icon: icon.isEmpty ? 'bolt' : icon,
                fontSize: 16,
                colorRole: 'accent',
              ),
              KitModNode(
                id: 'lbl',
                kind: KitModNodeKind.text,
                text: label,
                fontSize: 13,
                fontWeight: 'semibold',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
