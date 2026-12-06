import 'dart:math' as math;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/shell_data_bus.dart';
import 'package:flutter/widgets.dart';

import 'mod_atoms.dart';
import 'mod_data_runner.dart';
import 'mod_eval.dart';
import 'mod_node_controls.dart';
import 'mod_registry.dart';
import 'mod_schema.dart';
import 'mod_tile_grid_node.dart';
import 'shell_surface_manifest.dart';

/// Maps a symbolic SF-style or descriptive icon name into a crisp vendored
/// [KitIcons] glyph shared across all shell surfaces and declarative modules.
IconData kitModIconForName(
  String? name, {
  IconData fallback = KitIcons.squareGrid,
}) => kitIconForName(name, fallback: fallback);

/// Live & preview renderer for any composable declarative [KitModSpec].
class KitModRenderer extends StatefulWidget {
  const KitModRenderer({
    required this.spec,
    this.host = KitModHost.widget,
    this.useMockData = false,
    this.interactive = true,
    this.selectedNodeId,
    this.onSelectNode,
    this.compactPreview = false,
    this.showDiagnostics = false,
    this.ink,
    this.extraContext,
    super.key,
  });

  final KitModSpec spec;
  final KitModHost host;
  final bool useMockData;
  final bool interactive;
  final String? selectedNodeId;
  final ValueChanged<String>? onSelectNode;
  final bool compactPreview;
  final bool showDiagnostics;
  final Color? ink;

  /// Optional host-scoped dynamic context merged into template & `visibleWhen`
  /// evaluation (e.g. `app.*` metadata inside a Dock application context menu).
  final Map<String, Object?>? extraContext;

  @override
  State<KitModRenderer> createState() => _KitModRendererState();
}

class _KitModRendererState extends State<KitModRenderer> {
  late final KitModDataRunner _dataRunner = KitModDataRunner(
    onChanged: _onModelChanged,
  );
  final Map<String, LayerLink> _popoverLinks = <String, LayerLink>{};
  OverlayEntry? _popoverEntry;
  String? _openPopoverNodeId;
  ShellBusSubscription? _busSub;
  String _outputName = '';
  String _surfaceId = '';
  int? _monitorId;
  bool _surfaceRuntimeListening = false;

  @override
  void initState() {
    super.initState();
    kitModules.addListener(_onModelChanged);
    kitModAtoms.addListener(_onModelChanged);
    _syncBusSubscription();
    _dataRunner.start(widget.spec.dataSources, useMockData: widget.useMockData);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cb = KitModPanelScope.of(context);
    final nextOut = cb.output?.name ?? '';
    final nextSurfaceId = cb.surfaceId ?? '';
    final nextMonitorId = cb.output?.monitorId;
    if (nextOut != _outputName ||
        nextSurfaceId != _surfaceId ||
        nextMonitorId != _monitorId) {
      _outputName = nextOut;
      _surfaceId = nextSurfaceId;
      _monitorId = nextMonitorId;
      _syncBusSubscription();
    }
    final wantsSurfaceState = _surfaceId.isNotEmpty;
    if (wantsSurfaceState && !_surfaceRuntimeListening) {
      shellSurfaceRuntime.addListener(_onModelChanged);
      _surfaceRuntimeListening = true;
    } else if (!wantsSurfaceState && _surfaceRuntimeListening) {
      shellSurfaceRuntime.removeListener(_onModelChanged);
      _surfaceRuntimeListening = false;
    }
  }

  @override
  void didUpdateWidget(KitModRenderer old) {
    super.didUpdateWidget(old);
    if (old.useMockData != widget.useMockData ||
        old.host != widget.host ||
        old.spec.id != widget.spec.id ||
        !identical(
          old.spec.rootFor(old.host),
          widget.spec.rootFor(widget.host),
        )) {
      _syncBusSubscription();
    }
    if (old.useMockData != widget.useMockData ||
        old.spec.id != widget.spec.id ||
        !KitModDataRunner.sourcesEqual(
          old.spec.dataSources,
          widget.spec.dataSources,
        )) {
      _dataRunner.stop();
      _dataRunner.start(
        widget.spec.dataSources,
        useMockData: widget.useMockData,
      );
    }
  }

  @override
  void dispose() {
    _dismissPopover();
    _dataRunner.dispose();
    _busSub?.cancel();
    _busSub = null;
    if (_surfaceRuntimeListening) {
      shellSurfaceRuntime.removeListener(_onModelChanged);
      _surfaceRuntimeListening = false;
    }
    kitModules.removeListener(_onModelChanged);
    kitModAtoms.removeListener(_onModelChanged);
    super.dispose();
  }

  void _syncBusSubscription() {
    _busSub?.cancel();
    _busSub = null;
    if (widget.useMockData) return;
    final demand = extractKitModTopics(widget.spec.rootFor(widget.host));
    if (demand.isEmpty) return;
    _busSub = shellDataBus.subscribe(
      demand.topics,
      _onModelChanged,
      outputName: _outputName.isNotEmpty ? _outputName : null,
      includeSeconds: demand.needsSeconds,
    );
  }

  void _onModelChanged() {
    if (mounted) setState(() {});
  }

  Map<String, Object?> _buildEvalContext() {
    final base = Map<String, Object?>.of(
      widget.useMockData
          ? kitModSampleContext
          : shellDataBus.snapshot(
              outputName: _outputName.isNotEmpty ? _outputName : null,
            ),
    );
    if (widget.extraContext case final extra? when extra.isNotEmpty) {
      base.addAll(extra);
    }
    final sharedState = kitModules.stateFor(widget.spec);
    final surfaceLocal = _surfaceId.isNotEmpty
        ? shellSurfaceRuntime.localState(_outputName, _surfaceId)
        : const <String, Object?>{};
    final mergedState = surfaceLocal.isEmpty
        ? sharedState
        : <String, Object?>{...sharedState, ...surfaceLocal};
    base['sharedState'] = sharedState;
    base['state'] = widget.useMockData && mergedState.isEmpty
        ? kitModSampleContext['state']
        : mergedState;
    if (_surfaceId.isNotEmpty) {
      final activeSub = shellSurfaceRuntime.activeSubpage(
        _surfaceId,
        outputName: _outputName,
      );
      base['surface'] = <String, Object?>{
        'id': _surfaceId,
        'outputName': _outputName,
        'subpage': activeSub ?? '',
        'expanded': activeSub != null,
        'editing': shellSurfaceRuntime.isEditing(_outputName, _surfaceId),
      };
    }
    if (!widget.useMockData) {
      _dataRunner.populateContext(widget.spec, base);
    }
    return base;
  }

  void _dismissPopover() {
    _popoverEntry?.remove();
    _popoverEntry = null;
    _openPopoverNodeId = null;
  }

  void _togglePopover(KitModNode node, Map<String, Object?> ctx) {
    if (_openPopoverNodeId == node.id) {
      _dismissPopover();
      return;
    }
    _dismissPopover();
    final content = node.popoverContent;
    if (content == null) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final link = _popoverLinks.putIfAbsent(node.id, LayerLink.new);
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero)
        : Offset.zero;
    final placeAbove = origin.dy > 320;
    _openPopoverNodeId = node.id;
    _popoverEntry = OverlayEntry(
      builder: (overlayCtx) {
        final theme = overlayCtx.shellTheme;
        final style = KitStyle.of(overlayCtx);
        return Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _dismissPopover,
                child: const SizedBox.expand(),
              ),
            ),
            CompositedTransformFollower(
              link: link,
              showWhenUnlinked: false,
              targetAnchor: placeAbove
                  ? Alignment.topCenter
                  : Alignment.bottomCenter,
              followerAnchor: placeAbove
                  ? Alignment.bottomCenter
                  : Alignment.topCenter,
              offset: Offset(0, placeAbove ? -8 : 8),
              child: DefaultTextStyle(
                style: TextStyle(
                  color: theme.colors.textPrimary,
                  decoration: TextDecoration.none,
                ),
                child: GlassCard(
                  radius: style.corner(16),
                  tier: KitTier.popover,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 160,
                      maxWidth: 320,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: _buildNode(
                        overlayCtx,
                        content,
                        _buildEvalContext(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    overlay.insert(_popoverEntry!);
  }

  CrossAxisAlignment _crossAlign(String align) => switch (align) {
    'center' => CrossAxisAlignment.center,
    'end' => CrossAxisAlignment.end,
    'stretch' => CrossAxisAlignment.stretch,
    _ => CrossAxisAlignment.start,
  };

  MainAxisAlignment _mainAlign(String align) => switch (align) {
    'center' => MainAxisAlignment.center,
    'end' => MainAxisAlignment.end,
    _ => MainAxisAlignment.start,
  };

  Widget _wrapSelectionAndAction(
    BuildContext context,
    KitModNode node,
    Map<String, Object?> ctx,
    Widget child,
  ) => wrapKitModSelectionAndAction(
    context,
    spec: widget.spec,
    node: node,
    ctx: ctx,
    child: child,
    interactive: widget.interactive,
    selectedNodeId: widget.selectedNodeId,
    onSelectNode: widget.onSelectNode,
    onOpenPopover: node.popoverContent != null
        ? () => _togglePopover(node, ctx)
        : null,
    surfaceId: _surfaceId,
    outputName: _outputName,
    monitorId: _monitorId,
  );

  Widget _buildChildInFlex(
    BuildContext context,
    KitModNode child,
    Map<String, Object?> ctx,
  ) {
    final built = _buildNode(context, child, ctx);
    return child.flex > 0
        ? Expanded(flex: child.flex.clamp(1, 12), child: built)
        : built;
  }

  Widget _buildNode(
    BuildContext context,
    KitModNode node,
    Map<String, Object?> ctx,
  ) {
    if (node.visibleWhen.isNotEmpty && widget.onSelectNode == null) {
      if (!evalKitModBool(node.visibleWhen, ctx)) {
        return const SizedBox.shrink();
      }
    }

    final style = KitStyle.of(context);
    final theme = context.shellTheme;
    final fg = resolveKitModColor(
      context,
      node.colorRole,
      node.customColorRgb,
      ctx,
      inkOverride: widget.ink,
    );
    final bg = resolveKitModBg(context, node.bgRole, node.customBgRgb, ctx);
    final isBar = widget.host == KitModHost.bar || widget.compactPreview;

    Widget core;
    switch (node.kind) {
      case KitModNodeKind.row:
        final hasFlex = node.children.any((c) => c.flex > 0);
        core = Row(
          mainAxisSize: hasFlex ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: isBar
              ? CrossAxisAlignment.center
              : _crossAlign(node.align),
          mainAxisAlignment: _mainAlign(node.align),
          children: <Widget>[
            for (var i = 0; i < node.children.length; i++) ...<Widget>[
              if (i > 0 && node.gap > 0) SizedBox(width: node.gap),
              _buildChildInFlex(context, node.children[i], ctx),
            ],
          ],
        );

      case KitModNodeKind.column:
      case KitModNodeKind.card:
        final col = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: _crossAlign(node.align),
          mainAxisAlignment: _mainAlign(node.align),
          children: <Widget>[
            for (var i = 0; i < node.children.length; i++) ...<Widget>[
              if (i > 0 && node.gap > 0) SizedBox(height: node.gap),
              _buildChildInFlex(context, node.children[i], ctx),
            ],
          ],
        );
        core = node.kind == KitModNodeKind.card
            ? buildKitModCard(
                context,
                node: node,
                content: col,
                bg: bg,
                ctx: ctx,
                interactive: widget.interactive && widget.onSelectNode == null,
                inkOverride: widget.ink,
              )
            : col;

      case KitModNodeKind.stack:
        core = Stack(
          alignment: switch (node.align) {
            'center' => Alignment.center,
            'end' => Alignment.bottomRight,
            _ => Alignment.topLeft,
          },
          children: <Widget>[
            for (final child in node.children) _buildNode(context, child, ctx),
          ],
        );

      case KitModNodeKind.grid:
        final cols = node.columns.clamp(1, 6);
        final rows = <List<KitModNode>>[];
        for (var i = 0; i < node.children.length; i += cols) {
          rows.add(
            node.children.sublist(i, math.min(i + cols, node.children.length)),
          );
        }
        core = Column(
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
                          ? _buildNode(context, rows[r][c], ctx)
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ],
          ],
        );

      case KitModNodeKind.tileGrid:
        core = buildKitModTileGrid(
          context,
          spec: widget.spec,
          node: node,
          evalContext: ctx,
          buildChild: _buildNode,
          interactive: widget.interactive,
          isEditorSelect: widget.onSelectNode != null,
          outputName: _outputName,
          surfaceId: _surfaceId,
        );

      case KitModNodeKind.spacer:
        core = node.width != null || node.height != null
            ? SizedBox(width: node.width, height: node.height)
            : const SizedBox(width: 6, height: 6);

      case KitModNodeKind.divider:
        core = Container(
          width: node.width ?? double.infinity,
          height: node.height ?? 1,
          color: fg.withValues(alpha: 0.16),
        );

      case KitModNodeKind.text:
        final localized =
            kitIsChinese(context) && node.zhText.isNotEmpty
            ? node.zhText
            : node.text;
        final rendered = evalKitModTemplate(localized, ctx);
        final fSize = (node.fontSize ?? (isBar ? 12.0 : 13.0)) * style.fontScale;
        core = Text(
          rendered,
          maxLines: isBar ? 1 : 3,
          softWrap: !isBar,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: style.fontFamily,
            package: style.fontFamily == null ? null : style.fontPackage,
            fontFamilyFallback: const <String>[
              'Source Han Sans CN',
              'Noto Sans CJK SC',
            ],
            fontSize: fSize,
            fontWeight: resolveKitModWeight(node.fontWeight, style),
            color: fg,
            decoration: TextDecoration.none,
            height: 1.2,
          ),
        );

      case KitModNodeKind.icon:
        final size = node.width ?? node.fontSize ?? (isBar ? 14.0 : 18.0);
        core = Icon(kitModIconForName(node.icon), size: size, color: fg);

      case KitModNodeKind.image:
        core = buildKitModImage(
          context,
          node: node,
          ctx: ctx,
          fg: fg,
          isBar: isBar,
        );

      case KitModNodeKind.ring:
        core = buildKitModRing(context, node: node, ctx: ctx, fg: fg, isBar: isBar);

      case KitModNodeKind.bar:
        core = buildKitModBar(context, node: node, ctx: ctx, fg: fg, isBar: isBar);

      case KitModNodeKind.chart:
        core = buildKitModChart(
          context,
          node: node,
          ctx: ctx,
          fg: fg,
          isBar: isBar,
          inkOverride: widget.ink,
        );

      case KitModNodeKind.list:
        final items = evalKitModList(node.seriesExpr, ctx);
        final tpl = node.itemTemplate;
        if (tpl == null) {
          core = Text(
            kitTr(context, 'Empty list template'),
            style: TextStyle(
              fontSize: 11,
              color: theme.colors.textSecondary,
              decoration: TextDecoration.none,
            ),
          );
        } else if (items.isEmpty) {
          core = const SizedBox.shrink();
        } else {
          core = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: _crossAlign(node.align),
            children: <Widget>[
              for (var i = 0; i < items.length && i < 16; i++) ...<Widget>[
                if (i > 0 && node.gap > 0) SizedBox(height: node.gap),
                () {
                  final itemCtx = <String, Object?>{...ctx, 'item': items[i]};
                  final built = _buildNode(context, tpl, itemCtx);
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

      case KitModNodeKind.button:
        core = buildKitModButton(
          context,
          spec: widget.spec,
          node: node,
          ctx: ctx,
          fg: fg,
          bg: bg,
          isBar: isBar,
          onSelectNode: widget.onSelectNode,
          onTogglePopover: _togglePopover,
          surfaceId: _surfaceId,
          outputName: _outputName,
          monitorId: _monitorId,
        );
        if (node.quarterTurns != 0) {
          core = RotatedBox(quarterTurns: node.quarterTurns, child: core);
        }
        return widget.onSelectNode != null
            ? _wrapSelectionAndAction(context, node, ctx, core)
            : core;

      case KitModNodeKind.toggle:
        core = buildKitModToggle(
          context,
          spec: widget.spec,
          node: node,
          ctx: ctx,
          fg: fg,
          isBar: isBar,
          interactive: widget.interactive,
          onSelectNode: widget.onSelectNode,
          surfaceId: _surfaceId,
          outputName: _outputName,
          monitorId: _monitorId,
        );

      case KitModNodeKind.slider:
        core = buildKitModSlider(
          context,
          spec: widget.spec,
          node: node,
          ctx: ctx,
          isBar: isBar,
          interactive: widget.interactive,
          onSelectNode: widget.onSelectNode,
          surfaceId: _surfaceId,
          outputName: _outputName,
          monitorId: _monitorId,
        );

      case KitModNodeKind.popover:
        final link = _popoverLinks.putIfAbsent(node.id, LayerLink.new);
        final triggerChild = node.children.isNotEmpty
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var i = 0; i < node.children.length; i++) ...<Widget>[
                    if (i > 0 && node.gap > 0) SizedBox(width: node.gap),
                    _buildNode(context, node.children[i], ctx),
                  ],
                ],
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (node.icon.isNotEmpty) ...<Widget>[
                    Icon(kitModIconForName(node.icon), size: 14, color: fg),
                    if (node.text.isNotEmpty) const SizedBox(width: 5),
                  ],
                  if (node.text.isNotEmpty)
                    Text(
                      evalKitModTemplate(node.text, ctx),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: (node.fontSize ?? 12.0) * style.fontScale,
                        fontWeight: resolveKitModWeight(node.fontWeight, style),
                        color: fg,
                        decoration: TextDecoration.none,
                      ),
                    ),
                ],
              );
        core = CompositedTransformTarget(link: link, child: triggerChild);

      case KitModNodeKind.expandable:
        core = buildKitModExpandable(
          context,
          spec: widget.spec,
          node: node,
          ctx: ctx,
          fg: fg,
          interactive: widget.interactive,
          onSelectNode: widget.onSelectNode,
          buildNode: _buildNode,
          crossAlign: _crossAlign(node.align),
        );

      case KitModNodeKind.tabs:
        core = buildKitModTabs(
          context,
          spec: widget.spec,
          node: node,
          ctx: ctx,
          fg: fg,
          interactive: widget.interactive,
          onSelectNode: widget.onSelectNode,
          buildNode: _buildNode,
        );

      case KitModNodeKind.input:
        core = buildKitModInput(
          context,
          spec: widget.spec,
          node: node,
          ctx: ctx,
          fg: fg,
          interactive: widget.interactive,
          onSelectNode: widget.onSelectNode,
          surfaceId: _surfaceId,
          outputName: _outputName,
          monitorId: _monitorId,
        );

      case KitModNodeKind.atom:
        final built = kitModAtoms.build(
          context,
          node.atomId,
          host: widget.host,
          options: node.atomOptions,
          compact: isBar,
        );
        if (built != null) {
          core = built;
        } else {
          final atomMeta = kitModAtoms.byId(node.atomId);
          core = Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                kitModIconForName(atomMeta?.icon ?? node.icon),
                size: 14,
                color: fg,
              ),
              const SizedBox(width: 6),
              Text(
                node.atomId.isEmpty ? 'atom' : node.atomId,
                style: TextStyle(
                  fontSize: 12,
                  color: fg,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          );
        }
    }

    final border = resolveKitModBorder(
      context,
      node,
      ctx,
      inkOverride: widget.ink,
    );
    final isSelfSized =
        node.kind == KitModNodeKind.ring ||
        node.kind == KitModNodeKind.image ||
        node.kind == KitModNodeKind.bar ||
        node.kind == KitModNodeKind.chart ||
        node.kind == KitModNodeKind.slider ||
        node.kind == KitModNodeKind.spacer ||
        node.kind == KitModNodeKind.divider;
    if (node.kind != KitModNodeKind.card &&
        node.kind != KitModNodeKind.button &&
        (bg != null ||
            border != null ||
            node.padding > 0 ||
            (!isSelfSized && (node.width != null || node.height != null)))) {
      core = Container(
        width: isSelfSized ? null : node.width,
        height: isSelfSized ? null : node.height,
        padding: node.padding > 0 ? EdgeInsets.all(node.padding) : null,
        decoration: (bg != null || border != null)
            ? BoxDecoration(
                color: bg,
                border: border,
                borderRadius: BorderRadius.circular(
                  style.corner(node.radius ?? (isBar ? 10 : 12)),
                ),
              )
            : null,
        child: core,
      );
    }

    if (node.quarterTurns != 0) {
      core = RotatedBox(quarterTurns: node.quarterTurns, child: core);
    }
    return _wrapSelectionAndAction(context, node, ctx, core);
  }

  @override
  Widget build(BuildContext context) {
    final evalCtx = _buildEvalContext();
    final rootNode = widget.spec.rootFor(widget.host);
    Widget content = _buildNode(context, rootNode, evalCtx);
    if (widget.showDiagnostics && _dataRunner.errors.isNotEmpty) {
      final firstErr = _dataRunner.errors.entries.first;
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          content,
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xffff9f0a).withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '⚠ ${firstErr.key}: ${firstErr.value}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: Color(0xffff9f0a),
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ],
      );
    }
    return widget.host == KitModHost.bar ? Center(child: content) : content;
  }
}
