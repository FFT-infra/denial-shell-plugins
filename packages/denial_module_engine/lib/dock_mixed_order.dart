/// Pure-Dart DMS-grade unified mixed-unit Dock item order model.
///
/// Allows pinned apps, app groups, arbitrary embedded bar/script widgets,
/// launcher, running-apps stream, stacks/accessories, minimized windows,
/// trash, dividers, and spacers to be freely interleaved inside one `order[]`
/// list per Dock instance while keeping zero-drift compatibility when `null`.
library;

import 'src/surface_instance_parse_helpers.dart';

/// Item types supported inside a unified mixed-unit Dock `order[]` sequence.
enum DockOrderItemKind {
  app,
  appGroup,
  widget,
  launcher,
  runningApps,
  stacks,
  minimized,
  trash,
  divider,
  spacer;

  static DockOrderItemKind parse(Object? raw) {
    final s = raw?.toString().trim() ?? '';
    for (final v in values) {
      if (v.name == s) return v;
    }
    return DockOrderItemKind.widget;
  }

  /// Structural placeholders that appear at most once in a Dock order list.
  bool get isSingleton =>
      this == launcher ||
      this == runningApps ||
      this == stacks ||
      this == minimized ||
      this == trash;
}

/// One ordered entry in a Dock instance's unified mixed-unit `dockOrder`.
class DockOrderItem {
  const DockOrderItem({
    required this.id,
    required this.kind,
    this.refId = '',
    this.options = const <String, Object?>{},
  });

  final String id;
  final DockOrderItemKind kind;

  /// Target identifier: appId for `app`, group id for `appGroup`, bar part or
  /// widget id for `widget`, or empty/key for structural kinds.
  final String refId;

  final Map<String, Object?> options;

  DockOrderItem copyWith({
    String? id,
    DockOrderItemKind? kind,
    String? refId,
    Map<String, Object?>? options,
  }) => DockOrderItem(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    refId: refId ?? this.refId,
    options: options ?? this.options,
  );

  DockOrderItem normalized() => DockOrderItem(
    id: id.trim(),
    kind: kind,
    refId: refId.trim(),
    options: Map<String, Object?>.unmodifiable(options),
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'kind': kind.name,
    if (refId.isNotEmpty) 'refId': refId,
    if (options.isNotEmpty) 'options': Map<String, Object?>.of(options),
  };

  static DockOrderItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = DockOrderItemKind.parse(raw['kind']);
    final refId = raw['refId']?.toString().trim() ?? '';
    final rawId = raw['id']?.toString().trim() ?? '';
    final id = rawId.isNotEmpty
        ? rawId
        : (refId.isNotEmpty ? '${kind.name}:$refId' : kind.name);
    if (id.isEmpty) return null;
    final rawOpts = raw['options'];
    final opts = <String, Object?>{
      if (rawOpts is Map)
        for (final entry in rawOpts.entries)
          if (entry.key != null) entry.key.toString(): entry.value,
    };
    return DockOrderItem(
      id: id,
      kind: kind,
      refId: refId,
      options: Map<String, Object?>.unmodifiable(opts),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! DockOrderItem ||
        other.id != id ||
        other.kind != kind ||
        other.refId != refId ||
        other.options.length != options.length) {
      return false;
    }
    for (final entry in options.entries) {
      if (other.options[entry.key] != entry.value) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    refId,
    Object.hashAll(
      options.entries.map((e) => Object.hash(e.key, e.value)),
    ),
  );
}

String _normalizeAppRef(String raw) {
  final lower = raw.trim().toLowerCase();
  if (lower.endsWith('.desktop')) {
    return lower.substring(0, lower.length - 8);
  }
  return lower;
}

/// Validates and deduplicates [raw] into an immutable `DockOrderItem` list.
///
/// Singleton structural kinds (`launcher`, `runningApps`, `stacks`,
/// `minimized`, `trash`) appear at most once; `app` entries are deduplicated
/// by canonical app id; multiple `widget`, `divider`, and `spacer` entries are
/// preserved with unique `id` values.
List<DockOrderItem> sanitizeDockOrder(List<DockOrderItem> raw) {
  final out = <DockOrderItem>[];
  final seenIds = <String>{};
  final seenSingleton = <DockOrderItemKind>{};
  final seenApps = <String>{};
  final seenGroups = <String>{};

  for (final item in raw) {
    final norm = item.normalized();
    if (norm.id.isEmpty) continue;
    if (norm.kind.isSingleton && !seenSingleton.add(norm.kind)) continue;
    if (norm.kind == DockOrderItemKind.app) {
      final appKey = _normalizeAppRef(norm.refId);
      if (appKey.isEmpty || !seenApps.add(appKey)) continue;
    }
    if (norm.kind == DockOrderItemKind.appGroup) {
      if (norm.refId.isEmpty || !seenGroups.add(norm.refId)) continue;
    }
    if (norm.kind == DockOrderItemKind.widget && norm.refId.isEmpty) continue;

    var uniqueId = norm.id;
    var suffix = 2;
    while (!seenIds.add(uniqueId)) {
      uniqueId = '${norm.id}_$suffix';
      suffix++;
    }
    out.add(uniqueId == norm.id ? norm : norm.copyWith(id: uniqueId));
  }
  return List<DockOrderItem>.unmodifiable(out);
}

/// Parses a JSON list into a sanitized `DockOrderItem` list (or `null` when
/// absent/invalid).
List<DockOrderItem>? parseDockOrderList(Object? raw) {
  if (raw is! List) return null;
  final parsed = <DockOrderItem>[
    for (final entry in raw)
      if (DockOrderItem.fromJson(entry) case final item?) item,
  ];
  return sanitizeDockOrder(parsed);
}

/// Generates the canonical default mixed-unit order matching legacy
/// `DockZones` + `pinnedAppIds` + `embeddedWidgets` placement.
List<DockOrderItem> deriveDefaultDockOrder({
  required List<String> pinnedAppIds,
  List<String> leadingParts = const <String>['dock.launcher'],
  List<String> trailingParts = const <String>['dock.stacks', 'dock.trash'],
  List<String> embeddedWidgets = const <String>[],
  List<String> appGroupIds = const <String>[],
  bool showTrash = true,
  bool showRunningApps = true,
  bool showMinimized = true,
}) {
  final out = <DockOrderItem>[];
  var dividers = 0;
  var spacers = 0;
  var widgets = 0;

  void addZonePart(String rawId) {
    final id = rawId.trim();
    if (id.isEmpty || id == 'dock.flex') return;
    switch (id) {
      case 'dock.launcher':
        out.add(const DockOrderItem(id: 'launcher', kind: DockOrderItemKind.launcher));
      case 'dock.stacks':
        out.add(const DockOrderItem(id: 'stacks', kind: DockOrderItemKind.stacks));
      case 'dock.trash':
        if (showTrash) {
          out.add(const DockOrderItem(id: 'trash', kind: DockOrderItemKind.trash));
        }
      case 'dock.divider':
        out.add(
          DockOrderItem(id: 'divider_${++dividers}', kind: DockOrderItemKind.divider),
        );
      case 'dock.spacer':
        out.add(
          DockOrderItem(id: 'spacer_${++spacers}', kind: DockOrderItemKind.spacer),
        );
      default:
        out.add(
          DockOrderItem(
            id: 'widget:${id}_${++widgets}',
            kind: DockOrderItemKind.widget,
            refId: id,
          ),
        );
    }
  }

  for (final p in leadingParts) {
    addZonePart(p);
  }
  if (out.isNotEmpty && (pinnedAppIds.isNotEmpty || appGroupIds.isNotEmpty)) {
    out.add(
      DockOrderItem(id: 'divider_${++dividers}', kind: DockOrderItemKind.divider),
    );
  }
  for (final appId in cleanStrList(pinnedAppIds)) {
    out.add(
      DockOrderItem(
        id: 'app:${_normalizeAppRef(appId)}',
        kind: DockOrderItemKind.app,
        refId: appId,
      ),
    );
  }
  for (final gid in cleanStrList(appGroupIds)) {
    out.add(
      DockOrderItem(
        id: 'group:$gid',
        kind: DockOrderItemKind.appGroup,
        refId: gid,
      ),
    );
  }
  if (showRunningApps) {
    out.add(
      const DockOrderItem(id: 'runningApps', kind: DockOrderItemKind.runningApps),
    );
  }
  if (showMinimized) {
    out.add(
      const DockOrderItem(id: 'minimized', kind: DockOrderItemKind.minimized),
    );
  }

  final extraWidgets = <String>[
    for (final w in cleanStrList(embeddedWidgets))
      if (!leadingParts.contains(w) && !trailingParts.contains(w)) w,
  ];
  for (final w in extraWidgets) {
    out.add(
      DockOrderItem(
        id: 'widget:${w}_${++widgets}',
        kind: DockOrderItemKind.widget,
        refId: w,
      ),
    );
  }
  for (final p in trailingParts) {
    addZonePart(p);
  }
  return sanitizeDockOrder(out);
}

/// Moves the item at [fromIndex] to [toIndex] cleanly.
List<DockOrderItem> reorderDockOrder(
  List<DockOrderItem> items,
  int fromIndex,
  int toIndex,
) {
  if (fromIndex < 0 ||
      fromIndex >= items.length ||
      toIndex < 0 ||
      toIndex >= items.length ||
      fromIndex == toIndex) {
    return items;
  }
  final next = List<DockOrderItem>.of(items);
  final moved = next.removeAt(fromIndex);
  next.insert(toIndex, moved);
  return sanitizeDockOrder(next);
}

/// Inserts [item] at [index] (clamped to `[0, items.length]`).
List<DockOrderItem> insertDockOrderItem(
  List<DockOrderItem> items,
  DockOrderItem item,
  int index,
) {
  final clamped = index.clamp(0, items.length).toInt();
  final next = List<DockOrderItem>.of(items)..insert(clamped, item);
  return sanitizeDockOrder(next);
}

/// Removes the entry matching [id].
List<DockOrderItem> removeDockOrderItem(List<DockOrderItem> items, String id) {
  final next = <DockOrderItem>[
    for (final item in items)
      if (item.id != id) item,
  ];
  return List<DockOrderItem>.unmodifiable(next);
}

/// Removes entries matching `(kind, refId)` (comparing app ids canonically).
List<DockOrderItem> removeDockOrderByRef(
  List<DockOrderItem> items,
  DockOrderItemKind kind,
  String refId,
) {
  final target = kind == DockOrderItemKind.app
      ? _normalizeAppRef(refId)
      : refId.trim();
  final next = <DockOrderItem>[
    for (final item in items)
      if (item.kind != kind ||
          (kind == DockOrderItemKind.app
              ? _normalizeAppRef(item.refId) != target
              : item.refId.trim() != target))
        item,
  ];
  return List<DockOrderItem>.unmodifiable(next);
}
