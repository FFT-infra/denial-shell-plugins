/// Pure-Dart accessibility snapshot models, token parsing, filtering, and
/// `cua`-style markdown formatting for Denial Shell's `ui` IPC bridge.
class CuaUiRect {
  const CuaUiRect({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  final double x;
  final double y;
  final double width;
  final double height;

  double get centerX => x + width * 0.5;
  double get centerY => y + height * 0.5;

  Map<String, Object?> toJson() => <String, Object?>{
    'x': _round1(x),
    'y': _round1(y),
    'width': _round1(width),
    'height': _round1(height),
  };

  Map<String, Object?> centerJson() => <String, Object?>{
    'x': _round1(centerX),
    'y': _round1(centerY),
  };

  static double _round1(double v) => (v * 10).roundToDouble() / 10;
}

class CuaUiNode {
  const CuaUiNode({
    required this.nodeId,
    required this.token,
    required this.role,
    required this.label,
    required this.bounds,
    required this.actions,
    this.value = '',
    this.tooltip = '',
    this.hint = '',
    this.depth = 0,
    this.toggled,
    this.checked,
    this.selected = false,
    this.enabled = true,
    this.focused = false,
  });

  final int nodeId;
  final String token;
  final String role;
  final String label;
  final String value;
  final String tooltip;
  final String hint;
  final CuaUiRect bounds;
  final List<String> actions;
  final int depth;
  final bool? toggled;
  final bool? checked;
  final bool selected;
  final bool enabled;
  final bool focused;

  bool get isInteractive => actions.isNotEmpty;

  String get displayLabel {
    if (label.isNotEmpty) return label;
    if (tooltip.isNotEmpty) return tooltip;
    if (hint.isNotEmpty) return hint;
    return value;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'node_id': nodeId,
    'token': token,
    'role': role,
    'label': label,
    if (value.isNotEmpty) 'value': value,
    if (tooltip.isNotEmpty) 'tooltip': tooltip,
    if (hint.isNotEmpty) 'hint': hint,
    'bounds': bounds.toJson(),
    'center': bounds.centerJson(),
    'actions': actions,
    if (toggled != null) 'toggled': toggled,
    if (checked != null) 'checked': checked,
    if (selected) 'selected': true,
    if (!enabled) 'enabled': false,
    if (focused) 'focused': true,
  };
}

abstract final class CuaUiTreeLogic {
  static String formatToken(int snapshotId, int nodeId) =>
      'shell_$snapshotId:$nodeId';

  /// Parses `shell_<snapshotId>:<nodeId>` or a bare integer node id.
  static ({int? snapshotId, int nodeId})? parseToken(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final bare = int.tryParse(trimmed);
    if (bare != null) return (snapshotId: null, nodeId: bare);
    final colon = trimmed.indexOf(':');
    if (colon <= 0 || colon >= trimmed.length - 1) return null;
    final prefix = trimmed.substring(0, colon);
    final nodeId = int.tryParse(trimmed.substring(colon + 1));
    if (nodeId == null) return null;
    final snapStr = prefix.startsWith('shell_') ? prefix.substring(6) : prefix;
    return (snapshotId: int.tryParse(snapStr), nodeId: nodeId);
  }

  /// Normalizes `cua` and Flutter action aliases into canonical names.
  static String? normalizeAction(String raw) {
    final norm = raw.trim().toLowerCase().replaceAll('-', '_');
    return switch (norm) {
      '' || 'tap' || 'click' || 'press' || 'activate' => 'tap',
      'long_press' || 'longpress' || 'right_click' || 'context' => 'longPress',
      'increase' || 'inc' || 'increment' => 'increase',
      'decrease' || 'dec' || 'decrement' => 'decrease',
      'scroll_up' || 'scrollup' => 'scrollUp',
      'scroll_down' || 'scrolldown' => 'scrollDown',
      'scroll_left' || 'scrollleft' => 'scrollLeft',
      'scroll_right' || 'scrollright' => 'scrollRight',
      'focus' => 'focus',
      'dismiss' || 'close' => 'dismiss',
      'set_text' || 'settext' || 'type' || 'set_value' => 'setText',
      _ => null,
    };
  }

  /// Filters [nodes] by optional case-insensitive [query], [onlyInteractive],
  /// and bounds output length to [maxElements].
  static List<CuaUiNode> filterNodes(
    List<CuaUiNode> nodes, {
    String? query,
    bool onlyInteractive = false,
    int maxElements = 120,
  }) {
    final q = (query ?? '').trim().toLowerCase();
    final limit = maxElements.clamp(1, 500);
    final out = <CuaUiNode>[];
    for (final node in nodes) {
      if (onlyInteractive && !node.isInteractive) continue;
      if (q.isNotEmpty && !_matchesQuery(node, q)) continue;
      out.add(node);
      if (out.length >= limit) break;
    }
    return out;
  }

  static bool _matchesQuery(CuaUiNode node, String q) {
    return node.label.toLowerCase().contains(q) ||
        node.value.toLowerCase().contains(q) ||
        node.tooltip.toLowerCase().contains(q) ||
        node.hint.toLowerCase().contains(q) ||
        node.role.toLowerCase().contains(q);
  }

  /// Formats [nodes] into compact `cua`-style markdown rows so an LLM
  /// agent can read element tokens, bounds, states, and actions in one glance.
  static String formatMarkdown(List<CuaUiNode> nodes) {
    if (nodes.isEmpty) return '';
    final buf = StringBuffer();
    for (final node in nodes) {
      final indent = '  ' * node.depth.clamp(0, 8);
      final name = node.displayLabel.replaceAll('\n', ' ').trim();
      final x = node.bounds.x.round();
      final y = node.bounds.y.round();
      final w = node.bounds.width.round();
      final h = node.bounds.height.round();
      buf.write('$indent- [${node.nodeId}] ${node.role}');
      if (name.isNotEmpty) buf.write(' "$name"');
      if (node.value.isNotEmpty && node.value != name) {
        buf.write(' value="${node.value.replaceAll('\n', ' ').trim()}"');
      }
      final flags = <String>[
        if (node.toggled == true) 'toggled',
        if (node.checked == true) 'checked',
        if (node.selected) 'selected',
        if (node.focused) 'focused',
        if (!node.enabled) 'disabled',
      ];
      if (flags.isNotEmpty) buf.write(' (${flags.join(',')})');
      buf.write(' ($x,$y ${w}x$h)');
      if (node.actions.isNotEmpty) {
        buf.write(' [actions=[${node.actions.join(',')}]]');
      }
      buf.writeln();
    }
    return buf.toString();
  }
}
