import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart'
    show KitPanelKind, kitSceneRect, showKitPanel;
import 'package:denial_design/kit_panel_place.dart' show KitEdge;
import 'package:denial_design/kit_settings.dart' show showKitSettings;
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_options_ui.dart';
import 'package:denial_module_engine/kit_part.dart';
import 'package:denial_services/kit_action_registry.dart' show KitPartGestures;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../l10n.dart';
import 'bar_capsule_group_widget.dart';
import 'bar_surface_edit_ops.dart';

/// Opens an anchored inline configuration popover for a Bar part clicked in
/// `kitDesktopEditMode`, exposing quick zone moves, [KitOptionsEditor],
/// [KitPartGesturesEditor], parent capsule group controls, and Bar/Studio links.
void showBarPartInlinePopover({
  required WidgetRef ref,
  required GlobalKey anchorKey,
  required String surfaceId,
  required int monitorId,
  required PanelEdge side,
  required double bodyHeight,
  required String partId,
  required int zoneIndex,
  required int itemIndex,
  BarCapsuleGroupSpec? capsuleGroup,
}) {
  final anchor = kitSceneRect(anchorKey);
  if (anchor == null) return;
  final edge = switch (side) {
    PanelEdge.bottom => KitEdge.bottom,
    PanelEdge.left => KitEdge.left,
    PanelEdge.right => KitEdge.right,
    _ => KitEdge.top,
  };
  showKitPanel(
    ref: ref,
    panelId: 'bar.edit_part:$surfaceId:$partId:$zoneIndex:$itemIndex',
    debugLabel: 'Bar Part Config $partId',
    monitorId: monitorId,
    anchor: anchor,
    edge: edge,
    hostExtent: bodyHeight,
    gap: 8,
    radius: 16.0,
    width: 348,
    kind: KitPanelKind.popover,
    builder: (context, close) => ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 520),
      child: SingleChildScrollView(
        child: _BarPartInlinePopoverBody(
          ref: ref,
          anchorKey: anchorKey,
          surfaceId: surfaceId,
          monitorId: monitorId,
          side: side,
          bodyHeight: bodyHeight,
          partId: partId,
          initialZoneIndex: zoneIndex,
          initialItemIndex: itemIndex,
          initialCapsuleGroup: capsuleGroup,
          onClose: close,
        ),
      ),
    ),
  );
}

class _BarPartInlinePopoverBody extends ConsumerStatefulWidget {
  const _BarPartInlinePopoverBody({
    required this.ref,
    required this.anchorKey,
    required this.surfaceId,
    required this.monitorId,
    required this.side,
    required this.bodyHeight,
    required this.partId,
    required this.initialZoneIndex,
    required this.initialItemIndex,
    required this.initialCapsuleGroup,
    required this.onClose,
  });

  final WidgetRef ref;
  final GlobalKey anchorKey;
  final String surfaceId;
  final int monitorId;
  final PanelEdge side;
  final double bodyHeight;
  final String partId;
  final int initialZoneIndex;
  final int initialItemIndex;
  final BarCapsuleGroupSpec? initialCapsuleGroup;
  final VoidCallback onClose;

  @override
  ConsumerState<_BarPartInlinePopoverBody> createState() =>
      _BarPartInlinePopoverBodyState();
}

class _BarPartInlinePopoverBodyState
    extends ConsumerState<_BarPartInlinePopoverBody> {
  void _onExternal() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellSurfaceInstances.addListener(_onExternal);
  }

  @override
  void dispose() {
    shellSurfaceInstances.removeListener(_onExternal);
    super.dispose();
  }

  ({int zoneIndex, int itemIndex, BarCapsuleGroupSpec? group}) _locateLive() {
    final layout = readBarSurfaceLayout(ref, widget.surfaceId);
    final zones = layout.zones;
    var zIdx = widget.initialZoneIndex.clamp(0, BarZones.count - 1);
    var iIdx = widget.initialItemIndex;
    final list = zones.zone(zIdx);
    if (iIdx < 0 || iIdx >= list.length || list[iIdx] != widget.partId) {
      final foundZone = zones.zoneOf(widget.partId);
      if (foundZone != null) {
        zIdx = foundZone;
        iIdx = zones.zone(foundZone).indexOf(widget.partId);
      } else {
        iIdx = -1;
      }
    }
    BarCapsuleGroupSpec? group;
    for (final g in layout.capsuleGroups) {
      if (g.members.contains(widget.partId)) {
        group = g;
        break;
      }
    }
    return (
      zoneIndex: zIdx,
      itemIndex: iIdx,
      group: group ?? widget.initialCapsuleGroup,
    );
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final live = _locateLive();
    final partId = widget.partId;
    final reg = kitParts[partId];
    final label = barPartDisplayLabel(partId, chinese: zh);
    final isPrimary = isPrimaryBarSurfaceId(widget.surfaceId);
    final inst = shellSurfaceInstances.byId(widget.surfaceId);
    final Map<String, Object?> partValues;
    final KitPartGestures gestures;
    if (!isPrimary && inst != null) {
      partValues = Map<String, Object?>.of(
        inst.partOptions[partId] ?? const <String, Object?>{},
      );
      gestures = KitPartGestures.fromJson(inst.partGestures[partId]);
    } else if (!isPrimary) {
      partValues = const <String, Object?>{};
      gestures = KitPartGestures.empty;
    } else {
      partValues = settings.partOptionsFor(partId);
      gestures = KitPartGestures.fromJson(partValues['gestures']);
    }
    final isStructural =
        partId == BarPart.spacer ||
        partId == BarPart.fixedSpacer ||
        partId == BarPart.gap ||
        partId == BarPart.separator;
    final isIsland = partId == BarPart.island;

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                reg != null
                    ? kitIconForName(reg.iconName)
                    : Icons.widgets_rounded,
                size: 16,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitSettingsType.rowLabel(
                        context,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      partId,
                      style: KitSettingsType.caption(
                        context,
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (live.itemIndex >= 0)
                KitSettingsButton(
                  label: zh ? '移除' : 'Remove',
                  danger: true,
                  onTap: () {
                    removeBarPartAt(
                      ref,
                      widget.surfaceId,
                      zoneIndex: live.zoneIndex,
                      itemIndex: live.itemIndex,
                      partId: partId,
                    );
                    widget.onClose();
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          KitSettingsSection(
            bottomGap: 8,
            children: <Widget>[
              if (!isIsland && live.itemIndex >= 0)
                KitSettingsSegmentedRow<int>(
                  label: zh ? '所在区域' : 'Bar Zone',
                  expanded: true,
                  value: live.zoneIndex,
                  options: <KitSegmentOption<int>>[
                    KitSegmentOption(value: 0, label: zh ? '左侧' : 'Left'),
                    KitSegmentOption(value: 1, label: zh ? '居中' : 'Center'),
                    KitSegmentOption(value: 2, label: zh ? '右侧' : 'Right'),
                  ],
                  onChanged: (targetZone) {
                    if (targetZone == live.zoneIndex) return;
                    final tgtLen =
                        readBarSurfaceLayout(ref, widget.surfaceId)
                            .zones
                            .zone(targetZone)
                            .length;
                    moveOrInsertBarPart(
                      ref,
                      targetSurfaceId: widget.surfaceId,
                      targetZoneIndex: targetZone,
                      targetInsertIndex: targetZone == 0 ? tgtLen : 0,
                      partId: partId,
                      sourceSurfaceId: widget.surfaceId,
                      sourceZoneIndex: live.zoneIndex,
                      sourcePartIndex: live.itemIndex,
                    );
                  },
                ),
              if (isIsland)
                KitSettingsToggle(
                  label: zh ? '显示灵动岛' : 'Show Island',
                  value: settings.islandEnabled,
                  onChanged: (v) {
                    ref
                        .read(barSettingsProvider.notifier)
                        .save((s) => s.copyWith(islandEnabled: v));
                    if (!v) widget.onClose();
                  },
                ),
              if (live.group != null) ...<Widget>[
                KitSettingsToggle(
                  label: zh ? '所属胶囊组手风琴展开' : 'Group Hover Accordion',
                  value: live.group!.accordion,
                  onChanged: (v) => upsertBarCapsuleGroupOnSurface(
                    ref,
                    widget.surfaceId,
                    live.group!.copyWith(accordion: v),
                  ),
                ),
                KitSettingsRow(
                  label: zh
                      ? '胶囊组 (${live.group!.members.length} 项)'
                      : 'Capsule Group (${live.group!.members.length})',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      KitSettingsButton(
                        label: zh ? '组设置' : 'Group…',
                        onTap: () {
                          final spec = live.group!;
                          widget.onClose();
                          showBarCapsuleGroupPopover(
                            ref: ref,
                            anchorKey: widget.anchorKey,
                            surfaceId: widget.surfaceId,
                            monitorId: widget.monitorId,
                            side: widget.side,
                            bodyHeight: widget.bodyHeight,
                            spec: spec,
                          );
                        },
                      ),
                      const SizedBox(width: 6),
                      KitSettingsButton(
                        label: zh ? '拆组' : 'Ungroup',
                        onTap: () => ungroupBarCapsuleGroupOnSurface(
                          ref,
                          widget.surfaceId,
                          live.group!.id,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (reg != null && reg.hasOptions) ...<Widget>[
            KitOptionsEditor(
              title: zh ? '部件选项' : 'Widget Options',
              note: reg.description.isEmpty ? null : context.tr(reg.description),
              schema: reg.optionsSchema,
              defaults: reg.defaultOptions,
              values: partValues,
              onReset: partValues.isNotEmpty
                  ? () => saveBarPartOptions(
                      ref,
                      partId,
                      const <String, Object?>{},
                      surfaceId: widget.surfaceId,
                    )
                  : null,
              onChanged: (next) => saveBarPartOptions(
                ref,
                partId,
                next,
                surfaceId: widget.surfaceId,
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (!isStructural) ...<Widget>[
            KitPartGesturesEditor(
              partLabel: label,
              gestures: gestures,
              onChanged: (next) => saveBarPartGestures(
                ref,
                partId,
                next,
                surfaceId: widget.surfaceId,
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: <Widget>[
              Expanded(
                child: KitSettingsButton(
                  label: zh ? '打开顶栏设置…' : 'Bar Settings…',
                  onTap: () {
                    widget.onClose();
                    kitDesktopEditMode.value = false;
                    showKitSettings(
                      ref: ref,
                      page: 'shell.bar',
                      tab: 'layout',
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: KitSettingsButton(
                  label: zh ? '扩展工作台…' : 'Open Studio…',
                  primary: true,
                  onTap: () {
                    widget.onClose();
                    kitDesktopEditMode.value = false;
                    showKitSettings(
                      ref: ref,
                      page: 'shell.extensions',
                      tab: 'studio',
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
