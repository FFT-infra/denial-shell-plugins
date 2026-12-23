import 'dart:math' as math;

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/glass_card.dart' show GlassCard;
import 'package:denial_design/kit_chrome_spec.dart' show KitOverlayChromeSkin;
import 'package:denial_design/kit_glass.dart' show KitGlass, kitMaterialOf;
import 'package:denial_design/kit_material.dart' show KitSurfaceMode, KitTier;
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'window_switcher_policy.dart';

/// Resolves a clean human-readable application name from installed desktop
/// entries, falling back to humanized [appId] or window title.
String resolveSwitcherDisplayAppName(
  List<LaunchableApplication> apps,
  DenialWindow window,
) {
  final target = window.appId.trim().toLowerCase();
  String? matchedName;
  if (target.isNotEmpty) {
    for (final app in apps) {
      if (app.appId.trim().toLowerCase() == target ||
          app.id.trim().toLowerCase() == target ||
          app.windowAppIds.any((id) => id.trim().toLowerCase() == target)) {
        if (app.name.trim().isNotEmpty) {
          matchedName = app.name.trim();
          break;
        }
      }
    }
  }
  return resolveSwitcherAppLabel(
    appName: matchedName,
    windowTitle: window.title,
    appId: window.appId,
  );
}

/// Native macOS floating Liquid Glass application switcher bar (`Cmd+Tab`).
///
/// Uses refined continuous rounded corners (~24-26px), tight symmetrical
/// padding, a soft translucent squircle highlight behind the active icon, and
/// the real desktop application name centered beneath the selected slot.
class MacIconBarSwitcher extends StatelessWidget {
  const MacIconBarSwitcher({
    required this.entries,
    required this.apps,
    required this.selectedIndex,
    required this.services,
    required this.viewportWidth,
    required this.ink,
    required this.dark,
    required this.fade,
    required this.onHover,
    required this.onTap,
    super.key,
  });

  final List<({DenialWindow primary, int count})> entries;
  final List<LaunchableApplication> apps;
  final int selectedIndex;
  final ShellServices services;
  final double viewportWidth;
  final Color ink;
  final bool dark;
  final Animation<double> fade;
  final void Function(int index, Offset position) onHover;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final maxBarW = math.max(220.0, viewportWidth - 72.0);
    const padX = 20.0;
    const padTop = 14.0;
    const padBottom = 12.0;
    const labelH = 22.0;
    const gap = 8.0;
    final count = math.max(1, entries.length);
    final rawSlot = (maxBarW - padX * 2 - (count - 1) * gap) / count;
    final slot = rawSlot.clamp(58.0, 88.0).toDouble();
    final iconExtent = (slot - 18.0).clamp(42.0, 68.0).toDouble();
    final frameExtent = iconExtent + 12.0;
    final frameRadius = (frameExtent * 0.26).clamp(14.0, 20.0).toDouble();
    const barRadius = 26.0;

    final selFill = dark
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.16)
        : const Color(0xFF000000).withValues(alpha: 0.09);
    final selHairline = dark
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.24)
        : const Color(0xFF000000).withValues(alpha: 0.14);

    final row = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (var i = 0; i < entries.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: gap),
          _IconBarEntryCell(
            entry: entries[i],
            label: resolveSwitcherDisplayAppName(apps, entries[i].primary),
            selected: i == selectedIndex,
            slot: slot,
            iconExtent: iconExtent,
            frameExtent: frameExtent,
            frameRadius: frameRadius,
            labelH: labelH,
            selFill: selFill,
            selBorder: selHairline,
            selBorderWidth: 0.65,
            continuousFrame: true,
            ink: ink,
            dark: dark,
            services: services,
            onHover: (pos) => onHover(i, pos),
            onTap: () => onTap(i),
          ),
        ],
      ],
    );

    final contentW = padX * 2 + count * slot + (count - 1) * gap;
    final barW = contentW.clamp(math.min(180.0, maxBarW), maxBarW).toDouble();

    return SizedBox(
      width: barW,
      child: GlassCard(
        radius: barRadius,
        preserveRadius: true,
        tier: KitTier.popover,
        fade: fade,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(padX, padTop, padX, padBottom),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: row,
          ),
        ),
      ),
    );
  }
}

/// Native GNOME Adwaita / COSMIC / frosted non-macOS horizontal icon switcher.
///
/// Renders a crisp opaque or subtle-tinted desktop surface (never macOS Liquid
/// Glass refraction) with clean native selection chrome and centered app name.
class SolidIconBarSwitcher extends StatelessWidget {
  const SolidIconBarSwitcher({
    required this.entries,
    required this.apps,
    required this.selectedIndex,
    required this.services,
    required this.viewportWidth,
    required this.ink,
    required this.accent,
    required this.dark,
    required this.skin,
    required this.fade,
    required this.onHover,
    required this.onTap,
    super.key,
  });

  final List<({DenialWindow primary, int count})> entries;
  final List<LaunchableApplication> apps;
  final int selectedIndex;
  final ShellServices services;
  final double viewportWidth;
  final Color ink;
  final Color accent;
  final bool dark;
  final KitOverlayChromeSkin skin;
  final Animation<double> fade;
  final void Function(int index, Offset position) onHover;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final maxBarW = math.max(220.0, viewportWidth - 72.0);
    const padX = 18.0;
    const padTop = 14.0;
    const padBottom = 12.0;
    const labelH = 22.0;
    const gap = 8.0;
    final count = math.max(1, entries.length);
    final rawSlot = (maxBarW - padX * 2 - (count - 1) * gap) / count;
    final slot = rawSlot.clamp(58.0, 86.0).toDouble();
    final iconExtent = (slot - 18.0).clamp(40.0, 64.0).toDouble();
    final frameExtent = iconExtent + 14.0;

    final isAdwaita = skin == KitOverlayChromeSkin.adwaita;
    final isCosmic = skin == KitOverlayChromeSkin.cosmic;
    final barRadius = isAdwaita ? 22.0 : (isCosmic ? 18.0 : 20.0);
    final frameRadius = isAdwaita ? 16.0 : (isCosmic ? 12.0 : 14.0);

    final bgColor = isAdwaita
        ? (dark ? const Color(0xF52B2B2E) : const Color(0xF7F6F5F4))
        : isCosmic
        ? (dark ? const Color(0xF223252C) : const Color(0xF5EEF0F4))
        : theme.colors.surfaceContainerHigh.withValues(alpha: 0.95);
    final borderColor = isAdwaita
        ? (dark ? const Color(0x26FFFFFF) : const Color(0x1C000000))
        : isCosmic
        ? (dark ? const Color(0x30FFFFFF) : const Color(0x20000000))
        : ink.withValues(alpha: 0.14);

    final selFill = isCosmic
        ? accent.withValues(alpha: dark ? 0.22 : 0.14)
        : (dark
              ? const Color(0xFFFFFFFF).withValues(alpha: 0.14)
              : const Color(0xFF000000).withValues(alpha: 0.08));
    final selBorder = isCosmic
        ? accent.withValues(alpha: 0.85)
        : (dark
              ? const Color(0xFFFFFFFF).withValues(alpha: 0.18)
              : const Color(0xFF000000).withValues(alpha: 0.12));

    final row = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (var i = 0; i < entries.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: gap),
          _IconBarEntryCell(
            entry: entries[i],
            label: resolveSwitcherDisplayAppName(apps, entries[i].primary),
            selected: i == selectedIndex,
            slot: slot,
            iconExtent: iconExtent,
            frameExtent: frameExtent,
            frameRadius: frameRadius,
            labelH: labelH,
            selFill: selFill,
            selBorder: selBorder,
            selBorderWidth: isCosmic ? 1.5 : 1.0,
            continuousFrame: false,
            ink: ink,
            dark: dark,
            services: services,
            onHover: (pos) => onHover(i, pos),
            onTap: () => onTap(i),
          ),
        ],
      ],
    );

    final contentW = padX * 2 + count * slot + (count - 1) * gap;
    final barW = contentW.clamp(math.min(180.0, maxBarW), maxBarW).toDouble();

    return FadeTransition(
      opacity: fade,
      child: Container(
        width: barW,
        padding: const EdgeInsets.fromLTRB(padX, padTop, padX, padBottom),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(barRadius),
          border: Border.all(color: borderColor, width: 1.0),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: const Color(0xFF000000).withValues(alpha: dark ? 0.42 : 0.18),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: row,
        ),
      ),
    );
  }
}

class _IconBarEntryCell extends StatelessWidget {
  const _IconBarEntryCell({
    required this.entry,
    required this.label,
    required this.selected,
    required this.slot,
    required this.iconExtent,
    required this.frameExtent,
    required this.frameRadius,
    required this.labelH,
    required this.selFill,
    required this.selBorder,
    required this.selBorderWidth,
    required this.continuousFrame,
    required this.ink,
    required this.dark,
    required this.services,
    required this.onHover,
    required this.onTap,
  });

  final ({DenialWindow primary, int count}) entry;
  final String label;
  final bool selected;
  final double slot;
  final double iconExtent;
  final double frameExtent;
  final double frameRadius;
  final double labelH;
  final Color selFill;
  final Color selBorder;
  final double selBorderWidth;
  final bool continuousFrame;
  final Color ink;
  final bool dark;
  final ShellServices services;
  final ValueChanged<Offset> onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Decoration? frameDecoration = !selected
        ? null
        : continuousFrame
        ? ShapeDecoration(
            color: selFill,
            shape: ContinuousCorners(
              radius: frameRadius,
              side: BorderSide(color: selBorder, width: selBorderWidth),
            ),
          )
        : BoxDecoration(
            color: selFill,
            borderRadius: BorderRadius.circular(frameRadius),
            border: Border.all(color: selBorder, width: selBorderWidth),
          );

    return MouseRegion(
      onHover: (e) => onHover(e.position),
      child: Pressable(
        onTap: onTap,
        scale: Pressable.small,
        wash: false,
        semanticLabel: label,
        semanticSelected: selected,
        shape: BorderRadius.circular(frameRadius),
        child: SizedBox(
          width: slot,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(
                width: slot,
                height: slot,
                child: Center(
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: <Widget>[
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 90),
                        curve: Curves.easeOutCubic,
                        width: frameExtent,
                        height: frameExtent,
                        alignment: Alignment.center,
                        decoration: frameDecoration,
                        child: SizedBox(
                          width: iconExtent,
                          height: iconExtent,
                          child: services.buildApplicationIcon(
                            context,
                            entry.primary.appId,
                          ),
                        ),
                      ),
                      if (entry.count > 1)
                        Positioned(
                          right: 3,
                          top: 3,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: dark
                                  ? const Color(0xD820222A)
                                  : const Color(0xE8FFFFFF),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: ink.withValues(alpha: 0.18),
                                width: 0.6,
                              ),
                            ),
                            child: Text(
                              '${entry.count}',
                              style: KitTypography.caption.copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                height: 1.0,
                                color: ink.withValues(alpha: 0.88),
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 2),
              SizedBox(
                width: slot,
                height: labelH,
                child: selected
                    ? OverflowBox(
                        minWidth: 0,
                        maxWidth: math.max(slot + 72.0, 160.0),
                        alignment: Alignment.center,
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: KitTypography.title.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: ink.withValues(alpha: 0.94),
                            decoration: TextDecoration.none,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Native Windows 11 Fluent / KDE Plasma Breeze live thumbnail grid switcher.
///
/// Omits header clutter and preserves each window's real aspect ratio
/// (`DenialWindow.geometry`) so portrait and ultrawide windows frame naturally.
class ThumbnailGridSwitcher extends StatelessWidget {
  const ThumbnailGridSwitcher({
    required this.windows,
    required this.selectedIndex,
    required this.services,
    required this.viewportWidth,
    required this.viewportHeight,
    required this.ink,
    required this.accent,
    required this.dark,
    required this.style,
    required this.skin,
    required this.fade,
    required this.onHover,
    required this.onTap,
    required this.onClose,
    super.key,
  });

  final List<DenialWindow> windows;
  final int selectedIndex;
  final ShellServices services;
  final double viewportWidth;
  final double viewportHeight;
  final Color ink;
  final Color accent;
  final bool dark;
  final KitStyle style;
  final KitOverlayChromeSkin skin;
  final Animation<double> fade;
  final void Function(int index, Offset position) onHover;
  final ValueChanged<int> onTap;
  final ValueChanged<int> onClose;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final isFluent = skin == KitOverlayChromeSkin.fluent;
    final isBreeze = skin == KitOverlayChromeSkin.breeze;
    final maxW = math.min(1020.0, math.max(300.0, viewportWidth - 48.0));
    final maxH = math.max(180.0, viewportHeight - 80.0);
    final panelRadius = isFluent
        ? 10.0
        : isBreeze
        ? 8.0
        : style.corner(14);
    final cardRadius = isFluent
        ? 6.0
        : isBreeze
        ? 6.0
        : style.corner(10);

    final count = windows.length;
    final previewH = count <= 4
        ? 132.0
        : count <= 8
        ? 116.0
        : 98.0;

    final grid = SingleChildScrollView(
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 10,
        runSpacing: 10,
        children: <Widget>[
          for (var i = 0; i < windows.length; i++)
            _ThumbnailWindowCard(
              window: windows[i],
              services: services,
              selected: i == selectedIndex,
              previewHeight: previewH,
              ink: ink,
              accent: accent,
              dark: dark,
              radius: cardRadius,
              fluentStyle: isFluent,
              breezeStyle: isBreeze,
              onHover: (pos) => onHover(i, pos),
              onTap: () => onTap(i),
              onClose: () => onClose(i),
            ),
        ],
      ),
    );

    final panelFill = isFluent
        ? (dark ? const Color(0xC4202020) : const Color(0xD4F3F3F3))
        : isBreeze
        ? theme.colors.panelBackground.withValues(alpha: dark ? 0.86 : 0.90)
        : null;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxW, maxHeight: maxH),
      child: KitGlass(
        material: kitMaterialOf(context, KitTier.popover),
        tier: KitTier.popover,
        radius: panelRadius,
        surfaceMode: (isFluent || isBreeze) ? KitSurfaceMode.blur : null,
        convexityOverride: (isFluent || isBreeze) ? 0.0 : null,
        fill: panelFill,
        fade: fade,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: grid,
        ),
      ),
    );
  }
}

class _ThumbnailWindowCard extends StatefulWidget {
  const _ThumbnailWindowCard({
    required this.window,
    required this.services,
    required this.selected,
    required this.previewHeight,
    required this.ink,
    required this.accent,
    required this.dark,
    required this.radius,
    required this.fluentStyle,
    required this.breezeStyle,
    required this.onHover,
    required this.onTap,
    required this.onClose,
  });

  final DenialWindow window;
  final ShellServices services;
  final bool selected;
  final double previewHeight;
  final Color ink;
  final Color accent;
  final bool dark;
  final double radius;
  final bool fluentStyle;
  final bool breezeStyle;
  final ValueChanged<Offset> onHover;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  State<_ThumbnailWindowCard> createState() => _ThumbnailWindowCardState();
}

class _ThumbnailWindowCardState extends State<_ThumbnailWindowCard> {
  bool _closeHovered = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final window = widget.window;
    final selected = widget.selected;
    final ink = widget.ink;
    final accent = widget.accent;
    final radius = widget.radius;
    final label = window.title.trim().isNotEmpty
        ? window.title.trim()
        : window.appId;

    final geom = window.geometry;
    final ratio = computeSwitcherPreviewAspectRatio(geom?.width, geom?.height);
    final cardW = computeSwitcherThumbnailWidth(
      aspectRatio: ratio,
      previewHeight: widget.previewHeight,
    );
    final innerW = math.max(96.0, cardW - 14.0);
    final srcW = geom != null && geom.width > 0 ? geom.width : 320.0;
    final srcH = geom != null && geom.height > 0 ? geom.height : 200.0;

    final cardFill = selected
        ? (widget.fluentStyle
              ? (widget.dark
                    ? const Color(0x1FFFFFFF)
                    : const Color(0xE8FFFFFF))
              : accent.withValues(alpha: widget.dark ? 0.20 : 0.14))
        : (_hovered
              ? ink.withValues(alpha: 0.08)
              : ink.withValues(alpha: 0.04));

    final borderColor = selected
        ? (widget.fluentStyle
              ? (widget.dark ? const Color(0xF0FFFFFF) : accent)
              : accent.withValues(alpha: 0.88))
        : ink.withValues(alpha: 0.10);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      onHover: (event) => widget.onHover(event.position),
      child: Pressable(
        onTap: widget.onTap,
        semanticLabel: label,
        semanticSelected: selected,
        shape: BorderRadius.circular(radius),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          curve: Curves.easeOutCubic,
          width: cardW,
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: cardFill,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: borderColor,
              width: selected ? 2.0 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: widget.services.buildApplicationIcon(
                      context,
                      window.appId,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.caption.copyWith(
                        fontSize: 11.5,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: ink.withValues(alpha: selected ? 0.96 : 0.82),
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  MouseRegion(
                    onEnter: (_) => setState(() => _closeHovered = true),
                    onExit: (_) => setState(() => _closeHovered = false),
                    child: Pressable(
                      onTap: widget.onClose,
                      scale: Pressable.small,
                      wash: !widget.fluentStyle,
                      semanticLabel: 'Close $label',
                      shape: BorderRadius.circular(4),
                      child: Container(
                        width: 22,
                        height: 20,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _closeHovered
                              ? (widget.fluentStyle
                                    ? const Color(0xFFC42B1C)
                                    : (widget.breezeStyle
                                          ? const Color(0xFFDA4453)
                                          : ink.withValues(alpha: 0.14)))
                              : null,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '×',
                          style: KitTypography.caption.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _closeHovered &&
                                    (widget.fluentStyle || widget.breezeStyle)
                                ? const Color(0xFFFFFFFF)
                                : ink.withValues(alpha: 0.72),
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(
                  (radius - 2).clamp(3.0, 10.0),
                ),
                child: SizedBox(
                  width: innerW,
                  height: widget.previewHeight,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ink.withValues(alpha: 0.06),
                    ),
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: SizedBox(
                        width: srcW,
                        height: srcH,
                        child: widget.services.buildWindowPreview(
                          context,
                          window.objectId,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Native Omarchy sharp-corner tiling list switcher (and compact list override).
class CompactListSwitcher extends StatelessWidget {
  const CompactListSwitcher({
    required this.entries,
    required this.apps,
    required this.selectedIndex,
    required this.services,
    required this.viewportWidth,
    required this.viewportHeight,
    required this.ink,
    required this.accent,
    required this.dark,
    required this.style,
    required this.skin,
    required this.fade,
    required this.onHover,
    required this.onTap,
    super.key,
  });

  final List<({DenialWindow primary, int count})> entries;
  final List<LaunchableApplication> apps;
  final int selectedIndex;
  final ShellServices services;
  final double viewportWidth;
  final double viewportHeight;
  final Color ink;
  final Color accent;
  final bool dark;
  final KitStyle style;
  final KitOverlayChromeSkin skin;
  final Animation<double> fade;
  final void Function(int index, Offset position) onHover;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final isOmarchy =
        skin == KitOverlayChromeSkin.omarchy || style.chrome.squareCorners;
    final w = math.min(460.0, math.max(280.0, viewportWidth - 48.0));
    final maxH = math.max(160.0, viewportHeight - 96.0);
    final panelRadius = isOmarchy ? 0.0 : style.corner(12);
    final rowRadius = isOmarchy ? 0.0 : style.corner(style.chrome.rowCorner);

    final listBody = SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < entries.length; i++)
            _CompactRow(
              entry: entries[i],
              appName: resolveSwitcherDisplayAppName(apps, entries[i].primary),
              selected: i == selectedIndex,
              omarchyStyle: isOmarchy,
              rowRadius: rowRadius,
              ink: ink,
              accent: accent,
              dark: dark,
              services: services,
              onHover: (pos) => onHover(i, pos),
              onTap: () => onTap(i),
            ),
        ],
      ),
    );

    if (isOmarchy) {
      return FadeTransition(
        opacity: fade,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: w, maxHeight: maxH),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: theme.colors.panelBackground.withValues(alpha: 1.0),
              borderRadius: BorderRadius.zero,
              border: Border.all(color: accent.withValues(alpha: 0.72), width: 2),
            ),
            child: listBody,
          ),
        ),
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: w, maxHeight: maxH),
      child: GlassCard(
        radius: panelRadius,
        tier: KitTier.popover,
        fade: fade,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: listBody,
        ),
      ),
    );
  }
}

class _CompactRow extends StatelessWidget {
  const _CompactRow({
    required this.entry,
    required this.appName,
    required this.selected,
    required this.omarchyStyle,
    required this.rowRadius,
    required this.ink,
    required this.accent,
    required this.dark,
    required this.services,
    required this.onHover,
    required this.onTap,
  });

  final ({DenialWindow primary, int count}) entry;
  final String appName;
  final bool selected;
  final bool omarchyStyle;
  final double rowRadius;
  final Color ink;
  final Color accent;
  final bool dark;
  final ShellServices services;
  final ValueChanged<Offset> onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final title = entry.primary.title.trim();
    final showSubtitle =
        title.isNotEmpty && title.toLowerCase() != appName.toLowerCase();

    return MouseRegion(
      onHover: (e) => onHover(e.position),
      child: Pressable(
        onTap: onTap,
        scale: omarchyStyle ? 1.0 : Pressable.small,
        wash: false,
        shape: BorderRadius.circular(rowRadius),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: dark ? 0.24 : 0.14)
                : null,
            borderRadius: BorderRadius.circular(rowRadius),
            border: selected
                ? (omarchyStyle
                      ? Border(left: BorderSide(color: accent, width: 3))
                      : Border.all(
                          color: accent.withValues(alpha: 0.65),
                          width: 1,
                        ))
                : null,
          ),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 20,
                height: 20,
                child: services.buildApplicationIcon(
                  context,
                  entry.primary.appId,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Row(
                  children: <Widget>[
                    Flexible(
                      flex: showSubtitle ? 0 : 1,
                      child: Text(
                        appName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KitTypography.title.copyWith(
                          fontSize: 13,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: ink,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    if (showSubtitle) ...<Widget>[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KitTypography.caption.copyWith(
                            fontSize: 12,
                            color: ink.withValues(alpha: 0.58),
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (entry.count > 1)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    '×${entry.count}',
                    style: KitTypography.caption.copyWith(
                      fontSize: 11,
                      color: ink.withValues(alpha: 0.62),
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
