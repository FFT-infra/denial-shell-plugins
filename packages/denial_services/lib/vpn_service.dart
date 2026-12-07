/// Pure-Dart Linux VPN probe & control service covering NetworkManager VPNs,
/// Tailscale, and standalone WireGuard interfaces strictly via `detached_run.dart`.
library;

import 'dart:convert';
import 'dart:io';

import 'detached_run.dart';

/// Descriptor for a discovered VPN tunnel or mesh connection.
class VpnConnectionInfo {
  const VpnConnectionInfo({
    required this.name,
    required this.kind,
    required this.active,
    this.detail = '',
    this.managedByNm = false,
  });

  final String name;
  final String kind;
  final bool active;
  final String detail;

  /// True when discovered from NetworkManager (`nmcli`). Standalone WireGuard
  /// interfaces (`wg show` / `/etc/wireguard/*.conf`) have `managedByNm: false`.
  final bool managedByNm;

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'kind': kind,
    'active': active,
    if (detail.isNotEmpty) 'detail': detail,
    if (managedByNm) 'managedByNm': true,
  };
}

/// Combined snapshot across NetworkManager VPN, Tailscale, and WireGuard.
class VpnSnapshot {
  const VpnSnapshot({
    this.connected = false,
    this.activeName = '',
    this.activeKind = '',
    this.connections = const <VpnConnectionInfo>[],
  });

  final bool connected;
  final String activeName;
  final String activeKind;
  final List<VpnConnectionInfo> connections;

  Map<String, Object?> toJson() => <String, Object?>{
    'connected': connected,
    'activeName': activeName,
    'activeKind': activeKind,
    'connections': <Map<String, Object?>>[
      for (final c in connections) c.toJson(),
    ],
  };
}

/// Splits a single `nmcli -t` terse-mode line on unescaped `:` delimiters,
/// properly unescaping `\:` to `:` and `\\` to `\`.
List<String> splitNmcliTerseLine(String line) {
  final parts = <String>[];
  final current = StringBuffer();
  var escaped = false;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (escaped) {
      current.write(ch);
      escaped = false;
      continue;
    }
    if (ch == r'\') {
      escaped = true;
      continue;
    }
    if (ch == ':') {
      parts.add(current.toString());
      current.clear();
      continue;
    }
    current.write(ch);
  }
  if (escaped) current.write(r'\');
  parts.add(current.toString());
  return parts;
}

/// Parses `nmcli -t -f NAME,TYPE,STATE con show` output for `vpn` & `wireguard`.
List<VpnConnectionInfo> parseNmcliVpnConnections(String stdout) {
  final out = <VpnConnectionInfo>[];
  for (final rawLine in stdout.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    final parts = splitNmcliTerseLine(line);
    if (parts.length < 3) continue;
    final name = parts[0].trim();
    final type = parts[1].trim().toLowerCase();
    final state = parts[2].trim().toLowerCase();
    if (name.isEmpty || (type != 'vpn' && type != 'wireguard')) continue;
    out.add(
      VpnConnectionInfo(
        name: name,
        kind: type == 'wireguard' ? 'wireguard' : 'nm-vpn',
        active: state == 'activated' || state == 'activating',
        detail: state,
        managedByNm: true,
      ),
    );
  }
  return out;
}

/// Parses `tailscale status --json` output.
VpnConnectionInfo? parseTailscaleStatusJson(String stdout) {
  final trimmed = stdout.trim();
  if (trimmed.isEmpty) return null;
  try {
    final decoded = jsonDecode(trimmed);
    if (decoded is! Map) return null;
    final backend = decoded['BackendState']?.toString() ?? '';
    final self = decoded['Self'] is Map ? decoded['Self'] as Map : null;
    final hostName = self?['HostName']?.toString() ?? 'Tailscale';
    final ips = self?['TailscaleIPs'] is List
        ? (self!['TailscaleIPs'] as List)
        : const <Object?>[];
    final ip = ips.isNotEmpty ? ips.first.toString() : '';
    final online = backend == 'Running';
    return VpnConnectionInfo(
      name: hostName.isEmpty ? 'tailscale' : hostName,
      kind: 'tailscale',
      active: online,
      detail: ip.isNotEmpty ? ip : backend,
    );
  } on FormatException {
    return null;
  }
}

/// Parses `ip -o link show type wireguard` lines.
List<VpnConnectionInfo> parseWireGuardLinkOutput(String stdout) {
  final out = <VpnConnectionInfo>[];
  final re = RegExp(r'^\d+:\s+([^:@]+)[@:]?.*state\s+(\S+)');
  for (final rawLine in stdout.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    final m = re.firstMatch(line);
    if (m == null) continue;
    final ifName = m.group(1)?.trim() ?? '';
    final linkState = (m.group(2) ?? '').toUpperCase();
    if (ifName.isEmpty) continue;
    out.add(
      VpnConnectionInfo(
        name: ifName,
        kind: 'wireguard',
        active: linkState == 'UP' || linkState == 'UNKNOWN',
        detail: linkState,
      ),
    );
  }
  return out;
}

/// Parses `wg show interfaces` output combined with optional `/etc/wireguard`
/// profile names (without `.conf` suffix) into standalone WireGuard entries.
List<VpnConnectionInfo> parseWireGuardShowOutput(
  String interfacesStdout, {
  Iterable<String> configNames = const <String>[],
}) {
  final activeNames = <String>{
    for (final token in interfacesStdout.trim().split(RegExp(r'\s+')))
      if (token.trim().isNotEmpty) token.trim(),
  };
  final allNames = <String>{
    ...activeNames,
    for (final cfg in configNames)
      if (cfg.trim().isNotEmpty) cfg.trim(),
  };
  return <VpnConnectionInfo>[
    for (final name in allNames)
      VpnConnectionInfo(
        name: name,
        kind: 'wireguard',
        active: activeNames.contains(name),
        detail: activeNames.contains(name) ? 'wg active' : 'wg-quick config',
      ),
  ];
}

/// Discovers standalone `/etc/wireguard/*.conf` profile names when readable.
List<String> discoverWireGuardConfigNames({Directory? configDir}) {
  final dir = configDir ?? Directory('/etc/wireguard');
  if (!dir.existsSync()) return const <String>[];
  final names = <String>[];
  try {
    for (final entity in dir.listSync(followLinks: false)) {
      if (entity is! File) continue;
      final base = entity.uri.pathSegments.last;
      if (!base.endsWith('.conf')) continue;
      final stem = base.substring(0, base.length - 5).trim();
      if (_isSafeWireGuardInterface(stem)) names.add(stem);
    }
  } on FileSystemException {
    // `/etc/wireguard` is often root-only (0700); skip silently when unreadable.
  }
  names.sort();
  return names;
}

/// Probes active VPN / Tailscale / standalone WireGuard tunnels safely.
Future<VpnSnapshot> probeVpnStatus({Directory? wireGuardConfigDir}) async {
  final (nmRes, tsRes, wgShowRes, wgLinkRes) = await (
    runDetached(
      'nmcli',
      const <String>['-t', '-f', 'NAME,TYPE,STATE', 'con', 'show'],
      timeout: const Duration(milliseconds: 1200),
      maxOutputBytes: 64 * 1024,
    ),
    runDetached(
      'tailscale',
      const <String>['status', '--json'],
      timeout: const Duration(milliseconds: 1200),
      maxOutputBytes: 128 * 1024,
    ),
    runDetached(
      'wg',
      const <String>['show', 'interfaces'],
      timeout: const Duration(milliseconds: 1000),
      maxOutputBytes: 16 * 1024,
    ),
    runDetached(
      'ip',
      const <String>['-o', 'link', 'show', 'type', 'wireguard'],
      timeout: const Duration(milliseconds: 1000),
      maxOutputBytes: 32 * 1024,
    ),
  ).wait;

  final list = <VpnConnectionInfo>[];
  final seenKeys = <String>{};
  void addUnique(VpnConnectionInfo info) {
    if (seenKeys.add('${info.kind}:${info.name}')) {
      list.add(info);
    }
  }

  if (nmRes.exitCode == 0) {
    for (final c in parseNmcliVpnConnections(nmRes.stdout)) {
      addUnique(c);
    }
  }
  if (tsRes.exitCode == 0) {
    final ts = parseTailscaleStatusJson(tsRes.stdout);
    if (ts != null) addUnique(ts);
  }
  final cfgNames = discoverWireGuardConfigNames(configDir: wireGuardConfigDir);
  if (wgShowRes.exitCode == 0 || cfgNames.isNotEmpty) {
    final wgItems = parseWireGuardShowOutput(
      wgShowRes.exitCode == 0 ? wgShowRes.stdout : '',
      configNames: cfgNames,
    );
    for (final wg in wgItems) {
      addUnique(wg);
    }
  }
  if (wgLinkRes.exitCode == 0) {
    for (final wg in parseWireGuardLinkOutput(wgLinkRes.stdout)) {
      addUnique(wg);
    }
  }

  final active = list.where((c) => c.active).firstOrNull;
  return VpnSnapshot(
    connected: active != null,
    activeName: active?.name ?? '',
    activeKind: active?.kind ?? '',
    connections: List<VpnConnectionInfo>.unmodifiable(list),
  );
}

bool _isSafeVpnName(String raw) =>
    raw.isNotEmpty &&
    !raw.startsWith('-') &&
    !raw.contains('\x00') &&
    !RegExp(r'[\r\n]').hasMatch(raw);

bool _isSafeWireGuardInterface(String raw) =>
    raw.isNotEmpty &&
    raw.length <= 15 &&
    RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(raw) &&
    !raw.startsWith('-');

/// Runner signature for pure-Dart unit testing of VPN connect/disconnect routing.
typedef VpnCommandRunner =
    Future<DetachedResult> Function(
      String program,
      List<String> arguments, {
      Duration? timeout,
    });

Future<DetachedResult> _defaultVpnRunner(
  String program,
  List<String> arguments, {
  Duration? timeout,
}) => runDetached(program, arguments, timeout: timeout);

/// Connects a named NetworkManager VPN, Tailscale, or standalone WireGuard profile.
Future<bool> connectVpnProfile({
  String name = '',
  String kind = '',
  bool managedByNm = false,
  VpnCommandRunner? runner,
}) async {
  final exec = runner ?? _defaultVpnRunner;
  if (kind == 'tailscale' || name.toLowerCase() == 'tailscale') {
    return (await exec(
      'tailscale',
      const <String>['up'],
      timeout: const Duration(seconds: 8),
    )).exitCode == 0;
  }
  final clean = name.trim();
  if (!_isSafeVpnName(clean)) return false;
  if (kind == 'wireguard' && !managedByNm) {
    final nm = await exec(
      'nmcli',
      <String>['con', 'up', clean],
      timeout: const Duration(seconds: 8),
    );
    if (nm.exitCode == 0) return true;
    if (!_isSafeWireGuardInterface(clean)) return false;
    final wg = await exec(
      'wg-quick',
      <String>['up', clean],
      timeout: const Duration(seconds: 10),
    );
    if (wg.exitCode == 0) return true;
    final pk = await exec(
      'pkexec',
      <String>['wg-quick', 'up', clean],
      timeout: const Duration(seconds: 15),
    );
    return pk.exitCode == 0;
  }
  return (await exec(
    'nmcli',
    <String>['con', 'up', clean],
    timeout: const Duration(seconds: 10),
  )).exitCode == 0;
}

/// Disconnects a named NetworkManager VPN, Tailscale, or standalone WireGuard profile.
Future<bool> disconnectVpnProfile({
  String name = '',
  String kind = '',
  bool managedByNm = false,
  VpnCommandRunner? runner,
}) async {
  final exec = runner ?? _defaultVpnRunner;
  if (kind == 'tailscale' || name.toLowerCase() == 'tailscale') {
    return (await exec(
      'tailscale',
      const <String>['down'],
      timeout: const Duration(seconds: 8),
    )).exitCode == 0;
  }
  final clean = name.trim();
  if (!_isSafeVpnName(clean)) return false;
  if (kind == 'wireguard' && !managedByNm) {
    final nm = await exec(
      'nmcli',
      <String>['con', 'down', clean],
      timeout: const Duration(seconds: 8),
    );
    if (nm.exitCode == 0) return true;
    if (!_isSafeWireGuardInterface(clean)) return false;
    final wg = await exec(
      'wg-quick',
      <String>['down', clean],
      timeout: const Duration(seconds: 10),
    );
    if (wg.exitCode == 0) return true;
    final pk = await exec(
      'pkexec',
      <String>['wg-quick', 'down', clean],
      timeout: const Duration(seconds: 15),
    );
    return pk.exitCode == 0;
  }
  return (await exec(
    'nmcli',
    <String>['con', 'down', clean],
    timeout: const Duration(seconds: 10),
  )).exitCode == 0;
}
