import 'package:denial_shell_kit/kit_action_registry.dart';
import 'package:denial_shell_kit/kit_event_hooks.dart';

void _expect(bool ok, String message) {
  if (!ok) throw StateError('FAIL: $message');
}

void main() {
  final rules = <KitEventHookRule>[
    const KitEventHookRule(
      id: 'ac-perf',
      trigger: KitEventTrigger.acPlugged,
      binding: KitActionBinding(actionId: 'system.power_performance'),
    ),
    const KitEventHookRule(
      id: 'bat-bal',
      trigger: KitEventTrigger.acUnplugged,
      binding: KitActionBinding(actionId: 'system.power_balanced'),
    ),
    const KitEventHookRule(
      id: 'low-saver',
      trigger: KitEventTrigger.lowBattery,
      threshold: 25,
      binding: KitActionBinding(actionId: 'system.power_saver'),
    ),
    const KitEventHookRule(
      id: 'bt-music',
      trigger: KitEventTrigger.bluetoothConnected,
      deviceFilter: 'AirPods',
      binding: KitActionBinding(
        actionId: 'custom.command',
        arg: 'spotify',
      ),
    ),
    const KitEventHookRule(
      id: 'dark-hook',
      trigger: KitEventTrigger.darkModeOn,
      binding: KitActionBinding(actionId: 'system.night_light'),
    ),
    const KitEventHookRule(
      id: 'disabled-rule',
      trigger: KitEventTrigger.acPlugged,
      enabled: false,
      binding: KitActionBinding(actionId: 'system.dnd'),
    ),
  ];

  // 1. JSON serialization roundtrip.
  for (final r in rules) {
    final parsed = KitEventHookRule.fromJson(r.toJson());
    _expect(parsed == r, 'roundtrip rule ${r.id}');
  }

  // 2. First evaluation seeds baseline and fires nothing.
  final engine = KitEventHookEngine();
  final seedFired = engine.evaluate(
    const KitEventSnapshot(
      onAc: false,
      batteryPercent: 40,
      darkMode: false,
      wifiSsid: 'Home',
      bluetoothConnected: <String>{},
    ),
    rules,
  );
  _expect(engine.isSeeded, 'engine seeded');
  _expect(seedFired.isEmpty, 'seed must not fire any hooks');

  // 3. AC plug fires only enabled acPlugged rule.
  final acFired = engine.evaluate(
    const KitEventSnapshot(
      onAc: true,
      batteryPercent: 40,
      darkMode: false,
      wifiSsid: 'Home',
      bluetoothConnected: <String>{},
    ),
    rules,
  );
  _expect(acFired.length == 1 && acFired.first.id == 'ac-perf', 'acPlugged');

  // 4. Unplugging at 40% fires acUnplugged, not lowBattery.
  final unplugFired = engine.evaluate(
    const KitEventSnapshot(
      onAc: false,
      batteryPercent: 40,
      darkMode: false,
      wifiSsid: 'Home',
      bluetoothConnected: <String>{},
    ),
    rules,
  );
  _expect(
    unplugFired.length == 1 && unplugFired.first.id == 'bat-bal',
    'acUnplugged',
  );

  // 5. Crossing battery threshold 26 -> 25 fires lowBattery once; 25 -> 24 does NOT refire.
  engine.evaluate(
    const KitEventSnapshot(onAc: false, batteryPercent: 26, darkMode: false),
    rules,
  );
  final low1 = engine.evaluate(
    const KitEventSnapshot(onAc: false, batteryPercent: 25, darkMode: false),
    rules,
  );
  _expect(low1.length == 1 && low1.first.id == 'low-saver', 'lowBattery edge');
  final low2 = engine.evaluate(
    const KitEventSnapshot(onAc: false, batteryPercent: 24, darkMode: false),
    rules,
  );
  _expect(low2.isEmpty, 'lowBattery must not refire continuously');

  // 6. Bluetooth device filter matches case-insensitively.
  final btOther = engine.evaluate(
    const KitEventSnapshot(
      onAc: false,
      batteryPercent: 24,
      darkMode: false,
      bluetoothConnected: <String>{'MX Master 3'},
    ),
    rules,
  );
  _expect(btOther.isEmpty, 'non-matching BT device ignored');

  final btMatch = engine.evaluate(
    const KitEventSnapshot(
      onAc: false,
      batteryPercent: 24,
      darkMode: true,
      bluetoothConnected: <String>{'MX Master 3', 'airpods pro'},
    ),
    rules,
  );
  _expect(
    btMatch.map((r) => r.id).toSet().containsAll(<String>{
          'bt-music',
          'dark-hook',
        }) &&
        btMatch.length == 2,
    'BT filter + darkModeOn fired together',
  );
}
