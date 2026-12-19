import 'package:denial_design/tile_pack.dart' show TileSize;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_design/kit_surface_outline_clipper.dart'
    show KitNativeShaderSurface;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/preset_popover_packs.dart';
import 'package:flutter/widgets.dart';

import 'bar_audio_spectrum.dart';
import 'launcher/launchpad_view.dart';
import 'launcher/omni_launcher_view.dart';
import 'panels/device_users_tile.dart';
import 'panels/fluent_shell_atoms_registry.dart';
import 'panels/media_atoms.dart';
import 'panels/omarchy_atoms.dart';
import 'panels/vitals_atoms.dart';
import 'shell_control_atoms.dart';
import 'shell_info_atoms.dart';
import 'shell_media_spectrum_atoms.dart';
import 'shell_popover_atoms.dart';
import 'shell_wallpaper_gallery_atom.dart';
import 'surface/shell_bar_atoms.dart';
import 'surface/shell_cc_tile_atom.dart';
import 'surface/shell_desktop_atoms.dart';
import 'surface/shell_tile_grid_bindings.dart';

bool _shellAtomsRegistered = false;

/// Registers the full library of skin-aware first-class system capability
/// atoms and declarative tile-grid bindings into [kitModAtoms] and
/// [kitModTileGridBindings].
///
/// Every atom adapts automatically to [KitStyle] and dispatches pure-JSON
/// [ShellActionEnvelope] actions, with zero Dart widget-builder closures.
void registerShellAtoms(ShellServices services) {
  if (_shellAtomsRegistered) return;
  _shellAtomsRegistered = true;
  registerShellPopoverAtoms(services);
  registerShellBarAtoms(services);
  registerShellTileGridBindings(services);
  registerFluentShellAtoms(services);
  kitModAtoms.registerAll(<KitModAtomSpec>[
    KitModAtomSpec(
      id: 'shader.native',
      label: 'Native Shader Surface',
      zhLabel: '原生着色器表面',
      icon: 'sparkles',
      description: 'Renders a compiled .frag shader registered via shellNativeExtensions',
      builder: (context, {required host, required options, required compact}) {
        final shaderId = options['shaderId']?.toString().trim() ?? '';
        final assetPath =
            shellNativeExtensions.shaderAssetFor(shaderId) ??
            options['assetPath']?.toString().trim() ??
            '';
        if (assetPath.isEmpty) return const SizedBox.shrink();
        return KitNativeShaderSurface(
          assetPath: assetPath,
          animated: options['animated'] == true,
        );
      },
    ),
    KitModAtomSpec(
      id: 'system.header',
      label: 'System Header',
      zhLabel: '系统顶栏头',
      icon: 'person',
      description: 'User, clock, battery badge, settings, and power actions',
      builder: (context, {required host, required options, required compact}) =>
          ShellSystemHeaderAtom(services: services, options: options),
    ),
    KitModAtomSpec(
      id: 'omarchy.header',
      label: 'Omarchy Header',
      zhLabel: 'Omarchy 顶栏头',
      icon: 'terminal',
      description: 'Sharp 0px monospace Omarchy PopupCard header with active theme badge',
      builder: (context, {required host, required options, required compact}) =>
          const OmarchyHeaderAtom(),
    ),
    KitModAtomSpec(
      id: 'omarchy.theme_strip',
      label: 'Omarchy Theme Switcher',
      zhLabel: 'Omarchy 配色快选',
      icon: 'paintbrush.fill',
      description: '1-click official Omarchy color palette switcher strip',
      builder: (context, {required host, required options, required compact}) =>
          const OmarchyThemeStripAtom(),
    ),
    KitModAtomSpec(
      id: 'wifi.toggle',
      label: 'Wi-Fi Toggle',
      zhLabel: 'Wi-Fi 开关',
      icon: 'wifi',
      description: 'Toggle wireless radio, show SSID, and open Wi-Fi subpage',
      builder: (context, {required host, required options, required compact}) =>
          ShellWifiToggleAtom(
            services: services,
            compact: compact,
            styleMode: options['style']?.toString() ?? 'auto',
          ),
    ),
    KitModAtomSpec(
      id: 'bluetooth.toggle',
      label: 'Bluetooth Toggle',
      zhLabel: '蓝牙开关',
      icon: 'bluetooth',
      description: 'Toggle Bluetooth radio and open Bluetooth devices subpage',
      builder: (context, {required host, required options, required compact}) =>
          ShellBluetoothToggleAtom(
            compact: compact,
            styleMode: options['style']?.toString() ?? 'auto',
          ),
    ),
    KitModAtomSpec(
      id: 'focus.toggle',
      label: 'Focus / DND',
      zhLabel: '专注模式开关',
      icon: 'moon.fill',
      description: 'Toggle Do Not Disturb notification silencing',
      builder: (context, {required host, required options, required compact}) =>
          ShellFocusToggleAtom(
            compact: compact,
            styleMode: options['style']?.toString() ?? 'auto',
          ),
    ),
    KitModAtomSpec(
      id: 'caffeine.toggle',
      label: 'Caffeine Switch',
      zhLabel: '防休眠开关',
      icon: 'flame.fill',
      description:
          'Toggle display sleep inhibition lock and open duration page',
      builder: (context, {required host, required options, required compact}) =>
          ShellCaffeineToggleAtom(
            compact: compact,
            styleMode: options['style']?.toString() ?? 'auto',
          ),
    ),
    KitModAtomSpec(
      id: 'nightlight.toggle',
      label: 'Night Light',
      zhLabel: '护眼夜览',
      icon: 'sun.max.fill',
      description: 'Toggle compositor warm night-light color LUT',
      builder: (context, {required host, required options, required compact}) =>
          ShellNightLightToggleAtom(
            compact: compact,
            styleMode: options['style']?.toString() ?? 'auto',
          ),
    ),
    KitModAtomSpec(
      id: 'powermode.toggle',
      label: 'Power Mode',
      zhLabel: '电源模式',
      icon: 'bolt.fill',
      description: 'Cycle power profile and open thermal/GPU power subpage',
      builder: (context, {required host, required options, required compact}) =>
          ShellPowerModeToggleAtom(
            compact: compact,
            styleMode: options['style']?.toString() ?? 'auto',
          ),
    ),
    KitModAtomSpec(
      id: 'audio.slider',
      label: 'Volume Slider',
      zhLabel: '音量滑块',
      icon: 'speaker.wave.3.fill',
      description: 'Live system output volume slider with mute & device page',
      builder: (context, {required host, required options, required compact}) =>
          ShellAudioSliderAtom(services: services, compact: compact),
    ),
    KitModAtomSpec(
      id: 'display.slider',
      label: 'Brightness Slider',
      zhLabel: '亮度滑块',
      icon: 'sun.max.fill',
      description: 'Main display backlight brightness slider & display page',
      builder: (context, {required host, required options, required compact}) =>
          ShellDisplaySliderAtom(compact: compact),
    ),
    KitModAtomSpec(
      id: 'media.player',
      label: 'Media Player',
      zhLabel: '媒体播放器',
      icon: 'play.fill',
      description: 'Now-playing track metadata and transport controls',
      builder: (context, {required host, required options, required compact}) =>
          ShellMediaPlayerAtom(services: services, compact: compact),
    ),
    KitModAtomSpec(
      id: 'audio.spectrum',
      label: 'Audio Spectrum',
      zhLabel: '实时音频频谱',
      icon: 'speaker.wave.3',
      description: 'Zero-idle real-time PipeWire audio frequency visualizer',
      builder: (context, {required host, required options, required compact}) =>
          BarAudioSpectrumPill(
            services: services,
            ink: context.shellTheme.colors.textPrimary,
            bandCount:
                (options['bands'] as num?)?.round() ?? (compact ? 10 : 14),
            width:
                (options['width'] as num?)?.toDouble() ?? (compact ? 52 : 96),
            style: options['style'] as String? ?? 'bars',
            hideWhenIdle: options['hideWhenIdle'] is bool
                ? options['hideWhenIdle'] as bool
                : false,
            captureAllAudio: options['captureAllAudio'] is bool
                ? options['captureAllAudio'] as bool
                : false,
            useAccent: options['useAccent'] is bool
                ? options['useAccent'] as bool
                : true,
          ),
    ),
    KitModAtomSpec(
      id: 'vitals.strip',
      label: 'System Vitals',
      zhLabel: '系统性能监测',
      icon: 'cpu',
      description: 'Live CPU, memory, thermal, and root disk metrics',
      builder: (context, {required host, required options, required compact}) =>
          ShellVitalsStripAtom(
            compact: compact,
            detailed: options['detailed'] == true,
            services: services,
          ),
    ),
    KitModAtomSpec(
      id: 'vitals.graph',
      label: 'Vitals Line Graph',
      zhLabel: '性能折线图',
      icon: 'cpu',
      description:
          'Smooth CPU line graph with GPU and RAM readouts and package temperature',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'showTemp',
          label: 'Show Temperature',
          zhLabel: '显示温度',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'height',
          label: 'Graph Height',
          zhLabel: '图表高度',
          type: KitModAtomOptionType.number,
          defaultValue: 64,
        ),
      ],
      builder: (context, {required host, required options, required compact}) =>
          ShellVitalsGraphAtom(
            services: services,
            compact: compact,
            showTemp: options['showTemp'] != false,
            height: ((options['height'] as num?) ?? 64).toDouble().clamp(
              40,
              160,
            ),
          ),
    ),
    KitModAtomSpec(
      id: 'vitals.bars',
      label: 'Vitals Bar Group',
      zhLabel: '竖向遥测柱',
      icon: 'cpu',
      description: 'Vertical CPU, RAM, temperature and disk telemetry bars',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'showLabels',
          label: 'Show Labels',
          zhLabel: '显示标签',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'height',
          label: 'Bar Height',
          zhLabel: '柱高',
          type: KitModAtomOptionType.number,
          defaultValue: 58,
        ),
      ],
      builder: (context, {required host, required options, required compact}) =>
          ShellVitalsBarsAtom(
            services: services,
            compact: compact,
            showLabels: options['showLabels'] != false,
            height: ((options['height'] as num?) ?? 58).toDouble().clamp(
              32,
              140,
            ),
          ),
    ),
    KitModAtomSpec(
      id: 'vitals.rings',
      label: 'Vitals Ring Group',
      zhLabel: '环形遥测仪表',
      icon: 'cpu',
      description: 'Ring gauges for CPU, memory, GPU, root disk and uptime',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'columns',
          label: 'Columns',
          zhLabel: '每行列数',
          type: KitModAtomOptionType.number,
          defaultValue: 3,
        ),
        KitModAtomOption(
          key: 'showUptime',
          label: 'Show Uptime',
          zhLabel: '显示运行时长',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
      ],
      builder: (context, {required host, required options, required compact}) =>
          ShellVitalsRingsAtom(
            services: services,
            compact: compact,
            columns: ((options['columns'] as num?) ?? 3).toInt(),
            showUptime: options['showUptime'] != false,
          ),
    ),
    KitModAtomSpec(
      id: 'media.waveform',
      label: 'Waveform Media Card',
      zhLabel: '波形媒体卡片',
      icon: 'music.note',
      description:
          'Now-playing card with artwork progress ring and deterministic waveform bar',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'showWaveform',
          label: 'Show Waveform',
          zhLabel: '显示波形条',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'showProgressRing',
          label: 'Show Progress Ring',
          zhLabel: '显示进度环',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
      ],
      builder: (context, {required host, required options, required compact}) =>
          MediaWaveformAtom(
            services: services,
            options: options,
            compact: compact,
          ),
    ),
    KitModAtomSpec(
      id: 'battery.ring',
      label: 'Battery Ring',
      zhLabel: '电池环形仪',
      icon: 'battery.full',
      description: 'Circular battery charge gauge with charging indicator',
      builder: (context, {required host, required options, required compact}) =>
          ShellBatteryRingAtom(services: services, compact: compact),
    ),
    KitModAtomSpec(
      id: 'calendar.month',
      label: 'Calendar Card',
      zhLabel: '日期月历组件',
      icon: 'calendar',
      description: 'Interactive month calendar or compact date badge',
      builder: (context, {required host, required options, required compact}) =>
          ShellCalendarAtom(compact: compact, host: host, options: options),
    ),
    KitModAtomSpec(
      id: 'clock.digital',
      label: 'Digital Clock',
      zhLabel: '数字时钟头',
      icon: 'clock',
      description: 'Tabular digital time and formatted date header',
      builder: (context, {required host, required options, required compact}) =>
          ShellDigitalClockAtom(
            compact: compact || options['compact'] == true,
            options: options,
          ),
    ),
    KitModAtomSpec(
      id: 'clock.analog',
      label: 'Analog Clock',
      zhLabel: '指针时钟表盘',
      icon: 'clock',
      description: 'Live smooth-sweeping analog clock face',
      builder: (context, {required host, required options, required compact}) =>
          ShellAnalogClockAtom(compact: compact),
    ),
    KitModAtomSpec(
      id: 'weather.summary',
      label: 'Weather Summary',
      zhLabel: '天气摘要卡片',
      icon: 'sun.max.fill',
      description: 'Cached local weather summary card',
      builder: (context, {required host, required options, required compact}) =>
          ShellWeatherSummaryAtom(compact: compact, options: options),
    ),
    KitModAtomSpec(
      id: 'notifications.feed',
      label: 'Notifications Feed',
      zhLabel: '通知列表流',
      icon: 'bell.fill',
      description:
          'Interactive notification feed with DND switch and clear all',
      builder: (context, {required host, required options, required compact}) =>
          ShellNotificationsFeedAtom(
            services: services,
            showDnd: options['showDnd'] == true,
            maxHeight: (options['maxHeight'] as num?)?.toDouble() ?? 300,
          ),
    ),
    KitModAtomSpec(
      id: 'omni.launcher',
      label: 'Omni Launcher',
      zhLabel: '全域启动器',
      icon: 'magnifyingglass',
      description:
          'Unified Spotlight, Bento, and Grid launcher for apps, files, clipboard, math, wallpaper, settings, and scripts',
      builder: (context, {required host, required options, required compact}) =>
          OmniLauncherView(services: services, options: options),
    ),
    KitModAtomSpec(
      id: 'omni.launchpad',
      label: 'Classic Launchpad',
      zhLabel: '经典全屏启动台',
      icon: 'square.grid.3x3',
      description:
          'Classic macOS 15 full-screen blurred-wallpaper Launchpad with 7x5 paged grid, drag reorder, and folders',
      builder: (context, {required host, required options, required compact}) =>
          LaunchpadView(services: services),
    ),
    KitModAtomSpec(
      id: 'power.bar',
      label: 'Panel Footer Bar',
      zhLabel: '底部电源与编辑栏',
      icon: 'power.circle',
      description:
          'Battery badge, customize-in-studio, settings, lock, and power',
      builder: (context, {required host, required options, required compact}) =>
          ShellPowerBarAtom(services: services),
    ),

    // ── Single-core Control Centre & Notification Centre atoms ──────────────
    KitModAtomSpec(
      id: 'privacy.banner',
      label: 'Privacy Capture Banner',
      zhLabel: '隐私采集指示条',
      icon: 'hand.raised.fill',
      description:
          'Active camera, microphone, and screen capture indicator banner',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return DeviceUsersTile(floating: cb.floatingGlass, blur: true);
      },
    ),
    KitModAtomSpec(
      id: 'cc.tile',
      label: 'Control Tile',
      zhLabel: '控制中心磁贴',
      icon: 'square.grid.2x2',
      description:
          'Single convex liquid-glass or framed Control Centre control tile',
      builder: (context, {required host, required options, required compact}) =>
          ShellCcTileAtom(
            services: services,
            tileId: options['tileId']?.toString() ?? 'wifi',
            size: TileSize(
              (options['w'] as num?)?.round() ?? 2,
              (options['h'] as num?)?.round() ?? 1,
            ),
          ),
    ),
    KitModAtomSpec(
      id: 'cc.edit_footer',
      label: 'Control Centre Edit Bar',
      zhLabel: '控制中心编辑栏',
      icon: 'slider.horizontal.3',
      description:
          'Floating Edit Controls / Add Control / Done bar bound to surface edit state',
      builder: (context, {required host, required options, required compact}) {
        final rawGap = options['topGap'];
        final topGap = rawGap is num && rawGap.isFinite
            ? rawGap.toDouble().clamp(0.0, 48.0).toDouble()
            : 0.0;
        return ShellCcEditFooterAtom(topGap: topGap);
      },
    ),
    KitModAtomSpec(
      id: 'nc.header',
      label: 'Notification Centre Header',
      zhLabel: '通知中心标题栏',
      icon: 'bell.fill',
      description: 'Title header with optional Clear All pill',
      builder: (context, {required host, required options, required compact}) =>
          ShellNcHeaderAtom(framed: options['framed'] == true),
    ),
    KitModAtomSpec(
      id: 'nc.footer',
      label: 'Notification Centre Edit Bar',
      zhLabel: '小组件编辑底栏',
      icon: 'rectangle.3.group',
      description: 'Edit Widgets / Add Widget / Done + circular close pill',
      builder: (context, {required host, required options, required compact}) =>
          ShellNcFooterAtom(framed: options['framed'] == true),
    ),
    KitModAtomSpec(
      id: 'nc.widget_card',
      label: 'Desktop Widget Card',
      zhLabel: '桌面小组件卡片',
      icon: 'rectangle.3.group',
      description:
          'Single Notification Centre widget card (Calendar, World Clock, Weather, etc.)',
      builder: (context, {required host, required options, required compact}) =>
          ShellNcWidgetCard(
            id: options['widgetId']?.toString() ?? 'calendar',
            services: services,
            cellWidth: (options['cellWidth'] as num?)?.toDouble() ?? 160,
          ),
    ),
    KitModAtomSpec(
      id: 'cc.tile_grid',
      label: 'Control Centre Tile Grid',
      zhLabel: '控制中心磁贴网格',
      icon: 'square.grid.2x2',
      description:
          'Interactive drag-and-drop Control Centre grid bound to controls persistence with Edit Controls bar',
      builder: (context, {required host, required options, required compact}) =>
          KitModRenderer(
            spec: const KitModSpec(
              id: 'cc.tile_grid.bound',
              name: 'Control Centre Grid',
              hosts: <KitModHost>{KitModHost.controlCenter},
              root: KitModNode(
                id: 'cc_bound_root',
                kind: KitModNodeKind.column,
                gap: 12,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'cc_bound_privacy',
                    kind: KitModNodeKind.atom,
                    atomId: 'privacy.banner',
                  ),
                  KitModNode(
                    id: 'cc_bound_grid',
                    kind: KitModNodeKind.tileGrid,
                    columns: 4,
                    gap: 12,
                    atomOptions: <String, Object?>{
                      'binding': 'controls',
                      'cellHeight': 68.0,
                      'editable': true,
                      'showEntrance': true,
                    },
                  ),
                  KitModNode(
                    id: 'cc_bound_footer',
                    kind: KitModNodeKind.atom,
                    atomId: 'cc.edit_footer',
                  ),
                ],
              ),
            ),
            host: host,
            interactive: true,
          ),
    ),
    KitModAtomSpec(
      id: 'nc.notifications_stack',
      label: 'Notification Stack',
      zhLabel: '通知卡片流',
      icon: 'bell.fill',
      description:
          'Standalone interactive Notification Centre card stack with swipe-to-dismiss & grouping',
      builder: (context, {required host, required options, required compact}) =>
          kitModAtoms.build(
            context,
            'notifications.stack',
            host: host,
            options: options,
            compact: compact,
          ) ??
          const SizedBox.shrink(),
    ),
    KitModAtomSpec(
      id: 'nc.widget_grid',
      label: 'Desktop Widget Grid',
      zhLabel: '桌面小组件网格',
      icon: 'rectangle.3.group',
      description:
          'Interactive resizable Notification Centre widget grid bound to widgets persistence',
      builder: (context, {required host, required options, required compact}) =>
          KitModRenderer(
            spec: const KitModSpec(
              id: 'nc.widget_grid.bound',
              name: 'Desktop Widget Grid',
              hosts: <KitModHost>{KitModHost.drawer, KitModHost.controlCenter},
              root: KitModNode(
                id: 'nc_bound_widgets',
                kind: KitModNodeKind.tileGrid,
                columns: 2,
                gap: 12,
                atomOptions: <String, Object?>{
                  'binding': 'widgets',
                  'editable': true,
                  'showEntrance': false,
                },
              ),
            ),
            host: host,
            interactive: true,
          ),
    ),

    // ── Legacy/shorthand detail subpage atoms (100% de-closured) ────────────
    KitModAtomSpec(
      id: 'wifi.subpage',
      label: 'Wi-Fi Networks List',
      zhLabel: 'Wi-Fi 列表页',
      icon: 'wifi',
      description: 'Full interactive Wi-Fi network chooser',
      builder: (context, {required host, required options, required compact}) =>
          const DeclarativeDetailPopover(kind: KitPopoverKind.wifi),
    ),
    KitModAtomSpec(
      id: 'bluetooth.subpage',
      label: 'Bluetooth Devices List',
      zhLabel: '蓝牙设备列表页',
      icon: 'bluetooth',
      description: 'Full interactive Bluetooth device manager',
      builder: (context, {required host, required options, required compact}) =>
          const DeclarativeDetailPopover(kind: KitPopoverKind.bluetooth),
    ),
    KitModAtomSpec(
      id: 'audio.subpage',
      label: 'Audio Outputs List',
      zhLabel: '音频输出列表页',
      icon: 'speaker.wave.3',
      description: 'Full interactive sound output device chooser',
      builder: (context, {required host, required options, required compact}) =>
          const DeclarativeDetailPopover(kind: KitPopoverKind.audio),
    ),
    KitModAtomSpec(
      id: 'display.subpage',
      label: 'Display Controls Page',
      zhLabel: '显示设置页',
      icon: 'display',
      description: 'Full interactive display brightness and scale controls',
      builder: (context, {required host, required options, required compact}) =>
          const DeclarativeDetailPopover(kind: KitPopoverKind.display),
    ),
    KitModAtomSpec(
      id: 'battery.subpage',
      label: 'Battery Details Page',
      zhLabel: '电池详情页',
      icon: 'battery.100',
      description:
          'Full interactive battery summary, modes, and health details',
      builder: (context, {required host, required options, required compact}) =>
          const DeclarativeDetailPopover(kind: KitPopoverKind.battery),
    ),
    KitModAtomSpec(
      id: 'power.subpage',
      label: 'Power Profiles Page',
      zhLabel: '电源性能页',
      icon: 'bolt.fill',
      description:
          'Full interactive CPU/GPU power profiles and session actions',
      builder: (context, {required host, required options, required compact}) =>
          const DeclarativeDetailPopover(kind: KitPopoverKind.power),
    ),
    KitModAtomSpec(
      id: 'media.subpage',
      label: 'Now Playing Page',
      zhLabel: '正在播放列表页',
      icon: 'play.circle.fill',
      description: 'Full interactive multi-player Now Playing accordion card',
      builder: (context, {required host, required options, required compact}) =>
          const DeclarativeDetailPopover(kind: KitPopoverKind.media),
    ),
    KitModAtomSpec(
      id: 'wallpaper.gallery',
      label: 'Wallpaper Gallery',
      zhLabel: '壁纸画廊',
      icon: 'photo.on.rectangle',
      description:
          'Interactive local wallpaper thumbnail grid with live HCT recoloring',
      builder: (context, {required host, required options, required compact}) =>
          ShellWallpaperGalleryAtom(options: options, compact: compact),
    ),
    KitModAtomSpec(
      id: 'media.spectrum_bars',
      label: 'Audio Spectrum Bars',
      zhLabel: '音频柱状频谱',
      icon: 'waveform',
      description: '120fps zero-idle PipeWire vertical bar spectrum visualizer',
      builder: (context, {required host, required options, required compact}) =>
          ShellMediaSpectrumAtom(
            radial: false,
            options: options,
            compact: compact,
          ),
    ),
    KitModAtomSpec(
      id: 'media.radial_spectrum',
      label: 'Radial Audio Spectrum',
      zhLabel: '环形音频频谱',
      icon: 'waveform.circle',
      description: '120fps zero-idle PipeWire radial audio spectrum ring',
      builder: (context, {required host, required options, required compact}) =>
          ShellMediaSpectrumAtom(
            radial: true,
            options: options,
            compact: compact,
          ),
    ),
    KitModAtomSpec(
      id: 'desktop.note_card',
      label: 'Desktop Quick Note',
      zhLabel: '桌面便签卡片',
      icon: 'clipboard',
      description: 'Live-editable sticky note with font size & tint swatches',
      builder: (context, {required host, required options, required compact}) =>
          ShellDesktopNoteAtom(options: options),
    ),
    KitModAtomSpec(
      id: 'desktop.registry_widget',
      label: 'Registry Desktop Widget',
      zhLabel: '通用注册表桌面小组件',
      icon: 'rectangle.3.group',
      description:
          'Desktop wrapper rendering any built-in or QuickJS KitWidgetRegistry widget',
      builder: (context, {required host, required options, required compact}) =>
          ShellDesktopRegistryWidgetAtom(services: services, options: options),
    ),
  ]);
}
