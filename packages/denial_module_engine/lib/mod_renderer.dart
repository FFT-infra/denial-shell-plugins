import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_services/shell_data_bus.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'mod_actions.dart';
import 'mod_atoms.dart';
import 'mod_eval.dart';
import 'mod_painters.dart';
import 'mod_registry.dart';
import 'mod_schema.dart';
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
  final Map<String, Map<String, Object?>> _sourceData =
      <String, Map<String, Object?>>{};
  final Map<String, String> _sourceErrors = <String, String>{};
  final List<Timer> _timers = <Timer>[];
  final List<Process> _listenProcs = <Process>[];
  final Map<String, LayerLink> _popoverLinks = <String, LayerLink>{};
  OverlayEntry? _popoverEntry;
  String? _openPopoverNodeId;
  int _generation = 0;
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
    _startSources();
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
        !identical(old.spec.rootFor(old.host), widget.spec.rootFor(widget.host))) {
      _syncBusSubscription();
    }
    if (old.useMockData != widget.useMockData ||
        old.spec.id != widget.spec.id ||
        !_sourcesEqual(old.spec.dataSources, widget.spec.dataSources)) {
      _stopSources();
      _startSources();
    }
  }

  @override
  void dispose() {
    _dismissPopover();
    _stopSources();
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

  bool _sourcesEqual(List<KitModDataSource> a, List<KitModDataSource> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].kind != b[i].kind ||
          a[i].command != b[i].command ||
          a[i].url != b[i].url ||
          a[i].jsonPath != b[i].jsonPath ||
          a[i].intervalSeconds != b[i].intervalSeconds ||
          a[i].format != b[i].format ||
          a[i].mode != b[i].mode) {
        return false;
      }
    }
    return true;
  }

  void _stopSources() {
    _generation++;
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    for (final p in _listenProcs) {
      stopTethered(p);
    }
    _listenProcs.clear();
    _sourceErrors.clear();
  }

  void _startSources() {
    if (widget.useMockData) return;
    final gen = _generation;
    for (final ds in widget.spec.dataSources) {
      if (ds.kind != KitModDataSourceKind.shell &&
          ds.kind != KitModDataSourceKind.http) {
        continue;
      }
      if (ds.kind == KitModDataSourceKind.shell && ds.mode == 'listen') {
        unawaited(_listenSource(ds, gen));
      } else {
        unawaited(_pollSource(ds, gen));
        final interval = Duration(seconds: ds.intervalSeconds.clamp(2, 3600));
        _timers.add(Timer.periodic(interval, (_) => unawaited(_pollSource(ds, gen))));
      }
    }
  }

  Map<String, Object?> _parseShellOutput(KitModDataSource ds, String rawOut) {
    final out = rawOut.trim();
    final waybar = parseKitShellOutput(out, ds.format);
    final parsed = <String, Object?>{
      'text': waybar.text.isEmpty && ds.defaultValue.isNotEmpty
          ? ds.defaultValue
          : waybar.text,
      'tooltip': waybar.tooltip,
      'class': waybar.cssClass,
      'percentage': waybar.percentage ?? 0,
    };
    if (out.startsWith('{')) {
      try {
        final decoded = jsonDecode(out);
        if (decoded is Map<String, Object?>) {
          parsed.addAll(decoded);
          if (ds.jsonPath.isNotEmpty) {
            final extracted = lookupKitModPath(ds.jsonPath, decoded);
            if (extracted != null) parsed['text'] = '$extracted';
          }
        }
      } on FormatException {
        _sourceErrors[ds.id] = 'Invalid JSON';
      }
    }
    return parsed;
  }

  Future<void> _listenSource(KitModDataSource ds, int gen) async {
    if (widget.useMockData || gen != _generation || ds.command.trim().isEmpty) {
      return;
    }
    try {
      final proc = await startTethered(<String>['sh', '-c', ds.command]);
      if (gen != _generation || !mounted) {
        stopTethered(proc);
        return;
      }
      _listenProcs.add(proc);
      unawaited(proc.stderr.drain<void>().catchError((Object _) {}));
      proc.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              if (gen != _generation || !mounted || line.trim().isEmpty) return;
              final parsed = _parseShellOutput(ds, line);
              setState(() {
                _sourceErrors.remove(ds.id);
                _sourceData[ds.id] = parsed;
              });
            },
            onDone: () => _listenProcs.remove(proc),
            onError: (Object err) {
              _listenProcs.remove(proc);
              if (gen == _generation && mounted) {
                setState(() => _sourceErrors[ds.id] = '$err');
              }
            },
          );
    } on Object catch (e) {
      if (gen == _generation && mounted) {
        setState(() => _sourceErrors[ds.id] = '$e');
      }
    }
  }

  Future<void> _pollSource(KitModDataSource ds, int gen) async {
    if (widget.useMockData || gen != _generation) return;
    Map<String, Object?>? parsed;
    if (ds.kind == KitModDataSourceKind.shell && ds.command.trim().isNotEmpty) {
      final res = await runDetached(
        'sh',
        <String>['-c', ds.command],
        timeout: const Duration(seconds: 5),
        maxOutputBytes: 32 * 1024,
      );
      if (gen != _generation || !mounted) return;
      if (res.exitCode != 0 && res.stdout.trim().isEmpty) {
        _sourceErrors[ds.id] = 'Exit ${res.exitCode}';
      } else {
        _sourceErrors.remove(ds.id);
      }
      parsed = _parseShellOutput(ds, res.stdout);
    } else if (ds.kind == KitModDataSourceKind.http &&
        ds.url.trim().isNotEmpty) {
      final uri = Uri.tryParse(ds.url.trim());
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
        setState(() => _sourceErrors[ds.id] = 'Bad URL');
        return;
      }
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
      try {
        final req = await client.getUrl(uri);
        final resp = await req.close().timeout(const Duration(seconds: 5));
        final body = await resp.transform(utf8.decoder).join();
        if (gen != _generation || !mounted) return;
        _sourceErrors.remove(ds.id);
        final trimmed = body.trim();
        if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
          final decoded = jsonDecode(trimmed);
          if (decoded is Map<String, Object?>) {
            final extracted = ds.jsonPath.isNotEmpty
                ? lookupKitModPath(ds.jsonPath, decoded)
                : null;
            parsed = <String, Object?>{
              ...decoded,
              'text': extracted != null
                  ? '$extracted'
                  : (decoded['text'] ?? ds.defaultValue),
            };
          } else {
            parsed = <String, Object?>{'text': '$decoded', 'data': decoded};
          }
        } else {
          parsed = <String, Object?>{
            'text': trimmed.isEmpty ? ds.defaultValue : trimmed,
          };
        }
      } on Object catch (e) {
        _sourceErrors[ds.id] = '$e';
        if (ds.defaultValue.isNotEmpty) {
          parsed = <String, Object?>{'text': ds.defaultValue};
        }
      } finally {
        client.close(force: true);
      }
    }
    if (mounted && gen == _generation && (parsed != null || _sourceErrors.containsKey(ds.id))) {
      setState(() {
        if (parsed != null) _sourceData[ds.id] = parsed;
      });
    }
  }

  Map<String, Object?> _buildEvalContext() {
    final base = widget.useMockData
        ? Map<String, Object?>.of(kitModSampleContext)
        : kitModTelemetry.snapshot(
            outputName: _outputName.isNotEmpty ? _outputName : null,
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
      };
    }

    // Populate `source` from first external data source, plus `sources.<id>`.
    if (!widget.useMockData) {
      final sourcesById = <String, Object?>{};
      for (final ds in widget.spec.dataSources) {
        final cur =
            _sourceData[ds.id] ??
            <String, Object?>{
              'text': ds.defaultValue.isEmpty ? '…' : ds.defaultValue,
              'percentage': 0,
              'tooltip': '',
            };
        sourcesById[ds.id] = cur;
      }
      base['sources'] = sourcesById;
      if (widget.spec.dataSources.isNotEmpty) {
        base['source'] = sourcesById[widget.spec.dataSources.first.id];
      } else {
        base['source'] = const <String, Object?>{
          'text': '',
          'percentage': 0,
          'tooltip': '',
        };
      }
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
                      child: _buildNode(overlayCtx, content, _buildEvalContext()),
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

  static Color? _hctRoleColor(String role, Map<String, Object?> ctx) {
    final palette = ctx['palette'];
    if (palette is! Map) return null;
    final hct = palette['hct'];
    if (hct is! Map) return null;
    final key = role.startsWith('hct.') ? role.substring(4) : role;
    final raw = hct[key];
    if (raw is! String) return null;
    final hex = raw.trim().replaceFirst('#', '');
    if (hex.length != 6) return null;
    final rgb = int.tryParse(hex, radix: 16);
    if (rgb == null) return null;
    return Color(0xff000000 | rgb);
  }

  Color _resolveColor(
    BuildContext context,
    String role,
    int? customRgb,
    Map<String, Object?> ctx,
  ) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final baseInk = widget.ink ?? theme.colors.textPrimary;
    return switch (role) {
      'accent' => style.accent(theme),
      'onAccent' => style.onAccent(theme),
      'secondary' => baseInk.withValues(alpha: 0.68),
      'tertiary' => baseInk.withValues(alpha: 0.44),
      'green' => const Color(0xff30d158),
      'orange' => const Color(0xffff9f0a),
      'red' => const Color(0xffff453a),
      'yellow' => const Color(0xffffd60a),
      'purple' => const Color(0xffbf5af2),
      'custom' =>
        customRgb != null ? Color(0xff000000 | customRgb) : style.accent(theme),
      'primary' || '' => baseInk,
      _ => _hctRoleColor(role, ctx) ?? baseInk,
    };
  }

  Color? _resolveBg(
    BuildContext context,
    String role,
    int? customRgb,
    Map<String, Object?> ctx,
  ) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    return switch (role) {
      'none' || '' => null,
      'surface' => theme.colors.panelBackground.withValues(
        alpha: dark ? 0.56 : 0.72,
      ),
      'glass' => ink.withValues(alpha: dark ? 0.09 : 0.06),
      'pill' => ink.withValues(alpha: dark ? 0.11 : 0.08),
      'accent' => style.accent(theme).withValues(alpha: 0.20),
      'accentSolid' => style.accent(theme),
      'custom' =>
        customRgb != null ? Color(0xff000000 | customRgb) : null,
      _ => _hctRoleColor(role, ctx),
    };
  }

  FontWeight _resolveWeight(String weight, KitStyle style) =>
      style.weight(switch (weight) {
        'medium' => FontWeight.w500,
        'semibold' => FontWeight.w600,
        'bold' => FontWeight.w700,
        _ => FontWeight.w400,
      });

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
  ) {
    final style = KitStyle.of(context);
    final accent = style.accent(context.shellTheme);
    final isEditorSelect = widget.onSelectNode != null;
    final selected = isEditorSelect && widget.selectedNodeId == node.id;

    Widget out = child;
    if (isEditorSelect) {
      out = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onSelectNode!(node.id),
        child: Container(
          decoration: selected
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(
                    style.corner(node.radius ?? 8),
                  ),
                  border: Border.all(color: accent, width: 1.6),
                  color: accent.withValues(alpha: 0.07),
                )
              : null,
          child: out,
        ),
      );
      return out;
    }

    final tapAction = node.onTap;
    final secAction = node.onSecondaryTap;
    final midAction = node.onMiddleTap;
    final dblAction = node.onDoubleTap;
    final longAction = node.onLongPress;
    final scrollUp = node.onScrollUp;
    final scrollDown = node.onScrollDown;
    final hasTap = widget.interactive && tapAction != null && tapAction.isActive;
    final hasSec = widget.interactive && secAction != null && secAction.isActive;
    final hasMid = widget.interactive && midAction != null && midAction.isActive;
    final hasDbl = widget.interactive && dblAction != null && dblAction.isActive;
    final hasLong =
        widget.interactive && longAction != null && longAction.isActive;
    final hasScroll =
        widget.interactive &&
        ((scrollUp != null && scrollUp.isActive) ||
            (scrollDown != null && scrollDown.isActive));

    void fire(KitModAction? action, {VoidCallback? popover}) {
      unawaited(
        runKitModAction(
          context,
          widget.spec,
          action,
          evalContext: ctx,
          onOpenPopover: popover,
          surfaceId: _surfaceId.isNotEmpty ? _surfaceId : null,
          outputName: _outputName.isNotEmpty ? _outputName : null,
          monitorId: _monitorId,
        ),
      );
    }

    if (hasScroll || hasMid) {
      out = Listener(
        onPointerSignal: hasScroll
            ? (event) {
                if (event is! PointerScrollEvent) return;
                final dy = event.scrollDelta.dy;
                if (dy < 0 && scrollUp != null && scrollUp.isActive) {
                  fire(scrollUp);
                } else if (dy > 0 &&
                    scrollDown != null &&
                    scrollDown.isActive) {
                  fire(scrollDown);
                }
              }
            : null,
        onPointerDown: hasMid
            ? (event) {
                if (event.buttons == kMiddleMouseButton) {
                  fire(midAction);
                }
              }
            : null,
        child: out,
      );
    }
    if (!hasTap && !hasSec && !hasDbl && !hasLong) return out;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: hasTap
          ? () => fire(
              tapAction,
              popover: node.popoverContent != null
                  ? () => _togglePopover(node, ctx)
                  : null,
            )
          : null,
      onSecondaryTap: hasSec ? () => fire(secAction) : null,
      onDoubleTap: hasDbl ? () => fire(dblAction) : null,
      onLongPress: hasLong ? () => fire(longAction) : null,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: out,
      ),
    );
  }

  Widget _buildChildInFlex(
    BuildContext context,
    KitModNode child,
    Map<String, Object?> ctx,
  ) {
    final built = _buildNode(context, child, ctx);
    if (child.flex > 0) {
      return Expanded(flex: child.flex.clamp(1, 12), child: built);
    }
    return built;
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
    final fg = _resolveColor(context, node.colorRole, node.customColorRgb, ctx);
    final bg = _resolveBg(context, node.bgRole, node.customBgRgb, ctx);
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
        final children = <Widget>[
          for (var i = 0; i < node.children.length; i++) ...<Widget>[
            if (i > 0 && node.gap > 0) SizedBox(height: node.gap),
            _buildChildInFlex(context, node.children[i], ctx),
          ],
        ];
        final col = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: _crossAlign(node.align),
          mainAxisAlignment: _mainAlign(node.align),
          children: children,
        );
        if (node.kind == KitModNodeKind.card) {
          final rad = style.corner(node.radius ?? 14);
          final pad = node.padding > 0 ? node.padding : 10.0;
          final profile = node.glassProfile;
          final useGlass =
              profile == 'flat' ||
              profile == 'convex' ||
              profile == 'solid' ||
              node.bgRole == 'glass' ||
              node.bgRole == 'none' ||
              node.bgRole == 'surface';
          if (useGlass) {
            final cardTier =
                profile == 'convex' ? KitTier.popover : KitTier.card;
            final cardSurfaceMode =
                profile == 'solid' ? KitSurfaceMode.solid : null;
            final double? cardConvexity = switch (profile) {
              'flat' => 0.0,
              'convex' => 1.2,
              _ => null,
            };
            core = GlassCard(
              radius: rad,
              tier: cardTier,
              surfaceMode: cardSurfaceMode,
              convexityOverride: cardConvexity,
              fill: node.bgRole == 'surface' ? bg : null,
              child: Padding(padding: EdgeInsets.all(pad), child: col),
            );
          } else {
            core = Container(
              padding: EdgeInsets.all(pad),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(rad),
                border: Border.all(
                  color: theme.colors.textPrimary.withValues(alpha: 0.10),
                  width: 0.75,
                ),
              ),
              child: col,
            );
          }
        } else {
          core = col;
        }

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
            node.children.sublist(
              i,
              math.min(i + cols, node.children.length),
            ),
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
        final rendered = evalKitModTemplate(node.text, ctx);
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
            fontWeight: _resolveWeight(node.fontWeight, style),
            color: fg,
            decoration: TextDecoration.none,
            height: 1.2,
          ),
        );

      case KitModNodeKind.icon:
        final size = node.width ?? node.fontSize ?? (isBar ? 14.0 : 18.0);
        core = Icon(kitModIconForName(node.icon), size: size, color: fg);

      case KitModNodeKind.image:
        final w = node.width ?? (isBar ? 20.0 : 48.0);
        final h = node.height ?? (isBar ? 20.0 : 48.0);
        final url = evalKitModTemplate(node.imageUrl, ctx).trim();
        final rad = style.corner(node.radius ?? 8);
        Widget fallbackBox() => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: theme.colors.textPrimary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(rad),
          ),
          alignment: Alignment.center,
          child: Icon(
            kitModIconForName(node.icon, fallback: KitIcons.photo),
            size: math.min(w, h) * 0.52,
            color: fg.withValues(alpha: 0.6),
          ),
        );
        if (url.startsWith('http://') || url.startsWith('https://')) {
          core = ClipRRect(
            borderRadius: BorderRadius.circular(rad),
            child: Image.network(
              url,
              width: w,
              height: h,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallbackBox(),
            ),
          );
        } else if (url.startsWith('/') || url.startsWith('file://')) {
          final filePath = url.startsWith('file://') ? url.substring(7) : url;
          core = ClipRRect(
            borderRadius: BorderRadius.circular(rad),
            child: Image.file(
              File(filePath),
              width: w,
              height: h,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallbackBox(),
            ),
          );
        } else {
          core = fallbackBox();
        }

      case KitModNodeKind.ring:
        final maxV = node.maxValue <= 0 ? 100.0 : node.maxValue;
        final ratio = (evalKitModNumber(node.valueExpr, ctx) / maxV).clamp(0.0, 1.0);
        final dim = node.width ?? (isBar ? 20.0 : 54.0);
        final label = node.text.isNotEmpty
            ? evalKitModTemplate(node.text, ctx)
            : '';
        core = SizedBox(
          width: dim,
          height: dim,
          child: CustomPaint(
            painter: KitModRingPainter(
              progress: ratio,
              color: fg,
              trackColor: theme.colors.textPrimary.withValues(alpha: 0.14),
              strokeWidth: isBar ? 2.6 : 5.5,
            ),
            child: label.isEmpty
                ? null
                : Center(
                    child: Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      style: TextStyle(
                        fontSize: (dim * 0.24).clamp(9.0, 14.0),
                        fontWeight: FontWeight.w600,
                        color: theme.colors.textPrimary,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
          ),
        );

      case KitModNodeKind.bar:
        final maxV = node.maxValue <= 0 ? 100.0 : node.maxValue;
        final ratio = (evalKitModNumber(node.valueExpr, ctx) / maxV).clamp(0.0, 1.0);
        final barH = node.height ?? (isBar ? 5.0 : 8.0);
        core = Container(
          width: node.width ?? (isBar ? 54.0 : double.infinity),
          height: barH,
          decoration: BoxDecoration(
            color: theme.colors.textPrimary.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(barH / 2),
          ),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: ratio,
            heightFactor: 1,
            child: Container(
              decoration: BoxDecoration(
                color: fg,
                borderRadius: BorderRadius.circular(barH / 2),
              ),
            ),
          ),
        );

      case KitModNodeKind.chart:
        final rawSeries = evalKitModSeries(node.seriesExpr, ctx);
        final series = rawSeries.isNotEmpty
            ? rawSeries
            : const <double>[18, 28, 22, 35, 31, 42, 36];
        core = SizedBox(
          width: node.width ?? (isBar ? 56.0 : double.infinity),
          height: node.height ?? (isBar ? 18.0 : 38.0),
          child: CustomPaint(
            painter: KitModSparklinePainter(series: series, color: fg),
          ),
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
                  final itemCtx = <String, Object?>{
                    ...ctx,
                    'item': items[i],
                  };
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
        final rad = style.corner(node.radius ?? 10);
        final textStr = evalKitModTemplate(node.text, ctx);
        final btnBg = bg ?? style.accent(theme);
        final btnFg = bg == null && node.colorRole == 'primary'
            ? style.onAccent(theme)
            : fg;
        final labelWidget = Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (node.icon.isNotEmpty) ...<Widget>[
              Icon(kitModIconForName(node.icon), size: 14, color: btnFg),
              if (textStr.isNotEmpty) const SizedBox(width: 5),
            ],
            if (textStr.isNotEmpty)
              Flexible(
                child: Text(
                  textStr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: (node.fontSize ?? 12.5) * style.fontScale,
                    fontWeight: FontWeight.w600,
                    color: btnFg,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
          ],
        );
        core = Pressable(
          onTap: widget.onSelectNode != null
              ? () => widget.onSelectNode!(node.id)
              : () => unawaited(
                  runKitModAction(
                    context,
                    widget.spec,
                    node.onTap,
                    evalContext: ctx,
                    onOpenPopover: node.popoverContent != null
                        ? () => _togglePopover(node, ctx)
                        : null,
                  ),
                ),
          scale: 0.96,
          shape: BorderRadius.circular(rad),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: node.padding > 0 ? node.padding : 10,
              vertical: isBar ? 3 : 7,
            ),
            decoration: BoxDecoration(
              color: btnBg,
              borderRadius: BorderRadius.circular(rad),
            ),
            child: labelWidget,
          ),
        );
        // Button already attaches tap/selection directly; skip double wrap for non-editor.
        if (widget.onSelectNode != null) {
          return _wrapSelectionAndAction(context, node, ctx, core);
        }
        return core;

      case KitModNodeKind.toggle:
        final val = evalKitModBool(node.valueExpr, ctx);
        final action = node.onChanged ??
            node.onTap ??
            const KitModAction(
              kind: KitModActionKind.toggleState,
              key: 'active',
            );
        core = Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (node.text.isNotEmpty) ...<Widget>[
              Flexible(
                child: Text(
                  evalKitModTemplate(node.text, ctx),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: (node.fontSize ?? 13.0) * style.fontScale,
                    fontWeight: _resolveWeight(node.fontWeight, style),
                    color: fg,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              SizedBox(width: node.gap),
            ],
            Transform.scale(
              scale: isBar ? 0.72 : 0.88,
              child: KitSwitch(
                value: val,
                onChanged: widget.onSelectNode != null
                    ? (_) => widget.onSelectNode!(node.id)
                    : widget.interactive
                    ? (next) => unawaited(
                        runKitModAction(
                          context,
                          widget.spec,
                          action,
                          evalContext: ctx,
                          newValue: next,
                        ),
                      )
                    : null,
              ),
            ),
          ],
        );

      case KitModNodeKind.slider:
        final maxV = node.maxValue <= 0 ? 100.0 : node.maxValue;
        final norm = (evalKitModNumber(node.valueExpr, ctx) / maxV).clamp(0.0, 1.0);
        final action = node.onChanged ??
            const KitModAction(
              kind: KitModActionKind.setStateValue,
              key: 'value',
            );
        core = ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: isBar ? 64 : 110,
            maxWidth: node.width ?? (isBar ? 110 : 320),
          ),
          child: IgnorePointer(
            ignoring: !widget.interactive && widget.onSelectNode == null,
            child: KitSlider(
              value: norm,
              inList: true,
              onChanged: widget.onSelectNode != null
                  ? (_) => widget.onSelectNode!(node.id)
                  : widget.interactive
                  ? (v) => unawaited(
                      runKitModAction(
                        context,
                        widget.spec,
                        action,
                        evalContext: ctx,
                        newValue: (v * maxV).round(),
                      ),
                    )
                  : (_) {},
            ),
          ),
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
                        fontWeight: _resolveWeight(node.fontWeight, style),
                        color: fg,
                        decoration: TextDecoration.none,
                      ),
                    ),
                ],
              );
        core = CompositedTransformTarget(link: link, child: triggerChild);

      case KitModNodeKind.expandable:
        final stateKey = node.valueExpr.trim().isNotEmpty
            ? node.valueExpr.trim().replaceFirst(RegExp(r'^state\.'), '')
            : '${node.id}_open';
        final rawOpen = kitModules.stateFor(widget.spec)[stateKey];
        final isOpen = rawOpen == true || widget.onSelectNode != null;
        final titleStr = evalKitModTemplate(
          node.text.isEmpty ? 'Section' : node.text,
          ctx,
        );
        core = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Pressable(
              onTap: widget.onSelectNode != null
                  ? () => widget.onSelectNode!(node.id)
                  : widget.interactive
                  ? () => kitModules.toggleStateKey(widget.spec, stateKey)
                  : null,
              shape: BorderRadius.circular(style.corner(10)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: Row(
                  children: <Widget>[
                    if (node.icon.isNotEmpty) ...<Widget>[
                      Icon(kitModIconForName(node.icon), size: 15, color: fg),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        titleStr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: (node.fontSize ?? 13.0) * style.fontScale,
                          fontWeight: _resolveWeight(
                            node.fontWeight == 'normal'
                                ? 'semibold'
                                : node.fontWeight,
                            style,
                          ),
                          color: fg,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    Icon(
                      isOpen ? KitIcons.chevronDown : KitIcons.chevronRight,
                      size: 13,
                      color: theme.colors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: KitMotion.duration(context, KitMotion.enter),
              curve: KitMotion.outCubic,
              alignment: Alignment.topCenter,
              child: isOpen && node.children.isNotEmpty
                  ? Padding(
                      padding: EdgeInsets.only(top: node.gap),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: _crossAlign(node.align),
                        children: <Widget>[
                          for (var i = 0; i < node.children.length; i++) ...<Widget>[
                            if (i > 0 && node.gap > 0) SizedBox(height: node.gap),
                            _buildNode(context, node.children[i], ctx),
                          ],
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        );

      case KitModNodeKind.tabs:
        final tabKey = node.valueExpr.trim().isNotEmpty
            ? node.valueExpr.trim().replaceFirst(RegExp(r'^state\.'), '')
            : '${node.id}_tab';
        final rawIdx = kitModules.stateFor(widget.spec)[tabKey];
        final count = node.children.length;
        final activeIdx = count == 0
            ? 0
            : (rawIdx is num ? rawIdx.toInt() : 0).clamp(0, count - 1);
        final accent = style.accent(theme);
        core = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (count > 0)
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: theme.colors.textPrimary.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(style.corner(10)),
                ),
                child: Row(
                  children: <Widget>[
                    for (var i = 0; i < count; i++)
                      Expanded(
                        child: Pressable(
                          onTap: widget.onSelectNode != null
                              ? () => widget.onSelectNode!(node.children[i].id)
                              : widget.interactive
                              ? () => kitModules.setStateKey(
                                  widget.spec.id,
                                  tabKey,
                                  i,
                                )
                              : null,
                          shape: BorderRadius.circular(style.corner(8)),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: i == activeIdx
                                  ? accent.withValues(alpha: 0.22)
                                  : null,
                              borderRadius: BorderRadius.circular(
                                style.corner(8),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              evalKitModTemplate(
                                node.children[i].text.isNotEmpty
                                    ? node.children[i].text
                                    : node.children[i].id,
                                ctx,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12 * style.fontScale,
                                fontWeight: i == activeIdx
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: i == activeIdx ? accent : fg,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (count > 0) ...<Widget>[
              SizedBox(height: node.gap),
              _buildNode(context, node.children[activeIdx], ctx),
            ],
          ],
        );

      case KitModNodeKind.input:
        final fieldKey = node.valueExpr.trim().isNotEmpty
            ? node.valueExpr.trim().replaceFirst(RegExp(r'^state\.'), '')
            : '${node.id}_text';
        final current =
            kitModules.stateFor(widget.spec)[fieldKey]?.toString() ?? '';
        core = KitModTextInput(
          value: current,
          placeholder: evalKitModTemplate(
            node.text.isEmpty ? 'Type here...' : node.text,
            ctx,
          ),
          icon: node.icon,
          fg: fg,
          radius: style.corner(node.radius ?? 9),
          enabled: widget.interactive && widget.onSelectNode == null,
          onChanged: (next) {
            kitModules.setStateKey(widget.spec.id, fieldKey, next);
            if (node.onChanged != null && node.onChanged!.isActive) {
              unawaited(
                runKitModAction(
                  context,
                  widget.spec,
                  node.onChanged,
                  evalContext: ctx,
                  newValue: next,
                  surfaceId: _surfaceId.isNotEmpty ? _surfaceId : null,
                  outputName: _outputName.isNotEmpty ? _outputName : null,
                  monitorId: _monitorId,
                ),
              );
            }
          },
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

    if (node.kind != KitModNodeKind.card &&
        node.kind != KitModNodeKind.button &&
        (bg != null || node.padding > 0 || node.width != null || node.height != null)) {
      core = Container(
        width: (node.kind == KitModNodeKind.ring ||
                node.kind == KitModNodeKind.image ||
                node.kind == KitModNodeKind.bar ||
                node.kind == KitModNodeKind.chart ||
                node.kind == KitModNodeKind.spacer ||
                node.kind == KitModNodeKind.divider)
            ? null
            : node.width,
        height: (node.kind == KitModNodeKind.ring ||
                node.kind == KitModNodeKind.image ||
                node.kind == KitModNodeKind.bar ||
                node.kind == KitModNodeKind.chart ||
                node.kind == KitModNodeKind.spacer ||
                node.kind == KitModNodeKind.divider)
            ? null
            : node.height,
        padding: node.padding > 0 ? EdgeInsets.all(node.padding) : null,
        decoration: bg != null
            ? BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(
                  style.corner(node.radius ?? (isBar ? 10 : 12)),
                ),
              )
            : null,
        child: core,
      );
    }

    return _wrapSelectionAndAction(context, node, ctx, core);
  }

  @override
  Widget build(BuildContext context) {
    final evalCtx = _buildEvalContext();
    final rootNode = widget.spec.rootFor(widget.host);
    Widget content = _buildNode(context, rootNode, evalCtx);
    if (widget.showDiagnostics && _sourceErrors.isNotEmpty) {
      final firstErr = _sourceErrors.entries.first;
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
    if (widget.host == KitModHost.bar) {
      return Center(child: content);
    }
    return content;
  }
}

