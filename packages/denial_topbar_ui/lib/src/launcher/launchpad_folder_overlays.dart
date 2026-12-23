import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import 'launchpad_folder_ui.dart';
import 'launchpad_physics.dart';
import 'launchpad_prefs.dart';

/// Snapshot of a `240ms` dual-icon 3x3 folder merge landing animation:
/// - When creating a new folder (`isNewFolder == true`), the glass plate
///   settles from its `1.14x` creation preview down to `1.0x`, the target app
///   shrinks from full `iconSize` into exact 3x3 slot 0, and the dragged app
///   shrinks from the release cursor into exact 3x3 slot 1.
/// - When dropping onto an existing folder (`isNewFolder == false`), the
///   existing folder plate settles `1.12x -> 1.0x` while the dragged app
///   shrinks into exact 3x3 slot `existingFolderIconIds.length` (or fades into
///   the folder center when `>= 9`).
class LaunchpadFolderMergeState {
  const LaunchpadFolderMergeState({
    required this.folderKey,
    required this.folderCenter,
    required this.iconSize,
    required this.isNewFolder,
    required this.draggedIconId,
    required this.draggedFromCenter,
    required this.liquidGlass,
    required this.lightText,
    this.targetAppIconId,
    this.existingFolderIconIds = const <String>[],
  });

  final String folderKey;
  final Offset folderCenter;
  final double iconSize;
  final bool isNewFolder;
  final String draggedIconId;
  final Offset draggedFromCenter;
  final bool liquidGlass;
  final bool lightText;
  final String? targetAppIconId;
  final List<String> existingFolderIconIds;
}

/// Overlay executing the exact `240ms` dual-icon 3x3 sub-slot merge landing
/// while the destination folder tile stays hidden in the grid underneath.
class LaunchpadFolderMergeOverlay extends StatelessWidget {
  const LaunchpadFolderMergeOverlay({
    required this.state,
    required this.animation,
    required this.services,
    super.key,
  });

  final LaunchpadFolderMergeState state;
  final Animation<double> animation;
  final ShellServices services;

  @override
  Widget build(BuildContext context) {
    final m = launchpadFolderPreviewMetrics(state.iconSize);
    final iconTopLeft = Offset(
      state.folderCenter.dx - state.iconSize / 2,
      state.folderCenter.dy - state.iconSize / 2,
    );
    final targetFullRect = Rect.fromCenter(
      center: state.folderCenter,
      width: state.iconSize,
      height: state.iconSize,
    );
    final draggedStartSide = state.iconSize * 0.90;
    final draggedFromRect = Rect.fromCenter(
      center: state.draggedFromCenter,
      width: draggedStartSide,
      height: draggedStartSide,
    );

    final targetSlotIndex = state.isNewFolder
        ? 1
        : state.existingFolderIconIds.length;
    final overflowSlot = targetSlotIndex >= 9;
    final draggedMini = overflowSlot ? null : m.miniIconRect(targetSlotIndex);
    final draggedToRect = draggedMini != null
        ? Rect.fromLTWH(
            iconTopLeft.dx + draggedMini.left,
            iconTopLeft.dy + draggedMini.top,
            draggedMini.size,
            draggedMini.size,
          )
        : Rect.fromCenter(
            center: state.folderCenter,
            width: m.tileSize,
            height: m.tileSize,
          );
    final slot0Mini = m.miniIconRect(0);
    final targetToRect = slot0Mini != null
        ? Rect.fromLTWH(
            iconTopLeft.dx + slot0Mini.left,
            iconTopLeft.dy + slot0Mini.top,
            slot0Mini.size,
            slot0Mini.size,
          )
        : targetFullRect;

    final plateChild = state.isNewFolder
        ? _buildNewFolderPlate(m)
        : LaunchpadFolderIcon(
            appIds: state.existingFolderIconIds,
            services: services,
            size: state.iconSize,
            liquidGlass: state.liquidGlass,
            lightText: state.lightText,
          );
    final targetIconWidget =
        (state.isNewFolder && state.targetAppIconId != null)
        ? services.buildApplicationIcon(context, state.targetAppIconId!)
        : null;
    final draggedIconWidget = services.buildApplicationIcon(
      context,
      state.draggedIconId,
    );

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(animation.value);
          final plateScale = ui.lerpDouble(
            state.isNewFolder ? 1.14 : 1.12,
            1.0,
            t,
          )!;
          final draggedRect = Rect.lerp(draggedFromRect, draggedToRect, t)!;
          final draggedOpacity = overflowSlot
              ? (1.0 - ((t - 0.70) / 0.30).clamp(0.0, 1.0))
              : 1.0;

          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Positioned(
                left: state.isNewFolder
                    ? state.folderCenter.dx - m.plateSide / 2
                    : iconTopLeft.dx,
                top: state.isNewFolder
                    ? state.folderCenter.dy - m.plateSide / 2
                    : iconTopLeft.dy,
                child: Transform.scale(scale: plateScale, child: plateChild),
              ),
              if (targetIconWidget != null)
                () {
                  final rect = Rect.lerp(targetFullRect, targetToRect, t)!;
                  return Positioned(
                    left: rect.left,
                    top: rect.top,
                    width: rect.width,
                    height: rect.height,
                    child: targetIconWidget,
                  );
                }(),
              Positioned(
                left: draggedRect.left,
                top: draggedRect.top,
                width: draggedRect.width,
                height: draggedRect.height,
                child: draggedOpacity < 0.999
                    ? Opacity(opacity: draggedOpacity, child: draggedIconWidget)
                    : draggedIconWidget,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildNewFolderPlate(LaunchpadFolderPreviewMetrics m) {
    final glassGradient = state.liquidGlass
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: state.lightText
                ? <Color>[
                    const Color(0xFFFFFFFF).withValues(alpha: 0.28),
                    const Color(0xFFE6EEFF).withValues(alpha: 0.14),
                    const Color(0xFFFFFFFF).withValues(alpha: 0.20),
                  ]
                : <Color>[
                    const Color(0xFFFFFFFF).withValues(alpha: 0.76),
                    const Color(0xFFEEF3FA).withValues(alpha: 0.62),
                    const Color(0xFFFFFFFF).withValues(alpha: 0.70),
                  ],
          )
        : null;
    return Container(
      width: m.plateSide,
      height: m.plateSide,
      decoration: ShapeDecoration(
        color: state.liquidGlass
            ? null
            : (state.lightText
                      ? const Color(0xFFFFFFFF)
                      : const Color(0xFFE8EDF5))
                  .withValues(alpha: 0.24),
        gradient: glassGradient,
        shape: ContinuousCorners(
          radius: m.cornerRadius,
          side: BorderSide(
            color: const Color(0xFFFFFFFF).withValues(
              alpha: state.liquidGlass
                  ? (state.lightText ? 0.44 : 0.82)
                  : 0.34,
            ),
            width: state.liquidGlass ? 0.85 : 0.75,
          ),
        ),
        shadows: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF000000).withValues(
              alpha: state.lightText ? 0.22 : 0.16,
            ),
            blurRadius: state.liquidGlass ? 11 : 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
    );
  }
}

/// 1:1 9-icon individual fly-out / fly-in presentation synchronized with
/// [LaunchpadHermiteMotion]:
/// - Pre-builds icon & label child widgets ONCE outside the 120Hz
///   [ValueListenableBuilder] so every Hermite frame performs only lightweight
///   `Positioned` / `Opacity` updates (zero icon widget allocations per frame).
/// - Uses the exact same `cardRect`, title offset (`cardRect.top - 70`), and
///   full `cellW` label width as the settled modal -> 0.0px vertical jump and
///   zero mid-flight label truncation pop.
class LaunchpadFolderHermiteFlight extends StatelessWidget {
  const LaunchpadFolderHermiteFlight({
    required this.apps,
    required this.appTitles,
    required this.appIconIds,
    required this.services,
    required this.originRect,
    required this.cardRect,
    required this.progressListenable,
    required this.folderPage,
    required this.cols,
    required this.rows,
    required this.iconSize,
    required this.showLabels,
    required this.labelFontSize,
    required this.lightText,
    required this.labelWeight,
    required this.titleBuilder,
    required this.onTapCard,
    this.cardPadding = 34.0,
    this.labelShadow,
    super.key,
  });

  final List<String> apps;
  final Map<String, String> appTitles;
  final Map<String, String> appIconIds;
  final ShellServices services;
  final Rect originRect;
  final Rect cardRect;
  final ValueListenable<double> progressListenable;
  final int folderPage;
  final int cols;
  final int rows;
  final double iconSize;
  final double cardPadding;
  final bool showLabels;
  final double labelFontSize;
  final bool lightText;
  final LaunchpadLabelWeight labelWeight;
  final LaunchpadLabelShadow? labelShadow;
  final Widget Function(BuildContext context, double width) titleBuilder;
  final VoidCallback onTapCard;

  @override
  Widget build(BuildContext context) {
    final m = launchpadFolderPreviewMetrics(iconSize);
    final originIconTopLeft = Offset(
      originRect.center.dx - iconSize / 2,
      originRect.center.dy - 10 - iconSize / 2,
    );
    final plateRect = Rect.fromLTWH(
      originIconTopLeft.dx + m.plateInset,
      originIconTopLeft.dy + m.plateInset,
      m.plateSide,
      m.plateSide,
    );
    final pad = cardPadding;
    final innerW = math.max(1.0, cardRect.width - pad * 2);
    final innerH = math.max(1.0, cardRect.height - pad * 2);
    final cellW = innerW / cols;
    final cellH = innerH / rows;
    final perPage = cols * rows;
    final start = folderPage * perPage;
    final end = math.min(start + perPage, apps.length);
    final slice = start < apps.length
        ? apps.sublist(start, end)
        : const <String>[];

    // Pre-build icon widgets, label widgets, and start/end geometry ONCE
    // before the 120Hz ValueListenableBuilder loop.
    final titleChild = IgnorePointer(child: titleBuilder(context, cardRect.width));
    final labelStyle = launchpadLabelStyle(
      context,
      fontSize: labelFontSize,
      lightText: lightText,
      fontWeight: launchpadFlutterFontWeight(labelWeight),
      labelShadow: labelShadow,
    );
    final items = <({
      Rect fromRect,
      Rect toRect,
      bool isPrimaryNine,
      Widget icon,
      Widget? label,
    })>[
      for (var i = 0; i < slice.length; i++)
        () {
          final appId = slice[i];
          final col = i % cols;
          final row = i ~/ cols;
          // Exact settled icon center inside `_buildInnerPageGrid`'s Column:
          // padded icon (iconSize + 12) + 6px gap + ~15.6px label -> -10.8px.
          final toCenter = Offset(
            cardRect.left + pad + (col + 0.5) * cellW,
            cardRect.top +
                pad +
                (row + 0.5) * cellH -
                (showLabels ? 10.8 : 0.0),
          );
          final toRect = Rect.fromCenter(
            center: toCenter,
            width: iconSize,
            height: iconSize,
          );
          final mini = (folderPage == 0 && i < 9) ? m.miniIconRect(i) : null;
          final fromRect = mini != null
              ? Rect.fromLTWH(
                  originIconTopLeft.dx + mini.left,
                  originIconTopLeft.dy + mini.top,
                  mini.size,
                  mini.size,
                )
              : Rect.fromCenter(
                  center: plateRect.center,
                  width: m.tileSize,
                  height: m.tileSize,
                );
          return (
            fromRect: fromRect,
            toRect: toRect,
            isPrimaryNine: mini != null,
            icon: services.buildApplicationIcon(
              context,
              appIconIds[appId] ?? appId,
            ),
            label: showLabels
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      appTitles[appId] ?? appId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: labelStyle,
                    ),
                  )
                : null,
          );
        }(),
    ];

    return ValueListenableBuilder<double>(
      valueListenable: progressListenable,
      builder: (context, progress, _) {
        final morphed = Rect.lerp(plateRect, cardRect, progress)!;
        final radius = ui.lerpDouble(m.cornerRadius, 30.0, progress)!;
        final titleAlpha = ((progress - 0.35) / 0.65).clamp(0.0, 1.0);
        final labelAlpha = ((progress - 0.55) / 0.45).clamp(0.0, 1.0);

        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Positioned(
              left: morphed.left,
              top: morphed.top,
              width: morphed.width,
              height: morphed.height,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTapCard,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: <Color>[
                        const Color(0xFFFFFFFF).withValues(alpha: 0.25),
                        const Color(0xFFEAF0FA).withValues(alpha: 0.15),
                        const Color(0xFFFFFFFF).withValues(alpha: 0.20),
                      ],
                    ),
                    shape: ContinuousCorners(
                      radius: radius,
                      side: BorderSide(
                        color: const Color(0xFFFFFFFF).withValues(alpha: 0.37),
                        width: 0.9,
                      ),
                    ),
                    shadows: <BoxShadow>[
                      BoxShadow(
                        color: const Color(0xFF000000).withValues(
                          alpha: ui.lerpDouble(0.22, 0.30, progress)!,
                        ),
                        blurRadius: ui.lerpDouble(11.0, 40.0, progress)!,
                        offset: Offset(0, ui.lerpDouble(3.0, 16.0, progress)!),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (titleAlpha > 0.01)
              Positioned(
                left: cardRect.left,
                top: cardRect.top - 70,
                width: cardRect.width,
                child: Opacity(opacity: titleAlpha, child: titleChild),
              ),
            for (final item in items) ...<Widget>[
              () {
                final cur = Rect.lerp(item.fromRect, item.toRect, progress)!;
                final iconAlpha = item.isPrimaryNine
                    ? 1.0
                    : ((progress - 0.22) / 0.78).clamp(0.0, 1.0);
                if (iconAlpha <= 0.01) return const SizedBox.shrink();
                return Positioned(
                  left: cur.left,
                  top: cur.top,
                  width: cur.width,
                  height: cur.height,
                  child: IgnorePointer(
                    child: iconAlpha < 0.999
                        ? Opacity(opacity: iconAlpha, child: item.icon)
                        : item.icon,
                  ),
                );
              }(),
              if (item.label != null && labelAlpha > 0.02)
                () {
                  final cur = Rect.lerp(item.fromRect, item.toRect, progress)!;
                  return Positioned(
                    left: cur.center.dx - cellW / 2,
                    top: cur.bottom + 12.0,
                    width: cellW,
                    child: IgnorePointer(
                      child: Opacity(opacity: labelAlpha, child: item.label!),
                    ),
                  );
                }(),
            ],
          ],
        );
      },
    );
  }
}
