import 'package:denial_shell_kit/kit_device_usage.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('FAIL: $message');
  }
}

void main() {
  // 1b. Canonical pactl JSON mic user parser filters meters & plumbing daemons.
  final micJsonUsers = KitDeviceUsage.parsePactlSourceOutputsJson(
    '[{"properties":{"application.name":"Firefox"}},'
    '{"properties":{"application.name":"pipewire"}},'
    '{"properties":{"application.name":"Volume Control",'
    '"application.id":"org.PulseAudio.pavucontrol"}},'
    '{"properties":{"media.name":"Peak detect","application.name":"OBS"}},'
    '{"properties":{"stream.monitor":"true","application.name":"Monitor"}},'
    '{"properties":{"application.process.binary":"arecord"}}]',
  );
  _expect(
    micJsonUsers.join(',') == 'Firefox,arecord',
    'pactl JSON mic parser filters plumbing daemons, peak meters & monitors',
  );

  // 1. PipeWire dump parsing (running camera, mic, desktop audio, ignores idle).
  const pwSample = '''
[
  {
    "id": 42,
    "type": "PipeWire:Interface:Node",
    "info": {
      "state": "running",
      "props": {
        "media.class": "Stream/Input/Audio",
        "application.name": "Chromium",
        "application.process.binary": "chrome",
        "application.process.id": 1234
      }
    }
  },
  {
    "id": 43,
    "type": "PipeWire:Interface:Node",
    "info": {
      "state": "running",
      "props": {
        "media.class": "Stream/Input/Audio",
        "stream.capture.sink": true,
        "application.name": "OBS Studio",
        "application.process.binary": "obs",
        "application.process.id": 5678
      }
    }
  },
  {
    "id": 44,
    "type": "PipeWire:Interface:Node",
    "info": {
      "state": "running",
      "props": {
        "media.class": "Stream/Input/Video",
        "application.name": "Cheese",
        "application.process.binary": "cheese",
        "application.process.id": 9101
      }
    }
  },
  {
    "id": 45,
    "type": "PipeWire:Interface:Node",
    "info": {
      "state": "suspended",
      "props": {
        "media.class": "Stream/Input/Audio",
        "application.name": "IdleApp",
        "application.process.id": 9999
      }
    }
  }
]
''';
  final pwUses = KitDeviceUsage.parsePipeWireDump(pwSample);
  _expect(pwUses.length == 3, 'should find 3 running capture streams');
  _expect(
    pwUses.any(
      (u) =>
          u.kind == KitDeviceUseKind.microphone &&
          u.name == 'Chromium' &&
          u.pid == 1234,
    ),
    'should detect Chromium microphone capture',
  );
  _expect(
    pwUses.any(
      (u) =>
          u.kind == KitDeviceUseKind.systemAudio && u.name == 'OBS Studio',
    ),
    'should detect OBS desktop audio capture',
  );
  _expect(
    pwUses.any(
      (u) => u.kind == KitDeviceUseKind.camera && u.name == 'Cheese',
    ),
    'should detect Cheese camera capture',
  );

  // 2. pactl source-outputs fallback parsing (skips corked streams).
  const paSample = '''
Source Output #11
	Corked: no
	Properties:
		application.name = "Zoom"
		application.process.binary = "zoom"
		application.process.id = "2222"
Source Output #12
	Corked: yes
	Properties:
		application.name = "PausedApp"
		application.process.id = "3333"
''';
  final paUses = KitDeviceUsage.parsePactlSourceOutputs(paSample);
  _expect(
    paUses.length == 1 &&
        paUses.first.name == 'Zoom' &&
        paUses.first.pid == 2222,
    'pactl parser should return uncorked Zoom stream only',
  );
}
