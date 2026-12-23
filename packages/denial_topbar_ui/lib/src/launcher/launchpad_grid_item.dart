import 'dart:math' as math;

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart' show KeyboardOnTap;
import 'package:denial_flutter_sdk/services.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'launchpad_folder_ui.dart';
import 'launchpad_model.dart';
import 'launchpad_physics.dart' show LaunchpadLabelShadow;
import 'launchpad_prefs.dart';

/// 1:1 macOS Sequoia centered-idle -> left-slide Launchpad search capsule:
/// - When empty and unfocused (default on open), `🔍 搜索` sits centered with
///   zero blinking cursor clutter.
/// - Clicking or typing smoothly aligns the magnifying glass and input field
///   to the left (`180ms easeOutCubic`) and reveals a crisp clear button.
class LaunchpadSearchPill extends StatefulWidget {
  const LaunchpadSearchPill({
    required this.controller,
    required this.focusNode,
    required this.zh,
    required this.lightText,
    required this.animationsEnabled,
    this.width = 340.0,
    this.onSubmitted,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool zh;
  final bool lightText;
  final bool animationsEnabled;
  final double width;
  final ValueChanged<String>? onSubmitted;

  @override
  State<LaunchpadSearchPill> createState() => _LaunchpadSearchPillState();
}

class _LaunchpadSearchPillState extends State<LaunchpadSearchPill> {
  bool _focused = false;
  bool _explicitlyTapped = false;

  @override
  void initState() {
    super.initState();
    _focused = widget.focusNode.hasFocus;
    widget.focusNode.addListener(_onFocus);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocus);
    super.dispose();
  }

  void _onFocus() {
    if (!mounted) return;
    final nextFocused = widget.focusNode.hasFocus;
    if (_focused != nextFocused) {
      setState(() {
        _focused = nextFocused;
        if (!nextFocused) _explicitlyTapped = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = KitStyle.of(context);
    final hasText = widget.controller.text.isNotEmpty;
    final expanded = hasText || (_focused && _explicitlyTapped);
    final ink = widget.lightText
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF14161D);
    final fill = widget.lightText
        ? const Color(0xFFFFFFFF).withValues(alpha: expanded ? 0.19 : 0.13)
        : const Color(0xFF000000).withValues(alpha: expanded ? 0.12 : 0.08);
    final border = widget.lightText
        ? const Color(0xFFFFFFFF).withValues(alpha: expanded ? 0.36 : 0.22)
        : const Color(0xFF000000).withValues(alpha: expanded ? 0.26 : 0.16);

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) {
        if (!_explicitlyTapped) setState(() => _explicitlyTapped = true);
        if (!widget.focusNode.hasFocus) widget.focusNode.requestFocus();
      },
      child: AnimatedContainer(
        duration: widget.animationsEnabled
            ? const Duration(milliseconds: 170)
            : Duration.zero,
        width: widget.width,
        height: 35,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: ShapeDecoration(
          color: fill,
          shape: ContinuousCorners(
            radius: 16,
            side: BorderSide(color: border, width: 0.9),
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            // Centered idle placeholder (`🔍 搜索`) that smoothly slides left
            // once the user activates search or starts typing.
            AnimatedAlign(
              duration: widget.animationsEnabled
                  ? const Duration(milliseconds: 180)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              alignment: expanded ? Alignment.centerLeft : Alignment.center,
              child: IgnorePointer(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.search_rounded,
                      size: 15,
                      color: ink.withValues(alpha: 0.72),
                    ),
                    if (!hasText) ...<Widget>[
                      const SizedBox(width: 6),
                      Text(
                        widget.zh ? '搜索' : 'Search',
                        style: TextStyle(
                          fontFamily: style.fontFamily,
                          package: style.fontFamily == null
                              ? null
                              : style.fontPackage,
                          fontFamilyFallback: const <String>[
                            'Source Han Sans CN',
                            'Noto Sans CJK SC',
                          ],
                          fontSize: 13.5,
                          color: ink.withValues(alpha: 0.68),
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Row(
              children: <Widget>[
                const SizedBox(width: 21),
                Expanded(
                  child: KeyboardOnTap(
                    focusNode: widget.focusNode,
                    child: EditableText(
                      controller: widget.controller,
                      focusNode: widget.focusNode,
                      showCursor: expanded,
                      onSubmitted: widget.onSubmitted,
                      style: TextStyle(
                        fontFamily: style.fontFamily,
                        package: style.fontFamily == null
                            ? null
                            : style.fontPackage,
                        fontFamilyFallback: const <String>[
                          'Source Han Sans CN',
                          'Noto Sans CJK SC',
                        ],
                        fontSize: 13.5,
                        color: ink,
                        decoration: TextDecoration.none,
                      ),
                      cursorColor: ink,
                      backgroundCursorColor: ink.withValues(alpha: 0.4),
                    ),
                  ),
                ),
                if (hasText)
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (_) {
                        widget.controller.clear();
                        if (!_explicitlyTapped) {
                          setState(() => _explicitlyTapped = true);
                        }
                        widget.focusNode.requestFocus();
                      },
                      child: Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Icon(
                          Icons.cancel_rounded,
                          size: 15,
                          color: ink.withValues(alpha: 0.72),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Classic macOS Launchpad page dots: `8px` dots in a `16x28` hit row that
/// fades in a subtle translucent capsule pill on pointer hover without
/// shifting surrounding layout.
class LaunchpadPageDots extends StatefulWidget {
  const LaunchpadPageDots({
    required this.pageCount,
    required this.currentPage,
    required this.lightText,
    required this.animationsEnabled,
    required this.onSelect,
    super.key,
  });

  final int pageCount;
  final int currentPage;
  final bool lightText;
  final bool animationsEnabled;
  final ValueChanged<int> onSelect;

  @override
  State<LaunchpadPageDots> createState() => _LaunchpadPageDotsState();
}

class _LaunchpadPageDotsState extends State<LaunchpadPageDots> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final dotColor = widget.lightText
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF14161D);
    final pillBg = widget.lightText
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.16)
        : const Color(0xFF000000).withValues(alpha: 0.12);
    final pillBorder = widget.lightText
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.24)
        : const Color(0xFF000000).withValues(alpha: 0.16);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: widget.animationsEnabled
            ? const Duration(milliseconds: 140)
            : Duration.zero,
        curve: Curves.easeOut,
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: _hovered ? pillBg : const Color(0x00000000),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: _hovered ? pillBorder : const Color(0x00000000),
            width: 0.75,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < widget.pageCount; i++)
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => widget.onSelect(i),
                  child: SizedBox(
                    width: 16,
                    height: 28,
                    child: Center(
                      child: AnimatedContainer(
                        duration: widget.animationsEnabled
                            ? const Duration(milliseconds: 160)
                            : Duration.zero,
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: dotColor.withValues(
                            alpha: i == widget.currentPage
                                ? 1.0
                                : (_hovered ? 0.75 : 0.55),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Visual Launchpad tile (app or 3x3 folder) with:
/// - Classic hover magnification & press feedback
/// - Optional macOS Jiggle edit-mode wobble (`jigglePhase`)
/// - Batch multi-select checkbox (`batchMode`, `isBatchSelected`)
/// - Keyboard focus halo + Show-in-Layout highlight pulse
/// - `0.15 -> 1.0` folder-creation backplate preview when merge-hovered.
class LaunchpadTileVisual extends StatefulWidget {
  const LaunchpadTileVisual({
    required this.entry,
    required this.title,
    required this.iconId,
    required this.services,
    required this.iconSize,
    required this.showLabel,
    required this.labelFontSize,
    required this.lightText,
    required this.hoverMagnification,
    required this.animationsEnabled,
    this.labelWeight = LaunchpadLabelWeight.medium,
    this.labelShadow,
    this.hoverMagnificationScale = 1.10,
    this.activePressEffect = true,
    this.folderLiquidGlass = true,
    this.folderIconIds = const <String>[],
    this.isSelected = false,
    this.isHighlighted = false,
    this.isMergeHover = false,
    this.holdCreationBackplate = false,
    this.isHiddenBadge = false,
    this.subtitleBadge,
    this.batchMode = false,
    this.isBatchSelected = false,
    this.jiggleMode = false,
    this.jiggleAnimation,
    this.jiggleSeed = 0,
    this.zh = false,
    this.onTap,
    this.onHideApp,
    this.onSecondaryTapDown,
    super.key,
  });

  final LaunchpadGridEntry entry;
  final String title;
  final String iconId;
  final List<String> folderIconIds;
  final ShellServices services;
  final double iconSize;
  final bool showLabel;
  final double labelFontSize;
  final LaunchpadLabelWeight labelWeight;
  final LaunchpadLabelShadow? labelShadow;
  final bool lightText;
  final bool hoverMagnification;
  final double hoverMagnificationScale;
  final bool activePressEffect;
  final bool folderLiquidGlass;
  final bool animationsEnabled;
  final bool isSelected;
  final bool isHighlighted;
  final bool isMergeHover;
  final bool holdCreationBackplate;
  final bool isHiddenBadge;
  final String? subtitleBadge;
  final bool batchMode;
  final bool isBatchSelected;
  final bool jiggleMode;
  final Animation<double>? jiggleAnimation;
  final int jiggleSeed;
  final bool zh;
  final VoidCallback? onTap;
  final VoidCallback? onHideApp;
  final ValueChanged<TapDownDetails>? onSecondaryTapDown;

  @override
  State<LaunchpadTileVisual> createState() => _LaunchpadTileVisualState();
}

class _LaunchpadTileVisualState extends State<LaunchpadTileVisual> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final hoverScale = widget.hoverMagnification && _hovered
        ? widget.hoverMagnificationScale
        : 1.0;
    final pressScale = (_pressed && widget.activePressEffect)
        ? 0.92
        : hoverScale;
    final dur = widget.animationsEnabled
        ? const Duration(milliseconds: 140)
        : Duration.zero;
    final showRing = widget.isSelected || widget.isHighlighted;
    final focusBg = widget.isHighlighted
        ? const Color(0xFF0A84FF).withValues(alpha: 0.28)
        : (widget.lightText
              ? const Color(0xFFFFFFFF).withValues(alpha: 0.20)
              : const Color(0xFF000000).withValues(alpha: 0.14));
    final focusBorder = widget.isHighlighted
        ? const Color(0xFF66B3FF)
        : (widget.lightText
              ? const Color(0xFFFFFFFF).withValues(alpha: 0.56)
              : const Color(0xFF000000).withValues(alpha: 0.36));

    final iconWidget = widget.entry.isFolder
        ? LaunchpadFolderIcon(
            appIds: widget.folderIconIds.isNotEmpty
                ? widget.folderIconIds
                : widget.entry.folderAppIds,
            services: widget.services,
            size: widget.iconSize,
            highlighted: widget.isMergeHover,
            liquidGlass: widget.folderLiquidGlass,
            lightText: widget.lightText,
          )
        : SizedBox(
            width: widget.iconSize,
            height: widget.iconSize,
            child: widget.services.buildApplicationIcon(context, widget.iconId),
          );

    final scaledIcon =
        (pressScale != 1.0 || _hovered || _pressed)
        ? AnimatedScale(
            scale: pressScale,
            duration: dur,
            curve: Curves.easeOutCubic,
            child: iconWidget,
          )
        : iconWidget;

    final animatedIcon =
        (widget.jiggleMode && widget.jiggleAnimation != null)
        ? AnimatedBuilder(
            animation: widget.jiggleAnimation!,
            child: scaledIcon,
            builder: (context, child) {
              final phase = widget.jiggleAnimation!.value * 2.0 - 1.0;
              final sign = widget.jiggleSeed.isEven ? 1.35 : -1.35;
              return Transform.rotate(
                angle: sign * phase * math.pi / 180.0,
                child: child,
              );
            },
          )
        : scaledIcon;

    final showBackplate =
        !widget.entry.isFolder &&
        (widget.isMergeHover || widget.holdCreationBackplate);
    final framedIcon = showRing
        ? Container(
            padding: const EdgeInsets.all(6),
            decoration: ShapeDecoration(
              color: focusBg,
              shape: ContinuousCorners(
                radius: widget.iconSize * 0.28,
                side: BorderSide(
                  color: focusBorder,
                  width: widget.isHighlighted ? 2.2 : 1.5,
                ),
              ),
            ),
            child: animatedIcon,
          )
        : Padding(padding: const EdgeInsets.all(6), child: animatedIcon);

    Widget content = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: <Widget>[
            if (showBackplate)
              LaunchpadFolderCreationBackplate(
                active: true,
                size: widget.iconSize,
                animated: widget.animationsEnabled,
                liquidGlass: widget.folderLiquidGlass,
                lightText: widget.lightText,
              ),
            framedIcon,
            if (widget.jiggleMode &&
                !widget.batchMode &&
                !widget.entry.isFolder &&
                widget.onHideApp != null)
              Positioned(
                left: 1,
                top: 1,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onHideApp,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xD92B2D36),
                      border: Border.all(
                        color: const Color(0xFFFFFFFF).withValues(alpha: 0.78),
                        width: 1.2,
                      ),
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 13,
                      color: Color(0xFFFFFFFF),
                    ),
                  ),
                ),
              ),
            if (widget.batchMode && !widget.entry.isFolder)
              Positioned(
                right: 3,
                top: 3,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.isBatchSelected
                        ? const Color(0xFF0A84FF)
                        : const Color(0x991C1E26),
                    border: Border.all(
                      color: const Color(0xFFFFFFFF).withValues(alpha: 0.88),
                      width: 1.4,
                    ),
                  ),
                  child: widget.isBatchSelected
                      ? const Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: Color(0xFFFFFFFF),
                        )
                      : null,
                ),
              ),
            if (widget.isHiddenBadge)
              Positioned(
                right: 2,
                top: 2,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xCC1C1E26),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: const Color(0x66FFFFFF),
                      width: 0.6,
                    ),
                  ),
                  child: Text(
                    widget.zh ? '隐藏' : 'Hidden',
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFFFFFFF),
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (widget.showLabel) ...<Widget>[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: launchpadLabelStyle(
                context,
                fontSize: widget.labelFontSize,
                lightText: widget.lightText,
                fontWeight: launchpadFlutterFontWeight(widget.labelWeight),
                labelShadow: widget.labelShadow,
              ),
            ),
          ),
          if (widget.subtitleBadge != null && widget.subtitleBadge!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(
                widget.subtitleBadge!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: launchpadLabelStyle(
                  context,
                  fontSize: 10.5,
                  lightText: widget.lightText,
                  labelShadow: widget.labelShadow,
                ).copyWith(
                  color: (widget.lightText
                          ? const Color(0xFFFFFFFF)
                          : const Color(0xFF14161D))
                      .withValues(alpha: 0.68),
                ),
              ),
            ),
        ],
      ],
    );

    if (widget.onTap != null || widget.onSecondaryTapDown != null) {
      content = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap != null
            ? (_) => setState(() => _pressed = true)
            : null,
        onTapUp: widget.onTap != null
            ? (_) => setState(() => _pressed = false)
            : null,
        onTapCancel: widget.onTap != null
            ? () => setState(() => _pressed = false)
            : null,
        onTap: widget.onTap,
        onSecondaryTapDown: widget.onSecondaryTapDown,
        child: content,
      );
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: Semantics(
        button: true,
        label: widget.title,
        onTap: widget.onTap,
        child: content,
      ),
    );
  }
}

/// Subtle edge chevron shown during drag-to-edge cross-page flipping.
class LaunchpadEdgeFlipHint extends StatelessWidget {
  const LaunchpadEdgeFlipHint({
    required this.isRight,
    required this.visible,
    super.key,
  });

  final bool isRight;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 140),
        opacity: visible ? 1.0 : 0.0,
        child: Container(
          width: 44,
          height: 84,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF).withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: const Color(0xFFFFFFFF).withValues(alpha: 0.30),
              width: 0.8,
            ),
          ),
          child: Icon(
            isRight ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
            size: 28,
            color: const Color(0xFFFFFFFF),
          ),
        ),
      ),
    );
  }
}
