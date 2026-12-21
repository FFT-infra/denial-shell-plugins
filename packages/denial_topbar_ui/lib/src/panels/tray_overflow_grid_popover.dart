/// Authentic Windows 11 3-4 column frosted Fluent tray overflow grid popover
/// with bidirectional drag-and-drop between the overflow grid and the visible
/// bar / taskbar tray strip.
library;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellSurfaceRuntime;
import 'package:denial_services/tray_names.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart' show Tooltip;
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_menu.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../l10n.dart';
import '../tray_fold_bar.dart';
import 'tray_motion_widgets.dart';

/// Shared payload carried by bidirectional tray drag gestures between
/// [TrayOverflowGridPopover] and [TrayFoldBar].
class TrayOverflowDragItem {
  const TrayOverflowDragItem({
    required this.key,
    required this.title,
    required this.fromOverflow,
    this.sniId,
  });

  final String key;
  final String title;

  /// `true` when dragged out of the overflow grid toward the visible bar;
  /// `false` when dragged from the visible bar toward the overflow trigger/grid.
  final bool fromOverflow;
  final String? sniId;
}

/// Active tray overflow drag session observed by [TrayFoldBar] so drop zones
/// and the `^` trigger light up immediately across overlays.
final ValueNotifier<TrayOverflowDragItem?> activeTrayOverflowDrag =
    ValueNotifier<TrayOverflowDragItem?>(null);

/// One tile entry displayed inside [TrayOverflowGridPopover].
class TrayOverflowTileEntry {
  const TrayOverflowTileEntry({
    required this.key,
    required this.instanceId,
    required this.title,
    required this.tier,
    required this.iconBuilder,
    this.sniId,
    this.isStatusItem = false,
  });

  final String key;
  final String instanceId;
  final String title;
  final TrayItemTier tier;
  final Widget Function(BuildContext context, double maxExtent) iconBuilder;
  final String? sniId;
  final bool isStatusItem;
}

/// Persists promoting a tray icon out of the overflow grid into the always-shown
/// bar strip (`TrayItemTier.shown`).
void persistPromoteTrayItemToBar(WidgetRef ref, String key) {
  final canonical = canonicalTrayItemKey(key);
  ref.read(barSettingsProvider.notifier).save((cur) {
    final update = promoteTrayItemToBar(
      key: canonical,
      order: cur.trayOrder,
      shown: cur.trayShown,
      hidden: cur.trayHidden.toSet(),
      alwaysHidden: cur.trayAlwaysHidden,
      never: cur.trayNever.toSet(),
    );
    return cur.withTrayRulesUpdate(update);
  });
}

/// Persists folding a visible tray icon into the overflow grid
/// (`TrayItemTier.hidden`).
void persistFoldTrayItemToOverflow(WidgetRef ref, String key) {
  final canonical = canonicalTrayItemKey(key);
  ref.read(barSettingsProvider.notifier).save((cur) {
    final update = foldTrayItemToOverflow(
      key: canonical,
      order: cur.trayOrder,
      shown: cur.trayShown,
      hidden: cur.trayHidden.toSet(),
      alwaysHidden: cur.trayAlwaysHidden,
      never: cur.trayNever.toSet(),
    );
    return cur.withTrayRulesUpdate(update);
  });
}

/// Compact frosted Fluent 3-4 column square-tile overflow grid matching
/// Windows 11's taskbar overflow popup, supporting:
/// - `36x36` rounded square hover cells with tooltips and native left/right-click
/// - Dragging a tile OUT of the grid to promote it to Always Visible on the bar
/// - Dragging a visible bar icon INTO the grid to fold it into overflow
/// - Dragging tiles over each other inside the grid to reorder
/// - Quick context menu (`Keep Shown` / `Hide` / `Never`) via Shift+Right-click
///   (or normal Right-click for built-in status tiles).
class TrayOverflowGridPopover extends ConsumerStatefulWidget {
  const TrayOverflowGridPopover({
    required this.services,
    required this.settings,
    required this.hiddenEntries,
    required this.alwaysHiddenEntries,
    required this.allOrder,
    required this.showAlwaysHidden,
    required this.onToggleAlwaysHidden,
    required this.onPauseAutoClose,
    required this.onResumeAutoClose,
    required this.onClose,
    required this.onOpenSettings,
    super.key,
  });

  final ShellServices services;
  final BarSettings settings;
  final List<TrayOverflowTileEntry> hiddenEntries;
  final List<TrayOverflowTileEntry> alwaysHiddenEntries;
  final List<String> allOrder;
  final bool showAlwaysHidden;
  final VoidCallback onToggleAlwaysHidden;
  final VoidCallback onPauseAutoClose;
  final VoidCallback onResumeAutoClose;
  final VoidCallback onClose;
  final VoidCallback onOpenSettings;

  @override
  ConsumerState<TrayOverflowGridPopover> createState() =>
      _TrayOverflowGridPopoverState();
}

class _TrayOverflowGridPopoverState
    extends ConsumerState<TrayOverflowGridPopover> {
  final GlobalKey _popoverBoxKey = GlobalKey();
  String? _hoveredDropTargetKey;

  Rect? _popoverGlobalRect() {
    final box =
        _popoverBoxKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _openQuickTierMenu(
    BuildContext context,
    TrayOverflowTileEntry entry,
    Offset globalPosition,
  ) {
    final canonical = canonicalTrayItemKey(entry.key);
    final nonCollapsible = isTrayNonCollapsibleKey(canonical);
    showBarMenu(
      ref: ref,
      panelId: 'tray-overflow-tile-menu',
      at: globalPosition,
      entries: (ctx) => <BarMenuEntry>[
        BarMenuHeader(entry.title),
        BarMenuItem(
          label: ctx.tr('Keep on Taskbar'),
          checked: entry.tier == TrayItemTier.shown,
          onSelected: () => persistPromoteTrayItemToBar(ref, canonical),
        ),
        if (!nonCollapsible) ...<BarMenuEntry>[
          BarMenuItem(
            label: ctx.tr('Move to Overflow'),
            checked:
                entry.tier == TrayItemTier.hidden ||
                entry.tier == TrayItemTier.auto,
            onSelected: () => persistFoldTrayItemToOverflow(ref, canonical),
          ),
          const BarMenuSeparator(),
          BarMenuItem(
            label: ctx.tr('Hide Icon'),
            checked: entry.tier == TrayItemTier.never,
            onSelected: () =>
                updateTrayItemTier(ref, key: canonical, tier: TrayItemTier.never),
          ),
        ],
      ],
    );
  }

  void _reorderTileOnto(
    TrayOverflowDragItem dragged,
    TrayOverflowTileEntry target,
    List<TrayOverflowTileEntry> visibleTiles,
  ) {
    if (dragged.key == target.key) return;
    final targetGlobal = widget.allOrder.indexOf(target.key);
    final idx = targetGlobal < 0 ? visibleTiles.length : targetGlobal;
    updateTrayOrder(
      ref,
      key: dragged.key,
      targetIndex: idx,
      targetTier: dragged.fromOverflow ? target.tier : TrayItemTier.hidden,
      currentKeys: widget.allOrder,
    );
  }

  Widget _buildGridTile(
    BuildContext context, {
    required TrayOverflowTileEntry entry,
    required int index,
    required List<TrayOverflowTileEntry> combined,
    required double tileSize,
    required bool stagger,
    required bool dark,
    required Color ink,
    required Color accent,
    required KitStyle style,
  }) {
    final arranging = shellSurfaceRuntime.trayState().arrangeMode;
    final payload = TrayOverflowDragItem(
      key: entry.key,
      title: entry.title,
      fromOverflow: true,
      sniId: entry.sniId,
    );
    final isDropHover = _hoveredDropTargetKey == entry.instanceId;

    Widget buildSlot({required bool elevated}) => TrayInteractiveSlot(
      width: tileSize,
      height: tileSize,
      alignment: Alignment.center,
      radius: style.corner(6),
      baseColor: elevated
          ? (dark
                ? const Color(0xee2c2c2c)
                : const Color(0xf0ffffff))
          : const Color(0x00000000),
      hoverColor: ink.withValues(alpha: dark ? 0.10 : 0.065),
      pressColor: ink.withValues(alpha: dark ? 0.15 : 0.11),
      borderColor: elevated
          ? accent.withValues(alpha: 0.72)
          : (arranging ? accent.withValues(alpha: 0.42) : null),
      highlightBorderColor: accent,
      highlighted: isDropHover,
      hoverScale: 1.03,
      pressScale: 0.94,
      child: entry.iconBuilder(context, 20),
    );

    final interactive = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        widget.onResumeAutoClose();
        if (event.kind == PointerDeviceKind.mouse &&
            (event.buttons & kSecondaryMouseButton) != 0) {
          if (entry.isStatusItem || HardwareKeyboard.instance.isShiftPressed) {
            _openQuickTierMenu(context, entry, event.position);
          }
          return;
        }
        if ((event.buttons & kPrimaryMouseButton) != 0 &&
            widget.settings.trayTempShowSeconds > 0) {
          trayUsage.record(entry.key);
        }
      },
      child: Tooltip(
        message: entry.title,
        waitDuration: const Duration(milliseconds: 450),
        child: buildSlot(elevated: false),
      ),
    );

    final draggable = Draggable<TrayOverflowDragItem>(
      data: payload,
      maxSimultaneousDrags: 1,
      feedback: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(style.corner(6)),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x40000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: buildSlot(elevated: true),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.28, child: buildSlot(elevated: false)),
      onDragStarted: () {
        widget.onPauseAutoClose();
        activeTrayOverflowDrag.value = payload;
      },
      onDragEnd: (details) {
        if (activeTrayOverflowDrag.value?.key == payload.key) {
          activeTrayOverflowDrag.value = null;
        }
        widget.onResumeAutoClose();
        if (details.wasAccepted) return;
        final rect = _popoverGlobalRect();
        final releaseCenter =
            details.offset + Offset(tileSize / 2, tileSize / 2);
        if (rect != null && !rect.inflate(14).contains(releaseCenter)) {
          persistPromoteTrayItemToBar(ref, entry.key);
        }
      },
      child: interactive,
    );

    final tile = DragTarget<TrayOverflowDragItem>(
      onWillAcceptWithDetails: (details) =>
          details.data.key != entry.key &&
          !isTrayNonCollapsibleKey(details.data.key),
      onMove: (_) {
        if (_hoveredDropTargetKey != entry.instanceId) {
          setState(() => _hoveredDropTargetKey = entry.instanceId);
        }
      },
      onLeave: (_) {
        if (_hoveredDropTargetKey == entry.instanceId) {
          setState(() => _hoveredDropTargetKey = null);
        }
      },
      onAcceptWithDetails: (details) {
        setState(() => _hoveredDropTargetKey = null);
        _reorderTileOnto(details.data, entry, combined);
      },
      builder: (_, _, _) => draggable,
    );

    if (!stagger) return tile;
    return TrayStaggerReveal(
      axis: Axis.vertical,
      index: index,
      stepMs: 10,
      maxDelayMs: 60,
      slideOffset: 3.0,
      child: tile,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final density = style.density.clamp(0.85, 1.25);

    final hidden = widget.hiddenEntries;
    final alwaysHidden = widget.alwaysHiddenEntries;
    final combined = <TrayOverflowTileEntry>[
      ...hidden,
      if (widget.showAlwaysHidden) ...alwaysHidden,
    ];
    final showFooter = alwaysHidden.isNotEmpty;
    final metrics = TrayOverflowGridMetrics.compute(
      itemCount: hidden.length,
      density: density,
      hasFooterControls: showFooter,
    );

    return DragTarget<TrayOverflowDragItem>(
      onWillAcceptWithDetails: (details) =>
          !details.data.fromOverflow &&
          !isTrayNonCollapsibleKey(details.data.key),
      onAcceptWithDetails: (details) =>
          persistFoldTrayItemToOverflow(ref, details.data.key),
      builder: (context, candidateData, _) {
        final receivingFromBar = candidateData.isNotEmpty;
        return KeyedSubtree(
          key: _popoverBoxKey,
          child: AnimatedContainer(
            duration: KitMotion.duration(context, KitMotion.tap),
            curve: KitMotion.outCubic,
            padding: EdgeInsets.all(metrics.padding),
            decoration: receivingFromBar
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(style.corner(8)),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.72),
                      width: 1.25,
                    ),
                    color: accent.withValues(alpha: dark ? 0.12 : 0.08),
                  )
                : null,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (hidden.isEmpty && alwaysHidden.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    child: Text(
                      context.tr(
                        receivingFromBar
                            ? 'Release to move to overflow'
                            : 'No folded tray icons.',
                      ),
                      textAlign: TextAlign.center,
                      style: BarType.caption.copyWith(
                        fontSize: 11.5,
                        color: receivingFromBar
                            ? accent
                            : theme.colors.textTertiary,
                      ),
                    ),
                  )
                else ...<Widget>[
                  if (hidden.isNotEmpty)
                    Wrap(
                      spacing: metrics.gap,
                      runSpacing: metrics.gap,
                      alignment: WrapAlignment.start,
                      children: <Widget>[
                        for (var i = 0; i < hidden.length; i++)
                          _buildGridTile(
                            context,
                            entry: hidden[i],
                            index: i,
                            combined: combined,
                            tileSize: metrics.cellSize,
                            stagger: true,
                            dark: dark,
                            ink: ink,
                            accent: accent,
                            style: style,
                          ),
                      ],
                    ),
                  if (alwaysHidden.isNotEmpty)
                    TraySpringReveal(
                      expanded: widget.showAlwaysHidden,
                      axis: Axis.vertical,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          if (hidden.isNotEmpty) ...<Widget>[
                            SizedBox(height: 8 * density),
                            Container(
                              height: 1,
                              color: ink.withValues(alpha: 0.10),
                            ),
                            SizedBox(height: 6 * density),
                          ],
                          Wrap(
                            spacing: metrics.gap,
                            runSpacing: metrics.gap,
                            children: <Widget>[
                              for (var j = 0; j < alwaysHidden.length; j++)
                                _buildGridTile(
                                  context,
                                  entry: alwaysHidden[j],
                                  index: hidden.length + j,
                                  combined: combined,
                                  tileSize: metrics.cellSize,
                                  stagger: false,
                                  dark: dark,
                                  ink: ink,
                                  accent: accent,
                                  style: style,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
                if (receivingFromBar &&
                    (hidden.isNotEmpty || alwaysHidden.isNotEmpty)) ...<Widget>[
                  SizedBox(height: 6 * density),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: dark ? 0.22 : 0.14),
                      borderRadius: BorderRadius.circular(style.corner(5)),
                    ),
                    child: Text(
                      context.tr('Release to move to overflow'),
                      textAlign: TextAlign.center,
                      style: BarType.caption.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                  ),
                ],
                if (showFooter) ...<Widget>[
                  SizedBox(height: 6 * density),
                  Row(
                    children: <Widget>[
                      TrayActionChip(
                        onTap: widget.onToggleAlwaysHidden,
                        active: widget.showAlwaysHidden,
                        radius: style.corner(6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        fillColor: ink.withValues(alpha: 0.06),
                        hoverFillColor: ink.withValues(alpha: 0.12),
                        pressFillColor: ink.withValues(alpha: 0.17),
                        activeFillColor: accent.withValues(alpha: 0.18),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              widget.showAlwaysHidden
                                  ? BarIcons.chevronLeft2
                                  : BarIcons.eyeSlash,
                              size: 11,
                              color: widget.showAlwaysHidden
                                  ? accent
                                  : theme.colors.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${alwaysHidden.length}',
                              style: BarType.caption.copyWith(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: widget.showAlwaysHidden
                                    ? accent
                                    : theme.colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      TrayActionChip(
                        tooltip: context.tr('Tray Settings…'),
                        onTap: widget.onOpenSettings,
                        width: 24,
                        height: 24,
                        radius: style.corner(6),
                        fillColor: ink.withValues(alpha: 0.05),
                        hoverFillColor: ink.withValues(alpha: 0.12),
                        pressFillColor: ink.withValues(alpha: 0.18),
                        child: Icon(
                          BarIcons.gear,
                          size: 12.5,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
