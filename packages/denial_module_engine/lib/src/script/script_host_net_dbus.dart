/// Permission-guarded `http.fetch` and `dbus.call` / `dbus.watchSignal` helpers
/// used by `ScriptHostCapabilities`, routed through `detached_run.dart` for
/// external commands.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_services/detached_run.dart';

const int kMaxHttpResponseBytes = 512 * 1024;
const int kMaxHttpRedirects = 3;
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
  if (initialUri == null || !_isAllowedHttpUri(initialUri)) {
    await _rejectPromise(
      packId,
      promiseId,
      'Blocked or invalid URL: "$rawUrl"',
      isDisposed,
      onHostEvent,
    );
    return;
  }

  final method = _sanitizeHttpMethod(req['method']?.toString());
  final rawTimeout = req['timeoutMs'] is num
      ? (req['timeoutMs'] as num).round()
      : 5000;
  final timeout = Duration(milliseconds: rawTimeout.clamp(100, 15000));
  final headers = req['headers'] is Map
      ? req['headers'] as Map
      : const <Object?, Object?>{};
  final body = req['body']?.toString();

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
        await response.drain<void>();
        if (loc == null || loc.isEmpty) break;
        final nextUri = uri.resolve(loc);
        if (!_isAllowedHttpUri(nextUri)) {
          throw StateError('Unsafe HTTP redirect target "$nextUri"');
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

/// Starts a tethered `dbus-monitor` signal listener for [packId].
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

  final map = registry.putIfAbsent(packId, () => <String, TetheredDbusWatch>{});
  map.remove(watchId)?.dispose();
  if (map.length >= kMaxDbusWatchersPerPack) {
    onDiagnostic(
      packId,
      'Rejected dbus.watchSignal: max $kMaxDbusWatchersPerPack watchers',
    );
    return;
  }

  final busFlag = req['bus']?.toString().trim().toLowerCase() == 'system'
      ? '--system'
      : '--session';
  final matchParts = <String>["type='signal'"];
  void addFilter(String key, Object? raw) {
    final v = raw?.toString().trim() ?? '';
    if (v.isNotEmpty && !v.contains("'") && !v.contains(',')) {
      matchParts.add("$key='$v'");
    }
  }

  addFilter('sender', req['sender']);
  addFilter('path', req['path']);
  addFilter('interface', req['interface']);
  addFilter('member', req['member']);

  try {
    final proc = await startTethered(<String>[
      'dbus-monitor',
      busFlag,
      '--profile',
      matchParts.join(','),
    ]);
    if (isDisposed() || registry[packId] == null) {
      stopTethered(proc);
      return;
    }
    final handle = TetheredDbusWatch(proc);
    map[watchId] = handle;
    handle.stderrSub = proc.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((_) {}, onError: (_) {});
    handle.stdoutSub = proc.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
          if (isDisposed()) return;
          final capped = line.length > kMaxDbusLineChars
              ? line.substring(0, kMaxDbusLineChars)
              : line;
          unawaited(
            Future<void>.value(
              onHostEvent(packId, <String, Object?>{
                'kind': 'callback',
                'callbackId': callbackId,
                'args': <Object?>[capped],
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

bool _isAllowedHttpUri(Uri uri) =>
    (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty;

String _sanitizeHttpMethod(String? raw) {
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
