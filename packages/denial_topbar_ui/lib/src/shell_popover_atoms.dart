import 'dart:async';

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
import 'panels/cc_subpages.dart'
    show InputTouchpadPopoverPage, TimerPopoverPage;
import 'panels/extra_popovers.dart' show ClipboardRichPopover, PowerModePopover;
import 'panels/popovers.dart';
import 'panels/utility_widgets.dart' show ShortcutsPopover;
import 'panels/vitals_widgets.dart' show SystemVitalsPopover;
import 'shell_media_popover_atoms.dart';

bool _popoverAtomsRegistered = false;

/// Registers the composable detail-popover atoms (`wifi.*`, `bluetooth.*`,
/// `audio.*`, `display.*`, `battery.*`, `power.profiles`, `media.*`,
/// `timer.panel`, `caffeine.panel`, `clipboard.feed`, `input.touchpad`,
/// `shortcuts.list`, `vitals.monitor`, `window.preview`, `notifications.stack`)
/// into [kitModAtoms].
///
/// Supports C5 de-closured navigation: when a host omits Dart callbacks on
/// [KitModPanelCallbacks], interactions automatically dispatch pure-JSON
/// [ShellActionEnvelope] actions through [shellActions].
void registerShellPopoverAtoms(ShellServices services) {
  if (_popoverAtomsRegistered) return;
  _popoverAtomsRegistered = true;

  registerShellMediaAndSurfaceAtoms(services);

  void openSettings(KitModPanelCallbacks cb, String? page) {
    if (cb.onSettingsPage != null) {
      cb.onSettingsPage!(page);
    } else if (cb.onSettings != null) {
      cb.onSettings!();
    } else {
      unawaited(
        shellActions.dispatch(
          ShellActionEnvelope(
            id: 'dialog.open',
            params: <String, Object?>{
              'kind': 'settings',
              if (page != null && page.isNotEmpty) 'page': page,
            },
          ),
        ),
      );
    }
  }

  void joinNetwork(KitModPanelCallbacks cb, WifiNetwork network) {
    if (cb.onJoinNetwork != null) {
      cb.onJoinNetwork!(network);
    } else {
      unawaited(
        shellActions.dispatch(
          ShellActionEnvelope(
            id: 'network.open_join_dialog',
            params: <String, Object?>{'ssid': network.ssid},
          ),
        ),
      );
    }
  }

  VoidCallback? resolveBack(KitModPanelCallbacks cb) {
    if (cb.onBack != null) return cb.onBack;
    final sid = cb.surfaceId ?? '';
    if (sid.isEmpty) return null;
    final out = cb.output?.name ?? '';
    if (shellSurfaceRuntime.activeSubpage(sid, outputName: out) == null) {
      return null;
    }
    return () => unawaited(
      shellActions.dispatch(
        ShellActionEnvelope(
          id: 'surface.pop_subpage',
          target: ShellActionTarget(
            surfaceId: sid,
            outputName: out.isEmpty ? null : out,
          ),
        ),
      ),
    );
  }

  VoidCallback resolveClose(KitModPanelCallbacks cb) =>
      cb.onClose ??
      () => unawaited(
        shellActions.dispatch(const ShellActionEnvelope(id: 'surface.close')),
      );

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
          onJoin: (net) => joinNetwork(cb, net),
          onSettings: () => openSettings(cb, KitSystemSettingsPages.wifi),
          onBack: resolveBack(cb),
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
          onJoin: (net) => joinNetwork(cb, net),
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
          onJoin: (net) => joinNetwork(cb, net),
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
          onBack: resolveBack(cb),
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
          onBack: resolveBack(cb),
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
              onBack: resolveBack(cb),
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
          onBack: resolveBack(cb),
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

    // ── Power & Utility Subpages ────────────────────────────────────────────
    KitModAtomSpec(
      id: 'power.profiles',
      label: 'CPU & GPU Power Profiles',
      zhLabel: 'CPU 与 GPU 性能模式',
      icon: 'bolt.fill',
      description: 'System power profiles and AMD/LACT GPU thermal presets',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return PowerModePopover(onBack: resolveBack(cb));
      },
    ),
    KitModAtomSpec(
      id: 'timer.panel',
      label: 'Countdown Timer',
      zhLabel: '倒计时器',
      icon: 'timer',
      description: 'Quick preset countdown chips and live island timer controls',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return TimerPopoverPage(onBack: resolveBack(cb), embedded: true);
      },
    ),
    KitModAtomSpec(
      id: 'caffeine.panel',
      label: 'Keep Awake Controls',
      zhLabel: '防休眠控制',
      icon: 'cup.and.saucer.fill',
      description:
          'Idle sleep inhibition switch, duration presets, and inhibitors',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return CaffeinePopover(
          onBack: resolveBack(cb),
          onClose: resolveClose(cb),
          embedded: true,
        );
      },
    ),
    KitModAtomSpec(
      id: 'clipboard.feed',
      label: 'Clipboard History',
      zhLabel: '剪贴板历史',
      icon: 'clipboard',
      description:
          'Searchable clipboard history with pin, image preview, and drag',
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
          onBack: resolveBack(cb),
          onClose: resolveClose(cb),
          embedded: true,
        );
      },
    ),
    KitModAtomSpec(
      id: 'input.touchpad',
      label: 'Touchpad Settings',
      zhLabel: '触控板选项',
      icon: 'hand.tap.fill',
      description:
          'Tap-to-click and natural scrolling toggles for touchpad devices',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return InputTouchpadPopoverPage(
          onBack: resolveBack(cb),
          embedded: true,
        );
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
        return ShortcutsPopover(onBack: resolveBack(cb), embedded: true);
      },
    ),
    KitModAtomSpec(
      id: 'vitals.monitor',
      label: 'System Vitals Detail',
      zhLabel: '系统详情监测',
      icon: 'cpu',
      description:
          'CPU/GPU load, thermal sensors, memory, network RX/TX, and disks',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return SystemVitalsPopover(
          services: services,
          onBack: resolveBack(cb),
          onOpenSettings: () => openSettings(cb, null),
          embedded: true,
        );
      },
    ),
  ]);
}

/// Renders any of the 13 detail popovers through [PresetPopoverPacks] +
/// [KitModRenderer].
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
    final outerCb = KitModPanelScope.of(context);
    final pack = PresetPopoverPacks.resolve(widget.kind, style.archetype);
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: KitModPanelScope(
          callbacks: KitModPanelCallbacks(
            surfaceId: outerCb.surfaceId,
            onBack: widget.onBack ?? outerCb.onBack,
            onSettings: widget.onSettings ?? outerCb.onSettings,
            onSettingsPage: widget.onSettingsPage ?? outerCb.onSettingsPage,
            onJoinNetwork: widget.onJoinNetwork ?? outerCb.onJoinNetwork,
            onConfirmPower: widget.onConfirmPower ?? outerCb.onConfirmPower,
            onClose: widget.onClose ?? outerCb.onClose,
            output: widget.output ?? outerCb.output,
            maxClipboardItems:
                widget.maxClipboardItems ?? outerCb.maxClipboardItems,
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
