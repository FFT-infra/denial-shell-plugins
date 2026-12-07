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
}

/// Serializable user desktop widget entry stored under `kitStore['desktopWidgets']`.
class KitDesktopWidgetItem {
  const KitDesktopWidgetItem({
    required this.id,
    required this.kind,
    this.title = '',
    this.noteText = '',
  });

  final String id;
  final KitDesktopWidgetKind kind;
  final String title;
  final String noteText;

  /// Canonical `desktopLayer` surface ID for this user widget.
  String get surfaceId => 'user.desktop.$id';

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'kind': kind.id,
    if (title.isNotEmpty) 'title': title,
    if (noteText.isNotEmpty) 'noteText': noteText,
  };

  static KitDesktopWidgetItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    final kind = KitDesktopWidgetKind.tryParse(raw['kind']?.toString());
    if (id.isEmpty || kind == null) return null;
    return KitDesktopWidgetItem(
      id: id,
      kind: kind,
      title: raw['title']?.toString() ?? '',
      noteText: raw['noteText']?.toString() ?? '',
    );
  }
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
  });

  final double? xNorm;
  final double? yNorm;
  final double? width;
  final double? height;

  Map<String, Object?> toJson() => <String, Object?>{
    if (xNorm != null) 'xNorm': xNorm!.clamp(0.0, 1.0),
    if (yNorm != null) 'yNorm': yNorm!.clamp(0.0, 1.0),
    if (width != null) 'width': width!.clamp(120.0, 4096.0),
    if (height != null) 'height': height!.clamp(64.0, 4096.0),
  };

  static KitDesktopSurfaceGeo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    double? numOrNull(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
    return KitDesktopSurfaceGeo(
      xNorm: numOrNull(raw['xNorm']),
      yNorm: numOrNull(raw['yNorm']),
      width: numOrNull(raw['width']),
      height: numOrNull(raw['height']),
    );
  }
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
