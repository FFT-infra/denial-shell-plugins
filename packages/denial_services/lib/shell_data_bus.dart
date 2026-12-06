/// Pure-Dart topic-scoped reactive data bus for Denial Shell.
///
/// Kept free of Flutter imports so topic ref-counting, zero-idle demand hooks,
/// monitor scoping, shallow-diff deduplication, and compatibility aliases run
/// directly under standalone `dart`.
library;

/// Disposable token returned by [ShellDataBus.subscribe].
class ShellBusSubscription {
  ShellBusSubscription._(this._onCancel);

  void Function()? _onCancel;

  bool get isActive => _onCancel != null;

  void cancel() {
    final fn = _onCancel;
    if (fn == null) return;
    _onCancel = null;
    fn();
  }
}

/// Callback fired whenever a top-level topic's subscriber count changes.
typedef ShellTopicDemandListener = void Function(String topic, int count);

/// Unified Layer-2 reactive data bus powering declarative `KitModRenderer`,
/// native atoms, IPC queries, event hooks, and future QuickJS/Luau scripts.
///
/// Supports:
/// - Top-level topic reference counting (Zero-Idle: expensive producers such as
///   `telemetry`, `lyrics`, `media.spectrum`, `audio`, `privacy`, and `weather`
///   only activate when subscriber count transitions `0 -> 1`).
/// - Global topics (`media`, `lyrics`, `audio`, `privacy`, `network`,
///   `bluetooth`, `battery`, `power`, `tray`, `notifications`, `telemetry`,
///   `weather`, `palette`, `shell`, `script`) and per-output scoped topics
///   (`workspaces`, `windows`, `display`, `palette.strip`).
/// - Backward-compatible aliases (`system.*` -> `telemetry.*`,
///   `wifi.ssid` -> `network.wifi.ssid`).
/// - On-demand `time.*` formatting with separate second-tick demand tracking.
class ShellDataBus {
  ShellDataBus();

  /// Monitor-scoped top-level topics stored per `outputName`.
  static const Set<String> monitorScopedTopics = <String>{
    'workspaces',
    'windows',
    'display',
  };

  /// All recognized first-class top-level topics.
  static const Set<String> builtinTopics = <String>{
    'workspaces',
    'windows',
    'media',
    'lyrics',
    'audio',
    'privacy',
    'network',
    'bluetooth',
    'battery',
    'power',
    'display',
    'tray',
    'notifications',
    'telemetry',
    'weather',
    'palette',
    'clipboard',
    'wallpaper',
    'time',
    'shell',
    'script',
  };

  /// Maps legacy or sub-topic aliases to their canonical demand topic.
  static const Map<String, String> topicAliases = <String, String>{
    'system': 'telemetry',
    'wifi': 'network',
  };

  static const List<String> _weekdays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const List<String> _months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  final Map<String, Map<String, Object?>> _global =
      <String, Map<String, Object?>>{};
  final Map<String, Map<String, Map<String, Object?>>> _perOutput =
      <String, Map<String, Map<String, Object?>>>{};
  final Map<String, Map<String, Map<String, Object?>>> _paletteStrips =
      <String, Map<String, Map<String, Object?>>>{};

  String _defaultOutputName = '';

  final List<_BusSubEntry> _subs = <_BusSubEntry>[];
  final Map<String, int> _topicCounts = <String, int>{};
  final Map<String, Map<String, int>> _outputTopicCounts =
      <String, Map<String, int>>{};
  final List<ShellTopicDemandListener> _demandListeners =
      <ShellTopicDemandListener>[];
  int _secondTickSubscribers = 0;

  /// Canonicalizes a topic name (e.g. `system` -> `telemetry`, `wifi` -> `network`).
  static String normalizeTopic(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed == 'media.spectrum') return 'media.spectrum';
    final dot = trimmed.indexOf('.');
    final top = dot > 0 ? trimmed.substring(0, dot) : trimmed;
    return topicAliases[top] ?? top;
  }

  /// Default output name used when a reader requests [snapshot] without an
  /// explicit `outputName`.
  String get defaultOutputName => _defaultOutputName;

  void setDefaultOutputName(String outputName) {
    final clean = outputName.trim();
    if (clean.isEmpty || clean == _defaultOutputName) return;
    _defaultOutputName = clean;
  }

  /// Total active subscribers for [topic] (global or scoped to [outputName]).
  int subscriberCount(String topic, {String? outputName}) {
    final canonical = normalizeTopic(topic);
    if (canonical.isEmpty) return 0;
    if (outputName != null && outputName.isNotEmpty) {
      return _outputTopicCounts[outputName]?[canonical] ?? 0;
    }
    return _topicCounts[canonical] ?? 0;
  }

  /// Whether at least one listener subscribes to [topic] (optionally for [outputName]).
  bool hasSubscribers(String topic, {String? outputName}) =>
      subscriberCount(topic, outputName: outputName) > 0;

  /// Whether any topic has an active subscriber.
  bool get hasAnySubscribers => _subs.isNotEmpty;

  /// Whether any subscriber needs 1-second clock updates (`time.second` / `time.hhmmss`).
  bool get needsSecondTick => _secondTickSubscribers > 0;

  /// All currently demanded topics with subscriber count > 0.
  Set<String> get activeTopics => Set<String>.unmodifiable(
    <String>{
      for (final entry in _topicCounts.entries)
        if (entry.value > 0) entry.key,
    },
  );

  void addTopicDemandListener(ShellTopicDemandListener listener) {
    if (!_demandListeners.contains(listener)) {
      _demandListeners.add(listener);
    }
  }

  void removeTopicDemandListener(ShellTopicDemandListener listener) {
    _demandListeners.remove(listener);
  }

  /// Subscribes [listener] to [topics] (an empty iterable subscribes to all
  /// wildcard updates for backward compatibility with untargeted listeners).
  ///
  /// Returns a [ShellBusSubscription] token that must be cancelled on dispose.
  ShellBusSubscription subscribe(
    Iterable<String> topics,
    void Function() listener, {
    String? outputName,
    bool includeSeconds = false,
  }) {
    final normalized = <String>{};
    for (final raw in topics) {
      final t = raw.trim();
      if (t.isEmpty) continue;
      if (t == '*') {
        normalized.add('*');
        continue;
      }
      if (t == 'media.spectrum') {
        normalized.add('media.spectrum');
        normalized.add('media');
        continue;
      }
      final canonical = normalizeTopic(t);
      if (canonical.isNotEmpty) normalized.add(canonical);
    }
    final isWildcard = normalized.isEmpty || normalized.contains('*');
    final demandSet = isWildcard ? const <String>{'*'} : normalized;
    final out = (outputName ?? '').trim();

    final entry = _BusSubEntry(
      topics: Set<String>.unmodifiable(demandSet),
      wildcard: isWildcard,
      outputName: out,
      includeSeconds: includeSeconds,
      listener: listener,
    );
    _subs.add(entry);

    if (includeSeconds) {
      _secondTickSubscribers++;
      if (_secondTickSubscribers == 1) {
        _emitDemand('time.second', 1);
      }
    }

    final increased = <String, int>{};
    for (final t in demandSet) {
      final next = (_topicCounts[t] ?? 0) + 1;
      _topicCounts[t] = next;
      increased[t] = next;
      if (out.isNotEmpty) {
        final perOut = _outputTopicCounts.putIfAbsent(
          out,
          () => <String, int>{},
        );
        perOut[t] = (perOut[t] ?? 0) + 1;
      }
    }
    for (final e in increased.entries) {
      _emitDemand(e.key, e.value);
    }

    return ShellBusSubscription._(() => _unsubscribe(entry));
  }

  void _unsubscribe(_BusSubEntry entry) {
    if (!_subs.remove(entry)) return;
    if (entry.includeSeconds && _secondTickSubscribers > 0) {
      _secondTickSubscribers--;
      if (_secondTickSubscribers == 0) {
        _emitDemand('time.second', 0);
      }
    }
    final decreased = <String, int>{};
    for (final t in entry.topics) {
      final cur = _topicCounts[t] ?? 0;
      final next = cur > 1 ? cur - 1 : 0;
      if (next == 0) {
        _topicCounts.remove(t);
      } else {
        _topicCounts[t] = next;
      }
      decreased[t] = next;
      if (entry.outputName.isNotEmpty) {
        final perOut = _outputTopicCounts[entry.outputName];
        if (perOut != null) {
          final oc = perOut[t] ?? 0;
          if (oc <= 1) {
            perOut.remove(t);
          } else {
            perOut[t] = oc - 1;
          }
          if (perOut.isEmpty) _outputTopicCounts.remove(entry.outputName);
        }
      }
    }
    for (final e in decreased.entries) {
      _emitDemand(e.key, e.value);
    }
  }

  void _emitDemand(String topic, int count) {
    for (final fn in List<ShellTopicDemandListener>.of(_demandListeners)) {
      fn(topic, count);
    }
  }

  /// Publishes a JSON-primitive payload for [topic] (either global or scoped to
  /// [outputName] for monitor-scoped topics).
  ///
  /// Performs deep structural equality comparison so identical payloads trigger
  /// zero downstream rebuilds. Returns `true` if data changed.
  bool publish(
    String topic,
    Map<String, Object?> payload, {
    String? outputName,
    bool notify = true,
  }) {
    final trimmed = topic.trim();
    if (trimmed.isEmpty) return false;
    final cleanPayload = _freezeMap(payload);
    final out = (outputName ?? '').trim();

    if (trimmed == 'palette.strip') {
      final targetOut = out.isNotEmpty ? out : _defaultOutputName;
      final outStrips = _paletteStrips.putIfAbsent(
        targetOut,
        () => <String, Map<String, Object?>>{},
      );
      final merged = <String, Map<String, Object?>>{
        for (final e in outStrips.entries) e.key: e.value,
        for (final e in cleanPayload.entries)
          if (e.value is Map)
            e.key: _freezeMap(
              (e.value as Map).cast<String, Object?>(),
            ),
      };
      if (_deepEquals(outStrips, merged)) return false;
      outStrips
        ..clear()
        ..addAll(merged);
      if (notify) _notifySubscribers('palette', outputName: targetOut);
      return true;
    }

    final canonical = normalizeTopic(trimmed);
    if (canonical.isEmpty) return false;

    if (monitorScopedTopics.contains(canonical)) {
      final targetOut = out.isNotEmpty ? out : _defaultOutputName;
      if (targetOut.isNotEmpty && _defaultOutputName.isEmpty) {
        _defaultOutputName = targetOut;
      }
      final bucket = _perOutput.putIfAbsent(
        targetOut,
        () => <String, Map<String, Object?>>{},
      );
      final prev = bucket[canonical];
      if (prev != null && _deepEquals(prev, cleanPayload)) return false;
      bucket[canonical] = cleanPayload;
      if (notify) _notifySubscribers(canonical, outputName: targetOut);
      return true;
    }

    final prev = _global[canonical];
    if (prev != null && _deepEquals(prev, cleanPayload)) return false;
    _global[canonical] = cleanPayload;
    if (notify) _notifySubscribers(canonical);
    return true;
  }

  /// Publishes a batch of topic payloads and notifies matching listeners once.
  bool publishAll(
    Map<String, Map<String, Object?>> data, {
    String? outputName,
  }) {
    final changedTopics = <String>{};
    for (final entry in data.entries) {
      if (publish(
        entry.key,
        entry.value,
        outputName: outputName,
        notify: false,
      )) {
        changedTopics.add(normalizeTopic(entry.key));
      }
    }
    if (changedTopics.isEmpty) return false;
    _notifyMany(changedTopics, outputName: outputName);
    return true;
  }

  /// Publishes a single edge wallpaper strip sample (`luma` + `darkInk`) for
  /// [outputName] and [edge] (`top`, `bottom`, `left`, `right`).
  bool publishPaletteStrip({
    required String outputName,
    required String edge,
    required double luma,
    required bool darkInk,
    bool notify = true,
  }) {
    final targetOut = outputName.trim();
    final edgeKey = edge.trim();
    if (edgeKey.isEmpty) return false;
    final sample = Map<String, Object?>.unmodifiable(<String, Object?>{
      'luma': luma,
      'darkInk': darkInk,
    });
    final strips = _paletteStrips.putIfAbsent(
      targetOut,
      () => <String, Map<String, Object?>>{},
    );
    final prev = strips[edgeKey];
    if (prev != null && _deepEquals(prev, sample)) return false;
    strips[edgeKey] = sample;
    if (notify) _notifySubscribers('palette', outputName: targetOut);
    return true;
  }

  /// Publishes a nested value at a dotted path (e.g. `shell.manifest.error` or
  /// `script.my_plugin.status` or `media.spectrum`).
  bool publishPath(
    String dottedPath,
    Object? value, {
    String? outputName,
    bool notify = true,
  }) {
    final parts = dottedPath
        .trim()
        .split('.')
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return false;
    final top = normalizeTopic(parts.first);
    if (top.isEmpty) return false;
    final out = (outputName ?? '').trim();

    Map<String, Object?> existing;
    if (monitorScopedTopics.contains(top)) {
      final targetOut = out.isNotEmpty ? out : _defaultOutputName;
      existing = _mutableCloneMap(_perOutput[targetOut]?[top]);
    } else {
      existing = _mutableCloneMap(_global[top]);
    }

    if (parts.length == 1) {
      if (value is Map) {
        return publish(
          top,
          <String, Object?>{
            for (final e in value.entries)
              if (e.key is String) e.key as String: e.value,
          },
          outputName: outputName,
          notify: notify,
        );
      }
      existing['value'] = value;
      return publish(top, existing, outputName: outputName, notify: notify);
    }

    var cursor = existing;
    for (var i = 1; i < parts.length - 1; i++) {
      final seg = parts[i];
      final next = cursor[seg];
      if (next is Map) {
        final cloned = _mutableCloneMap(next);
        cursor[seg] = cloned;
        cursor = cloned;
      } else {
        final fresh = <String, Object?>{};
        cursor[seg] = fresh;
        cursor = fresh;
      }
    }
    cursor[parts.last] = _sanitizeValue(value);
    return publish(top, existing, outputName: outputName, notify: notify);
  }

  /// Notifies `time` subscribers (invoked by the host clock tick when `time`
  /// has active subscribers).
  void notifyTimeTick() {
    if (hasSubscribers('time') || hasSubscribers('*')) {
      _notifySubscribers('time');
    }
  }

  static final RegExp _scriptPluginIdPattern = RegExp(r'^[a-z0-9_-]{1,64}$');

  /// Validates [pluginId] and writes a sandboxed script payload under
  /// `script.<pluginId>.<subTopic>` (or `script.<pluginId>` when [subTopic] is
  /// empty), preventing scripts from overwriting built-in system topics.
  bool publishScript(
    String pluginId,
    String subTopic,
    Object? value, {
    bool notify = true,
  }) {
    final cleanPlugin = pluginId.trim();
    if (!_scriptPluginIdPattern.hasMatch(cleanPlugin)) return false;
    final cleanSub = subTopic.trim();
    if (cleanSub.isEmpty) {
      if (value is Map) {
        return publishPath('script.$cleanPlugin', value, notify: notify);
      }
      return publishPath('script.$cleanPlugin.value', value, notify: notify);
    }
    if (!RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(cleanSub)) return false;
    return publishPath('script.$cleanPlugin.$cleanSub', value, notify: notify);
  }

  /// Removes all bus entries published by script plugin [pluginId].
  void clearScriptPlugin(String pluginId, {bool notify = true}) {
    final cleanPlugin = pluginId.trim();
    final cur = _global['script'];
    if (cleanPlugin.isEmpty || cur == null || !cur.containsKey(cleanPlugin)) {
      return;
    }
    final next = _mutableCloneMap(cur)..remove(cleanPlugin);
    if (next.isEmpty) {
      _global.remove('script');
    } else {
      _global['script'] = Map<String, Object?>.unmodifiable(next);
    }
    if (notify) _notifySubscribers('script');
  }

  /// Removes all monitor-scoped data for a hot-unplugged output.
  void clearOutput(String outputName) {
    final clean = outputName.trim();
    if (clean.isEmpty) return;
    final removedA = _perOutput.remove(clean) != null;
    final removedB = _paletteStrips.remove(clean) != null;
    if (_defaultOutputName == clean) {
      _defaultOutputName = _perOutput.keys.isNotEmpty
          ? _perOutput.keys.first
          : '';
    }
    if (removedA || removedB) {
      _notifyMany(
        const <String>{'workspaces', 'windows', 'display', 'palette'},
        outputName: clean,
      );
    }
  }

  /// Resets all stored topic data (primarily for isolated unit tests).
  void clearData() {
    _global.clear();
    _perOutput.clear();
    _paletteStrips.clear();
    _defaultOutputName = '';
  }

  /// Reads a single topic payload (global or monitor-scoped).
  Map<String, Object?> readTopic(String topic, {String? outputName}) {
    final canonical = normalizeTopic(topic);
    if (canonical == 'time') return _buildTimeMap(DateTime.now());
    if (monitorScopedTopics.contains(canonical)) {
      final out = _resolveOutputName(outputName);
      return _perOutput[out]?[canonical] ?? const <String, Object?>{};
    }
    if (canonical == 'palette') {
      return _buildPaletteForOutput(_resolveOutputName(outputName));
    }
    return _global[canonical] ?? const <String, Object?>{};
  }

  /// Builds a complete evaluation snapshot for [outputName], injecting
  /// unprefixed monitor-scoped topics, cross-screen `outputs.<name>.*`,
  /// formatted `time.*`, and legacy compatibility aliases (`system.*`, `wifi.*`).
  Map<String, Object?> snapshot({String? outputName, DateTime? now}) {
    final resolvedOut = _resolveOutputName(outputName);
    final result = <String, Object?>{
      for (final entry in _global.entries) entry.key: entry.value,
    };

    // Overlay monitor-scoped topics for the requesting output.
    final outBucket = _perOutput[resolvedOut];
    if (outBucket != null) {
      for (final topic in monitorScopedTopics) {
        final v = outBucket[topic];
        if (v != null) result[topic] = v;
      }
    }

    // Merge per-output palette strip under `palette.strip`.
    final palette = _buildPaletteForOutput(resolvedOut);
    if (palette.isNotEmpty) {
      result['palette'] = palette;
    }

    // Expose explicit cross-screen view `outputs.<outputName>.*`.
    final allOutputs = <String>{
      ..._perOutput.keys,
      ..._paletteStrips.keys,
    }..remove('');
    if (allOutputs.isNotEmpty) {
      final outputsView = <String, Object?>{};
      for (final out in allOutputs) {
        final bucket = _perOutput[out];
        final strips = _paletteStrips[out];
        outputsView[out] = Map<String, Object?>.unmodifiable(<String, Object?>{
          if (bucket != null) ...bucket,
          if (strips != null && strips.isNotEmpty)
            'palette': Map<String, Object?>.unmodifiable(<String, Object?>{
              'strip': Map<String, Object?>.unmodifiable(strips),
            }),
        });
      }
      result['outputs'] = Map<String, Object?>.unmodifiable(outputsView);
    }

    // Inject fresh time.* fields.
    result['time'] = _buildTimeMap(now ?? DateTime.now());

    // Inject backward-compatible `system.*` and `wifi.*` aliases.
    _injectLegacyAliases(result);

    return Map<String, Object?>.unmodifiable(result);
  }

  String _resolveOutputName(String? outputName) {
    final trimmed = (outputName ?? '').trim();
    if (trimmed.isNotEmpty) return trimmed;
    if (_defaultOutputName.isNotEmpty) return _defaultOutputName;
    if (_perOutput.isNotEmpty) return _perOutput.keys.first;
    return '';
  }

  Map<String, Object?> _buildPaletteForOutput(String outputName) {
    final base = _global['palette'];
    final strips = _paletteStrips[outputName];
    if (strips == null || strips.isEmpty) {
      return base ?? const <String, Object?>{};
    }
    return Map<String, Object?>.unmodifiable(<String, Object?>{
      ...?base,
      'strip': Map<String, Object?>.unmodifiable(strips),
    });
  }

  static Map<String, Object?> _buildTimeMap(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    final monthStr = _months[(dt.month - 1).clamp(0, 11)];
    return Map<String, Object?>.unmodifiable(<String, Object?>{
      'hhmm': '$hh:$mm',
      'hhmmss': '$hh:$mm:$ss',
      'hour': dt.hour,
      'minute': dt.minute,
      'second': dt.second,
      'weekday': _weekdays[(dt.weekday - 1).clamp(0, 6)],
      'day': '${dt.day}',
      'month': dt.month,
      'year': dt.year,
      'monthYear': '$monthStr ${dt.year}',
      'iso': dt.toIso8601String(),
    });
  }

  static void _injectLegacyAliases(Map<String, Object?> result) {
    final telemetry = result['telemetry'];
    if (telemetry is Map && !result.containsKey('system')) {
      final cpu = telemetry['cpu'] is Map ? telemetry['cpu'] as Map : null;
      final mem =
          telemetry['memory'] is Map ? telemetry['memory'] as Map : null;
      final net =
          telemetry['network'] is Map ? telemetry['network'] as Map : null;
      result['system'] = Map<String, Object?>.unmodifiable(<String, Object?>{
        'cpu': cpu?['percent'] ?? 0,
        'ram': mem?['ramPercent'] ?? 0,
        'temp': cpu?['tempC'] ?? 0,
        'netRx': net?['rxLabel'] ?? '0 KB/s',
        'cpuHistory': cpu?['history'] ?? const <double>[],
      });
    }
    final network = result['network'];
    if (network is Map && !result.containsKey('wifi')) {
      final wifi = network['wifi'] is Map ? network['wifi'] as Map : null;
      if (wifi != null) {
        result['wifi'] = Map<String, Object?>.unmodifiable(<String, Object?>{
          'ssid': wifi['ssid'] ?? 'Offline',
          'connected': wifi['connected'] ?? false,
          'strength': wifi['strength'] ?? 0,
        });
      }
    }
  }

  void _notifySubscribers(String topic, {String? outputName}) {
    final out = (outputName ?? '').trim();
    final matched = <void Function()>[];
    for (final sub in List<_BusSubEntry>.of(_subs)) {
      if (!_matchesSub(sub, topic, out)) continue;
      matched.add(sub.listener);
    }
    for (final fn in matched) {
      fn();
    }
  }

  void _notifyMany(Set<String> topics, {String? outputName}) {
    final out = (outputName ?? '').trim();
    final matched = <void Function()>[];
    for (final sub in List<_BusSubEntry>.of(_subs)) {
      var hit = false;
      for (final topic in topics) {
        if (_matchesSub(sub, topic, out)) {
          hit = true;
          break;
        }
      }
      if (hit) matched.add(sub.listener);
    }
    for (final fn in matched) {
      fn();
    }
  }

  bool _matchesSub(_BusSubEntry sub, String topic, String eventOutput) {
    if (!sub.wildcard && !sub.topics.contains(topic)) return false;
    if (eventOutput.isNotEmpty &&
        sub.outputName.isNotEmpty &&
        sub.outputName != eventOutput &&
        !sub.topics.contains('outputs')) {
      return false;
    }
    return true;
  }

  static Map<String, Object?> _freezeMap(Map<String, Object?> source) {
    return Map<String, Object?>.unmodifiable(<String, Object?>{
      for (final entry in source.entries)
        entry.key: _sanitizeValue(entry.value),
    });
  }

  static Object? _sanitizeValue(Object? value) {
    if (value == null || value is bool || value is int || value is String) {
      return value;
    }
    if (value is double) {
      return value.isFinite ? value : 0.0;
    }
    if (value is List) {
      return List<Object?>.unmodifiable(<Object?>[
        for (final item in value) _sanitizeValue(item),
      ]);
    }
    if (value is Map) {
      return Map<String, Object?>.unmodifiable(<String, Object?>{
        for (final e in value.entries)
          if (e.key is String) e.key as String: _sanitizeValue(e.value),
      });
    }
    return value.toString();
  }

  static Map<String, Object?> _mutableCloneMap(Map<dynamic, dynamic>? raw) {
    if (raw == null) return <String, Object?>{};
    return <String, Object?>{
      for (final e in raw.entries)
        if (e.key is String) e.key as String: e.value,
    };
  }

  static bool _deepEquals(Object? a, Object? b) {
    if (identical(a, b)) return true;
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final entry in a.entries) {
        if (!b.containsKey(entry.key)) return false;
        if (!_deepEquals(entry.value, b[entry.key])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEquals(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }
}

class _BusSubEntry {
  const _BusSubEntry({
    required this.topics,
    required this.wildcard,
    required this.outputName,
    required this.includeSeconds,
    required this.listener,
  });

  final Set<String> topics;
  final bool wildcard;
  final String outputName;
  final bool includeSeconds;
  final void Function() listener;
}

/// Process-wide Layer-2 unified data bus shared across all shell surfaces,
/// atoms, IPC queries, hooks, and future script layers.
final ShellDataBus shellDataBus = ShellDataBus();
