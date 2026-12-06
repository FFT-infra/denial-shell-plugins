/// Interactive wrappers and container helpers (`scroll`, `hover`,
/// `contextMenu`, panel-local `shortcuts`, `shape` clippers, and safe
/// `opacity`) for declarative module nodes.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'mod_actions.dart';
import 'mod_eval.dart';
import 'mod_schema.dart';

/// Builds a grid declarative container.
Widget buildKitModGrid(
  BuildContext context, {
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Widget Function(BuildContext, KitModNode, Map<String, Object?>)
  buildNode,
}) {
  final cols = node.columns.clamp(1, 6);
  final rows = <List<KitModNode>>[];
  for (var i = 0; i < node.children.length; i += cols) {
    rows.add(
      node.children.sublist(i, math.min(i + cols, node.children.length)),
    );
  }
  return Column(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      for (var r = 0; r < rows.length; r++) ...<Widget>[
        if (r > 0 && node.gap > 0) SizedBox(height: node.gap),
        Row(
          children: <Widget>[
            for (var c = 0; c < cols; c++) ...<Widget>[
              if (c > 0 && node.gap > 0) SizedBox(width: node.gap),
              Expanded(
                child: c < rows[r].length
                    ? buildNode(context, rows[r][c], ctx)
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      ],
    ],
  );
}

/// Builds a dynamic `list` declarative container.
Widget buildKitModList(
  BuildContext context, {
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Widget Function(BuildContext, KitModNode, Map<String, Object?>)
  buildNode,
  required CrossAxisAlignment crossAlign,
}) {
  final items = evalKitModList(node.seriesExpr, ctx);
  final tpl = node.itemTemplate;
  if (tpl == null) {
    return Text(
      kitTr(context, 'Empty list template'),
      style: TextStyle(
        fontSize: 11,
        color: context.shellTheme.colors.textSecondary,
        decoration: TextDecoration.none,
      ),
    );
  }
  if (items.isEmpty) return const SizedBox.shrink();
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: crossAlign,
    children: <Widget>[
      for (var i = 0; i < items.length && i < 16; i++) ...<Widget>[
        if (i > 0 && node.gap > 0) SizedBox(height: node.gap),
        () {
          final itemCtx = <String, Object?>{...ctx, 'item': items[i]};
          final built = buildNode(context, tpl, itemCtx);
          if (tpl.keyExpr.isEmpty) return built;
          final rawKey = lookupKitModPath(tpl.keyExpr, itemCtx);
          final itemKey = rawKey != null
              ? '$rawKey'
              : evalKitModTemplate(tpl.keyExpr, itemCtx);
          return KeyedSubtree(
            key: ValueKey<String>('${tpl.id}:$itemKey'),
            child: built,
          );
        }(),
      ],
    ],
  );
}

/// Builds a scrollable declarative container honoring `direction` and `maxHeight`.
Widget buildKitModScroll(
  BuildContext context, {
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Widget Function(BuildContext, KitModNode, Map<String, Object?>)
  buildNode,
  required CrossAxisAlignment crossAlign,
}) {
  final isHorizontal = node.direction == 'horizontal';
  Widget inner = isHorizontal
      ? Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: crossAlign,
          children: <Widget>[
            for (var i = 0; i < node.children.length; i++) ...<Widget>[
              if (i > 0 && node.gap > 0) SizedBox(width: node.gap),
              buildNode(context, node.children[i], ctx),
            ],
          ],
        )
      : Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: crossAlign,
          children: <Widget>[
            for (var i = 0; i < node.children.length; i++) ...<Widget>[
              if (i > 0 && node.gap > 0) SizedBox(height: node.gap),
              buildNode(context, node.children[i], ctx),
            ],
          ],
        );

  Widget scrollable = SingleChildScrollView(
    scrollDirection: isHorizontal ? Axis.horizontal : Axis.vertical,
    child: inner,
  );
  if (node.maxHeight != null && node.maxHeight! > 0) {
    scrollable = ConstrainedBox(
      constraints: BoxConstraints(maxHeight: node.maxHeight!),
      child: scrollable,
    );
  }
  return scrollable;
}

/// Applies `shape`, `opacity` (skipped on `card` glass containers), hover
/// callbacks, secondary-click context menus, and local shortcuts to [child].
Widget wrapKitModVisualAndEvents(
  BuildContext context, {
  required KitModSpec spec,
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Widget child,
  required bool interactive,
  required String surfaceId,
  required String outputName,
  required int? monitorId,
}) {
  var out = child;

  if (node.shape != 'rect') {
    out = ClipPath(
      clipper: _KitModShapeClipper(
        shape: node.shape,
        radius: node.radius ?? 14,
      ),
      child: out,
    );
  }

  if (node.opacity != null &&
      node.opacity! < 1.0 &&
      node.kind != KitModNodeKind.card) {
    out = Opacity(opacity: node.opacity!.clamp(0.0, 1.0), child: out);
  }

  void trigger(KitModAction? action) {
    if (action == null || !action.isActive) return;
    unawaited(
      runKitModAction(
        context,
        spec,
        action,
        evalContext: ctx,
        surfaceId: surfaceId.isNotEmpty ? surfaceId : null,
        outputName: outputName.isNotEmpty ? outputName : null,
        monitorId: monitorId,
      ),
    );
  }

  if (interactive &&
      (node.onHoverEnter != null || node.onHoverExit != null)) {
    out = MouseRegion(
      onEnter: node.onHoverEnter != null ? (_) => trigger(node.onHoverEnter) : null,
      onExit: node.onHoverExit != null ? (_) => trigger(node.onHoverExit) : null,
      child: out,
    );
  }

  if (interactive && node.contextMenu.isNotEmpty) {
    out = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTapUp: (details) => _showContextMenu(
        context,
        globalPos: details.globalPosition,
        items: node.contextMenu,
        onAction: trigger,
      ),
      child: out,
    );
  }

  if (interactive && node.shortcuts.isNotEmpty) {
    final bindings = <ShortcutActivator, VoidCallback>{};
    for (final cut in node.shortcuts) {
      final activator = _parseShortcutActivator(cut.keys);
      if (activator != null) {
        bindings[activator] = () => trigger(cut.action);
      }
    }
    if (bindings.isNotEmpty) {
      out = CallbackShortcuts(
        bindings: bindings,
        child: Focus(child: out),
      );
    }
  }

  return out;
}

void _showContextMenu(
  BuildContext context, {
  required Offset globalPos,
  required List<KitModContextMenuItem> items,
  required void Function(KitModAction?) onAction,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (overlayCtx) {
      final theme = overlayCtx.shellTheme;
      final style = KitStyle.of(overlayCtx);
      final zh = kitIsChinese(overlayCtx);
      return Stack(
        children: <Widget>[
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => entry.remove(),
              onSecondaryTap: () => entry.remove(),
              child: const SizedBox.expand(),
            ),
          ),
          Positioned(
            left: math.max(8, globalPos.dx),
            top: math.max(8, globalPos.dy),
            child: Container(
              constraints: const BoxConstraints(minWidth: 168, maxWidth: 260),
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: theme.colors.panelBackground.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(style.corner(12)),
                border: Border.all(
                  color: theme.colors.textPrimary.withValues(alpha: 0.14),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final item in items)
                    if (item.divider)
                      Container(
                        height: 1,
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        color: theme.colors.textPrimary.withValues(alpha: 0.10),
                      )
                    else
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          entry.remove();
                          onAction(item.action);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          child: Text(
                            item.displayLabel(zh),
                            style: TextStyle(
                              fontSize: 12.5,
                              color: item.danger
                                  ? const Color(0xffff453a)
                                  : theme.colors.textPrimary,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
  overlay.insert(entry);
}

SingleActivator? _parseShortcutActivator(String raw) {
  final parts = raw
      .split('+')
      .map((s) => s.trim().toLowerCase())
      .where((s) => s.isNotEmpty)
      .toList();
  if (parts.isEmpty) return null;
  var ctrl = false;
  var alt = false;
  var shift = false;
  var meta = false;
  String? keyName;
  for (final p in parts) {
    if (p == 'ctrl' || p == 'control') {
      ctrl = true;
    } else if (p == 'alt' || p == 'option') {
      alt = true;
    } else if (p == 'shift') {
      shift = true;
    } else if (p == 'super' || p == 'meta' || p == 'cmd' || p == 'mod') {
      meta = true;
    } else {
      keyName = p;
    }
  }
  final key = _logicalKeyFor(keyName ?? '');
  if (key == null) return null;
  return SingleActivator(key, control: ctrl, alt: alt, shift: shift, meta: meta);
}

LogicalKeyboardKey? _logicalKeyFor(String name) {
  if (name.length == 1) {
    final code = name.codeUnitAt(0);
    if (code >= 97 && code <= 122) {
      return LogicalKeyboardKey(LogicalKeyboardKey.keyA.keyId + (code - 97));
    }
    if (code >= 48 && code <= 57) {
      return LogicalKeyboardKey(LogicalKeyboardKey.digit0.keyId + (code - 48));
    }
  }
  return switch (name) {
    'enter' || 'return' => LogicalKeyboardKey.enter,
    'esc' || 'escape' => LogicalKeyboardKey.escape,
    'space' => LogicalKeyboardKey.space,
    'tab' => LogicalKeyboardKey.tab,
    'up' => LogicalKeyboardKey.arrowUp,
    'down' => LogicalKeyboardKey.arrowDown,
    'left' => LogicalKeyboardKey.arrowLeft,
    'right' => LogicalKeyboardKey.arrowRight,
    _ => null,
  };
}

class _KitModShapeClipper extends CustomClipper<Path> {
  const _KitModShapeClipper({required this.shape, required this.radius});

  final String shape;
  final double radius;

  @override
  Path getClip(Size size) {
    final rect = Offset.zero & size;
    switch (shape) {
      case 'pill':
        return Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(size.shortestSide / 2)));
      case 'chamfer':
        final c = math.min(radius, size.shortestSide / 3);
        return Path()
          ..moveTo(c, 0)
          ..lineTo(size.width - c, 0)
          ..lineTo(size.width, c)
          ..lineTo(size.width, size.height - c)
          ..lineTo(size.width - c, size.height)
          ..lineTo(c, size.height)
          ..lineTo(0, size.height - c)
          ..lineTo(0, c)
          ..close();
      case 'diagonalCut':
        final d = math.min(radius * 1.4, size.shortestSide / 2.2);
        return Path()
          ..moveTo(0, 0)
          ..lineTo(size.width - d, 0)
          ..lineTo(size.width, d)
          ..lineTo(size.width, size.height)
          ..lineTo(d, size.height)
          ..lineTo(0, size.height - d)
          ..close();
      case 'scallop':
        final r = math.min(radius * 0.85, size.shortestSide / 3);
        return Path()
          ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
      default:
        return Path()..addRect(rect);
    }
  }

  @override
  bool shouldReclip(_KitModShapeClipper old) =>
      old.shape != shape || old.radius != radius;
}
