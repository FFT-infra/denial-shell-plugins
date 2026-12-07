import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_layer.dart' show KitCard;
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/platform.dart' show DenialBridge;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'bar_settings.dart';
import 'l10n.dart';
import 'workspace_overview_cards.dart';
import 'workspace_overview_layout.dart';

class WorkspaceDragState {
  WorkspaceDragState(this.window, this.at);

  final DenialWindow window;
  Offset at;
  int? target;
  Offset? point;
}

class WorkspaceMenuEntry {
  const WorkspaceMenuEntry({
    required this.label,
    this.icon,
    this.checked = false,
    this.enabled = true,
    this.destructive = false,
    this.onTap,
    this.submenu,
  }) : isSeparator = false;

  const WorkspaceMenuEntry.separator()
    : label = '',
      icon = null,
      checked = false,
      enabled = false,
      destructive = false,
      onTap = null,
      submenu = null,
      isSeparator = true;

  final String label;
  final IconData? icon;
  final bool checked;
  final bool enabled;
  final bool destructive;
  final VoidCallback? onTap;
  final List<WorkspaceMenuEntry>? submenu;
  final bool isSeparator;
}

class WorkspaceContextMenuData {
  WorkspaceContextMenuData({required this.anchor, required this.entries});

  final Offset anchor;
  final List<WorkspaceMenuEntry> entries;
}

List<WorkspaceMenuEntry> buildWindowOverviewMenuEntries(
  BuildContext context, {
  required DenialWindow window,
  required int count,
  required int monitorId,
  required BarSettings settings,
  required List<DisplayOutput> outputs,
  required DenialBridge bridge,
  required void Function(DenialWindow window, {bool close}) onRaise,
  required ValueChanged<DenialWindow> onCloseWindow,
}) {
  final moveWorkspaceEntries = <WorkspaceMenuEntry>[
    for (var ws = 1; ws <= count; ws++)
      WorkspaceMenuEntry(
        label: WorkspaceNames.formatCardTitle(
          ws,
          names: settings.workspaceNames,
          defaultPrefix: context.tr('Desktop'),
          style: settings.workspaceIndicatorStyle,
        ),
        checked: ws == window.workspaceId,
        enabled: ws != window.workspaceId,
        onTap: () => bridge.moveWindowToWorkspace(
          window,
          monitorId: monitorId,
          workspaceId: ws,
          follow: false,
        ),
      ),
  ];

  final moveOutputEntries = <WorkspaceMenuEntry>[
    for (final out in outputs)
      WorkspaceMenuEntry(
        label: out.name,
        checked: out.monitorId == window.monitorId,
        enabled: out.monitorId != window.monitorId,
        onTap: () => bridge.moveWindowToOutput(window, monitorId: out.monitorId),
      ),
  ];

  return <WorkspaceMenuEntry>[
    WorkspaceMenuEntry(
      label: context.tr('Focus'),
      icon: BarIcons.macwindow,
      onTap: () => onRaise(window, close: true),
    ),
    WorkspaceMenuEntry(
      label: context.tr('Focus & keep open'),
      icon: BarIcons.eyeSlash,
      onTap: () => onRaise(window, close: false),
    ),
    WorkspaceMenuEntry(
      label: window.minimized
          ? context.tr('Restore')
          : context.tr('Minimize'),
      icon: BarIcons.minus,
      onTap: () => bridge.minimizeWindow(window),
    ),
    if (count > 1)
      WorkspaceMenuEntry(
        label: context.tr('Move to Workspace'),
        icon: BarIcons.rectangleStack,
        submenu: moveWorkspaceEntries,
      ),
    if (outputs.length > 1)
      WorkspaceMenuEntry(
        label: context.tr('Move to Output'),
        icon: BarIcons.display,
        submenu: moveOutputEntries,
      ),
    const WorkspaceMenuEntry.separator(),
    WorkspaceMenuEntry(
      label: context.tr('Close'),
      icon: BarIcons.xmark,
      destructive: true,
      onTap: () => onCloseWindow(window),
    ),
  ];
}

List<WorkspaceMenuEntry> buildCardOverviewMenuEntries(
  BuildContext context, {
  required int space,
  required int count,
  required bool hasWindows,
  required BarSettings settings,
  required ValueChanged<int> onGo,
  required ValueChanged<int> onBeginRename,
  required void Function(int fromSpace, int toSpace) onMoveAllInSpace,
  required ValueChanged<int> onCloseAllInSpace,
  required ValueChanged<int> onRemoveSpecificWorkspace,
}) {
  final canRemoveEmpty = !hasWindows && count > minimumWorkspaceCount;
  final moveAllEntries = <WorkspaceMenuEntry>[
    for (var ws = 1; ws <= count; ws++)
      if (ws != space)
        WorkspaceMenuEntry(
          label: WorkspaceNames.formatCardTitle(
            ws,
            names: settings.workspaceNames,
            defaultPrefix: context.tr('Desktop'),
            style: settings.workspaceIndicatorStyle,
          ),
          onTap: () => onMoveAllInSpace(space, ws),
        ),
  ];

  return <WorkspaceMenuEntry>[
    WorkspaceMenuEntry(
      label: context.tr('Switch to Desktop'),
      icon: BarIcons.desktopcomputer,
      onTap: () => onGo(space),
    ),
    WorkspaceMenuEntry(
      label: context.tr('Rename…'),
      icon: BarIcons.paintbrushFill,
      onTap: () => onBeginRename(space),
    ),
    const WorkspaceMenuEntry.separator(),
    WorkspaceMenuEntry(
      label: context.tr('Move all windows to…'),
      icon: BarIcons.rectangleStack,
      enabled: hasWindows && moveAllEntries.isNotEmpty,
      submenu: moveAllEntries,
    ),
    WorkspaceMenuEntry(
      label: context.tr('Close all windows'),
      icon: BarIcons.xmarkCircleFill,
      enabled: hasWindows,
      destructive: true,
      onTap: () => onCloseAllInSpace(space),
    ),
    WorkspaceMenuEntry(
      label: context.tr('Remove empty space'),
      icon: BarIcons.trash,
      enabled: canRemoveEmpty,
      destructive: true,
      onTap: () => onRemoveSpecificWorkspace(space),
    ),
  ];
}

class WorkspaceOverviewContextMenuOverlay extends StatefulWidget {
  const WorkspaceOverviewContextMenuOverlay({
    required this.menu,
    required this.bounds,
    required this.onClose,
    super.key,
  });

  final WorkspaceContextMenuData menu;
  final Size bounds;
  final VoidCallback onClose;

  @override
  State<WorkspaceOverviewContextMenuOverlay> createState() =>
      _WorkspaceOverviewContextMenuOverlayState();
}

class _WorkspaceOverviewContextMenuOverlayState
    extends State<WorkspaceOverviewContextMenuOverlay> {
  int? _expandedSubmenu;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final entries = widget.menu.entries;
    const menuWidth = 204.0;
    const rowH = 27.0;
    const sepH = 9.0;
    final rawHeight = entries.fold<double>(
      10.0,
      (sum, e) => sum + (e.isSeparator ? sepH : rowH),
    );
    final maxH = math.max(80.0, widget.bounds.height - 12);
    final menuHeight = math.min(rawHeight, maxH);
    final left = widget.menu.anchor.dx
        .clamp(6.0, math.max(6.0, widget.bounds.width - menuWidth - 6))
        .toDouble();
    final top = widget.menu.anchor.dy
        .clamp(6.0, math.max(6.0, widget.bounds.height - menuHeight - 6))
        .toDouble();

    final subEntries = _expandedSubmenu != null
        ? entries[_expandedSubmenu!].submenu
        : null;

    Widget buildCard(
      List<WorkspaceMenuEntry> items,
      double cardWidth,
      double maxCardH,
    ) {
      return ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: cardWidth,
          maxWidth: cardWidth,
          maxHeight: maxCardH,
        ),
        child: KitCard(
          radius: style.corner(11),
          tier: KitTier.menu,
          elevation: 0.85,
          fill: theme.panelColor(theme.colors.surfaceContainer),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (var i = 0; i < items.length; i++)
                  if (items[i].isSeparator)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: SizedBox(
                        height: 1,
                        child: ColoredBox(color: theme.colors.hairline),
                      ),
                    )
                  else
                    WorkspaceContextMenuRow(
                      entry: items[i],
                      active: _expandedSubmenu == i && items == entries,
                      onHover: () {
                        if (items == entries) {
                          setState(() {
                            _expandedSubmenu =
                                items[i].submenu != null && items[i].enabled
                                ? i
                                : null;
                          });
                        }
                      },
                      onTap: () {
                        final item = items[i];
                        if (!item.enabled) return;
                        if (item.submenu != null) {
                          if (items == entries) {
                            setState(() {
                              _expandedSubmenu =
                                  _expandedSubmenu == i ? null : i;
                            });
                          }
                          return;
                        }
                        widget.onClose();
                        item.onTap?.call();
                      },
                    ),
              ],
            ),
          ),
        ),
      );
    }

    const subWidth = 176.0;
    final subRight = left + menuWidth + 4 + subWidth <= widget.bounds.width - 6;
    final subLeft = subRight
        ? left + menuWidth + 4
        : math.max(6.0, left - subWidth - 4);
    final subTop = _expandedSubmenu == null
        ? top
        : (top + _expandedSubmenu! * rowH)
              .clamp(6.0, math.max(6.0, widget.bounds.height - 140))
              .toDouble();

    return Positioned.fill(
      child: Stack(
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onClose,
            onSecondaryTap: widget.onClose,
            child: const SizedBox.expand(),
          ),
          Positioned(
            left: left,
            top: top,
            child: buildCard(entries, menuWidth, maxH),
          ),
          if (subEntries != null && subEntries.isNotEmpty)
            Positioned(
              left: subLeft,
              top: subTop,
              child: buildCard(
                subEntries,
                subWidth,
                math.max(80.0, widget.bounds.height - subTop - 6),
              ),
            ),
        ],
      ),
    );
  }
}

class WorkspaceContextMenuRow extends StatefulWidget {
  const WorkspaceContextMenuRow({
    required this.entry,
    required this.active,
    required this.onHover,
    required this.onTap,
    super.key,
  });

  final WorkspaceMenuEntry entry;
  final bool active;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  State<WorkspaceContextMenuRow> createState() =>
      _WorkspaceContextMenuRowState();
}

class _WorkspaceContextMenuRowState extends State<WorkspaceContextMenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final entry = widget.entry;
    final lit = (_hovered || widget.active) && entry.enabled;
    final row = style.menuRow(theme, hot: lit, enabled: entry.enabled);
    final ink = entry.destructive && entry.enabled
        ? (lit ? row.ink : macRed)
        : row.ink;
    return MouseRegion(
      cursor: entry.enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) {
        setState(() => _hovered = true);
        widget.onHover();
      },
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: entry.enabled ? widget.onTap : null,
        child: Container(
          height: 27,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: row.fill,
            borderRadius: BorderRadius.circular(style.corner(7)),
          ),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 16,
                child: entry.checked
                    ? BarGlyph(BarIcons.checkmark, size: 11, color: ink)
                    : (entry.icon != null
                          ? BarGlyph(entry.icon!, size: 13, color: ink)
                          : null),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  entry.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.menuRow.copyWith(fontSize: 12, color: ink),
                ),
              ),
              if (entry.submenu != null)
                BarGlyph(BarIcons.chevronRight, size: 11, color: row.dim),
            ],
          ),
        ),
      ),
    );
  }
}

class WorkspaceRenameOverlay extends StatelessWidget {
  const WorkspaceRenameOverlay({
    required this.space,
    required this.controller,
    required this.hasExisting,
    required this.onSave,
    required this.onClear,
    required this.onCancel,
    super.key,
  });

  final int space;
  final TextEditingController controller;
  final bool hasExisting;
  final VoidCallback onSave;
  final VoidCallback onClear;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onCancel,
        child: ColoredBox(
          color: const Color(0xff000000).withValues(alpha: 0.28),
          child: Center(
            child: GestureDetector(
              onTap: () {},
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: KitCard(
                  radius: style.corner(14),
                  elevation: 1.0,
                  tier: KitTier.popover,
                  fill: theme.panelColor(theme.colors.surfaceContainer),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Text(
                          context.tr('Rename Workspace'),
                          style: BarType.title.copyWith(
                            fontSize: 13.5,
                            color: theme.colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        KitSettingsTextField(
                          controller: controller,
                          hint: context.tr('Desktop {}', space),
                          onSubmitted: onSave,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: <Widget>[
                            if (hasExisting) ...<Widget>[
                              KitSettingsButton(
                                label: context.tr('Clear'),
                                onTap: onClear,
                              ),
                              const Spacer(),
                            ],
                            KitSettingsButton(
                              label: context.tr('Cancel'),
                              onTap: onCancel,
                            ),
                            const SizedBox(width: 6),
                            KitSettingsButton(
                              label: context.tr('Save'),
                              primary: true,
                              onTap: onSave,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Drag ghost preview following the pointer while dragging a window between
/// workspace cards.
class WorkspaceDragFloatingOverlay extends StatelessWidget {
  const WorkspaceDragFloatingOverlay({
    required this.services,
    required this.gridKey,
    required this.drag,
    required this.bounds,
    required this.grid,
    super.key,
  });

  final ShellServices services;
  final GlobalKey gridKey;
  final WorkspaceDragState? drag;
  final Rect bounds;
  final OverviewGrid grid;

  @override
  Widget build(BuildContext context) {
    final current = drag;
    final box = gridKey.currentContext?.findRenderObject();
    if (current == null || box is! RenderBox) {
      return const SizedBox.shrink();
    }
    final style = KitStyle.of(context);
    final at = box.globalToLocal(current.at);
    final size = mapWindowToCard(
      window: workspaceOvRect(current.window.presentationCoordinateRect),
      screen: workspaceOvRect(bounds),
      cardWidth: grid.cardWidth,
      cardHeight: grid.cardHeight,
    );
    return Positioned(
      left: at.dx - size.width / 2,
      top: at.dy - size.height / 2,
      width: size.width,
      height: size.height,
      child: IgnorePointer(
        child: WorkspaceWindowBlock(
          services: services,
          window: current.window,
          radius: style.corner(5),
          lifted: true,
        ),
      ),
    );
  }
}
