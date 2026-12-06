import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_services/detached_run.dart';
import 'package:flutter/foundation.dart' show VoidCallback;

import 'mod_eval.dart';
import 'mod_schema.dart';

/// Manages external `shell` (poll / listen) and `http` polling data sources for
/// a mounted [KitModRenderer] instance.
class KitModDataRunner {
  KitModDataRunner({required this.onChanged});

  final VoidCallback onChanged;

  final Map<String, Map<String, Object?>> _sourceData =
      <String, Map<String, Object?>>{};
  final Map<String, String> _sourceErrors = <String, String>{};
  final List<Timer> _timers = <Timer>[];
  final List<Process> _listenProcs = <Process>[];
  int _generation = 0;
  bool _disposed = false;

  Map<String, String> get errors => _sourceErrors;

  /// Populates `sources` and `source` entries into [target] for [spec].
  void populateContext(KitModSpec spec, Map<String, Object?> target) {
    final sourcesById = <String, Object?>{};
    for (final ds in spec.dataSources) {
      sourcesById[ds.id] =
          _sourceData[ds.id] ??
          <String, Object?>{
            'text': ds.defaultValue.isEmpty ? '…' : ds.defaultValue,
            'percentage': 0,
            'tooltip': '',
          };
    }
    target['sources'] = sourcesById;
    target['source'] = spec.dataSources.isNotEmpty
        ? sourcesById[spec.dataSources.first.id]
        : const <String, Object?>{'text': '', 'percentage': 0, 'tooltip': ''};
  }

  static bool sourcesEqual(List<KitModDataSource> a, List<KitModDataSource> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].kind != b[i].kind ||
          a[i].command != b[i].command ||
          a[i].url != b[i].url ||
          a[i].jsonPath != b[i].jsonPath ||
          a[i].intervalSeconds != b[i].intervalSeconds ||
          a[i].format != b[i].format ||
          a[i].mode != b[i].mode) {
        return false;
      }
    }
    return true;
  }

  void start(List<KitModDataSource> sources, {required bool useMockData}) {
    if (useMockData || _disposed) return;
    final gen = _generation;
    for (final ds in sources) {
      if (ds.kind != KitModDataSourceKind.shell &&
          ds.kind != KitModDataSourceKind.http) {
        continue;
      }
      if (ds.kind == KitModDataSourceKind.shell && ds.mode == 'listen') {
        unawaited(_listenSource(ds, gen));
      } else {
        unawaited(_pollSource(ds, gen));
        final interval = Duration(seconds: ds.intervalSeconds.clamp(2, 3600));
        _timers.add(
          Timer.periodic(interval, (_) => unawaited(_pollSource(ds, gen))),
        );
      }
    }
  }

  void stop() {
    _generation++;
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    for (final p in _listenProcs) {
      stopTethered(p);
    }
    _listenProcs.clear();
    _sourceErrors.clear();
  }

  void dispose() {
    _disposed = true;
    stop();
  }

  Map<String, Object?> _parseShellOutput(KitModDataSource ds, String rawOut) {
    final out = rawOut.trim();
    final waybar = parseKitShellOutput(out, ds.format);
    final parsed = <String, Object?>{
      'text': waybar.text.isEmpty && ds.defaultValue.isNotEmpty
          ? ds.defaultValue
          : waybar.text,
      'tooltip': waybar.tooltip,
      'class': waybar.cssClass,
      'percentage': waybar.percentage ?? 0,
    };
    if (out.startsWith('{')) {
      try {
        final decoded = jsonDecode(out);
        if (decoded is Map<String, Object?>) {
          parsed.addAll(decoded);
          if (ds.jsonPath.isNotEmpty) {
            final extracted = lookupKitModPath(ds.jsonPath, decoded);
            if (extracted != null) parsed['text'] = '$extracted';
          }
        }
      } on FormatException {
        _sourceErrors[ds.id] = 'Invalid JSON';
      }
    }
    return parsed;
  }

  Future<void> _listenSource(KitModDataSource ds, int gen) async {
    if (_disposed || gen != _generation || ds.command.trim().isEmpty) return;
    try {
      final proc = await startTethered(<String>['sh', '-c', ds.command]);
      if (gen != _generation || _disposed) {
        stopTethered(proc);
        return;
      }
      _listenProcs.add(proc);
      unawaited(proc.stderr.drain<void>().catchError((Object _) {}));
      proc.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              if (gen != _generation || _disposed || line.trim().isEmpty) {
                return;
              }
              _sourceErrors.remove(ds.id);
              _sourceData[ds.id] = _parseShellOutput(ds, line);
              onChanged();
            },
            onDone: () => _listenProcs.remove(proc),
            onError: (Object err) {
              _listenProcs.remove(proc);
              if (gen == _generation && !_disposed) {
                _sourceErrors[ds.id] = '$err';
                onChanged();
              }
            },
          );
    } on Object catch (e) {
      if (gen == _generation && !_disposed) {
        _sourceErrors[ds.id] = '$e';
        onChanged();
      }
    }
  }

  Future<void> _pollSource(KitModDataSource ds, int gen) async {
    if (_disposed || gen != _generation) return;
    Map<String, Object?>? parsed;
    if (ds.kind == KitModDataSourceKind.shell && ds.command.trim().isNotEmpty) {
      final res = await runDetached(
        'sh',
        <String>['-c', ds.command],
        timeout: const Duration(seconds: 5),
        maxOutputBytes: 32 * 1024,
      );
      if (gen != _generation || _disposed) return;
      if (res.exitCode != 0 && res.stdout.trim().isEmpty) {
        _sourceErrors[ds.id] = 'Exit ${res.exitCode}';
      } else {
        _sourceErrors.remove(ds.id);
      }
      parsed = _parseShellOutput(ds, res.stdout);
    } else if (ds.kind == KitModDataSourceKind.http &&
        ds.url.trim().isNotEmpty) {
      final uri = Uri.tryParse(ds.url.trim());
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
        _sourceErrors[ds.id] = 'Bad URL';
        onChanged();
        return;
      }
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 4);
      try {
        final req = await client.getUrl(uri);
        final resp = await req.close().timeout(const Duration(seconds: 5));
        final body = await resp.transform(utf8.decoder).join();
        if (gen != _generation || _disposed) return;
        _sourceErrors.remove(ds.id);
        final trimmed = body.trim();
        if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
          final decoded = jsonDecode(trimmed);
          if (decoded is Map<String, Object?>) {
            final extracted = ds.jsonPath.isNotEmpty
                ? lookupKitModPath(ds.jsonPath, decoded)
                : null;
            parsed = <String, Object?>{
              ...decoded,
              'text': extracted != null
                  ? '$extracted'
                  : (decoded['text'] ?? ds.defaultValue),
            };
          } else {
            parsed = <String, Object?>{'text': '$decoded', 'data': decoded};
          }
        } else {
          parsed = <String, Object?>{
            'text': trimmed.isEmpty ? ds.defaultValue : trimmed,
          };
        }
      } on Object catch (e) {
        _sourceErrors[ds.id] = '$e';
        if (ds.defaultValue.isNotEmpty) {
          parsed = <String, Object?>{'text': ds.defaultValue};
        }
      } finally {
        client.close(force: true);
      }
    }
    if (!_disposed &&
        gen == _generation &&
        (parsed != null || _sourceErrors.containsKey(ds.id))) {
      if (parsed != null) _sourceData[ds.id] = parsed;
      onChanged();
    }
  }
}
