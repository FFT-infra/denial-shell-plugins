/// Permission-checked HTTP Server-Sent Events (`text/event-stream`) client
/// and pure-Dart SSE frame parser for `http.stream` / `http.unstream`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'script_host_net_dbus.dart'
    show
        ScriptHostDnsLookup,
        ScriptNetDbusEventSink,
        filterRedirectHeaders,
        isLoopbackHttpHost,
        isSameHttpOrigin,
        sanitizeScriptHttpMethod,
        validateScriptHttpUriWithDns;

const int kMaxHttpStreamsPerPack = 4;
const int kMaxSseEventChars = 32 * 1024;
const int kMaxSseRedirects = 5;

/// Parsed Server-Sent Event frame emitted by [SseFrameParser].
class SseEventFrame {
  const SseEventFrame({
    this.event = 'message',
    required this.data,
    this.id = '',
    this.retryMs,
  });

  final String event;
  final String data;
  final String id;
  final int? retryMs;

  Map<String, Object?> toJson() => <String, Object?>{
    'event': event,
    'data': data,
    if (id.isNotEmpty) 'id': id,
    if (retryMs != null) 'retryMs': retryMs,
  };
}

/// Incremental SSE line-to-frame parser compliant with the W3C EventSource spec
/// (comments `:`, multi-line `data:`, `event:`, `id:`, `retry:`).
class SseFrameParser {
  final StringBuffer _dataBuf = StringBuffer();
  String _event = 'message';
  String _lastId = '';
  int? _retryMs;
  bool _hasData = false;

  /// Feeds one line (without trailing `\r`/`\n`) and returns a completed
  /// [SseEventFrame] when a blank line dispatches an accumulated event.
  SseEventFrame? addLine(String rawLine) {
    final line = rawLine.endsWith('\r')
        ? rawLine.substring(0, rawLine.length - 1)
        : rawLine;
    if (line.isEmpty) {
      if (!_hasData) {
        _event = 'message';
        return null;
      }
      final out = SseEventFrame(
        event: _event.isEmpty ? 'message' : _event,
        data: _dataBuf.toString(),
        id: _lastId,
        retryMs: _retryMs,
      );
      _dataBuf.clear();
      _event = 'message';
      _hasData = false;
      return out;
    }
    if (line.startsWith(':')) return null;

    final colon = line.indexOf(':');
    final field = colon == -1 ? line : line.substring(0, colon);
    var value = colon == -1 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) value = value.substring(1);

    switch (field) {
      case 'event':
        _event = value;
      case 'data':
        if (_hasData && _dataBuf.length + value.length + 1 <= kMaxSseEventChars) {
          _dataBuf.write('\n');
          _dataBuf.write(value);
        } else if (!_hasData) {
          _dataBuf.write(
            value.length > kMaxSseEventChars
                ? value.substring(0, kMaxSseEventChars)
                : value,
          );
          _hasData = true;
        }
      case 'id':
        if (!value.contains('\x00')) _lastId = value;
      case 'retry':
        final ms = int.tryParse(value.trim());
        if (ms != null && ms >= 0) _retryMs = ms;
    }
    return null;
  }
}

/// Active HTTP SSE stream handle cleaned up on `http.unstream`, permission
/// revocation, or pack unload.
class ScriptHttpStreamHandle {
  ScriptHttpStreamHandle(this.client, {required this.uri});

  final HttpClient client;
  Uri uri;
  StreamSubscription<String>? subscription;
  bool closed = false;

  bool get targetsLoopback => isLoopbackHttpHost(uri.host);

  void dispose() {
    if (closed) return;
    closed = true;
    unawaited(subscription?.cancel());
    client.close(force: true);
  }
}

/// Opens a streaming HTTP request for SSE frames under `network.http`.
Future<void> startScriptHttpStream({
  required String packId,
  required Map<String, Object?> req,
  required Set<String> permissions,
  required Map<String, Map<String, ScriptHttpStreamHandle>> registry,
  required bool Function() isDisposed,
  required ScriptNetDbusEventSink onHostEvent,
  required void Function(String packId, String message) onDiagnostic,
  ScriptHostDnsLookup? dnsLookup,
}) async {
  final streamId = req['id']?.toString() ?? '';
  final onEventCb = req['onEventCallbackId']?.toString() ?? '';
  final onErrorCb = req['onErrorCallbackId']?.toString() ?? '';
  final onCloseCb = req['onCloseCallbackId']?.toString() ?? '';
  if (streamId.isEmpty || onEventCb.isEmpty) return;

  void emitErr(String msg) {
    if (isDisposed() || onErrorCb.isEmpty) return;
    unawaited(
      Future<void>.value(
        onHostEvent(packId, <String, Object?>{
          'kind': 'callback',
          'callbackId': onErrorCb,
          'args': <Object?>[msg],
        }),
      ),
    );
  }

  if (!permissions.contains('network.http')) {
    const msg = 'Permission "network.http" required for http.stream';
    onDiagnostic(packId, msg);
    emitErr(msg);
    return;
  }
  final rawUrl = req['url']?.toString().trim() ?? '';
  final initialUri = Uri.tryParse(rawUrl);
  final initialCheck = initialUri == null
      ? (allowed: false, reason: 'http.stream requires valid http(s) URL')
      : await validateScriptHttpUriWithDns(
          initialUri,
          permissions: permissions,
          lookup: dnsLookup,
        );
  if (!initialCheck.allowed || initialUri == null) {
    final msg = initialCheck.reason ?? 'http.stream blocked URL "$rawUrl"';
    onDiagnostic(packId, msg);
    emitErr(msg);
    return;
  }

  final map = registry.putIfAbsent(
    packId,
    () => <String, ScriptHttpStreamHandle>{},
  );
  map.remove(streamId)?.dispose();
  if (map.length >= kMaxHttpStreamsPerPack) {
    onDiagnostic(packId, 'Rejected http.stream: max $kMaxHttpStreamsPerPack');
    emitErr('Max concurrent HTTP streams exceeded');
    return;
  }

  var method = sanitizeScriptHttpMethod(req['method']?.toString());
  if (method == 'HEAD') method = 'GET';
  var body = req['body']?.toString();
  final rawHeaders = req['headers'];

  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  final handle = ScriptHttpStreamHandle(client, uri: initialUri);
  map[streamId] = handle;

  try {
    var uri = initialUri;
    var stripSensitiveHeaders = false;
    late HttpClientResponse resp;
    for (var hop = 0; hop <= kMaxSseRedirects; hop++) {
      final request = await client.openUrl(method, uri);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      if (rawHeaders is Map) {
        final hopHeaders = filterRedirectHeaders(
          rawHeaders,
          crossOrigin: stripSensitiveHeaders,
        );
        hopHeaders.forEach(request.headers.set);
      }
      if (body != null && method != 'GET') {
        request.write(body);
      }
      resp = await request.close();
      if (handle.closed || isDisposed()) {
        handle.dispose();
        return;
      }
      if (resp.isRedirect && hop < kMaxSseRedirects) {
        final loc = resp.headers.value(HttpHeaders.locationHeader);
        final statusCode = resp.statusCode;
        await resp.drain<void>();
        if (loc == null || loc.isEmpty) break;
        final nextUri = uri.resolve(loc);
        final hopCheck = await validateScriptHttpUriWithDns(
          nextUri,
          permissions: permissions,
          lookup: dnsLookup,
        );
        if (!hopCheck.allowed) {
          final reason =
              hopCheck.reason ?? 'Unsafe HTTP stream redirect target "$nextUri"';
          onDiagnostic(packId, reason);
          emitErr(reason);
          handle.dispose();
          map.remove(streamId);
          return;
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
        handle.uri = nextUri;
        continue;
      }
      if (resp.isRedirect) {
        await resp.drain<void>();
        emitErr('HTTP stream redirect limit ($kMaxSseRedirects) exceeded');
        handle.dispose();
        map.remove(streamId);
        return;
      }
      break;
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      emitErr('HTTP stream status ${resp.statusCode}');
      handle.dispose();
      map.remove(streamId);
      return;
    }
    final parser = SseFrameParser();
    handle.subscription = resp
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            if (handle.closed || isDisposed()) return;
            final frame = parser.addLine(line);
            if (frame == null) return;
            unawaited(
              Future<void>.value(
                onHostEvent(packId, <String, Object?>{
                  'kind': 'callback',
                  'callbackId': onEventCb,
                  'args': <Object?>[frame.toJson()],
                }),
              ),
            );
          },
          onError: (Object err) {
            emitErr('http.stream read error: $err');
            handle.dispose();
            map.remove(streamId);
          },
          onDone: () {
            if (!isDisposed() && onCloseCb.isNotEmpty && !handle.closed) {
              unawaited(
                Future<void>.value(
                  onHostEvent(packId, <String, Object?>{
                    'kind': 'callback',
                    'callbackId': onCloseCb,
                    'args': const <Object?>[],
                  }),
                ),
              );
            }
            handle.dispose();
            map.remove(streamId);
          },
          cancelOnError: true,
        );
  } on Object catch (err) {
    emitErr('http.stream failed: $err');
    handle.dispose();
    map.remove(streamId);
  }
}
