import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'detached_run.dart';
import 'glass_card.dart';
import 'kit_action_registry.dart';
import 'kit_controls.dart';
import 'kit_l10n.dart';
import 'kit_module_schema.dart';
import 'kit_part.dart';
import 'kit_pressable.dart';
import 'kit_style.dart';
import 'kit_tile_builders.dart';
import 'kit_tiles.dart';
import 'kit_widget_builders.dart';
import 'kit_widgets.dart';

/// Maps a symbolic SF-style or descriptive icon name into a crisp vendored
/// [KitIcons] glyph shared across all shell surfaces and declarative modules.
IconData kitModIconForName(
  String? name, {
  IconData fallback = KitIcons.squareGrid,
}) => kitIconForName(name, fallback: fallback);

/// Signature for a natively compiled capability component (`LocalWidgetLibrary`
/// analog from Flutter RFW) that declarative modules can compose by ID.
typedef KitModAtomBuilder =
    Widget Function(
      BuildContext context, {
      required KitModHost host,
      required Map<String, Object?> options,
      required bool compact,
    });

/// Descriptor for a registered native system capability atom usable inside
/// declarative modules via [KitModNodeKind.atom].
class KitModAtomSpec {
  const KitModAtomSpec({
    required this.id,
    required this.label,
    required this.zhLabel,
    required this.icon,
    required this.builder,
    this.description = '',
  });

  final String id;
  final String label;
  final String zhLabel;
  final String icon;
  final String description;
  final KitModAtomBuilder builder;
}

/// Process-wide registry of native capability atoms populated by host plugins.
class KitModAtomRegistry extends ChangeNotifier {
  KitModAtomRegistry._();

  final Map<String, KitModAtomSpec> _atoms = <String, KitModAtomSpec>{};

  List<KitModAtomSpec> get all =>
      List<KitModAtomSpec>.unmodifiable(_atoms.values);

  KitModAtomSpec? byId(String id) => _atoms[id];

  void registerAll(Iterable<KitModAtomSpec> specs) {
    var changed = false;
    for (final s in specs) {
      if (identical(_atoms[s.id], s)) continue;
      _atoms[s.id] = s;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  Widget? build(
    BuildContext context,
    String id, {
    required KitModHost host,
    Map<String, Object?> options = const <String, Object?>{},
    bool compact = false,
  }) => _atoms[id]?.builder(context, host: host, options: options, compact: compact);
}

final KitModAtomRegistry kitModAtoms = KitModAtomRegistry._();

/// Process-wide live telemetry snapshot shared across declarative modules in
/// Top Bar, Dock, Control Centre, Widgets, and Module Studio preview.
class KitModTelemetryStore extends ChangeNotifier {
  final Map<String, Map<String, Object?>> _groups =
      <String, Map<String, Object?>>{
        for (final entry in kitModSampleContext.entries)
          if (entry.key != 'state' && entry.key != 'source')
            entry.key: Map<String, Object?>.of(
              entry.value as Map<String, Object?>,
            ),
      };

  static const List<String> _weekdays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const List<String> _months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  void updateGroup(
    String group,
    Map<String, Object?> values, {
    bool notify = true,
  }) {
    final prev = _groups[group];
    if (prev != null && _shallowMapEqual(prev, values)) return;
    _groups[group] = Map<String, Object?>.unmodifiable(values);
    if (notify) notifyListeners();
  }

  void updateAll(Map<String, Map<String, Object?>> data) {
    var changed = false;
    for (final entry in data.entries) {
      final prev = _groups[entry.key];
      if (prev == null || !_shallowMapEqual(prev, entry.value)) {
        _groups[entry.key] = Map<String, Object?>.unmodifiable(entry.value);
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  final Set<void Function(bool hasSubscribers)> _subscriberListeners =
      <void Function(bool hasSubscribers)>{};

  bool get hasSubscribers => hasListeners;

  void addSubscriberListener(void Function(bool hasSubscribers) listener) =>
      _subscriberListeners.add(listener);

  void removeSubscriberListener(void Function(bool hasSubscribers) listener) =>
      _subscriberListeners.remove(listener);

  void _notifySubscribersChanged() {
    final active = hasListeners;
    for (final listener
        in List<void Function(bool hasSubscribers)>.of(_subscriberListeners)) {
      listener(active);
    }
  }

  @override
  void addListener(VoidCallback listener) {
    final had = hasListeners;
    super.addListener(listener);
    if (!had && hasListeners) {
      _notifySubscribersChanged();
    }
  }

  @override
  void removeListener(VoidCallback listener) {
    final had = hasListeners;
    super.removeListener(listener);
    if (had && !hasListeners) {
      _notifySubscribersChanged();
    }
  }

  Map<String, Object?> snapshot() {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    return <String, Object?>{
      ..._groups,
      'time': <String, Object?>{
        'hhmm': '$hh:$mm',
        'weekday': _weekdays[(now.weekday - 1).clamp(0, 6)],
        'day': '${now.day}',
        'monthYear': '${_months[(now.month - 1).clamp(0, 11)]} ${now.year}',
      },
    };
  }

  static bool _shallowMapEqual(
    Map<String, Object?> a,
    Map<String, Object?> b,
  ) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key)) return false;
      final bv = b[entry.key];
      if (entry.value is List && bv is List) {
        final al = entry.value as List;
        if (al.length != bv.length) return false;
        for (var i = 0; i < al.length; i++) {
          if (al[i] != bv[i]) return false;
        }
      } else if (entry.value != bv) {
        return false;
      }
    }
    return true;
  }
}

final KitModTelemetryStore kitModTelemetry = KitModTelemetryStore();

/// Executes a declarative [KitModAction].
Future<void> runKitModAction(
  BuildContext context,
  KitModSpec spec,
  KitModAction? action, {
  Map<String, Object?> evalContext = const <String, Object?>{},
  Object? newValue,
  VoidCallback? onOpenPopover,
}) async {
  if (action == null || action.kind == KitModActionKind.none) return;
  final ctx = <String, Object?>{
    ...evalContext,
    'value': ?newValue,
  };
  final target = evalKitModTemplate(action.target, ctx).trim();
  final arg = evalKitModTemplate(action.arg, ctx).trim();

  switch (action.kind) {
    case KitModActionKind.none:
      return;
    case KitModActionKind.toggleState:
      kitModules.toggleStateKey(spec, action.key);
    case KitModActionKind.incrementState:
      kitModules.incrementStateKey(spec, action.key, action.delta);
    case KitModActionKind.setStateValue:
      final val = newValue ?? (target.isNotEmpty ? target : arg);
      kitModules.setStateKey(spec.id, action.key, val);
    case KitModActionKind.openPopover:
      onOpenPopover?.call();
    case KitModActionKind.shellCommand:
      if (target.isEmpty) return;
      unawaited(
        runDetached('sh', <String>['-c', target], timeout: const Duration(seconds: 8)),
      );
    case KitModActionKind.openUrl:
      if (target.isEmpty) return;
      unawaited(
        runDetached('xdg-open', <String>[target], timeout: const Duration(seconds: 5)),
      );
    case KitModActionKind.shellAction:
      final actionId = target.isNotEmpty ? target : arg;
      if (actionId.isEmpty) return;
      final effectiveArg = arg.isNotEmpty
          ? arg
          : (newValue != null ? '$newValue' : null);
      await kitActions.invoke(actionId, arg: effectiveArg);
  }
}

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

  @override
  void initState() {
    super.initState();
    kitModules.addListener(_onModelChanged);
    kitModTelemetry.addListener(_onModelChanged);
    kitModAtoms.addListener(_onModelChanged);
    _startSources();
  }

  @override
  void didUpdateWidget(KitModRenderer old) {
    super.didUpdateWidget(old);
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
    kitModules.removeListener(_onModelChanged);
    kitModTelemetry.removeListener(_onModelChanged);
    kitModAtoms.removeListener(_onModelChanged);
    super.dispose();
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
      p.kill();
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
      final proc = await Process.start(
        'sh',
        <String>['-c', ds.command],
        mode: ProcessStartMode.detachedWithStdio,
      );
      if (gen != _generation || !mounted) {
        proc.kill();
        return;
      }
      _listenProcs.add(proc);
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
            onError: (Object err) {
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
        : kitModTelemetry.snapshot();
    final stateMap = kitModules.stateFor(widget.spec);
    base['state'] = widget.useMockData && stateMap.isEmpty
        ? kitModSampleContext['state']
        : stateMap;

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

  Color _resolveColor(
    BuildContext context,
    String role,
    int? customRgb,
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
      _ => baseInk,
    };
  }

  Color? _resolveBg(BuildContext context, String role, int? customRgb) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    return switch (role) {
      'surface' => theme.colors.panelBackground.withValues(
        alpha: dark ? 0.56 : 0.72,
      ),
      'glass' => ink.withValues(alpha: dark ? 0.09 : 0.06),
      'pill' => ink.withValues(alpha: dark ? 0.11 : 0.08),
      'accent' => style.accent(theme).withValues(alpha: 0.20),
      'accentSolid' => style.accent(theme),
      'custom' =>
        customRgb != null ? Color(0xff000000 | customRgb) : null,
      _ => null,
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
    final scrollUp = node.onScrollUp;
    final scrollDown = node.onScrollDown;
    final hasTap =
        widget.interactive &&
        tapAction != null &&
        tapAction.kind != KitModActionKind.none;
    final hasSec =
        widget.interactive &&
        secAction != null &&
        secAction.kind != KitModActionKind.none;
    final hasScroll =
        widget.interactive &&
        ((scrollUp != null && scrollUp.kind != KitModActionKind.none) ||
            (scrollDown != null && scrollDown.kind != KitModActionKind.none));
    if (hasScroll) {
      out = Listener(
        onPointerSignal: (event) {
          if (event is! PointerScrollEvent) return;
          final dy = event.scrollDelta.dy;
          if (dy < 0 && scrollUp != null && scrollUp.kind != KitModActionKind.none) {
            unawaited(runKitModAction(context, widget.spec, scrollUp, evalContext: ctx));
          } else if (dy > 0 && scrollDown != null && scrollDown.kind != KitModActionKind.none) {
            unawaited(runKitModAction(context, widget.spec, scrollDown, evalContext: ctx));
          }
        },
        child: out,
      );
    }
    if (!hasTap && !hasSec) return out;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: hasTap
          ? () => unawaited(
              runKitModAction(
                context,
                widget.spec,
                tapAction,
                evalContext: ctx,
                onOpenPopover: node.popoverContent != null
                    ? () => _togglePopover(node, ctx)
                    : null,
              ),
            )
          : null,
      onSecondaryTap: hasSec
          ? () => unawaited(
              runKitModAction(context, widget.spec, secAction, evalContext: ctx),
            )
          : null,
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
    final fg = _resolveColor(context, node.colorRole, node.customColorRgb);
    final bg = _resolveBg(context, node.bgRole, node.customBgRgb);
    final isBar = widget.host == KitModHost.bar || widget.compactPreview;

    Widget core;
    switch (node.kind) {
      case KitModNodeKind.row:
        core = Row(
          mainAxisSize: MainAxisSize.min,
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
          final useGlass =
              node.bgRole == 'glass' ||
              node.bgRole == 'none' ||
              node.bgRole == 'surface';
          if (useGlass) {
            core = GlassCard(
              radius: rad,
              tier: KitTier.card,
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
            painter: _KitModRingPainter(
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
            painter: _KitModSparklinePainter(series: series, color: fg),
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
                _buildNode(context, tpl, <String, Object?>{
                  ...ctx,
                  'item': items[i],
                }),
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
        core = _KitModTextInput(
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
            if (node.onChanged != null &&
                node.onChanged!.kind != KitModActionKind.none) {
              unawaited(
                runKitModAction(
                  context,
                  widget.spec,
                  node.onChanged,
                  evalContext: ctx,
                  newValue: next,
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

class _KitModRingPainter extends CustomPainter {
  const _KitModRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    if (radius <= 0) return;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
    if (progress > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * progress.clamp(0.0, 1.0),
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = strokeWidth,
      );
    }
  }

  @override
  bool shouldRepaint(_KitModRingPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth;
}

class _KitModSparklinePainter extends CustomPainter {
  const _KitModSparklinePainter({required this.series, required this.color});

  final List<double> series;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (series.length < 2 || size.width <= 0 || size.height <= 0) return;
    var minV = series.first;
    var maxV = series.first;
    for (final v in series) {
      if (v < minV) minV = v;
      if (v > maxV) maxV = v;
    }
    final span = (maxV - minV).abs() < 1e-6 ? 1.0 : (maxV - minV);
    final line = Path();
    final fill = Path();
    for (var i = 0; i < series.length; i++) {
      final x = size.width * i / (series.length - 1);
      final norm = (series[i] - minV) / span;
      final y = size.height - 2 - norm * math.max(1, size.height - 4);
      if (i == 0) {
        line.moveTo(x, y);
        fill.moveTo(x, size.height);
        fill.lineTo(x, y);
      } else {
        line.lineTo(x, y);
        fill.lineTo(x, y);
      }
    }
    fill.lineTo(size.width, size.height);
    fill.close();

    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            color.withValues(alpha: 0.28),
            color.withValues(alpha: 0.02),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_KitModSparklinePainter old) =>
      old.color != color || old.series != series;
}

bool _bridgeHooked = false;
final Set<String> _syncedPartIds = <String>{};
final Set<String> _syncedWidgetIds = <String>{};
final Set<String> _syncedTileIds = <String>{};

/// Synchronizes all declarative modules in [kitModules] into [kitParts],
/// [kitWidgetRegistry] + [kitWidgetBuilders], and [kitTileRegistry].
/// Safe to call repeatedly; registers a listener on [kitModules] once.
void syncKitDeclarativeModules() {
  if (!_bridgeHooked) {
    _bridgeHooked = true;
    kitModules.addListener(syncKitDeclarativeModules);
  }

  final nextParts = <KitPart>[];
  final nextPartIds = <String>{};
  final nextWidgetIds = <String>{};
  final nextTileIds = <String>{};

  for (final spec in kitModules.all) {
    final wantsBar = spec.hosts.contains(KitModHost.bar);
    final wantsDock = spec.hosts.contains(KitModHost.dock);
    if (wantsBar || wantsDock) {
      nextPartIds.add(spec.id);
      nextParts.add(
        KitPart(
          id: spec.id,
          single: false,
          hosts: <KitHostKind>{
            if (wantsBar) KitHostKind.bar,
            if (wantsDock) KitHostKind.dock,
          },
          densities: const <KitDensity>{KitDensity.bar, KitDensity.tile},
          label: spec.name,
          iconName: spec.icon,
          description: spec.description,
          category: KitPartCategory.custom,
          build: (context, part) {
            final latest = kitModules.byId(spec.id) ?? spec;
            final targetHost = part.host == KitHostKind.dock
                ? KitModHost.dock
                : KitModHost.bar;
            return KitModRenderer(
              spec: latest,
              host: targetHost,
              ink: part.ink,
            );
          },
        ),
      );
    }

    if (spec.hosts.contains(KitModHost.widget)) {
      nextWidgetIds.add(spec.id);
      kitWidgetRegistry.register(
        KitWidgetSpec(
          id: spec.id,
          title: spec.name,
          description: spec.description,
          iconName: spec.icon,
          category: KitWidgetCategory.custom,
          supportedSizes: KitWidgetSize.values,
          defaultSize: spec.widgetSize,
        ),
      );
      kitWidgetBuilders.register(spec.id, (context, widgetCtx) {
        final latest = kitModules.byId(spec.id) ?? spec;
        return KitModRenderer(spec: latest, host: KitModHost.widget);
      });
    }

    if (spec.hosts.contains(KitModHost.controlCenter)) {
      nextTileIds.add(spec.id);
      kitTileRegistry.register(
        KitTileSpec(
          id: spec.id,
          title: spec.name,
          description: spec.description,
          iconName: spec.icon,
          category: KitTileCategory.custom,
          supportedSizes: KitTileSize.values,
          defaultSize: spec.tileSize,
        ),
      );
      kitTileBuilders.register(spec.id, (context, tileCtx) {
        final latest = kitModules.byId(spec.id) ?? spec;
        return KitModRenderer(spec: latest, host: KitModHost.controlCenter);
      });
    }
  }

  for (final stale in _syncedPartIds.difference(nextPartIds)) {
    kitParts.unregister(stale);
  }
  if (nextParts.isNotEmpty) {
    kitParts.register(nextParts);
  }
  _syncedPartIds
    ..clear()
    ..addAll(nextPartIds);

  for (final stale in _syncedWidgetIds.difference(nextWidgetIds)) {
    kitWidgetBuilders.unregister(stale);
    kitWidgetRegistry.unregister(stale);
  }
  _syncedWidgetIds
    ..clear()
    ..addAll(nextWidgetIds);

  for (final stale in _syncedTileIds.difference(nextTileIds)) {
    kitTileBuilders.unregister(stale);
    kitTileRegistry.unregister(stale);
  }
  _syncedTileIds
    ..clear()
    ..addAll(nextTileIds);
}

/// Lightweight Material-free text input for declarative modules (`input` node).
class _KitModTextInput extends StatefulWidget {
  const _KitModTextInput({
    required this.value,
    required this.placeholder,
    required this.icon,
    required this.fg,
    required this.radius,
    required this.enabled,
    required this.onChanged,
  });

  final String value;
  final String placeholder;
  final String icon;
  final Color fg;
  final double radius;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  State<_KitModTextInput> createState() => _KitModTextInputState();
}

class _KitModTextInputState extends State<_KitModTextInput> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );
  late final FocusNode _focusNode = FocusNode();

  @override
  void didUpdateWidget(_KitModTextInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final textStyle = TextStyle(
      fontFamily: style.fontFamily,
      package: style.fontFamily == null ? null : style.fontPackage,
      fontSize: 12.5 * style.fontScale,
      color: widget.fg,
      decoration: TextDecoration.none,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colors.textPrimary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(
          color: _focusNode.hasFocus
              ? accent.withValues(alpha: 0.72)
              : theme.colors.textPrimary.withValues(alpha: 0.14),
          width: 0.9,
        ),
      ),
      child: Row(
        children: <Widget>[
          if (widget.icon.isNotEmpty) ...<Widget>[
            Icon(
              kitModIconForName(widget.icon),
              size: 13,
              color: theme.colors.textSecondary,
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Stack(
              alignment: Alignment.centerLeft,
              children: <Widget>[
                if (_controller.text.isEmpty)
                  IgnorePointer(
                    child: Text(
                      widget.placeholder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textStyle.copyWith(
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  ),
                EditableText(
                  controller: _controller,
                  focusNode: _focusNode,
                  style: textStyle,
                  cursorColor: accent,
                  backgroundCursorColor: accent.withValues(alpha: 0.25),
                  readOnly: !widget.enabled,
                  onChanged: (next) {
                    setState(() {});
                    widget.onChanged(next);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
