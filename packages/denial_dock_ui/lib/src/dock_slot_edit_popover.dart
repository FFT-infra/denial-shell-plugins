import 'dart:async';

import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart'
    show KitPanelKind, kitSceneRect, showKitPanel;
import 'package:denial_design/kit_panel_place.dart' show KitEdge;
import 'package:denial_design/kit_settings.dart' show showKitSettings;
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dock_instance_mutations.dart'
    show
        isPrimaryDockSurfaceId,
        setDockInstanceAutoHide,
        setDockInstanceIconSize,
        setDockInstancePosition,
        togglePinOnDockInstance;
import 'dock_live_edit_helper.dart'
    show
        DockEditSlotKind,
        addDockEmbeddedWidget,
        dockEmbeddableWidgetCatalog,
        dockWidgetLabel,
        readDockEmbeddedWidgetIds,
        removeDockEmbeddedWidget;
import 'dock_merge_logic.dart';
import 'dock_preferences.dart';

KitEdge _kitEdgeFromDockPos(DockPosition pos) => switch (pos) {
  DockPosition.top => KitEdge.top,
  DockPosition.left => KitEdge.left,
  DockPosition.right => KitEdge.right,
  DockPosition.bottom => KitEdge.bottom,
};

/// Opens an anchored Dock slot and quick-surface inline edit popover during
/// `kitDesktopEditMode`.
void showDockSlotEditPopover({
  required WidgetRef ref,
  required GlobalKey anchorKey,
  required String surfaceId,
  required DockPosition dockPosition,
  required double hostExtent,
  required int monitorId,
  required DockEditSlotKind kind,
  required String itemId,
}) {
  final anchor = kitSceneRect(anchorKey);
  if (anchor == null) return;
  showKitPanel(
    ref: ref,
    panelId: 'dock.edit:$surfaceId:${kind.name}:$itemId',
    debugLabel: 'Dock Slot Config $itemId',
    monitorId: monitorId,
    anchor: anchor,
    edge: _kitEdgeFromDockPos(dockPosition),
    hostExtent: hostExtent,
    gap: 10,
    radius: 16.0,
    width: 344,
    kind: KitPanelKind.popover,
    builder: (context, close) => ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 500),
      child: SingleChildScrollView(
        child: _DockSlotEditPopoverBody(
          ref: ref,
          surfaceId: surfaceId,
          kind: kind,
          itemId: itemId,
          onClose: close,
        ),
      ),
    ),
  );
}

class _DockSlotEditPopoverBody extends ConsumerStatefulWidget {
  const _DockSlotEditPopoverBody({
    required this.ref,
    required this.surfaceId,
    required this.kind,
    required this.itemId,
    required this.onClose,
  });

  final WidgetRef ref;
  final String surfaceId;
  final DockEditSlotKind kind;
  final String itemId;
  final VoidCallback onClose;

  @override
  ConsumerState<_DockSlotEditPopoverBody> createState() =>
      _DockSlotEditPopoverBodyState();
}

class _DockSlotEditPopoverBodyState
    extends ConsumerState<_DockSlotEditPopoverBody> {
  final TextEditingController _groupNameCtrl = TextEditingController();
  String? _seededGroupNameForId;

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
    _groupNameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final settings =
        ref.watch(dockSettingsProvider).value ?? DockSettings.defaults;
    final controller = ref.read(dockSettingsProvider.notifier);
    final isPrimary = isPrimaryDockSurfaceId(widget.surfaceId);
    final embedded = readDockEmbeddedWidgetIds(widget.surfaceId, settings);

    DockAppGroup? activeGroup;
    if (widget.kind == DockEditSlotKind.appGroup) {
      for (final g in settings.appGroups) {
        if (g.id == widget.itemId) {
          activeGroup = g;
          break;
        }
      }
      if (activeGroup != null && _seededGroupNameForId != activeGroup.id) {
        _seededGroupNameForId = activeGroup.id;
        _groupNameCtrl.text = activeGroup.name;
      }
    }

    final headerTitle = switch (widget.kind) {
      DockEditSlotKind.appGroup => activeGroup?.name ?? widget.itemId,
      DockEditSlotKind.embeddedWidget => dockWidgetLabel(
        widget.itemId,
        chinese: zh,
      ),
      DockEditSlotKind.launcher => zh ? '启动台' : 'Launcher',
      DockEditSlotKind.trash => zh ? '废纸篓' : 'Trash',
      DockEditSlotKind.folder => widget.itemId.split('/').last,
      DockEditSlotKind.file => widget.itemId.split('/').last,
      _ => widget.itemId,
    };

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.dock_rounded, size: 16, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  headerTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitSettingsType.rowLabel(
                    context,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              KitSettingsButton(
                label: zh ? '完成' : 'Done',
                primary: true,
                onTap: () {
                  widget.onClose();
                  kitDesktopEditMode.value = false;
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (isPrimary &&
              widget.kind == DockEditSlotKind.appGroup &&
              activeGroup != null)
            _buildGroupSection(context, zh, activeGroup, controller),
          if (widget.kind == DockEditSlotKind.app)
            _buildActionRow(
              zh ? '取消固定此应用' : 'Unpin from Dock',
              danger: true,
              onTap: () {
                final key = appIdentity(widget.itemId);
                DockPin? targetPin;
                for (final p in settings.pinned) {
                  if (appIdentity(p.appId) == key) {
                    targetPin = p;
                    break;
                  }
                }
                targetPin ??= DockPin(
                  id: widget.itemId,
                  appId: widget.itemId,
                  name: widget.itemId.split('.').last,
                );
                unawaited(
                  togglePinOnDockInstance(
                    ref,
                    widget.surfaceId,
                    targetPin,
                    pinned: false,
                  ),
                );
                widget.onClose();
              },
            )
          else if (widget.kind == DockEditSlotKind.embeddedWidget)
            _buildActionRow(
              zh ? '从程序坞移除此组件' : 'Remove Embedded Widget',
              danger: true,
              onTap: () {
                removeDockEmbeddedWidget(ref, widget.surfaceId, widget.itemId);
                widget.onClose();
              },
            )
          else if (isPrimary && widget.kind == DockEditSlotKind.folder)
            _buildActionRow(
              zh ? '移除文件夹快捷方式' : 'Remove Folder',
              danger: true,
              onTap: () {
                unawaited(controller.removeFolder(widget.itemId));
                widget.onClose();
              },
            )
          else if (isPrimary && widget.kind == DockEditSlotKind.file)
            _buildActionRow(
              zh ? '移除文件快捷方式' : 'Remove File',
              danger: true,
              onTap: () {
                unawaited(controller.removeFile(widget.itemId));
                widget.onClose();
              },
            )
          else if (isPrimary && widget.kind == DockEditSlotKind.shortcut)
            _buildActionRow(
              zh ? '移除快捷方式' : 'Remove Shortcut',
              danger: true,
              onTap: () {
                unawaited(controller.removeCustomShortcut(widget.itemId));
                widget.onClose();
              },
            ),
          KitSettingsSection(
            title: zh ? '程序坞外观与位置' : 'Dock Layout & Size',
            bottomGap: 8,
            children: <Widget>[
              KitSettingsSegmentedRow<DockPosition>(
                label: zh ? '停靠位置' : 'Edge',
                expanded: true,
                value: settings.position,
                options: <KitSegmentOption<DockPosition>>[
                  KitSegmentOption(
                    value: DockPosition.left,
                    label: zh ? '左' : 'Left',
                  ),
                  KitSegmentOption(
                    value: DockPosition.bottom,
                    label: zh ? '底' : 'Bottom',
                  ),
                  KitSegmentOption(
                    value: DockPosition.top,
                    label: zh ? '顶' : 'Top',
                  ),
                  KitSegmentOption(
                    value: DockPosition.right,
                    label: zh ? '右' : 'Right',
                  ),
                ],
                onChanged: (pos) => unawaited(
                  setDockInstancePosition(ref, widget.surfaceId, pos),
                ),
              ),
              KitSettingsSlider(
                label: zh ? '图标大小' : 'Icon Size',
                value: settings.iconSize,
                min: 28,
                max: 72,
                step: 2,
                text: (v) => '${v.round()} px',
                onChanged: (v) => unawaited(
                  setDockInstanceIconSize(ref, widget.surfaceId, v),
                ),
              ),
              KitSettingsSegmentedRow<DockVisibilityMode>(
                label: zh ? '自动隐藏' : 'Visibility',
                expanded: true,
                value: settings.visibility,
                options: <KitSegmentOption<DockVisibilityMode>>[
                  KitSegmentOption(
                    value: DockVisibilityMode.always,
                    label: zh ? '常驻' : 'Always',
                  ),
                  KitSegmentOption(
                    value: DockVisibilityMode.smart,
                    label: zh ? '智能' : 'Smart',
                  ),
                  KitSegmentOption(
                    value: DockVisibilityMode.persistent,
                    label: zh ? '自动隐藏' : 'Auto',
                  ),
                ],
                onChanged: (vis) => unawaited(
                  setDockInstanceAutoHide(ref, widget.surfaceId, vis),
                ),
              ),
            ],
          ),
          KitSettingsSection(
            title: zh ? '嵌入小组件' : 'Embedded Widgets',
            bottomGap: 8,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final wid in dockEmbeddableWidgetCatalog)
                      KitSettingsChip(
                        label: dockWidgetLabel(wid, chinese: zh),
                        selected: embedded.contains(wid),
                        onTap: () {
                          if (embedded.contains(wid)) {
                            removeDockEmbeddedWidget(
                              ref,
                              widget.surfaceId,
                              wid,
                            );
                          } else {
                            addDockEmbeddedWidget(ref, widget.surfaceId, wid);
                          }
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
          KitSettingsButton(
            label: zh ? '打开程序坞全部设置…' : 'Open Dock Settings…',
            onTap: () {
              widget.onClose();
              kitDesktopEditMode.value = false;
              showKitSettings(ref: ref, page: 'shell.dock', tab: 'content');
            },
          ),
        ],
      ),
    );
  }

  Widget _buildActionRow(
    String label, {
    required VoidCallback onTap,
    bool danger = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: KitSettingsButton(label: label, danger: danger, onTap: onTap),
  );

  Widget _buildGroupSection(
    BuildContext context,
    bool zh,
    DockAppGroup group,
    DockSettingsController controller,
  ) {
    return KitSettingsSection(
      title: zh ? '编辑应用分组' : 'Edit App Folder',
      bottomGap: 8,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: KitSettingsTextField(
                  controller: _groupNameCtrl,
                  hint: zh ? '分组名称' : 'Folder name',
                  maxLength: 40,
                  onSubmitted: () {
                    final nextName = _groupNameCtrl.text.trim();
                    if (nextName.isNotEmpty) {
                      unawaited(
                        controller.upsertAppGroup(
                          group.copyWith(name: nextName),
                        ),
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 6),
              KitSettingsButton(
                label: zh ? '重命名' : 'Rename',
                onTap: () {
                  final nextName = _groupNameCtrl.text.trim();
                  if (nextName.isNotEmpty) {
                    unawaited(
                      controller.upsertAppGroup(group.copyWith(name: nextName)),
                    );
                  }
                },
              ),
            ],
          ),
        ),
        for (final appId in group.appIds)
          KitSettingsRow(
            label: appId,
            trailing: KitSettingsButton(
              label: zh ? '移出' : 'Remove',
              onTap: () =>
                  unawaited(controller.removeAppFromGroup(group.id, appId)),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: KitSettingsButton(
                  label: zh ? '解散并恢复图标' : 'Ungroup Folder',
                  onTap: () {
                    final curPins =
                        ref.read(dockSettingsProvider).value?.pinned ??
                        const <DockPin>[];
                    final names = <String, String>{
                      for (final p in curPins) p.appId: p.name,
                    };
                    unawaited(
                      controller.replaceSettings(
                        (cur) => dissolveDockAppGroupToPins(
                          cur,
                          group.id,
                          namesByAppId: names,
                        ),
                      ),
                    );
                    widget.onClose();
                  },
                ),
              ),
              const SizedBox(width: 8),
              KitSettingsButton(
                label: zh ? '删除分组' : 'Delete',
                danger: true,
                onTap: () {
                  unawaited(controller.removeAppGroup(group.id));
                  widget.onClose();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
