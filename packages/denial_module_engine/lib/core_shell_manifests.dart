/// Pure-data declarative [ShellManifest] definitions for Stage 2 proof shells
/// (`dms`, `noctalia`, `caelestia`).
///
/// Each manifest declares its own screen corners, free-anchored multi-column
/// panel or edge-attached drawer surface, and drill-in subpages purely as
/// serializable data without touching `control_center.dart` or
/// `PresetPanelPacks`.
library;

import 'mod_schema.dart';
import 'shell_surface_manifest.dart';

bool _coreManifestsRegistered = false;

/// Registers the built-in Stage 2 declarative [ShellManifest] records into
/// [shellManifestRegistry]. Safe to call multiple times.
void registerCoreShellManifests() {
  if (_coreManifestsRegistered) return;
  _coreManifestsRegistered = true;
  shellManifestRegistry
    ..registerBuiltin(dmsShellManifest)
    ..registerBuiltin(noctaliaShellManifest)
    ..registerBuiltin(caelestiaShellManifest);
}

Map<String, ShellPanelSubpageSpec> _standardSubpages(String prefix) =>
    <String, ShellPanelSubpageSpec>{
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
      'audio': ShellPanelSubpageSpec(
        id: 'audio',
        title: 'Sound',
        zhTitle: '声音输出',
        root: KitModNode(
          id: '${prefix}_sub_audio',
          kind: KitModNodeKind.atom,
          atomId: 'audio.subpage',
        ),
      ),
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
      'power': ShellPanelSubpageSpec(
        id: 'power',
        title: 'Power Mode',
        zhTitle: '电源模式',
        root: KitModNode(
          id: '${prefix}_sub_power',
          kind: KitModNodeKind.atom,
          atomId: 'power.subpage',
        ),
      ),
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
    };

/// DMS (DankMaterialShell) declarative manifest: top-center wide 3-column
/// Bento dashboard (`780px`) with single header, zero duplicate footer, and
/// live Wallpaper HCT M3 theming.
final ShellManifest dmsShellManifest = ShellManifest(
  id: 'dms',
  screenCorners: const ShellScreenCornersSpec(enabled: false),
  surfaces: <ShellSurfaceSpec>[
    ShellSurfaceSpec(
      id: 'dms.dankdash',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.panel,
      anchor: ShellSurfaceAnchor.topCenter,
      edgeAttachment: ShellEdgeAttachment.none,
      material: ShellSurfaceMaterial.blur,
      width: 780,
      maxHeight: 620,
      insets: const ShellSurfaceInsets(top: 8, left: 16, right: 16, bottom: 16),
      cornerRadius: 20,
      padding: 14,
      subpages: _standardSubpages('dms'),
      root: const KitModNode(
        id: 'dms_root',
        kind: KitModNodeKind.column,
        gap: 10,
        align: 'stretch',
        children: <KitModNode>[
          KitModNode(
            id: 'dms_header',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
            atomOptions: <String, Object?>{'showBattery': true},
          ),
          KitModNode(
            id: 'dms_tabs',
            kind: KitModNodeKind.tabs,
            valueExpr: 'state.dms_tab',
            children: <KitModNode>[
              KitModNode(
                id: 'dms_tab_overview',
                kind: KitModNodeKind.row,
                text: '概览',
                gap: 10,
                align: 'start',
                children: <KitModNode>[
                  // Left Bento column: big clock + weather + vitals
                  KitModNode(
                    id: 'dms_col_left',
                    kind: KitModNodeKind.column,
                    flex: 3,
                    gap: 10,
                    align: 'stretch',
                    children: <KitModNode>[
                      KitModNode(
                        id: 'dms_clock_card',
                        kind: KitModNodeKind.card,
                        bgRole: 'surface',
                        radius: 16,
                        padding: 12,
                        align: 'stretch',
                        children: <KitModNode>[
                          KitModNode(
                            id: 'dms_clock',
                            kind: KitModNodeKind.atom,
                            atomId: 'clock.digital',
                          ),
                        ],
                      ),
                      const KitModNode(
                        id: 'dms_weather',
                        kind: KitModNodeKind.atom,
                        atomId: 'weather.summary',
                      ),
                      const KitModNode(
                        id: 'dms_vitals',
                        kind: KitModNodeKind.atom,
                        atomId: 'vitals.strip',
                      ),
                    ],
                  ),
                  // Center Bento column: quick toggles + sliders + calendar
                  KitModNode(
                    id: 'dms_col_center',
                    kind: KitModNodeKind.column,
                    flex: 4,
                    gap: 10,
                    align: 'stretch',
                    children: <KitModNode>[
                      KitModNode(
                        id: 'dms_toggles',
                        kind: KitModNodeKind.grid,
                        columns: 2,
                        gap: 8,
                        children: <KitModNode>[
                          KitModNode(
                            id: 'dms_wifi',
                            kind: KitModNodeKind.atom,
                            atomId: 'wifi.toggle',
                            atomOptions: <String, Object?>{'style': 'pill'},
                          ),
                          KitModNode(
                            id: 'dms_bt',
                            kind: KitModNodeKind.atom,
                            atomId: 'bluetooth.toggle',
                            atomOptions: <String, Object?>{'style': 'pill'},
                          ),
                          KitModNode(
                            id: 'dms_focus',
                            kind: KitModNodeKind.atom,
                            atomId: 'focus.toggle',
                            atomOptions: <String, Object?>{'style': 'pill'},
                          ),
                          KitModNode(
                            id: 'dms_night',
                            kind: KitModNodeKind.atom,
                            atomId: 'nightlight.toggle',
                            atomOptions: <String, Object?>{'style': 'pill'},
                          ),
                        ],
                      ),
                      KitModNode(
                        id: 'dms_sliders_card',
                        kind: KitModNodeKind.card,
                        bgRole: 'surface',
                        radius: 16,
                        padding: 10,
                        gap: 8,
                        align: 'stretch',
                        children: <KitModNode>[
                          KitModNode(
                            id: 'dms_vol',
                            kind: KitModNodeKind.atom,
                            atomId: 'audio.slider',
                          ),
                          KitModNode(
                            id: 'dms_bright',
                            kind: KitModNodeKind.atom,
                            atomId: 'display.slider',
                          ),
                        ],
                      ),
                      KitModNode(
                        id: 'dms_calendar_card',
                        kind: KitModNodeKind.card,
                        bgRole: 'surface',
                        radius: 16,
                        padding: 10,
                        align: 'stretch',
                        children: <KitModNode>[
                          KitModNode(
                            id: 'dms_calendar',
                            kind: KitModNodeKind.atom,
                            atomId: 'calendar.month',
                          ),
                        ],
                      ),
                    ],
                  ),
                  // Right Bento column: media + audio spectrum + power controls
                  KitModNode(
                    id: 'dms_col_right',
                    kind: KitModNodeKind.column,
                    flex: 3,
                    gap: 10,
                    align: 'stretch',
                    children: <KitModNode>[
                      KitModNode(
                        id: 'dms_media_card',
                        kind: KitModNodeKind.card,
                        bgRole: 'surface',
                        radius: 16,
                        padding: 10,
                        gap: 8,
                        align: 'stretch',
                        children: <KitModNode>[
                          KitModNode(
                            id: 'dms_media',
                            kind: KitModNodeKind.atom,
                            atomId: 'media.player',
                          ),
                          KitModNode(
                            id: 'dms_spectrum',
                            kind: KitModNodeKind.atom,
                            atomId: 'audio.spectrum',
                          ),
                        ],
                      ),
                      KitModNode(
                        id: 'dms_powermode',
                        kind: KitModNodeKind.atom,
                        atomId: 'powermode.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'dms_caffeine',
                        kind: KitModNodeKind.atom,
                        atomId: 'caffeine.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                    ],
                  ),
                ],
              ),
              KitModNode(
                id: 'dms_tab_monitor',
                kind: KitModNodeKind.column,
                text: '系统监测',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'dms_vitals_full',
                    kind: KitModNodeKind.atom,
                    atomId: 'vitals.monitor',
                  ),
                ],
              ),
              KitModNode(
                id: 'dms_tab_clipboard',
                kind: KitModNodeKind.column,
                text: '剪贴板',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'dms_clip_feed',
                    kind: KitModNodeKind.atom,
                    atomId: 'clipboard.feed',
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ),
  ],
);

/// Noctalia declarative manifest: 4-corner `ScreenCorners` inner-rounded bezel
/// + trailing full-height edge-attached drawer (`396px`) with single header
/// and live Wallpaper HCT M3 palette.
final ShellManifest noctaliaShellManifest = ShellManifest(
  id: 'noctalia',
  screenCorners: const ShellScreenCornersSpec(
    enabled: true,
    radius: 18,
    colorArgb: 0xff000000,
    opacity: 1.0,
  ),
  surfaces: <ShellSurfaceSpec>[
    ShellSurfaceSpec(
      id: 'noctalia.drawer',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.drawer,
      anchor: ShellSurfaceAnchor.rightFullHeight,
      edgeAttachment: ShellEdgeAttachment.rightEdge,
      material: ShellSurfaceMaterial.solid,
      width: 396,
      insets: const ShellSurfaceInsets(top: 0, right: 0, bottom: 0, left: 16),
      cornerRadius: 18,
      padding: 16,
      subpages: _standardSubpages('noctalia'),
      root: const KitModNode(
        id: 'noctalia_root',
        kind: KitModNodeKind.column,
        gap: 12,
        align: 'stretch',
        children: <KitModNode>[
          KitModNode(
            id: 'noctalia_header',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
            atomOptions: <String, Object?>{'showBattery': true},
          ),
          KitModNode(
            id: 'noctalia_tabs',
            kind: KitModNodeKind.tabs,
            valueExpr: 'state.noctalia_tab',
            children: <KitModNode>[
              KitModNode(
                id: 'noctalia_tab_control',
                kind: KitModNodeKind.column,
                text: '控制',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'noctalia_toggles',
                    kind: KitModNodeKind.grid,
                    columns: 2,
                    gap: 8,
                    children: <KitModNode>[
                      KitModNode(
                        id: 'noctalia_wifi',
                        kind: KitModNodeKind.atom,
                        atomId: 'wifi.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'noctalia_bt',
                        kind: KitModNodeKind.atom,
                        atomId: 'bluetooth.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'noctalia_focus',
                        kind: KitModNodeKind.atom,
                        atomId: 'focus.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'noctalia_night',
                        kind: KitModNodeKind.atom,
                        atomId: 'nightlight.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'noctalia_caffeine',
                        kind: KitModNodeKind.atom,
                        atomId: 'caffeine.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'noctalia_power',
                        kind: KitModNodeKind.atom,
                        atomId: 'powermode.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                    ],
                  ),
                  KitModNode(
                    id: 'noctalia_sliders',
                    kind: KitModNodeKind.card,
                    bgRole: 'surface',
                    radius: 14,
                    padding: 10,
                    gap: 8,
                    align: 'stretch',
                    children: <KitModNode>[
                      KitModNode(
                        id: 'noctalia_vol',
                        kind: KitModNodeKind.atom,
                        atomId: 'audio.slider',
                      ),
                      KitModNode(
                        id: 'noctalia_bright',
                        kind: KitModNodeKind.atom,
                        atomId: 'display.slider',
                      ),
                    ],
                  ),
                  const KitModNode(
                    id: 'noctalia_weather',
                    kind: KitModNodeKind.atom,
                    atomId: 'weather.summary',
                  ),
                  KitModNode(
                    id: 'noctalia_calendar_card',
                    kind: KitModNodeKind.card,
                    bgRole: 'surface',
                    radius: 14,
                    padding: 10,
                    align: 'stretch',
                    children: <KitModNode>[
                      KitModNode(
                        id: 'noctalia_calendar',
                        kind: KitModNodeKind.atom,
                        atomId: 'calendar.month',
                      ),
                    ],
                  ),
                ],
              ),
              KitModNode(
                id: 'noctalia_tab_media',
                kind: KitModNodeKind.column,
                text: '媒体',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'noctalia_media',
                    kind: KitModNodeKind.atom,
                    atomId: 'media.player',
                  ),
                  KitModNode(
                    id: 'noctalia_spectrum',
                    kind: KitModNodeKind.atom,
                    atomId: 'audio.spectrum',
                  ),
                ],
              ),
              KitModNode(
                id: 'noctalia_tab_system',
                kind: KitModNodeKind.column,
                text: '系统',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'noctalia_vitals',
                    kind: KitModNodeKind.atom,
                    atomId: 'vitals.monitor',
                  ),
                  KitModNode(
                    id: 'noctalia_notifs',
                    kind: KitModNodeKind.atom,
                    atomId: 'notifications.feed',
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ),
  ],
);

/// Caelestia declarative manifest: 4-corner `ScreenCorners` inner-rounded bezel
/// + leading full-height edge-attached drawer (`404px`) beside the left rail,
/// zero duplicate footer, live Wallpaper HCT M3 palette.
final ShellManifest caelestiaShellManifest = ShellManifest(
  id: 'caelestia',
  screenCorners: const ShellScreenCornersSpec(
    enabled: true,
    radius: 20,
    colorArgb: 0xff000000,
    opacity: 1.0,
  ),
  surfaces: <ShellSurfaceSpec>[
    ShellSurfaceSpec(
      id: 'caelestia.drawer',
      slot: 'primaryPanel',
      role: ShellSurfaceRole.drawer,
      anchor: ShellSurfaceAnchor.leftFullHeight,
      edgeAttachment: ShellEdgeAttachment.leftEdge,
      material: ShellSurfaceMaterial.solid,
      width: 404,
      insets: const ShellSurfaceInsets(top: 0, right: 16, bottom: 0, left: 0),
      cornerRadius: 20,
      padding: 16,
      subpages: _standardSubpages('caelestia'),
      root: const KitModNode(
        id: 'caelestia_root',
        kind: KitModNodeKind.column,
        gap: 12,
        align: 'stretch',
        children: <KitModNode>[
          KitModNode(
            id: 'caelestia_header',
            kind: KitModNodeKind.atom,
            atomId: 'system.header',
            atomOptions: <String, Object?>{'showBattery': true},
          ),
          KitModNode(
            id: 'caelestia_tabs',
            kind: KitModNodeKind.tabs,
            valueExpr: 'state.caelestia_tab',
            children: <KitModNode>[
              KitModNode(
                id: 'caelestia_tab_dash',
                kind: KitModNodeKind.column,
                text: '仪表盘',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'caelestia_toggles',
                    kind: KitModNodeKind.grid,
                    columns: 2,
                    gap: 8,
                    children: <KitModNode>[
                      KitModNode(
                        id: 'caelestia_wifi',
                        kind: KitModNodeKind.atom,
                        atomId: 'wifi.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'caelestia_bt',
                        kind: KitModNodeKind.atom,
                        atomId: 'bluetooth.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'caelestia_focus',
                        kind: KitModNodeKind.atom,
                        atomId: 'focus.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'caelestia_night',
                        kind: KitModNodeKind.atom,
                        atomId: 'nightlight.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'caelestia_caffeine',
                        kind: KitModNodeKind.atom,
                        atomId: 'caffeine.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                      KitModNode(
                        id: 'caelestia_power',
                        kind: KitModNodeKind.atom,
                        atomId: 'powermode.toggle',
                        atomOptions: <String, Object?>{'style': 'pill'},
                      ),
                    ],
                  ),
                  KitModNode(
                    id: 'caelestia_sliders',
                    kind: KitModNodeKind.card,
                    bgRole: 'surface',
                    radius: 16,
                    padding: 10,
                    gap: 8,
                    align: 'stretch',
                    children: <KitModNode>[
                      KitModNode(
                        id: 'caelestia_vol',
                        kind: KitModNodeKind.atom,
                        atomId: 'audio.slider',
                      ),
                      KitModNode(
                        id: 'caelestia_bright',
                        kind: KitModNodeKind.atom,
                        atomId: 'display.slider',
                      ),
                    ],
                  ),
                  const KitModNode(
                    id: 'caelestia_vitals',
                    kind: KitModNodeKind.atom,
                    atomId: 'vitals.strip',
                  ),
                  KitModNode(
                    id: 'caelestia_calendar_card',
                    kind: KitModNodeKind.card,
                    bgRole: 'surface',
                    radius: 16,
                    padding: 10,
                    align: 'stretch',
                    children: <KitModNode>[
                      KitModNode(
                        id: 'caelestia_calendar',
                        kind: KitModNodeKind.atom,
                        atomId: 'calendar.month',
                      ),
                    ],
                  ),
                ],
              ),
              KitModNode(
                id: 'caelestia_tab_media',
                kind: KitModNodeKind.column,
                text: '媒体',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'caelestia_media',
                    kind: KitModNodeKind.atom,
                    atomId: 'media.player',
                  ),
                  KitModNode(
                    id: 'caelestia_spectrum',
                    kind: KitModNodeKind.atom,
                    atomId: 'audio.spectrum',
                  ),
                  KitModNode(
                    id: 'caelestia_weather',
                    kind: KitModNodeKind.atom,
                    atomId: 'weather.summary',
                  ),
                ],
              ),
              KitModNode(
                id: 'caelestia_tab_sys',
                kind: KitModNodeKind.column,
                text: '系统',
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'caelestia_vitals_full',
                    kind: KitModNodeKind.atom,
                    atomId: 'vitals.monitor',
                  ),
                  KitModNode(
                    id: 'caelestia_clip',
                    kind: KitModNodeKind.atom,
                    atomId: 'clipboard.feed',
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ),
  ],
);
