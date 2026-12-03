import 'dart:io';

import 'package:denial_services/about_system_info.dart';

void main() {
  // 1. Verbatim fastfetch JSON parsing (keeps "(Container Image)" verbatim).
  const sample = '''
[
  {
    "type": "OS",
    "result": {
      "name": "Fedora Linux",
      "prettyName": "Fedora Linux 44 (Container Image)"
    }
  },
  {
    "type": "Host",
    "result": {
      "name": "Example Workstation",
      "version": ""
    }
  },
  {
    "type": "Kernel",
    "result": {
      "architecture": "x86_64",
      "release": "6.12.0-generic"
    }
  },
  {
    "type": "CPU",
    "result": {
      "cpu": "OctaCore Processor",
      "vendor": "ExampleVendor",
      "cores": {"logical": 8},
      "frequency": {"max": 3600}
    }
  },
  {
    "type": "GPU",
    "result": [
      {
        "driver": "Mesa 25.0.0",
        "name": "Example Integrated GPU",
        "type": "Integrated"
      }
    ]
  },
  {
    "type": "Memory",
    "result": {
      "total": 12006494208,
      "used": 5821300736
    }
  },
  {
    "type": "Disk",
    "result": [
      {
        "bytes": {"total": 121471217664, "used": 121271902208},
        "filesystem": "f2fs",
        "mountpoint": "/"
      }
    ]
  },
  {
    "type": "Display",
    "result": [
      {
        "output": {"width": 3048, "height": 2032, "refreshRate": 120}
      }
    ]
  },
  {
    "type": "Uptime",
    "result": {"uptime": 3180000}
  },
  {
    "type": "Shell",
    "result": {"processName": "zsh", "version": "5.9"}
  }
]
''';

  final parsed = parseFastfetchJson(
    sample,
    fallback: const AboutSystemData(
      model: 'Fallback',
      subtitle: 'workstation',
      chassis: AboutDeviceChassis.desktop,
      chip: '',
      gpu: '',
      memory: '',
      disk: '',
      display: '',
      os: '',
      kernel: '',
      host: 'workstation',
      uptime: '',
      shell: '',
    ),
  );
  _expect(parsed != null, 'parses fastfetch json cleanly');
  _expect(
    parsed!.os == 'Fedora Linux 44 (Container Image)',
    'keeps OS prettyName verbatim including Container Image',
  );
  _expect(
    parsed.model == 'Example Workstation',
    'parses host model name',
  );
  _expect(
    parsed.chip.contains('ExampleVendor OctaCore Processor') &&
        parsed.chip.contains('8 cores'),
    'formats CPU vendor, chip, and core count',
  );
  _expect(
    parsed.gpu.contains('Example Integrated GPU') &&
        parsed.gpu.contains('Mesa 25.0.0'),
    'formats GPU and Mesa driver',
  );
  _expect(parsed.display == '3048×2032 @ 120Hz', 'formats display resolution & Hz');
  _expect(parsed.disk.contains('(f2fs)'), 'formats root disk and filesystem');
  _expect(parsed.uptime == '53m', 'formats uptime cleanly');
  _expect(parsed.shell == 'zsh 5.9', 'formats shell name & version');

  // 2. Device chassis heuristic (desktop, laptop, tablet, mini).
  _expect(
    detectDeviceChassis(dmiChassisType: '3') == AboutDeviceChassis.desktop,
    'detects desktop from SMBIOS chassis code 3',
  );
  _expect(
    detectDeviceChassis(model: 'Example Tablet Pad') ==
        AboutDeviceChassis.tablet,
    'detects tablet chassis from Pad name',
  );
  _expect(
    detectDeviceChassis(dmiChassisType: '10') == AboutDeviceChassis.laptop,
    'detects laptop from SMBIOS chassis code',
  );
  _expect(
    detectDeviceChassis(model: 'Mac mini') == AboutDeviceChassis.mini,
    'detects mini chassis from model name',
  );
  _expect(
    parseFastfetchJson('not json') == null,
    'invalid JSON safely returns null',
  );

  stdout.writeln('All about system info tests passed.');
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}
