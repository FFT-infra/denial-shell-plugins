import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_stage_manager_prefs.dart';
import 'package:denial_design/mac_kit.dart' show macBlue;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart' show shellControllerProvider;
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions;
import 'package:denial_services/kbd_backlight.dart';
import 'package:denial_services/macos_control_bridge.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../surface/shell_toast_host.dart';
import '../surface/stage_manager_overlay.dart'
    show setStageManagerMasterEnabled;
import 'cc_tile_primitives.dart';

typedef CcFitTileBuilder =
    Widget Function({
      required IconData icon,
      required bool on,
      required VoidCallback? onToggle,
      VoidCallback? onOpen,
      String? title,
      String? detail,
      Color colour,
      bool stateless,
      bool ticking,
    });

/// Control Center tile for macOS Stage Manager (`台前调度`), driving either the
/// built-in macOS Stage Manager or external `denial_stage` per user settings.
class CcStageManagerTile extends StatefulWidget {
  const CcStageManagerTile({required this.fit, super.key});

  final CcFitTileBuilder fit;

  @override
  State<CcStageManagerTile> createState() => _CcStageManagerTileState();
}

class _CcStageManagerTileState extends State<CcStageManagerTile> {
  bool _externalEnabled = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    kitStageManagerEnabled.addListener(_onChanged);
    kitStageManagerSource.addListener(_onChanged);
    unawaited(_refreshExternal());
  }

  @override
  void dispose() {
    kitStageManagerEnabled.removeListener(_onChanged);
    kitStageManagerSource.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _refreshExternal() async {
    final enabled = await StageManagerBridge.instance.readEnabled();
    if (!mounted) return;
    setState(() => _externalEnabled = enabled);
  }

  bool get _isOn {
    final src = kitStageManagerSource.value;
    if (src == StageManagerSourceMode.external) return _externalEnabled;
    if (src == StageManagerSourceMode.off) return false;
    return kitStageManagerEnabled.value;
  }

  Future<void> _toggle() async {
    if (_busy) return;
    final next = !_isOn;
    setState(() => _busy = true);
    await setStageManagerMasterEnabled(next);
    if (kitStageManagerSource.value == StageManagerSourceMode.external) {
      _externalEnabled = next;
    }
    if (!mounted) return;
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final on = _isOn;
    final src = kitStageManagerSource.value;
    final detail = !on
        ? (zh ? '已关闭' : 'Off')
        : (src == StageManagerSourceMode.external
              ? (zh ? '已开启 (外部)' : 'On (External)')
              : (zh ? '已开启' : 'On'));
    return widget.fit(
      icon: BarIcons.rectangleStack,
      on: on,
      colour: macBlue,
      title: zh ? '台前调度' : 'Stage Manager',
      detail: detail,
      onToggle: _busy ? null : () => unawaited(_toggle()),
    );
  }
}

/// Control Center tile for macOS AirDrop (`隔空投送`), linked to LocalSend.
class CcAirDropTile extends ConsumerWidget {
  const CcAirDropTile({
    required this.fit,
    required this.services,
    super.key,
  });

  final CcFitTileBuilder fit;
  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zh = kitIsChinese(context);
    final runningWindow = ref.watch(
      shellControllerProvider.select((state) {
        for (final w in state.openAppWindows) {
          final id = w.appId.toLowerCase();
          final title = w.title.toLowerCase();
          if (id.contains('localsend') || title.contains('localsend')) {
            return w;
          }
        }
        return null;
      }),
    );
    final active = runningWindow != null;
    final installed = active || AirDropBridge.isInstalled();
    return fit(
      icon: BarIcons.wifi,
      on: active,
      colour: macBlue,
      title: zh ? '隔空投送' : 'AirDrop',
      detail: active
          ? (zh ? '接收中 (LocalSend)' : 'Active (LocalSend)')
          : (installed
                ? (zh ? 'LocalSend 就绪' : 'LocalSend Ready')
                : (zh ? '未安装 LocalSend' : 'Install LocalSend')),
      onToggle: () {
        unawaited(
          shellActions.dispatch(const ShellActionEnvelope(id: 'surface.close')),
        );
        if (runningWindow != null) {
          services.activateWindow(runningWindow.objectId);
          return;
        }
        unawaited(
          AirDropBridge.launch().then((ok) {
            if (!ok) {
              shellToastStore.show(
                title: zh ? '隔空投送 (LocalSend)' : 'AirDrop (LocalSend)',
                body: zh
                    ? '未检测到 LocalSend，安装后即可在局域网内一键互传文件。'
                    : 'LocalSend is not installed yet.',
                icon: 'wifi',
              );
            }
          }),
        );
      },
    );
  }
}

/// Control Center slider tile for hardware Keyboard Backlight (`键盘亮度`),
/// reading/writing `/sys/class/leds/*kbd_backlight*` via `brightnessctl`.
class CcKbdBacklightTile extends StatefulWidget {
  const CcKbdBacklightTile({
    required this.alwaysShowReading,
    required this.onlyWhileDragging,
    required this.showPct,
    super.key,
  });

  final bool? alwaysShowReading;
  final bool onlyWhileDragging;
  final bool showPct;

  @override
  State<CcKbdBacklightTile> createState() => _CcKbdBacklightTileState();
}

class _CcKbdBacklightTileState extends State<CcKbdBacklightTile> {
  KbdBacklightSnapshot _snap = KbdBacklightSnapshot.unavailable;
  double _level = 0.0;
  DateTime _lastWrite = DateTime(0);

  @override
  void initState() {
    super.initState();
    unawaited(_probe());
  }

  Future<void> _probe() async {
    final snap = await KbdBacklightService.instance.probe();
    if (!mounted) return;
    setState(() {
      _snap = snap;
      _level = snap.level;
    });
  }

  void _apply(double next, {bool force = false}) {
    final clamped = next.clamp(0.0, 1.0).toDouble();
    setState(() => _level = clamped);
    final now = DateTime.now();
    if (!force && now.difference(_lastWrite) < const Duration(milliseconds: 60)) {
      return;
    }
    _lastWrite = now;
    unawaited(
      KbdBacklightService.instance.setLevel(
        clamped,
        deviceName: _snap.deviceName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final enabled = _snap.available;
    final reading = !widget.showPct
        ? null
        : (!enabled ? (zh ? '无背光' : 'N/A') : '${(_level * 100).round()}%');
    return CcSliderTile(
      label: zh ? '键盘亮度' : 'Keyboard Brightness',
      reading: reading,
      alwaysShowReading: widget.showPct ? widget.alwaysShowReading : false,
      onlyWhileDragging: widget.onlyWhileDragging,
      value: enabled ? _level : 0.0,
      enabled: enabled,
      leading: BarIcons.keyboard,
      trailing: BarIcons.sunMaxFill,
      onChanged: (v) {
        if (enabled) _apply(v);
      },
      onChangeEnd: (v) {
        if (enabled) _apply(v, force: true);
      },
    );
  }
}
