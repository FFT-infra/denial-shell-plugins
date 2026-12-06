/// Pure-Dart multi-instance surface manifest schema and external runtime state
/// store for declarative shell surfaces (bars, docks, panels, drawers, islands,
/// desktop layers, OSDs, and screen corners).
///
/// Kept 100% pure-data and JSON-serializable (no Flutter callbacks or Widget
/// references) so future QuickJS / Luau script layers, native plugins, and user
/// `~/.config/denial/` manifests can author and mutate any surface cleanly.
library;

import 'dart:convert';

import 'mod_schema.dart';

/// Semantic role of a declarative surface instance inside a [ShellManifest].
enum ShellSurfaceRole {
  bar,
  dock,
  panel,
  drawer,
  island,
  desktopLayer,
  osd,
  screenCorners;

  static ShellSurfaceRole parse(Object? raw) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return ShellSurfaceRole.panel;
  }
}

/// Screen anchor determining how a surface positions itself within an output.
enum ShellSurfaceAnchor {
  topLeading,
  topCenter,
  topTrailing,
  bottomLeading,
  bottomCenter,
  bottomTrailing,
  leftFullHeight,
  rightFullHeight,
  leftCenter,
  rightCenter,
  center,
  fullScreen;

  static ShellSurfaceAnchor parse(Object? raw) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return ShellSurfaceAnchor.topTrailing;
  }
}

/// Visual backdrop material requested by a surface instance.
enum ShellSurfaceMaterial {
  inherit,
  liquidGlass,
  blur,
  solid,
  translucent,
  frameless;

  static ShellSurfaceMaterial parse(Object? raw) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return ShellSurfaceMaterial.inherit;
  }
}

/// Optional screen-edge flush/concave attachment for a surface.
enum ShellEdgeAttachment {
  none,
  topEdge,
  bottomEdge,
  leftEdge,
  rightEdge;

  static ShellEdgeAttachment parse(Object? raw) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return ShellEdgeAttachment.none;
  }
}

/// Pure-data edge insets in logical pixels.
class ShellSurfaceInsets {
  const ShellSurfaceInsets({
    this.top = 0,
    this.right = 0,
    this.bottom = 0,
    this.left = 0,
  });

  const ShellSurfaceInsets.all(double value)
    : top = value,
      right = value,
      bottom = value,
      left = value;

  final double top;
  final double right;
  final double bottom;
  final double left;

  Map<String, Object?> toJson() => <String, Object?>{
    'top': top,
    'right': right,
    'bottom': bottom,
    'left': left,
  };

  static ShellSurfaceInsets fromJson(Object? raw) {
    if (raw is! Map) return const ShellSurfaceInsets();
    double read(String key) => (raw[key] as num?)?.toDouble() ?? 0;
    return ShellSurfaceInsets(
      top: read('top'),
      right: read('right'),
      bottom: read('bottom'),
      left: read('left'),
    );
  }
}

/// Pure-data inner-rounded screen bezel overlay specification.
class ShellScreenCornersSpec {
  const ShellScreenCornersSpec({
    this.enabled = false,
    this.radius = 16,
    this.colorArgb = 0xff000000,
    this.opacity = 1.0,
  });

  final bool enabled;
  final double radius;
  final int colorArgb;
  final double opacity;

  Map<String, Object?> toJson() => <String, Object?>{
    'enabled': enabled,
    'radius': radius,
    'colorArgb': colorArgb,
    'opacity': opacity,
  };

  static ShellScreenCornersSpec fromJson(Object? raw) {
    if (raw is! Map) return const ShellScreenCornersSpec();
    return ShellScreenCornersSpec(
      enabled: raw['enabled'] == true,
      radius: ((raw['radius'] as num?)?.toDouble() ?? 16).clamp(0, 64),
      colorArgb: (raw['colorArgb'] as num?)?.toInt() ?? 0xff000000,
      opacity: ((raw['opacity'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 1.0),
    );
  }
}

/// Pure-data subpage inside a declarative panel or drawer surface, allowing
/// drill-in navigation (e.g. Wi-Fi, Bluetooth, Sound, Focus, Display) without
/// hardcoded Flutter route classes.
class ShellPanelSubpageSpec {
  const ShellPanelSubpageSpec({
    required this.id,
    required this.title,
    required this.zhTitle,
    required this.root,
  });

  final String id;
  final String title;
  final String zhTitle;
  final KitModNode root;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'zhTitle': zhTitle,
    'root': root.toJson(),
  };

  static ShellPanelSubpageSpec? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    if (id.isEmpty) return null;
    final rootRaw = raw['root'];
    if (rootRaw is! Map) return null;
    return ShellPanelSubpageSpec(
      id: id,
      title: raw['title']?.toString() ?? id,
      zhTitle: raw['zhTitle']?.toString() ?? raw['title']?.toString() ?? id,
      root: KitModNode.fromJson(rootRaw),
    );
  }
}

/// Pure-data specification for one surface instance inside a [ShellManifest].
///
/// Every instance owns its own stable [id], placement ([anchor], [insets],
/// [width], [height]), lifecycle ([autoHide], [reserveWorkArea]), visual
/// [material], and pure-data [root] / [subpages] node trees.
class ShellSurfaceSpec {
  const ShellSurfaceSpec({
    required this.id,
    required this.role,
    required this.root,
    this.slot = '',
    this.anchor = ShellSurfaceAnchor.topTrailing,
    this.edgeAttachment = ShellEdgeAttachment.none,
    this.material = ShellSurfaceMaterial.inherit,
    this.width,
    this.height,
    this.maxWidth,
    this.maxHeight,
    this.insets = const ShellSurfaceInsets(),
    this.cornerRadius = 18,
    this.padding = 14,
    this.autoHide = false,
    this.reserveWorkArea = false,
    this.dismissOnOutsideTap = true,
    this.scrimOpacity = 0.0,
    this.subpages = const <String, ShellPanelSubpageSpec>{},
  });

  final String id;
  final String slot;
  final ShellSurfaceRole role;
  final ShellSurfaceAnchor anchor;
  final ShellEdgeAttachment edgeAttachment;
  final ShellSurfaceMaterial material;
  final double? width;
  final double? height;
  final double? maxWidth;
  final double? maxHeight;
  final ShellSurfaceInsets insets;
  final double cornerRadius;
  final double padding;
  final bool autoHide;
  final bool reserveWorkArea;
  final bool dismissOnOutsideTap;
  final double scrimOpacity;
  final KitModNode root;
  final Map<String, ShellPanelSubpageSpec> subpages;

  /// Builds a [KitModSpec] wrapper referencing this surface's root or active
  /// subpage tree so [KitModRenderer] renders it directly.
  KitModSpec toModSpec({String? subpageId}) {
    final activeSub = subpageId == null ? null : subpages[subpageId];
    return KitModSpec(
      id: activeSub == null ? id : '$id.${activeSub.id}',
      name: activeSub?.title ?? id,
      hosts: <KitModHost>{
        role == ShellSurfaceRole.drawer
            ? KitModHost.drawer
            : KitModHost.controlCenter,
      },
      root: activeSub?.root ?? root,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'slot': slot,
    'role': role.name,
    'anchor': anchor.name,
    'edgeAttachment': edgeAttachment.name,
    'material': material.name,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    if (maxWidth != null) 'maxWidth': maxWidth,
    if (maxHeight != null) 'maxHeight': maxHeight,
    'insets': insets.toJson(),
    'cornerRadius': cornerRadius,
    'padding': padding,
    'autoHide': autoHide,
    'reserveWorkArea': reserveWorkArea,
    'dismissOnOutsideTap': dismissOnOutsideTap,
    'scrimOpacity': scrimOpacity,
    'root': root.toJson(),
    if (subpages.isNotEmpty)
      'subpages': <String, Object?>{
        for (final entry in subpages.entries) entry.key: entry.value.toJson(),
      },
  };

  static ShellSurfaceSpec? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    final rootRaw = raw['root'];
    if (id.isEmpty || rootRaw is! Map) return null;
    final subs = <String, ShellPanelSubpageSpec>{};
    final rawSubs = raw['subpages'];
    if (rawSubs is Map) {
      for (final entry in rawSubs.entries) {
        final parsed = ShellPanelSubpageSpec.fromJson(entry.value);
        if (parsed != null) subs[entry.key.toString()] = parsed;
      }
    }
    return ShellSurfaceSpec(
      id: id,
      slot: raw['slot']?.toString() ?? '',
      role: ShellSurfaceRole.parse(raw['role']),
      anchor: ShellSurfaceAnchor.parse(raw['anchor']),
      edgeAttachment: ShellEdgeAttachment.parse(raw['edgeAttachment']),
      material: ShellSurfaceMaterial.parse(raw['material']),
      width: (raw['width'] as num?)?.toDouble(),
      height: (raw['height'] as num?)?.toDouble(),
      maxWidth: (raw['maxWidth'] as num?)?.toDouble(),
      maxHeight: (raw['maxHeight'] as num?)?.toDouble(),
      insets: ShellSurfaceInsets.fromJson(raw['insets']),
      cornerRadius: (raw['cornerRadius'] as num?)?.toDouble() ?? 18,
      padding: (raw['padding'] as num?)?.toDouble() ?? 14,
      autoHide: raw['autoHide'] == true,
      reserveWorkArea: raw['reserveWorkArea'] == true,
      dismissOnOutsideTap: raw['dismissOnOutsideTap'] != false,
      scrimOpacity: ((raw['scrimOpacity'] as num?)?.toDouble() ?? 0.0).clamp(
        0.0,
        0.85,
      ),
      root: KitModNode.fromJson(rootRaw),
      subpages: Map<String, ShellPanelSubpageSpec>.unmodifiable(subs),
    );
  }
}

/// Top-level pure-data manifest describing all declarative surfaces and screen
/// corner geometry for one shell configuration.
class ShellManifest {
  const ShellManifest({
    required this.id,
    this.version = 1,
    this.screenCorners = const ShellScreenCornersSpec(),
    this.surfaces = const <ShellSurfaceSpec>[],
  });

  final String id;
  final int version;
  final ShellScreenCornersSpec screenCorners;
  final List<ShellSurfaceSpec> surfaces;

  ShellSurfaceSpec? surfaceById(String surfaceId) {
    for (final s in surfaces) {
      if (s.id == surfaceId) return s;
    }
    return null;
  }

  ShellSurfaceSpec? surfaceForSlot(String slot) {
    for (final s in surfaces) {
      if (s.slot == slot) return s;
    }
    return null;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'version': version,
    'screenCorners': screenCorners.toJson(),
    'surfaces': <Object?>[for (final s in surfaces) s.toJson()],
  };

  String toJsonString() => const JsonEncoder.withIndent('  ').convert(toJson());

  static ShellManifest? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    if (id.isEmpty) return null;
    final list = <ShellSurfaceSpec>[];
    final rawSurfaces = raw['surfaces'];
    if (rawSurfaces is List) {
      for (final item in rawSurfaces) {
        final parsed = ShellSurfaceSpec.fromJson(item);
        if (parsed != null) list.add(parsed);
      }
    }
    return ShellManifest(
      id: id,
      version: (raw['version'] as num?)?.toInt() ?? 1,
      screenCorners: ShellScreenCornersSpec.fromJson(raw['screenCorners']),
      surfaces: List<ShellSurfaceSpec>.unmodifiable(list),
    );
  }
}

/// External pure-Dart runtime state store keyed by `surfaceId`, keeping panel
/// subpage drill-in stacks and active surface state outside Flutter widgets.
class ShellSurfaceRuntimeStore {
  final Map<String, List<String>> _subpageStacks = <String, List<String>>{};
  final List<void Function()> _listeners = <void Function()>[];

  List<String> subpageStack(String surfaceId) =>
      List<String>.unmodifiable(_subpageStacks[surfaceId] ?? const <String>[]);

  String? activeSubpage(String surfaceId) {
    final stack = _subpageStacks[surfaceId];
    if (stack == null || stack.isEmpty) return null;
    return stack.last;
  }

  void pushSubpage(String surfaceId, String subpageId) {
    final stack = _subpageStacks.putIfAbsent(surfaceId, () => <String>[]);
    if (stack.isNotEmpty && stack.last == subpageId) return;
    stack.add(subpageId);
    _notify();
  }

  bool popSubpage(String surfaceId) {
    final stack = _subpageStacks[surfaceId];
    if (stack == null || stack.isEmpty) return false;
    stack.removeLast();
    if (stack.isEmpty) _subpageStacks.remove(surfaceId);
    _notify();
    return true;
  }

  void clearSubpages(String surfaceId) {
    if (_subpageStacks.remove(surfaceId) != null) _notify();
  }

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }
}

/// Registry holding pure-data [ShellManifest] records (built-ins + overrides)
/// queried generically by preset/manifest id with zero preset hardcoding in
/// host widgets.
class ShellManifestRegistry {
  final Map<String, ShellManifest> _builtins = <String, ShellManifest>{};
  final Map<String, ShellManifest> _overrides = <String, ShellManifest>{};
  final List<void Function()> _listeners = <void Function()>[];

  void registerBuiltin(ShellManifest manifest) {
    _builtins[manifest.id] = manifest;
    _notify();
  }

  void setOverride(ShellManifest manifest) {
    _overrides[manifest.id] = manifest;
    _notify();
  }

  void clearOverride(String id) {
    if (_overrides.remove(id) != null) _notify();
  }

  ShellManifest? resolve(String id) => _overrides[id] ?? _builtins[id];

  ShellSurfaceSpec? resolveSurfaceForSlot(String manifestId, String slot) =>
      resolve(manifestId)?.surfaceForSlot(slot);

  List<String> get registeredIds => <String>{
    ..._builtins.keys,
    ..._overrides.keys,
  }.toList(growable: false);

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }
}

/// Shared pure-Dart runtime subpage/surface store.
final ShellSurfaceRuntimeStore shellSurfaceRuntime = ShellSurfaceRuntimeStore();

/// Shared pure-Dart declarative manifest registry.
final ShellManifestRegistry shellManifestRegistry = ShellManifestRegistry();
