import 'dart:math' as math;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_concave_corners.dart';
import 'package:denial_design/kit_control_math.dart';
import 'package:denial_design/kit_convex_glass.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../panels/nc_parts.dart' show NcLook;
import 'declarative_panel_motion.dart';

const Set<String> _selfHeadedSubpageAtoms = <String>{
  'caffeine.panel',
  'timer.panel',
  'clipboard.feed',
  'input.touchpad',
  'shortcuts.list',
  'vitals.monitor',
  'wifi.header',
  'bluetooth.header',
  'audio.master',
  'display.brightness',
  'battery.summary',
  'power.profiles',
  'media.header',
};

/// Returns true when [sub] renders its own integrated title + back button
/// (preventing duplicate outer/inner back bars on native detail subpages).
bool _isSelfHeadedSubpage(ShellPanelSubpageSpec sub) {
  bool checkNode(KitModNode node, int depth) {
    if (depth > 3) return false;
    if (node.kind == KitModNodeKind.atom) {
      final id = node.atomId;
      return id.endsWith('.subpage') || _selfHeadedSubpageAtoms.contains(id);
    }
    if (node.children.isEmpty) return false;
    return checkNode(node.children.first, depth + 1);
  }

  return checkNode(sub.root, 0);
}

/// Opens any [ShellSurfaceSpec] generically using [showKitLayer], completely
/// detached from legacy dual-track panels and Dart callback closures.
///
/// Placement, directional border radii, concave corner joiners, backdrop
/// material, high-contrast dark glass, edge gradient scrim, edge-slide /
/// tileMorph transitions, keyboard traversal, and stepped Escape are derived
/// solely from pure-data [ShellSurfaceSpec] and [KitStyle].
void showDeclarativePanelSurface({
  required WidgetRef ref,
  required ShellSurfaceSpec surface,
  required ShellServices services,
  required DisplayOutput output,
  required PanelEdge barSide,
  required double barExtent,
  GlobalKey? anchorKey,
}) {
  final resolved = surface.resolvedForOutput(output.name);
  final anchorRect = anchorKey != null ? kitSceneRect(anchorKey) : null;
  final usesEdgeSlide = resolved.chrome.motion == 'edgeSlide';
  final usesEdgeScrim = resolved.config['edgeScrim'] == true;
  shellSurfaceRuntime.clearSubpages(resolved.id, outputName: output.name);
  shellSurfaceRuntime.clearSubpageAnchor(output.name, resolved.id);
  shellSurfaceRuntime.setEditing(output.name, resolved.id, false);
  showKitLayer(
    ref: ref,
    keyName: kitPanelKey,
    panelId: resolved.id,
    debugLabel: 'Manifest ${resolved.id}',
    near: anchorRect?.center,
    dismissOnOutsideTap: resolved.dismissOnOutsideTap,
    contentEndsClose: usesEdgeSlide,
    scrim: !usesEdgeScrim && resolved.scrimOpacity > 0
        ? Colors.black.withValues(alpha: resolved.scrimOpacity)
        : null,
    builder: (context, close) => _DeclarativePanelHost(
      surface: resolved,
      services: services,
      output: output,
      barSide: barSide,
      barExtent: barExtent,
      onClose: close,
    ),
  );
}

class _DeclarativePanelHost extends StatefulWidget {
  const _DeclarativePanelHost({
    required this.surface,
    required this.services,
    required this.output,
    required this.barSide,
    required this.barExtent,
    required this.onClose,
  });

  final ShellSurfaceSpec surface;
  final ShellServices services;
  final DisplayOutput output;
  final PanelEdge barSide;
  final double barExtent;
  final VoidCallback onClose;

  @override
  State<_DeclarativePanelHost> createState() => _DeclarativePanelHostState();
}

class _DeclarativePanelHostState extends State<_DeclarativePanelHost> {
  static int _nextSessionToken = 0;
  static final Map<String, int> _activeSessionTokens = <String, int>{};

  final FocusNode _hostFocus = FocusNode(debugLabel: 'DeclarativePanelHost');
  FocusNode? _subpageOpenerFocus;
  String? _lastSubpageId;
  ValueChanged<bool Function()?>? _intercept;
  ValueChanged<bool Function()?>? _outsideIntercept;
  late final String _sessionKey = '${widget.output.name}::${widget.surface.id}';
  late final int _sessionToken = ++_nextSessionToken;

  @override
  void initState() {
    super.initState();
    _activeSessionTokens[_sessionKey] = _sessionToken;
    shellSurfaceRuntime.addListener(_onRuntimeChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final layer = context.dependOnInheritedWidgetOfExactType<KitLayer>();
    final hook = layer?.interceptBack;
    if (hook != _intercept) {
      _intercept?.call(null);
      _intercept = hook;
    }
    hook?.call(_back);

    final outsideHook = layer?.interceptOutsideTap;
    if (outsideHook != _outsideIntercept) {
      _outsideIntercept?.call(null);
      _outsideIntercept = outsideHook;
    }
    outsideHook?.call(
      widget.surface.config['popSubpageOnOutsideTap'] == false
          ? () => false
          : null,
    );
  }

  @override
  void dispose() {
    _intercept?.call(null);
    _outsideIntercept?.call(null);
    shellSurfaceRuntime.removeListener(_onRuntimeChanged);
    if (_activeSessionTokens[_sessionKey] == _sessionToken) {
      _activeSessionTokens.remove(_sessionKey);
      shellSurfaceRuntime.clearSubpages(
        widget.surface.id,
        outputName: widget.output.name,
      );
      shellSurfaceRuntime.clearSubpageAnchor(
        widget.output.name,
        widget.surface.id,
      );
      shellSurfaceRuntime.setEditing(
        widget.output.name,
        widget.surface.id,
        false,
      );
    }
    _hostFocus.dispose();
    super.dispose();
  }

  void _onRuntimeChanged() {
    if (!mounted) return;
    final nextSub = shellSurfaceRuntime.activeSubpage(
      widget.surface.id,
      outputName: widget.output.name,
    );
    if (_lastSubpageId == null && nextSub != null) {
      _subpageOpenerFocus = FocusManager.instance.primaryFocus;
    } else if (_lastSubpageId != null && nextSub == null) {
      final opener = _subpageOpenerFocus;
      _subpageOpenerFocus = null;
      if (opener != null && opener.canRequestFocus) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && opener.canRequestFocus) opener.requestFocus();
        });
      }
    }
    _lastSubpageId = nextSub;
    setState(() {});
  }

  /// Stepped back/Escape and outside-tap handler reusing [panelBackStep]:
  /// 1. Pop active subpage back to root panel first
  /// 2. Exit edit mode next
  /// 3. Return false so the layer closes itself only when at rest.
  bool _back() {
    final out = widget.output.name;
    final sid = widget.surface.id;
    final step = panelBackStep(
      detail: shellSurfaceRuntime.activeSubpage(sid, outputName: out) != null,
      editing: shellSurfaceRuntime.isEditing(out, sid),
    );
    switch (step) {
      case PanelBackStep.leaveDetail:
        shellSurfaceRuntime.popSubpage(sid, outputName: out);
      case PanelBackStep.endEditing:
        shellSurfaceRuntime.setEditing(out, sid, false);
      case PanelBackStep.close:
        return false;
    }
    return true;
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      // Let Escape travel up to KitLayer._onPanelKey -> _back().
      return KeyEventResult.ignored;
    }

    final primary = FocusManager.instance.primaryFocus;
    final inEditableText = primary?.context?.widget is EditableText;
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      if (inEditableText) return KeyEventResult.ignored;
      final dir = key == LogicalKeyboardKey.arrowLeft
          ? TraversalDirection.left
          : TraversalDirection.right;
      return (primary?.focusInDirection(dir) ?? false)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown) {
      final dir = key == LogicalKeyboardKey.arrowUp
          ? TraversalDirection.up
          : TraversalDirection.down;
      return (primary?.focusInDirection(dir) ?? false)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    return KeyEventResult.ignored;
  }

  BorderRadius _borderRadius(double radius) {
    final c = Radius.circular(radius);
    return switch (widget.surface.edgeAttachment) {
      ShellEdgeAttachment.none => BorderRadius.all(c),
      ShellEdgeAttachment.leftEdge => BorderRadius.only(
        topRight: c,
        bottomRight: c,
      ),
      ShellEdgeAttachment.rightEdge => BorderRadius.only(
        topLeft: c,
        bottomLeft: c,
      ),
      ShellEdgeAttachment.topEdge => BorderRadius.only(
        bottomLeft: c,
        bottomRight: c,
      ),
      ShellEdgeAttachment.bottomEdge => BorderRadius.only(
        topLeft: c,
        topRight: c,
      ),
    };
  }

  KitConcaveEdge _concaveEdge() => switch (widget.surface.edgeAttachment) {
    ShellEdgeAttachment.topEdge => KitConcaveEdge.top,
    ShellEdgeAttachment.bottomEdge => KitConcaveEdge.bottom,
    ShellEdgeAttachment.leftEdge => KitConcaveEdge.left,
    ShellEdgeAttachment.rightEdge => KitConcaveEdge.right,
    ShellEdgeAttachment.none => KitConcaveEdge.none,
  };

  bool _usesBackdropGlass(BuildContext context) {
    final style = KitStyle.of(context);
    final mat = widget.surface.material == ShellSurfaceMaterial.inherit
        ? (style.surfaceMode == KitSurfaceMode.solid
              ? ShellSurfaceMaterial.solid
              : ShellSurfaceMaterial.liquidGlass)
        : widget.surface.material;
    return mat == ShellSurfaceMaterial.blur ||
        mat == ShellSurfaceMaterial.liquidGlass ||
        mat == ShellSurfaceMaterial.wallpaperAdaptive ||
        mat == ShellSurfaceMaterial.frameless ||
        mat == ShellSurfaceMaterial.inherit;
  }

  bool _useHighContrastDarkGlass(BuildContext context) {
    if (widget.surface.config['highContrastDarkGlass'] != true) return false;
    final style = KitStyle.of(context);
    if (style.custom ||
        kitGlassTint.value ||
        style.usesSystemGlass ||
        style.surfaceMode == KitSurfaceMode.solid) {
      return false;
    }
    return true;
  }

  Widget _buildMaterialShell({
    required BuildContext context,
    required double radius,
    required Widget child,
  }) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final scaledRadius = style.corner(radius);
    final br = _borderRadius(scaledRadius);
    final mat = widget.surface.material == ShellSurfaceMaterial.inherit
        ? (style.surfaceMode == KitSurfaceMode.solid
              ? ShellSurfaceMaterial.solid
              : ShellSurfaceMaterial.liquidGlass)
        : widget.surface.material;

    Color concaveColor = theme.colors.panelBackground;
    Widget shell;
    switch (mat) {
      case ShellSurfaceMaterial.frameless:
        // Frameless floating-tile surfaces must not clip tile drop shadows or
        // spring press growth.
        return child;
      case ShellSurfaceMaterial.solid:
      case ShellSurfaceMaterial.translucent:
        final alpha = mat == ShellSurfaceMaterial.solid ? 1.0 : 0.90;
        concaveColor = theme.colors.panelBackground.withValues(alpha: alpha);
        shell = DecoratedBox(
          decoration: BoxDecoration(
            color: concaveColor,
            borderRadius: br,
            border: Border.all(color: theme.colors.hairlineSoft, width: 0.9),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: theme.brightness == Brightness.dark ? 0.36 : 0.16,
                ),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: ClipRRect(borderRadius: br, child: child),
        );
      case ShellSurfaceMaterial.blur:
      case ShellSurfaceMaterial.liquidGlass:
      case ShellSurfaceMaterial.wallpaperAdaptive:
      case ShellSurfaceMaterial.inherit:
        final mode = mat == ShellSurfaceMaterial.blur
            ? KitSurfaceMode.blur
            : null;
        concaveColor = theme.colors.panelBackground.withValues(alpha: 0.92);
        shell = ClipRRect(
          borderRadius: br,
          child: GlassCard(
            radius: scaledRadius,
            tier: KitTier.popover,
            surfaceMode: mode,
            fade: KitLayer.of(context).animation,
            child: child,
          ),
        );
    }

    final concaveR = widget.surface.concaveRadius;
    final edge = _concaveEdge();
    if (concaveR > 0 && edge != KitConcaveEdge.none) {
      shell = KitConcaveCornerJoiner(
        edge: edge,
        concaveRadius: concaveR,
        color: concaveColor,
        child: shell,
      );
    }
    return shell;
  }

  bool _shouldShowSubpageHeader(ShellPanelSubpageSpec sub) {
    if (widget.surface.config['hideSubpageBackButton'] == true) return false;
    final explicit = widget.surface.config['showSubpageHeader'];
    if (explicit is bool) return explicit;
    return !_isSelfHeadedSubpage(sub);
  }

  Widget _buildFace(BuildContext context, {ShellPanelSubpageSpec? subSpec}) {
    final surface = widget.surface;
    final outName = widget.output.name;
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final hostKind = surface.role == ShellSurfaceRole.drawer
        ? KitModHost.drawer
        : KitModHost.controlCenter;

    Widget face = SingleChildScrollView(
      child: KitModRenderer(
        key: ValueKey<String>('${surface.id}:${subSpec?.id ?? 'root'}'),
        spec: surface.toModSpec(subpageId: subSpec?.id),
        host: hostKind,
        interactive: true,
      ),
    );

    if (subSpec != null && _shouldShowSubpageHeader(subSpec)) {
      face = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DeclarativeSubpageBackHeader(
            title: kitIsChinese(context) ? subSpec.zhTitle : subSpec.title,
            onBack: () =>
                shellSurfaceRuntime.popSubpage(surface.id, outputName: outName),
          ),
          Divider(height: 16, thickness: 0.7, color: theme.colors.hairlineSoft),
          Flexible(fit: FlexFit.loose, child: face),
        ],
      );
    }

    if (subSpec != null && surface.config['hideSubpageBackButton'] == true) {
      face = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () =>
            shellSurfaceRuntime.popSubpage(surface.id, outputName: outName),
        child: face,
      );
    }

    final wrapConvex =
        subSpec != null &&
        !(surface.config['subpageTransition'] == 'tileMorph' &&
            surface.material == ShellSurfaceMaterial.frameless) &&
        (surface.config['subpageMaterial'] == 'convexGlass' ||
            surface.material == ShellSurfaceMaterial.frameless);
    if (wrapConvex) {
      final highContrast = _useHighContrastDarkGlass(context);
      face = KitConvexGlassShell(
        radius: style.corner(surface.cornerRadius),
        tier: KitTier.popover,
        interactive: false,
        highContrastDarkGlass: highContrast,
        child: Padding(padding: const EdgeInsets.all(10), child: face),
      );
    }

    return face;
  }

  Widget _buildContent(BuildContext context, double maxScrollHeight) {
    final surface = widget.surface;
    final outName = widget.output.name;
    final subId = shellSurfaceRuntime.activeSubpage(
      surface.id,
      outputName: outName,
    );
    final subSpec = subId == null ? null : surface.subpages[subId];
    final anchor = shellSurfaceRuntime.subpageAnchor(outName, surface.id);
    final anchorRect = anchor == null
        ? null
        : Rect.fromLTWH(anchor.left, anchor.top, anchor.width, anchor.height);

    final callbacks = KitModPanelCallbacks(
      surfaceId: surface.id,
      output: widget.output,
      floatingGlass: surface.material == ShellSurfaceMaterial.frameless,
      hideSubpageBackButton: surface.config['hideSubpageBackButton'] == true,
    );

    final transitionKind =
        surface.config['subpageTransition'] as String? ?? 'slide';
    final rootFace = _buildFace(context);
    final subFace = subSpec == null
        ? null
        : _buildFace(context, subSpec: subSpec);

    Widget body = FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: Focus(
        focusNode: _hostFocus,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: KitModPanelScope(
          callbacks: callbacks,
          child: Padding(
            padding: EdgeInsets.all(surface.padding),
            child: DeclarativeSubpageTransition(
              transitionKind: transitionKind,
              rootChild: rootFace,
              subpageId: subSpec?.id,
              subpageChild: subFace,
              panelRadius: surface.cornerRadius,
              fadeChildren: surface.material != ShellSurfaceMaterial.frameless,
              anchorGlobalRect: anchorRect,
              anchorRadius: anchor?.radius,
            ),
          ),
        ),
      ),
    );

    if (_useHighContrastDarkGlass(context)) {
      body = ShellTheme(
        data: context.shellTheme.copyWith(
          colors: kitHighContrastDarkGlassColors,
        ),
        child: body,
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxScrollHeight),
      child: _buildMaterialShell(
        context: context,
        radius: surface.cornerRadius,
        child: body,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = widget.surface;
    final scene = MediaQuery.sizeOf(context);
    final barTop = widget.barSide == PanelEdge.top ? widget.barExtent : 0.0;
    final barBottom =
        widget.barSide == PanelEdge.bottom ? widget.barExtent : 0.0;
    final barLeft = widget.barSide == PanelEdge.left ? widget.barExtent : 0.0;
    final barRight = widget.barSide == PanelEdge.right ? widget.barExtent : 0.0;

    final leftPad = barLeft + surface.insets.left;
    final rightPad = barRight + surface.insets.right;
    final topPad = barTop + surface.insets.top;
    final bottomPad = barBottom + surface.insets.bottom;

    final availW = math.max(200.0, scene.width - leftPad - rightPad);
    final availH = math.max(200.0, scene.height - topPad - bottomPad);
    final resolvedW = math.min(
      availW,
      surface.maxWidth != null
          ? math.min(surface.width ?? availW, surface.maxWidth!)
          : (surface.width ?? 392.0),
    );
    final resolvedMaxH = math.min(availH, surface.maxHeight ?? availH);

    final panel = _buildContent(context, resolvedMaxH);
    final anim = KitLayer.of(context).animation;
    final Widget animatedPanel;
    if (surface.chrome.motion == 'edgeSlide') {
      animatedPanel = DeclarativeEdgeSlideShell(
        outputName: widget.output.name,
        surfaceId: surface.id,
        edge: surface.edgeAttachment,
        travelDistance: resolvedW + 24,
        deferHeavyChildren: surface.config['deferHeavyChildren'] == true,
        child: panel,
      );
    } else {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      animatedPanel = _wrapMotion(
        context,
        panel,
        curved,
        fadeOpacity: !_usesBackdropGlass(context),
      );
    }

    final usesEdgeScrim = surface.config['edgeScrim'] == true;
    final edgeFromLeft =
        surface.edgeAttachment == ShellEdgeAttachment.leftEdge ||
        surface.anchor == ShellSurfaceAnchor.leftFullHeight ||
        surface.anchor == ShellSurfaceAnchor.leftCenter;
    final edgeScrimLayer = usesEdgeScrim
        ? Positioned(
            left: edgeFromLeft ? 0 : null,
            right: edgeFromLeft ? null : 0,
            top: 0,
            bottom: 0,
            width: math.min(
              scene.width,
              resolvedW +
                  (edgeFromLeft ? leftPad : rightPad) +
                  NcLook.layout.dimReach,
            ),
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: DeclarativeEdgeDimPainter(
                    shown: anim,
                    fromLeft: edgeFromLeft,
                    strength: NcLook.layout.dim,
                  ),
                ),
              ),
            ),
          )
        : null;

    if (surface.placement.mode == ShellPlacementMode.relative) {
      final base = surface.placement.coordSpace == ShellCoordSpace.workArea
          ? ShellRect(
              left: barLeft,
              top: barTop,
              width: math.max(1.0, scene.width - barLeft - barRight),
              height: math.max(1.0, scene.height - barTop - barBottom),
            )
          : ShellRect(
              left: 0,
              top: 0,
              width: scene.width,
              height: scene.height,
            );
      final targetH = surface.height != null
          ? math.min(availH, surface.height!)
          : resolvedMaxH;
      final relRect = surface.placement.resolveRelativeRect(
        base: base,
        contentWidth: resolvedW,
        contentHeight: targetH,
      );
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (edgeScrimLayer != null) edgeScrimLayer,
          Positioned(
            left: relRect.left,
            top: relRect.top,
            width: relRect.width,
            height: surface.height != null ? relRect.height : null,
            child: animatedPanel,
          ),
        ],
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (edgeScrimLayer != null) edgeScrimLayer,
        _positionSurface(
          child: animatedPanel,
          width: resolvedW,
          height: surface.height != null
              ? math.min(availH, surface.height!)
              : null,
          leftPad: leftPad,
          rightPad: rightPad,
          topPad: topPad,
          bottomPad: bottomPad,
        ),
      ],
    );
  }

  Widget _wrapMotion(
    BuildContext context,
    Widget child,
    Animation<double> progress, {
    required bool fadeOpacity,
  }) {
    final moved = AnimatedBuilder(
      animation: progress,
      builder: (context, inner) {
        final t = progress.value;
        final dx = switch (widget.surface.anchor) {
          ShellSurfaceAnchor.leftFullHeight ||
          ShellSurfaceAnchor.leftCenter => (t - 1.0) * 28.0,
          ShellSurfaceAnchor.rightFullHeight ||
          ShellSurfaceAnchor.rightCenter => (1.0 - t) * 28.0,
          _ => 0.0,
        };
        final dy = switch (widget.surface.anchor) {
          ShellSurfaceAnchor.topLeading ||
          ShellSurfaceAnchor.topCenter ||
          ShellSurfaceAnchor.topTrailing => (1.0 - t) * -10.0,
          ShellSurfaceAnchor.bottomLeading ||
          ShellSurfaceAnchor.bottomCenter ||
          ShellSurfaceAnchor.bottomTrailing => (1.0 - t) * 10.0,
          _ => 0.0,
        };
        return Transform.translate(offset: Offset(dx, dy), child: inner);
      },
      child: child,
    );
    if (!fadeOpacity) return moved;
    return FadeTransition(opacity: progress, child: moved);
  }

  Widget _positionSurface({
    required Widget child,
    required double width,
    required double? height,
    required double leftPad,
    required double rightPad,
    required double topPad,
    required double bottomPad,
  }) {
    final sized = SizedBox(width: width, height: height, child: child);
    return switch (widget.surface.anchor) {
      ShellSurfaceAnchor.leftFullHeight => Positioned(
        left: leftPad,
        top: topPad,
        bottom: bottomPad,
        width: width,
        child: child,
      ),
      ShellSurfaceAnchor.rightFullHeight => Positioned(
        right: rightPad,
        top: topPad,
        bottom: bottomPad,
        width: width,
        child: child,
      ),
      ShellSurfaceAnchor.fullScreen => Positioned(
        left: leftPad,
        right: rightPad,
        top: topPad,
        bottom: bottomPad,
        child: child,
      ),
      ShellSurfaceAnchor.topLeading => Positioned(
        left: leftPad,
        top: topPad,
        child: sized,
      ),
      ShellSurfaceAnchor.topCenter => Positioned(
        left: leftPad,
        right: rightPad,
        top: topPad,
        child: Align(alignment: Alignment.topCenter, child: sized),
      ),
      ShellSurfaceAnchor.topTrailing => Positioned(
        right: rightPad,
        top: topPad,
        child: sized,
      ),
      ShellSurfaceAnchor.leftCenter => Positioned(
        left: leftPad,
        top: topPad,
        bottom: bottomPad,
        child: Align(alignment: Alignment.centerLeft, child: sized),
      ),
      ShellSurfaceAnchor.center => Positioned(
        left: leftPad,
        right: rightPad,
        top: topPad,
        bottom: bottomPad,
        child: Align(alignment: Alignment.center, child: sized),
      ),
      ShellSurfaceAnchor.rightCenter => Positioned(
        right: rightPad,
        top: topPad,
        bottom: bottomPad,
        child: Align(alignment: Alignment.centerRight, child: sized),
      ),
      ShellSurfaceAnchor.bottomLeading => Positioned(
        left: leftPad,
        bottom: bottomPad,
        child: sized,
      ),
      ShellSurfaceAnchor.bottomCenter => Positioned(
        left: leftPad,
        right: rightPad,
        bottom: bottomPad,
        child: Align(alignment: Alignment.bottomCenter, child: sized),
      ),
      ShellSurfaceAnchor.bottomTrailing => Positioned(
        right: rightPad,
        bottom: bottomPad,
        child: sized,
      ),
    };
  }
}
