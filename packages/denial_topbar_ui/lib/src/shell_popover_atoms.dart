import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart' show WifiNetwork;
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/preset_popover_packs.dart';
import 'package:denial_services/kit_system_settings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'panels/caffeine_popover.dart' show CaffeinePopover;
import 'panels/cc_subpages.dart' show InputTouchpadPopoverPage, TimerPopoverPage;
import 'panels/extra_popovers.dart' show ClipboardRichPopover, PowerModePopover;
import 'panels/media_atoms.dart';
import 'panels/media_popover.dart'
    show MediaPlayersLayout, MediaPlayersPopover, MediaPopoverHeader;
import 'panels/popovers.dart';
import 'panels/utility_widgets.dart' show ShortcutsPopover;
import 'panels/vitals_widgets.dart' show SystemVitalsPopover;

bool _popoverAtomsRegistered = false;

/// Registers the 30 composable detail-popover atoms (`wifi.*`, `bluetooth.*`,
/// `audio.*`, `display.*`, `battery.*`, `power.profiles`, `media.*`,
/// `timer.panel`, `caffeine.panel`, `clipboard.feed`, `input.touchpad`,
/// `shortcuts.list`, `vitals.monitor`) into [kitModAtoms].
///
/// Each atom delegates directly to the canonical Denial SDK & Linux service
/// widgets so every preset and user-edited popover shares one zero-duplication
/// implementation with identical D-Bus/NetworkManager/BlueZ/PipeWire behavior.
void registerShellPopoverAtoms(ShellServices services) {
  if (_popoverAtomsRegistered) return;
  _popoverAtomsRegistered = true;

  void openSettings(KitModPanelCallbacks cb, String page) {
    if (cb.onSettingsPage != null) {
      cb.onSettingsPage!(page);
    } else {
      cb.onSettings?.call();
    }
  }

  kitModAtoms.registerAll(<KitModAtomSpec>[
    // ── Wi-Fi ───────────────────────────────────────────────────────────────
    KitModAtomSpec(
      id: 'wifi.header',
      label: 'Wi-Fi Header',
      zhLabel: 'Wi-Fi 顶栏开关',
      icon: 'wifi',
      description: 'Wi-Fi title, back navigation, and wireless radio switch',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return WifiPopover(
          onJoin: cb.onJoinNetwork ?? (_) {},
          onSettings: () => openSettings(cb, KitSystemSettingsPages.wifi),
          onBack: cb.onBack,
          showHeader: true,
          showNetworks: false,
          showFooter: false,
          embedded: true,
        );
      },
    ),
    KitModAtomSpec(
      id: 'wifi.networks',
      label: 'Wi-Fi Networks',
      zhLabel: 'Wi-Fi 网络列表',
      icon: 'wifi',
      description: 'Personal hotspot, known networks, and live scanned SSIDs',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return WifiPopover(
          onJoin: cb.onJoinNetwork ?? (_) {},
          onSettings: () => openSettings(cb, KitSystemSettingsPages.wifi),
          showHeader: false,
          showNetworks: true,
          showFooter: false,
          embedded: true,
        );
      },
    ),
    KitModAtomSpec(
      id: 'wifi.footer',
      label: 'Wi-Fi Settings Row',
      zhLabel: 'Wi-Fi 设置入口',
      icon: 'gearshape',
      description: 'Shortcut row opening system Wi-Fi settings',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return WifiPopover(
          onJoin: cb.onJoinNetwork ?? (_) {},
          onSettings: () => openSettings(cb, KitSystemSettingsPages.wifi),
          showHeader: false,
          showNetworks: false,
          showFooter: true,
          embedded: true,
        );
      },
    ),

    // ── Bluetooth ───────────────────────────────────────────────────────────
    KitModAtomSpec(
      id: 'bluetooth.header',
      label: 'Bluetooth Header',
      zhLabel: '蓝牙顶栏开关',
      icon: 'bluetooth',
      description: 'Bluetooth title, back navigation, and radio power switch',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return BluetoothPopover(
          onSettings: () => openSettings(cb, KitSystemSettingsPages.bluetooth),
          onBack: cb.onBack,
          showHeader: true,
          showDevices: false,
          showFooter: false,
          embedded: true,
        );
      },
    ),
    KitModAtomSpec(
      id: 'bluetooth.devices',
      label: 'Bluetooth Devices',
      zhLabel: '蓝牙设备列表',
      icon: 'bluetooth',
      description:
          'Paired devices, nearby scan discovery, and inline PIN pairing',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return BluetoothPopover(
          onSettings: () => openSettings(cb, KitSystemSettingsPages.bluetooth),
          showHeader: false,
          showDevices: true,
          showFooter: false,
          embedded: true,
        );
      },
    ),
    KitModAtomSpec(
      id: 'bluetooth.footer',
      label: 'Bluetooth Settings Row',
      zhLabel: '蓝牙设置入口',
      icon: 'gearshape',
      description: 'Shortcut row opening system Bluetooth settings',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return BluetoothPopover(
          onSettings: () => openSettings(cb, KitSystemSettingsPages.bluetooth),
          showHeader: false,
          showDevices: false,
          showFooter: true,
          embedded: true,
        );
      },
    ),

    // ── Audio ───────────────────────────────────────────────────────────────
    KitModAtomSpec(
      id: 'audio.master',
      label: 'Master Volume',
      zhLabel: '主音量滑块',
      icon: 'speaker.wave.3',
      description:
          'Sound header, mute button, percentage, and master volume slider',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return SoundPopover(
          services: services,
          onSettings: () => openSettings(cb, KitSystemSettingsPages.sound),
          onBack: cb.onBack,
          showMaster: true,
          showOutputs: false,
          showStreams: false,
          showFooter: false,
          embedded: true,
        );
      },
    ),
    KitModAtomSpec(
      id: 'audio.outputs',
      label: 'Audio Outputs',
      zhLabel: '音频输出设备',
      icon: 'headphones',
      description: 'Output sink selector powered by PipeWire/PulseAudio',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return SoundPopover(
          services: services,
          onSettings: () => openSettings(cb, KitSystemSettingsPages.sound),
          showMaster: false,
          showOutputs: true,
          showStreams: false,
          showFooter: false,
          embedded: true,
        );
      },
    ),
    KitModAtomSpec(
      id: 'audio.streams',
      label: 'App Audio Streams',
      zhLabel: '应用音量混音器',
      icon: 'slider.horizontal.3',
      description: 'Per-application playback volume sliders and mute toggles',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return SoundPopover(
          services: services,
          onSettings: () => openSettings(cb, KitSystemSettingsPages.sound),
          showMaster: false,
          showOutputs: false,
          showStreams: true,
          showFooter: false,
          embedded: true,
        );
      },
    ),
    KitModAtomSpec(
      id: 'audio.footer',
      label: 'Sound Settings Row',
      zhLabel: '声音设置入口',
      icon: 'gearshape',
      description: 'Shortcut row opening system sound settings',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return SoundPopover(
          services: services,
          onSettings: () => openSettings(cb, KitSystemSettingsPages.sound),
          showMaster: false,
          showOutputs: false,
          showStreams: false,
          showFooter: true,
          embedded: true,
        );
      },
    ),

    // ── Display ─────────────────────────────────────────────────────────────
    KitModAtomSpec(
      id: 'display.brightness',
      label: 'Display Brightness',
      zhLabel: '显示器亮度',
      icon: 'sun.max.fill',
      description: 'Display header and single/multi-output brightness sliders',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return Consumer(
          builder: (context, ref, _) {
            final output =
                cb.output ?? ref.watch(displayLayoutProvider)?.mainOutput;
            if (output == null) return const SizedBox.shrink();
            return DisplayPopover(
              output: output,
              onSettings: () =>
                  openSettings(cb, KitSystemSettingsPages.displays),
              onBack: cb.onBack,
              showBrightness: true,
              showControls: false,
              showFooter: false,
              embedded: true,
            );
          },
        );
      },
    ),
    KitModAtomSpec(
      id: 'display.controls',
      label: 'Display & Night Light',
      zhLabel: '深浅色与夜览',
      icon: 'circle.lefthalf.filled',
      description:
          'Dark Mode toggle, Night Light LUT toggle, and output controls',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return Consumer(
          builder: (context, ref, _) {
            final output =
                cb.output ?? ref.watch(displayLayoutProvider)?.mainOutput;
            if (output == null) return const SizedBox.shrink();
            return DisplayPopover(
              output: output,
              onSettings: () =>
                  openSettings(cb, KitSystemSettingsPages.displays),
              showBrightness: false,
              showControls: true,
              showFooter: false,
              embedded: true,
            );
          },
        );
      },
    ),
    KitModAtomSpec(
      id: 'display.footer',
      label: 'Display Settings Row',
      zhLabel: '显示设置入口',
      icon: 'gearshape',
      description: 'Shortcut row opening system display settings',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return Consumer(
          builder: (context, ref, _) {
            final output =
                cb.output ?? ref.watch(displayLayoutProvider)?.mainOutput;
            if (output == null) return const SizedBox.shrink();
            return DisplayPopover(
              output: output,
              onSettings: () =>
                  openSettings(cb, KitSystemSettingsPages.displays),
              showBrightness: false,
              showControls: false,
              showFooter: true,
              embedded: true,
            );
          },
        );
      },
    ),

    // ── Battery ─────────────────────────────────────────────────────────────
    KitModAtomSpec(
      id: 'battery.summary',
      label: 'Battery Summary',
      zhLabel: '电池电量概览',
      icon: 'battery.100',
      description:
          'Battery header, live percentage, and AC/battery source status',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return BatteryPopover(
          services: services,
          onSettings: () => openSettings(cb, KitSystemSettingsPages.battery),
          onBack: cb.onBack,
          showSummary: true,
          showProfiles: false,
          showHealth: false,
          showFooter: false,
          embedded: true,
        );
      },
    ),
    KitModAtomSpec(
      id: 'battery.profiles',
      label: 'Energy Mode Picker',
      zhLabel: '电源能耗模式',
      icon: 'bolt.fill',
      description: 'Low Power, Automatic, and High Power profile selector',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return BatteryPopover(
          services: services,
          onSettings: () => openSettings(cb, KitSystemSettingsPages.battery),
          showSummary: false,
          showProfiles: true,
          showHealth: false,
          showFooter: false,
          embedded: true,
        );
      },
    ),
    KitModAtomSpec(
      id: 'battery.health',
      label: 'Battery Health Details',
      zhLabel: '电池健康与功耗',
      icon: 'heart.fill',
      description:
          'Live watt draw, cycle count, capacity health, and time estimate',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return BatteryPopover(
          services: services,
          onSettings: () => openSettings(cb, KitSystemSettingsPages.battery),
          showSummary: false,
          showProfiles: false,
          showHealth: true,
          showFooter: false,
          embedded: true,
        );
      },
    ),
    KitModAtomSpec(
      id: 'battery.footer',
      label: 'Battery Settings Row',
      zhLabel: '电池设置入口',
      icon: 'gearshape',
      description: 'Shortcut row opening system battery settings',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return BatteryPopover(
          services: services,
          onSettings: () => openSettings(cb, KitSystemSettingsPages.battery),
          showSummary: false,
          showProfiles: false,
          showHealth: false,
          showFooter: true,
          embedded: true,
        );
      },
    ),

    // ── Power ───────────────────────────────────────────────────────────────
    KitModAtomSpec(
      id: 'power.profiles',
      label: 'CPU & GPU Power Profiles',
      zhLabel: 'CPU 与 GPU 性能模式',
      icon: 'bolt.fill',
      description: 'System power profiles and AMD/LACT GPU thermal presets',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return PowerModePopover(onBack: cb.onBack);
      },
    ),

    // ── Now Playing Media ───────────────────────────────────────────────────
    KitModAtomSpec(
      id: 'media.header',
      label: 'Now Playing Header',
      zhLabel: '正在播放顶栏',
      icon: 'play.circle.fill',
      description: 'Now Playing header title with back navigation button',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return MediaPopoverHeader(onBack: cb.onBack);
      },
    ),
    KitModAtomSpec(
      id: 'media.players',
      label: 'Media Players List',
      zhLabel: '媒体播放器列表',
      icon: 'play.circle.fill',
      description: 'Expandable active MPRIS players with scrubber, artwork, and controls',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'layout',
          label: 'Players Layout',
          zhLabel: '多播放器布局',
          type: KitModAtomOptionType.choice,
          defaultValue: 'accordion',
          choices: <KitModAtomChoice>[
            KitModAtomChoice(
              value: 'accordion',
              label: 'Accordion',
              zhLabel: '手风琴聚焦',
            ),
            KitModAtomChoice(
              value: 'expanded',
              label: 'All Expanded',
              zhLabel: '全部展开',
            ),
            KitModAtomChoice(
              value: 'compact',
              label: 'Compact',
              zhLabel: '紧凑条',
            ),
          ],
        ),
        KitModAtomOption(
          key: 'showProgress',
          label: 'Show Progress Bar',
          zhLabel: '显示播放进度条',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'showTimestamps',
          label: 'Show Elapsed & Remaining Time',
          zhLabel: '显示播放时间戳',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'showArtwork',
          label: 'Show Album Artwork',
          zhLabel: '显示专辑封面',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'showBadge',
          label: 'Show Source App Badge',
          zhLabel: '显示应用角标',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'maxPlayers',
          label: 'Max Visible Players',
          zhLabel: '最多显示播放器数量',
          type: KitModAtomOptionType.number,
          defaultValue: 8,
          min: 1,
          max: 12,
          step: 1,
        ),
      ],
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return MediaPlayersPopover(
          services: services,
          onClose: cb.onClose,
          layout: MediaPlayersLayout.parse(options['layout']),
          showProgress: options['showProgress'] is bool
              ? options['showProgress'] as bool
              : true,
          showTimestamps: options['showTimestamps'] is bool
              ? options['showTimestamps'] as bool
              : true,
          showArtwork: options['showArtwork'] is bool
              ? options['showArtwork'] as bool
              : true,
          showBadge: options['showBadge'] is bool
              ? options['showBadge'] as bool
              : true,
          maxPlayers: options['maxPlayers'] is num
              ? (options['maxPlayers'] as num).round()
              : 8,
        );
      },
    ),
    KitModAtomSpec(
      id: 'media.artwork',
      label: 'Media Artwork',
      zhLabel: '媒体封面',
      icon: 'photo',
      description: 'Active media cover art or local video thumbnail with optional app badge',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'size',
          label: 'Artwork Size (px)',
          zhLabel: '封面尺寸',
          type: KitModAtomOptionType.number,
          defaultValue: 64,
          min: 24,
          max: 160,
          step: 4,
        ),
        KitModAtomOption(
          key: 'radius',
          label: 'Corner Radius',
          zhLabel: '圆角大小',
          type: KitModAtomOptionType.number,
          defaultValue: 12,
          min: 0,
          max: 40,
          step: 2,
        ),
        KitModAtomOption(
          key: 'badgeSize',
          label: 'App Badge Size',
          zhLabel: '应用角标尺寸',
          type: KitModAtomOptionType.number,
          defaultValue: 20,
          min: 12,
          max: 40,
          step: 2,
        ),
        KitModAtomOption(
          key: 'showBadge',
          label: 'Show App Badge',
          zhLabel: '显示应用角标',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'raiseOnTap',
          label: 'Focus Player Window on Tap',
          zhLabel: '点击封面聚焦播放窗口',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
      ],
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return MediaArtworkAtom(
          services: services,
          options: options,
          onClose: cb.onClose,
        );
      },
    ),
    KitModAtomSpec(
      id: 'media.meta',
      label: 'Media Title & Artist',
      zhLabel: '媒体标题与歌手',
      icon: 'textformat',
      description: 'Active media track title and artist or player label',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'showArtist',
          label: 'Show Artist / Player Subtitle',
          zhLabel: '显示歌手或播放器副标题',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'titleSize',
          label: 'Title Font Size',
          zhLabel: '标题字号',
          type: KitModAtomOptionType.number,
          defaultValue: 13.5,
          min: 10,
          max: 24,
          step: 0.5,
        ),
        KitModAtomOption(
          key: 'align',
          label: 'Text Alignment',
          zhLabel: '文字对齐方式',
          type: KitModAtomOptionType.choice,
          defaultValue: 'start',
          choices: <KitModAtomChoice>[
            KitModAtomChoice(value: 'start', label: 'Leading', zhLabel: '左对齐'),
            KitModAtomChoice(value: 'center', label: 'Center', zhLabel: '居中'),
            KitModAtomChoice(value: 'end', label: 'Trailing', zhLabel: '右对齐'),
          ],
        ),
        KitModAtomOption(
          key: 'emptyText',
          label: 'Idle Placeholder Text',
          zhLabel: '未播放占位文字',
          type: KitModAtomOptionType.text,
          defaultValue: '',
        ),
      ],
      builder: (context, {required host, required options, required compact}) =>
          MediaMetaAtom(services: services, options: options),
    ),
    KitModAtomSpec(
      id: 'media.transport',
      label: 'Media Transport',
      zhLabel: '媒体播控按钮',
      icon: 'play.fill',
      description: 'Previous, Play/Pause, and Next transport controls',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'showPrev',
          label: 'Show Previous Track',
          zhLabel: '显示上一曲按钮',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'showNext',
          label: 'Show Next Track',
          zhLabel: '显示下一曲按钮',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'iconSize',
          label: 'Skip Button Icon Size',
          zhLabel: '切歌图标尺寸',
          type: KitModAtomOptionType.number,
          defaultValue: 20,
          min: 12,
          max: 32,
          step: 1,
        ),
        KitModAtomOption(
          key: 'playSize',
          label: 'Play/Pause Icon Size',
          zhLabel: '播放暂停图标尺寸',
          type: KitModAtomOptionType.number,
          defaultValue: 26,
          min: 14,
          max: 36,
          step: 1,
        ),
      ],
      builder: (context, {required host, required options, required compact}) =>
          MediaTransportAtom(
            services: services,
            options: options,
            compact: compact,
          ),
    ),
    KitModAtomSpec(
      id: 'media.progress',
      label: 'Media Progress',
      zhLabel: '媒体进度条',
      icon: 'slider.horizontal.3',
      description:
          'Interactive seek scrubber with optional elapsed/remaining time',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'showTimestamps',
          label: 'Show Timestamps',
          zhLabel: '显示时间刻度',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'accentFill',
          label: 'Use Theme Accent Fill',
          zhLabel: '使用主题强调色填充',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'seekable',
          label: 'Allow Scrubbing Seek',
          zhLabel: '允许拖拽跳转进度',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
      ],
      builder: (context, {required host, required options, required compact}) =>
          MediaProgressAtom(services: services, options: options),
    ),

    // ── Utility Subpages ───────────────────────────────────────────────────
    KitModAtomSpec(
      id: 'timer.panel',
      label: 'Countdown Timer',
      zhLabel: '倒计时器',
      icon: 'timer',
      description: 'Quick preset countdown chips and live island timer controls',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return TimerPopoverPage(onBack: cb.onBack, embedded: true);
      },
    ),
    KitModAtomSpec(
      id: 'caffeine.panel',
      label: 'Keep Awake Controls',
      zhLabel: '防休眠控制',
      icon: 'cup.and.saucer.fill',
      description: 'Idle sleep inhibition switch, duration presets, and inhibitors',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return CaffeinePopover(
          onBack: cb.onBack,
          onClose: cb.onClose,
          embedded: true,
        );
      },
    ),
    KitModAtomSpec(
      id: 'clipboard.feed',
      label: 'Clipboard History',
      zhLabel: '剪贴板历史',
      icon: 'clipboard',
      description: 'Searchable clipboard history with pin, image preview, and drag',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'maxItems',
          label: 'Max Visible Items',
          zhLabel: '最多显示条数',
          type: KitModAtomOptionType.number,
          defaultValue: 30,
          min: 5,
          max: 100,
          step: 5,
        ),
      ],
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        final maxItems = options['maxItems'] is num
            ? (options['maxItems'] as num).round()
            : (cb.maxClipboardItems ?? 30);
        return ClipboardRichPopover(
          maxItems: maxItems,
          onBack: cb.onBack,
          onClose: cb.onClose,
          embedded: true,
        );
      },
    ),
    KitModAtomSpec(
      id: 'input.touchpad',
      label: 'Touchpad Settings',
      zhLabel: '触控板选项',
      icon: 'hand.tap.fill',
      description: 'Tap-to-click and natural scrolling toggles for touchpad devices',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return InputTouchpadPopoverPage(onBack: cb.onBack, embedded: true);
      },
    ),
    KitModAtomSpec(
      id: 'shortcuts.list',
      label: 'Keyboard Shortcuts',
      zhLabel: '快捷键速查',
      icon: 'keyboard',
      description: 'Searchable list of active compositor keybindings',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return ShortcutsPopover(onBack: cb.onBack, embedded: true);
      },
    ),
    KitModAtomSpec(
      id: 'vitals.monitor',
      label: 'System Vitals Detail',
      zhLabel: '系统详情监测',
      icon: 'cpu',
      description: 'CPU/GPU load, thermal sensors, memory, network RX/TX, and disks',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return SystemVitalsPopover(
          services: services,
          onBack: cb.onBack,
          onOpenSettings: cb.onSettingsPage != null
              ? () => cb.onSettingsPage!(null)
              : cb.onSettings,
          embedded: true,
        );
      },
    ),
  ]);
}

/// Renders any of the 13 detail popovers through [PresetPopoverPacks] +
/// [KitModRenderer].
///
/// Automatically honors per-preset user overrides (`panel.popover.<kind>.<arch>`),
/// global user overrides (`panel.popover.<kind>`), and shipped archetype packs.
class DeclarativeDetailPopover extends StatefulWidget {
  const DeclarativeDetailPopover({
    required this.kind,
    this.onBack,
    this.onSettings,
    this.onSettingsPage,
    this.onJoinNetwork,
    this.onConfirmPower,
    this.onClose,
    this.output,
    this.maxClipboardItems,
    super.key,
  });

  final KitPopoverKind kind;
  final VoidCallback? onBack;
  final VoidCallback? onSettings;
  final ValueChanged<String?>? onSettingsPage;
  final ValueChanged<WifiNetwork>? onJoinNetwork;
  final ValueChanged<SessionPowerAction>? onConfirmPower;
  final VoidCallback? onClose;
  final DisplayOutput? output;
  final int? maxClipboardItems;

  @override
  State<DeclarativeDetailPopover> createState() =>
      _DeclarativeDetailPopoverState();
}

class _DeclarativeDetailPopoverState extends State<DeclarativeDetailPopover> {
  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    kitModules.addListener(_onChanged);
  }

  @override
  void dispose() {
    kitModules.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = KitStyle.of(context);
    final pack = PresetPopoverPacks.resolve(widget.kind, style.archetype);
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: KitModPanelScope(
          callbacks: KitModPanelCallbacks(
            onBack: widget.onBack,
            onSettings: widget.onSettings,
            onSettingsPage: widget.onSettingsPage,
            onJoinNetwork: widget.onJoinNetwork,
            onConfirmPower: widget.onConfirmPower,
            onClose: widget.onClose,
            output: widget.output,
            maxClipboardItems: widget.maxClipboardItems,
          ),
          child: KitModRenderer(
            spec: pack.spec,
            host: KitModHost.controlCenter,
          ),
        ),
      ),
    );
  }
}
