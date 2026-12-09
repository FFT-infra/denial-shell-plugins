/// The parts the bar can place and the three zones it places them in. Plain
/// data, so the rules here are tested without a widget.
library;

/// Status items, in the order the bar shows them by default.
const List<String> barStatusItems = <String>[
  'tray',
  'wifi',
  'bluetooth',
  'volume',
  'display',
  'battery',
  'keyboard',
  'focus',
  'search',
  'clipboard',
  'notifications',
  'controlcenter',
  'settings',
];

abstract final class BarPart {
  static const String system = 'system';
  static const String workspaces = 'workspaces';
  static const String app = 'app';
  static const String windowTitle = 'windowTitle';
  static const String taskbar = 'taskbar';
  static const String island = 'island';
  static const String clock = 'clock';
  static const String privacy = 'privacy';
  static const String caffeine = 'caffeine';
  static const String vitals = 'vitals';
  static const String media = 'media';
  static const String spectrum = 'spectrum';
  static const String clipboard = 'clipboard';
  static const String indicators = 'indicators';

  /// The whole status cluster, in the order the user gave its items.
  static const String status = 'status';

  /// Takes the room left over, pushing its neighbours apart.
  static const String spacer = 'spacer';

  /// Fixed width empty space between adjacent parts.
  static const String fixedSpacer = 'spacer.fixed';

  /// A divider; between arrow segments it is where one ends.
  static const String separator = 'separator';

  /// One part gap of empty room.
  static const String gap = 'gap';

  static const String _statusPrefix = 'status.';
  static const String _customPrefix = 'custom.';
  static const String _appPrefix = 'app:';

  static final RegExp _customSuffixPattern = RegExp(r'^[A-Za-z0-9_.-]+$');
  static final RegExp _namespacedPartPattern = RegExp(
    r'^[a-z0-9_]+\.[A-Za-z0-9_.-]+$',
  );

  /// Additional part ids registered dynamically (for example from `kitParts`).
  static final Set<String> _registered = <String>{};
  static final Set<String> _repeatableRegistered = <String>{};

  /// App shortcut placed directly in a Bar zone (`app:<appId>`).
  static String appShortcut(String appId) => '$_appPrefix${appId.trim()}';

  /// Extracts `<appId>` when [id] is a valid `app:<appId>` part, else `null`.
  static String? appShortcutOf(String id) {
    if (!id.startsWith(_appPrefix)) return null;
    final target = id.substring(_appPrefix.length).trim();
    return target.isEmpty ? null : target;
  }

  /// One status item placed on its own, outside the cluster.
  static String statusItem(String item) => '$_statusPrefix$item';

  /// The status item [id] stands for, or null when it is another part.
  static String? statusItemOf(String id) {
    if (!id.startsWith(_statusPrefix)) return null;
    final item = id.substring(_statusPrefix.length);
    return barStatusItems.contains(item) ? item : null;
  }

  static final List<String> all = List<String>.unmodifiable(<String>[
    system,
    workspaces,
    app,
    windowTitle,
    taskbar,
    island,
    clock,
    privacy,
    caffeine,
    vitals,
    media,
    spectrum,
    clipboard,
    indicators,
    status,
    for (final item in barStatusItems) statusItem(item),
    spacer,
    fixedSpacer,
    separator,
    gap,
  ]);

  /// Registers an external or plugin-supplied part [id] so pure-Dart zone
  /// sanitization keeps it without needing a Flutter import.
  static void registerPart(String id, {bool repeatable = false}) {
    final trimmed = id.trim();
    if (trimmed.isEmpty) return;
    _registered.add(trimmed);
    if (repeatable) {
      _repeatableRegistered.add(trimmed);
    } else {
      _repeatableRegistered.remove(trimmed);
    }
  }

  /// Registers a batch of external part [ids].
  static void registerExternal(Iterable<String> ids) {
    for (final id in ids) {
      registerPart(id);
    }
  }

  /// Unregisters a previously registered external part [id].
  static void unregisterPart(String id) {
    _registered.remove(id);
    _repeatableRegistered.remove(id);
  }

  static Set<String> get registeredIds => Set<String>.unmodifiable(_registered);

  static bool isCustom(String id) =>
      id.startsWith(_customPrefix) &&
      _customSuffixPattern.hasMatch(id.substring(_customPrefix.length));

  static bool isExternalNamespaced(String id) =>
      !id.startsWith(_statusPrefix) && _namespacedPartPattern.hasMatch(id);

  /// Whether [id] is a built-in bar part or an explicitly registered kit part.
  static bool known(String id) => all.contains(id) || _registered.contains(id);

  /// Whether [id] may be kept in [BarZones]: built-in parts, registered
  /// `KitPart`s, `custom.*` parts, or plugin-namespaced `<plugin>.<part>` ids.
  /// Unrecognized bare strings (e.g. `'bogus'`) and invalid `status.*` ids
  /// (e.g. `'status.nope'`) are rejected.
  static bool valid(String id) =>
      known(id) ||
      isCustom(id) ||
      isExternalNamespaced(id) ||
      appShortcutOf(id) != null;

  /// Whether a zone may hold it more than once.
  static bool repeats(String id) =>
      id == spacer ||
      id == fixedSpacer ||
      id == separator ||
      id == gap ||
      _repeatableRegistered.contains(id);

  /// Parts that bring their own room on both sides, so the bar adds no gap
  /// next to them. The application name is a menu title with its own
  /// padding, which is why it sits flush against the system menu.
  static bool tight(String id) => id == app || repeats(id);

  /// Whether the bar puts a part gap between two neighbours.
  static bool gapBetween(String before, String after) =>
      !tight(before) && !tight(after);
}

/// Recursively normalizes [value] into an immutable JSON-safe value, or returns
/// `null` if it cannot be represented cleanly in JSON.
Object? sanitizeJsonOptionValue(Object? value) {
  if (value == null || value is bool || value is String) return value;
  if (value is num) return value.isFinite ? value : null;
  if (value is List) {
    final items = <Object?>[];
    for (final item in value) {
      if (item == null) {
        items.add(null);
      } else {
        final normalized = sanitizeJsonOptionValue(item);
        if (normalized != null) items.add(normalized);
      }
    }
    return List<Object?>.unmodifiable(items);
  }
  if (value is Map) {
    final cleaned = <String, Object?>{};
    for (final entry in value.entries) {
      if (entry.key is! String) continue;
      final key = (entry.key as String).trim();
      if (key.isEmpty) continue;
      if (entry.value == null) {
        cleaned[key] = null;
      } else {
        final normalized = sanitizeJsonOptionValue(entry.value);
        if (normalized != null) cleaned[key] = normalized;
      }
    }
    return Map<String, Object?>.unmodifiable(cleaned);
  }
  return null;
}

/// Sanitizes a single option map (`Map<String, Object?>`).
Map<String, Object?> sanitizeOptionMap(Object? raw) {
  if (raw is! Map) return const <String, Object?>{};
  final cleaned = <String, Object?>{};
  for (final entry in raw.entries) {
    if (entry.key is! String) continue;
    final key = (entry.key as String).trim();
    if (key.isEmpty) continue;
    if (entry.value == null) continue;
    final normalized = sanitizeJsonOptionValue(entry.value);
    if (normalized != null) {
      cleaned[key] = normalized;
    }
  }
  return Map<String, Object?>.unmodifiable(cleaned);
}

/// Parses and sanitizes a map of per-id option maps (`id -> {optionKey: val}`).
Map<String, Map<String, Object?>> parseScopedOptionMaps(
  Object? raw, {
  bool Function(String id)? acceptKey,
}) {
  if (raw is! Map) return const <String, Map<String, Object?>>{};
  final result = <String, Map<String, Object?>>{};
  for (final entry in raw.entries) {
    if (entry.key is! String) continue;
    final id = (entry.key as String).trim();
    if (id.isEmpty) continue;
    if (acceptKey != null && !acceptKey(id)) continue;
    final options = sanitizeOptionMap(entry.value);
    if (options.isNotEmpty) {
      result[id] = options;
    }
  }
  return Map<String, Map<String, Object?>>.unmodifiable(result);
}

/// Deep equality for two `Map<String, Map<String, Object?>>` structures.
bool scopedOptionMapsEqual(
  Map<String, Map<String, Object?>> a,
  Map<String, Map<String, Object?>> b,
) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    final other = b[entry.key];
    if (other == null || !_jsonMapEquals(entry.value, other)) return false;
  }
  return true;
}

bool _jsonMapEquals(Map<String, Object?> a, Map<String, Object?> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (!b.containsKey(entry.key) ||
        !_jsonValueEquals(entry.value, b[entry.key])) {
      return false;
    }
  }
  return true;
}

bool _jsonListEquals(List<Object?> a, List<Object?> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!_jsonValueEquals(a[i], b[i])) return false;
  }
  return true;
}

bool _jsonValueEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map<String, Object?> && b is Map<String, Object?>) {
    return _jsonMapEquals(a, b);
  }
  if (a is List<Object?> && b is List<Object?>) {
    return _jsonListEquals(a, b);
  }
  return a == b;
}

int _hashJsonValue(Object? value) => switch (value) {
  Map<String, Object?> m => Object.hashAllUnordered(<Object>[
    for (final entry in m.entries)
      Object.hash(entry.key, _hashJsonValue(entry.value)),
  ]),
  List<Object?> l => Object.hashAll(<Object>[
    for (final item in l) _hashJsonValue(item),
  ]),
  _ => value.hashCode,
};

/// Hashes a `Map<String, Map<String, Object?>>` consistently with
/// [scopedOptionMapsEqual].
int hashScopedOptionMaps(Map<String, Map<String, Object?>> maps) =>
    Object.hashAllUnordered(<Object>[
      for (final entry in maps.entries)
        Object.hash(entry.key, _hashJsonValue(entry.value)),
    ]);

/// What sits in the bar's start, centre and end, in order, along with optional
/// per-part options.
class BarZones {
  const BarZones({
    this.start = const <String>[],
    this.center = const <String>[],
    this.end = const <String>[],
    this.partOptions = const <String, Map<String, Object?>>{},
  });

  /// The layout the bar had before zones were stored, from the settings that
  /// decided it then. [workspaces] is the old placement's key.
  factory BarZones.legacy({
    required bool systemMenu,
    required bool appMenu,
    required bool island,
    required String workspaces,
    Map<String, Map<String, Object?>> partOptions =
        const <String, Map<String, Object?>>{},
  }) => BarZones(
    start: <String>[
      if (systemMenu) BarPart.system,
      if (workspaces == 'leading') ...<String>[
        // The switcher kept its gap even with no system menu before it.
        if (!systemMenu) BarPart.gap,
        BarPart.workspaces,
      ],
      if (appMenu) BarPart.app,
    ],
    center: <String>[if (island) BarPart.island],
    end: <String>[
      if (workspaces == 'trailing') BarPart.workspaces,
      BarPart.status,
      BarPart.clock,
    ],
    partOptions: partOptions,
  );

  /// Reads zones and optional `partOptions` from a JSON map.
  factory BarZones.fromJson(Map<String, dynamic> json) {
    List<String> parts(String key) => <String>[
      if (json[key] case final List<dynamic> list)
        for (final id in list)
          if (id is String) id,
    ];
    return BarZones(
      start: parts('start'),
      center: parts('center'),
      end: parts('end'),
      partOptions: parsePartOptions(json['partOptions']),
    ).sanitized();
  }

  static const int count = 3;

  final List<String> start;
  final List<String> center;
  final List<String> end;

  /// Per-part configuration options, keyed by part id.
  final Map<String, Map<String, Object?>> partOptions;

  static Map<String, Map<String, Object?>> parsePartOptions(Object? raw) =>
      parseScopedOptionMaps(raw, acceptKey: BarPart.valid);

  static Map<String, Map<String, Object?>> sanitizePartOptions(
    Map<String, Map<String, Object?>> raw,
  ) => parseScopedOptionMaps(raw, acceptKey: BarPart.valid);

  static Map<String, Map<String, Object?>> partOptionsToJson(
    Map<String, Map<String, Object?>> options,
  ) {
    final cleaned = sanitizePartOptions(options);
    return <String, Map<String, Object?>>{
      for (final entry in cleaned.entries)
        entry.key: Map<String, Object?>.of(entry.value),
    };
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'start': List<String>.of(start),
    'center': List<String>.of(center),
    'end': List<String>.of(end),
    if (partOptions.isNotEmpty) 'partOptions': partOptionsToJson(partOptions),
  };

  BarZones copyWith({
    List<String>? start,
    List<String>? center,
    List<String>? end,
    Map<String, Map<String, Object?>>? partOptions,
  }) => BarZones(
    start: start ?? this.start,
    center: center ?? this.center,
    end: end ?? this.end,
    partOptions: partOptions == null
        ? this.partOptions
        : sanitizePartOptions(partOptions),
  );

  /// Options configured for part [id], or an empty map when unset.
  Map<String, Object?> optionsFor(String id) =>
      partOptions[id] ?? const <String, Object?>{};

  /// Typed lookup helper for option [key] of part [id].
  T? optionOf<T>(String id, String key) {
    final value = partOptions[id]?[key];
    return value is T ? value : null;
  }

  /// Replaces the option map for part [id]. Empty maps clear the entry.
  BarZones withPartOptions(String id, Map<String, Object?> options) {
    final next = <String, Map<String, Object?>>{
      for (final entry in partOptions.entries) entry.key: entry.value,
    };
    final cleaned = sanitizeOptionMap(options);
    if (cleaned.isEmpty || !BarPart.valid(id)) {
      next.remove(id);
    } else {
      next[id] = cleaned;
    }
    return copyWith(partOptions: next);
  }

  /// Updates a single option [key] for part [id]; passing `null` removes it.
  BarZones withPartOption(String id, String key, Object? value) {
    final current = Map<String, Object?>.of(optionsFor(id));
    if (value == null) {
      current.remove(key);
    } else {
      current[key] = value;
    }
    return withPartOptions(id, current);
  }

  /// Removes all stored options for part [id].
  BarZones withoutPartOptions(String id) {
    if (!partOptions.containsKey(id)) return this;
    final next = Map<String, Map<String, Object?>>.of(partOptions)..remove(id);
    return copyWith(partOptions: next);
  }

  List<String> zone(int index) => switch (index) {
    0 => start,
    1 => center,
    _ => end,
  };

  BarZones _with(int index, List<String> parts) => BarZones(
    start: index == 0 ? parts : start,
    center: index == 1 ? parts : center,
    end: index == 2 ? parts : end,
    partOptions: partOptions,
  );

  Iterable<String> get parts => <String>[...start, ...center, ...end];

  bool contains(String id) => zoneOf(id) != null;

  /// The zone [id] sits in, or null.
  int? zoneOf(String id) {
    for (var index = 0; index < count; index++) {
      if (zone(index).contains(id)) return index;
    }
    return null;
  }

  /// Status items placed on their own; the cluster leaves these out.
  Set<String> get loneStatusItems => <String>{
    for (final id in parts) ?BarPart.statusItemOf(id),
  };

  /// Drops what the bar cannot draw: invalid ids, a second copy of a part
  /// that may appear once, and an island outside the centre, where it has
  /// nothing to hang from. Valid registered `KitPart`s and `custom.*` parts
  /// are preserved.
  BarZones sanitized() {
    final seen = <String>{};
    List<String> clean(int index) => <String>[
      for (final id in zone(index))
        if (BarPart.valid(id) &&
            (id != BarPart.island || index == 1) &&
            (BarPart.repeats(id) || seen.add(id)))
          id,
    ];
    return BarZones(
      start: clean(0),
      center: clean(1),
      end: clean(2),
      partOptions: sanitizePartOptions(partOptions),
    );
  }

  BarZones without(String id) => BarZones(
    start: <String>[...start.where((part) => part != id)],
    center: <String>[...center.where((part) => part != id)],
    end: <String>[...end.where((part) => part != id)],
    partOptions: partOptions,
  );

  /// Puts [id] into zone [index] at [at] (the end when null). A part that
  /// may appear once leaves the place it had.
  BarZones inserted(int index, String id, [int? at]) {
    final base = BarPart.repeats(id) ? this : without(id);
    final parts = List<String>.of(base.zone(index));
    parts.insert((at ?? parts.length).clamp(0, parts.length), id);
    return base._with(index, parts).sanitized();
  }

  BarZones removedAt(int index, int at) {
    final parts = List<String>.of(zone(index));
    if (at < 0 || at >= parts.length) return this;
    parts.removeAt(at);
    return _with(index, parts);
  }

  /// Moves the part at [at] of zone [index] by [by] places inside its zone.
  /// Returns the zones and where the part is now.
  (BarZones, int, int) shifted(int index, int at, int by) {
    final parts = List<String>.of(zone(index));
    final to = at + by;
    if (at < 0 || at >= parts.length || to < 0 || to >= parts.length) {
      return (this, index, at);
    }
    parts.insert(to, parts.removeAt(at));
    return (_with(index, parts), index, to);
  }

  /// Moves the part at [at] of zone [index] into the zone [by] steps away:
  /// onto its near end, so the part travels the shortest way along the bar.
  (BarZones, int, int) carried(int index, int at, int by) {
    final target = index + by;
    final from = zone(index);
    if (at < 0 || at >= from.length || target < 0 || target >= count) {
      return (this, index, at);
    }
    final id = from[at];
    if (id == BarPart.island && target != 1) return (this, index, at);
    final to = by > 0 ? 0 : zone(target).length;
    final next = removedAt(index, at)._insertRaw(target, id, to);
    return (next, target, to);
  }

  BarZones _insertRaw(int index, String id, int at) {
    final parts = List<String>.of(zone(index))..insert(at, id);
    return _with(index, parts);
  }

  /// A zone cut at its separators, for a bar that draws each run as its own
  /// segment. Empty runs are dropped.
  static List<List<String>> segments(List<String> zone) {
    final runs = <List<String>>[<String>[]];
    for (final id in zone) {
      if (id == BarPart.separator) {
        runs.add(<String>[]);
      } else {
        runs.last.add(id);
      }
    }
    return <List<String>>[
      for (final run in runs)
        if (run.isNotEmpty) run,
    ];
  }

  static bool _same(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }

  @override
  bool operator ==(Object other) =>
      other is BarZones &&
      _same(start, other.start) &&
      _same(center, other.center) &&
      _same(end, other.end) &&
      scopedOptionMapsEqual(partOptions, other.partOptions);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(start),
    Object.hashAll(center),
    Object.hashAll(end),
    hashScopedOptionMaps(partOptions),
  );

  @override
  String toString() => partOptions.isEmpty
      ? 'BarZones($start | $center | $end)'
      : 'BarZones($start | $center | $end, partOptions: $partOptions)';
}
