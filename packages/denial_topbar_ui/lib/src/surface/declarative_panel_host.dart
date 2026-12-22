import 'dart:math' as math;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_concave_corners.dart';
import 'package:denial_design/kit_control_math.dart';
import 'package:denial_design/kit_convex_glass.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_settings.dart' show showKitSettings;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/kit_action_registry.dart' show kitActions;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_menu.dart' show BarMenuEntry;
import '../bar_preferences.dart' show barSettingsProvider;
import '../bar_settings.dart' show BarCcDetailLayout, BarCcOpenMotion, BarSettings;
import '../panel_context_menu_math.dart';
import '../panels/control_gallery.dart'
    show
        ControlGalleryInlineOverlay,
        controlGalleryDialogKey,
        controlGalleryInlineStateKey;
import '../panels/nc_parts.dart' show NcLook;
import '../panels/shell_notifications_hub.dart' show showCustomCcTileSheet;
import 'declarative_panel_geometry.dart';
import 'declarative_panel_layout.dart';
import 'declarative_panel_motion.dart';
import 'panel_context_menu.dart';

/// Diagnostic snapshot of the most recent outside-tap evaluation inside
/// [DeclarativePanelHost], exposed for `cua` UI verification.
Map<String, Object?>? lastDeclarativeOutsideTapDiag;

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
  bool initialEditing = false,
}) {
  final resolved = surface.resolvedForOutput(output.name);
  Rect? anchorRect = anchorKey != null ? kitSceneRect(anchorKey) : null;
  if (anchorRect == null && resolved.config['anchorToTrigger'] == true) {
    final rawAnchorX =
        shellSurfaceRuntime.localState(output.name, resolved.id)['anchorX'];
    if (rawAnchorX is num && rawAnchorX.isFinite) {
      anchorRect = Rect.fromLTWH(rawAnchorX.toDouble(), 0, 0, 0);
    }
  }
  final usesEdgeSlide = resolved.chrome.motion == 'edgeSlide';
  final usesEdgeScrim = resolved.config['edgeScrim'] == true;
  final isFloatingCc =
      resolved.slot == 'primaryPanel' &&
      resolved.material == ShellSurfaceMaterial.frameless;
  final isLaunchpadSurface = resolved.config['motionStyle'] == 'launchpad';
  final BarCcOpenMotion ccMotion =
      ref.read(barSettingsProvider).value?.ccOpenMotion ??
      BarCcOpenMotion.dissolve;
  final (Duration openDur, Duration closeDur) = isLaunchpadSurface
      ? (
          const Duration(milliseconds: 210),
          const Duration(milliseconds: 160),
        )
      : isFloatingCc
      ? switch (ccMotion) {
          BarCcOpenMotion.dissolve => (
            const Duration(milliseconds: 160),
            const Duration(milliseconds: 85),
          ),
          BarCcOpenMotion.softBloom => (
            const Duration(milliseconds: 175),
            const Duration(milliseconds: 125),
          ),
          BarCcOpenMotion.cascade => (
            const Duration(milliseconds: 165),
            const Duration(milliseconds: 115),
          ),
          BarCcOpenMotion.spring => (
            const Duration(milliseconds: 165),
            const Duration(milliseconds: 125),
          ),
          BarCcOpenMotion.instant => (Duration.zero, Duration.zero),
        }
      : (KitMotion.travel, KitMotion.layerExit);
  shellSurfaceRuntime.clearSubpages(resolved.id, outputName: output.name);
  shellSurfaceRuntime.clearSubpageAnchor(output.name, resolved.id);
  shellSurfaceRuntime.setEditing(output.name, resolved.id, initialEditing);
  showKitLayer(
    ref: ref,
    keyName: kitPanelKey,
    panelId: resolved.id,
    monitorId: output.monitorId,
    debugLabel: 'Manifest ${resolved.id}',
    open: openDur,
    close: closeDur,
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
      anchorRect: anchorRect,
      onClose: close,
    ),
  );
}

class _DeclarativePanelHost extends ConsumerStatefulWidget {
  const _DeclarativePanelHost({
    required this.surface,
    required this.services,
    required this.output,
    required this.barSide,
    required this.barExtent,
    required this.onClose,
    this.anchorRect,
  });

  final ShellSurfaceSpec surface;
  final ShellServices services;
  final DisplayOutput output;
  final PanelEdge barSide;
  final double barExtent;
  final Rect? anchorRect;
  final VoidCallback onClose;

  @override
  ConsumerState<_DeclarativePanelHost> createState() =>
      _DeclarativePanelHostState();
}

class _DeclarativePanelHostState extends ConsumerState<_DeclarativePanelHost> {
  static int _nextSessionToken = 0;
  static final Map<String, int> _activeSessionTokens = <String, int>{};

  final FocusNode _hostFocus = FocusNode(debugLabel: 'DeclarativePanelHost');
  final GlobalKey _stackKey = GlobalKey();
  final GlobalKey _panelKey = GlobalKey();
  final GlobalKey _rootFaceKey = GlobalKey();
  final GlobalKey _subpageFaceKey = GlobalKey();
  final PanelContextMenuLifecycle<PanelContextMenuRequest> _menuLifecycle =
      PanelContextMenuLifecycle<PanelContextMenuRequest>();
  late final PanelContextMenuHandle _menuHandle = PanelContextMenuHandle(
    show: _showContextMenu,
    dismiss: _dismissContextMenu,
  );
  FocusNode? _subpageOpenerFocus;
  String? _lastSubpageId;
  bool _wasEditing = false;
  ValueChanged<bool Function()?>? _intercept;
  ValueChanged<bool Function(Offset? position)?>? _outsideIntercept;
  late final String _sessionKey = '${widget.output.name}::${widget.surface.id}';
  late final int _sessionToken = ++_nextSessionToken;
  late final DeclarativePanelGeometryController _geoCtrl =
      DeclarativePanelGeometryController(
        surfaceId: widget.surface.id,
        outputName: widget.output.name,
      );

  static bool _hasControlsTileGrid(KitModNode node) {
    if (node.kind == KitModNodeKind.tileGrid &&
        node.atomOptions['binding'] == 'controls') {
      return true;
    }
    for (final child in node.children) {
      if (_hasControlsTileGrid(child)) return true;
    }
    return false;
  }

  void _syncEditGallery(bool editing) {
    if (!_hasControlsTileGrid(_liveSurface.root)) return;
    _wasEditing = editing;
    final out = widget.output.name;
    final sid = widget.surface.id;
    shellSurfaceRuntime.setLocalState(
      out,
      sid,
      controlGalleryInlineStateKey,
      editing,
    );
    if (!editing) {
      closeKitDialog(controlGalleryDialogKey);
    }
  }

  @override
  void initState() {
    super.initState();
    _activeSessionTokens[_sessionKey] = _sessionToken;
    shellSurfaceRuntime.addListener(_onRuntimeChanged);
    shellManifestRegistry.addListener(_onStyleOrManifestChanged);
    kitModules.addListener(_onStyleOrManifestChanged);
    kitStyle.addListener(_onStyleOrManifestChanged);
    kitSurfaceMode.addListener(_onStyleOrManifestChanged);
    kitGlassFrost.addListener(_onStyleOrManifestChanged);
    kitGlassFollowSystem.addListener(_onStyleOrManifestChanged);
    kitActions.addListener(_onStyleOrManifestChanged);
    _geoCtrl.attach();
    final initialEdit = shellSurfaceRuntime.isEditing(
      widget.output.name,
      widget.surface.id,
    );
    _wasEditing = initialEdit;
    if (initialEdit && _hasControlsTileGrid(_liveSurface.root)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (shellSurfaceRuntime.isEditing(
          widget.output.name,
          widget.surface.id,
        )) {
          shellSurfaceRuntime.setLocalState(
            widget.output.name,
            widget.surface.id,
            controlGalleryInlineStateKey,
            true,
          );
        }
      });
    }
  }

  void _onStyleOrManifestChanged() {
    if (mounted) setState(() {});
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
    outsideHook?.call(_handleOutsideTap);
  }

  @override
  void dispose() {
    _menuLifecycle.onHostClosed();
    _intercept?.call(null);
    _outsideIntercept?.call(null);
    shellSurfaceRuntime.removeListener(_onRuntimeChanged);
    shellManifestRegistry.removeListener(_onStyleOrManifestChanged);
    kitModules.removeListener(_onStyleOrManifestChanged);
    kitStyle.removeListener(_onStyleOrManifestChanged);
    kitSurfaceMode.removeListener(_onStyleOrManifestChanged);
    kitGlassFrost.removeListener(_onStyleOrManifestChanged);
    kitGlassFollowSystem.removeListener(_onStyleOrManifestChanged);
    kitActions.removeListener(_onStyleOrManifestChanged);
    _geoCtrl.dispose();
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
      if (_hasControlsTileGrid(_liveSurface.root)) {
        closeKitDialog(controlGalleryDialogKey);
      }
    }
    _hostFocus.dispose();
    super.dispose();
  }

  void _showContextMenu({
    required Offset globalPosition,
    required List<BarMenuEntry> entries,
    double minWidth = 196,
  }) {
    if (!mounted || entries.isEmpty) return;
    final box = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    final local = box != null && box.hasSize
        ? box.globalToLocal(globalPosition)
        : globalPosition;
    _menuLifecycle.open(
      PanelContextMenuRequest(
        localAnchor: local,
        entries: entries,
        minWidth: minWidth,
      ),
    );
    setState(() {});
  }

  void _dismissContextMenu() {
    if (_menuLifecycle.dismiss() && mounted) setState(() {});
  }

  void _onRuntimeChanged() {
    if (!mounted) return;
    final nextSub = shellSurfaceRuntime.activeSubpage(
      widget.surface.id,
      outputName: widget.output.name,
    );
    if (_lastSubpageId != nextSub) _menuLifecycle.dismiss();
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
    final nowEditing = shellSurfaceRuntime.isEditing(
      widget.output.name,
      widget.surface.id,
    );
    if (nowEditing != _wasEditing) {
      _syncEditGallery(nowEditing);
    }
    setState(() {});
  }

  /// Stepped back/Escape and outside-tap handler reusing [panelBackStep]:
  /// 1. Pop active subpage back to root panel first
  /// 2. Exit edit mode next
  /// 3. Return false so the layer closes itself only when at rest.
  bool _back() {
    if (_menuLifecycle.handleBack()) {
      if (mounted) setState(() {});
      return true;
    }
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
        if (_hasControlsTileGrid(_liveSurface.root)) {
          closeKitDialog(controlGalleryDialogKey);
        }
      case PanelBackStep.close:
        return false;
    }
    return true;
  }

  /// Handles pointer taps outside the active face:
  /// 1. Dismisses an open context menu first.
  /// 2. Silently absorbs taps falling inside the active visible face's outer
  ///    `outsideEdgeBuffer` / `subpageOutsideEdgeBuffer` halo (matching macOS
  ///    frameless Control Centre's invisible NSPanel margin, clamped away from
  ///    the top bar so menu-bar taps still close/switch cleanly).
  /// 3. Honors `config['popSubpageOnOutsideTap'] == false` to dismiss the
  ///    entire panel directly when clicking beyond the edge buffer.
  bool _handleOutsideTap(Offset? globalPosition) {
    if (_menuLifecycle.handleBack()) {
      if (mounted) setState(() {});
      return true;
    }
    final out = widget.output.name;
    final sid = widget.surface.id;
    final hasSubpage =
        shellSurfaceRuntime.activeSubpage(sid, outputName: out) != null;
    final rawBuffer = hasSubpage
        ? (_liveSurface.config['subpageOutsideEdgeBuffer'] ??
              _liveSurface.config['outsideEdgeBuffer'])
        : _liveSurface.config['outsideEdgeBuffer'];
    final buffer = rawBuffer is num && rawBuffer.isFinite
        ? rawBuffer.toDouble()
        : 0.0;
    if (buffer > 0 && globalPosition != null) {
      final faceKey = hasSubpage ? _subpageFaceKey : _rootFaceKey;
      final candidate =
          faceKey.currentContext?.findRenderObject() ??
          _panelKey.currentContext?.findRenderObject();
      if (candidate is RenderBox && candidate.hasSize) {
        final space = context.getInheritedWidgetOfExactType<KitLayerSpace>();
        final scale = space?.scale ?? 1.0;
        final origin = space?.origin ?? Offset.zero;
        final faceRect = kitScreenRect(candidate);
        final bufferRect = resolveOutsideEdgeBufferRect(
          faceScreenRect: faceRect,
          bufferPx: buffer,
          scale: scale,
          outputOrigin: origin,
          outputSize: MediaQuery.sizeOf(context),
          barSide: widget.barSide,
          barExtent: widget.barExtent,
        );
        final hit = bufferRect.contains(globalPosition);
        lastDeclarativeOutsideTapDiag = <String, Object?>{
          'surfaceId': sid,
          'hasSubpage': hasSubpage,
          'buffer': buffer,
          'scale': scale,
          'barSide': widget.barSide.name,
          'barExtent': widget.barExtent,
          'tap': <double>[globalPosition.dx, globalPosition.dy],
          'faceRect': <double>[
            faceRect.left,
            faceRect.top,
            faceRect.right,
            faceRect.bottom,
          ],
          'bufferRect': <double>[
            bufferRect.left,
            bufferRect.top,
            bufferRect.right,
            bufferRect.bottom,
          ],
          'absorbed': hit,
        };
        if (hit) return true;
      }
    }
    if (hasSubpage && _liveSurface.config['popSubpageOnOutsideTap'] == false) {
      return false;
    }
    return _back();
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

  ShellManifest? get _liveManifest =>
      shellManifestRegistry.resolveActive(kitPreset.value);

  ShellSurfaceSpec get _liveSurface =>
      _liveManifest
          ?.surfaceById(widget.surface.id)
          ?.resolvedForOutput(widget.output.name) ??
      widget.surface;

  BorderRadius _borderRadius(double radius, ShellEdgeAttachment edge) {
    final c = Radius.circular(radius);
    return switch (edge) {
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

  KitConcaveEdge _concaveEdge(ShellEdgeAttachment edge) => switch (edge) {
    ShellEdgeAttachment.topEdge => KitConcaveEdge.top,
    ShellEdgeAttachment.bottomEdge => KitConcaveEdge.bottom,
    ShellEdgeAttachment.leftEdge => KitConcaveEdge.left,
    ShellEdgeAttachment.rightEdge => KitConcaveEdge.right,
    ShellEdgeAttachment.none => KitConcaveEdge.none,
  };

  bool _usesBackdropGlass(EffectivePanelLayout layout) {
    final mat = layout.material;
    return mat == ShellSurfaceMaterial.blur ||
        mat == ShellSurfaceMaterial.liquidGlass ||
        mat == ShellSurfaceMaterial.wallpaperAdaptive ||
        mat == ShellSurfaceMaterial.frameless ||
        mat == ShellSurfaceMaterial.inherit;
  }

  bool _useHighContrastDarkGlass(
    BuildContext context,
    ShellSurfaceSpec surface,
  ) {
    if (surface.config['highContrastDarkGlass'] != true) return false;
    final style = KitStyle.of(context);
    if (kitGlassTint.value ||
        style.usesSystemGlass ||
        style.surfaceMode == KitSurfaceMode.solid) {
      return false;
    }
    return true;
  }

  Widget _buildMaterialShell({
    required BuildContext context,
    required ShellSurfaceSpec surface,
    required EffectivePanelLayout layout,
    required double radius,
    required Widget child,
  }) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final scaledRadius = style.corner(radius);
    final br = _borderRadius(scaledRadius, layout.edgeAttachment);
    final mat = layout.material;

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
            surfaceId: surface.id,
            surfaceMode: mode,
            fade: KitLayer.of(context).animation,
            child: child,
          ),
        );
    }

    final concaveR = surface.concaveRadius;
    final edge = _concaveEdge(layout.edgeAttachment);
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

  bool _shouldShowSubpageHeader(
    ShellSurfaceSpec surface,
    ShellPanelSubpageSpec sub,
  ) {
    if (surface.config['hideSubpageBackButton'] == true) return false;
    final explicit = surface.config['showSubpageHeader'];
    if (explicit is bool) return explicit;
    return !isSelfHeadedShellSubpage(sub);
  }

  Widget _buildFace(
    BuildContext context, {
    required ShellSurfaceSpec surface,
    required EffectivePanelLayout layout,
    ShellPanelSubpageSpec? subSpec,
    bool hideSubpageBackButton = false,
  }) {
    final outName = widget.output.name;
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final hostKind = surface.role == ShellSurfaceRole.drawer
        ? KitModHost.drawer
        : KitModHost.controlCenter;
    final merged = shellSurfaceRuntime.notificationCenterMerged ?? true;
    final effectiveSurface = subSpec == null
        ? adaptNcSurfaceForLayout(
            surface: surface,
            layout: layout,
            merged: merged,
          )
        : surface;

    final rendered = KitModRenderer(
      key: ValueKey<String>(
        '${effectiveSurface.id}:${subSpec?.id ?? 'root'}:${layout.ncLayout.name}:${shellSurfaceRuntime.notificationCenterMerged ?? true}',
      ),
      spec: effectiveSurface.toModSpec(
        subpageId: subSpec?.id,
        manifestDataSources:
            _liveManifest?.dataSources ?? const <KitModDataSource>[],
      ),
      host: hostKind,
      interactive: true,
    );
    Widget face = surface.config['edgeToEdge'] == true
        ? rendered
        : SingleChildScrollView(
            padding: surface.role == ShellSurfaceRole.drawer
                ? const EdgeInsets.only(bottom: 16)
                : null,
            child: rendered,
          );

    if (subSpec != null && _shouldShowSubpageHeader(surface, subSpec)) {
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

    if (subSpec == null &&
        layout.material == ShellSurfaceMaterial.frameless &&
        surface.role != ShellSurfaceRole.drawer &&
        surface.config['disableEditContextMenu'] != true) {
      face = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTapUp: (details) => _showContextMenu(
          globalPosition: details.globalPosition,
          entries: buildEmptyControlCenterMenuEntries(
            context,
            editing: shellSurfaceRuntime.isEditing(outName, surface.id),
            onToggleEditing: () => shellSurfaceRuntime.setEditing(
              outName,
              surface.id,
              !shellSurfaceRuntime.isEditing(outName, surface.id),
            ),
            onOpenSettings: () {
              widget.onClose();
              showKitSettings(ref: ref, page: 'control_center');
            },
          ),
        ),
        child: face,
      );
    }

    final isFloatingTileMorph =
        layout.subpageTransition == 'tileMorph' &&
        layout.material == ShellSurfaceMaterial.frameless;
    final wrapConvex =
        subSpec != null &&
        !isFloatingTileMorph &&
        (surface.config['subpageMaterial'] == 'convexGlass' ||
            layout.material == ShellSurfaceMaterial.frameless);
    if (wrapConvex) {
      final highContrast = _useHighContrastDarkGlass(context, surface);
      face = KitConvexGlassShell(
        radius: style.corner(surface.cornerRadius),
        tier: KitTier.popover,
        interactive: false,
        opticalSizeHint: layout.width,
        highContrastDarkGlass: highContrast,
        child: Padding(padding: const EdgeInsets.all(10), child: face),
      );
    } else if (subSpec != null && isFloatingTileMorph) {
      face = Padding(padding: const EdgeInsets.all(10), child: face);
    } else if (subSpec != null &&
        surface.padding == 0 &&
        surface.config['fullBleedSubpages'] != true) {
      face = Padding(padding: const EdgeInsets.all(14), child: face);
    }

    if (subSpec != null) {
      // macOS floating subpages hide the `<` button and step back to the grid
      // when tapping any non-interactive region inside the card (including its
      // 10px edge padding). HitTestBehavior.opaque keeps KitLayer._outside from
      // double-firing on pointerDown while letting inner buttons/scroll win.
      face = hideSubpageBackButton
          ? GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => shellSurfaceRuntime.popSubpage(
                surface.id,
                outputName: outName,
              ),
              child: face,
            )
          : Listener(behavior: HitTestBehavior.opaque, child: face);
    }

    return face;
  }

  Widget _buildContent(
    BuildContext context, {
    required ShellSurfaceSpec surface,
    required EffectivePanelLayout layout,
    required BarSettings settings,
    required double maxScrollHeight,
  }) {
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
      floatingGlass: layout.material == ShellSurfaceMaterial.frameless,
      hideSubpageBackButton:
          surface.config['hideSubpageBackButton'] == true &&
          settings.ccDetailLayout != BarCcDetailLayout.fullPanel,
    );

    final rootFace = KeyedSubtree(
      key: _rootFaceKey,
      child: _buildFace(context, surface: surface, layout: layout),
    );
    final subFace = subSpec == null
        ? null
        : KeyedSubtree(
            key: _subpageFaceKey,
            child: _buildFace(
              context,
              surface: surface,
              layout: layout,
              subSpec: subSpec,
              hideSubpageBackButton: callbacks.hideSubpageBackButton,
            ),
          );

    Widget body = KitActionShortcutsScope(
      outputName: widget.output.name,
      monitorId: widget.output.monitorId,
      child: FocusTraversalGroup(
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
                transitionKind: layout.subpageTransition,
                rootChild: rootFace,
                subpageId: subSpec?.id,
                subpageChild: subFace,
                panelRadius: surface.cornerRadius,
                fadeChildren: layout.material != ShellSurfaceMaterial.frameless,
                anchorGlobalRect: anchorRect,
                anchorRadius: anchor?.radius,
              ),
            ),
          ),
        ),
      ),
    );

    if (_useHighContrastDarkGlass(context, surface)) {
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
        surface: surface,
        layout: layout,
        radius: surface.cornerRadius,
        child: body,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = _liveSurface;
    final style = KitStyle.of(context);
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final layout = resolveEffectivePanelLayout(
      surface: surface,
      style: style,
      settings: settings,
      barSide: widget.barSide,
      anchorRect: widget.anchorRect,
    );
    final scene = MediaQuery.sizeOf(context);
    final barTop = widget.barSide == PanelEdge.top ? widget.barExtent : 0.0;
    final barBottom =
        widget.barSide == PanelEdge.bottom ? widget.barExtent : 0.0;
    final barLeft = widget.barSide == PanelEdge.left ? widget.barExtent : 0.0;
    final barRight = widget.barSide == PanelEdge.right ? widget.barExtent : 0.0;

    final edgeToEdge = surface.config['edgeToEdge'] == true;
    final leftPad = edgeToEdge ? 0.0 : barLeft + surface.insets.left;
    final rightPad = edgeToEdge ? 0.0 : barRight + surface.insets.right;
    final topFraction = (surface.config['topFraction'] as num?)?.toDouble();
    final topPad = edgeToEdge
        ? 0.0
        : (topFraction != null &&
              topFraction > 0 &&
              topFraction < 0.6 &&
              layout.anchor == ShellSurfaceAnchor.topCenter)
        ? math.max(barTop + surface.insets.top, scene.height * topFraction)
        : barTop + surface.insets.top;
    final bottomPad = edgeToEdge ? 0.0 : barBottom + surface.insets.bottom;

    final geoCfg = DeclarativePanelGeometryConfig.fromConfig(surface.config);
    final minTop = edgeToEdge ? 0.0 : barTop + 8.0;
    final stageMetrics = DeclarativePanelStageMetrics(
      sceneWidth: scene.width,
      sceneHeight: scene.height,
      leftPad: leftPad,
      rightPad: rightPad,
      minTop: minTop,
      defaultTop: topPad,
      bottomPad: bottomPad,
    );
    _geoCtrl.syncStage(config: geoCfg, metrics: stageMetrics);
    final useFreeGeometry =
        geoCfg.enabled && layout.anchor == ShellSurfaceAnchor.topCenter;
    final availW = math.max(200.0, scene.width - leftPad - rightPad);
    final availH = math.max(
      200.0,
      scene.height - (useFreeGeometry ? minTop : topPad) - bottomPad,
    );
    final resolvedW = math.min(
      availW,
      surface.maxWidth != null
          ? math.min(layout.width ?? availW, surface.maxWidth!)
          : (layout.width ?? 392.0),
    );
    final resolvedMaxH = math.min(availH, layout.maxHeight ?? availH);

    final Widget rawPanel = KeyedSubtree(
      key: _panelKey,
      child: PanelContextMenuScope(
        handle: _menuHandle,
        child: _buildContent(
          context,
          surface: surface,
          layout: layout,
          settings: settings,
          maxScrollHeight: resolvedMaxH,
        ),
      ),
    );
    final Widget panel = !geoCfg.enabled
        ? rawPanel
        : DeclarativePanelGeometryScope(
            controller: _geoCtrl,
            config: geoCfg,
            child: rawPanel,
          );
    final anim = KitLayer.of(context).animation;
    final isSpotlightEntry = surface.config['motionStyle'] == 'spotlight';
    final isLaunchpadEntry = surface.config['motionStyle'] == 'launchpad';
    final Widget animatedPanel = layout.useEdgeSlide
        ? DeclarativeEdgeSlideShell(
            outputName: widget.output.name,
            surfaceId: surface.id,
            edge: layout.edgeAttachment,
            travelDistance: resolvedW + 24,
            deferHeavyChildren: surface.config['deferHeavyChildren'] == true,
            child: panel,
          )
        : isLaunchpadEntry
        // LaunchpadView drives its own zero-rebuild compositor FadeTransition
        // on the pre-blurred backdrop and ScaleTransition+FadeTransition on
        // its RepaintBoundary-cached grid directly from KitLayer.animation.
        ? panel
        : isSpotlightEntry
        ? AnimatedBuilder(
            animation: anim,
            child: panel,
            builder: (context, inner) {
              final t = Curves.easeOutCubic.transform(
                anim.value.clamp(0.0, 1.0),
              );
              final scale = 0.985 + 0.015 * t;
              return Transform.scale(
                scale: scale,
                alignment: Alignment.topCenter,
                child: inner,
              );
            },
          )
        : wrapDeclarativeMotion(
            child: panel,
            animation: anim,
            anchor: layout.anchor,
            openMotion: settings.ccOpenMotion,
            fadeOpacity: !_usesBackdropGlass(layout),
            panelEntry: style.entry,
            panelBead: style.panelBead,
          );

    final Widget presentedPanel = animatedPanel;

    final hasControlsGrid = _hasControlsTileGrid(surface.root);
    final editingControls =
        hasControlsGrid &&
        shellSurfaceRuntime.isEditing(widget.output.name, surface.id);
    final inlineGalleryOpen =
        editingControls &&
        shellSurfaceRuntime.localState(
              widget.output.name,
              surface.id,
            )[controlGalleryInlineStateKey] !=
            false;
    final panelOnLeft =
        layout.anchor == ShellSurfaceAnchor.topLeading ||
        layout.anchor == ShellSurfaceAnchor.bottomLeading ||
        layout.anchor == ShellSurfaceAnchor.leftCenter ||
        layout.anchor == ShellSurfaceAnchor.leftFullHeight;
    final Widget? inlineGalleryLayer = inlineGalleryOpen
        ? Positioned.fill(
            child: ControlGalleryInlineOverlay(
              outputName: widget.output.name,
              surfaceId: surface.id,
              panelWidth: resolvedW,
              panelSidePad: panelOnLeft ? leftPad : rightPad,
              topBarExtent: barTop,
              panelOnLeft: panelOnLeft,
              onCreateCustom: () => showCustomCcTileSheet(ref),
              onEditCustom: (id) => showCustomCcTileSheet(ref, editingId: id),
            ),
          )
        : null;

    final edgeFromLeft =
        layout.edgeAttachment == ShellEdgeAttachment.leftEdge ||
        layout.anchor == ShellSurfaceAnchor.leftFullHeight ||
        layout.anchor == ShellSurfaceAnchor.leftCenter ||
        layout.anchor == ShellSurfaceAnchor.topLeading ||
        layout.anchor == ShellSurfaceAnchor.bottomLeading;
    final edgeScrimLayer = buildDeclarativeBackdropEffect(
      surface: surface,
      shown: anim,
      edgeFromLeft: edgeFromLeft,
      sceneWidth: scene.width,
      resolvedW: resolvedW,
      sidePad: edgeFromLeft ? leftPad : rightPad,
      defaultScrimStrength: NcLook.layout.dim,
      defaultScrimReach: NcLook.layout.dimReach,
    );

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
      final targetH = layout.height != null
          ? math.min(availH, layout.height!)
          : resolvedMaxH;
      final relRect = surface.placement.resolveRelativeRect(
        base: base,
        contentWidth: resolvedW,
        contentHeight: targetH,
      );
      return Stack(
        key: _stackKey,
        fit: StackFit.expand,
        children: <Widget>[
          if (edgeScrimLayer != null) edgeScrimLayer,
          Positioned(
            key: const ValueKey<String>('declarative_panel_surface'),
            left: relRect.left,
            top: relRect.top,
            width: relRect.width,
            height: layout.height != null ? relRect.height : null,
            child: presentedPanel,
          ),
          if (inlineGalleryLayer != null) inlineGalleryLayer,
          if (_menuLifecycle.active case final req?)
            Positioned.fill(
              key: const ValueKey<String>('declarative_context_menu'),
              child: PanelGlassContextMenuOverlay(
                request: req,
                onDismiss: _dismissContextMenu,
              ),
            ),
        ],
      );
    }

    return Stack(
      key: _stackKey,
      fit: StackFit.expand,
      children: <Widget>[
        if (edgeScrimLayer != null) edgeScrimLayer,
        if (useFreeGeometry)
          Positioned.fill(
            key: const ValueKey<String>('declarative_panel_surface'),
            child: AnimatedBuilder(
              animation: _geoCtrl.positionListenable,
              child: Align(
                alignment: Alignment.topCenter,
                child: presentedPanel,
              ),
              builder: (context, cachedPanel) => Transform.translate(
                offset: _geoCtrl.resolveStageTranslation(),
                child: cachedPanel,
              ),
            ),
          )
        else
          positionDeclarativeSurface(
            key: const ValueKey<String>('declarative_panel_surface'),
            child: presentedPanel,
            anchor: layout.anchor,
            width: resolvedW,
            height: layout.height != null
                ? math.min(availH, layout.height!)
                : null,
            leftPad: leftPad,
            rightPad: rightPad,
            topPad: topPad,
            bottomPad: bottomPad,
            sceneWidth: scene.width,
            nearCenterDx: layout.nearCenterDx,
          ),
        if (inlineGalleryLayer != null) inlineGalleryLayer,
        if (_menuLifecycle.active case final req?)
          Positioned.fill(
            key: const ValueKey<String>('declarative_context_menu'),
            child: PanelGlassContextMenuOverlay(
              request: req,
              onDismiss: _dismissContextMenu,
            ),
          ),
      ],
    );
  }
}
