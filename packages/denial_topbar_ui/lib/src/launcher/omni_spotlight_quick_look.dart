import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_springs.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import '../surface/declarative_panel_geometry.dart';
import 'omni_launcher_models.dart';
import 'omni_launcher_preview.dart';
import 'omni_launcher_sources.dart';
import 'omni_spotlight_chrome.dart';
import 'omni_spotlight_grids.dart' show shellSpotlightAppCategories;
import 'omni_spotlight_logic.dart' show shellSpotlightHistory;
import 'omni_spotlight_prefs.dart';
import 'omni_spotlight_rows.dart' show OmniSpotlightFileFilterBar;

/// Draggable list/Quick Look split pane for Spotlight list views.
class OmniSpotlightResizableSplit extends StatefulWidget {
  const OmniSpotlightResizableSplit({
    this.height,
    required this.splitRatio,
    required this.onSplitRatioChanged,
    required this.left,
    required this.right,
    super.key,
  });

  final double? height;
  final double splitRatio;
  final ValueChanged<double>? onSplitRatioChanged;
  final Widget left;
  final Widget right;

  @override
  State<OmniSpotlightResizableSplit> createState() =>
      _OmniSpotlightResizableSplitState();
}

class _OmniSpotlightResizableSplitState
    extends State<OmniSpotlightResizableSplit> {
  bool _hovered = false;
  bool _dragging = false;
  double? _localRatio;

  @override
  void didUpdateWidget(covariant OmniSpotlightResizableSplit oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && oldWidget.splitRatio != widget.splitRatio) {
      _localRatio = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final ratio = (_localRatio ?? widget.splitRatio).clamp(0.35, 0.68);
    final Widget split = LayoutBuilder(
      builder: (context, constraints) {
        final totalW = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 780.0;
        const handleW = 10.0;
        final bodyW = (totalW - handleW).clamp(120.0, 2400.0).toDouble();
        final minLeft = bodyW < 360.0 ? bodyW * 0.42 : 160.0;
        final maxLeft = bodyW < 360.0 ? bodyW * 0.58 : bodyW - 180.0;
        final leftW = (bodyW * ratio).clamp(minLeft, maxLeft).toDouble();
        final rightW = bodyW - leftW;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(width: leftW, child: widget.left),
            MouseRegion(
              cursor: SystemMouseCursors.resizeLeftRight,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onDoubleTap: () {
                  setState(() => _localRatio = 0.52);
                  widget.onSplitRatioChanged?.call(0.52);
                },
                onHorizontalDragStart: (_) => setState(() => _dragging = true),
                onHorizontalDragUpdate: (d) {
                  final next = ((leftW + d.delta.dx) / bodyW)
                      .clamp(0.35, 0.68)
                      .toDouble();
                  setState(() => _localRatio = next);
                },
                onHorizontalDragEnd: (_) {
                  final committed = _localRatio;
                  setState(() => _dragging = false);
                  if (committed != null) {
                    widget.onSplitRatioChanged?.call(committed);
                  }
                },
                onHorizontalDragCancel: () => setState(() => _dragging = false),
                child: SizedBox(
                  width: handleW,
                  child: Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      width: (_hovered || _dragging) ? 3.0 : 1.0,
                      margin: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: (_hovered || _dragging)
                            ? theme.colors.textSecondary.withValues(alpha: 0.55)
                            : theme.colors.hairline,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(width: rightW, child: widget.right),
          ],
        );
      },
    );
    return widget.height != null
        ? SizedBox(height: widget.height, child: split)
        : split;
  }
}

/// Floating Quick Look overlay presented directly over the 5-column File Grid
/// or 7-column App Grid when pressing `Space` / `Cmd+Y`, keeping the grid
/// intact behind it instead of collapsing back into a narrow list.
class OmniSpotlightGridQuickLookOverlay extends StatelessWidget {
  const OmniSpotlightGridQuickLookOverlay({
    required this.entry,
    required this.services,
    required this.filePreview,
    required this.selectedIndex,
    required this.totalCount,
    required this.zh,
    required this.onActivate,
    required this.onCopy,
    required this.onToggleDockPin,
    required this.onStep,
    required this.onClose,
    super.key,
  });

  final OmniLauncherEntry? entry;
  final ShellServices services;
  final OmniFilePreviewData? filePreview;
  final int selectedIndex;
  final int totalCount;
  final bool zh;
  final VoidCallback onActivate;
  final VoidCallback onCopy;
  final Future<void> Function(OmniLauncherEntry entry) onToggleDockPin;
  final ValueChanged<int> onStep;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final scrimColor = dark
        ? const Color(0x70000000)
        : const Color(0x36000000);
    final fill = dark
        ? const Color(0xE620222A)
        : const Color(0xF2FAFBFD);

    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxW = constraints.maxWidth.isFinite
              ? math.min(740.0, math.max(360.0, constraints.maxWidth * 0.88))
              : 620.0;
          final maxH = constraints.maxHeight.isFinite
              ? math.max(220.0, constraints.maxHeight - 20.0)
              : 480.0;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onClose,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 165),
              curve: Curves.easeOutCubic,
              builder: (context, t, _) {
                final clampedT = t.clamp(0.0, 1.0);
                return Container(
                  color: scrimColor.withValues(alpha: scrimColor.a * clampedT),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  alignment: Alignment.center,
                  child: Transform.scale(
                    scale: 0.94 + 0.06 * clampedT,
                    child: GestureDetector(
                      onTap: () {},
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: maxW,
                          maxHeight: maxH,
                        ),
                        child: GlassCard(
                          radius: style.corner(18),
                          preserveRadius: true,
                          elevation: 1.4,
                          fill: fill,
                          minOpacity: dark ? 0.86 : 0.90,
                          fade: AlwaysStoppedAnimation<double>(clampedT),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  9,
                                  8,
                                  6,
                                ),
                                child: Row(
                                  children: <Widget>[
                                    Text(
                                      zh ? '快速查看' : 'Quick Look',
                                      style: KitTypography.caption.copyWith(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: theme.colors.textSecondary,
                                      ),
                                    ),
                                    if (totalCount > 1) ...<Widget>[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: ink.withValues(
                                            alpha: dark ? 0.10 : 0.06,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: Text(
                                          '${selectedIndex + 1} / $totalCount',
                                          style: KitTypography.caption.copyWith(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w500,
                                            color: theme.colors.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                    const Spacer(),
                                    if (totalCount > 1) ...<Widget>[
                                      _QlIconBtn(
                                        icon: Icons.chevron_left_rounded,
                                        enabled: selectedIndex > 0,
                                        onTap: () {
                                          KitHaptics.tick();
                                          onStep(-1);
                                        },
                                      ),
                                      _QlIconBtn(
                                        icon: Icons.chevron_right_rounded,
                                        enabled:
                                            selectedIndex < totalCount - 1,
                                        onTap: () {
                                          KitHaptics.tick();
                                          onStep(1);
                                        },
                                      ),
                                    ],
                                    _QlIconBtn(
                                      icon: Icons.close_rounded,
                                      enabled: true,
                                      onTap: onClose,
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                height: 0.6,
                                color: ink.withValues(
                                  alpha: dark ? 0.10 : 0.07,
                                ),
                              ),
                              Expanded(
                                child: OmniLauncherPreviewPane(
                                  entry: entry,
                                  services: services,
                                  filePreview: filePreview,
                                  frameless: true,
                                  heroMaxHeight: math.max(
                                    220.0,
                                    maxH - 120.0,
                                  ),
                                  onActivate: onActivate,
                                  onCopy: onCopy,
                                  onToggleDockPin: entry?.supportsDockPin == true
                                      ? () => unawaited(onToggleDockPin(entry!))
                                      : null,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _QlIconBtn extends StatelessWidget {
  const _QlIconBtn({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.32,
        child: SizedBox(
          width: 26,
          height: 26,
          child: Icon(icon, size: 17, color: theme.colors.textSecondary),
        ),
      ),
    );
  }
}

/// Localized Spotlight search placeholder per [OmniLauncherMode].
String spotlightPlaceholderForMode(OmniLauncherMode mode, {required bool zh}) =>
    switch (mode) {
      OmniLauncherMode.all => zh ? '聚焦搜索' : 'Spotlight Search',
      OmniLauncherMode.apps => zh ? '应用程序' : 'Applications',
      OmniLauncherMode.files => zh ? '文件' : 'Files',
      OmniLauncherMode.actions => zh ? '操作' : 'Actions',
      OmniLauncherMode.clipboard => zh ? '剪贴板' : 'Clipboard',
      OmniLauncherMode.calc => zh ? '计算或单位换算' : 'Calculate or Convert',
      OmniLauncherMode.wallpaper => zh ? '壁纸' : 'Wallpapers',
      OmniLauncherMode.settings => zh ? '系统设置' : 'Settings',
      OmniLauncherMode.scripts => zh ? '扩展脚本' : 'Scripts',
    };

/// Builds the Spotlight header bar (with drag/reset handles) and contextual
/// `...` overflow menu overlay.
({Widget headerBar, Widget? moreMenuOverlay}) buildSpotlightHeaderAndMenu({
  required double fieldHeight,
  required ShellThemeData theme,
  required Color accent,
  required bool dark,
  required bool zh,
  required ShellServices services,
  required OmniLauncherMode activeMode,
  required OmniLauncherMode rawMode,
  required OmniLauncherMode placeholderMode,
  required TextEditingController searchController,
  required FocusNode searchFocus,
  required String ghost,
  required String ghostActionHint,
  required bool hasQuery,
  required bool listed,
  required bool hasEntries,
  required OmniLauncherEntry? selectedEntry,
  required bool inActionsMenu,
  required bool moreMenuOpen,
  required OmniSpotlightPrefs prefs,
  required bool previewOpen,
  required DeclarativePanelGeometryScope? geoScope,
  required ValueChanged<OmniLauncherMode> onSelectMode,
  required FocusOnKeyEventCallback onKey,
  bool Function()? onInterceptPlainSpace,
  required VoidCallback onSubmit,
  required VoidCallback onToggleMoreMenu,
  required VoidCallback onCloseMoreMenu,
  required VoidCallback onTogglePreview,
  required VoidCallback onOpenActions,
  required VoidCallback? onOpenSettings,
}) {
  final headerBar = OmniSpotlightHeaderBar(
    fieldHeight: fieldHeight,
    theme: theme,
    accent: accent,
    dark: dark,
    services: services,
    leadingMode: activeMode,
    canClearScope: rawMode != OmniLauncherMode.all,
    onClearScope: () => onSelectMode(OmniLauncherMode.all),
    controller: searchController,
    focusNode: searchFocus,
    placeholder: spotlightPlaceholderForMode(placeholderMode, zh: zh),
    ghost: ghost,
    ghostActionHint: ghostActionHint,
    onKey: onKey,
    onInterceptPlainSpace: onInterceptPlainSpace,
    onSubmit: onSubmit,
    selectedIconEntry: hasQuery && selectedEntry != null && !inActionsMenu
        ? selectedEntry
        : null,
    showMoreButton: rawMode != OmniLauncherMode.all && listed && !inActionsMenu,
    moreMenuOpen: moreMenuOpen,
    onToggleMoreMenu: onToggleMoreMenu,
    dragController: geoScope?.draggable == true ? geoScope!.controller : null,
    onResetPosition: geoScope != null
        ? () {
            KitHaptics.tick();
            geoScope.controller.reset();
          }
        : null,
  );
  final moreMenuOverlay = buildSpotlightMoreMenu(
    open: moreMenuOpen && listed,
    zh: zh,
    rawMode: rawMode,
    appViewMode: rawMode == OmniLauncherMode.files
        ? prefs.fileViewMode
        : prefs.appViewMode,
    canPreview: hasEntries || previewOpen,
    previewOpen: previewOpen,
    canOpenActions: hasEntries && !inActionsMenu,
    onToggleAppView: () {
      if (rawMode == OmniLauncherMode.files) {
        prefs.fileViewMode = prefs.fileViewMode == 'grid' ? 'list' : 'grid';
      } else {
        prefs.appViewMode = prefs.appViewMode == 'grid' ? 'list' : 'grid';
      }
      onCloseMoreMenu();
    },
    onTogglePreview: onTogglePreview,
    onOpenActions: onOpenActions,
    onOpenSettings: onOpenSettings,
  );
  return (headerBar: headerBar, moreMenuOverlay: moreMenuOverlay);
}

List<OmniLauncherEntry> filterSpotlightEntries(
  List<OmniLauncherEntry> entries, {
  required bool showFileFilters,
  required String fileFilter,
  required bool showAppCategories,
  required String appCategory,
  required OmniLauncherMode? globalFilter,
}) {
  if (globalFilter != null) {
    return entries
        .where((e) => e.mode == globalFilter)
        .toList(growable: false);
  }
  if (showFileFilters && fileFilter != 'all') {
    return entries
        .where((e) => OmniSpotlightFileFilterBar.matchesFilter(e, fileFilter))
        .toList(growable: false);
  }
  if (showAppCategories && appCategory != 'all') {
    return entries
        .where(
          (e) => shellSpotlightAppCategories.categoryFor(e) == appCategory,
        )
        .toList(growable: false);
  }
  return entries;
}

List<OmniLauncherMode> collectAvailableGlobalModes(
  List<OmniLauncherEntry> entries,
) {
  final seen = <OmniLauncherMode>{};
  final ordered = <OmniLauncherMode>[];
  for (final e in entries) {
    if (seen.add(e.mode)) ordered.add(e.mode);
  }
  return ordered;
}

class SpotlightSmoothStepCurve extends Curve {
  const SpotlightSmoothStepCurve();

  @override
  double transformInternal(double t) => t * t * (3 - 2 * t);
}

void syncSpotlightShellSprings({
  required KitSprings springs,
  required KitSpring widthSpring,
  required KitSpring heightSpring,
  required double targetWidth,
  required double targetBodyH,
  required bool reducedMotion,
}) {
  var needsKick = false;
  if ((widthSpring.target - targetWidth).abs() > 0.5) {
    widthSpring.target = targetWidth;
    if (reducedMotion) {
      widthSpring.settle();
    } else {
      needsKick = true;
    }
  }
  if ((heightSpring.target - targetBodyH).abs() > 0.5) {
    heightSpring.target = targetBodyH;
    if (reducedMotion) {
      heightSpring.settle();
    } else {
      needsKick = true;
    }
  }
  if (needsKick) springs.kick();
}

bool handleSpotlightSpaceQuickLook({
  required List<OmniLauncherEntry> ordered,
  required bool hasActionsMenu,
  required bool previewOpen,
  required bool isModalGridQuickLook,
  required bool queryEmpty,
  required bool hasNavigatedResults,
  required bool forcedByModifier,
  required bool fromTextInput,
  required DateTime? lastToggleAt,
  required ValueChanged<DateTime> setLastToggleAt,
  required VoidCallback togglePreview,
}) {
  if (!shellSpotlightPrefs.spaceQuickLook || hasActionsMenu) return false;
  if (ordered.isEmpty && !previewOpen) return false;
  final eligible =
      forcedByModifier ||
      isModalGridQuickLook ||
      queryEmpty ||
      hasNavigatedResults;
  if (!eligible) return false;
  final now = DateTime.now();
  if (lastToggleAt != null &&
      now.difference(lastToggleAt) < const Duration(milliseconds: 120)) {
    return true;
  }
  setLastToggleAt(now);
  KitHaptics.tick();
  if (fromTextInput) {
    scheduleMicrotask(togglePreview);
  } else {
    togglePreview();
  }
  return true;
}

({bool changed, int? cursor}) recallSpotlightHistoryEntry(
  TextEditingController controller,
  int? cursor,
  int delta, {
  required ValueChanged<bool> setWalking,
}) {
  final next = shellSpotlightHistory.step(cursor, delta);
  if (next == null && cursor == null) return (changed: false, cursor: null);
  final text = next == null ? '' : shellSpotlightHistory.entries[next];
  setWalking(true);
  controller.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );
  setWalking(false);
  return (changed: true, cursor: next);
}

void scrollSpotlightRowIntoView(Map<int, GlobalKey> rowKeys, int idx) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final ctx = rowKeys[idx]?.currentContext;
    if (ctx != null) {
      unawaited(
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 90),
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ),
      );
    }
  });
}

bool tryStepQuickLookPdfKey(LogicalKeyboardKey key) {
  if (key == LogicalKeyboardKey.bracketRight ||
      key == LogicalKeyboardKey.pageDown) {
    stepQuickLookPdfPage(1);
    return true;
  }
  if (key == LogicalKeyboardKey.bracketLeft ||
      key == LogicalKeyboardKey.pageUp) {
    stepQuickLookPdfPage(-1);
    return true;
  }
  return false;
}
