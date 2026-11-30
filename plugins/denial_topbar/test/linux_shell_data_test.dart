import 'dart:io';

import 'package:denial_topbar/src/linux_shell_data.dart';

void main() {
  _testUptime();
  _testOsReleaseAndCpuModel();
  _testTopProcesses();
  _testUpdatesParsers();
  _testColorConversions();
  stdout.writeln('All Linux shell data tests passed.');
}

void _testUptime() {
  _expect(parseUptimeSeconds('195324.42 750123.10\n') == 195324, 'uptime seconds');
  _expect(parseUptimeSeconds('bad') == null, 'rejects invalid uptime');
  _expect(formatUptime(45) == '45s', 'seconds format');
  _expect(formatUptime(15 * 60) == '15m', 'minutes format');
  _expect(formatUptime(4 * 3600 + 15 * 60) == '4h 15m', 'hours+minutes format');
  _expect(
    formatUptime(2 * 86400 + 4 * 3600 + 15 * 60) == '2d 4h 15m',
    'days+hours+minutes format',
  );
}

void _testOsReleaseAndCpuModel() {
  const osRelease = '''
# Comment line
NAME="Fedora Linux"
VERSION="42 (Workstation Edition)"
ID=fedora
VERSION_ID=42
PRETTY_NAME="Fedora Linux 42 (Workstation Edition)"
''';
  final info = parseOsRelease(osRelease);
  _expect(info.name == 'Fedora Linux', 'parses NAME');
  _expect(
    info.prettyName == 'Fedora Linux 42 (Workstation Edition)',
    'parses PRETTY_NAME',
  );
  _expect(info.id == 'fedora', 'parses ID');
  _expect(
    info.displayName == 'Fedora Linux 42 (Workstation Edition)',
    'prefers PRETTY_NAME',
  );

  const cpuinfo = '''
processor\t: 0
vendor_id\t: AuthenticAMD
model name\t: AMD Ryzen 9 7950X 16-Core Processor
''';
  _expect(
    parseProcCpuModel(cpuinfo) == 'AMD Ryzen 9 7950X 16-Core Processor',
    'parses x86 model name',
  );
  const armCpuinfo = '''
processor\t: 0
Hardware\t: Qualcomm Snapdragon 8 Gen 3
''';
  _expect(
    parseProcCpuModel(armCpuinfo) == 'Qualcomm Snapdragon 8 Gen 3',
    'parses ARM Hardware fallback',
  );
}

void _testTopProcesses() {
  const psOutput = '''
 1234 42.5  3.2 firefox
 5678 12.0 18.4 denial-shell
 9012  1.2  0.5 pipewire-pulse
''';
  final rows = parseTopProcesses(psOutput, limit: 2);
  _expect(rows.length == 2, 'caps rows at limit');
  _expect(rows[0].pid == 1234 && rows[0].cpuPercent == 42.5, 'parses pid & cpu');
  _expect(rows[1].memPercent == 18.4 && rows[1].command == 'denial-shell', 'parses mem & cmd');
}

void _testUpdatesParsers() {
  const dnfOutput = '''
Last metadata expiration check: 0:12:34 ago.

mesa-dri-drivers.aarch64         25.0.2-1.fc42           updates
kernel-core.aarch64              6.14.3-300.fc42         updates
Obsoleting Packages
''';
  final dnf = parseDnfUpdates(dnfOutput);
  _expect(dnf.length == 2, 'parses DNF updates and skips headers');
  _expect(
    dnf[0].name == 'mesa-dri-drivers' &&
        dnf[0].version == '25.0.2-1.fc42' &&
        dnf[0].source == 'dnf',
    'strips arch suffix on DNF package',
  );

  const flatpakOutput = '''
Application\tVersion
org.mozilla.firefox\t137.0.2
org.gnome.Calculator\t48.0
''';
  final fp = parseFlatpakUpdates(flatpakOutput);
  _expect(fp.length == 2, 'parses Flatpak updates');
  _expect(
    fp[0].name == 'org.mozilla.firefox' &&
        fp[0].version == '137.0.2' &&
        fp[0].source == 'flatpak',
    'parses Flatpak id and version',
  );
}

void _testColorConversions() {
  const orange = 0xFFFF8000;
  _expect(colorToHex(orange) == '#FF8000', 'colorToHex #RRGGBB');
  _expect(
    colorToHex(0x80FF8000, includeAlpha: true) == '#80FF8000',
    'colorToHex #AARRGGBB',
  );
  _expect(colorToRgbString(orange) == 'rgb(255, 128, 0)', 'colorToRgbString');
  _expect(colorToHslString(0xFFFF0000) == 'hsl(0, 100%, 50%)', 'pure red HSL');
  _expect(colorToHslString(0xFF00FF00) == 'hsl(120, 100%, 50%)', 'pure green HSL');
  _expect(colorToHslString(0xFF808080) == 'hsl(0, 0%, 50%)', 'grey HSL');

  _expect(parseHexColor('#FF8000') == 0xFFFF8000, 'parses #RRGGBB');
  _expect(parseHexColor('f80') == 0xFFFF8800, 'parses 3-digit hex');
  _expect(parseHexColor('#80ff8000') == 0x80FF8000, 'parses #AARRGGBB');
  _expect(parseHexColor('not-hex') == null, 'rejects malformed hex');
  _expect(parseHexColor('#12345') == null, 'rejects invalid length hex');
}

void _expect(bool condition, String message) {
  if (!condition) {
    stderr.writeln('FAILED: $message');
    exit(1);
  }
}
