/// Pure-Dart Linux VPN probe & control service covering NetworkManager VPNs,
/// Tailscale, and WireGuard interfaces strictly via `detached_run.dart`.
library;

import 'dart:convert';

import 'detached_run.dart';

/// Descriptor for a discovered VPN tunnel or mesh connection.
class VpnConnectionInfo {
  const VpnConnectionInfo({
    required this.name,
    required this.kind,
    required this.active,
    this.detail = '',
  });

  final String name;
  final String kind;
  final bool active;
  final String detail;

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'kind': kind,
    'active': active,
    if (detail.isNotEmpty) 'detail': detail,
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

/// Parses `nmcli -t -f NAME,TYPE,STATE con show` output for `vpn` & `wireguard`.
List<VpnConnectionInfo> parseNmcliVpnConnections(String stdout) {
  final out = <VpnConnectionInfo>[];
  for (final rawLine in stdout.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    final parts = line.split(':');
    if (parts.length < 3) continue;
    final name = parts[0].trim();
    final type = parts[1].trim().toLowerCase();
    final state = parts[2].trim().toLowerCase();
    if (type != 'vpn' && type != 'wireguard') continue;
    out.add(
      VpnConnectionInfo(
        name: name,
        kind: type == 'wireguard' ? 'wireguard' : 'nm-vpn',
        active: state == 'activated' || state == 'activating',
        detail: state,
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

/// Probes active VPN / Tailscale / WireGuard tunnels safely.
Future<VpnSnapshot> probeVpnStatus() async {
  final (nmRes, tsRes, wgRes) = await (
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
      'ip',
      const <String>['-o', 'link', 'show', 'type', 'wireguard'],
      timeout: const Duration(milliseconds: 1000),
      maxOutputBytes: 32 * 1024,
    ),
  ).wait;

  final list = <VpnConnectionInfo>[];
  final seenNames = <String>{};
  void addUnique(VpnConnectionInfo info) {
    if (seenNames.add('${info.kind}:${info.name}')) {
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
  if (wgRes.exitCode == 0) {
    for (final wg in parseWireGuardLinkOutput(wgRes.stdout)) {
      if (!seenNames.contains('wireguard:${wg.name}')) addUnique(wg);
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

/// Connects a named NetworkManager VPN/WireGuard profile or starts Tailscale.
Future<bool> connectVpnProfile({String name = '', String kind = ''}) async {
  if (kind == 'tailscale' || name.toLowerCase() == 'tailscale') {
    return (await runDetached(
      'tailscale',
      const <String>['up'],
      timeout: const Duration(seconds: 8),
    )).exitCode == 0;
  }
  final clean = name.trim();
  if (!_isSafeVpnName(clean)) return false;
  return (await runDetached(
    'nmcli',
    <String>['con', 'up', clean],
    timeout: const Duration(seconds: 10),
  )).exitCode == 0;
}

/// Disconnects a named NetworkManager VPN/WireGuard profile or stops Tailscale.
Future<bool> disconnectVpnProfile({String name = '', String kind = ''}) async {
  if (kind == 'tailscale' || name.toLowerCase() == 'tailscale') {
    return (await runDetached(
      'tailscale',
      const <String>['down'],
      timeout: const Duration(seconds: 8),
    )).exitCode == 0;
  }
  final clean = name.trim();
  if (!_isSafeVpnName(clean)) return false;
  return (await runDetached(
    'nmcli',
    <String>['con', 'down', clean],
    timeout: const Duration(seconds: 10),
  )).exitCode == 0;
}
