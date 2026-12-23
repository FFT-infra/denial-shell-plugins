import 'package:denial_design/kit_icons.dart' show BarIcons;
import 'package:denial_design/kit_layer.dart' show kitOpenPanel;
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_module_engine/shell_surface_runtime.dart'
    show shellSurfaceRuntime;
import 'package:denial_services/detached_run.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'shell_notification_system_logic.dart';

export 'shell_notification_system_logic.dart';

const String _kSystemStatusAlertsKey = 'systemStatusAlerts';

/// Persistent reactive preferences for the 4 restrained system-status alert
/// categories plus external duplicate-notification filtering.
class ShellSystemStatusPrefs extends ChangeNotifier {
  SystemStatusPreferences _value = SystemStatusPreferences.defaults;
  bool _loaded = false;

  SystemStatusPreferences get value {
    _ensureLoaded();
    return _value;
  }

  void _ensureLoaded() {
    if (_loaded) return;
    _loaded = true;
    _value = SystemStatusPreferences.fromJson(
      kitStore.read()[_kSystemStatusAlertsKey],
    );
  }

  bool isEnabled(SystemStatusCategory category) =>
      value.isCategoryEnabled(category);

  bool get externalStatusDedup => value.externalStatusDedup;

  void update(SystemStatusPreferences next) {
    _ensureLoaded();
    if (next == _value) return;
    _value = next;
    kitStore.put(_kSystemStatusAlertsKey, next.toJson());
    notifyListeners();
  }
}

final ShellSystemStatusPrefs shellSystemStatusPrefs = ShellSystemStatusPrefs();

/// Shared vertical slot coordinator for top-right transient overlays so
/// `BarHud`, `ShellToastHost`, and `ShellNotificationBannerHost` stack cleanly
/// (`BarHud -> Toast -> Notification Banners`) without ever overlapping.
class ShellTopRightStackCoordinator extends ChangeNotifier {
  double _hudHeight = 0.0;
  double _toastHeight = 0.0;

  double get hudHeight => _hudHeight;
  double get toastHeight => _toastHeight;

  ({double toastOffset, double bannerOffset}) get offsets =>
      computeTopRightStackOffsets(
        hudHeight: _hudHeight,
        toastHeight: _toastHeight,
      );

  double get toastTopOffset => offsets.toastOffset;
  double get bannerTopOffset => offsets.bannerOffset;

  void setHudHeight(double height) {
    final next = height > 0.5 ? height : 0.0;
    if ((_hudHeight - next).abs() < 0.5) return;
    _hudHeight = next;
    notifyListeners();
  }

  void setToastHeight(double height) {
    final next = height > 0.5 ? height : 0.0;
    if ((_toastHeight - next).abs() < 0.5) return;
    _toastHeight = next;
    notifyListeners();
  }
}

final ShellTopRightStackCoordinator shellTopRightStack =
    ShellTopRightStackCoordinator();

/// Live reference-counted registry of monitors currently hosting a mounted
/// Dynamic Island widget so `BarHud` and `ShellNotificationBannerHost` always
/// agree with actual mount state (respecting per-monitor overrides, surface
/// instances, and standalone notch/floating island modes).
class ShellMountedIslandRegistry extends ChangeNotifier {
  final Map<int, int> _counts = <int, int>{};

  bool get hasAnyMounted => _counts.isNotEmpty;

  bool isMountedOn(int monitorId) => (_counts[monitorId] ?? 0) > 0;

  void register(int monitorId) {
    final prev = _counts[monitorId] ?? 0;
    _counts[monitorId] = prev + 1;
    if (prev == 0) notifyListeners();
  }

  void unregister(int monitorId) {
    final prev = _counts[monitorId] ?? 0;
    if (prev <= 1) {
      if (_counts.remove(monitorId) != null) notifyListeners();
    } else {
      _counts[monitorId] = prev - 1;
    }
  }
}

final ShellMountedIslandRegistry shellMountedIslands =
    ShellMountedIslandRegistry();

/// Maps a semantic [BluetoothDeviceCategory] to a crisp native icon.
IconData bluetoothIconForCategory(BluetoothDeviceCategory category) =>
    switch (category) {
      BluetoothDeviceCategory.headphones => BarIcons.headphones,
      BluetoothDeviceCategory.speaker => BarIcons.speaker3Fill,
      BluetoothDeviceCategory.mouse => Icons.mouse_rounded,
      BluetoothDeviceCategory.keyboard => BarIcons.keyboard,
      BluetoothDeviceCategory.gamepad => Icons.sports_esports_rounded,
      BluetoothDeviceCategory.phone => Icons.smartphone_rounded,
      BluetoothDeviceCategory.generic => BarIcons.bluetooth,
    };

/// Returns `true` while the user is actively interacting with a Bluetooth
/// popover or Control Center Bluetooth subpage so manual clicks do not spawn
/// redundant connection alerts.
bool isBluetoothUiCurrentlyOpen() {
  final panel = (kitOpenPanel.value ?? '').toLowerCase();
  if (panel.contains('bluetooth')) return true;
  if (panel.isNotEmpty &&
      shellSurfaceRuntime.hasActiveSubpageMatching('bluetooth')) {
    return true;
  }
  return false;
}

/// Fast one-shot BlueZ `org.bluez.Battery1` percentage lookup triggered only
/// when a Bluetooth device connects (returns `null` gracefully if unsupported).
Future<int?> readBluezDeviceBatteryPercent(String objectPath) async {
  final path = objectPath.trim();
  if (!path.startsWith('/org/bluez/')) return null;
  try {
    final res = await runDetached(
      'busctl',
      <String>[
        'get-property',
        'org.bluez',
        path,
        'org.bluez.Battery1',
        'Percentage',
      ],
      timeout: const Duration(milliseconds: 700),
    );
    if (res.exitCode != 0) return null;
    // Output format: `y 85`
    final tokens = res.stdout.trim().split(RegExp(r'\s+'));
    if (tokens.length >= 2) {
      final val = int.tryParse(tokens.last);
      if (val != null && val >= 0 && val <= 100) return val;
    }
  } on Object {
    // Best-effort only.
  }
  return null;
}

/// Lightweight layout-height reporter used by top-right overlays (`BarHud`,
/// `ShellToastHost`) to inform [shellTopRightStack].
class ShellMeasuredHeightBox extends SingleChildRenderObjectWidget {
  const ShellMeasuredHeightBox({
    required this.onHeight,
    required super.child,
    super.key,
  });

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _ShellMeasuredHeightRenderBox(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _ShellMeasuredHeightRenderBox renderObject,
  ) {
    renderObject.onHeight = onHeight;
  }
}

class _ShellMeasuredHeightRenderBox extends RenderProxyBox {
  _ShellMeasuredHeightRenderBox(this.onHeight);

  ValueChanged<double> onHeight;
  double _lastHeight = -1.0;

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if ((h - _lastHeight).abs() > 0.5) {
      _lastHeight = h;
      onHeight(h);
    }
  }
}
