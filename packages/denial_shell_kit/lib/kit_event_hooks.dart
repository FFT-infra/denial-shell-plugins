import 'kit_action_registry.dart';

/// System state transitions that can fire automated [KitActionBinding] hooks.
enum KitEventTrigger {
  acPlugged,
  acUnplugged,
  lowBattery,
  darkModeOn,
  darkModeOff,
  wifiConnected,
  wifiDisconnected,
  bluetoothConnected,
  bluetoothDisconnected;

  static KitEventTrigger? tryParse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final clean = raw.trim();
    for (final v in values) {
      if (v.name == clean || v.name.toLowerCase() == clean.toLowerCase()) {
        return v;
      }
    }
    return null;
  }

  bool get supportsThreshold => this == KitEventTrigger.lowBattery;

  bool get supportsDeviceFilter =>
      this == KitEventTrigger.wifiConnected ||
      this == KitEventTrigger.bluetoothConnected ||
      this == KitEventTrigger.bluetoothDisconnected;

  String label({required bool chinese}) => switch (this) {
    KitEventTrigger.acPlugged => chinese ? '接通电源 (AC)' : 'AC Power Connected',
    KitEventTrigger.acUnplugged => chinese ? '断开电源 (电池)' : 'On Battery Power',
    KitEventTrigger.lowBattery => chinese ? '电量低于阈值' : 'Battery Low',
    KitEventTrigger.darkModeOn => chinese ? '切换为深色模式' : 'Dark Mode Enabled',
    KitEventTrigger.darkModeOff => chinese ? '切换为浅色模式' : 'Light Mode Enabled',
    KitEventTrigger.wifiConnected => chinese ? 'Wi-Fi 已连接' : 'Wi-Fi Connected',
    KitEventTrigger.wifiDisconnected =>
      chinese ? 'Wi-Fi 已断开' : 'Wi-Fi Disconnected',
    KitEventTrigger.bluetoothConnected =>
      chinese ? '蓝牙设备已连接' : 'Bluetooth Connected',
    KitEventTrigger.bluetoothDisconnected =>
      chinese ? '蓝牙设备已断开' : 'Bluetooth Disconnected',
  };
}

/// One persisted Event Automation Hook mapping a [KitEventTrigger] to a
/// [KitActionBinding].
class KitEventHookRule {
  const KitEventHookRule({
    required this.id,
    required this.trigger,
    required this.binding,
    this.enabled = true,
    this.threshold,
    this.deviceFilter,
  });

  static const int defaultLowBatteryThreshold = 25;

  final String id;
  final KitEventTrigger trigger;
  final KitActionBinding binding;
  final bool enabled;

  /// Battery percentage threshold for [KitEventTrigger.lowBattery] (`5..80`).
  final int? threshold;

  /// Optional case-insensitive substring match for Wi-Fi SSID or Bluetooth
  /// device name.
  final String? deviceFilter;

  int get effectiveThreshold =>
      (threshold ?? defaultLowBatteryThreshold).clamp(5, 80);

  String? get normalizedFilter {
    final f = deviceFilter?.trim();
    return f == null || f.isEmpty ? null : f;
  }

  bool matchesDevice(String? name) {
    final filter = normalizedFilter;
    if (filter == null) return true;
    if (name == null || name.isEmpty) return false;
    return name.toLowerCase().contains(filter.toLowerCase());
  }

  KitEventHookRule copyWith({
    String? id,
    KitEventTrigger? trigger,
    KitActionBinding? binding,
    bool? enabled,
    int? Function()? threshold,
    String? Function()? deviceFilter,
  }) => KitEventHookRule(
    id: id ?? this.id,
    trigger: trigger ?? this.trigger,
    binding: binding ?? this.binding,
    enabled: enabled ?? this.enabled,
    threshold: threshold != null ? threshold() : this.threshold,
    deviceFilter: deviceFilter != null ? deviceFilter() : this.deviceFilter,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'trigger': trigger.name,
    'binding': binding.toJson(),
    'enabled': enabled,
    if (trigger.supportsThreshold && threshold != null)
      'threshold': effectiveThreshold,
    if (trigger.supportsDeviceFilter && normalizedFilter != null)
      'deviceFilter': normalizedFilter,
  };

  static KitEventHookRule? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final trigger = KitEventTrigger.tryParse(raw['trigger'] as String?);
    final binding = KitActionBinding.fromJson(raw['binding']);
    if (id is! String || id.trim().isEmpty || trigger == null || binding.isNone) {
      return null;
    }
    final enabled = raw['enabled'] is bool ? raw['enabled'] as bool : true;
    final rawThreshold = raw['threshold'];
    final threshold = rawThreshold is num
        ? rawThreshold.round().clamp(5, 80)
        : null;
    final rawFilter = raw['deviceFilter'];
    final filter = rawFilter is String && rawFilter.trim().isNotEmpty
        ? rawFilter.trim()
        : null;
    return KitEventHookRule(
      id: id.trim(),
      trigger: trigger,
      binding: binding,
      enabled: enabled,
      threshold: threshold,
      deviceFilter: filter,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is KitEventHookRule &&
      other.id == id &&
      other.trigger == trigger &&
      other.binding == binding &&
      other.enabled == enabled &&
      other.threshold == threshold &&
      other.normalizedFilter == normalizedFilter;

  @override
  int get hashCode => Object.hash(
    id,
    trigger,
    binding,
    enabled,
    threshold,
    normalizedFilter,
  );
}

/// Immutable point-in-time snapshot of live shell state fed into
/// [KitEventHookEngine].
class KitEventSnapshot {
  const KitEventSnapshot({
    this.onAc,
    this.batteryPercent,
    this.darkMode,
    this.wifiSsid,
    this.bluetoothConnected = const <String>{},
  });

  final bool? onAc;
  final int? batteryPercent;
  final bool? darkMode;
  final String? wifiSsid;
  final Set<String> bluetoothConnected;

  String get _cleanWifi => wifiSsid?.trim() ?? '';
}

/// Pure-Dart edge-triggered evaluator for [KitEventHookRule]s.
///
/// The first [evaluate] call seeds baseline state without firing any hooks so
/// shell startup never triggers spurious actions.
class KitEventHookEngine {
  KitEventSnapshot? _last;

  bool get isSeeded => _last != null;

  void reset() {
    _last = null;
  }

  /// Evaluates [current] against the previous snapshot and returns the ordered
  /// subset of enabled [rules] whose trigger edge occurred.
  List<KitEventHookRule> evaluate(
    KitEventSnapshot current,
    List<KitEventHookRule> rules,
  ) {
    final prev = _last;
    _last = current;
    if (prev == null || rules.isEmpty) return const <KitEventHookRule>[];

    final fired = <KitEventHookRule>[];
    final prevWifi = prev._cleanWifi;
    final curWifi = current._cleanWifi;
    final addedBt = current.bluetoothConnected.difference(
      prev.bluetoothConnected,
    );
    final removedBt = prev.bluetoothConnected.difference(
      current.bluetoothConnected,
    );

    for (final rule in rules) {
      if (!rule.enabled || rule.binding.isNone) continue;
      final hit = switch (rule.trigger) {
        KitEventTrigger.acPlugged => prev.onAc == false && current.onAc == true,
        KitEventTrigger.acUnplugged =>
          prev.onAc == true && current.onAc == false,
        KitEventTrigger.lowBattery => _crossedLowBattery(
          prev,
          current,
          rule.effectiveThreshold,
        ),
        KitEventTrigger.darkModeOn =>
          prev.darkMode == false && current.darkMode == true,
        KitEventTrigger.darkModeOff =>
          prev.darkMode == true && current.darkMode == false,
        KitEventTrigger.wifiConnected =>
          curWifi.isNotEmpty &&
              curWifi != prevWifi &&
              rule.matchesDevice(curWifi),
        KitEventTrigger.wifiDisconnected =>
          prevWifi.isNotEmpty && curWifi.isEmpty,
        KitEventTrigger.bluetoothConnected =>
          addedBt.any(rule.matchesDevice),
        KitEventTrigger.bluetoothDisconnected =>
          removedBt.any(rule.matchesDevice),
      };
      if (hit) fired.add(rule);
    }
    return fired;
  }

  static bool _crossedLowBattery(
    KitEventSnapshot prev,
    KitEventSnapshot current,
    int threshold,
  ) {
    if (current.onAc == true) return false;
    final curPct = current.batteryPercent;
    if (curPct == null || curPct > threshold) return false;
    final prevPct = prev.batteryPercent;
    // Fire once when dropping from above threshold, or when unplugging AC
    // while already at/below threshold.
    final droppedAcross = prevPct != null && prevPct > threshold;
    final unpluggedWhileLow = prev.onAc == true && current.onAc == false;
    return droppedAcross || unpluggedWhileLow;
  }

  /// Returns all enabled rules matching [trigger], used for manual testing or
  /// IPC `hook <trigger>` invocations.
  static List<KitEventHookRule> rulesForTrigger(
    KitEventTrigger trigger,
    List<KitEventHookRule> rules,
  ) => <KitEventHookRule>[
    for (final rule in rules)
      if (rule.enabled && !rule.binding.isNone && rule.trigger == trigger) rule,
  ];
}
