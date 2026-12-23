/// Pure-Dart routing, Bluetooth classification/debouncing, low-battery
/// thresholds, external duplicate notification filtering, DND passthrough,
/// and top-right vertical slot coordination shared by Dynamic Island,
/// `BarHud`, `ShellToastHost`, and `ShellNotificationBannerHost`.
///
/// Kept free of Flutter imports so unit tests execute directly under `dart`.
library;

import 'dart:math' as math;

/// Four restrained system-status alert categories exposed in settings.
enum SystemStatusCategory { bluetooth, power, wifi, deviceAndFocus }

/// Authoritative route for a transient hardware/connectivity status event.
enum SystemStatusRoute { island, topRightHud, suppressed }

/// Coarse BlueZ device icon category for richer Bluetooth status alerts.
enum BluetoothDeviceCategory {
  headphones,
  speaker,
  mouse,
  keyboard,
  gamepad,
  phone,
  generic,
}

/// Battery milestone crossing shared by Dynamic Island and `BarHud`.
enum BatteryThresholdEvent { none, low20, low10, full }

/// Restrained user switches for transient system status alerts and external
/// notification deduplication.
class SystemStatusPreferences {
  const SystemStatusPreferences({
    this.bluetoothAlerts = true,
    this.powerAlerts = true,
    this.wifiAlerts = false,
    this.deviceAndFocusAlerts = true,
    this.externalStatusDedup = true,
  });

  static const SystemStatusPreferences defaults = SystemStatusPreferences();

  final bool bluetoothAlerts;
  final bool powerAlerts;
  final bool wifiAlerts;
  final bool deviceAndFocusAlerts;
  final bool externalStatusDedup;

  bool isCategoryEnabled(SystemStatusCategory category) => switch (category) {
    SystemStatusCategory.bluetooth => bluetoothAlerts,
    SystemStatusCategory.power => powerAlerts,
    SystemStatusCategory.wifi => wifiAlerts,
    SystemStatusCategory.deviceAndFocus => deviceAndFocusAlerts,
  };

  SystemStatusPreferences copyWith({
    bool? bluetoothAlerts,
    bool? powerAlerts,
    bool? wifiAlerts,
    bool? deviceAndFocusAlerts,
    bool? externalStatusDedup,
  }) => SystemStatusPreferences(
    bluetoothAlerts: bluetoothAlerts ?? this.bluetoothAlerts,
    powerAlerts: powerAlerts ?? this.powerAlerts,
    wifiAlerts: wifiAlerts ?? this.wifiAlerts,
    deviceAndFocusAlerts: deviceAndFocusAlerts ?? this.deviceAndFocusAlerts,
    externalStatusDedup: externalStatusDedup ?? this.externalStatusDedup,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'bluetoothAlerts': bluetoothAlerts,
    'powerAlerts': powerAlerts,
    'wifiAlerts': wifiAlerts,
    'deviceAndFocusAlerts': deviceAndFocusAlerts,
    'externalStatusDedup': externalStatusDedup,
  };

  factory SystemStatusPreferences.fromJson(Object? raw) {
    if (raw is! Map) return defaults;
    bool flag(String k, bool fallback) => raw[k] is bool ? raw[k] as bool : fallback;
    return SystemStatusPreferences(
      bluetoothAlerts: flag('bluetoothAlerts', defaults.bluetoothAlerts),
      powerAlerts: flag('powerAlerts', defaults.powerAlerts),
      wifiAlerts: flag('wifiAlerts', defaults.wifiAlerts),
      deviceAndFocusAlerts: flag(
        'deviceAndFocusAlerts',
        defaults.deviceAndFocusAlerts,
      ),
      externalStatusDedup: flag(
        'externalStatusDedup',
        defaults.externalStatusDedup,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SystemStatusPreferences &&
      other.bluetoothAlerts == bluetoothAlerts &&
      other.powerAlerts == powerAlerts &&
      other.wifiAlerts == wifiAlerts &&
      other.deviceAndFocusAlerts == deviceAndFocusAlerts &&
      other.externalStatusDedup == externalStatusDedup;

  @override
  int get hashCode => Object.hash(
    bluetoothAlerts,
    powerAlerts,
    wifiAlerts,
    deviceAndFocusAlerts,
    externalStatusDedup,
  );
}

/// Single-source-of-truth route decision for transient hardware/connectivity
/// status events so Dynamic Island and `BarHud` never double-pop AND never go
/// silent in fullscreen or side/bottom bar layouts.
SystemStatusRoute resolveSystemStatusRoute({
  required bool activityEnabled,
  required bool islandEffectivelyVisible,
  bool panelCoversHud = false,
}) {
  if (!activityEnabled || panelCoversHud) return SystemStatusRoute.suppressed;
  if (islandEffectivelyVisible) return SystemStatusRoute.island;
  return SystemStatusRoute.topRightHud;
}

/// Detects downward 20% / 10% low-battery crossings while unplugged and 100%
/// full crossing while plugged.
BatteryThresholdEvent checkBatteryThresholdEvent({
  required int? previous,
  required int? current,
  required bool plugged,
}) {
  if (previous == null || current == null) return BatteryThresholdEvent.none;
  if (!plugged) {
    if (previous > 10 && current <= 10) return BatteryThresholdEvent.low10;
    if (previous > 20 && current <= 20) return BatteryThresholdEvent.low20;
  } else if (previous < 100 && current >= 100) {
    return BatteryThresholdEvent.full;
  }
  return BatteryThresholdEvent.none;
}

/// Classifies a BlueZ device into a semantic icon category from its BlueZ
/// `Icon` string and display name.
BluetoothDeviceCategory resolveBluetoothDeviceCategory({
  required String icon,
  required String name,
}) {
  final ic = icon.trim().toLowerCase();
  final nm = name.trim().toLowerCase();
  if (ic.contains('headphone') ||
      ic.contains('headset') ||
      nm.contains('airpods') ||
      nm.contains('buds') ||
      nm.contains('earbud') ||
      nm.contains('headphone') ||
      nm.contains('wh-1000') ||
      nm.contains('wf-1000') ||
      nm.contains('freebuds')) {
    return BluetoothDeviceCategory.headphones;
  }
  if (ic.contains('speaker') ||
      ic.contains('audio-card') ||
      nm.contains('speaker') ||
      nm.contains('homepod') ||
      nm.contains('soundlink') ||
      nm.contains('jbl')) {
    return BluetoothDeviceCategory.speaker;
  }
  if (ic.contains('mouse') ||
      nm.contains('mouse') ||
      nm.contains('mx master') ||
      nm.contains('mx anywhere') ||
      nm.contains('trackpad')) {
    return BluetoothDeviceCategory.mouse;
  }
  if (ic.contains('keyboard') ||
      nm.contains('keyboard') ||
      nm.contains('keychron') ||
      nm.contains('hhkb') ||
      nm.contains('nuphy')) {
    return BluetoothDeviceCategory.keyboard;
  }
  if (ic.contains('gaming') ||
      ic.contains('joystick') ||
      nm.contains('xbox') ||
      nm.contains('dualsense') ||
      nm.contains('dualshock') ||
      nm.contains('controller') ||
      nm.contains('gamepad') ||
      nm.contains('pro controller')) {
    return BluetoothDeviceCategory.gamepad;
  }
  if (ic.contains('phone') || nm.contains('iphone') || nm.contains('pixel')) {
    return BluetoothDeviceCategory.phone;
  }
  return BluetoothDeviceCategory.generic;
}

/// Formats Bluetooth device title with optional battery percentage using
/// natural spacing (no middle dots).
String formatBluetoothStatusTitle({
  required String name,
  int? batteryPercent,
  required String fallbackTitle,
}) {
  final clean = name.trim().isEmpty ? fallbackTitle : name.trim();
  if (batteryPercent == null || batteryPercent < 0 || batteryPercent > 100) {
    return clean;
  }
  return '$clean $batteryPercent%';
}

/// Short-window per-key debouncer suppressing rapid connect/disconnect flaps
/// (e.g. Bluetooth earbuds waking from sleep or Wi-Fi roaming hiccups).
class SystemStatusDebouncer {
  SystemStatusDebouncer({this.window = const Duration(milliseconds: 2500)});

  final Duration window;
  final Map<String, ({int timestampMs, bool connected})> _recent =
      <String, ({int timestampMs, bool connected})>{};

  /// Returns `true` when this state transition should be emitted, or `false`
  /// when the same [key] just bounced within the suppression window.
  ///
  /// Same-direction duplicates are suppressed for the full [window] (default
  /// 2.5s). For opposite-direction transitions, rapid disconnects right after a
  /// connect are suppressed for `1.2s`, while a real reconnect (`connected:
  /// true` after a disconnect) is only suppressed for `500ms` so the user is
  /// never left stuck seeing "Disconnected" after reconnecting.
  bool shouldEmit(String key, {required bool connected, required int nowMs}) {
    final norm = key.trim().toLowerCase();
    if (norm.isEmpty) return true;
    final prev = _recent[norm];
    if (_recent.length > 64) {
      _recent.removeWhere(
        (_, v) => nowMs - v.timestampMs > window.inMilliseconds * 4,
      );
    }
    if (prev == null) {
      _recent[norm] = (timestampMs: nowMs, connected: connected);
      return true;
    }
    final dt = nowMs - prev.timestampMs;
    final minGapMs = prev.connected == connected
        ? window.inMilliseconds
        : (connected ? 500 : 1200);
    if (dt < minGapMs) {
      return false;
    }
    _recent[norm] = (timestampMs: nowMs, connected: connected);
    return true;
  }

  void clear() => _recent.clear();
}

const List<String> _kBluetoothDaemonTokens = <String>[
  'blueman',
  'bluez',
  'bluetooth',
];
const List<String> _kNetworkDaemonTokens = <String>[
  'networkmanager',
  'nm-applet',
  'nm-tray',
  'network management',
];
const List<String> _kNeverSuppressTokens = <String>[
  'pair',
  'pin',
  'passkey',
  'confirm',
  'authorize',
  'auth',
  'fail',
  'error',
  'denied',
  'low battery',
  '配对',
  '密码',
  '验证',
  '失败',
  '错误',
  '电量不足',
];
const List<String> _kRoutineConnectTokens = <String>[
  'connected',
  'disconnected',
  'connection established',
  'connection deactivated',
  'offline',
  'online',
  '已连接',
  '已断开',
  '连接已建立',
  '连接已断开',
];

/// Returns `true` when an external Linux daemon notification (`blueman`,
/// `NetworkManager`, `nm-applet`) duplicates the shell's own transient status
/// alert and should be suppressed from popping a redundant banner.
///
/// Critical notifications and pairing/authentication/error alerts are NEVER
/// suppressed.
bool isDuplicateExternalSystemNotification({
  required String appName,
  required String summary,
  required String body,
  required bool isCritical,
  required bool bluetoothAlertsEnabled,
  required bool wifiAlertsEnabled,
  required bool dedupEnabled,
}) {
  if (!dedupEnabled || isCritical) return false;
  final app = appName.trim().toLowerCase();
  if (app.isEmpty) return false;
  final text = '$summary\n$body'.toLowerCase();
  for (final keep in _kNeverSuppressTokens) {
    if (text.contains(keep)) return false;
  }
  final isRoutine = _kRoutineConnectTokens.any(text.contains);
  if (!isRoutine) return false;

  if (bluetoothAlertsEnabled &&
      _kBluetoothDaemonTokens.any((t) => app.contains(t))) {
    return true;
  }
  if (wifiAlertsEnabled && _kNetworkDaemonTokens.any((t) => app.contains(t))) {
    return true;
  }
  return false;
}

/// Computes stacked vertical offsets for top-right transient surfaces in
/// strict visual order: `BarHud` -> `ShellToastHost` -> `NotificationBanner`.
({double toastOffset, double bannerOffset}) computeTopRightStackOffsets({
  required double hudHeight,
  required double toastHeight,
  double gap = 10.0,
}) {
  final safeHud = math.max(0.0, hudHeight);
  final safeToast = math.max(0.0, toastHeight);
  final toastOffset = safeHud > 0.5 ? safeHud + gap : 0.0;
  final bannerOffset =
      toastOffset + (safeToast > 0.5 ? safeToast + gap : 0.0);
  return (toastOffset: toastOffset, bannerOffset: bannerOffset);
}

/// Whether a notification banner should surface while Do Not Disturb is active.
bool shouldSurfaceBannerUnderDnd({
  required bool doNotDisturb,
  required bool isCritical,
  required bool isPinnedRule,
}) {
  if (!doNotDisturb) return true;
  return isCritical || isPinnedRule;
}

const List<String> _kCenteredNonBlockingPanelTokens = <String>[
  'omni_launcher',
  'spotlight',
  'launcher',
  'settings',
  'about',
  'dialog',
  'shortcuts',
  'wallpaper',
];

/// Returns `true` when [openPanel] occupies the top-right chrome area or an
/// immersive fullscreen overlay (Control Center, Notification Center, top-right
/// status popovers, Overview, Launchpad) and should therefore yield top-right
/// banners/toasts.
///
/// Centered surfaces such as Spotlight (`mac.omni_launcher`) and Settings do
/// NOT collide with top-right banners or the centered top Dynamic Island.
bool doesOpenPanelBlockTopRightSurface(String? openPanel) {
  final id = (openPanel ?? '').trim().toLowerCase();
  if (id.isEmpty) return false;
  for (final token in _kCenteredNonBlockingPanelTokens) {
    if (id == token || id.endsWith('.$token') || id.contains(token)) {
      return false;
    }
  }
  return true;
}

/// Returns `true` when [openPanel] already displays the live slider for a
/// volume or brightness adjustment so the Dynamic Island HUD avoids redundant
/// feedback (Spotlight, Settings, and unrelated popovers never suppress it).
bool doesOpenPanelBlockIslandHud(
  String? openPanel, {
  required bool isVolume,
  required bool isBrightness,
}) {
  final id = (openPanel ?? '').trim().toLowerCase();
  if (id.isEmpty) return false;
  if (id.contains('overview') || id.contains('launchpad')) return true;
  if (id.contains('control_center') || id == 'cc') return true;
  if (isVolume && (id == 'volume' || id.endsWith('.volume'))) return true;
  if (isBrightness && (id == 'display' || id.endsWith('.display'))) return true;
  return false;
}

/// Returns `true` only when an immersive fullscreen surface covers the top bar
/// and should suppress transient Dynamic Island status pills.
bool doesOpenPanelBlockIslandStatus(String? openPanel) {
  final id = (openPanel ?? '').trim().toLowerCase();
  if (id.isEmpty) return false;
  return id.contains('overview') || id.contains('launchpad');
}
