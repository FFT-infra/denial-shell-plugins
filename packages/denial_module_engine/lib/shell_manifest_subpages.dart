/// Shared pure-Dart builder for the 13 canonical Control Centre drill-in
/// subpages and reusable notification-panel surface presets across all 15
/// [ShellManifest] records.
library;

import 'mod_schema.dart';
import 'shell_surface_manifest.dart';

/// Builds all 13 de-closured drill-in subpages (`wifi`, `bluetooth`, `sound` /
/// `audio`, `display`, `battery`, `powermode` / `power`, `media`, `caffeine`,
/// `timer`, `clipboard`, `input` / `touchpad`, `shortcuts`, `vitals`) for a
/// panel surface.
Map<String, ShellPanelSubpageSpec> standardShellSubpages(String prefix) {
  final soundSpec = ShellPanelSubpageSpec(
    id: 'sound',
    title: 'Sound',
    zhTitle: '声音输出',
    root: KitModNode(
      id: '${prefix}_sub_audio',
      kind: KitModNodeKind.atom,
      atomId: 'audio.subpage',
    ),
  );
  final powerSpec = ShellPanelSubpageSpec(
    id: 'powermode',
    title: 'Power Mode',
    zhTitle: '电源模式',
    root: KitModNode(
      id: '${prefix}_sub_power',
      kind: KitModNodeKind.atom,
      atomId: 'power.subpage',
    ),
  );
  final inputSpec = ShellPanelSubpageSpec(
    id: 'input',
    title: 'Touchpad',
    zhTitle: '触控板',
    root: KitModNode(
      id: '${prefix}_sub_input',
      kind: KitModNodeKind.atom,
      atomId: 'input.touchpad',
    ),
  );
  return <String, ShellPanelSubpageSpec>{
    'wifi': ShellPanelSubpageSpec(
      id: 'wifi',
      title: 'Wi-Fi',
      zhTitle: '无线网络',
      root: KitModNode(
        id: '${prefix}_sub_wifi',
        kind: KitModNodeKind.atom,
        atomId: 'wifi.subpage',
      ),
    ),
    'bluetooth': ShellPanelSubpageSpec(
      id: 'bluetooth',
      title: 'Bluetooth',
      zhTitle: '蓝牙设备',
      root: KitModNode(
        id: '${prefix}_sub_bt',
        kind: KitModNodeKind.atom,
        atomId: 'bluetooth.subpage',
      ),
    ),
    'sound': soundSpec,
    'audio': soundSpec,
    'display': ShellPanelSubpageSpec(
      id: 'display',
      title: 'Display',
      zhTitle: '显示器',
      root: KitModNode(
        id: '${prefix}_sub_display',
        kind: KitModNodeKind.atom,
        atomId: 'display.subpage',
      ),
    ),
    'battery': ShellPanelSubpageSpec(
      id: 'battery',
      title: 'Battery',
      zhTitle: '电池信息',
      root: KitModNode(
        id: '${prefix}_sub_battery',
        kind: KitModNodeKind.atom,
        atomId: 'battery.subpage',
      ),
    ),
    'powermode': powerSpec,
    'power': powerSpec,
    'media': ShellPanelSubpageSpec(
      id: 'media',
      title: 'Media',
      zhTitle: '正在播放',
      root: KitModNode(
        id: '${prefix}_sub_media',
        kind: KitModNodeKind.atom,
        atomId: 'media.subpage',
      ),
    ),
    'caffeine': ShellPanelSubpageSpec(
      id: 'caffeine',
      title: 'Caffeine',
      zhTitle: '防休眠',
      root: KitModNode(
        id: '${prefix}_sub_caffeine',
        kind: KitModNodeKind.atom,
        atomId: 'caffeine.panel',
      ),
    ),
    'focus': ShellPanelSubpageSpec(
      id: 'focus',
      title: 'Focus',
      zhTitle: '专注模式',
      root: KitModNode(
        id: '${prefix}_sub_focus',
        kind: KitModNodeKind.atom,
        atomId: 'focus.panel',
      ),
    ),
    'timer': ShellPanelSubpageSpec(
      id: 'timer',
      title: 'Timer',
      zhTitle: '倒计时',
      root: KitModNode(
        id: '${prefix}_sub_timer',
        kind: KitModNodeKind.atom,
        atomId: 'timer.panel',
      ),
    ),
    'clipboard': ShellPanelSubpageSpec(
      id: 'clipboard',
      title: 'Clipboard',
      zhTitle: '剪贴板历史',
      root: KitModNode(
        id: '${prefix}_sub_clipboard',
        kind: KitModNodeKind.atom,
        atomId: 'clipboard.feed',
      ),
    ),
    'input': inputSpec,
    'touchpad': inputSpec,
    'shortcuts': ShellPanelSubpageSpec(
      id: 'shortcuts',
      title: 'Shortcuts',
      zhTitle: '快捷键速查',
      root: KitModNode(
        id: '${prefix}_sub_shortcuts',
        kind: KitModNodeKind.atom,
        atomId: 'shortcuts.list',
      ),
    ),
    'vitals': ShellPanelSubpageSpec(
      id: 'vitals',
      title: 'System Vitals',
      zhTitle: '系统详情监测',
      root: KitModNode(
        id: '${prefix}_sub_vitals',
        kind: KitModNodeKind.atom,
        atomId: 'vitals.monitor',
      ),
    ),
  };
}

/// Reusable compact notification-center surface for framed desktop/tiling
/// manifests that pair a live `notifications.stack` with a `calendar.month`.
ShellSurfaceSpec buildFramedNotificationSurface({
  required String id,
  required String prefix,
  ShellSurfaceAnchor anchor = ShellSurfaceAnchor.topTrailing,
  double width = 380,
  double maxHeight = 640,
  double cornerRadius = 18,
  ShellSurfaceMaterial material = ShellSurfaceMaterial.solid,
  bool dualPane = false,
  bool includeWeather = false,
  bool includeMedia = false,
}) {
  final root = dualPane
      ? KitModNode(
          id: '${prefix}_nc_row',
          kind: KitModNodeKind.row,
          gap: 12,
          align: 'start',
          children: <KitModNode>[
            KitModNode(
              id: '${prefix}_nc_left',
              kind: KitModNodeKind.column,
              flex: 5,
              gap: 10,
              align: 'stretch',
              children: <KitModNode>[
                KitModNode(
                  id: '${prefix}_nc_stack',
                  kind: KitModNodeKind.atom,
                  atomId: 'notifications.stack',
                  atomOptions: const <String, Object?>{
                    'showHeader': true,
                    'groupByApp': true,
                    'framed': true,
                  },
                ),
                if (includeMedia)
                  KitModNode(
                    id: '${prefix}_nc_media',
                    kind: KitModNodeKind.atom,
                    atomId: 'media.player',
                  ),
              ],
            ),
            KitModNode(
              id: '${prefix}_nc_right',
              kind: KitModNodeKind.column,
              flex: 4,
              gap: 10,
              align: 'stretch',
              children: <KitModNode>[
                KitModNode(
                  id: '${prefix}_nc_cal',
                  kind: KitModNodeKind.atom,
                  atomId: 'calendar.month',
                ),
                if (includeWeather)
                  KitModNode(
                    id: '${prefix}_nc_wx',
                    kind: KitModNodeKind.atom,
                    atomId: 'weather.summary',
                  ),
              ],
            ),
          ],
        )
      : KitModNode(
          id: '${prefix}_nc_col',
          kind: KitModNodeKind.column,
          gap: 10,
          align: 'stretch',
          children: <KitModNode>[
            KitModNode(
              id: '${prefix}_nc_stack',
              kind: KitModNodeKind.atom,
              atomId: 'notifications.stack',
              atomOptions: const <String, Object?>{
                'showHeader': true,
                'groupByApp': true,
                'framed': true,
              },
            ),
            KitModNode(
              id: '${prefix}_nc_cal',
              kind: KitModNodeKind.atom,
              atomId: 'calendar.month',
            ),
            if (includeWeather)
              KitModNode(
                id: '${prefix}_nc_wx',
                kind: KitModNodeKind.atom,
                atomId: 'weather.summary',
              ),
          ],
        );

  return ShellSurfaceSpec(
    id: id,
    slot: 'notificationPanel',
    role: ShellSurfaceRole.panel,
    layer: ShellSurfaceLayerSpec.overlay,
    outputs: const ShellOutputSelector(scope: ShellOutputScope.active),
    placement: ShellSurfacePlacementSpec.anchor(
      anchor: anchor,
      width: width,
      maxHeight: maxHeight,
      insets: const ShellSurfaceInsets(top: 8, right: 12, bottom: 14, left: 12),
    ),
    lifecycle: const ShellSurfaceLifecycleSpec(dismissOnOutsideTap: true),
    chrome: ShellSurfaceChromeSpec(
      material: material,
      cornerRadius: cornerRadius,
      padding: 14,
      motion: 'springPop',
    ),
    root: root,
  );
}

/// Shared builder for preset Control Center editable `tileGrid` sections.
KitModNode editableCcTileGridNode({
  required String id,
  required String tileSkin,
  required String layoutScope,
  required List<String> defaultControls,
  required List<String> defaultTileSizes,
  int columns = 4,
  double gap = 8,
  double cellHeight = 58.0,
  bool paginated = true,
  int? maxItemsPerPage,
  double? maxGridHeight,
  bool showEntrance = false,
}) => KitModNode(
  id: id,
  kind: KitModNodeKind.tileGrid,
  columns: columns,
  gap: gap,
  atomOptions: <String, Object?>{
    'binding': 'controls',
    'editable': true,
    'tileSkin': tileSkin,
    'layoutScope': layoutScope,
    'cellHeight': cellHeight,
    'showEntrance': showEntrance,
    'showEditFooter': true,
    if (paginated) 'paginated': true,
    if (maxItemsPerPage != null) 'maxItemsPerPage': maxItemsPerPage,
    if (maxGridHeight != null) 'maxGridHeight': maxGridHeight,
    'defaultControls': List<String>.unmodifiable(defaultControls),
    'defaultTileSizes': List<String>.unmodifiable(defaultTileSizes),
  },
);
