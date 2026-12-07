/// Pure-Dart model for user-placed desktop layer widgets and auto-height-safe
/// normalized geometry serialization.
///
/// Kept free of Flutter imports so unit tests execute directly under `dart`.
library;

/// Built-in desktop widget kinds users can add directly inside Desktop Edit Mode.
enum KitDesktopWidgetKind {
  clock(
    id: 'clock',
    label: 'Clock',
    zhLabel: '时钟',
    iconName: 'clock',
    defaultWidth: 260,
    defaultHeight: null,
  ),
  weather(
    id: 'weather',
    label: 'Weather',
    zhLabel: '天气',
    iconName: 'cloud.sun.fill',
    defaultWidth: 300,
    defaultHeight: null,
  ),
  media(
    id: 'media',
    label: 'Media & Lyrics',
    zhLabel: '媒体与歌词',
    iconName: 'play.fill',
    defaultWidth: 300,
    defaultHeight: null,
  ),
  system(
    id: 'system',
    label: 'System Monitor',
    zhLabel: '系统监控',
    iconName: 'cpu',
    defaultWidth: 290,
    defaultHeight: null,
  ),
  note(
    id: 'note',
    label: 'Quick Note',
    zhLabel: '便签',
    iconName: 'clipboard',
    defaultWidth: 260,
    defaultHeight: null,
  );

  const KitDesktopWidgetKind({
    required this.id,
    required this.label,
    required this.zhLabel,
    required this.iconName,
    required this.defaultWidth,
    required this.defaultHeight,
  });

  final String id;
  final String label;
  final String zhLabel;
  final String iconName;
  final double defaultWidth;

  /// Null means auto-height (intrinsic content height, never truncated to 140px).
  final double? defaultHeight;

  static KitDesktopWidgetKind? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final clean = raw.trim().toLowerCase();
    for (final kind in values) {
      if (kind.id == clean) return kind;
    }
    return null;
  }

  /// Infers a fallback [KitDesktopWidgetKind] for a `KitWidgetRegistry` widget ID.
  static KitDesktopWidgetKind inferForWidgetId(String widgetId) {
    switch (widgetId.trim().toLowerCase()) {
      case 'clock':
      case 'worldclock':
      case 'timer':
      case 'pomodoro':
      case 'stopwatch':
      case 'countdown':
      case 'calendar':
        return KitDesktopWidgetKind.clock;
      case 'weather':
        return KitDesktopWidgetKind.weather;
      case 'media':
      case 'audio':
        return KitDesktopWidgetKind.media;
      case 'notes':
      case 'reminders':
      case 'todo':
        return KitDesktopWidgetKind.note;
      default:
        return KitDesktopWidgetKind.system;
    }
  }
}

/// Serializable user desktop widget entry stored under `kitStore['desktopWidgets']`.
class KitDesktopWidgetItem {
  const KitDesktopWidgetItem({
    required this.id,
    required this.kind,
    this.title = '',
    this.noteText = '',
    this.outputName = '',
    this.widgetId = '',
    this.options = const <String, Object?>{},
    this.rotationDeg = 0.0,
    this.zOrder = 0,
    this.sizePreset = 'M',
  });

  final String id;
  final KitDesktopWidgetKind kind;
  final String title;
  final String noteText;

  /// Empty means primary/default display; non-empty pins widget to that output.
  final String outputName;

  /// Empty uses legacy [kind] template; non-empty renders via `KitWidgetRegistry`.
  final String widgetId;

  /// Per-widget options (`noteText`, `noteFontSize`, `noteColor`, `clock24h`, etc.).
  final Map<String, Object?> options;

  /// Rotation in degrees normalized to `[0, 360)`.
  final double rotationDeg;

  /// Ascending layer order on the desktop canvas.
  final int zOrder;

  /// Compact size preset (`'S'`, `'M'`, `'L'`).
  final String sizePreset;

  /// Canonical `desktopLayer` surface ID for this user widget.
  String get surfaceId => 'user.desktop.$id';

  /// Effective note body text synced across [noteText] and `options['noteText']`.
  String get effectiveNoteText {
    if (noteText.isNotEmpty) return noteText;
    final opt = options['noteText'];
    return opt is String ? opt : '';
  }

  /// Normalized rotation angle in `[0, 360)`.
  double get normalizedRotationDeg => normalizeRotationDeg(rotationDeg);

  /// Normalized size preset (`'S'`, `'M'`, or `'L'`).
  String get normalizedSizePreset => normalizeSizePreset(sizePreset);

  static double normalizeRotationDeg(double raw) {
    if (!raw.isFinite) return 0.0;
    final norm = ((raw % 360.0) + 360.0) % 360.0;
    return (norm - 360.0).abs() < 1e-6 || norm.abs() < 1e-6 ? 0.0 : norm;
  }

  static String normalizeSizePreset(String? raw) {
    switch (raw?.trim().toUpperCase()) {
      case 'S':
        return 'S';
      case 'L':
        return 'L';
      default:
        return 'M';
    }
  }

  KitDesktopWidgetItem copyWith({
    String? id,
    KitDesktopWidgetKind? kind,
    String? title,
    String? noteText,
    String? outputName,
    String? widgetId,
    Map<String, Object?>? options,
    double? rotationDeg,
    int? zOrder,
    String? sizePreset,
  }) {
    final nextOptions = options != null
        ? Map<String, Object?>.of(options)
        : Map<String, Object?>.of(this.options);
    var nextNoteText = noteText ?? this.noteText;
    if (noteText != null) {
      if (noteText.isEmpty) {
        nextOptions.remove('noteText');
      } else if (options == null || nextOptions.isNotEmpty || this.options.containsKey('noteText')) {
        nextOptions['noteText'] = noteText;
      }
    } else if (options != null && nextOptions.containsKey('noteText')) {
      nextNoteText = nextOptions['noteText']?.toString() ?? '';
    }
    return KitDesktopWidgetItem(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      title: title ?? this.title,
      noteText: nextNoteText,
      outputName: outputName ?? this.outputName,
      widgetId: widgetId ?? this.widgetId,
      options: Map<String, Object?>.unmodifiable(nextOptions),
      rotationDeg: normalizeRotationDeg(rotationDeg ?? this.rotationDeg),
      zOrder: zOrder ?? this.zOrder,
      sizePreset: normalizeSizePreset(sizePreset ?? this.sizePreset),
    );
  }

  Map<String, Object?> toJson() {
    final rot = normalizedRotationDeg;
    final preset = normalizedSizePreset;
    return <String, Object?>{
      'id': id,
      'kind': kind.id,
      if (title.isNotEmpty) 'title': title,
      if (noteText.isNotEmpty) 'noteText': noteText,
      if (outputName.isNotEmpty) 'outputName': outputName,
      if (widgetId.isNotEmpty) 'widgetId': widgetId,
      if (options.isNotEmpty) 'options': _cloneJsonValue(options),
      if (rot != 0.0) 'rotationDeg': rot,
      if (zOrder != 0) 'zOrder': zOrder,
      if (preset != 'M') 'sizePreset': preset,
    };
  }

  static KitDesktopWidgetItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    final widgetId = raw['widgetId']?.toString().trim() ?? '';
    final parsedKind = KitDesktopWidgetKind.tryParse(raw['kind']?.toString());
    final kind = parsedKind ??
        (widgetId.isNotEmpty
            ? KitDesktopWidgetKind.inferForWidgetId(widgetId)
            : null);
    if (id.isEmpty || kind == null) return null;
    final parsedOptions = _parseOptionsMap(raw['options']);
    var noteText = raw['noteText']?.toString() ?? '';
    if (noteText.isEmpty && parsedOptions['noteText'] is String) {
      noteText = parsedOptions['noteText'] as String;
    }
    final rawRot = raw['rotationDeg'];
    final rot = rawRot is num && rawRot.isFinite
        ? normalizeRotationDeg(rawRot.toDouble())
        : 0.0;
    final rawZ = raw['zOrder'];
    final zOrder = rawZ is num && rawZ.isFinite ? rawZ.round() : 0;
    return KitDesktopWidgetItem(
      id: id,
      kind: kind,
      title: raw['title']?.toString() ?? '',
      noteText: noteText,
      outputName: raw['outputName']?.toString().trim() ?? '',
      widgetId: widgetId,
      options: parsedOptions,
      rotationDeg: rot,
      zOrder: zOrder,
      sizePreset: normalizeSizePreset(raw['sizePreset']?.toString()),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is KitDesktopWidgetItem &&
          other.id == id &&
          other.kind == kind &&
          other.title == title &&
          other.noteText == noteText &&
          other.outputName == outputName &&
          other.widgetId == widgetId &&
          other.normalizedRotationDeg == normalizedRotationDeg &&
          other.zOrder == zOrder &&
          other.normalizedSizePreset == normalizedSizePreset &&
          _deepEquals(other.options, options);

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    title,
    noteText,
    outputName,
    widgetId,
    normalizedRotationDeg,
    zOrder,
    normalizedSizePreset,
    _deepHash(options),
  );
}

/// Normalized geometry record for a desktop surface.
///
/// When [height] is null, the surface sizes intrinsically to its content height
/// rather than being clipped to an artificial fallback height.
class KitDesktopSurfaceGeo {
  const KitDesktopSurfaceGeo({
    this.xNorm,
    this.yNorm,
    this.width,
    this.height,
    this.rotationDeg,
    this.zOrder,
  });

  final double? xNorm;
  final double? yNorm;
  final double? width;
  final double? height;
  final double? rotationDeg;
  final int? zOrder;

  KitDesktopSurfaceGeo copyWith({
    double? xNorm,
    double? yNorm,
    double? width,
    double? Function()? height,
    double? Function()? rotationDeg,
    int? Function()? zOrder,
  }) => KitDesktopSurfaceGeo(
    xNorm: xNorm ?? this.xNorm,
    yNorm: yNorm ?? this.yNorm,
    width: width ?? this.width,
    height: height != null ? height() : this.height,
    rotationDeg: rotationDeg != null ? rotationDeg() : this.rotationDeg,
    zOrder: zOrder != null ? zOrder() : this.zOrder,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    if (xNorm != null) 'xNorm': xNorm!.clamp(0.0, 1.0),
    if (yNorm != null) 'yNorm': yNorm!.clamp(0.0, 1.0),
    if (width != null) 'width': width!.clamp(120.0, 4096.0),
    if (height != null) 'height': height!.clamp(64.0, 4096.0),
    if (rotationDeg != null && rotationDeg!.isFinite)
      'rotationDeg': KitDesktopWidgetItem.normalizeRotationDeg(rotationDeg!),
    if (zOrder != null) 'zOrder': zOrder,
  };

  static KitDesktopSurfaceGeo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    double? numOrNull(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
    final rawRot = numOrNull(raw['rotationDeg']);
    final rawZ = raw['zOrder'];
    return KitDesktopSurfaceGeo(
      xNorm: numOrNull(raw['xNorm']),
      yNorm: numOrNull(raw['yNorm']),
      width: numOrNull(raw['width']),
      height: numOrNull(raw['height']),
      rotationDeg: rawRot != null
          ? KitDesktopWidgetItem.normalizeRotationDeg(rawRot)
          : null,
      zOrder: rawZ is num && rawZ.isFinite ? rawZ.round() : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is KitDesktopSurfaceGeo &&
          other.xNorm == xNorm &&
          other.yNorm == yNorm &&
          other.width == width &&
          other.height == height &&
          other.rotationDeg == rotationDeg &&
          other.zOrder == zOrder;

  @override
  int get hashCode =>
      Object.hash(xNorm, yNorm, width, height, rotationDeg, zOrder);
}

/// Computes the next persisted height for a desktop widget drag or resize commit.
///
/// Dragging an auto-height widget (`autoHeight == true` and not resized) ALWAYS
/// preserves `null` height so intrinsic layout is never truncated. When the user
/// begins resizing an auto-height widget, [measuredHeight] (from `RenderBox`) is
/// used as the starting height rather than a hardcoded fallback.
double? resolveCommittedDesktopWidgetHeight({
  required double? currentExplicitHeight,
  required bool resizedByUser,
  required double? measuredHeight,
  required double maxHeight,
}) {
  if (!resizedByUser) return currentExplicitHeight;
  final base = currentExplicitHeight ?? measuredHeight;
  if (base == null || !base.isFinite || base <= 0) return null;
  final hi = maxHeight < 64.0 ? 64.0 : maxHeight;
  return base.clamp(64.0, hi).toDouble();
}

Map<String, Object?> _parseOptionsMap(Object? raw) {
  if (raw is! Map || raw.isEmpty) return const <String, Object?>{};
  final out = <String, Object?>{};
  for (final entry in raw.entries) {
    final k = entry.key?.toString() ?? '';
    if (k.isEmpty) continue;
    out[k] = _cloneJsonValue(entry.value);
  }
  return Map<String, Object?>.unmodifiable(out);
}

Object? _cloneJsonValue(Object? value) {
  if (value is Map) {
    return Map<String, Object?>.unmodifiable(<String, Object?>{
      for (final e in value.entries)
        if (e.key != null) e.key.toString(): _cloneJsonValue(e.value),
    });
  }
  if (value is List) {
    return List<Object?>.unmodifiable(<Object?>[
      for (final item in value) _cloneJsonValue(item),
    ]);
  }
  return value;
}

bool _deepEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) return false;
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

int _deepHash(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((k) => k.toString()).toList()..sort();
    return Object.hashAll(<Object?>[
      for (final k in keys) Object.hash(k, _deepHash(value[k])),
    ]);
  }
  if (value is List) {
    return Object.hashAll(<Object?>[for (final v in value) _deepHash(v)]);
  }
  return value.hashCode;
}
