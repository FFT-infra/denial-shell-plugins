/// Live `tray.fold_bar` and standalone `island.host` atoms split from
/// `shell_bar_status_atoms.dart` to keep every file well under 800 LOC.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show KitLayerSpace;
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
import '../island/island_skin.dart';
import '../island/morphing_blob_container.dart';
import '../tray_fold_bar.dart';
import 'bar_chrome_shell.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'bar_length_drag_handle.dart';
import 'shell_bar_status_atoms.dart' show ShellBusTopicView;

/// Localized label for a standalone Dynamic Island placement mode.
String islandPlacementModeLabel(String mode, {required bool chinese}) =>
    switch (mode) {
      'edgeNotch' => chinese ? '屏幕刘海' : 'Edge Notch',
      'topFloating' => chinese ? '顶部悬浮' : 'Top Floating',
      'bottomFloating' => chinese ? '底部悬浮' : 'Bottom Floating',
      'cornerHud' => chinese ? '角落悬浮' : 'Corner HUD',
      _ => mode,
    };

const List<String> _kDefaultIslandCardModules = <String>[
  'media',
  'timer',
  'privacy',
  'notifications',
  'charging',
  'home',
];

ShellSurfaceInstanceConfig _resolveStandaloneIslandSeed(
  String surfaceId, {
  String fallbackMode = 'edgeNotch',
  double fallbackHeight = 34.0,
}) {
  final existing = shellSurfaceInstances.byId(surfaceId);
  if (existing != null) return existing;
  final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
  final spec = manifest?.surfaceById(surfaceId);
  if (spec != null) {
    return ShellSurfaceInstanceConfig.fromManifestSurface(spec);
  }
  return ShellSurfaceInstanceConfig(
    surfaceId: surfaceId,
    kind: ShellSurfaceInstanceKind.island,
    name: surfaceId == 'island' ? 'Dynamic Island' : surfaceId,
    edge: fallbackMode == 'bottomFloating'
        ? ShellSurfaceEdge.bottom
        : ShellSurfaceEdge.top,
    thickness: fallbackHeight.clamp(24.0, 56.0).toDouble(),
    reserveWorkArea: false,
    islandMode: fallbackMode,
    cardModules: _kDefaultIslandCardModules,
  );
}

/// Inserts or updates the [ShellSurfaceInstanceConfig] for standalone Island
/// [surfaceId], seeding from active manifest specs on first edit.
void upsertStandaloneIslandInstance(
  String surfaceId,
  ShellSurfaceInstanceConfig Function(ShellSurfaceInstanceConfig cur) update, {
  String fallbackMode = 'edgeNotch',
  double fallbackHeight = 34.0,
}) {
  final seed = _resolveStandaloneIslandSeed(
    surfaceId,
    fallbackMode: fallbackMode,
    fallbackHeight: fallbackHeight,
  );
  shellSurfaceInstances.upsert(update(seed));
}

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
  final GlobalKey _editKey = GlobalKey();
  final ValueNotifier<double> _reserved = ValueNotifier<double>(58);
  final ValueNotifier<int> _toggleSignal = ValueNotifier<int>(0);
  Offset? _dragOffset;
  Offset? _dragStartNorm;
  String? _previewSnapMode;

  void _onRuntimeChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellSurfaceRuntime.addListener(_onRuntimeChanged);
    shellSurfaceInstances.addListener(_onRuntimeChanged);
    kitIslandMonitorOverrides.addListener(_onRuntimeChanged);
    kitMonitorSyncEnabled.addListener(_onRuntimeChanged);
    kitDesktopEditMode.addListener(_onRuntimeChanged);
  }

  @override
  void dispose() {
    shellSurfaceRuntime.removeListener(_onRuntimeChanged);
    shellSurfaceInstances.removeListener(_onRuntimeChanged);
    kitIslandMonitorOverrides.removeListener(_onRuntimeChanged);
    kitMonitorSyncEnabled.removeListener(_onRuntimeChanged);
    kitDesktopEditMode.removeListener(_onRuntimeChanged);
    _reserved.dispose();
    _toggleSignal.dispose();
    super.dispose();
  }

  static const List<String> _shortMonths = <String>[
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

  String _formatIslandDate(BuildContext ctx, DateTime now) => kitIsChinese(ctx)
      ? '${now.month}月${now.day}日'
      : '${_shortMonths[now.month - 1]} ${now.day}';

  BorderRadius? _resolveCorners(
    ShellSurfaceInstanceConfig? inst,
    KitIslandMonitorOverride monOv,
    bool applyMon,
    Map<String, Object?>? instMon,
  ) {
    final monTl =
        instMon?['radiusTopLeft'] is num
            ? (instMon!['radiusTopLeft']! as num).toDouble()
            : null;
    final monTr =
        instMon?['radiusTopRight'] is num
            ? (instMon!['radiusTopRight']! as num).toDouble()
            : null;
    final monBl =
        instMon?['radiusBottomLeft'] is num
            ? (instMon!['radiusBottomLeft']! as num).toDouble()
            : null;
    final monBr =
        instMon?['radiusBottomRight'] is num
            ? (instMon!['radiusBottomRight']! as num).toDouble()
            : null;
    final tl = monTl ?? (applyMon ? monOv.radiusTopLeft : null) ?? inst?.radiusTopLeft;
    final tr = monTr ?? (applyMon ? monOv.radiusTopRight : null) ?? inst?.radiusTopRight;
    final bl =
        monBl ?? (applyMon ? monOv.radiusBottomLeft : null) ?? inst?.radiusBottomLeft;
    final br =
        monBr ?? (applyMon ? monOv.radiusBottomRight : null) ?? inst?.radiusBottomRight;
    if (tl == null && tr == null && bl == null && br == null) return null;
    return BorderRadius.only(
      topLeft: Radius.circular(tl ?? 20.0),
      topRight: Radius.circular(tr ?? 20.0),
      bottomLeft: Radius.circular(bl ?? 20.0),
      bottomRight: Radius.circular(br ?? 20.0),
    );
  }

  Alignment _alignmentForMode(String mode, {double? xNorm, double? yNorm}) =>
      switch (mode) {
        'bottomFloating' => Alignment.bottomCenter,
        'cornerHud' => () {
          final pivot = resolveCornerHudPivot(xNorm, yNorm);
          return Alignment(pivot.pivotX * 2.0 - 1.0, pivot.pivotY * 2.0 - 1.0);
        }(),
        _ => Alignment.topCenter,
      };

  Offset _seedNormForMode(String mode, ShellSurfaceInstanceConfig? inst) {
    if (inst?.xNorm != null && inst?.yNorm != null) {
      return Offset(inst!.xNorm!, inst.yNorm!);
    }
    return switch (mode) {
      'bottomFloating' => const Offset(0.5, 0.96),
      'cornerHud' => const Offset(0.98, 0.03),
      'topFloating' => const Offset(0.5, 0.02),
      _ => const Offset(0.5, 0.0),
    };
  }

  Widget _wrapIslandEditChrome({
    required BuildContext context,
    required ShellSurfaceHostScope? scope,
    required String sid,
    required int monitorId,
    required String effectiveMode,
    required double effectiveHeight,
    required ShellSurfaceInstanceConfig? inst,
    required Widget child,
  }) {
    if (!kitDesktopEditMode.value) return child;
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    final modeLabel = islandPlacementModeLabel(
      _previewSnapMode ?? effectiveMode,
      chinese: zh,
    );
    final handleAlign = effectiveMode == 'cornerHud'
        ? ((inst?.xNorm ?? 0.98) < 0.5 ? 'start' : 'end')
        : 'center';

    void openPopover() {
      kitDesktopEditSelected.value = 'island';
    }

    ({double workW, double workH}) sceneExtent() {
      final scale = KitLayerSpace.maybeOf(context)?.scale ?? 1.0;
      final size = MediaQuery.sizeOf(context);
      final rawW = scope?.workArea.width ?? size.width;
      final rawH = scope?.workArea.height ?? size.height;
      return (
        workW: math.max(120.0, rawW / scale),
        workH: math.max(120.0, rawH / scale),
      );
    }

    final borderedIsland = Container(
      key: _editKey,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accent.withValues(alpha: _dragOffset != null ? 0.98 : 0.72),
          width: _dragOffset != null ? 1.8 : 1.3,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: accent.withValues(alpha: 0.24),
            blurRadius: 10,
          ),
        ],
      ),
      child: IgnorePointer(child: child),
    );

    final draggableCore = MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: openPopover,
        onSecondaryTapUp: (_) => openPopover(),
        onPanStart: (d) {
          _dragStartNorm = _seedNormForMode(effectiveMode, inst);
          setState(() {
            _dragOffset = Offset.zero;
            _previewSnapMode = effectiveMode;
          });
          shellCrossSurfaceDragBus.beginDrag(
            ShellDragPayload(
              kind: ShellDragPayloadKind.islandHost,
              id: sid,
              sourceSurfaceId: sid,
              label: zh ? '灵动岛' : 'Dynamic Island',
              extra: <String, Object?>{'snapHint': modeLabel},
            ),
            ShellDragPoint(d.globalPosition.dx, d.globalPosition.dy),
          );
        },
        onPanUpdate: (d) {
          final ext = sceneExtent();
          final start = _dragStartNorm ?? _seedNormForMode(effectiveMode, inst);
          final nextOff = (_dragOffset ?? Offset.zero) + d.delta;
          final nx = (start.dx + nextOff.dx / ext.workW).clamp(0.0, 1.0);
          final ny = (start.dy + nextOff.dy / ext.workH).clamp(0.0, 1.0);
          final snapped = snapIslandPlacementFromNorm(nx, ny);
          setState(() {
            _dragOffset = nextOff;
            _previewSnapMode = snapped.mode;
          });
          shellCrossSurfaceDragBus.beginDrag(
            ShellDragPayload(
              kind: ShellDragPayloadKind.islandHost,
              id: sid,
              sourceSurfaceId: sid,
              label: zh ? '灵动岛' : 'Dynamic Island',
              extra: <String, Object?>{
                'snapHint': islandPlacementModeLabel(snapped.mode, chinese: zh),
              },
            ),
            ShellDragPoint(d.globalPosition.dx, d.globalPosition.dy),
          );
        },
        onPanEnd: (_) {
          final ext = sceneExtent();
          final start = _dragStartNorm ?? _seedNormForMode(effectiveMode, inst);
          final off = _dragOffset ?? Offset.zero;
          final nx = (start.dx + off.dx / ext.workW).clamp(0.0, 1.0);
          final ny = (start.dy + off.dy / ext.workH).clamp(0.0, 1.0);
          final snapped = snapIslandPlacementFromNorm(nx, ny);
          setState(() {
            _dragOffset = null;
            _dragStartNorm = null;
            _previewSnapMode = null;
          });
          shellCrossSurfaceDragBus.cancelDrag();
          upsertStandaloneIslandInstance(
            sid,
            (cur) => cur.copyWith(
              islandMode: () => snapped.mode,
              edge: snapped.mode == 'bottomFloating'
                  ? ShellSurfaceEdge.bottom
                  : ShellSurfaceEdge.top,
              xNorm: () => snapped.xNorm,
              yNorm: () => snapped.yNorm,
            ),
            fallbackMode: effectiveMode,
            fallbackHeight: effectiveHeight,
          );
        },
        onPanCancel: () {
          setState(() {
            _dragOffset = null;
            _dragStartNorm = null;
            _previewSnapMode = null;
          });
          shellCrossSurfaceDragBus.cancelDrag();
        },
        child: borderedIsland,
      ),
    );

    final badge = IgnorePointer(
      child: Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: theme.colors.panelBackground.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: accent.withValues(alpha: 0.65), width: 0.8),
        ),
        child: Text(
          modeLabel,
          style: KitTypography.caption.copyWith(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: theme.colors.textPrimary,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );

    return Transform.translate(
      offset: _dragOffset ?? Offset.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              BarLengthDragHandle(
                surfaceId: sid,
                isLeading: true,
                horizontal: true,
                maxMainExtent: 260,
                currentLengthPercent: inst?.lengthPercent ?? 40.0,
                align: handleAlign,
                onLengthChanged: (pct) => upsertStandaloneIslandInstance(
                  sid,
                  (c) => c.copyWith(lengthPercent: () => pct),
                  fallbackMode: effectiveMode,
                  fallbackHeight: effectiveHeight,
                ),
              ),
              const SizedBox(width: 4),
              draggableCore,
              const SizedBox(width: 4),
              BarLengthDragHandle(
                surfaceId: sid,
                isLeading: false,
                horizontal: true,
                maxMainExtent: 260,
                currentLengthPercent: inst?.lengthPercent ?? 40.0,
                align: handleAlign,
                onLengthChanged: (pct) => upsertStandaloneIslandInstance(
                  sid,
                  (c) => c.copyWith(lengthPercent: () => pct),
                  fallbackMode: effectiveMode,
                  fallbackHeight: effectiveHeight,
                ),
              ),
            ],
          ),
          badge,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = ShellSurfaceHostScope.maybeOf(context);
    final sid = _hostAtomSurfaceId(context, 'island');
    final outName = scope?.output.name ?? '';
    final isPrimaryIsland =
        scope?.surface.slot == 'primaryIsland' || sid == 'island';
    final inst = shellSurfaceInstances.byId(sid);
    final instMon = outName.isNotEmpty ? inst?.monitorOverrides[outName] : null;
    final hasInstMon = instMon != null && instMon.isNotEmpty;
    final monOv = isPrimaryIsland
        ? kitIslandMonitorOverrides.of(outName)
        : KitIslandMonitorOverride.empty;
    final applyMon =
        isPrimaryIsland && (!kitMonitorSyncEnabled.value || monOv.hasOverrides);

    if ((scope != null && !scope.surface.enabled) ||
        (inst != null && !inst.enabled) ||
        (hasInstMon && instMon['hidden'] == true) ||
        (applyMon && monOv.hidden)) {
      return const SizedBox.shrink();
    }

    final instMonPlacement =
        instMon?['placement']?.toString() ?? instMon?['islandMode']?.toString();
    final instMonHeight =
        (instMon?['height'] as num?)?.toDouble() ??
        (instMon?['thickness'] as num?)?.toDouble();
    final instMonOpacity =
        (instMon?['backgroundOpacity'] as num?)?.toDouble();
    final instMonLength = (instMon?['lengthPercent'] as num?)?.toDouble();
    final instMonModules = instMon?['cardModules'] is List
        ? List<String>.unmodifiable(<String>[
            for (final e in (instMon!['cardModules']! as List))
              if (e != null && e.toString().trim().isNotEmpty)
                e.toString().trim(),
          ])
        : null;

    final effectiveMode =
        instMonPlacement ??
        (applyMon ? monOv.placement : null) ??
        inst?.islandMode ??
        scope?.surface.config['islandMode']?.toString() ??
        scope?.surface.config['placement']?.toString() ??
        'edgeNotch';
    final isNotch = effectiveMode == 'edgeNotch';
    final effectiveHeight =
        (instMonHeight ??
                (applyMon ? monOv.height : null) ??
                inst?.thickness ??
                (widget.options['height'] as num?)?.toDouble() ??
                (isNotch ? 32.0 : 30.0))
            .clamp(24.0, 56.0)
            .toDouble();
    final effectiveOpacity =
        instMonOpacity ??
        (applyMon ? monOv.backgroundOpacity : null) ??
        inst?.backgroundOpacity;
    final customCorners = _resolveCorners(inst, monOv, applyMon, instMon);
    final cardModules =
        instMonModules ??
        (applyMon ? monOv.cardModules : null) ??
        inst?.cardModules;
    final showLyrics =
        (instMon?['showLyrics'] is bool ? instMon!['showLyrics']! as bool : null) ??
        inst?.showLyrics;
    final showSpectrum =
        (instMon?['showSpectrum'] is bool
            ? instMon!['showSpectrum']! as bool
            : null) ??
        inst?.showSpectrum ??
        true;
    final effectiveLengthPct = instMonLength ?? inst?.lengthPercent;
    final mappedWidthPct = effectiveLengthPct == null
        ? null
        : (((effectiveLengthPct.clamp(20.0, 100.0) - 20.0) / 80.0) * 160.0 +
                  60.0)
              .round()
              .clamp(60, 220);
    final align = _alignmentForMode(
      effectiveMode,
      xNorm: inst?.xNorm,
      yNorm: inst?.yNorm,
    );
    final monitorId = scope?.output.monitorId ?? 0;

    if (scope != null && widget.options['lightweight'] != true) {
      final hasExplicitStandalone =
          inst != null ||
          (applyMon && monOv.hasOverrides) ||
          scope.surface.slot != 'primaryIsland';
      final watchedSettings = hasExplicitStandalone
          ? (ref.read(barSettingsProvider).value ?? BarSettings.defaults)
          : (ref.watch(barSettingsProvider).value ?? BarSettings.defaults);
      final effectiveSettings = watchedSettings.copyWith(
        islandEnabled: true,
        islandNotch: isNotch,
        islandWidth: mappedWidthPct ?? watchedSettings.islandWidth,
        islandLyricsEnabled: showLyrics ?? watchedSettings.islandLyricsEnabled,
        activityMedia: cardModules != null
            ? cardModules.contains('media')
            : watchedSettings.activityMedia,
        activityTimer: cardModules != null
            ? cardModules.contains('timer')
            : watchedSettings.activityTimer,
        activityNotifications: cardModules != null
            ? cardModules.contains('notifications')
            : watchedSettings.activityNotifications,
        activityCharging: cardModules != null
            ? cardModules.contains('charging')
            : watchedSettings.activityCharging,
        islandHome: cardModules != null
            ? (cardModules.contains('home') || cardModules.contains('weather'))
            : watchedSettings.islandHome,
      );
      final Widget islandWidget = Island(
        services: scope.services,
        monitorId: scope.output.monitorId,
        settings: effectiveSettings,
        height: effectiveHeight,
        reserved: _reserved,
        notch: isNotch,
        backgroundOpacity: effectiveOpacity,
        customBorderRadius: customCorners,
        showSpectrum: showSpectrum,
        toggleSignal: _toggleSignal,
        dateLabelFor: _formatIslandDate,
        onControlCenter: () => KitRequests.send(
          KitRequests.controlCentre,
          monitorId: scope.output.monitorId,
        ),
        onNotifications: () => KitRequests.send(
          KitRequests.notificationCentre,
          monitorId: scope.output.monitorId,
        ),
      );
      return Align(
        alignment: align,
        child: _wrapIslandEditChrome(
          context: context,
          scope: scope,
          sid: sid,
          monitorId: monitorId,
          effectiveMode: effectiveMode,
          effectiveHeight: effectiveHeight,
          inst: inst,
          child: islandWidget,
        ),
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
        final allowMedia = cardModules == null || cardModules.contains('media');
        final allowTimer = cardModules == null || cardModules.contains('timer');
        final playing = allowMedia && media['playing'] == true;
        final title = allowMedia ? (media['title']?.toString() ?? '').trim() : '';
        final artist =
            allowMedia ? (media['artist']?.toString() ?? '').trim() : '';
        final lyricLine = (showLyrics ?? true)
            ? (lyrics['line']?.toString() ?? '').trim()
            : '';
        final rawBars = showSpectrum && media['spectrum'] is List
            ? <double>[
                for (final v in (media['spectrum'] as List).take(12))
                  v is num ? v.toDouble().clamp(0.08, 1.0) : 0.15,
              ]
            : const <double>[];
        final timerActive = allowTimer &&
            (timer['running'] == true || timer['active'] == true);
        final timerLabel =
            allowTimer ? (timer['formatted']?.toString() ?? '').trim() : '';

        engine.setMedia(playing);
        final expanded = engine.expanded;
        final baseRestW = playing || timerActive ? 196.0 : 128.0;
        final w = expanded ? 336.0 : baseRestW * ((mappedWidthPct ?? 100) / 100.0);
        final h = expanded
            ? 104.0
            : math.max(effectiveHeight, isNotch ? 32.0 : 34.0);
        final baseSkin = IslandSkin.of(ctx, notch: isNotch);
        final skin = effectiveOpacity == null
            ? baseSkin
            : IslandSkin(
                style: baseSkin.style,
                fill: baseSkin.fill.withValues(
                  alpha: effectiveOpacity.clamp(0.0, 1.0).toDouble(),
                ),
                ink: baseSkin.ink,
                dim: baseSkin.dim,
                faint: baseSkin.faint,
                plate: baseSkin.plate,
                edge: baseSkin.edge,
                edgeWidth: baseSkin.edgeWidth,
                shadow: baseSkin.shadow,
                accent: baseSkin.accent,
                onAccent: baseSkin.onAccent,
                controlLine: baseSkin.controlLine,
                pours: baseSkin.pours,
              );
        final accent = skin.accent;

        final Widget blob = MorphingBlobContainer(
          targetWidth: w,
          targetHeight: h,
          targetRadius: expanded ? 22.0 : h / 2,
          notch: isNotch,
          skin: skin,
          alignment: align,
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
        final clippedBlob = customCorners == null
            ? blob
            : ClipRRect(borderRadius: customCorners, child: blob);
        return Align(
          alignment: align,
          child: _wrapIslandEditChrome(
            context: context,
            scope: scope,
            sid: sid,
            monitorId: monitorId,
            effectiveMode: effectiveMode,
            effectiveHeight: effectiveHeight,
            inst: inst,
            child: clippedBlob,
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
