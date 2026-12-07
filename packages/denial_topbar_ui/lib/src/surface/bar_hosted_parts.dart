import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart' show BarGlyph, BarIcons;
import 'package:denial_design/kit_layer.dart' show kitOpenPanel;
import 'package:denial_design/kit_panel_place.dart' show KitEdge;
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_part.dart';
import 'package:denial_services/caffeine.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_menu.dart' show BarClock;
import '../bar_button.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_status.dart'
    show
        BarCaffeinePill,
        BarClipboardPill,
        BarMediaPill,
        BarPrivacyPill,
        BarVitalsPill,
        HyprSplitBadge;
import '../bar_status_menus.dart';
import '../bar_tokens.dart';
import '../panels/popovers.dart';
import '../system_menu.dart' show BarSystemMenu;
import '../system_menu_icon.dart';
import '../workspaces.dart';
import 'bar_popover_launcher.dart';
import 'bar_runtime_bridge.dart';

/// Watches [services.clock] in isolation so minute/second ticks only rebuild
/// the clock widget instead of the entire bar.
class BarClockPart extends ConsumerStatefulWidget {
  const BarClockPart({
    required this.clockKey,
    required this.services,
    required this.settings,
    required this.options,
    required this.ink,
    required this.vertical,
    required this.crossExtent,
    required this.open,
    required this.onTap,
    required this.resolveParts,
    this.onSecondaryTapAt,
    this.secondaryOpen = false,
    this.tile = false,
    this.tileHeight = 44,
    super.key,
  });

  final GlobalKey clockKey;
  final ShellServices services;
  final BarSettings settings;
  final Map<String, Object?> options;
  final Color ink;
  final bool vertical;
  final double crossExtent;
  final bool open;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onSecondaryTapAt;
  final bool secondaryOpen;
  final bool tile;
  final double tileHeight;
  final ({String time, String date, bool showDate, bool needsSeconds}) Function(
    BuildContext context,
    DateTime now,
  )
  resolveParts;

  @override
  ConsumerState<BarClockPart> createState() => _BarClockPartState();
}

class _BarClockPartState extends ConsumerState<BarClockPart> {
  Timer? _secondTick;

  @override
  void dispose() {
    _secondTick?.cancel();
    super.dispose();
  }

  void _syncSecondTicker(bool needsSeconds) {
    if (needsSeconds && _secondTick == null) {
      _secondTick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!needsSeconds && _secondTick != null) {
      _secondTick?.cancel();
      _secondTick = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final serviceNow = ref.watch(widget.services.clock).value;
    final probe = widget.resolveParts(context, serviceNow ?? DateTime.now());
    _syncSecondTicker(probe.needsSeconds);
    final now = probe.needsSeconds
        ? DateTime.now()
        : (serviceNow ?? DateTime.now());
    final resolved = probe.needsSeconds
        ? widget.resolveParts(context, now)
        : probe;
    void handlePrimaryTap() =>
        handleBarClockPrimaryTap(ref, onOpenNotifications: widget.onTap);

    if (widget.tile) {
      return TileClock(
        key: widget.clockKey,
        time: resolved.time,
        date: resolved.showDate ? resolved.date : '',
        ink: widget.ink,
        height: widget.tileHeight,
        open: widget.open,
        secondaryOpen: widget.secondaryOpen,
        onTap: handlePrimaryTap,
        onSecondaryTapAt: widget.onSecondaryTapAt,
      );
    }
    if (widget.settings.partPill == BarPartPill.split && !widget.vertical) {
      final dark = context.shellTheme.brightness == Brightness.dark;
      final cPink = dark ? const Color(0xfff5c2e7) : const Color(0xffea76cb);
      final label = resolved.showDate && resolved.date.isNotEmpty
          ? '${resolved.date}  ${resolved.time}'
          : resolved.time;
      return HyprSplitBadge(
        key: widget.clockKey,
        tint: cPink,
        label: label,
        tooltip: label,
        open: widget.open,
        onTap: handlePrimaryTap,
        onSecondaryTapAt: widget.onSecondaryTapAt,
        maxLabelWidth: 168,
        icon: BarGlyph(
          BarIcons.calendar,
          size: 13,
          color: dark ? const Color(0xff1e1e2e) : const Color(0xffffffff),
        ),
      );
    }
    return BarClock(
      key: widget.clockKey,
      time: resolved.time,
      date: resolved.date,
      showDate: resolved.showDate,
      vertical: widget.vertical,
      crossExtent: widget.crossExtent,
      ink: widget.ink,
      open: widget.open,
      secondaryOpen: widget.secondaryOpen,
      onTap: handlePrimaryTap,
      onSecondaryTapAt: widget.onSecondaryTapAt,
    );
  }
}

/// The clock in a cell as tall as a dock's icons: time over date.
class TileClock extends StatelessWidget {
  const TileClock({
    required this.time,
    required this.date,
    required this.ink,
    required this.height,
    required this.open,
    required this.onTap,
    this.onSecondaryTapAt,
    this.secondaryOpen = false,
    super.key,
  });

  final String time;
  final String date;
  final Color ink;
  final double height;
  final bool open;
  final bool secondaryOpen;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onSecondaryTapAt;

  @override
  Widget build(BuildContext context) {
    final style = BarType.clock.copyWith(color: ink, height: 1.15);
    return BarButton(
      onTap: onTap,
      onSecondaryTapAt: onSecondaryTapAt,
      open: open,
      secondaryOpen: secondaryOpen,
      ink: ink,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: BarTokens.clockPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Text(time, maxLines: 1, style: style),
          if (date.isNotEmpty)
            Text(
              date,
              maxLines: 1,
              style: style.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w400,
                color: ink.withValues(alpha: 0.72),
              ),
            ),
        ],
      ),
    );
  }
}

/// Draws bar part [id] outside a bar (e.g. inside the Dock), or shrinks when
/// the host did not provide system services/environment.
Widget hostedBarPart(String id, KitPartContext part) {
  final services = part.services;
  final environment = part.environment;
  if (services == null || environment == null) return const SizedBox.shrink();
  return HostedBarPart(
    key: ValueKey<String>('denial_topbar.hosted.$id'),
    id: id,
    part: part,
    services: services,
    environment: environment,
  );
}

/// Hosts an individual bar part inside an external container (e.g. Dock).
class HostedBarPart extends ConsumerStatefulWidget {
  const HostedBarPart({
    required this.id,
    required this.part,
    required this.services,
    required this.environment,
    super.key,
  });

  final String id;
  final KitPartContext part;
  final ShellServices services;
  final ShellSurfaceEnvironment environment;

  @override
  ConsumerState<HostedBarPart> createState() => _HostedBarPartState();
}

class _HostedBarPartState extends ConsumerState<HostedBarPart>
    with BarPopoverLauncher<HostedBarPart> {
  @override
  ShellServices get barServices => widget.services;
  @override
  ShellSurfaceEnvironment get barEnvironment => widget.environment;
  @override
  int get barMonitorId => widget.environment.output.monitorId;

  @override
  PanelEdge get barSide => switch (widget.part.edge) {
    KitEdge.bottom => PanelEdge.bottom,
    KitEdge.left => PanelEdge.left,
    KitEdge.right => PanelEdge.right,
    KitEdge.top => PanelEdge.top,
  };

  @override
  double get barBodyHeight => widget.part.hostExtent ?? widget.part.crossExtent;

  VoidCallback? _latestOpenTray;
  String _latestTrayFoldKey = BarTrayFold.inline.key;
  BarHostedTrayHooks? _hostedTrayHooks;

  void _panelChanged() {
    if (mounted) setState(() {});
  }

  bool get _hostsTray =>
      widget.id == BarPart.status || widget.id == BarPart.statusItem('tray');

  @override
  void initState() {
    super.initState();
    kitOpenPanel.addListener(_panelChanged);
    if (_hostsTray) {
      final hooks = BarHostedTrayHooks(
        onOpenTray: () => _latestOpenTray,
        effectiveTrayFoldName: () => _latestTrayFoldKey,
        isTrayPanelOpen: () => barOpenPanelId == 'tray',
      );
      _hostedTrayHooks = hooks;
      BarRuntimeBridge.registerHostedTray(barMonitorId, hooks);
    }
  }

  @override
  void dispose() {
    final hooks = _hostedTrayHooks;
    if (hooks != null) {
      BarRuntimeBridge.unregisterHostedTray(barMonitorId, hooks);
      _hostedTrayHooks = null;
    }
    kitOpenPanel.removeListener(_panelChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final part = widget.part;
    final id = widget.id;
    final ink = part.ink;
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final cross = math.min(barBodyHeight, part.crossExtent);
    final monitorId = widget.environment.output.monitorId;
    final tile = (part.options['tile'] as bool?) ?? true;

    if (id == BarPart.system) {
      return BarSystemMenu(
        key: barSystemKey,
        glyph: SystemMenuGlyph(
          iconId: settings.systemMenuIcon,
          ink: ink,
          colorful: settings.systemMenuIconColorful,
          customImagePath: settings.systemMenuIconPath,
        ),
        open: barOpenPanelId == 'system',
        ink: ink,
        onToggle: openSystemMenu,
        onOpenLauncher: barServices.toggleLauncher,
      );
    }
    if (id == BarPart.workspaces) {
      return BarWorkspaces(
        services: barServices,
        monitorId: monitorId,
        ink: ink,
        settings: workspaceSettingsFor(settings, part.options),
        vertical: !barHorizontal,
        side: barSide,
        barHeight: barBodyHeight,
      );
    }
    if (id == BarPart.clock) {
      return BarClockPart(
        clockKey: barClockKey,
        services: barServices,
        settings: settings,
        options: part.options,
        ink: ink,
        vertical: !barHorizontal,
        crossExtent: cross,
        tile: tile && barHorizontal && part.crossExtent >= 34,
        tileHeight: math.min(part.crossExtent, 44),
        open: barOpenPanelId == 'clock',
        secondaryOpen: barOpenPanelId == 'status-item-menu:clock',
        onTap: () => openClockPanel(settings),
        onSecondaryTapAt: (pos) => showClockContextMenu(
          ref: ref,
          at: pos,
          vertical: !barHorizontal,
          onOpenClockSettings: () => openBarSettings(pageId: 'bar.clock'),
          onOpenBarSettings: openBarSettings,
        ),
        resolveParts: (ctx, now) => clockPartsFor(
          ctx,
          settings: settings,
          now: now,
          options: part.options,
        ),
      );
    }
    if (id == BarPart.privacy) {
      return BarPrivacyPill(
        ink: ink,
        alwaysShow: part.options['alwaysShowDot'] == true,
        horizontal: barHorizontal,
        crossExtent: cross,
      );
    }
    if (id == BarPart.caffeine) {
      return BarCaffeinePill(
        key: barCaffeineKey,
        ink: ink,
        open: barOpenPanelId == 'caffeine',
        horizontal: barHorizontal,
        crossExtent: cross,
        showCountdown: part.options['showCountdown'] is bool
            ? part.options['showCountdown'] as bool
            : true,
        onTap: () => showCaffeinePopover(
          ref: ref,
          anchor: barCaffeineKey,
          side: barSide,
          barHeight: barBodyHeight,
        ),
        onToggle: () => unawaited(ref.read(caffeineProvider.notifier).toggle()),
      );
    }
    if (id == BarPart.vitals) {
      return BarVitalsPill(
        key: barVitalsKey,
        services: barServices,
        settings: settings,
        ink: ink,
        open: barOpenPanelId == 'vitals',
        horizontal: barHorizontal,
        crossExtent: cross,
        metrics: part.options['metrics'] is List
            ? (part.options['metrics'] as List).whereType<String>().toList()
            : null,
        showIcons: part.options['showIcons'] is bool
            ? part.options['showIcons'] as bool
            : null,
        onTap: () => showSystemVitalsPopover(
          ref: ref,
          anchor: barVitalsKey,
          services: barServices,
          side: barSide,
          barHeight: barBodyHeight,
          onOpenSettings: () => openBarSettings(pageId: 'bar.items'),
        ),
      );
    }
    if (id == BarPart.media) {
      return BarMediaPill(
        services: barServices,
        ink: ink,
        horizontal: barHorizontal,
        crossExtent: cross,
        maxWidth: (part.options['maxWidth'] as num?)?.toDouble() ?? 170,
        showArtist: part.options['showArtist'] is bool
            ? part.options['showArtist'] as bool
            : false,
        scrollSeek: part.options['scrollSeek'] is bool
            ? part.options['scrollSeek'] as bool
            : true,
      );
    }
    if (id == BarPart.clipboard) {
      return BarClipboardPill(
        key: barClipboardKey,
        ink: ink,
        open: barOpenPanelId == 'clipboard',
        horizontal: barHorizontal,
        crossExtent: cross,
        showCount: part.options['showCount'] is bool
            ? part.options['showCount'] as bool
            : true,
        onTap: () => showClipboardPopover(
          ref: ref,
          anchor: barClipboardKey,
          side: barSide,
          barHeight: barBodyHeight,
          maxItems: settings.clipboardLimit,
        ),
      );
    }
    final statusSpacing =
        id == BarPart.status && part.options['compact'] == true
        ? 2.0
        : (id == BarPart.status
              ? ((part.options['spacing'] as num?)
                        ?.toDouble()
                        .clamp(0.0, 16.0) ??
                    settings.partGap)
              : settings.partGap);
    final statusSettings =
        (id == BarPart.status || id == BarPart.statusItem('tray'))
        ? statusSettingsFor(settings, part.options)
        : settings;
    final status = buildStatusCluster(
      settings: statusSettings,
      ink: ink,
      crossExtent: cross,
      spacing: statusSpacing,
    );
    if (_hostsTray) {
      _latestOpenTray = status.onTray;
      _latestTrayFoldKey = statusSettings.trayFoldInForce.key;
    }
    if (id == BarPart.status) {
      return status.view(
        ink: ink,
        omit: <String>{
          for (final item in barStatusItems)
            if (part.siblings.contains(BarPart.statusItem(item))) item,
        },
      );
    }
    for (final item in barStatusItems) {
      if (id == BarPart.statusItem(item)) {
        return status.view(ink: ink, only: item);
      }
    }
    return const SizedBox.shrink();
  }
}
