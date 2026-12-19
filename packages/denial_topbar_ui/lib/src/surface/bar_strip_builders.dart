import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_panel_place.dart' show KitEdge;
import 'package:denial_design/kit_springs.dart' show Sprung;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show BarCapsuleGroupSpec, groupBarZoneRuns, isBarPartGroupable;
import 'package:denial_module_engine/kit_part.dart';
import 'package:denial_services/caffeine.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/kit_context_menu_actions.dart'
    show kitContextMenuActions, parseKitContextMenuCommand;
import 'package:denial_services/kit_requests.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../active_window.dart' show BarAutoHideRect, BarAutoHideWindow;
import '../bar_audio_spectrum.dart';
import '../bar_hud.dart';
import '../bar_menu.dart';
import 'display_brightness_helper.dart';
import '../bar_parts.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_status.dart';
import '../island/island_motion.dart' show IslandFeel;
import '../l10n.dart';
import '../panels/popovers.dart';
import '../system_menu.dart';
import '../system_menu_icon.dart';
import '../workspaces.dart';
import 'bar_app_shortcut_part.dart';
import 'bar_capsule_group_widget.dart';
import 'bar_indicators_pill.dart';
import 'bar_live_edit_slot.dart';
import 'bar_part_widgets.dart';
import 'bar_row_overflow.dart';

Map<String, Object?> effectiveBarPartDefaults(
  String id,
  BarSettings settings,
  Map<String, Object?> registeredDefaults,
) => switch (id) {
  BarPart.app => <String, Object?>{
    ...registeredDefaults,
    'showIcon': settings.barShowAppIcon,
  },
  BarPart.clock => <String, Object?>{
    ...registeredDefaults,
    'format24h': settings.clockFormat24h,
    'showSeconds': settings.clockShowSeconds,
    'showWeekday': settings.clockShowWeekday,
    'showDate': settings.clockShowDate,
    'customFormat': settings.clockCustomFormat ?? '',
  },
  BarPart.windowTitle => <String, Object?>{
    ...registeredDefaults,
    'maxWidth': settings.windowTitleMaxWidth.round(),
    'showIcon': settings.windowTitleShowIcon,
  },
  BarPart.vitals => <String, Object?>{
    ...registeredDefaults,
    'metrics': settings.vitalsMetrics,
    'showIcons': settings.vitalsShowIcons,
  },
  BarPart.workspaces => <String, Object?>{
    ...registeredDefaults,
    'showEmpty': settings.workspaceShowEmpty,
    'showWindowDots': settings.workspaceShowWindowDots,
    'scrollSwitch': settings.workspaceScroll,
  },
  BarPart.status => <String, Object?>{
    ...registeredDefaults,
    'trayFold': settings.trayFoldInForce.key,
    'showDivider': settings.trayShowDivider,
    'highlightHidden': settings.trayHighlightHidden,
  },
  'status.tray' => <String, Object?>{
    ...registeredDefaults,
    'colour': settings.trayColour,
    'collapse': settings.collapseItems,
    'trayFold': settings.trayFoldInForce.key,
    'showDivider': settings.trayShowDivider,
    'highlightHidden': settings.trayHighlightHidden,
  },
  BarPart.island => <String, Object?>{
    ...registeredDefaults,
    'hoverPeek': settings.islandHoverPeek,
    'hoverFade': settings.islandHoverFade,
    'split': settings.islandSplit,
    'widthPercent': settings.islandWidth,
  },
  _ => registeredDefaults,
};

BarTrayFold effectiveTrayFoldFor(BarSettings settings) {
  final trayOpts = settings.partOptionsFor(BarPart.statusItem('tray'));
  final statusOpts = settings.partOptionsFor(BarPart.status);
  final raw = trayOpts['trayFold'] ?? statusOpts['trayFold'];
  return raw is String
      ? BarTrayFold.parse(raw, fallback: settings.trayFoldInForce)
      : settings.trayFoldInForce;
}

BarAutoHideRect toBarAutoHideRect(Rect r) => BarAutoHideRect(
  left: r.left,
  top: r.top,
  right: r.right,
  bottom: r.bottom,
);

BarAutoHideWindow toBarAutoHideWindow(DenialWindow w) => BarAutoHideWindow(
  id: w.objectId,
  isUserApp: w.isUserApp,
  minimized: w.minimized,
  maximized: w.maximized,
  fullscreen: w.fullscreen,
  monitorId: w.monitorId,
  workspaceId: w.workspaceId,
  geometry: w.geometry == null ? null : toBarAutoHideRect(w.geometry!),
);

KitEdge barKitEdgeFromPanelEdge(PanelEdge edge) => switch (edge) {
  PanelEdge.bottom => KitEdge.bottom,
  PanelEdge.left => KitEdge.left,
  PanelEdge.right => KitEdge.right,
  _ => KitEdge.top,
};

void showBarStripHud(
  WidgetRef ref, {
  required String kind,
  required int pct,
  required bool forceHover,
  required PanelEdge side,
  required double bodyHeight,
  required Rect? volumeRect,
  required Rect? controlCenterRect,
}) {
  final lvl = (pct / 100.0).clamp(0.0, 1.0);
  if (kind == 'close') {
    BarHudHost.dismiss(ref);
  } else if (kind == 'brightness') {
    BarHudHost.show(
      ref,
      BarHudSnapshot(
        kind: BarHudKind.brightness,
        title: '显示器',
        level: lvl,
        leadingIcon: BarIcons.sunMax,
        trailingIcon: BarIcons.sunMaxFill,
        forceHover: forceHover,
      ),
      side: side,
      barHeight: bodyHeight,
      hold: const Duration(seconds: 6),
      anchorRect: controlCenterRect,
    );
  } else if (kind == 'charging') {
    BarHudHost.show(
      ref,
      BarHudSnapshot(
        kind: BarHudKind.charging,
        title: '正在充电',
        subtitle: '$pct%',
        level: lvl,
        leadingIcon: BarIcons.boltFill,
        accent: const Color(0xff30d158),
        forceHover: forceHover,
      ),
      side: side,
      barHeight: bodyHeight,
      hold: const Duration(seconds: 6),
      anchorRect: controlCenterRect,
    );
  } else {
    final muted = pct <= 0;
    BarHudHost.show(
      ref,
      BarHudSnapshot(
        kind: BarHudKind.volume,
        title: '扬声器',
        level: lvl,
        leadingIcon: muted ? BarIcons.speakerSlashFill : BarIcons.volumeDown,
        trailingIcon: BarIcons.volumeUp,
        muted: muted,
        forceHover: forceHover,
      ),
      side: side,
      barHeight: bodyHeight,
      hold: forceHover
          ? const Duration(seconds: 6)
          : const Duration(milliseconds: 1800),
      anchorRect: volumeRect ?? controlCenterRect,
    );
  }
}

void runEmptyBarClickAction(
  WidgetRef ref, {
  required BarEmptyClickAction action,
  required int monitorId,
  required VoidCallback onControlCenter,
  required VoidCallback onNotifications,
}) {
  switch (action) {
    case BarEmptyClickAction.none:
      return;
    case BarEmptyClickAction.overview:
      KitRequests.send(BarRequests.workspaceOverview, monitorId: monitorId);
    case BarEmptyClickAction.controlCentre:
      onControlCenter();
    case BarEmptyClickAction.notifications:
      onNotifications();
    case BarEmptyClickAction.toggleAutoHide:
      KitRequests.send(BarRequests.toggleBarAutoHide, monitorId: monitorId);
    case BarEmptyClickAction.toggleDnd:
      ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb();
    case BarEmptyClickAction.toggleCaffeine:
      unawaited(ref.read(caffeineProvider.notifier).toggle());
    case BarEmptyClickAction.toggleTrayFold:
      KitRequests.send(BarRequests.toggleTrayFold, monitorId: monitorId);
    case BarEmptyClickAction.toggleTrayAlwaysHidden:
      KitRequests.send(
        BarRequests.toggleTrayAlwaysHidden,
        monitorId: monitorId,
      );
    case BarEmptyClickAction.searchTrayItems:
      KitRequests.send(BarRequests.searchTrayItems, monitorId: monitorId);
    case BarEmptyClickAction.lockScreen:
      unawaited(
        ref.read(sessionPowerProvider.notifier).request(SessionPowerAction.lock),
      );
  }
}

void runEmptyBarScrollAction(
  WidgetRef ref, {
  required BarEmptyScrollAction action,
  required double dy,
  required ShellServices services,
  required DisplayOutput output,
  required void Function(int delta) stepWorkspace,
}) {
  if (dy == 0 || action == BarEmptyScrollAction.none) return;
  switch (action) {
    case BarEmptyScrollAction.none:
      return;
    case BarEmptyScrollAction.switchWorkspace:
      final settings =
          ref.read(barSettingsProvider).value ?? BarSettings.defaults;
      final dir = dy > 0 ? 1 : -1;
      stepWorkspace(settings.workspaceScrollReverse ? -dir : dir);
    case BarEmptyScrollAction.volume:
      if (!ref.read(services.volumeAvailable)) return;
      final settings =
          ref.read(barSettingsProvider).value ?? BarSettings.defaults;
      final current = ref.read(services.volume);
      final step = settings.statusScrollVolumeStep;
      final next = (current + (dy < 0 ? step : -step)).clamp(0.0, 1.0).toDouble();
      services.beginVolumeInteraction();
      services.setVolume(next);
      services.commitVolume(next);
    case BarEmptyScrollAction.brightness:
      final settings =
          ref.read(barSettingsProvider).value ?? BarSettings.defaults;
      final eff = readEffectiveDisplayBrightness(ref, output);
      final current = eff.level;
      if (current == null) return;
      final step = settings.statusScrollBrightnessStep;
      final next = (current + (dy < 0 ? step : -step)).clamp(0.05, 1.0).toDouble();
      eff.setLevel(next);
      eff.commitLevel(next);
  }
}

List<BarMenuEntry> buildBarStripContextMenu(
  BuildContext context, {
  required int monitorId,
  required VoidCallback onOpenBarSettings,
}) {
  final zh = kitIsChinese(context);
  final custom = kitContextMenuActions.forSurface('bar');
  return <BarMenuEntry>[
    BarMenuItem(
      label: kitDesktopEditMode.value
          ? context.tr('Exit Edit Mode')
          : context.tr('Edit Desktop Layout…'),
      onSelected: () {
        kitDesktopEditSelected.value = 'bar';
        kitDesktopEditMode.value = !kitDesktopEditMode.value;
      },
    ),
    if (custom.isNotEmpty) const BarMenuSeparator(),
    for (final binding in custom)
      () {
        final isCustomCmd =
            binding.actionId == 'custom.command' &&
            binding.arg != null &&
            binding.arg!.trim().isNotEmpty;
        final parsedCmd =
            isCustomCmd ? parseKitContextMenuCommand(binding.arg!) : null;
        final label = parsedCmd != null
            ? parsedCmd.label
            : (kitActions.byId(binding.actionId)?.label(chinese: zh) ??
                  (binding.arg ?? binding.actionId));
        final execBinding = parsedCmd != null
            ? KitActionBinding(
                actionId: 'custom.command',
                arg: parsedCmd.command,
              )
            : binding;
        return BarMenuItem(
          label: label,
          onSelected: () => unawaited(
            kitActions.invokeBinding(execBinding, monitorId: monitorId),
          ),
        );
      }(),
    const BarMenuSeparator(),
    BarMenuItem(
      label: context.tr('Menu Bar Settings…'),
      onSelected: onOpenBarSettings,
    ),
  ];
}

Map<String, BarPartBuilder> buildBarPartBuilderMap({
  required WidgetRef ref,
  required ShellServices services,
  required BarSettings settings,
  required KitStyle style,
  required int monitorId,
  required PanelEdge side,
  required double bodyHeight,
  required String surfaceId,
  required String? openPanelId,
  required BarStatusCluster status,
  required Set<String> loneStatus,
  required BarPartBuilder clockIn,
  required ValueNotifier<double> islandReserved,
  required GlobalKey systemKey,
  required GlobalKey workspacesKey,
  required GlobalKey appKey,
  required GlobalKey windowTitleKey,
  required GlobalKey caffeineKey,
  required GlobalKey vitalsKey,
  required GlobalKey clipboardKey,
  required BarSettings Function(BarSettings, Map<String, Object?>) workspaceSettingsFor,
  required VoidCallback onSystemMenu,
  required void Function({int? page, String? pageId}) onOpenSettings,
}) {
  final horizontal = side.isHorizontal;
  return <String, BarPartBuilder>{
    BarPart.system: (part) => BarSystemMenu(
      key: systemKey,
      glyph: SystemMenuGlyph(
        iconId: settings.systemMenuIcon,
        ink: part.ink,
        colorful: settings.systemMenuIconColorful,
        customImagePath: settings.systemMenuIconPath,
      ),
      open: openPanelId == 'system',
      ink: part.ink,
      horizontal: horizontal,
      onToggle: onSystemMenu,
      onOpenLauncher: services.toggleLauncher,
    ),
    BarPart.workspaces: (part) => KeyedSubtree(
      key: workspacesKey,
      child: BarWorkspaces(
        services: services,
        monitorId: monitorId,
        ink: part.ink,
        settings: workspaceSettingsFor(settings, part.options),
        vertical: !horizontal,
        side: side,
        barHeight: bodyHeight,
      ),
    ),
    BarPart.app: (part) => BarAppMenuPart(
      services: services,
      monitorId: monitorId,
      horizontal: horizontal,
      side: side,
      openPanelId: openPanelId,
      appKey: appKey,
      traySurfaceId: surfaceId,
      ink: part.ink,
      options: part.options,
    ),
    BarPart.windowTitle: (part) => BarWindowTitlePart(
      services: services,
      monitorId: monitorId,
      horizontal: horizontal,
      side: side,
      openPanelId: openPanelId,
      windowTitleKey: windowTitleKey,
      ink: part.ink,
      options: part.options,
    ),
    BarPart.taskbar: (part) => BarTaskbarPart(
      services: services,
      monitorId: monitorId,
      horizontal: horizontal,
      ink: part.ink,
      options: part.options,
    ),
    BarPart.clock: clockIn,
    BarPart.privacy: (part) => BarPrivacyPill(
      ink: part.ink,
      alwaysShow: part.options['alwaysShowDot'] == true,
      horizontal: horizontal,
      crossExtent: bodyHeight,
    ),
    BarPart.indicators: (part) => BarIndicatorsPill(
      ink: part.ink,
      horizontal: horizontal,
    ),
    BarPart.caffeine: (part) => BarCaffeinePill(
      key: caffeineKey,
      ink: part.ink,
      open: openPanelId == 'caffeine',
      peek: settings.widgetPeek,
      horizontal: horizontal,
      crossExtent: bodyHeight,
      showCountdown: part.options['showCountdown'] is bool
          ? part.options['showCountdown'] as bool
          : true,
      onTap: () => showCaffeinePopover(
        ref: ref,
        anchor: caffeineKey,
        side: side,
        barHeight: bodyHeight,
      ),
      onToggle: () => unawaited(ref.read(caffeineProvider.notifier).toggle()),
    ),
    BarPart.vitals: (part) => BarVitalsPill(
      key: vitalsKey,
      services: services,
      settings: settings,
      ink: part.ink,
      open: openPanelId == 'vitals',
      horizontal: horizontal,
      crossExtent: bodyHeight,
      metrics: part.options['metrics'] is List
          ? (part.options['metrics'] as List).whereType<String>().toList()
          : null,
      showIcons: part.options['showIcons'] is bool
          ? part.options['showIcons'] as bool
          : null,
      onTap: () => showSystemVitalsPopover(
        ref: ref,
        anchor: vitalsKey,
        services: services,
        side: side,
        barHeight: bodyHeight,
        onOpenSettings: () => onOpenSettings(pageId: 'bar'),
      ),
    ),
    BarPart.media: (part) => BarMediaPill(
      services: services,
      ink: part.ink,
      visibility: settings.mediaVisibility,
      secondaryOpen: openPanelId == 'status-item-menu:media',
      peek: settings.widgetPeek,
      horizontal: horizontal,
      crossExtent: bodyHeight,
      maxWidth: (part.options['maxWidth'] as num?)?.toDouble() ?? 170,
      showArtist: part.options['showArtist'] is bool
          ? part.options['showArtist'] as bool
          : false,
      scrollSeek: part.options['scrollSeek'] is bool
          ? part.options['scrollSeek'] as bool
          : true,
    ),
    BarPart.spectrum: (part) => BarAudioSpectrumPill(
      services: services,
      ink: part.ink,
      horizontal: horizontal,
      crossExtent: bodyHeight,
      bandCount: (part.options['bands'] as num?)?.round() ?? 12,
    ),
    BarPart.clipboard: (part) => BarClipboardPill(
      key: clipboardKey,
      ink: part.ink,
      open: openPanelId == 'clipboard',
      peek: settings.widgetPeek,
      horizontal: horizontal,
      crossExtent: bodyHeight,
      showCount: part.options['showCount'] is bool
          ? part.options['showCount'] as bool
          : true,
      onTap: () => showClipboardPopover(
        ref: ref,
        anchor: clipboardKey,
        side: side,
        barHeight: bodyHeight,
        maxItems: settings.clipboardLimit,
      ),
    ),
    BarPart.status: (part) => status.view(ink: part.ink, omit: loneStatus),
    for (final item in barStatusItems)
      BarPart.statusItem(item): (part) => item == 'tray' &&
              status.view(ink: part.ink, only: item) is SizedBox
          ? const SizedBox.shrink()
          : status.view(ink: part.ink, only: item),
    BarPart.island: (_) => ValueListenableBuilder<double>(
      valueListenable: islandReserved,
      builder: (context, width, _) => Sprung(
        target: width,
        tuning: IslandFeel.of(style).slot,
        tolerance: 0.05,
        builder: (context, value, _) => SizedBox(width: value < 0 ? 0.0 : value),
      ),
    ),
  };
}

Widget _buildSingleBarPartCell({
  required String id,
  required Color ink,
  required bool flexible,
  required bool horizontal,
  required double gap,
  required double bodyHeight,
  required PanelEdge side,
  required BarSettings settings,
  required Map<String, BarPartBuilder> builders,
  required List<String> allSiblings,
  required int monitorId,
  required ShellServices services,
  required ShellSurfaceEnvironment environment,
  required bool dockTileClock,
  required String surfaceId,
  required int zoneIndex,
  required int itemIndex,
  required GlobalKey slotKey,
  BarCapsuleGroupSpec? capsuleGroup,
  GlobalKey? barStripKey,
}) {
  final editing = kitDesktopEditMode.value;
  final reg = kitParts[id];
  final overrides = settings.partOptionsFor(id);
  final baseDefaults = effectiveBarPartDefaults(
    id,
    settings,
    reg?.defaultOptions ?? const <String, Object?>{},
  );
  final resolvedOptions = reg != null
      ? resolveKitOptions(reg.optionsSchema, baseDefaults, overrides)
      : resolveKitOptions(
          const <KitPartOption>[],
          baseDefaults,
          overrides,
        );
  final options = <String, Object?>{
    ...resolvedOptions,
    'tile': dockTileClock,
  };
  final part = KitPartContext(
    edge: barKitEdgeFromPanelEdge(side),
    axis: horizontal ? Axis.horizontal : Axis.vertical,
    crossExtent: bodyHeight,
    ink: ink,
    options: options,
    host: KitHostKind.bar,
    hostExtent: bodyHeight,
    siblings: allSiblings,
    monitorId: monitorId,
    services: services,
    environment: environment,
  );
  final gestures = KitPartGestures.fromJson(part.options['gestures']);
  final double fixedExtent =
      ((part.options['width'] as num?)?.toDouble() ?? 16.0).clamp(4.0, 120.0);

  if (id == BarPart.spacer && !editing) {
    return flexible
        ? const Spacer()
        : SizedBox.square(dimension: (gap > 6 ? gap : 6.0) * 2);
  }

  Widget cell = switch (id) {
    BarPart.spacer => const SizedBox.shrink(),
    BarPart.fixedSpacer => SizedBox(
      width: horizontal ? fixedExtent : null,
      height: horizontal ? null : fixedExtent,
    ),
    BarPart.gap => SizedBox.square(dimension: gap),
    BarPart.separator => BarSeparator(ink: ink, horizontal: horizontal),
    BarPart.island => KitPartView(id: id, part: part),
    BarPart.status => KitPartView(id: id, part: part),
    BarPart.clock ||
    BarPart.app ||
    BarPart.windowTitle ||
    BarPart.taskbar => builders[id]?.call(part) ?? const SizedBox.shrink(),
    _ when BarPart.statusItemOf(id) != null =>
      builders[id]?.call(part) ?? const SizedBox.shrink(),
    _ when BarPart.appShortcutOf(id) != null => BarAppShortcutPart(
      appId: BarPart.appShortcutOf(id)!,
      services: services,
      settings: settings,
      ink: ink,
      monitorId: monitorId,
      horizontal: horizontal,
    ),
    _ => KitPartView(id: id, part: part),
  };
  if (gestures.hasAny &&
      id != BarPart.spacer &&
      id != BarPart.fixedSpacer &&
      id != BarPart.gap &&
      id != BarPart.separator) {
    cell = BarPartGestureWrapper(
      gestures: gestures,
      monitorId: monitorId,
      child: cell,
    );
  }

  final wrapped = BarLiveEditSlot(
    partId: id,
    surfaceId: surfaceId,
    monitorId: monitorId,
    side: side,
    bodyHeight: bodyHeight,
    horizontal: horizontal,
    ink: ink,
    zoneIndex: zoneIndex,
    itemIndex: itemIndex,
    slotKey: slotKey,
    capsuleGroup: capsuleGroup,
    barStripKey: barStripKey,
    child: cell,
  );

  if (id == BarPart.spacer && flexible && horizontal) {
    return Expanded(child: wrapped);
  }
  return wrapped;
}

List<Widget> buildBarZoneChildren({
  required List<String> ids,
  required Color ink,
  required bool flexible,
  required bool horizontal,
  required double gap,
  required double bodyHeight,
  required PanelEdge side,
  required BarSettings settings,
  required Map<String, BarPartBuilder> builders,
  required List<String> allSiblings,
  required int monitorId,
  required ShellServices services,
  required ShellSurfaceEnvironment environment,
  required bool islandAvailable,
  required bool workspaceInIsland,
  required bool dockTileClock,
  String surfaceId = 'primary',
  int zoneIndex = 0,
  int zoneIndexOffset = 0,
  List<BarCapsuleGroupSpec> capsuleGroups = const <BarCapsuleGroupSpec>[],
  List<BarSlotSpanRef>? outSlotRefs,
  GlobalKey Function(int zoneIndex, int itemIndex, String partId)? slotKeyFor,
  GlobalKey? barStripKey,
}) {
  final items = <Widget>[];
  final runs = groupBarZoneRuns(ids, capsuleGroups);
  String? prevRenderedId;
  var cursor = 0;

  GlobalKey keyFor(int itemIdx, String id) =>
      slotKeyFor?.call(zoneIndex, itemIdx, id) ?? GlobalKey();

  void recordSpan(String id, int itemIdx, GlobalKey key) {
    outSlotRefs?.add(
      BarSlotSpanRef(
        partId: id,
        zoneItemIndex: itemIdx,
        key: key,
        groupable: isBarPartGroupable(id),
      ),
    );
  }

  for (final run in runs) {
    if (run.isGroup) {
      final group = run.group!;
      final visibleMembers = <(String id, int itemIdx, GlobalKey key)>[];
      for (final id in run.members) {
        final itemIdx = zoneIndexOffset + cursor;
        cursor++;
        if (workspaceInIsland && islandAvailable && id == BarPart.workspaces) {
          continue;
        }
        visibleMembers.add((id, itemIdx, keyFor(itemIdx, id)));
      }
      if (visibleMembers.isEmpty) continue;
      if (prevRenderedId != null &&
          BarPart.gapBetween(prevRenderedId, visibleMembers.first.$1)) {
        items.add(SizedBox.square(dimension: gap));
      }
      final memberWidgets = <Widget>[];
      final memberIds = <String>[];
      for (final (memberId, itemIdx, slotKey) in visibleMembers) {
        recordSpan(memberId, itemIdx, slotKey);
        memberIds.add(memberId);
        memberWidgets.add(
          _buildSingleBarPartCell(
            id: memberId,
            ink: ink,
            flexible: flexible,
            horizontal: horizontal,
            gap: gap,
            bodyHeight: bodyHeight,
            side: side,
            settings: settings,
            builders: builders,
            allSiblings: allSiblings,
            monitorId: monitorId,
            services: services,
            environment: environment,
            dockTileClock: dockTileClock,
            surfaceId: surfaceId,
            zoneIndex: zoneIndex,
            itemIndex: itemIdx,
            slotKey: slotKey,
            capsuleGroup: group,
            barStripKey: barStripKey,
          ),
        );
      }
      if (memberWidgets.length >= 2) {
        items.add(
          BarCapsuleGroupWidget(
            spec: group,
            surfaceId: surfaceId,
            monitorId: monitorId,
            side: side,
            bodyHeight: bodyHeight,
            horizontal: horizontal,
            ink: ink,
            gap: gap,
            memberIds: memberIds,
            memberWidgets: memberWidgets,
          ),
        );
      } else {
        items.add(memberWidgets.first);
      }
      prevRenderedId = memberIds.last;
      continue;
    }

    final id = run.partId!;
    final itemIdx = zoneIndexOffset + cursor;
    cursor++;
    if (workspaceInIsland && islandAvailable && id == BarPart.workspaces) {
      continue;
    }
    if (prevRenderedId != null && BarPart.gapBetween(prevRenderedId, id)) {
      items.add(SizedBox.square(dimension: gap));
    }
    final slotKey = keyFor(itemIdx, id);
    if (!(id == BarPart.spacer && flexible && !kitDesktopEditMode.value)) {
      recordSpan(id, itemIdx, slotKey);
    }
    items.add(
      _buildSingleBarPartCell(
        id: id,
        ink: ink,
        flexible: flexible,
        horizontal: horizontal,
        gap: gap,
        bodyHeight: bodyHeight,
        side: side,
        settings: settings,
        builders: builders,
        allSiblings: allSiblings,
        monitorId: monitorId,
        services: services,
        environment: environment,
        dockTileClock: dockTileClock,
        surfaceId: surfaceId,
        zoneIndex: zoneIndex,
        itemIndex: itemIdx,
        slotKey: slotKey,
        barStripKey: barStripKey,
      ),
    );
    prevRenderedId = id;
  }
  return items;
}
