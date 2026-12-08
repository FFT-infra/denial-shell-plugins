/// Pure-Dart remote ICS polling (`ETag` / `If-Modified-Since`) and basic CalDAV
/// (`REPORT` `calendar-query` + `PROPFIND` fallback with Basic auth) client.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_store.dart';

import 'calendar_agenda_service.dart';

/// Configuration for one remote `.ics` or CalDAV calendar subscription.
class CalendarSubscriptionConfig {
  const CalendarSubscriptionConfig({
    required this.id,
    required this.name,
    required this.url,
    this.kind = 'ics',
    this.username = '',
    this.passwordEnvVar = '',
    this.token = '',
    this.enabled = true,
    this.colorHex = '',
  });

  final String id;
  final String name;
  final String url;

  /// `'ics'` or `'caldav'`.
  final String kind;
  final String username;
  final String passwordEnvVar;
  final String token;
  final bool enabled;
  final String colorHex;

  bool get isCalDav => kind.trim().toLowerCase() == 'caldav';

  /// Normalizes `webcal://` to `https://` and validates `http`/`https` schemes.
  String? get normalizedHttpUrl {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return null;
    final normalized = trimmed.toLowerCase().startsWith('webcal://')
        ? 'https://${trimmed.substring('webcal://'.length)}'
        : trimmed;
    final parsed = Uri.tryParse(normalized);
    if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
      return null;
    }
    final scheme = parsed.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return null;
    return parsed.toString();
  }

  /// Resolves the credential from [passwordEnvVar] (if set) or [token].
  String resolveSecret({Map<String, String>? environment}) {
    final envVar = passwordEnvVar.trim();
    if (envVar.isNotEmpty) {
      final env = environment ?? Platform.environment;
      final fromEnv = env[envVar];
      if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;
    }
    return token;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'url': url,
    'kind': isCalDav ? 'caldav' : 'ics',
    if (username.isNotEmpty) 'username': username,
    if (passwordEnvVar.isNotEmpty) 'passwordEnvVar': passwordEnvVar,
    if (token.isNotEmpty) 'token': token,
    'enabled': enabled,
    if (colorHex.isNotEmpty) 'colorHex': colorHex,
  };

  static CalendarSubscriptionConfig? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    final url = raw['url']?.toString().trim() ?? '';
    if (id.isEmpty || url.isEmpty) return null;
    final name = raw['name']?.toString().trim() ?? '';
    final kindRaw = raw['kind']?.toString().trim().toLowerCase() ?? 'ics';
    return CalendarSubscriptionConfig(
      id: id,
      name: name.isEmpty ? id : name,
      url: url,
      kind: kindRaw == 'caldav' ? 'caldav' : 'ics',
      username: raw['username']?.toString() ?? '',
      passwordEnvVar: raw['passwordEnvVar']?.toString() ?? '',
      token: raw['token']?.toString() ?? '',
      enabled: raw['enabled'] != false,
      colorHex: raw['colorHex']?.toString() ?? '',
    );
  }
}

/// Reads persisted calendar subscriptions from [file] (default
/// `$XDG_CONFIG_HOME/denial/plugins/calendar_subscriptions.json`).
List<CalendarSubscriptionConfig> readCalendarSubscriptions({File? file}) {
  final target =
      file ?? KitJsonFileStore.pluginFile('calendar_subscriptions.json');
  final raw = KitJsonFileStore(target).readSync()['subscriptions'];
  if (raw is! List) return const <CalendarSubscriptionConfig>[];
  return <CalendarSubscriptionConfig>[
    for (final item in raw)
      if (CalendarSubscriptionConfig.fromJson(item) case final cfg?) cfg,
  ];
}

/// Atomically saves [subscriptions] to [file].
bool saveCalendarSubscriptions(
  List<CalendarSubscriptionConfig> subscriptions, {
  File? file,
}) {
  final target =
      file ?? KitJsonFileStore.pluginFile('calendar_subscriptions.json');
  return KitJsonFileStore(target).writeSync(<String, Object?>{
    'subscriptions': <Map<String, Object?>>[
      for (final s in subscriptions) s.toJson(),
    ],
  }, pretty: true);
}

/// Result of syncing one [CalendarSubscriptionConfig].
class CalendarSyncResult {
  const CalendarSyncResult({
    required this.subscriptionId,
    this.events = const <CalendarAgendaEvent>[],
    this.fromCache = false,
    this.etag,
    this.lastModified,
    this.error,
  });

  final String subscriptionId;
  final List<CalendarAgendaEvent> events;
  final bool fromCache;
  final String? etag;
  final String? lastModified;
  final String? error;

  bool get ok => error == null;
}

class _SubscriptionCacheEntry {
  _SubscriptionCacheEntry({
    required this.url,
    required this.events,
    this.etag,
    this.lastModified,
  });

  final String url;
  final List<CalendarAgendaEvent> events;
  final String? etag;
  final String? lastModified;
}

/// Pure-Dart remote `.ics` and CalDAV calendar sync client using `HttpClient`.
class CalendarRemoteSyncClient {
  CalendarRemoteSyncClient({
    HttpClient Function()? clientFactory,
    Map<String, String>? environment,
    this.requestTimeout = const Duration(seconds: 12),
    this.maxBytes = 2 * 1024 * 1024,
  }) : _clientFactory = clientFactory ?? _defaultClientFactory,
       _environment = environment;

  final HttpClient Function() _clientFactory;
  final Map<String, String>? _environment;
  final Duration requestTimeout;
  final int maxBytes;

  final Map<String, _SubscriptionCacheEntry> _cache =
      <String, _SubscriptionCacheEntry>{};

  static HttpClient _defaultClientFactory() => HttpClient();

  void clearCache() => _cache.clear();

  /// Syncs a single [subscription] (ICS conditional GET or CalDAV REPORT/PROPFIND).
  Future<CalendarSyncResult> syncSubscription(
    CalendarSubscriptionConfig subscription, {
    DateTime? now,
  }) async {
    if (!subscription.enabled) {
      return CalendarSyncResult(subscriptionId: subscription.id);
    }
    final normalized = subscription.normalizedHttpUrl;
    if (normalized == null) {
      return CalendarSyncResult(
        subscriptionId: subscription.id,
        error: 'Invalid subscription URL',
      );
    }
    final uri = Uri.parse(normalized);
    final client = _clientFactory();
    client.connectionTimeout = requestTimeout;
    try {
      if (subscription.isCalDav) {
        return await _syncCalDav(
          client,
          subscription,
          uri,
          now ?? DateTime.now(),
        );
      }
      return await _syncIcs(client, subscription, uri);
    } on TimeoutException {
      return CalendarSyncResult(
        subscriptionId: subscription.id,
        events: _cachedEventsFor(subscription.id, normalized),
        error: 'Request timed out',
      );
    } on Object catch (err) {
      return CalendarSyncResult(
        subscriptionId: subscription.id,
        events: _cachedEventsFor(subscription.id, normalized),
        error: err.toString(),
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Syncs all enabled [subscriptions] and returns merged events + per-id errors.
  Future<({List<CalendarAgendaEvent> events, Map<String, String> errors})>
  syncAll(
    List<CalendarSubscriptionConfig> subscriptions, {
    DateTime? now,
  }) async {
    final enabled = subscriptions.where((s) => s.enabled).toList();
    if (enabled.isEmpty) {
      return (
        events: const <CalendarAgendaEvent>[],
        errors: const <String, String>{},
      );
    }
    final results = await Future.wait<CalendarSyncResult>(
      enabled.map((s) => syncSubscription(s, now: now)),
    );
    final events = <CalendarAgendaEvent>[];
    final errors = <String, String>{};
    for (final res in results) {
      events.addAll(res.events);
      if (res.error != null) {
        errors[res.subscriptionId] = res.error!;
      }
    }
    return (events: events, errors: errors);
  }

  List<CalendarAgendaEvent> _cachedEventsFor(String id, String url) {
    final entry = _cache[id];
    if (entry == null || entry.url != url) return const <CalendarAgendaEvent>[];
    return entry.events;
  }

  void _attachAuth(
    HttpClientRequest req,
    CalendarSubscriptionConfig sub,
  ) {
    final user = sub.username.trim();
    final secret = sub.resolveSecret(environment: _environment);
    if (user.isNotEmpty) {
      final token = base64Encode(utf8.encode('$user:$secret'));
      req.headers.set(HttpHeaders.authorizationHeader, 'Basic $token');
    } else if (secret.isNotEmpty) {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $secret');
    }
  }

  Future<String> _readBoundedBody(HttpClientResponse res) async {
    final bytes = <int>[];
    await for (final chunk in res) {
      if (bytes.length + chunk.length > maxBytes) {
        final take = maxBytes - bytes.length;
        if (take > 0) bytes.addAll(chunk.take(take));
        break;
      }
      bytes.addAll(chunk);
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  List<CalendarAgendaEvent> _tagEvents(
    List<CalendarAgendaEvent> events,
    CalendarSubscriptionConfig sub,
  ) => <CalendarAgendaEvent>[
    for (final ev in events)
      ev.copyWith(
        calendarId: sub.id,
        calendarName: sub.name,
        colorHex: sub.colorHex,
      ),
  ];

  Future<CalendarSyncResult> _syncIcs(
    HttpClient client,
    CalendarSubscriptionConfig sub,
    Uri uri,
  ) async {
    final req = await client.getUrl(uri).timeout(requestTimeout);
    _attachAuth(req, sub);
    req.headers.set(HttpHeaders.acceptHeader, 'text/calendar, text/plain, */*');

    final cached = _cache[sub.id];
    if (cached != null && cached.url == uri.toString()) {
      if (cached.etag != null && cached.etag!.isNotEmpty) {
        req.headers.set(HttpHeaders.ifNoneMatchHeader, cached.etag!);
      }
      if (cached.lastModified != null && cached.lastModified!.isNotEmpty) {
        req.headers.set(
          HttpHeaders.ifModifiedSinceHeader,
          cached.lastModified!,
        );
      }
    }

    final res = await req.close().timeout(requestTimeout);
    if (res.statusCode == HttpStatus.notModified && cached != null) {
      await res.drain<void>();
      return CalendarSyncResult(
        subscriptionId: sub.id,
        events: cached.events,
        fromCache: true,
        etag: cached.etag,
        lastModified: cached.lastModified,
      );
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      await res.drain<void>();
      return CalendarSyncResult(
        subscriptionId: sub.id,
        events: _cachedEventsFor(sub.id, uri.toString()),
        error: 'HTTP ${res.statusCode}',
      );
    }

    final body = await _readBoundedBody(res);
    final events = _tagEvents(parseIcsCalendar(body), sub);
    final etag = res.headers.value(HttpHeaders.etagHeader);
    final lastMod = res.headers.value(HttpHeaders.lastModifiedHeader);
    _cache[sub.id] = _SubscriptionCacheEntry(
      url: uri.toString(),
      events: events,
      etag: etag,
      lastModified: lastMod,
    );
    return CalendarSyncResult(
      subscriptionId: sub.id,
      events: events,
      etag: etag,
      lastModified: lastMod,
    );
  }

  static String _formatCalDavUtc(DateTime dt) {
    final u = dt.toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${u.year}${two(u.month)}${two(u.day)}T'
        '${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
  }

  static String _buildReportBody(DateTime start, DateTime end) {
    final s = _formatCalDavUtc(start);
    final e = _formatCalDavUtc(end);
    return '<?xml version="1.0" encoding="utf-8"?>'
        '<C:calendar-query xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">'
        '<D:prop><D:getetag/><C:calendar-data/></D:prop>'
        '<C:filter><C:comp-filter name="VCALENDAR">'
        '<C:comp-filter name="VEVENT">'
        '<C:time-range start="$s" end="$e"/>'
        '</C:comp-filter></C:comp-filter></C:filter>'
        '</C:calendar-query>';
  }

  static const String _propfindBody =
      '<?xml version="1.0" encoding="utf-8"?>'
      '<D:propfind xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">'
      '<D:prop><D:getetag/><D:resourcetype/><C:calendar-data/></D:prop>'
      '</D:propfind>';

  Future<({int statusCode, String body})> _sendWebDav(
    HttpClient client,
    CalendarSubscriptionConfig sub,
    String method,
    Uri uri,
    String xmlBody,
  ) async {
    final req = await client.openUrl(method, uri).timeout(requestTimeout);
    _attachAuth(req, sub);
    req.headers.set('Depth', '1');
    req.headers.set(
      HttpHeaders.contentTypeHeader,
      'application/xml; charset=utf-8',
    );
    req.add(utf8.encode(xmlBody));
    final res = await req.close().timeout(requestTimeout);
    final body = await _readBoundedBody(res);
    return (statusCode: res.statusCode, body: body);
  }

  Future<CalendarSyncResult> _syncCalDav(
    HttpClient client,
    CalendarSubscriptionConfig sub,
    Uri uri,
    DateTime now,
  ) async {
    final start = now.subtract(const Duration(days: 30));
    final end = now.add(const Duration(days: 90));
    final report = await _sendWebDav(
      client,
      sub,
      'REPORT',
      uri,
      _buildReportBody(start, end),
    );
    if (report.statusCode == 207 || report.statusCode == 200) {
      final blocks = extractCalDavCalendarData(report.body);
      final parsed = <CalendarAgendaEvent>[
        for (final ics in blocks) ...parseIcsCalendar(ics),
      ];
      final tagged = _tagEvents(parsed, sub);
      _cache[sub.id] = _SubscriptionCacheEntry(
        url: uri.toString(),
        events: tagged,
      );
      return CalendarSyncResult(subscriptionId: sub.id, events: tagged);
    }

    // Fallback to PROPFIND when server rejects REPORT (e.g. 404/405/501).
    if (report.statusCode == 400 ||
        report.statusCode == 404 ||
        report.statusCode == 405 ||
        report.statusCode == 501) {
      final prop = await _sendWebDav(
        client,
        sub,
        'PROPFIND',
        uri,
        _propfindBody,
      );
      if (prop.statusCode == 207 || prop.statusCode == 200) {
        final parsed = <CalendarAgendaEvent>[];
        final inlineBlocks = extractCalDavCalendarData(prop.body);
        if (inlineBlocks.isNotEmpty) {
          for (final ics in inlineBlocks) {
            parsed.addAll(parseIcsCalendar(ics));
          }
        } else {
          final hrefs = extractCalDavIcsHrefs(prop.body, uri);
          for (final itemUri in hrefs.take(64)) {
            final req = await client.getUrl(itemUri).timeout(requestTimeout);
            _attachAuth(req, sub);
            final res = await req.close().timeout(requestTimeout);
            if (res.statusCode >= 200 && res.statusCode < 300) {
              final ics = await _readBoundedBody(res);
              parsed.addAll(parseIcsCalendar(ics));
            } else {
              await res.drain<void>();
            }
          }
        }
        final tagged = _tagEvents(parsed, sub);
        _cache[sub.id] = _SubscriptionCacheEntry(
          url: uri.toString(),
          events: tagged,
        );
        return CalendarSyncResult(subscriptionId: sub.id, events: tagged);
      }
      return CalendarSyncResult(
        subscriptionId: sub.id,
        events: _cachedEventsFor(sub.id, uri.toString()),
        error: 'CalDAV PROPFIND HTTP ${prop.statusCode}',
      );
    }

    return CalendarSyncResult(
      subscriptionId: sub.id,
      events: _cachedEventsFor(sub.id, uri.toString()),
      error: 'CalDAV REPORT HTTP ${report.statusCode}',
    );
  }
}

/// Extracts all `<...:calendar-data>` / `<calendar-data>` text blocks from a
/// CalDAV XML multistatus response.
List<String> extractCalDavCalendarData(String xml) {
  final matches = RegExp(
    r'<(?:[A-Za-z0-9_-]+:)?calendar-data\b[^>]*>([\s\S]*?)</(?:[A-Za-z0-9_-]+:)?calendar-data>',
    caseSensitive: false,
  ).allMatches(xml);
  final out = <String>[];
  for (final m in matches) {
    var text = m.group(1) ?? '';
    final cdata = RegExp(r'^\s*<!\[CDATA\[([\s\S]*?)\]\]>\s*$').firstMatch(text);
    if (cdata != null) {
      text = cdata.group(1) ?? '';
    } else {
      text = _unescapeXml(text);
    }
    if (text.trim().isNotEmpty) {
      out.add(text);
    }
  }
  return out;
}

/// Extracts `.ics` resource `href` URIs from a CalDAV `PROPFIND` multistatus XML.
List<Uri> extractCalDavIcsHrefs(String xml, Uri baseUri) {
  final matches = RegExp(
    r'<(?:[A-Za-z0-9_-]+:)?href\b[^>]*>([\s\S]*?)</(?:[A-Za-z0-9_-]+:)?href>',
    caseSensitive: false,
  ).allMatches(xml);
  final out = <Uri>[];
  final seen = <String>{};
  for (final m in matches) {
    final raw = _unescapeXml((m.group(1) ?? '').trim());
    if (raw.isEmpty || !raw.toLowerCase().endsWith('.ics')) continue;
    final resolved = baseUri.resolve(raw);
    if (seen.add(resolved.toString())) {
      out.add(resolved);
    }
  }
  return out;
}

String _unescapeXml(String input) => input
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');
