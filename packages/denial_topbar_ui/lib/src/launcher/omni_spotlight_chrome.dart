import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../surface/declarative_panel_geometry.dart'
    show DeclarativePanelDragZone, DeclarativePanelGeometryController;
import 'omni_launcher_cards.dart' show buildOmniEntryArtwork;
import 'omni_launcher_models.dart';
import 'omni_launcher_preview.dart';
import 'omni_launcher_sources.dart';
import 'omni_spotlight_field.dart';
import 'omni_spotlight_grids.dart';
import 'omni_spotlight_logic.dart';
import 'omni_spotlight_motion.dart';
import 'omni_spotlight_prefs.dart';
import 'omni_spotlight_quick_look.dart';
import 'omni_spotlight_rows.dart';

/// Top 56px Spotlight header bar matching native macOS 26:
/// - Neutral monochrome leading icon (click clears active scope).
/// - Search input with flush inline completion + action verb pill (`— 打开`).
/// - Crisp 28px opaque selected-entry icon on the right (syncs live with
///   arrow navigation in both Grid and List views).
/// - Clean `...` overflow button for View mode / Quick Look / Actions / Settings.
class OmniSpotlightHeaderBar extends StatelessWidget {
  const OmniSpotlightHeaderBar({
    required this.fieldHeight,
    required this.theme,
    required this.accent,
    required this.dark,
    required this.services,
    required this.leadingMode,
    required this.canClearScope,
    required this.onClearScope,
    required this.controller,
    required this.focusNode,
    required this.placeholder,
    required this.ghost,
    required this.ghostActionHint,
    required this.onKey,
    required this.onSubmit,
    required this.selectedIconEntry,
    required this.showMoreButton,
    required this.moreMenuOpen,
    required this.onToggleMoreMenu,
    this.onInterceptPlainSpace,
    this.dragController,
    this.onResetPosition,
    super.key,
  });

  final double fieldHeight;
  final ShellThemeData theme;
  final Color accent;
  final bool dark;
  final ShellServices services;
  final OmniLauncherMode leadingMode;
  final bool canClearScope;
  final VoidCallback onClearScope;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final String ghost;
  final String ghostActionHint;
  final FocusOnKeyEventCallback onKey;
  final VoidCallback onSubmit;
  final OmniLauncherEntry? selectedIconEntry;
  final bool showMoreButton;
  final bool moreMenuOpen;
  final VoidCallback onToggleMoreMenu;
  final bool Function()? onInterceptPlainSpace;
  final DeclarativePanelGeometryController? dragController;
  final VoidCallback? onResetPosition;

  @override
  Widget build(BuildContext context) {
    Widget wrapDrag(Widget child) {
      if (dragController == null) return child;
      return DeclarativePanelDragZone(
        controller: dragController,
        onResetPosition: onResetPosition,
        child: child,
      );
    }

    return SizedBox(
      height: fieldHeight,
      child: Row(
        children: <Widget>[
          wrapDrag(
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(width: 21),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: canClearScope ? onClearScope : null,
                  onDoubleTap: onResetPosition,
                  child: OmniSpotlightScopeGlyph(
                    mode: leadingMode,
                    size: 23,
                    color: theme.colors.textSecondary,
                  ),
                ),
                const SizedBox(width: 15),
              ],
            ),
          ),
          Expanded(
            child: OmniSpotlightField(
              controller: controller,
              focusNode: focusNode,
              placeholder: placeholder,
              ghostCompletion: ghost,
              ghostActionHint: ghostActionHint,
              onKey: onKey,
              onSubmit: onSubmit,
              rowHeight: fieldHeight,
              onInterceptPlainSpace: onInterceptPlainSpace,
              dragController: dragController,
            ),
          ),
          if (selectedIconEntry != null)
            wrapDrag(
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: const Color(0xFF000000).withValues(alpha: 0.14),
                        blurRadius: 6,
                        offset: const Offset(0, 1.5),
                      ),
                    ],
                  ),
                  child: buildOmniEntryArtwork(
                    context: context,
                    entry: selectedIconEntry!,
                    services: services,
                    accent: accent,
                    dark: dark,
                    size: 28,
                  ),
                ),
              ),
            ),
          if (showMoreButton)
            Padding(
              padding: const EdgeInsets.only(left: 10, right: 16),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  KitHaptics.tick();
                  onToggleMoreMenu();
                },
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: moreMenuOpen
                        ? (dark
                              ? const Color(0xFFFFFFFF).withValues(alpha: 0.14)
                              : const Color(0xFF000000).withValues(alpha: 0.08))
                        : const Color(0x00000000),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.more_horiz_rounded,
                    size: 20,
                    color: theme.colors.textSecondary,
                  ),
                ),
              ),
            )
          else
            wrapDrag(const SizedBox(width: 20, height: double.infinity)),
        ],
      ),
    );
  }
}

/// Compact macOS-style inline options menu opened from the header `...` button.
class OmniSpotlightMoreMenu extends StatelessWidget {
  const OmniSpotlightMoreMenu({
    required this.zh,
    required this.showAppViewToggle,
    required this.isAppGrid,
    required this.canPreview,
    required this.previewOpen,
    required this.canOpenActions,
    required this.onToggleAppView,
    required this.onTogglePreview,
    required this.onOpenActions,
    required this.onOpenSettings,
    super.key,
  });

  final bool zh;
  final bool showAppViewToggle;
  final bool isAppGrid;
  final bool canPreview;
  final bool previewOpen;
  final bool canOpenActions;
  final VoidCallback onToggleAppView;
  final VoidCallback onTogglePreview;
  final VoidCallback onOpenActions;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final bg = dark
        ? const Color(0xFF262830).withValues(alpha: 0.96)
        : const Color(0xFFFCFCFE).withValues(alpha: 0.96);

    return Container(
      width: 210,
      padding: const EdgeInsets.all(6),
      decoration: ShapeDecoration(
        color: bg,
        shape: ContinuousCorners(
          radius: style.corner(14),
          side: BorderSide(
            color: (dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000))
                .withValues(alpha: dark ? 0.14 : 0.10),
            width: 0.75,
          ),
        ),
        shadows: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF000000).withValues(alpha: dark ? 0.42 : 0.16),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (showAppViewToggle)
            _MoreMenuItem(
              icon: isAppGrid
                  ? Icons.view_list_rounded
                  : Icons.grid_view_rounded,
              label: isAppGrid
                  ? (zh ? '切换为列表视图' : 'Show as List')
                  : (zh ? '切换为图标网格' : 'Show as Grid'),
              onTap: onToggleAppView,
            ),
          if (canPreview)
            _MoreMenuItem(
              icon: previewOpen
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              label: previewOpen
                  ? (zh ? '关闭快速预览' : 'Hide Quick Look')
                  : (zh ? '快速预览' : 'Quick Look'),
              hint: 'Space',
              onTap: onTogglePreview,
            ),
          if (canOpenActions)
            _MoreMenuItem(
              icon: Icons.bolt_rounded,
              label: zh ? '查看操作' : 'Show Actions',
              hint: 'Tab',
              onTap: onOpenActions,
            ),
          if (onOpenSettings != null) ...<Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: SizedBox(
                height: 1,
                child: ColoredBox(color: theme.colors.hairline),
              ),
            ),
            _MoreMenuItem(
              icon: Icons.tune_rounded,
              label: zh ? 'Spotlight 设置...' : 'Spotlight Settings...',
              onTap: onOpenSettings!,
            ),
          ],
        ],
      ),
    );
  }
}

class _MoreMenuItem extends StatefulWidget {
  const _MoreMenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.hint = '',
  });

  final IconData icon;
  final String label;
  final String hint;
  final VoidCallback onTap;

  @override
  State<_MoreMenuItem> createState() => _MoreMenuItemState();
}

class _MoreMenuItemState extends State<_MoreMenuItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = _hovered ? const Color(0xFFFFFFFF) : theme.colors.textPrimary;
    final muted = _hovered
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.80)
        : theme.colors.textTertiary;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          KitHaptics.tick();
          widget.onTap();
        },
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: ShapeDecoration(
            color: _hovered ? accent : const Color(0x00000000),
            shape: ContinuousCorners(radius: style.corner(8)),
          ),
          child: Row(
            children: <Widget>[
              Icon(widget.icon, size: 15, color: ink),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OmniSpotType.detail(context).copyWith(
                    fontSize: 13,
                    color: ink,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
              if (widget.hint.isNotEmpty) ...<Widget>[
                const SizedBox(width: 8),
                Text(
                  widget.hint,
                  style: OmniSpotType.detail(
                    context,
                  ).copyWith(fontSize: 11, color: muted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Expanded Spotlight panel body (optional top hairline, category/filter pills,
/// sequential main pane or Quick Look split pane, and optional contextual footer).
class OmniSpotlightExpandedPanel extends StatelessWidget {
  const OmniSpotlightExpandedPanel({
    required this.zh,
    required this.theme,
    required this.scrollController,
    required this.maxListHeight,
    required this.showTopHairline,
    required this.fixedCanvasHeight,
    required this.showPreview,
    this.showGridQuickLook = false,
    this.splitRatio = 0.52,
    this.onSplitRatioChanged,
    this.selectedIndex = 0,
    this.totalCount = 0,
    this.onStepQuickLook,
    this.onCloseQuickLook,
    required this.showAppCategories,
    required this.appCategory,
    required this.availableAppCategories,
    required this.onSelectAppCategory,
    required this.showFileFilters,
    required this.fileFilter,
    required this.availableFileFilters,
    required this.onSelectFileFilter,
    required this.showGlobalFilters,
    required this.globalFilter,
    required this.availableGlobalModes,
    required this.onSelectGlobalFilter,
    required this.paneModeKey,
    required this.mainPane,
    required this.services,
    required this.selectedEntry,
    required this.filePreview,
    required this.onActivateEntry,
    required this.onCopyEntry,
    required this.onToggleDockPin,
    required this.showFooter,
    required this.inActionsMenu,
    required this.holdingModifier,
    required this.armedActionLabel,
    required this.primaryLabel,
    required this.canReveal,
    required this.hasResults,
    super.key,
  });

  final bool zh;
  final ShellThemeData theme;
  final ScrollController scrollController;
  final double maxListHeight;
  final bool showTopHairline;
  final bool fixedCanvasHeight;
  final bool showPreview;
  final bool showGridQuickLook;
  final double splitRatio;
  final ValueChanged<double>? onSplitRatioChanged;
  final int selectedIndex;
  final int totalCount;
  final ValueChanged<int>? onStepQuickLook;
  final VoidCallback? onCloseQuickLook;
  final bool showAppCategories;
  final String appCategory;
  final Set<String> availableAppCategories;
  final ValueChanged<String> onSelectAppCategory;
  final bool showFileFilters;
  final String fileFilter;
  final List<String> availableFileFilters;
  final ValueChanged<String> onSelectFileFilter;
  final bool showGlobalFilters;
  final OmniLauncherMode? globalFilter;
  final List<OmniLauncherMode> availableGlobalModes;
  final ValueChanged<OmniLauncherMode?> onSelectGlobalFilter;
  final String paneModeKey;
  final Widget mainPane;
  final ShellServices services;
  final OmniLauncherEntry? selectedEntry;
  final OmniFilePreviewData? filePreview;
  final ValueChanged<OmniLauncherEntry> onActivateEntry;
  final ValueChanged<OmniLauncherEntry> onCopyEntry;
  final Future<void> Function(OmniLauncherEntry entry) onToggleDockPin;
  final bool showFooter;
  final bool inActionsMenu;
  final bool holdingModifier;
  final String? armedActionLabel;
  final String primaryLabel;
  final bool canReveal;
  final bool hasResults;

  @override
  Widget build(BuildContext context) {
    final animatedMain = OmniSpotlightScrollFade(
      controller: scrollController,
      child: OmniSpotlightSequentialPane(
        paneKey: paneModeKey,
        child: mainPane,
      ),
    );
    Widget buildBody({required bool fillExpanded, required double? splitH}) {
      if (showPreview && !showGridQuickLook) {
        final previewHeroH = ((splitH ?? maxListHeight) * 0.48)
            .clamp(160.0, 340.0);
        return OmniSpotlightResizableSplit(
          height: fillExpanded ? null : maxListHeight,
          splitRatio: splitRatio,
          onSplitRatioChanged: onSplitRatioChanged,
          left: animatedMain,
          right: OmniLauncherPreviewPane(
            entry: selectedEntry,
            services: services,
            filePreview: filePreview,
            frameless: true,
            heroMaxHeight: previewHeroH,
            onActivate: () {
              if (selectedEntry != null) onActivateEntry(selectedEntry!);
            },
            onCopy: () {
              if (selectedEntry != null) onCopyEntry(selectedEntry!);
            },
            onToggleDockPin: selectedEntry?.supportsDockPin == true
                ? () => unawaited(onToggleDockPin(selectedEntry!))
                : null,
          ),
        );
      }
      if (showGridQuickLook) {
        final overlayStack = Stack(
          fit: StackFit.expand,
          children: <Widget>[
            animatedMain,
            OmniSpotlightGridQuickLookOverlay(
              entry: selectedEntry,
              services: services,
              filePreview: filePreview,
              selectedIndex: selectedIndex,
              totalCount: totalCount,
              zh: zh,
              onActivate: () {
                if (selectedEntry != null) onActivateEntry(selectedEntry!);
              },
              onCopy: () {
                if (selectedEntry != null) onCopyEntry(selectedEntry!);
              },
              onToggleDockPin: onToggleDockPin,
              onStep: onStepQuickLook ?? (_) {},
              onClose: onCloseQuickLook ?? () {},
            ),
          ],
        );
        return fillExpanded
            ? overlayStack
            : SizedBox(height: maxListHeight, child: overlayStack);
      }
      if (fillExpanded) {
        return Align(
          alignment: Alignment.topCenter,
          child: animatedMain,
        );
      }
      return animatedMain;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final fillExpanded =
            constraints.hasTightHeight ||
            (fixedCanvasHeight &&
                constraints.hasBoundedHeight &&
                constraints.maxHeight.isFinite);
        final bodyContent = buildBody(
          fillExpanded: fillExpanded,
          splitH: fillExpanded ? constraints.maxHeight : maxListHeight,
        );
        return Column(
          mainAxisSize: fillExpanded ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (showTopHairline) const OmniSpotlightHairline(),
            if (showAppCategories)
              OmniSpotlightAppCategoryBar(
                activeCategory: appCategory,
                availableCategories: availableAppCategories,
                zh: zh,
                onSelect: onSelectAppCategory,
              ),
            if (showFileFilters)
              OmniSpotlightFileFilterBar(
                activeFilter: fileFilter,
                availableFilters: availableFileFilters,
                zh: zh,
                onSelect: onSelectFileFilter,
              ),
            if (showGlobalFilters)
              OmniSpotlightGlobalFilterBar(
                activeModeFilter: globalFilter,
                availableModes: availableGlobalModes,
                zh: zh,
                onSelect: onSelectGlobalFilter,
              ),
            if (fillExpanded)
              Expanded(child: bodyContent)
            else
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxListHeight),
                  child: bodyContent,
                ),
              ),
            if (showFooter) ...<Widget>[
              const OmniSpotlightHairline(),
              OmniSpotlightFooter(
                zh: zh,
                inActionsMenu: inActionsMenu,
                previewOpen: showPreview,
                holdingModifier: holdingModifier,
                modifierPath: spotlightPathForEntry(selectedEntry),
                armedActionLabel: armedActionLabel,
                primaryLabel: primaryLabel,
                canReveal: canReveal,
                hasResults: hasResults,
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Unified Spotlight results list (Actions drawer, empty state, Calc hero, and
/// flat macOS 26 result rows with three-state focus and slim scrollbar).
class OmniSpotlightResultsPane extends StatelessWidget {
  const OmniSpotlightResultsPane({
    required this.controller,
    required this.services,
    required this.actionsFor,
    required this.actionsList,
    required this.actionIdx,
    required this.onPickAction,
    required this.onExecuteAction,
    required this.ordered,
    required this.sections,
    required this.safeIdx,
    required this.focusVisual,
    required this.searchingAsync,
    required this.zh,
    required this.rowKeyFor,
    required this.onSelectIndex,
    required this.onActivateEntry,
    required this.onHover,
    required this.onPress,
    required this.onQuickCopy,
    required this.onStartClipboardDrag,
    required this.instantSelection,
    super.key,
  });

  final ScrollController controller;
  final ShellServices services;
  final OmniLauncherEntry? actionsFor;
  final List<OmniItemAction> actionsList;
  final int actionIdx;
  final ValueChanged<int> onPickAction;
  final void Function(OmniLauncherEntry entry, OmniItemAction action)
  onExecuteAction;
  final List<OmniLauncherEntry> ordered;
  final List<OmniSpotlightSection> sections;
  final int safeIdx;
  final SpotlightFocusVisual focusVisual;
  final bool searchingAsync;
  final bool zh;
  final GlobalKey Function(int index) rowKeyFor;
  final ValueChanged<int> onSelectIndex;
  final ValueChanged<OmniLauncherEntry> onActivateEntry;
  final void Function(int index, Offset position) onHover;
  final void Function(int index, OmniLauncherEntry entry, {required bool touch})
  onPress;
  final ValueChanged<OmniLauncherEntry> onQuickCopy;
  final ValueChanged<int>? onStartClipboardDrag;
  final bool instantSelection;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    if (actionsFor != null) {
      return ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        shrinkWrap: true,
        children: <Widget>[
          OmniSpotlightSectionHeader(title: actionsFor!.title),
          for (var i = 0; i < actionsList.length; i++)
            OmniSpotlightActionRow(
              key: ValueKey<String>('spot_act:${actionsList[i].id}'),
              action: actionsList[i],
              hot: i == actionIdx,
              onPick: () => onPickAction(i),
              onActivate: () => onExecuteAction(actionsFor!, actionsList[i]),
            ),
        ],
      );
    }

    if (ordered.isEmpty) {
      return SizedBox(
        height: 56,
        child: Center(
          child: Text(
            searchingAsync
                ? (zh ? '正在搜索...' : 'Searching...')
                : (zh ? '没有结果' : 'No Results'),
            style: OmniSpotType.title(
              context,
            ).copyWith(color: theme.colors.textSecondary),
          ),
        ),
      );
    }

    final children = <Widget>[];
    for (final sec in sections) {
      if (sec.title.isNotEmpty) {
        children.add(
          OmniSpotlightSectionHeader(
            title: sec.title,
            showBottomRule:
                sec.id == 'suggested' || sec.id.startsWith('act_'),
          ),
        );
      }
      for (var j = 0; j < sec.entries.length; j++) {
        final idx = sec.startIndex + j;
        final item = sec.entries[j];
        final key = rowKeyFor(idx);
        final rowFocus = idx == safeIdx
            ? focusVisual
            : SpotlightFocusVisual.none;
        if (item.mode == OmniLauncherMode.calc) {
          children.add(
            KeyedSubtree(
              key: key,
              child: OmniSpotlightCalcHeroRow(
                entry: item,
                focusVisual: rowFocus,
                onSelect: () => onSelectIndex(idx),
                onActivate: () => onActivateEntry(item),
              ),
            ),
          );
        } else {
          children.add(
            KeyedSubtree(
              key: key,
              child: OmniSpotlightResultRow(
                entry: item,
                services: services,
                focusVisual: rowFocus,
                instantSelection: instantSelection,
                showTabBadge: true,
                zh: zh,
                trailingLabel: idx == safeIdx
                    ? spotlightTabHintLabel(item, zh: zh)
                    : '',
                onHover: (pos) => onHover(idx, pos),
                onPress: ({required touch}) => onPress(idx, item, touch: touch),
                onQuickCopy: item.mode == OmniLauncherMode.clipboard
                    ? () => onQuickCopy(item)
                    : null,
                onStartClipboardDrag:
                    item.clipboardId != null && onStartClipboardDrag != null
                    ? () => onStartClipboardDrag!(item.clipboardId!)
                    : null,
              ),
            ),
          );
        }
      }
    }

    final dark = theme.brightness == Brightness.dark;
    return RawScrollbar(
      controller: controller,
      thickness: 4.5,
      radius: const Radius.circular(3),
      mainAxisMargin: 8,
      crossAxisMargin: 5,
      thumbColor: (dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000))
          .withValues(alpha: dark ? 0.24 : 0.22),
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: SingleChildScrollView(
          controller: controller,
          padding: const EdgeInsets.only(top: 10, bottom: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

/// Header wrapper for Spotlight's Clipboard scope showing count + Clear All.
class OmniSpotlightClipboardPane extends StatelessWidget {
  const OmniSpotlightClipboardPane({
    required this.count,
    required this.zh,
    required this.accent,
    required this.child,
    super.key,
  });

  final int count;
  final bool zh;
  final Color accent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (count == 0) return child;
    final theme = context.shellTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 16, 4),
          child: Row(
            children: <Widget>[
              Text(
                zh ? '剪贴板历史 ($count)' : 'Clipboard History ($count)',
                style: OmniSpotType.section(
                  context,
                ).copyWith(color: theme.colors.textSecondary),
              ),
              const Spacer(),
              if (count > 0)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    KitHaptics.tick();
                    unawaited(
                      shellActions.dispatch(
                        const ShellActionEnvelope(id: 'clipboard.clear'),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    child: Text(
                      zh ? '清空全部' : 'Clear All',
                      style: OmniSpotType.detail(context).copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: accent,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Flexible(child: child),
      ],
    );
  }
}

({String primaryLabel, String? armedLabel, bool canReveal})
resolveSpotlightFooterMeta({
  required OmniLauncherEntry? actionsFor,
  required List<OmniItemAction> actionsList,
  required int actionIdx,
  required OmniLauncherEntry? selectedEntry,
  required String? armedActionId,
  required bool zh,
}) {
  final primaryAction = actionsFor != null && actionsList.isNotEmpty
      ? actionsList[actionIdx.clamp(0, actionsList.length - 1)]
      : (selectedEntry == null
            ? null
            : buildOmniItemActions(selectedEntry, zh: zh).firstOrNull);
  final armedLabel = armedActionId == null
      ? null
      : actionsList
            .where((a) => a.id == armedActionId)
            .map((a) => a.label)
            .firstOrNull;
  final canReveal =
      selectedEntry != null &&
      ((selectedEntry.filePath?.isNotEmpty ?? false) ||
          (selectedEntry.wallpaperPath?.isNotEmpty ?? false));
  return (
    primaryLabel: primaryAction?.label ?? '',
    armedLabel: armedLabel,
    canReveal: canReveal,
  );
}

({
  Color cardFill,
  double cardFloor,
  Color buttonFill,
  double bareFloor,
  Color? bareIconColor,
})
computeSpotlightGlassPalette({
  required ShellThemeData theme,
  required bool dark,
  required bool wallpaperDark,
  required bool listed,
  required SpotlightGlassTone glassTone,
}) {
  final glassBase = dark ? const Color(0xFF202126) : const Color(0xFFFFFFFF);
  final lightOverDarkWall =
      !dark && wallpaperDark && theme.backdropBlurEnabled;
  final double bareFloor;
  final double expandedFloor;
  if (!theme.backdropBlurEnabled) {
    bareFloor = 0.92;
    expandedFloor = 0.92;
  } else if (dark) {
    bareFloor = glassTone == SpotlightGlassTone.frosted ? 0.78 : 0.0;
    expandedFloor = glassTone == SpotlightGlassTone.frosted ? 0.82 : 0.0;
  } else {
    switch (glassTone) {
      case SpotlightGlassTone.system:
        bareFloor = 0.0;
        expandedFloor = 0.0;
      case SpotlightGlassTone.luminous:
        bareFloor = 0.62;
        expandedFloor = 0.74;
      case SpotlightGlassTone.frosted:
        bareFloor = 0.76;
        expandedFloor = 0.86;
    }
  }
  final cardFloor = listed ? expandedFloor : bareFloor;
  return (
    cardFill: glassBase.withValues(alpha: math.max(cardFloor, 0.24)),
    cardFloor: cardFloor,
    buttonFill: glassBase.withValues(alpha: math.max(bareFloor, 0.24)),
    bareFloor: bareFloor,
    bareIconColor: lightOverDarkWall ? theme.colors.textPrimary : null,
  );
}

Widget? buildSpotlightMoreMenu({
  required bool open,
  required bool zh,
  required OmniLauncherMode rawMode,
  required String appViewMode,
  required bool canPreview,
  required bool previewOpen,
  required bool canOpenActions,
  required VoidCallback onToggleAppView,
  required VoidCallback onTogglePreview,
  required VoidCallback onOpenActions,
  required VoidCallback? onOpenSettings,
}) {
  if (!open) return null;
  return OmniSpotlightMoreMenu(
    zh: zh,
    showAppViewToggle:
        rawMode == OmniLauncherMode.apps || rawMode == OmniLauncherMode.files,
    isAppGrid: appViewMode == 'grid',
    canPreview: canPreview,
    previewOpen: previewOpen,
    canOpenActions: canOpenActions,
    onToggleAppView: onToggleAppView,
    onTogglePreview: onTogglePreview,
    onOpenActions: onOpenActions,
    onOpenSettings: onOpenSettings,
  );
}

Widget buildSpotlightMainPane({
  required ScrollController controller,
  required ShellServices services,
  required bool showAppGrid,
  required bool showFileGrid,
  required bool hasQuery,
  required bool showSuggestedDivider,
  required int appGridColumns,
  required int fileGridColumns,
  required SpotlightFileGrouping fileGrouping,
  required bool fileLiveThumbnails,
  required bool fileTypeBadges,
  required OmniLauncherEntry? actionsFor,
  required List<OmniItemAction> actionsList,
  required int actionIdx,
  required ValueChanged<int> onPickAction,
  required void Function(OmniLauncherEntry entry, OmniItemAction action)
  onExecuteAction,
  required List<OmniLauncherEntry> ordered,
  required List<OmniSpotlightSection> sections,
  required int safeIdx,
  required SpotlightFocusVisual focusVisual,
  required bool searchingAsync,
  required bool zh,
  required GlobalKey Function(int index) rowKeyFor,
  required ValueChanged<int> onSelectIndex,
  required ValueChanged<OmniLauncherEntry> onActivateEntry,
  required void Function(int index, Offset position) onHover,
  required void Function(int index, OmniLauncherEntry entry, {required bool touch})
  onPress,
  required ValueChanged<OmniLauncherEntry> onQuickCopy,
  required ValueChanged<int>? onStartClipboardDrag,
  required bool instantSelection,
}) {
  if (showAppGrid) {
    return OmniSpotlightAppGridPane(
      controller: controller,
      entries: ordered,
      services: services,
      selectedIndex: safeIdx,
      focusVisual: focusVisual,
      columns: appGridColumns,
      showSuggestedDivider: showSuggestedDivider,
      rowKeyFor: rowKeyFor,
      onHover: onHover,
      onPress: onPress,
    );
  }
  if (showFileGrid) {
    return OmniSpotlightFilesGridPane(
      controller: controller,
      entries: ordered,
      selectedIndex: safeIdx,
      focusVisual: focusVisual,
      columns: fileGridColumns,
      hasQuery: hasQuery,
      grouping: fileGrouping,
      liveThumbnails: fileLiveThumbnails,
      showTypeBadges: fileTypeBadges,
      zh: zh,
      searchingAsync: searchingAsync,
      rowKeyFor: rowKeyFor,
      onHover: onHover,
      onPress: onPress,
    );
  }
  return OmniSpotlightResultsPane(
    controller: controller,
    services: services,
    actionsFor: actionsFor,
    actionsList: actionsList,
    actionIdx: actionIdx,
    onPickAction: onPickAction,
    onExecuteAction: onExecuteAction,
    ordered: ordered,
    sections: sections,
    safeIdx: safeIdx,
    focusVisual: focusVisual,
    searchingAsync: searchingAsync,
    zh: zh,
    rowKeyFor: rowKeyFor,
    onSelectIndex: onSelectIndex,
    onActivateEntry: onActivateEntry,
    onHover: onHover,
    onPress: onPress,
    onQuickCopy: onQuickCopy,
    onStartClipboardDrag: onStartClipboardDrag,
    instantSelection: instantSelection,
  );
}
