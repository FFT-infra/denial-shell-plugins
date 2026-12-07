/// Permission-guarded `http.fetch` and `dbus.call` / `dbus.watchSignal` helpers
/// used by `ScriptHostCapabilities`, routed through `detached_run.dart` for
/// external commands.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_services/detached_run.dart';

import 'script_permissions_store.dart';

const int kMaxHttpResponseBytes = 512 * 1024;
const int kMaxHttpRedirects = 5;
const int kMaxDbusWatchersPerPack = 4;
const int kMaxDbusLineChars = 4096;
const int kMaxDbusOutputBytes = 256 * 1024;

/// Callback delivering async promise or stream events back to a script pack.
typedef ScriptNetDbusEventSink = FutureOr<void> Function(
  String packId,
  Map<String, Object?> event,
);

/// Tethered `dbus-monitor` subscription handle with deterministic teardown.
class TetheredDbusWatch {
  TetheredDbusWatch(this.process);

  final Process process;
  StreamSubscription<String>? stdoutSub;
  StreamSubscription<String>? stderrSub;

  void dispose() {
    unawaited(stdoutSub?.cancel());
    stdoutSub = null;
    unawaited(stderrSub?.cancel());
    stderrSub = null;
    stopTethered(process);
  }
}

/// Executes a bounded HTTP(S) fetch if `network.http` permission is held.
Future<void> executeScriptHttpFetch({
  required String packId,
  required Map<String, Object?> req,
  required Set<String> permissions,
  required bool Function() isDisposed,
  required ScriptNetDbusEventSink onHostEvent,
  required void Function(String packId, String message) onDiagnostic,
}) async {
  final promiseId = req['promiseId']?.toString() ?? '';
  if (!permissions.contains('network.http')) {
    const msg = 'Permission "network.http" required for http.fetch';
    onDiagnostic(packId, msg);
    await _rejectPromise(packId, promiseId, msg, isDisposed, onHostEvent);
    return;
  }

  final rawUrl = req['url']?.toString().trim() ?? '';
  final initialUri = Uri.tryParse(rawUrl);
  final initialCheck = initialUri == null
      ? (allowed: false, reason: 'Invalid URL: "$rawUrl"')
      : validateScriptHttpUri(initialUri, permissions: permissions);
  if (!initialCheck.allowed || initialUri == null) {
    final msg = initialCheck.reason ?? 'Blocked or invalid URL: "$rawUrl"';
    onDiagnostic(packId, msg);
    await _rejectPromise(packId, promiseId, msg, isDisposed, onHostEvent);
    return;
  }

  var method = sanitizeScriptHttpMethod(req['method']?.toString());
  final rawTimeout = req['timeoutMs'] is num
      ? (req['timeoutMs'] as num).round()
      : 5000;
  final timeout = Duration(milliseconds: rawTimeout.clamp(100, 15000));
  final headers = req['headers'] is Map
      ? req['headers'] as Map
      : const <Object?, Object?>{};
  var body = req['body']?.toString();

  final client = HttpClient()..connectionTimeout = timeout;
  try {
    var uri = initialUri;
    late HttpClientResponse response;
    for (var hop = 0; hop <= kMaxHttpRedirects; hop++) {
      final request = await client.openUrl(method, uri).timeout(timeout);
      request.followRedirects = false;
      headers.forEach((key, value) {
        final k = key?.toString().trim() ?? '';
        if (k.isNotEmpty && value != null) {
          request.headers.set(k, value.toString());
        }
      });
      if (body != null && method != 'GET' && method != 'HEAD') {
        request.write(body);
      }
      response = await request.close().timeout(timeout);
      if (response.isRedirect && hop < kMaxHttpRedirects) {
        final loc = response.headers.value(HttpHeaders.locationHeader);
        final statusCode = response.statusCode;
        await response.drain<void>();
        if (loc == null || loc.isEmpty) break;
        final nextUri = uri.resolve(loc);
        final hopCheck = validateScriptHttpUri(
          nextUri,
          permissions: permissions,
        );
        if (!hopCheck.allowed) {
          final reason =
              hopCheck.reason ?? 'Unsafe HTTP redirect target "$nextUri"';
          onDiagnostic(packId, reason);
          throw StateError(reason);
        }
        if (statusCode == 303 ||
            ((statusCode == 301 || statusCode == 302) && method == 'POST')) {
          method = 'GET';
          body = null;
        }
        uri = nextUri;
        continue;
      }
      if (response.isRedirect) {
        await response.drain<void>();
        throw StateError('HTTP redirect limit ($kMaxHttpRedirects) exceeded');
      }
      break;
    }

    final bytes = <int>[];
    var truncated = false;
    await for (final chunk in response.timeout(timeout)) {
      final remaining = kMaxHttpResponseBytes - bytes.length;
      if (remaining <= 0) {
        truncated = true;
        break;
      }
      if (chunk.length > remaining) {
        bytes.addAll(chunk.sublist(0, remaining));
        truncated = true;
        break;
      }
      bytes.addAll(chunk);
    }

    final outHeaders = <String, String>{};
    response.headers.forEach((name, values) {
      if (values.isNotEmpty) outHeaders[name] = values.join(', ');
    });
    final text = utf8.decode(bytes, allowMalformed: true);
    if (isDisposed()) return;
    await onHostEvent(packId, <String, Object?>{
      'kind': 'promise',
      'promiseId': promiseId,
      'ok': true,
      'value': <String, Object?>{
        'ok': response.statusCode >= 200 && response.statusCode < 300,
        'status': response.statusCode,
        'headers': outHeaders,
        'body': text,
        'truncated': truncated,
        'url': uri.toString(),
      },
    });
  } on Object catch (err) {
    await _rejectPromise(
      packId,
      promiseId,
      'http.fetch failed: $err',
      isDisposed,
      onHostEvent,
    );
  } finally {
    client.close(force: true);
  }
}

/// Validates DBus call fields and builds safe `busctl` arguments with `--`
/// separating flags from positional arguments.
({List<String>? args, String? error}) buildScriptDbusCallArgs(
  Map<String, Object?> req,
) {
  final dest = req['destination']?.toString().trim() ?? '';
  final path = req['path']?.toString().trim() ?? '';
  final iface = req['interface']?.toString().trim() ?? '';
  final method = req['method']?.toString().trim() ?? '';
  final signature = req['signature']?.toString().trim() ?? '';
  final busFlag = req['bus']?.toString().trim().toLowerCase() == 'system'
      ? '--system'
      : '--user';
  if (dest.isEmpty || path.isEmpty || iface.isEmpty || method.isEmpty) {
    return (
      args: null,
      error: 'dbus.call requires destination, path, interface, and method',
    );
  }
  for (final token in <String>[dest, path, iface, method, signature]) {
    if (token.isEmpty) continue;
    if (token.startsWith('-') ||
        token.contains('\x00') ||
        RegExp(r'\s').hasMatch(token)) {
      return (
        args: null,
        error: 'Invalid or flag-like dbus.call token: "$token"',
      );
    }
  }
  final rawArgs = req['args'] is List ? req['args'] as List : const <Object?>[];
  final extraArgs = <String>[];
  for (final item in rawArgs) {
    if (item == null) continue;
    final s = item.toString();
    if (s.contains('\x00')) {
      return (args: null, error: 'NUL byte not allowed in dbus.call args');
    }
    extraArgs.add(s);
  }
  return (
    args: <String>[
      busFlag,
      '--json=short',
      'call',
      '--',
      dest,
      path,
      iface,
      method,
      if (signature.isNotEmpty) signature,
      ...extraArgs,
    ],
    error: null,
  );
}

/// Executes a `busctl call` invocation when `system.dbus` permission is held.
Future<void> executeScriptDbusCall({
  required String packId,
  required Map<String, Object?> req,
  required Set<String> permissions,
  required bool Function() isDisposed,
  required ScriptNetDbusEventSink onHostEvent,
  required void Function(String packId, String message) onDiagnostic,
}) async {
  final promiseId = req['promiseId']?.toString() ?? '';
  if (!permissions.contains('system.dbus')) {
    const msg = 'Permission "system.dbus" required for dbus.call';
    onDiagnostic(packId, msg);
    await _rejectPromise(packId, promiseId, msg, isDisposed, onHostEvent);
    return;
  }
  final built = buildScriptDbusCallArgs(req);
  if (built.error != null || built.args == null) {
    final msg = built.error ?? 'Invalid dbus.call arguments';
    onDiagnostic(packId, msg);
    await _rejectPromise(packId, promiseId, msg, isDisposed, onHostEvent);
    return;
  }
  final args = built.args!;
  final rawTimeout = req['timeoutMs'] is num
      ? (req['timeoutMs'] as num).round()
      : 4000;
  try {
    final res = await runDetached(
      'busctl',
      args,
      timeout: Duration(milliseconds: rawTimeout.clamp(100, 15000)),
      maxOutputBytes: kMaxDbusOutputBytes,
    );
    if (isDisposed()) return;
    Object? parsed;
    final out = res.stdout.trim();
    if (out.isNotEmpty) {
      try {
        parsed = jsonDecode(out);
      } on Object {
        parsed = out;
      }
    }
    await onHostEvent(packId, <String, Object?>{
      'kind': 'promise',
      'promiseId': promiseId,
      'ok': true,
      'value': <String, Object?>{
        'ok': res.exitCode == 0,
        'exitCode': res.exitCode,
        'data': parsed,
        'raw': out,
      },
    });
  } on Object catch (err) {
    await _rejectPromise(
      packId,
      promiseId,
      'dbus.call failed: $err',
      isDisposed,
      onHostEvent,
    );
  }
}

/// Parses one line emitted by `busctl --json=short monitor` into structured
/// signal frame fields (`{type, sender, destination, path, interface, member, payload}`),
/// or falls back cleanly if [rawLine] is plain text or non-matching.
Map<String, Object?>? parseBusctlMonitorLine(String rawLine) {
  final line = rawLine.trim();
  if (line.isEmpty) return null;
  if (!line.startsWith('{')) {
    return <String, Object?>{'raw': line};
  }
  try {
    final decoded = jsonDecode(line);
    if (decoded is! Map) return <String, Object?>{'raw': line};
    final out = <String, Object?>{
      if (decoded['type'] != null) 'type': decoded['type'].toString(),
      if (decoded['sender'] != null) 'sender': decoded['sender'].toString(),
      if (decoded['destination'] != null)
        'destination': decoded['destination'].toString(),
      if (decoded['path'] != null) 'path': decoded['path'].toString(),
      if (decoded['interface'] != null)
        'interface': decoded['interface'].toString(),
      if (decoded['member'] != null) 'member': decoded['member'].toString(),
      if (decoded.containsKey('payload')) 'payload': decoded['payload'],
    };
    return out;
  } on FormatException {
    return <String, Object?>{'raw': line};
  }
}

/// Validates and builds `busctl --json=short monitor` arguments from [req].
({List<String>? args, String? error}) buildDbusMonitorArgs(
  Map<String, Object?> req,
) {
  final busFlag = req['bus']?.toString().trim().toLowerCase() == 'system'
      ? '--system'
      : '--user';
  final matchParts = <String>["type='signal'"];
  const fields = <String>['sender', 'path', 'interface', 'member'];
  for (final key in fields) {
    final v = req[key]?.toString().trim() ?? '';
    if (v.isEmpty) continue;
    if (v.startsWith('-') ||
        v.contains("'") ||
        v.contains(',') ||
        v.contains('\x00') ||
        RegExp(r'\s').hasMatch(v)) {
      return (args: null, error: 'Invalid dbus.watchSignal $key filter: "$v"');
    }
    matchParts.add("$key='$v'");
  }
  return (
    args: <String>[
      busFlag,
      '--json=short',
      'monitor',
      '--match=${matchParts.join(',')}',
    ],
    error: null,
  );
}

/// Starts a tethered `busctl --json=short monitor` signal listener for [packId].
Future<void> startScriptDbusWatch({
  required String packId,
  required Map<String, Object?> req,
  required Set<String> permissions,
  required Map<String, Map<String, TetheredDbusWatch>> registry,
  required bool Function() isDisposed,
  required ScriptNetDbusEventSink onHostEvent,
  required void Function(String packId, String message) onDiagnostic,
}) async {
  final watchId = req['id']?.toString() ?? '';
  final callbackId = req['callbackId']?.toString() ?? '';
  if (watchId.isEmpty || callbackId.isEmpty) return;
  if (!permissions.contains('system.dbus')) {
    onDiagnostic(packId, 'Permission "system.dbus" required for dbus.watchSignal');
    return;
  }

  final built = buildDbusMonitorArgs(req);
  if (built.error != null || built.args == null) {
    onDiagnostic(packId, built.error ?? 'Invalid dbus.watchSignal filter');
    return;
  }

  final map = registry.putIfAbsent(packId, () => <String, TetheredDbusWatch>{});
  map.remove(watchId)?.dispose();
  if (map.length >= kMaxDbusWatchersPerPack) {
    onDiagnostic(
      packId,
      'Rejected dbus.watchSignal: max $kMaxDbusWatchersPerPack watchers',
    );
    return;
  }

  try {
    final proc = await startTethered(<String>['busctl', ...built.args!]);
    if (isDisposed() || registry[packId] == null) {
      stopTethered(proc);
      return;
    }
    final handle = TetheredDbusWatch(proc);
    map[watchId] = handle;
    handle.stderrSub = proc.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (errLine) {
            final clean = errLine.trim();
            if (clean.isNotEmpty) {
              onDiagnostic(packId, 'dbus.watchSignal stderr: $clean');
            }
          },
          onError: (_) {},
        );
    handle.stdoutSub = proc.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
          if (isDisposed()) return;
          final capped = line.length > kMaxDbusLineChars
              ? line.substring(0, kMaxDbusLineChars)
              : line;
          final parsed = parseBusctlMonitorLine(capped);
          if (parsed == null) return;
          unawaited(
            Future<void>.value(
              onHostEvent(packId, <String, Object?>{
                'kind': 'callback',
                'callbackId': callbackId,
                'args': <Object?>[parsed],
              }),
            ),
          );
        }, onError: (_) {});
  } on Object catch (err) {
    onDiagnostic(packId, 'dbus.watchSignal failed: $err');
  }
}

Future<void> _rejectPromise(
  String packId,
  String promiseId,
  String error,
  bool Function() isDisposed,
  ScriptNetDbusEventSink onHostEvent,
) async {
  if (isDisposed() || promiseId.isEmpty) return;
  await onHostEvent(packId, <String, Object?>{
    'kind': 'promise',
    'promiseId': promiseId,
    'ok': false,
    'error': error,
  });
}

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

List<int>? _ipv4MappedFromIpv6(List<int> b) {
  if (b.length != 16) return null;
  for (var i = 0; i < 10; i++) {
    if (b[i] != 0) return null;
  }
  if (b[10] == 0xff && b[11] == 0xff) {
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

List<int>? _tryParseObfuscatedIpv4(String host) {
  // Reject integer/hex/octal encoded single-token IPv4 literals (e.g. 2130706433
  // or 0x7f000001 or 0xA9FEA9FE) that bypass naive string checks.
  int? val;
  if (host.startsWith('0x')) {
    val = int.tryParse(host.substring(2), radix: 16);
  } else if (RegExp(r'^\d+$').hasMatch(host)) {
    val = int.tryParse(host);
  }
  if (val == null || val < 0 || val > 0xffffffff) return null;
  return <int>[
    (val >> 24) & 0xff,
    (val >> 16) & 0xff,
    (val >> 8) & 0xff,
    val & 0xff,
  ];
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
  final mapped = _ipv4MappedFromIpv6(raw);
  return mapped != null && _isIpv4Loopback(mapped);
}

/// Shared SSRF-hardened URI validator used by both `http.fetch` and
/// `http.stream` (including every redirect hop).
///
/// Always blocks cloud metadata & link-local addresses (`169.254.0.0/16`,
/// `169.254.169.254`, `fd00:ec2::254`, `fe80::/10`, `metadata.google.internal`)
/// and gates loopback targets (`localhost`, `127.0.0.0/8`, `::1`, `0.0.0.0`)
/// behind the explicit `network.localhost` permission.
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
    final raw = addr.rawAddress;
    if (addr.type == InternetAddressType.IPv4 &&
        _isIpv4LinkLocalOrMetadata(raw)) {
      return (
        allowed: false,
        reason: 'Blocked link-local / metadata IP "$host"',
      );
    }
    if (addr.type == InternetAddressType.IPv6) {
      if (_isAwsIpv6Metadata(raw) || _isIpv6LinkLocal(raw)) {
        return (
          allowed: false,
          reason: 'Blocked IPv6 link-local / metadata address "$host"',
        );
      }
      final mapped = _ipv4MappedFromIpv6(raw);
      if (mapped != null && _isIpv4LinkLocalOrMetadata(mapped)) {
        return (
          allowed: false,
          reason: 'Blocked IPv4-mapped metadata address "$host"',
        );
      }
    }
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
