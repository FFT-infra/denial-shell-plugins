/// Live `tray.fold_bar` and standalone `island.host` atoms split from
/// `shell_bar_status_atoms.dart` to keep every file well under 800 LOC.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/kit_requests.dart';
import 'package:denial_services/tray_names.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_button.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_tokens.dart';
import '../island/island.dart';
import '../island/morphing_blob_container.dart';
import '../tray_fold_bar.dart';
import 'bar_chrome_shell.dart';
import 'shell_bar_status_atoms.dart' show ShellBusTopicView;

Color _hostAtomInk(BuildContext context) =>
    BarChromeInkScope.maybeInkOf(context) ??
    context.shellTheme.colors.textPrimary;

String _hostAtomSurfaceId(BuildContext context, [String fallback = 'primary']) =>
    ShellSurfaceHostScope.maybeOf(context)?.surface.id ??
    KitModPanelScope.of(context).surfaceId ??
    fallback;

/// Live `tray.fold_bar` atom bound to `shellSurfaceRuntime.trayState(sid)`,
/// rendering visible and folded tray items with toggle reveal.
class LiveTrayFoldBarAtom extends ConsumerStatefulWidget {
  const LiveTrayFoldBarAtom({
    required this.services,
    required this.options,
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<LiveTrayFoldBarAtom> createState() =>
      _LiveTrayFoldBarAtomState();
}

class _LiveTrayFoldBarAtomState extends ConsumerState<LiveTrayFoldBarAtom> {
  ShellTrayFoldState? _trayState;
  bool _expanded = false;
  int _lastToggleRev = 0;

  void _attach(String sid) {
    final next = shellSurfaceRuntime.trayState(sid);
    if (identical(next, _trayState)) return;
    _trayState?.removeListener(_onTrayChanged);
    _trayState = next;
    _lastToggleRev = next.toggleRev;
    _expanded = next.inlineExpanded;
    next.addListener(_onTrayChanged);
  }

  void _onTrayChanged() {
    final s = _trayState;
    if (s == null || !mounted) return;
    var changed = false;
    if (_lastToggleRev != s.toggleRev) {
      _lastToggleRev = s.toggleRev;
      _expanded = !_expanded;
      s.setInlineExpanded(_expanded);
      changed = true;
    } else if (_expanded != s.inlineExpanded) {
      _expanded = s.inlineExpanded;
      changed = true;
    }
    if (changed) setState(() {});
  }

  @override
  void dispose() {
    _trayState?.removeListener(_onTrayChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sid = _hostAtomSurfaceId(context, 'primary');
    _attach(sid);
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final ids = ref.watch(widget.services.trayItemIds);
    trayNames.resolve(ids);
    final part = partitionTrayIds(
      ids,
      settings: settings,
      resolveKey: (id) => trayNames.of(id).key,
      usageCounts: trayUsage.counts,
    );
    final horizontal =
        (widget.options['direction']?.toString().toLowerCase() ?? 'horizontal') !=
        'vertical';
    final scopeEdge =
        ShellSurfaceHostScope.maybeOf(context)?.surface.placement.edge;
    final hostEdge = switch (scopeEdge) {
      ShellSurfaceEdge.bottom => TrayHostEdge.bottom,
      ShellSurfaceEdge.left => TrayHostEdge.left,
      ShellSurfaceEdge.right => TrayHostEdge.right,
      ShellSurfaceEdge.top => TrayHostEdge.top,
      null => horizontal ? TrayHostEdge.top : TrayHostEdge.left,
    };
    final chevronRes = resolveTrayChevronGlyph(
      edge: hostEdge,
      chevronStyle: settings.trayChevronStyle ?? BarTrayChevronStyle.autoEdge,
      expanded: _expanded,
    );
    final chevronIcon = switch (chevronRes.effectiveGlyph) {
      TrayChevronGlyphKind.chevronUp => KitIcons.chevronUp,
      TrayChevronGlyphKind.chevronDown => KitIcons.chevronDown,
      TrayChevronGlyphKind.chevronLeft => KitIcons.chevronLeft,
      TrayChevronGlyphKind.chevronRight => KitIcons.chevronRight,
      TrayChevronGlyphKind.doubleChevronLeft => KitIcons.chevronLeft2,
      TrayChevronGlyphKind.doubleChevronRight => KitIcons.chevronRight2,
      TrayChevronGlyphKind.dots => KitIcons.ellipsis,
    };
    final ink = _hostAtomInk(context);
    final trayState = _trayState!;

    Widget buildIconCell(String id) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: buildTrayIcons(
        context,
        services: widget.services,
        settings: settings,
        ink: ink,
        itemIds: <String>[id],
        horizontal: horizontal,
        crossExtent: BarTokens.height,
      ),
    );

    return Flex(
      direction: horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (part.folded.isNotEmpty) ...<Widget>[
          if (_expanded)
            for (final id in part.folded) buildIconCell(id),
          BarButton(
            ink: ink,
            width: 24,
            padding: EdgeInsets.zero,
            open: _expanded,
            onTap: trayState.toggle,
            child: Icon(chevronIcon, size: 12, color: ink),
          ),
        ],
        for (final id in part.visible) buildIconCell(id),
      ],
    );
  }
}

/// Standalone `island.host` atom wired to the real [Island] widget when hosted
/// inside a compositor [ShellSurfaceHostScope], and to an interactive
/// [IslandEngine] + `ShellDataBus` (media, lyrics, spectrum, timer) surface in
/// standalone / preview contexts.
class StandaloneIslandHostAtom extends ConsumerStatefulWidget {
  const StandaloneIslandHostAtom({
    required this.services,
    required this.options,
    this.bus,
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;
  final ShellDataBus? bus;

  @override
  ConsumerState<StandaloneIslandHostAtom> createState() =>
      _StandaloneIslandHostAtomState();
}

class _StandaloneIslandHostAtomState
    extends ConsumerState<StandaloneIslandHostAtom> {
  final ValueNotifier<double> _reserved = ValueNotifier<double>(58);
  final ValueNotifier<int> _toggleSignal = ValueNotifier<int>(0);

  void _onRuntimeChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellSurfaceRuntime.addListener(_onRuntimeChanged);
  }

  @override
  void dispose() {
    shellSurfaceRuntime.removeListener(_onRuntimeChanged);
    _reserved.dispose();
    _toggleSignal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = ShellSurfaceHostScope.maybeOf(context);
    final sid = _hostAtomSurfaceId(context, 'island');
    final outName = scope?.output.name ?? '';
    final isNotch = scope?.surface.config['placement'] == 'edgeNotch';

    if (scope != null && widget.options['lightweight'] != true) {
      final settings =
          ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
      final height =
          (widget.options['height'] as num?)?.toDouble().clamp(24.0, 52.0) ??
          (isNotch ? 32.0 : 30.0);
      return Island(
        services: scope.services,
        monitorId: scope.output.monitorId,
        settings: settings.copyWith(islandEnabled: true),
        height: height,
        reserved: _reserved,
        notch: isNotch,
        toggleSignal: _toggleSignal,
        dateLabelFor: (_, now) => '${now.month}/${now.day}',
        onControlCenter: () => KitRequests.send(KitRequests.controlCentre),
        onNotifications: () => KitRequests.send(KitRequests.notificationCentre),
      );
    }

    final engine = shellSurfaceRuntime.islandEngine(sid, outputName: outName);
    return ShellBusTopicView(
      topics: const <String>['media', 'lyrics', 'media.spectrum', 'timer'],
      bus: widget.bus,
      builder: (ctx, snap) {
        final media = snap['media'] is Map
            ? snap['media'] as Map
            : const <Object?, Object?>{};
        final lyrics = snap['lyrics'] is Map
            ? snap['lyrics'] as Map
            : const <Object?, Object?>{};
        final timer = snap['timer'] is Map
            ? snap['timer'] as Map
            : const <Object?, Object?>{};
        final playing = media['playing'] == true;
        final title = (media['title']?.toString() ?? '').trim();
        final artist = (media['artist']?.toString() ?? '').trim();
        final lyricLine = (lyrics['line']?.toString() ?? '').trim();
        final rawBars = media['spectrum'] is List
            ? <double>[
                for (final v in (media['spectrum'] as List).take(12))
                  v is num ? v.toDouble().clamp(0.08, 1.0) : 0.15,
              ]
            : const <double>[];
        final timerActive = timer['running'] == true || timer['active'] == true;
        final timerLabel = (timer['formatted']?.toString() ?? '').trim();

        engine.setMedia(playing);
        final expanded = engine.expanded;
        final w = expanded ? 336.0 : (playing || timerActive ? 196.0 : 128.0);
        final h = expanded ? 104.0 : (isNotch ? 32.0 : 34.0);
        final accent = KitStyle.of(ctx).accent(ctx.shellTheme);

        return MorphingBlobContainer(
          targetWidth: w,
          targetHeight: h,
          targetRadius: expanded ? 22.0 : h / 2,
          notch: isNotch,
          debugLabel: 'denial_shell.island.$sid',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (engine.expanded) {
                engine.collapse(DateTime.now());
              } else {
                engine.expand();
              }
              shellSurfaceRuntime.setLocalState(
                outName,
                sid,
                'expanded',
                engine.expanded,
              );
              setState(() {});
            },
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: expanded ? 10 : 4,
              ),
              child: expanded
                  ? _buildExpanded(
                      playing: playing,
                      title: title,
                      artist: artist,
                      lyricLine: lyricLine,
                      bars: rawBars,
                      timerActive: timerActive,
                      timerLabel: timerLabel,
                      accent: accent,
                    )
                  : _buildCompact(
                      playing: playing,
                      title: title,
                      bars: rawBars,
                      timerActive: timerActive,
                      timerLabel: timerLabel,
                      accent: accent,
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCompact({
    required bool playing,
    required String title,
    required List<double> bars,
    required bool timerActive,
    required String timerLabel,
    required Color accent,
  }) => Row(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: MainAxisAlignment.center,
    children: <Widget>[
      Icon(
        playing
            ? KitIcons.playFill
            : (timerActive ? KitIcons.timer : KitIcons.sparkles),
        size: 13,
        color: playing ? accent : const Color(0xffffffff),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          playing && title.isNotEmpty
              ? title
              : (timerActive && timerLabel.isNotEmpty ? timerLabel : 'Denial'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BarType.caption.copyWith(
            fontSize: 12,
            color: const Color(0xffffffff),
          ),
        ),
      ),
      if (playing && bars.isNotEmpty) ...<Widget>[
        const SizedBox(width: 6),
        _MiniSpectrumStrip(bars: bars.take(5).toList(), color: accent, height: 12),
      ],
    ],
  );

  Widget _buildExpanded({
    required bool playing,
    required String title,
    required String artist,
    required String lyricLine,
    required List<double> bars,
    required bool timerActive,
    required String timerLabel,
    required Color accent,
  }) {
    void dispatchMedia(String id) =>
        unawaited(shellActions.dispatch(ShellActionEnvelope(id: id)));

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    title.isNotEmpty ? title : 'No Media Playing',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.title.copyWith(
                      fontSize: 13,
                      color: const Color(0xffffffff),
                    ),
                  ),
                  if (lyricLine.isNotEmpty || artist.isNotEmpty)
                    Text(
                      lyricLine.isNotEmpty ? lyricLine : artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.caption.copyWith(
                        fontSize: 11,
                        color: const Color(0xb3ffffff),
                      ),
                    ),
                ],
              ),
            ),
            if (bars.isNotEmpty)
              _MiniSpectrumStrip(
                bars: bars.take(8).toList(),
                color: accent,
                height: 18,
              ),
            if (timerActive && timerLabel.isNotEmpty) ...<Widget>[
              const SizedBox(width: 8),
              Text(
                timerLabel,
                style: BarType.caption.copyWith(fontSize: 11, color: accent),
              ),
            ],
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Pressable(
              onTap: () => dispatchMedia('media.prev'),
              child: const Padding(
                padding: EdgeInsets.all(6),
                child: Icon(
                  KitIcons.backwardFill,
                  size: 14,
                  color: Color(0xffffffff),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Pressable(
              onTap: () => dispatchMedia('media.play_pause'),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  playing ? KitIcons.pauseFill : KitIcons.playFill,
                  size: 16,
                  color: const Color(0xffffffff),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Pressable(
              onTap: () => dispatchMedia('media.next'),
              child: const Padding(
                padding: EdgeInsets.all(6),
                child: Icon(
                  KitIcons.forwardFill,
                  size: 14,
                  color: Color(0xffffffff),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MiniSpectrumStrip extends StatelessWidget {
  const _MiniSpectrumStrip({
    required this.bars,
    required this.color,
    required this.height,
  });

  final List<double> bars;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        for (var i = 0; i < bars.length; i++)
          Container(
            width: 2.2,
            height: math.max(2.5, height * bars[i].clamp(0.1, 1.0)),
            margin: EdgeInsets.only(left: i == 0 ? 0 : 1.5),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
      ],
    ),
  );
}
