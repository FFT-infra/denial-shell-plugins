/// Permission-guarded `http.fetch` and `dbus.call` / `dbus.watchSignal` helpers
/// used by `ScriptHostCapabilities`, routed through `detached_run.dart` for
/// external commands.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_services/detached_run.dart';

import 'script_http_ssrf_guard.dart';

export 'script_http_ssrf_guard.dart';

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
  ScriptHostDnsLookup? dnsLookup,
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
      : await validateScriptHttpUriWithDns(
          initialUri,
          permissions: permissions,
          lookup: dnsLookup,
        );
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
    var stripSensitiveHeaders = false;
    late HttpClientResponse response;
    for (var hop = 0; hop <= kMaxHttpRedirects; hop++) {
      final request = await client.openUrl(method, uri).timeout(timeout);
      request.followRedirects = false;
      final hopHeaders = filterRedirectHeaders(
        headers,
        crossOrigin: stripSensitiveHeaders,
      );
      hopHeaders.forEach(request.headers.set);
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
        final hopCheck = await validateScriptHttpUriWithDns(
          nextUri,
          permissions: permissions,
          lookup: dnsLookup,
        );
        if (!hopCheck.allowed) {
          final reason =
              hopCheck.reason ?? 'Unsafe HTTP redirect target "$nextUri"';
          onDiagnostic(packId, reason);
          throw StateError(reason);
        }
        if (!isSameHttpOrigin(uri, nextUri)) {
          stripSensitiveHeaders = true;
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
