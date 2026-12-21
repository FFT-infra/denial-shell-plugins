import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart' show SystemTrayStatus;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellSurfaceRuntime;
import 'package:denial_services/tray_names.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_preferences.dart';
import 'bar_settings.dart';
import 'bar_status_cc_slot.dart';
import 'bar_status_cell.dart';
import 'bar_status_drag_link.dart';
import 'bar_tokens.dart';
import 'cc_menubar_linkage.dart';
import 'l10n.dart';
import 'tray_fold_bar.dart';

/// Resolved SNI tray identity map observed by [BarStatusCluster].
final barTrayNamesProvider = Provider.autoDispose<Map<String, TrayIdentity>>((
  ref,
) {
  void changed() => ref.invalidateSelf();
  trayNames.addListener(changed);
  ref.onDispose(() => trayNames.removeListener(changed));
  return trayNames.value;
});

/// Tray click frequency counts observed for auto-hide sorting.
final barTrayUsageProvider = Provider.autoDispose<Map<String, int>>((ref) {
  void changed() => ref.invalidateSelf();
  trayUsage.addListener(changed);
  ref.onDispose(() => trayUsage.removeListener(changed));
  return trayUsage.counts;
});

/// Live tray arrange-mode flag observed by [BarStatusCluster].
final barTrayArrangeModeProvider = Provider.autoDispose<bool>((ref) {
  final state = shellSurfaceRuntime.trayState();
  void changed() => ref.invalidateSelf();
  state.addListener(changed);
  ref.onDispose(() => state.removeListener(changed));
  return state.arrangeMode;
});

/// Temporary attention-popout deadlines observed by [BarStatusCluster].
final barTrayTempShownProvider = Provider.autoDispose<Map<String, DateTime>>((
  ref,
) {
  final state = shellSurfaceRuntime.trayState();
  void changed() => ref.invalidateSelf();
  state.addListener(changed);
  ref.onDispose(() => state.removeListener(changed));
  return state.tempShown;
});

/// Compact orange microphone-active indicator dot.
class BarMicStatusItem extends StatelessWidget {
  const BarMicStatusItem({
    required this.ink,
    required this.width,
    required this.micUsers,
    super.key,
  });

  final Color ink;
  final double width;
  final List<String> micUsers;

  @override
  Widget build(BuildContext context) {
    final style = KitStyle.of(context);
    return BarStatusCell(
      ink: ink,
      width: width,
      tooltip: '${context.tr('Microphone in use')}: ${micUsers.join(', ')}',
      child: Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: const Color(0xffff9f0a),
          borderRadius: style.disc(7),
        ),
      ),
    );
  }
}

/// Compact red screen-recording indicator dot with tap-to-stop.
class BarRecordingStatusItem extends ConsumerWidget {
  const BarRecordingStatusItem({
    required this.ink,
    required this.width,
    super.key,
  });

  final Color ink;
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = KitStyle.of(context);
    return BarStatusCell(
      ink: ink,
      width: width,
      tooltip: context.tr('Stop Recording'),
      onTap: () => ref.read(screenRecordingProvider.notifier).toggle(),
      child: Container(
        width: 16,
        height: 16,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xffff453a),
          borderRadius: style.disc(16),
        ),
        child: Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: const Color(0xffffffff),
            borderRadius: BorderRadius.circular(style.corner(1.5)),
          ),
        ),
      ),
    );
  }
}

bool barStatusTouchesTrayKey(BarSettings settings, String key) =>
    settings.trayShown.contains(key) ||
    settings.trayHidden.contains(key) ||
    settings.trayAlwaysHidden.contains(key) ||
    settings.trayNever.contains(key) ||
    settings.trayOrder.contains(key);

List<TrayFoldEntry> _materializeTrayEntries({
  required BuildContext context,
  required ShellServices services,
  required BarSettings settings,
  required Color ink,
  required bool horizontal,
  required double crossExtent,
  required List<String> keys,
  required Map<String, List<String>> sniIdsByKey,
  required Map<String, int> consumedSni,
  required Set<String> collapsibleStatusIds,
  required Map<String, Widget> byId,
  required List<String> micUsers,
  required ShellThemeData theme,
  required KitStyle style,
}) {
  final out = <TrayFoldEntry>[];
  for (final rawKey in keys) {
    final key = canonicalTrayItemKey(rawKey);
    final sniList = sniIdsByKey[key];
    if (sniList != null && sniList.isNotEmpty) {
      final start = consumedSni[key] ?? 0;
      for (var i = start; i < sniList.length; i++) {
        final id = sniList[i];
        out.add(
          TrayFoldEntry(
            key: key,
            instanceId: 'sni:$id',
            title: trayNames.of(id).title,
            sniId: id,
            builder: (ctx) => buildTrayIcons(
              ctx,
              services: services,
              settings: settings,
              ink: ink,
              itemIds: <String>[id],
              horizontal: horizontal,
              crossExtent: crossExtent,
            ),
          ),
        );
      }
      consumedSni[key] = sniList.length;
    } else if (key.startsWith('status.')) {
      final statusId = key.substring('status.'.length);
      if (!collapsibleStatusIds.contains(statusId)) continue;
      final rawWidget = statusId == 'mic'
          ? BarMicStatusItem(
              ink: ink,
              width: horizontal ? 20 : crossExtent,
              micUsers: micUsers,
            )
          : byId[statusId];
      if (rawWidget == null) continue;
      out.add(
        TrayFoldEntry(
          key: key,
          instanceId: key,
          title: trayStatusDisplayTitle(context, key),
          builder: (_) => wrapBarStatusCell(
            id: statusId,
            pill: settings.partPill,
            theme: theme,
            style: style,
            horizontal: horizontal,
            bodyHeight: crossExtent,
            child: rawWidget,
          ),
        ),
      );
    }
  }
  return out;
}

/// Builds the [TrayFoldBar] slot for [BarStatusCluster] and populates
/// [collapsibleStatusIds] when built-in items fold into the tray.
Widget? buildBarStatusTrayWidget({
  required BuildContext context,
  required WidgetRef ref,
  required ShellServices services,
  required BarSettings settings,
  required Color ink,
  required bool horizontal,
  required TrayHostEdge trayEdge,
  required double crossExtent,
  required double cellGap,
  required String? openPanel,
  required GlobalKey? trayKey,
  required VoidCallback? onTray,
  required VoidCallback? onTraySettings,
  required Set<String> omit,
  required List<String> trayIds,
  required bool trayVisible,
  required bool arrangeMode,
  required bool includeBuiltinInFold,
  required Set<String> collapsibleStatusIds,
  required Map<String, Widget> byId,
  required List<String> micUsers,
  required bool mergeWinCluster,
  required Set<String> winClusterIds,
  required ShellThemeData theme,
  required KitStyle style,
}) {
  final now = DateTime.now();
  final tempShownMap = ref.watch(barTrayTempShownProvider);
  final popoutAttention =
      settings.trayPopoutOnAttention || settings.traySurfaceAttentionItems;
  final attentionKeys = popoutAttention && settings.showTray
      ? () {
          trayNames.resolve(trayIds);
          final urgentIds = ref.watch(
            systemTrayProvider.select(
              (items) => <String>{
                for (final item in items)
                  if (item.status == SystemTrayStatus.needsAttention) item.id,
              },
            ),
          );
          return <String>{
            for (final id in urgentIds)
              canonicalTrayItemKey(trayNames.of(id).key),
          };
        }()
      : const <String>{};
  final activeTempShown = <String>{
    for (final entry in tempShownMap.entries)
      if (entry.value.isAfter(now)) entry.key,
    ...resolveAttentionPopoutKeys(
      foldedKeys: <String>[
        for (final id in trayIds) canonicalTrayItemKey(trayNames.of(id).key),
      ],
      attentionKeys: attentionKeys,
      popoutEnabled: popoutAttention,
    ),
  };
  final effectiveTraySettings = activeTempShown.isEmpty
      ? settings
      : settings.copyWith(
          trayShown: <String>{...settings.trayShown, ...activeTempShown},
        );
  final sorting =
      settings.collapseItems ||
      settings.trayNever.isNotEmpty ||
      settings.trayHidden.isNotEmpty ||
      settings.trayShown.isNotEmpty ||
      settings.trayAlwaysHidden.isNotEmpty ||
      settings.trayOrder.isNotEmpty ||
      settings.trayAutoHideByFreq ||
      settings.trayCollapseBuiltinStatus ||
      activeTempShown.isNotEmpty ||
      arrangeMode;
  if (sorting) {
    trayNames.resolve(trayIds);
    ref.watch(barTrayNamesProvider);
  }
  if (settings.trayAutoHideByFreq ||
      settings.trayOrder.isNotEmpty ||
      settings.collapseItems) {
    ref.watch(barTrayUsageProvider);
  }

  final activeSniIds = (settings.showTray && trayVisible)
      ? trayIds
      : const <String>[];
  final sniIdsByKey = <String, List<String>>{};
  final poolKeys = <String>[];
  for (final id in activeSniIds) {
    final key = trayNames.of(id).key;
    final bucket = sniIdsByKey.putIfAbsent(key, () => <String>[]);
    if (bucket.isEmpty) poolKeys.add(key);
    bucket.add(id);
  }

  if (includeBuiltinInFold) {
    for (final id in <String>{...settings.statusOrder, ...byId.keys}) {
      if (byId[id] == null || omit.contains(id)) continue;
      if (id == 'tray' || id == 'controlcenter') continue;
      if (mergeWinCluster && winClusterIds.contains(id)) continue;
      final key = 'status.$id';
      if (isTrayNonCollapsibleKey(key)) continue;
      collapsibleStatusIds.add(id);
      poolKeys.add(key);
    }
    if (micUsers.isNotEmpty && barStatusTouchesTrayKey(settings, 'status.mic')) {
      collapsibleStatusIds.add('mic');
      poolKeys.add('status.mic');
    }
  }

  final part = partitionTrayAndStatusItems(
    effectiveTraySettings,
    poolKeys,
    usageCounts: trayUsage.counts,
  );
  final consumedSni = <String, int>{};
  List<TrayFoldEntry> materialize(List<String> keys) => _materializeTrayEntries(
    context: context,
    services: services,
    settings: settings,
    ink: ink,
    horizontal: horizontal,
    crossExtent: crossExtent,
    keys: keys,
    sniIdsByKey: sniIdsByKey,
    consumedSni: consumedSni,
    collapsibleStatusIds: collapsibleStatusIds,
    byId: byId,
    micUsers: micUsers,
    theme: theme,
    style: style,
  );
  final hiddenEntries = materialize(part.hidden);
  final alwaysHiddenEntries = materialize(part.alwaysHidden);
  final shownEntries = materialize(part.shown);

  final foldMode = settings.trayFoldInForce;
  final inBarFoldMode =
      foldMode == BarTrayFold.inline || foldMode == BarTrayFold.hover;
  final popupFoldMode =
      foldMode == BarTrayFold.popover ||
      foldMode == BarTrayFold.floatingBar ||
      foldMode == BarTrayFold.labeledDrawer;
  final hasTrayContent =
      part.hasCollapsed ||
      shownEntries.isNotEmpty ||
      (arrangeMode && (settings.showTray || includeBuiltinInFold)) ||
      (settings.collapseItems &&
          (activeSniIds.isNotEmpty || includeBuiltinInFold));

  Widget wrapTray(Widget foldWidget) => includeBuiltinInFold
      ? foldWidget
      : wrapBarStatusCell(
          id: 'tray',
          pill: settings.partPill,
          theme: theme,
          style: style,
          horizontal: horizontal,
          bodyHeight: crossExtent,
          child: foldWidget,
        );

  if (hasTrayContent && (inBarFoldMode || popupFoldMode)) {
    return wrapTray(
      TrayFoldBar(
        ink: ink,
        settings: settings,
        hiddenEntries: hiddenEntries,
        alwaysHiddenEntries: alwaysHiddenEntries,
        shownEntries: shownEntries,
        horizontal: horizontal,
        hostEdge: trayEdge,
        crossExtent: crossExtent,
        spacing: cellGap,
        hoverDrawer: foldMode == BarTrayFold.hover,
        popupMode: popupFoldMode,
        popupOpen: openPanel == 'tray',
        popupAnchorKey: trayKey,
        onPopupTap: onTray,
        onOpenSettings: onTraySettings,
      ),
    );
  }
  if (foldMode == BarTrayFold.controlCenter &&
      (shownEntries.isNotEmpty || arrangeMode)) {
    return wrapTray(
      TrayFoldBar(
        ink: ink,
        settings: settings,
        hiddenEntries: const <TrayFoldEntry>[],
        alwaysHiddenEntries: const <TrayFoldEntry>[],
        shownEntries: shownEntries,
        horizontal: horizontal,
        hostEdge: trayEdge,
        crossExtent: crossExtent,
        spacing: cellGap,
        showCollapseControls: false,
        onOpenSettings: onTraySettings,
      ),
    );
  }
  return null;
}

/// Builds the ordered status cluster children wrapped in drag slots/pills.
List<Widget> buildBarStatusPillCells({
  required BuildContext context,
  required WidgetRef ref,
  required BarSettings settings,
  required Color ink,
  required bool horizontal,
  required bool awayIsNegative,
  required double crossExtent,
  required String? openPanel,
  required GlobalKey? controlCenterKey,
  required Set<String> omit,
  required Map<String, Widget> byId,
  required Set<String> collapsibleStatusIds,
  required List<String> micUsers,
  required bool recording,
  required bool mergeWinCluster,
  required Set<String> winClusterIds,
  required List<String> activeClusterIds,
  required VoidCallback onControlCenter,
  required VoidCallback onWifi,
  required VoidCallback onVolume,
  required VoidCallback onBattery,
  required ShellThemeData theme,
  required KitStyle style,
}) {
  var winClusterInserted = false;
  return <Widget>[
    if (micUsers.isNotEmpty && !collapsibleStatusIds.contains('mic'))
      wrapBarStatusCell(
        id: 'mic',
        pill: settings.partPill,
        theme: theme,
        style: style,
        horizontal: horizontal,
        bodyHeight: crossExtent,
        child: BarMicStatusItem(
          ink: ink,
          width: horizontal ? 20 : crossExtent,
          micUsers: micUsers,
        ),
      ),
    if (settings.showRecording && recording)
      wrapBarStatusCell(
        id: 'recording',
        pill: settings.partPill,
        theme: theme,
        style: style,
        horizontal: horizontal,
        bodyHeight: crossExtent,
        child: BarRecordingStatusItem(
          ink: ink,
          width: horizontal ? BarTokens.statusCellWidth : crossExtent,
        ),
      ),
    for (final id in <String>{...settings.statusOrder, ...byId.keys})
      if (byId[id] != null &&
          !omit.contains(id) &&
          !collapsibleStatusIds.contains(id))
        if (id == 'tray')
          byId['tray']!
        else if (mergeWinCluster && winClusterIds.contains(id))
          if (!winClusterInserted && (winClusterInserted = true))
            wrapBarStatusCell(
              id: 'controlcenter',
              pill: settings.partPill,
              theme: theme,
              style: style,
              horizontal: horizontal,
              bodyHeight: crossExtent,
              child: Win11QuickSettingsCluster(
                anchorKey: !settings.showControlCenter
                    ? controlCenterKey
                    : null,
                ink: ink,
                open: openPanel == 'controlcenter',
                tooltip: context.tr('Control Centre'),
                onPrimaryTap: onControlCenter,
                items: <Widget>[
                  for (final cid in activeClusterIds)
                    GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onSecondaryTapUp: (_) {
                        if (cid == 'wifi') onWifi();
                        if (cid == 'volume') onVolume();
                        if (cid == 'battery') onBattery();
                      },
                      child: AbsorbPointer(absorbing: true, child: byId[cid]!),
                    ),
                ],
              ),
            )
          else
            ...const <Widget>[]
        else
          BarStatusDragSlot(
            id: id,
            horizontal: horizontal,
            awayIsNegative: awayIsNegative,
            modifier: settings.trayDragModifier,
            onReorder: (fromId, toId) {
              if (fromId == toId) return;
              ref.read(barSettingsProvider.notifier).save((cur) {
                final list = <String>[
                  ...cur.statusOrder,
                  for (final k in byId.keys)
                    if (!cur.statusOrder.contains(k)) k,
                ];
                final fromIdx = list.indexOf(fromId);
                final toIdx = list.indexOf(toId);
                if (fromIdx < 0 || toIdx < 0 || fromIdx == toIdx) return cur;
                final moved = list.removeAt(fromIdx);
                list.insert(toIdx, moved);
                return cur.copyWith(statusOrder: list);
              });
            },
            onAcceptCcTile: (tileId, beforeStatusId) {
              ref.read(barSettingsProvider.notifier).save((cur) {
                final visible = <String>[
                  for (final sid in <String>{...cur.statusOrder, ...byId.keys})
                    if (byId[sid] != null &&
                        !omit.contains(sid) &&
                        !collapsibleStatusIds.contains(sid))
                      sid,
                ];
                final idx = visible.indexOf(beforeStatusId);
                return applyCcTileDropToMenuBar(
                  cur,
                  tileId,
                  insertIndex: idx >= 0 ? idx : null,
                  visibleStatusIds: visible,
                );
              });
            },
            onRemoveFromBar: id == 'controlcenter'
                ? null
                : () => ref
                      .read(barSettingsProvider.notifier)
                      .save((cur) => cur.withStatusItemVisible(id, false)),
            child: wrapBarStatusCell(
              id: id,
              pill: settings.partPill,
              theme: theme,
              style: style,
              horizontal: horizontal,
              bodyHeight: crossExtent,
              child: byId[id]!,
            ),
          ),
  ];
}
