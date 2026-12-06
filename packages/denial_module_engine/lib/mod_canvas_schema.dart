/// Pure-Dart JSON schema for `ui.canvas` vector commands, context menus,
/// local panel shortcuts, and container clip shapes (`mod_node.dart`).
library;

import 'mod_types.dart';

/// Hard safety limit on drawing instructions inside a single `ui.canvas` node.
const int kMaxCanvasCommands = 512;

/// Returns `true` if [value] is a finite double without NaN or infinity.
bool isFiniteCoord(num? value) => value != null && value.toDouble().isFinite;

/// Coerces [raw] to a finite `double`, or `null` if invalid/non-finite.
double? finiteDouble(Object? raw) {
  if (raw is! num) return null;
  final d = raw.toDouble();
  return d.isFinite ? d : null;
}

/// Supported 2D vector command kinds inside `KitModNodeKind.canvas`.
enum KitModCanvasCommandKind {
  line,
  rect,
  rrect,
  circle,
  arc,
  cubic,
  path,
  save,
  restore,
  translate,
  rotate,
  scale,
  image,
  linearGradient,
  radialGradient,
  text,
  clipRect,
  clipRRect;

  static KitModCanvasCommandKind? parse(Object? raw) {
    if (raw is! String) return null;
    final clean = raw.trim();
    for (final v in values) {
      if (v.name == clean) return v;
    }
    return null;
  }
}

/// Pure JSON drawing instruction painted by `_KitModCanvasPainter`.
class KitModCanvasCommand {
  const KitModCanvasCommand({
    required this.kind,
    this.data = const <String, Object?>{},
  });

  final KitModCanvasCommandKind kind;
  final Map<String, Object?> data;

  static List<KitModCanvasCommand> parseList(Object? raw) {
    if (raw is! List) return const <KitModCanvasCommand>[];
    final out = <KitModCanvasCommand>[];
    for (final item in raw) {
      final cmd = fromJson(item);
      if (cmd != null) out.add(cmd);
    }
    return List<KitModCanvasCommand>.unmodifiable(out);
  }

  static KitModCanvasCommand? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = KitModCanvasCommandKind.parse(raw['kind'] ?? raw['op']);
    if (kind == null) return null;
    final clean = <String, Object?>{};
    for (final entry in raw.entries) {
      if (entry.key is! String) continue;
      final k = entry.key as String;
      final v = entry.value;
      if (v is num && !v.toDouble().isFinite) return null;
      clean[k] = v;
    }
    if (!_validateCommandNumerics(kind, clean)) return null;
    if (kind == KitModCanvasCommandKind.image) {
      final src =
          (clean['src'] ?? clean['path'] ?? clean['url'])?.toString().trim() ??
          '';
      if (src.isEmpty) return null;
    }
    return KitModCanvasCommand(
      kind: kind,
      data: Map<String, Object?>.unmodifiable(clean),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    ...data,
    'kind': kind.name,
  };

  static bool _validateCommandNumerics(
    KitModCanvasCommandKind kind,
    Map<String, Object?> m,
  ) {
    bool okNums(List<String> keys) {
      for (final k in keys) {
        if (m.containsKey(k) && finiteDouble(m[k]) == null) return false;
      }
      return true;
    }

    if (!okNums(const <String>[
      'x',
      'y',
      'x1',
      'y1',
      'x2',
      'y2',
      'cx1',
      'cy1',
      'cx2',
      'cy2',
      'w',
      'width',
      'h',
      'height',
      'r',
      'radius',
      'rx',
      'ry',
      'startAngle',
      'sweepAngle',
      'strokeWidth',
      'fontSize',
      'opacity',
      'dx',
      'dy',
      'angle',
      'radians',
      'sx',
      'sy',
      'scale',
      'maxWidth',
    ])) {
      return false;
    }
    if (m['points'] is List) {
      for (final pt in m['points'] as List) {
        if (pt is List) {
          for (final c in pt) {
            if (finiteDouble(c) == null) return false;
          }
        } else if (pt is Map) {
          if (finiteDouble(pt['x']) == null || finiteDouble(pt['y']) == null) {
            return false;
          }
        } else {
          return false;
        }
      }
    }
    if (m['ops'] is List) {
      for (final op in m['ops'] as List) {
        if (op is! Map) return false;
        for (final val in op.values) {
          if (val is num && !val.toDouble().isFinite) return false;
        }
      }
    }
    return kind != KitModCanvasCommandKind.circle ||
        (finiteDouble(m['x']) != null &&
            finiteDouble(m['y']) != null &&
            finiteDouble(m['r'] ?? m['radius']) != null);
  }
}

/// Validates and caps canvas commands at [kMaxCanvasCommands].
List<KitModCanvasCommand> sanitizeCanvasCommands(
  Iterable<KitModCanvasCommand> commands,
  List<String> diagnostics, {
  String nodeId = '',
}) {
  final valid = <KitModCanvasCommand>[];
  var truncated = false;
  for (final cmd in commands) {
    if (valid.length >= kMaxCanvasCommands) {
      truncated = true;
      break;
    }
    final reparsed = KitModCanvasCommand.fromJson(cmd.toJson());
    if (reparsed != null) {
      valid.add(reparsed);
    } else {
      diagnostics.add(
        'Dropped invalid/non-finite canvas command "${cmd.kind.name}" on "$nodeId"',
      );
    }
  }
  if (truncated) {
    diagnostics.add(
      'Capped canvas commands to $kMaxCanvasCommands on "$nodeId"',
    );
  }
  return List<KitModCanvasCommand>.unmodifiable(valid);
}

List<KitModCanvasCommand> parseCanvasCommands(Object? raw) {
  if (raw is! List) return const <KitModCanvasCommand>[];
  final out = <KitModCanvasCommand>[];
  for (final item in raw) {
    if (out.length >= kMaxCanvasCommands) break;
    final parsed = KitModCanvasCommand.fromJson(item);
    if (parsed != null) out.add(parsed);
  }
  return List<KitModCanvasCommand>.unmodifiable(out);
}

/// Pure-data secondary-click menu entry attached to a [KitModNode].
class KitModContextMenuItem {
  const KitModContextMenuItem({
    this.label = '',
    this.zhLabel = '',
    this.icon = '',
    this.divider = false,
    this.danger = false,
    this.enabled = true,
    this.action,
  });

  final String label;
  final String zhLabel;
  final String icon;
  final bool divider;
  final bool danger;
  final bool enabled;
  final KitModAction? action;

  String displayLabel(bool zh) => zh && zhLabel.isNotEmpty ? zhLabel : label;

  static KitModContextMenuItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    if (raw['divider'] == true || raw['kind'] == 'divider') {
      return const KitModContextMenuItem(divider: true);
    }
    final label = raw['label'] is String ? raw['label'] as String : '';
    final action = KitModAction.fromJson(raw['action'] ?? raw['onTap']);
    if (label.isEmpty && action == null) return null;
    return KitModContextMenuItem(
      label: label,
      zhLabel: raw['zhLabel'] is String ? raw['zhLabel'] as String : '',
      icon: raw['icon'] is String ? raw['icon'] as String : '',
      danger: raw['danger'] == true,
      enabled: raw['enabled'] != false,
      action: action,
    );
  }

  Map<String, Object?> toJson() => divider
      ? const <String, Object?>{'divider': true}
      : <String, Object?>{
          'label': label,
          if (zhLabel.isNotEmpty) 'zhLabel': zhLabel,
          if (icon.isNotEmpty) 'icon': icon,
          if (danger) 'danger': true,
          if (!enabled) 'enabled': false,
          if (action != null && action!.isActive) 'action': action!.toJson(),
        };
}

List<KitModContextMenuItem> parseContextMenuItems(Object? raw) {
  if (raw is! List) return const <KitModContextMenuItem>[];
  final out = <KitModContextMenuItem>[];
  for (final item in raw) {
    final parsed = KitModContextMenuItem.fromJson(item);
    if (parsed != null) out.add(parsed);
  }
  return List<KitModContextMenuItem>.unmodifiable(out);
}

/// Pure-data panel/node keyboard shortcut binding attached to a [KitModNode].
class KitModShortcutSpec {
  const KitModShortcutSpec({required this.keys, required this.action});

  final String keys;
  final KitModAction action;

  static KitModShortcutSpec? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawKey = raw['keys'] ?? raw['key'];
    final keys = rawKey is String ? rawKey.trim() : '';
    final action = KitModAction.fromJson(raw['action'] ?? raw['onTrigger']);
    if (keys.isEmpty || action == null || !action.isActive) return null;
    return KitModShortcutSpec(keys: keys, action: action);
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'keys': keys,
    'action': action.toJson(),
  };
}

List<KitModShortcutSpec> parseShortcutSpecs(Object? raw) {
  if (raw is! List) return const <KitModShortcutSpec>[];
  final out = <KitModShortcutSpec>[];
  for (final item in raw) {
    final parsed = KitModShortcutSpec.fromJson(item);
    if (parsed != null) out.add(parsed);
  }
  return List<KitModShortcutSpec>.unmodifiable(out);
}
