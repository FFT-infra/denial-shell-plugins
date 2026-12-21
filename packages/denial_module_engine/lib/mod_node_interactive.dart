/// Interactive wrappers and container helpers (`scroll`, `hover`,
/// `contextMenu`, panel-local `shortcuts`, `shape` clippers, and safe
/// `opacity`) for declarative module nodes.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/shell_action_envelope.dart';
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
  final maxItems = (node.atomOptions['maxItems'] as num?)?.round().clamp(1, 48) ?? 24;
  final isHorizontal = node.direction == 'horizontal';
  Widget buildItem(int i) {
    final itemCtx = <String, Object?>{...ctx, 'item': items[i], 'index': i};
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
  }

  if (isHorizontal) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: crossAlign,
      children: <Widget>[
        for (var i = 0; i < items.length && i < maxItems; i++) ...<Widget>[
          if (i > 0 && node.gap > 0) SizedBox(width: node.gap),
          if (tpl.flex > 0)
            Flexible(flex: tpl.flex, child: buildItem(i))
          else
            buildItem(i),
        ],
      ],
    );
  }
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: crossAlign,
    children: <Widget>[
      for (var i = 0; i < items.length && i < maxItems; i++) ...<Widget>[
        if (i > 0 && node.gap > 0) SizedBox(height: node.gap),
        buildItem(i),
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

  Widget scrollable = node.stickToBottom && !isHorizontal
      ? _StickyBottomScroll(child: inner)
      : SingleChildScrollView(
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

class _StickyBottomScroll extends StatefulWidget {
  const _StickyBottomScroll({required this.child});
  final Widget child;
  @override
  State<_StickyBottomScroll> createState() => _StickyBottomScrollState();
}

class _StickyBottomScrollState extends State<_StickyBottomScroll> {
  final ScrollController _controller = ScrollController();
  double _lastMax = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _snapToEnd(force: true));
  }

  @override
  void didUpdateWidget(_StickyBottomScroll oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _snapToEnd(force: false));
  }

  void _snapToEnd({required bool force}) {
    if (!mounted || !_controller.hasClients) return;
    final pos = _controller.position;
    final max = pos.maxScrollExtent;
    final nearBottom = (_lastMax - pos.pixels) <= 40;
    if (force || (max > _lastMax && nearBottom)) {
      _controller.jumpTo(max);
    }
    _lastMax = max;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SingleChildScrollView(controller: _controller, child: widget.child);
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

  if (node.translateX != null ||
      node.translateY != null ||
      node.scale != null ||
      node.rotation != null) {
    final tx = node.translateX ?? 0.0;
    final ty = node.translateY ?? 0.0;
    final s = (node.scale ?? 1.0).clamp(0.05, 8.0);
    final rad = (node.rotation ?? 0.0) * math.pi / 180.0;
    final matrix = Matrix4.translationValues(tx, ty, 0.0)
      ..multiply(Matrix4.rotationZ(rad))
      ..multiply(Matrix4.diagonal3Values(s, s, 1.0));
    final anim = node.animate;
    if (anim != null) {
      final rawMs = anim['durationMs'];
      final ms = rawMs is num ? rawMs.round().clamp(40, 2000) : 200;
      final curve = switch (anim['curve']?.toString()) {
        'linear' => Curves.linear,
        'easeIn' => Curves.easeIn,
        'easeOut' => Curves.easeOut,
        'easeInOut' => Curves.easeInOut,
        'fastSpatial' => const Cubic(0.42, 1.67, 0.21, 0.90),
        'defaultSpatial' => const Cubic(0.38, 1.21, 0.22, 1.0),
        _ => Curves.easeOutCubic,
      };
      out = TweenAnimationBuilder<Matrix4>(
        tween: Matrix4Tween(begin: matrix, end: matrix),
        duration: Duration(milliseconds: ms),
        curve: curve,
        builder: (_, value, child) =>
            Transform(alignment: Alignment.center, transform: value, child: child),
        child: out,
      );
    } else {
      out = Transform(alignment: Alignment.center, transform: matrix, child: out);
    }
  }

  final entrance = node.animate?['entrance']?.toString() ?? '';
  if (entrance.isNotEmpty) {
    final rawMs = node.animate?['durationMs'];
    final ms = rawMs is num ? rawMs.round().clamp(60, 1200) : 220;
    final curve = switch (node.animate?['curve']?.toString()) {
      'linear' => Curves.linear,
      'easeOut' => Curves.easeOutCubic,
      'defaultSpatial' => const Cubic(0.38, 1.21, 0.22, 1.0),
      _ => const Cubic(0.42, 1.67, 0.21, 0.90),
    };
    out = _KitModEntranceAnim(
      mode: entrance,
      duration: Duration(milliseconds: ms),
      curve: curve,
      child: out,
    );
  }

  final tooltipMsg = node.tooltip.trim().isNotEmpty
      ? evalKitModTemplate(node.tooltip, ctx).trim()
      : '';
  if (tooltipMsg.isNotEmpty) {
    out = _KitModTooltip(message: tooltipMsg, child: out);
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

  final swipeLeft = KitModAction.fromJson(node.atomOptions['onSwipeLeft']);
  final swipeRight = KitModAction.fromJson(node.atomOptions['onSwipeRight']);
  if (interactive &&
      ((swipeLeft != null && swipeLeft.isActive) ||
          (swipeRight != null && swipeRight.isActive))) {
    out = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: (details) {
        final vx = details.primaryVelocity ?? 0.0;
        if (vx < -200 && swipeLeft != null && swipeLeft.isActive) {
          trigger(swipeLeft);
        } else if (vx > 200 && swipeRight != null && swipeRight.isActive) {
          trigger(swipeRight);
        }
      },
      child: out,
    );
  }

  if (interactive && node.shortcuts.isNotEmpty) {
    final bindings = <SingleActivator, VoidCallback>{};
    for (final cut in node.shortcuts) {
      final activator = parseKitShortcutActivator(cut.keys);
      if (activator != null) {
        bindings[activator] = () => trigger(cut.action);
      }
    }
    if (bindings.isNotEmpty) {
      out = _PanelScopedShortcuts(bindings: bindings, child: out);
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
      final screen = MediaQuery.sizeOf(overlayCtx);
      const menuW = 210.0;
      final estH = 12.0 +
          items.fold<double>(0.0, (acc, it) => acc + (it.divider ? 9.0 : 32.0));
      final left = globalPos.dx
          .clamp(8.0, math.max(8.0, screen.width - menuW - 8.0))
          .toDouble();
      final top = globalPos.dy
          .clamp(8.0, math.max(8.0, screen.height - estH - 8.0))
          .toDouble();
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
            left: left,
            top: top,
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
                        onTap: item.enabled
                            ? () {
                                entry.remove();
                                onAction(item.action);
                              }
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (item.icon.isNotEmpty) ...<Widget>[
                                Icon(
                                  kitIconForName(item.icon),
                                  size: 14,
                                  color: !item.enabled
                                      ? theme.colors.textSecondary.withValues(alpha: 0.45)
                                      : (item.danger
                                            ? const Color(0xffff453a)
                                            : theme.colors.textPrimary),
                                ),
                                const SizedBox(width: 8),
                              ],
                              Flexible(
                                child: Text(
                                  item.displayLabel(zh),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: !item.enabled
                                        ? theme.colors.textSecondary.withValues(alpha: 0.45)
                                        : (item.danger
                                              ? const Color(0xffff453a)
                                              : theme.colors.textPrimary),
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                              ),
                            ],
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

class _KitModTooltip extends StatefulWidget {
  const _KitModTooltip({required this.message, required this.child});
  final String message;
  final Widget child;
  @override
  State<_KitModTooltip> createState() => _KitModTooltipState();
}

class _KitModTooltipState extends State<_KitModTooltip> {
  OverlayEntry? _entry;

  void _show() {
    if (_entry != null || widget.message.isEmpty || !mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (box == null || overlay == null) return;
    final offset = box.localToGlobal(Offset(box.size.width / 2, box.size.height + 6));
    _entry = OverlayEntry(
      builder: (ctx) {
        final theme = ctx.shellTheme;
        final style = KitStyle.of(ctx);
        final screen = MediaQuery.sizeOf(ctx);
        final left = (offset.dx - 110)
            .clamp(8.0, math.max(8.0, screen.width - 228.0))
            .toDouble();
        final top = offset.dy
            .clamp(8.0, math.max(8.0, screen.height - 44.0))
            .toDouble();
        return Positioned(
          left: left,
          top: top,
          child: IgnorePointer(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 220),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: theme.colors.panelBackground.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(style.corner(8)),
                border: Border.all(
                  color: theme.colors.textPrimary.withValues(alpha: 0.14),
                  width: 0.8,
                ),
              ),
              child: Text(
                widget.message,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5 * style.fontScale,
                  color: theme.colors.textPrimary,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(_entry!);
  }

  void _hide() {
    _entry?.remove();
    _entry = null;
  }

  @override
  void dispose() {
    _hide();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => _show(),
    onExit: (_) => _hide(),
    child: widget.child,
  );
}

class _PanelScopedShortcuts extends StatefulWidget {
  const _PanelScopedShortcuts({required this.bindings, required this.child});

  final Map<SingleActivator, VoidCallback> bindings;
  final Widget child;

  @override
  State<_PanelScopedShortcuts> createState() => _PanelScopedShortcutsState();
}

class _PanelScopedShortcutsState extends State<_PanelScopedShortcuts> {
  bool _hasFocus = false;
  Duration? _lastEventStamp;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onGlobalKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onGlobalKey);
    super.dispose();
  }

  bool _matches(SingleActivator a, KeyEvent event) {
    if (event.logicalKey != a.trigger) return false;
    final hw = HardwareKeyboard.instance;
    return a.control == hw.isControlPressed &&
        a.alt == hw.isAltPressed &&
        a.shift == hw.isShiftPressed &&
        a.meta == hw.isMetaPressed;
  }

  bool _onGlobalKey(KeyEvent event) {
    if (!mounted || (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return false;
    }
    if (_hasFocus || _lastEventStamp == event.timeStamp) return false;
    final primary = FocusManager.instance.primaryFocus;
    final inEditable = primary?.context?.widget is EditableText;
    for (final entry in widget.bindings.entries) {
      final a = entry.key;
      final hasMod = a.control || a.alt || a.meta;
      if (inEditable && !hasMod) continue;
      if (_matches(a, event)) {
        _lastEventStamp = event.timeStamp;
        entry.value();
        return true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Focus(
    onFocusChange: (focused) => _hasFocus = focused,
    onKeyEvent: (_, event) {
      if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
        return KeyEventResult.ignored;
      }
      if (_lastEventStamp == event.timeStamp) return KeyEventResult.handled;
      for (final entry in widget.bindings.entries) {
        if (_matches(entry.key, event)) {
          _lastEventStamp = event.timeStamp;
          entry.value();
          return KeyEventResult.handled;
        }
      }
      return KeyEventResult.ignored;
    },
    child: widget.child,
  );
}

class _KitModEntranceAnim extends StatefulWidget {
  const _KitModEntranceAnim({
    required this.mode,
    required this.duration,
    required this.curve,
    required this.child,
  });

  final String mode;
  final Duration duration;
  final Curve curve;
  final Widget child;

  @override
  State<_KitModEntranceAnim> createState() => _KitModEntranceAnimState();
}

class _KitModEntranceAnimState extends State<_KitModEntranceAnim>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..forward();

  late final Animation<double> _curved = CurvedAnimation(
    parent: _ctrl,
    curve: widget.curve,
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget w = FadeTransition(opacity: _ctrl, child: widget.child);
    if (widget.mode == 'springDown' || widget.mode == 'springPop') {
      w = ScaleTransition(
        scale: Tween<double>(begin: 0.92, end: 1.0).animate(_curved),
        child: w,
      );
    }
    if (widget.mode == 'springDown') {
      w = SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, -0.32),
          end: Offset.zero,
        ).animate(_curved),
        child: w,
      );
    }
    return w;
  }
}

/// Parses a declarative shortcut chord such as `"Super+M"` or `"Ctrl+Shift+K"`
/// into a Flutter [SingleActivator], returning `null` when unrecognized.
SingleActivator? parseKitShortcutActivator(String raw) {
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

/// Builds [CallbackShortcuts] bindings for all registered [KitActionSpec]
/// entries declaring a parseable [KitActionSpec.defaultShortcut].
Map<ShortcutActivator, VoidCallback> buildKitActionShortcutBindings({
  KitActionRegistry? registry,
  ShellActionDispatcher? dispatcher,
  String? outputName,
  int? monitorId,
}) {
  final reg = registry ?? kitActions;
  final dispatchBus = dispatcher ?? shellActions;
  final cleanOut = outputName?.trim();
  final hasTarget = (cleanOut != null && cleanOut.isNotEmpty) || monitorId != null;
  final out = <ShortcutActivator, VoidCallback>{};
  for (final spec in reg.shortcutSpecs) {
    final raw = spec.defaultShortcut;
    if (raw == null || raw.trim().isEmpty) continue;
    final activator = parseKitShortcutActivator(raw);
    if (activator == null || !_isSafeGlobalShortcut(activator)) continue;
    out[activator] = () {
      unawaited(
        dispatchBus.dispatch(
          ShellActionEnvelope(
            id: spec.id,
            target: hasTarget
                ? ShellActionTarget(
                    outputName: cleanOut != null && cleanOut.isNotEmpty
                        ? cleanOut
                        : null,
                    monitorId: monitorId,
                  )
                : null,
          ),
        ),
      );
    };
  }
  return out;
}

/// Wraps [child] in [CallbackShortcuts] for active contributed shortcuts.
class KitActionShortcutsScope extends StatelessWidget {
  const KitActionShortcutsScope({
    required this.child,
    this.registry,
    this.dispatcher,
    this.outputName,
    this.monitorId,
    super.key,
  });

  final Widget child;
  final KitActionRegistry? registry;
  final ShellActionDispatcher? dispatcher;
  final String? outputName;
  final int? monitorId;

  @override
  Widget build(BuildContext context) {
    final bindings = buildKitActionShortcutBindings(
      registry: registry,
      dispatcher: dispatcher,
      outputName: outputName,
      monitorId: monitorId,
    );
    if (bindings.isEmpty) return child;
    return CallbackShortcuts(bindings: bindings, child: child);
  }
}

bool _isSafeGlobalShortcut(SingleActivator activator) {
  if (activator.control || activator.alt || activator.meta) return true;
  final id = activator.trigger.keyId;
  return id >= LogicalKeyboardKey.f1.keyId &&
      id <= LogicalKeyboardKey.f12.keyId;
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
    'backspace' => LogicalKeyboardKey.backspace,
    'delete' || 'del' => LogicalKeyboardKey.delete,
    'home' => LogicalKeyboardKey.home,
    'end' => LogicalKeyboardKey.end,
    'pageup' => LogicalKeyboardKey.pageUp,
    'pagedown' => LogicalKeyboardKey.pageDown,
    'up' => LogicalKeyboardKey.arrowUp,
    'down' => LogicalKeyboardKey.arrowDown,
    'left' => LogicalKeyboardKey.arrowLeft,
    'right' => LogicalKeyboardKey.arrowRight,
    'plus' || 'equal' || '=' => LogicalKeyboardKey.equal,
    'minus' || '-' => LogicalKeyboardKey.minus,
    'comma' || ',' => LogicalKeyboardKey.comma,
    'period' || '.' => LogicalKeyboardKey.period,
    'slash' || '/' => LogicalKeyboardKey.slash,
    'bracketleft' || '[' => LogicalKeyboardKey.bracketLeft,
    'bracketright' || ']' => LogicalKeyboardKey.bracketRight,
    'f1' => LogicalKeyboardKey.f1,
    'f2' => LogicalKeyboardKey.f2,
    'f3' => LogicalKeyboardKey.f3,
    'f4' => LogicalKeyboardKey.f4,
    'f5' => LogicalKeyboardKey.f5,
    'f6' => LogicalKeyboardKey.f6,
    'f7' => LogicalKeyboardKey.f7,
    'f8' => LogicalKeyboardKey.f8,
    'f9' => LogicalKeyboardKey.f9,
    'f10' => LogicalKeyboardKey.f10,
    'f11' => LogicalKeyboardKey.f11,
    'f12' => LogicalKeyboardKey.f12,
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
        final amp = math.min(math.max(4.0, radius * 0.45), size.shortestSide / 6);
        final w = size.width;
        final h = size.height;
        if (w < amp * 4 || h < amp * 4) {
          return Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(amp)));
        }
        final cols = math.max(3, (w / (amp * 2.8)).round());
        final rows = math.max(3, (h / (amp * 2.8)).round());
        final p = Path()..moveTo(0, amp);
        final topStep = w / cols;
        for (var i = 0; i < cols; i++) {
          final x0 = i * topStep;
          final x1 = (i + 1) * topStep;
          p.quadraticBezierTo((x0 + x1) / 2, i.isEven ? 0 : amp * 1.4, x1, amp);
        }
        final rightStep = (h - 2 * amp) / rows;
        for (var i = 0; i < rows; i++) {
          final y0 = amp + i * rightStep;
          final y1 = amp + (i + 1) * rightStep;
          p.quadraticBezierTo(i.isEven ? w : w - amp * 1.4, (y0 + y1) / 2, w - amp, y1);
        }
        final botStep = w / cols;
        for (var i = 0; i < cols; i++) {
          final x0 = w - i * botStep;
          final x1 = w - (i + 1) * botStep;
          p.quadraticBezierTo((x0 + x1) / 2, i.isEven ? h : h - amp * 1.4, x1, h - amp);
        }
        final leftStep = (h - 2 * amp) / rows;
        for (var i = 0; i < rows; i++) {
          final y0 = h - amp - i * leftStep;
          final y1 = h - amp - (i + 1) * leftStep;
          p.quadraticBezierTo(i.isEven ? 0 : amp * 1.4, (y0 + y1) / 2, amp, y1);
        }
        return p..close();
      default:
        return Path()..addRect(rect);
    }
  }

  @override
  bool shouldReclip(_KitModShapeClipper old) =>
      old.shape != shape || old.radius != radius;
}
