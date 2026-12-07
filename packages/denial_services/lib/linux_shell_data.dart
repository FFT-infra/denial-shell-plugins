import 'dart:math' as math;

/// Pure-Dart parsers and formatting helpers for Linux system info, top
/// processes, DNF/Flatpak updates, and color picker conversions.
///
/// Zero Flutter imports so unit tests run directly under `dart`.

/// OS metadata parsed from `/etc/os-release`.
class OsReleaseInfo {
  const OsReleaseInfo({
    this.name = '',
    this.prettyName = '',
    this.version = '',
    this.id = '',
  });

  final String name;
  final String prettyName;
  final String version;
  final String id;

  String get displayName => prettyName.isNotEmpty
      ? prettyName
      : (name.isNotEmpty ? name : (id.isNotEmpty ? id : 'Linux'));
}

/// One process row parsed from `ps -eo pid=,pcpu=,pmem=,comm=`.
class ProcessEntry {
  const ProcessEntry({
    required this.pid,
    required this.cpuPercent,
    required this.memPercent,
    required this.command,
  });

  final int pid;
  final double cpuPercent;
  final double memPercent;
  final String command;
}

/// One pending package update from DNF or Flatpak.
class PackageUpdateEntry {
  const PackageUpdateEntry({
    required this.name,
    required this.version,
    required this.source,
  });

  final String name;
  final String version;
  final String source;
}

/// Parses whole uptime seconds from `/proc/uptime` (`<uptime> <idle>`).
int? parseUptimeSeconds(String procUptime) {
  final first = procUptime.trim().split(RegExp(r'\s+')).firstOrNull;
  if (first == null || first.isEmpty) return null;
  final parsed = double.tryParse(first);
  if (parsed == null || !parsed.isFinite || parsed < 0) return null;
  return parsed.floor();
}

/// Formats [seconds] into compact uptime text (`2d 4h 15m`, `4h 15m`, `15m`,
/// `45s`).
String formatUptime(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final days = safe ~/ 86400;
  final hours = (safe % 86400) ~/ 3600;
  final minutes = (safe % 3600) ~/ 60;
  if (days > 0) return '${days}d ${hours}h ${minutes}m';
  if (hours > 0) return '${hours}h ${minutes}m';
  if (minutes > 0) return '${minutes}m';
  return '${safe}s';
}

/// Parses `/etc/os-release` key-value pairs, stripping surrounding quotes.
OsReleaseInfo parseOsRelease(String content) {
  var name = '';
  var prettyName = '';
  var version = '';
  var id = '';
  for (final rawLine in content.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final eq = line.indexOf('=');
    if (eq <= 0) continue;
    final key = line.substring(0, eq).trim();
    var value = line.substring(eq + 1).trim();
    if (value.length >= 2 &&
        ((value.startsWith('"') && value.endsWith('"')) ||
            (value.startsWith("'") && value.endsWith("'")))) {
      value = value.substring(1, value.length - 1);
    }
    switch (key) {
      case 'NAME':
        name = value;
      case 'PRETTY_NAME':
        prettyName = value;
      case 'VERSION_ID':
        if (version.isEmpty) version = value;
      case 'VERSION':
        version = value;
      case 'ID':
        id = value;
    }
  }
  return OsReleaseInfo(
    name: name,
    prettyName: prettyName,
    version: version,
    id: id,
  );
}

/// Extracts the CPU model name from `/proc/cpuinfo` (x86 `model name` or ARM
/// `Hardware` / `Model`).
String? parseProcCpuModel(String procCpuinfo) {
  String? fallback;
  for (final rawLine in procCpuinfo.split('\n')) {
    final colon = rawLine.indexOf(':');
    if (colon <= 0) continue;
    final key = rawLine.substring(0, colon).trim().toLowerCase();
    final value = rawLine.substring(colon + 1).trim();
    if (value.isEmpty) continue;
    if (key == 'model name') return value;
    if (key == 'hardware' || key == 'model') fallback ??= value;
  }
  return fallback;
}

/// Parses `ps -eo pid=,pcpu=,pmem=,comm=` output into [ProcessEntry] rows.
List<ProcessEntry> parseTopProcesses(String psOutput, {int limit = 10}) {
  if (limit <= 0) return const <ProcessEntry>[];
  final matcher = RegExp(r'^\s*(\d+)\s+(\d+(?:\.\d+)?)\s+(\d+(?:\.\d+)?)\s+(.+)$');
  final entries = <ProcessEntry>[];
  for (final rawLine in psOutput.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    final match = matcher.firstMatch(line);
    if (match == null) continue;
    final pid = int.tryParse(match.group(1)!);
    final cpu = double.tryParse(match.group(2)!);
    final mem = double.tryParse(match.group(3)!);
    final cmd = match.group(4)!.trim();
    if (pid == null || cpu == null || mem == null || cmd.isEmpty) continue;
    entries.add(
      ProcessEntry(
        pid: pid,
        cpuPercent: cpu,
        memPercent: mem,
        command: cmd,
      ),
    );
    if (entries.length >= limit) break;
  }
  return List<ProcessEntry>.unmodifiable(entries);
}

/// Parses `dnf check-update -q` stdout lines (`<pkg>.<arch> <version> <repo>`).
List<PackageUpdateEntry> parseDnfUpdates(String stdout) {
  final entries = <PackageUpdateEntry>[];
  final whitespace = RegExp(r'\s+');
  for (final rawLine in stdout.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('Last metadata') ||
        line.startsWith('Obsoleting') ||
        line.startsWith('Security:')) {
      continue;
    }
    final cols = line.split(whitespace);
    if (cols.length < 2) continue;
    final pkgRaw = cols[0];
    final version = cols[1];
    // DNF lines have `name.arch` and a version starting with digit/epoch.
    if (!pkgRaw.contains('.') || version.isEmpty) continue;
    final name = pkgRaw.substring(0, pkgRaw.lastIndexOf('.'));
    if (name.isEmpty) continue;
    entries.add(
      PackageUpdateEntry(name: name, version: version, source: 'dnf'),
    );
  }
  return List<PackageUpdateEntry>.unmodifiable(entries);
}

/// Parses `flatpak remote-ls --updates --columns=application,version` output.
List<PackageUpdateEntry> parseFlatpakUpdates(String stdout) {
  final entries = <PackageUpdateEntry>[];
  final whitespace = RegExp(r'\s+');
  for (final rawLine in stdout.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    final cols = line.split(whitespace);
    final name = cols[0].trim();
    if (name.isEmpty || name.toLowerCase() == 'application') continue;
    final version = cols.length >= 2 ? cols[1].trim() : '';
    entries.add(
      PackageUpdateEntry(name: name, version: version, source: 'flatpak'),
    );
  }
  return List<PackageUpdateEntry>.unmodifiable(entries);
}

/// Parses `checkupdates`, `pacman -Qu`, `yay -Qua`, or `paru -Qua` output
/// (`<pkg> <old> -> <new>` or `<pkg> <ver>`).
List<PackageUpdateEntry> parsePacmanUpdates(
  String stdout, {
  String source = 'pacman',
}) {
  final entries = <PackageUpdateEntry>[];
  final ws = RegExp(r'\s+');
  for (final rawLine in stdout.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('::')) continue;
    final cols = line.split(ws);
    if (cols.length < 2) continue;
    final name = cols[0].trim();
    if (name.isEmpty) continue;
    final arrowIdx = cols.indexOf('->');
    final version = arrowIdx >= 0 && arrowIdx + 1 < cols.length
        ? cols[arrowIdx + 1].trim()
        : cols[1].trim();
    entries.add(
      PackageUpdateEntry(name: name, version: version, source: source),
    );
  }
  return List<PackageUpdateEntry>.unmodifiable(entries);
}

/// Parses `apt list --upgradable` output (`<pkg>/<suite> <new_ver> <arch> [...]`).
List<PackageUpdateEntry> parseAptUpdates(String stdout) {
  final entries = <PackageUpdateEntry>[];
  final ws = RegExp(r'\s+');
  for (final rawLine in stdout.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty ||
        line.startsWith('Listing') ||
        line.startsWith('WARNING:')) {
      continue;
    }
    final cols = line.split(ws);
    if (cols.length < 2) continue;
    final slash = cols[0].indexOf('/');
    final name = (slash > 0 ? cols[0].substring(0, slash) : cols[0]).trim();
    final version = cols[1].trim();
    if (name.isEmpty || version.isEmpty) continue;
    entries.add(PackageUpdateEntry(name: name, version: version, source: 'apt'));
  }
  return List<PackageUpdateEntry>.unmodifiable(entries);
}

/// Resolved package-manager display metadata & upgrade command for the active
/// Linux distribution.
class PackageManagerResolution {
  const PackageManagerResolution({
    required this.primaryId,
    required this.primaryLabel,
    required this.upgradeCommand,
    required this.summaryBadges,
  });

  final String primaryId;
  final String primaryLabel;
  final String upgradeCommand;
  final List<({String label, int count})> summaryBadges;
}

/// Resolves the detected Linux package manager label, summary badges, and safe
/// interactive terminal upgrade command dynamically from probe availability.
PackageManagerResolution resolveSystemPackageManager({
  required bool dnfAvailable,
  required bool archAvailable,
  required bool yayAvailable,
  required bool paruAvailable,
  required bool aptAvailable,
  required bool flatpakAvailable,
  required int dnfCount,
  required int pacmanCount,
  required int aurCount,
  required int aptCount,
  required int flatpakCount,
}) {
  final badges = <({String label, int count})>[];
  String primaryId;
  String primaryLabel;
  String baseCmd;

  if (archAvailable) {
    primaryId = paruAvailable
        ? 'paru'
        : (yayAvailable ? 'yay' : 'pacman');
    primaryLabel = paruAvailable
        ? 'Paru'
        : (yayAvailable ? 'Yay' : 'Pacman');
    baseCmd = paruAvailable
        ? 'paru -Syu'
        : (yayAvailable ? 'yay -Syu' : 'sudo pacman -Syu');
    badges.add((label: 'Pacman', count: pacmanCount));
    if (aurCount > 0 || yayAvailable || paruAvailable) {
      badges.add((label: 'AUR', count: aurCount));
    }
  } else if (dnfAvailable) {
    primaryId = 'dnf';
    primaryLabel = 'DNF';
    baseCmd = 'sudo dnf upgrade -y';
    badges.add((label: 'DNF', count: dnfCount));
  } else if (aptAvailable) {
    primaryId = 'apt';
    primaryLabel = 'APT';
    baseCmd = 'sudo apt update && sudo apt upgrade -y';
    badges.add((label: 'APT', count: aptCount));
  } else if (flatpakAvailable) {
    primaryId = 'flatpak';
    primaryLabel = 'Flatpak';
    baseCmd = 'flatpak update -y';
  } else {
    primaryId = 'system';
    primaryLabel = 'System';
    baseCmd = '';
  }

  if (flatpakAvailable) {
    badges.add((label: 'Flatpak', count: flatpakCount));
  }

  final upgradeCmd =
      (flatpakCount > 0 && primaryId != 'flatpak' && baseCmd.isNotEmpty)
      ? '$baseCmd && flatpak update -y'
      : baseCmd;

  return PackageManagerResolution(
    primaryId: primaryId,
    primaryLabel: primaryLabel,
    upgradeCommand: upgradeCmd,
    summaryBadges: List<({String label, int count})>.unmodifiable(badges),
  );
}

/// Formats an ARGB integer into `#RRGGBB` (or `#AARRGGBB` when [includeAlpha]).
String colorToHex(int argb, {bool includeAlpha = false}) {
  final a = (argb >> 24) & 0xff;
  final r = (argb >> 16) & 0xff;
  final g = (argb >> 8) & 0xff;
  final b = argb & 0xff;
  String h(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();
  return includeAlpha ? '#${h(a)}${h(r)}${h(g)}${h(b)}' : '#${h(r)}${h(g)}${h(b)}';
}

/// Formats an ARGB integer into `rgb(R, G, B)`.
String colorToRgbString(int argb) {
  final r = (argb >> 16) & 0xff;
  final g = (argb >> 8) & 0xff;
  final b = argb & 0xff;
  return 'rgb($r, $g, $b)';
}

/// Formats an ARGB integer into `hsl(H, S%, L%)`.
String colorToHslString(int argb) {
  final r = ((argb >> 16) & 0xff) / 255.0;
  final g = ((argb >> 8) & 0xff) / 255.0;
  final b = (argb & 0xff) / 255.0;

  final maxC = math.max(r, math.max(g, b));
  final minC = math.min(r, math.min(g, b));
  final l = (maxC + minC) / 2.0;
  final d = maxC - minC;

  double h = 0.0;
  double s = 0.0;
  if (d > 1e-9) {
    s = l > 0.5 ? d / (2.0 - maxC - minC) : d / (maxC + minC);
    if (maxC == r) {
      h = ((g - b) / d) + (g < b ? 6.0 : 0.0);
    } else if (maxC == g) {
      h = ((b - r) / d) + 2.0;
    } else {
      h = ((r - g) / d) + 4.0;
    }
    h *= 60.0;
  }

  final hRound = h.round() % 360;
  final sRound = (s * 100).round().clamp(0, 100);
  final lRound = (l * 100).round().clamp(0, 100);
  return 'hsl($hRound, $sRound%, $lRound%)';
}

/// Parses `#RGB`, `#RRGGBB`, or `#AARRGGBB` (with or without leading `#`) into
/// a 32-bit ARGB integer (`0xAARRGGBB`). Returns `null` when malformed.
int? parseHexColor(String hex) {
  var clean = hex.trim();
  if (clean.startsWith('#')) {
    clean = clean.substring(1);
  } else if (clean.toLowerCase().startsWith('0x')) {
    clean = clean.substring(2);
  }
  if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(clean)) return null;
  if (clean.length == 3) {
    final r = clean[0];
    final g = clean[1];
    final b = clean[2];
    clean = 'FF$r$r$g$g$b$b';
  } else if (clean.length == 6) {
    clean = 'FF$clean';
  } else if (clean.length != 8) {
    return null;
  }
  return int.tryParse(clean, radix: 16);
}
