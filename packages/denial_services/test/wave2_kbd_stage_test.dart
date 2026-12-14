import 'dart:convert';
import 'dart:io';

import 'package:denial_services/kbd_backlight.dart';
import 'package:denial_services/macos_control_bridge.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('Assertion failed: $message');
  }
}

Future<void> main() async {
  // 1. KbdBacklightService sysfs discovery & brightnessctl invocation
  final tmp = await Directory.systemTemp.createTemp('denial_wave2_');
  try {
    final ledsDir = Directory('${tmp.path}/leds');
    final kbdDir = Directory('${ledsDir.path}/nanosic::kbd_backlight');
    await kbdDir.create(recursive: true);
    await File('${kbdDir.path}/brightness').writeAsString('40\n');
    await File('${kbdDir.path}/max_brightness').writeAsString('100\n');

    final calls = <(String, List<String>)>[];
    final service = KbdBacklightService(
      sysfsLedsDir: ledsDir.path,
      runner: (prog, args) async {
        calls.add((prog, args));
        return (exitCode: 0, stdout: '');
      },
    );
    final snap = await service.probe();
    _expect(snap.available, 'discovers nanosic::kbd_backlight');
    _expect(snap.deviceName == 'nanosic::kbd_backlight', 'exact device name');
    _expect((snap.level - 0.4).abs() < 0.001, 'level is 0.4');
    _expect(snap.percent == 40, 'percent is 40');

    final ok = await service.setLevel(0.75, deviceName: snap.deviceName);
    _expect(ok, 'setLevel succeeds via runner');
    _expect(calls.length == 1, 'invoked runner once');
    _expect(
      calls.first.$1 == 'brightnessctl' &&
          calls.first.$2.join(' ') == '-d nanosic::kbd_backlight set 75%',
      'exact brightnessctl command',
    );

    // 2. StageManagerBridge JSON persistence + live .debug channel
    final cfgRoot = '${tmp.path}/cfg';
    final bridge = StageManagerBridge(configRoot: cfgRoot);
    _expect(!(await bridge.readEnabled()), 'defaults to false when missing');
    final dbg = bridge.debugCommandFile!;
    await dbg.parent.create(recursive: true);
    await dbg.writeAsString('');

    final wrote = await bridge.setEnabled(true);
    _expect(wrote, 'setEnabled(true) succeeds');
    _expect(await bridge.readEnabled(), 'readEnabled returns true');
    _expect(dbg.readAsStringSync().trim() == 'on', 'wrote live debug on');

    await bridge.setEnabled(false);
    _expect(!(await bridge.readEnabled()), 'readEnabled returns false');
    _expect(dbg.readAsStringSync().trim() == 'off', 'wrote live debug off');

    final raw = jsonDecode(bridge.stateFile!.readAsStringSync()) as Map;
    _expect(raw['enabled'] == false && raw['schema'] == 1, 'valid JSON schema');
  } finally {
    await tmp.delete(recursive: true);
  }

  print('wave2_kbd_stage_test: ALL PASSED');
}
