/// Pure-Dart SSRF, IPv4/IPv6 obfuscation, DNS resolution, and cross-origin
/// redirect header guards for QuickJS script HTTP clients and declarative
/// HTTP `dataSources`.
library;

import 'dart:io';

import 'script_permissions_store.dart';

/// Async DNS lookup signature injectable for pure-Dart SSRF unit tests.
typedef ScriptHostDnsLookup = Future<List<InternetAddress>> Function(String host);

String _normalizeHost(String rawHost) {
  var host = rawHost.trim().toLowerCase();
  if (host.startsWith('[') && host.endsWith(']') && host.length > 2) {
    host = host.substring(1, host.length - 1);
  }
  while (host.endsWith('.')) {
    host = host.substring(0, host.length - 1);
  }
  final zoneIdx = host.indexOf('%');
  if (zoneIdx > 0) host = host.substring(0, zoneIdx);
  return host;
}

const Set<String> _blockedMetadataHosts = <String>{
  'metadata.google.internal',
  'metadata.goog',
  'metadata',
  'instance-data',
  '169.254.169.254',
  'fd00:ec2::254',
};

bool _isIpv4LinkLocalOrMetadata(List<int> b) =>
    b.length == 4 && b[0] == 169 && b[1] == 254;

bool _isIpv4Loopback(List<int> b) =>
    b.length == 4 &&
    (b[0] == 127 || (b[0] == 0 && b[1] == 0 && b[2] == 0 && b[3] == 0));

List<int>? _ipv4EmbeddedFromIpv6(List<int> b) {
  if (b.length != 16) return null;
  var zeros0to9 = true;
  for (var i = 0; i < 10; i++) {
    if (b[i] != 0) {
      zeros0to9 = false;
      break;
    }
  }
  if (zeros0to9) {
    // IPv4-mapped IPv6 (::ffff:a.b.c.d)
    if (b[10] == 0xff && b[11] == 0xff) {
      return b.sublist(12, 16);
    }
    // IPv4-compatible IPv6 (::a.b.c.d, excluding :: and ::1)
    if (b[10] == 0 && b[11] == 0) {
      final isUnspecOrLoop =
          b[12] == 0 && b[13] == 0 && b[14] == 0 && (b[15] == 0 || b[15] == 1);
      if (!isUnspecOrLoop) return b.sublist(12, 16);
    }
  }
  // NAT64 well-known prefix 64:ff9b::/96
  if (b[0] == 0 &&
      b[1] == 0x64 &&
      b[2] == 0xff &&
      b[3] == 0x9b &&
      b[4] == 0 &&
      b[5] == 0 &&
      b[6] == 0 &&
      b[7] == 0 &&
      b[8] == 0 &&
      b[9] == 0 &&
      b[10] == 0 &&
      b[11] == 0) {
    return b.sublist(12, 16);
  }
  return null;
}

bool _isAwsIpv6Metadata(List<int> b) =>
    b.length == 16 &&
    b[0] == 0xfd &&
    b[1] == 0x00 &&
    b[2] == 0x0e &&
    b[3] == 0xc2 &&
    b[4] == 0 &&
    b[5] == 0 &&
    b[6] == 0 &&
    b[7] == 0 &&
    b[8] == 0 &&
    b[9] == 0 &&
    b[10] == 0 &&
    b[11] == 0 &&
    b[12] == 0 &&
    b[13] == 0 &&
    b[14] == 0x02 &&
    b[15] == 0x54;

bool _isIpv6LinkLocal(List<int> b) =>
    b.length == 16 && b[0] == 0xfe && (b[1] & 0xc0) == 0x80;

bool _isIpv6LoopbackOrUnspecified(List<int> b) {
  if (b.length != 16) return false;
  for (var i = 0; i < 15; i++) {
    if (b[i] != 0) return false;
  }
  return b[15] == 0 || b[15] == 1;
}

int? _parseIpv4Part(String token) {
  if (token.isEmpty) return null;
  if (token.startsWith('0x')) {
    final hex = token.substring(2);
    if (hex.isEmpty || !RegExp(r'^[0-9a-f]+$').hasMatch(hex)) return null;
    return int.tryParse(hex, radix: 16);
  }
  if (token.length > 1 && token.startsWith('0')) {
    if (!RegExp(r'^[0-7]+$').hasMatch(token)) return null;
    return int.tryParse(token, radix: 8);
  }
  if (!RegExp(r'^\d+$').hasMatch(token)) return null;
  return int.tryParse(token);
}

List<int>? _tryParseObfuscatedIpv4(String host) {
  // Parse POSIX inet_aton 1..4 part decimal, hex, and leading-zero octal IPv4
  // literals (e.g. 2130706433, 017700000001, 0177.0.0.1, 0x7f.0.0.1, 127.1,
  // 169.254.43518) that bypass naive string checks.
  final parts = host.split('.');
  if (parts.isEmpty || parts.length > 4) return null;
  final vals = <int>[];
  for (final p in parts) {
    final v = _parseIpv4Part(p);
    if (v == null || v < 0) return null;
    vals.add(v);
  }
  return switch (vals.length) {
    1 =>
      vals[0] > 0xffffffff
          ? null
          : <int>[
              (vals[0] >> 24) & 0xff,
              (vals[0] >> 16) & 0xff,
              (vals[0] >> 8) & 0xff,
              vals[0] & 0xff,
            ],
    2 =>
      (vals[0] > 0xff || vals[1] > 0xffffff)
          ? null
          : <int>[
              vals[0],
              (vals[1] >> 16) & 0xff,
              (vals[1] >> 8) & 0xff,
              vals[1] & 0xff,
            ],
    3 =>
      (vals[0] > 0xff || vals[1] > 0xff || vals[2] > 0xffff)
          ? null
          : <int>[vals[0], vals[1], (vals[2] >> 8) & 0xff, vals[2] & 0xff],
    4 =>
      (vals[0] > 0xff || vals[1] > 0xff || vals[2] > 0xff || vals[3] > 0xff)
          ? null
          : vals,
    _ => null,
  };
}

/// Returns true when [rawHost] refers to a local loopback interface.
bool isLoopbackHttpHost(String rawHost) {
  final host = _normalizeHost(rawHost);
  if (host.isEmpty) return false;
  if (host == 'localhost' || host.endsWith('.localhost')) return true;
  final obf = _tryParseObfuscatedIpv4(host);
  if (obf != null && _isIpv4Loopback(obf)) return true;
  final addr = InternetAddress.tryParse(host);
  if (addr == null) return false;
  final raw = addr.rawAddress;
  if (addr.type == InternetAddressType.IPv4) {
    return _isIpv4Loopback(raw);
  }
  if (_isIpv6LoopbackOrUnspecified(raw)) return true;
  final emb = _ipv4EmbeddedFromIpv6(raw);
  return emb != null && _isIpv4Loopback(emb);
}

({bool allowed, String? reason}) _validateResolvedAddress(
  InternetAddress addr, {
  required String host,
  required Set<String> permissions,
}) {
  final allowLocal =
      permissions.contains(ScriptPermissionsStore.permNetworkLocalhost) ||
      permissions.contains('*');
  final raw = addr.rawAddress;
  if (addr.type == InternetAddressType.IPv4) {
    if (_isIpv4LinkLocalOrMetadata(raw)) {
      return (
        allowed: false,
        reason: 'Blocked link-local / metadata IP "${addr.address}" for "$host"',
      );
    }
    if (_isIpv4Loopback(raw) && !allowLocal) {
      return (
        allowed: false,
        reason:
            'Permission "${ScriptPermissionsStore.permNetworkLocalhost}" '
            'required for loopback address "${addr.address}" ("$host")',
      );
    }
    return (allowed: true, reason: null);
  }
  if (_isAwsIpv6Metadata(raw) || _isIpv6LinkLocal(raw)) {
    return (
      allowed: false,
      reason:
          'Blocked IPv6 link-local / metadata address "${addr.address}" for "$host"',
    );
  }
  final emb = _ipv4EmbeddedFromIpv6(raw);
  if (emb != null) {
    if (_isIpv4LinkLocalOrMetadata(emb)) {
      return (
        allowed: false,
        reason:
            'Blocked IPv4-embedded metadata address "${addr.address}" for "$host"',
      );
    }
    if (_isIpv4Loopback(emb) && !allowLocal) {
      return (
        allowed: false,
        reason:
            'Permission "${ScriptPermissionsStore.permNetworkLocalhost}" '
            'required for loopback address "${addr.address}" ("$host")',
      );
    }
  }
  if (_isIpv6LoopbackOrUnspecified(raw) && !allowLocal) {
    return (
      allowed: false,
      reason:
          'Permission "${ScriptPermissionsStore.permNetworkLocalhost}" '
          'required for loopback address "${addr.address}" ("$host")',
    );
  }
  return (allowed: true, reason: null);
}

/// Shared SSRF-hardened URI validator used by `http.fetch`, `http.stream`, and
/// declarative HTTP `dataSources` sanitization.
({bool allowed, String? reason}) validateScriptHttpUri(
  Uri uri, {
  required Set<String> permissions,
}) {
  if ((uri.scheme != 'http' && uri.scheme != 'https') || uri.host.isEmpty) {
    return (allowed: false, reason: 'Requires valid http(s) URL: "$uri"');
  }
  final host = _normalizeHost(uri.host);
  if (host.isEmpty) {
    return (allowed: false, reason: 'Empty host in URL: "$uri"');
  }
  if (_blockedMetadataHosts.contains(host) ||
      host.endsWith('.metadata.google.internal')) {
    return (
      allowed: false,
      reason: 'Blocked cloud metadata host "$host"',
    );
  }

  final obf = _tryParseObfuscatedIpv4(host);
  if (obf != null && _isIpv4LinkLocalOrMetadata(obf)) {
    return (
      allowed: false,
      reason: 'Blocked link-local / metadata IP "$host"',
    );
  }

  final addr = InternetAddress.tryParse(host);
  if (addr != null) {
    return _validateResolvedAddress(addr, host: host, permissions: permissions);
  }

  if (isLoopbackHttpHost(host)) {
    final allowLocal =
        permissions.contains(ScriptPermissionsStore.permNetworkLocalhost) ||
        permissions.contains('*');
    if (!allowLocal) {
      return (
        allowed: false,
        reason:
            'Permission "${ScriptPermissionsStore.permNetworkLocalhost}" '
            'required for loopback host "$host"',
      );
    }
  }
  return (allowed: true, reason: null);
}

/// Async DNS-resolving SSRF validator checking both lexical rules and every
/// resolved [InternetAddress] returned by [lookup] (or `InternetAddress.lookup`).
Future<({bool allowed, String? reason})> validateScriptHttpUriWithDns(
  Uri uri, {
  required Set<String> permissions,
  ScriptHostDnsLookup? lookup,
}) async {
  final staticCheck = validateScriptHttpUri(uri, permissions: permissions);
  if (!staticCheck.allowed) return staticCheck;
  final host = _normalizeHost(uri.host);
  if (InternetAddress.tryParse(host) != null ||
      _tryParseObfuscatedIpv4(host) != null) {
    return staticCheck;
  }
  final List<InternetAddress> resolved;
  try {
    resolved = await (lookup ?? InternetAddress.lookup)(host);
  } on Object catch (err) {
    return (allowed: false, reason: 'DNS lookup failed for "$host": $err');
  }
  if (resolved.isEmpty) {
    return (
      allowed: false,
      reason: 'DNS lookup returned no addresses for "$host"',
    );
  }
  for (final addr in resolved) {
    final check = _validateResolvedAddress(
      addr,
      host: host,
      permissions: permissions,
    );
    if (!check.allowed) return check;
  }
  return (allowed: true, reason: null);
}

const Set<String> _crossOriginSensitiveHeaders = <String>{
  'authorization',
  'cookie',
  'proxy-authorization',
};

/// Returns true when [a] and [b] share the exact same scheme, normalized host,
/// and effective TCP port.
bool isSameHttpOrigin(Uri a, Uri b) {
  int portOf(Uri u) =>
      u.hasPort ? u.port : (u.scheme.toLowerCase() == 'https' ? 443 : 80);
  return a.scheme.toLowerCase() == b.scheme.toLowerCase() &&
      _normalizeHost(a.host) == _normalizeHost(b.host) &&
      portOf(a) == portOf(b);
}

/// Filters user-supplied HTTP request headers, stripping credentials
/// (`authorization`, `cookie`, `proxy-authorization`) after a cross-origin
/// redirect.
Map<String, String> filterRedirectHeaders(
  Map<Object?, Object?> rawHeaders, {
  required bool crossOrigin,
}) {
  final out = <String, String>{};
  rawHeaders.forEach((key, value) {
    final k = key?.toString().trim() ?? '';
    if (k.isEmpty || value == null) return;
    if (crossOrigin && _crossOriginSensitiveHeaders.contains(k.toLowerCase())) {
      return;
    }
    out[k] = value.toString();
  });
  return out;
}

/// Sanitizes an HTTP method for `http.fetch` and `http.stream`.
String sanitizeScriptHttpMethod(String? raw) {
  switch ((raw ?? 'GET').trim().toUpperCase()) {
    case 'HEAD':
    case 'POST':
    case 'PUT':
    case 'PATCH':
    case 'DELETE':
      return raw!.trim().toUpperCase();
    default:
      return 'GET';
  }
}
