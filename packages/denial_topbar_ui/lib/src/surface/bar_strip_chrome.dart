import 'dart:math' as math;

import 'package:denial_design/kit_bar_backdrop.dart' show KitBarBackdropSample;
import 'package:denial_design/kit_springs.dart' show Sprung;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/shell.dart' show ShellOverlayHost;
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show BarCapsuleGroupSpec, ShellSurfaceMaterial;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent, kMiddleMouseButton;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_ground.dart';
import '../bar_menu.dart';
import '../bar_parts.dart';
import '../bar_segments.dart';
import '../bar_settings.dart';
import '../bar_tokens.dart';
import 'bar_indicators_pill.dart';
import 'bar_live_edit_slot.dart';
import 'bar_row_overflow.dart';
import 'bar_strip_builders.dart';
import 'bar_strip_instance_resolver.dart';

/// Builds the full menu bar chrome body (interactive zone plates / continuous
/// strip, [BarFeather] contrast gradient, embedded [Island] slot, auto-hide
/// sensor + [Sprung] reveal animation, and [ShellScaleViewport]).
Widget buildBarStripScene({
  required BuildContext context,
  required WidgetRef ref,
  required String surfaceId,
  required int monitorId,
  required ShellServices services,
  required ShellSurfaceEnvironment environment,
  required BarSettings settings,
  required PanelEdge side,
  required double thickness,
  required double margin,
  required double bodyHeight,
  required double gap,
  required double islandHeight,
  required Color wallpaper,
  required KitBarBackdropSample? stripSample,
  required Color ink,
  required KitStyle style,
  required ShellThemeData theme,
  required Map<String, BarPartBuilder> builders,
  required List<String> allSiblings,
  required bool islandAvailable,
  required bool workspaceInIsland,
  required Widget? island,
  required bool hidden,
  required bool attached,
  required Set<int> overPlates,
  required VoidCallback onControlCenter,
  required VoidCallback onClockTap,
  required VoidCallback onOpenBarSettings,
  required void Function(int delta) onStepWorkspace,
  required void Function(String id, GlobalKey anchor, List<Widget> items)
  onOpenOverflow,
  required VoidCallback onHoverChanged,
  required VoidCallback onTouchDown,
  required void Function(bool over) onIslandHover,
  required void Function(bool over) onSensorHover,
  required void Function(bool touch) onSensorTap,
  required double shadowExtent,
  double? backgroundOpacity,
  ShellSurfaceMaterial? surfaceMaterial,
  BorderRadius? customBorderRadius,
  double? lengthPercent,
  String? align,
  List<BarCapsuleGroupSpec> capsuleGroups = const <BarCapsuleGroupSpec>[],
  GlobalKey? stripKey,
  GlobalKey Function(int zoneIndex, int itemIndex, String partId)? slotKeyFor,
  Widget? backdropProbe,
}) {
  final horizontal = side.isHorizontal;
  final zones = settings.zones;
  final centerIds = island == null
      ? zones.center
      : zones.center.contains(BarPart.island)
      ? zones.center
      : const <String>[BarPart.island];
  final radius =
      customBorderRadius ??
      (attached || settings.cap == BarCap.square
          ? BorderRadius.zero
          : BorderRadius.circular(settings.cornerRadius));
  final compact = settings.barCompactMode;
  final density = style.density.clamp(0.75, 1.35);
  final pad = settings.contentPadding * density * (compact ? 0.65 : 1.0);

  EdgeInsets along(double before, double after) => horizontal
      ? EdgeInsets.only(left: before, right: after)
      : EdgeInsets.only(top: before, bottom: after);

  final zoneSlotRefs = <int, List<BarSlotSpanRef>>{
    0: <BarSlotSpanRef>[],
    1: <BarSlotSpanRef>[],
    2: <BarSlotSpanRef>[],
  };

  List<Widget> buildRow(
    List<String> ids,
    Color rowInk, {
    required bool flexible,
    required int zoneIndex,
    int zoneIndexOffset = 0,
  }) => buildBarZoneChildren(
    ids: ids,
    ink: rowInk,
    flexible: flexible,
    horizontal: horizontal,
    gap: gap,
    bodyHeight: bodyHeight,
    side: side,
    settings: settings,
    builders: builders,
    allSiblings: allSiblings,
    monitorId: monitorId,
    services: services,
    environment: environment,
    islandAvailable: islandAvailable,
    workspaceInIsland: workspaceInIsland,
    dockTileClock: false,
    surfaceId: surfaceId,
    zoneIndex: zoneIndex,
    zoneIndexOffset: zoneIndexOffset,
    capsuleGroups: capsuleGroups,
    outSlotRefs: zoneSlotRefs[zoneIndex],
    slotKeyFor: slotKeyFor,
    barStripKey: stripKey,
  );

  Widget wrapZoneDropTarget(int zoneIndex, List<String> ids, Widget zoneChild) =>
      BarZoneDropTarget(
        surfaceId: surfaceId,
        monitorId: monitorId,
        outputName: environment.output.name,
        zoneIndex: zoneIndex,
        horizontal: horizontal,
        bodyHeight: bodyHeight,
        rawZoneLength: ids.length,
        slotRefs: zoneSlotRefs[zoneIndex]!,
        ink: ink,
        child: zoneChild,
      );

  Widget interactive(int plate, String label, Widget child) {
    final bodyChild = Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown:
                settings.barEmptyMiddleClickAction == BarEmptyClickAction.none
                ? null
                : (event) {
                    if (event.buttons & kMiddleMouseButton != 0) {
                      runEmptyBarClickAction(
                        ref,
                        action: settings.barEmptyMiddleClickAction,
                        monitorId: monitorId,
                        onControlCenter: onControlCenter,
                        onNotifications: onClockTap,
                      );
                    }
                  },
            onPointerSignal:
                settings.barEmptyScrollAction == BarEmptyScrollAction.none
                ? null
                : (event) {
                    if (event is PointerScrollEvent) {
                      runEmptyBarScrollAction(
                        ref,
                        action: settings.barEmptyScrollAction,
                        dy: event.scrollDelta.dy,
                        services: services,
                        output: environment.output,
                        stepWorkspace: onStepWorkspace,
                      );
                    }
                  },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap:
                  settings.barEmptyDoubleClickAction == BarEmptyClickAction.none
                  ? null
                  : () => runEmptyBarClickAction(
                      ref,
                      action: settings.barEmptyDoubleClickAction,
                      monitorId: monitorId,
                      onControlCenter: onControlCenter,
                      onNotifications: onClockTap,
                    ),
              onSecondaryTapUp: (details) => showBarMenu(
                ref: ref,
                panelId: 'context',
                at: details.globalPosition,
                entries: (context) => buildBarStripContextMenu(
                  context,
                  monitorId: monitorId,
                  onOpenBarSettings: onOpenBarSettings,
                ),
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        child,
      ],
    );
    return ShellInputRegion(
      debugLabel: label,
      child: MouseRegion(
        onEnter: (_) {
          overPlates.add(plate);
          onHoverChanged();
        },
        onExit: (_) {
          overPlates.remove(plate);
          onHoverChanged();
        },
        child: Listener(
          onPointerDown: (event) {
            if (event.kind != PointerDeviceKind.mouse) onTouchDown();
          },
          child: bodyChild,
        ),
      ),
    );
  }

  final separate = settings.shape == BarShape.islands;
  overPlates.removeWhere(
    (plate) => separate
        ? (plate == 1 ? centerIds : zones.zone(plate)).isEmpty
        : plate != 0,
  );
  final arrow = settings.cap == BarCap.arrow;
  final axis = horizontal ? Axis.horizontal : Axis.vertical;

  final Widget bar;
  if (separate) {
    final base = BarGroundLayer.baseFor(
      wallpaper,
      settings,
      theme,
      archetype: style.archetype,
    );
    final alternate = BarGroundLayer.alternateFor(base, theme);
    final plain = settings.ground == BarGround.none;
    Widget? zonePlate(int zone, List<String> ids) {
      if (ids.isEmpty) {
        if (!kitDesktopEditMode.value) return null;
        return interactive(
          zone,
          'denial_topbar.zone.$surfaceId.$zone',
          wrapZoneDropTarget(zone, ids, const SizedBox.shrink()),
        );
      }
      final Widget plate;
      if (arrow) {
        final runs = BarZones.segments(ids);
        if (runs.isEmpty) return null;
        final edges = barZoneEdges(zone, runs.length);
        final depth = barArrowDepth(bodyHeight);
        var segOffset = 0;
        plate = Flex(
          direction: axis,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (var index = 0; index < runs.length; index++)
              () {
                final curOffset = segOffset;
                segOffset += runs[index].length + 1;
                return BarGroundLayer(
                  settings: settings,
                  borderRadius: BorderRadius.zero,
                  backdrop: wallpaper,
                  stripSample: stripSample,
                  edges: edges[index],
                  side: side,
                  fill: index.isOdd ? alternate : null,
                  opacityOverride: backgroundOpacity,
                  surfaceId: surfaceId,
                  surfaceMaterial: surfaceMaterial,
                  child: Padding(
                    padding: along(
                      pad + barEdgeInset(edges[index].left, depth),
                      pad + barEdgeInset(edges[index].right, depth),
                    ),
                    child: Flex(
                      direction: axis,
                      mainAxisSize: MainAxisSize.min,
                      children: buildRow(
                        runs[index],
                        index.isOdd && !plain
                            ? BarGroundLayer.inkOn(alternate)
                            : ink,
                        flexible: false,
                        zoneIndex: zone,
                        zoneIndexOffset: curOffset,
                      ),
                    ),
                  ),
                );
              }(),
          ],
        );
      } else {
        final runs = BarZones.segments(ids);
        if (runs.length > 1) {
          final sepGap = math.max(gap, 6.0);
          var segOffset = 0;
          plate = Flex(
            direction: axis,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var index = 0; index < runs.length; index++) ...<Widget>[
                if (index > 0) SizedBox.square(dimension: sepGap),
                () {
                  final curOffset = segOffset;
                  segOffset += runs[index].length + 1;
                  return BarGroundLayer(
                    settings: settings,
                    borderRadius: radius,
                    backdrop: wallpaper,
                    stripSample: stripSample,
                    side: side,
                    opacityOverride: backgroundOpacity,
                    surfaceId: surfaceId,
                    surfaceMaterial: surfaceMaterial,
                    child: Padding(
                      padding: along(pad, pad),
                      child: Flex(
                        direction: axis,
                        mainAxisSize: MainAxisSize.min,
                        children: buildRow(
                          runs[index],
                          ink,
                          flexible: false,
                          zoneIndex: zone,
                          zoneIndexOffset: curOffset,
                        ),
                      ),
                    ),
                  );
                }(),
              ],
            ],
          );
        } else {
          plate = BarGroundLayer(
            settings: settings,
            borderRadius: radius,
            backdrop: wallpaper,
            stripSample: stripSample,
            side: side,
            opacityOverride: backgroundOpacity,
            surfaceId: surfaceId,
            surfaceMaterial: surfaceMaterial,
            child: Padding(
              padding: along(pad, pad),
              child: Flex(
                direction: axis,
                mainAxisSize: MainAxisSize.min,
                children: buildRow(
                  ids,
                  ink,
                  flexible: false,
                  zoneIndex: zone,
                ),
              ),
            ),
          );
        }
      }
      return interactive(
        zone,
        'denial_topbar.zone.$surfaceId.$zone',
        wrapZoneDropTarget(zone, ids, plate),
      );
    }

    bar = BarRow(
      horizontal: horizontal,
      leading: <Widget>[?zonePlate(0, zones.start)],
      centre: zones.center.contains(BarPart.island) && island != null
          ? zonePlate(1, const <String>[BarPart.island])
          : zonePlate(1, centerIds),
      trailing: <Widget>[?zonePlate(2, zones.end)],
      bodyHeight: bodyHeight,
      ink: ink,
      onOpenOverflow: onOpenOverflow,
    );
  } else {
    Widget? buildCenterContent() {
      if (centerIds.isEmpty) return null;
      final children = buildRow(centerIds, ink, flexible: false, zoneIndex: 1);
      if (centerIds.length >= 2 &&
          centerIds.contains(BarPart.indicators) &&
          children.length >= 2) {
        return BarCenterAnchorRow(
          horizontal: horizontal,
          anchor: children.first,
          companions: children.sublist(1),
          gap: gap,
        );
      }
      return Flex(
        direction: axis,
        mainAxisSize: MainAxisSize.min,
        children: children,
      );
    }

    final Widget content = BarRow(
      horizontal: horizontal,
      leading: buildRow(zones.start, ink, flexible: true, zoneIndex: 0),
      centre: buildCenterContent(),
      trailing: buildRow(zones.end, ink, flexible: true, zoneIndex: 2),
      bodyHeight: bodyHeight,
      ink: ink,
      onOpenOverflow: onOpenOverflow,
      wrapZone: (zoneIdx, zoneWidget) => wrapZoneDropTarget(
        zoneIdx,
        zoneIdx == 1 ? centerIds : zones.zone(zoneIdx),
        zoneWidget,
      ),
    );
    final hosted = BarHost(builders: builders, child: content);
    final padding = attached
        ? EdgeInsets.zero
        : switch (side) {
            PanelEdge.bottom => EdgeInsets.fromLTRB(margin, 0, margin, margin),
            PanelEdge.left => EdgeInsets.fromLTRB(margin, margin, 0, margin),
            PanelEdge.right => EdgeInsets.fromLTRB(0, margin, margin, margin),
            _ => EdgeInsets.fromLTRB(margin, margin, margin, 0),
          };
    final ends = arrow ? const (left: BarEdge.point, right: BarEdge.point) : null;
    final clear = arrow
        ? barEdgeInset(BarEdge.point, barArrowDepth(bodyHeight))
        : 0.0;
    bar = interactive(
      0,
      'denial_topbar.bar.$surfaceId',
      Padding(
        padding: padding,
        child: BarGroundLayer(
          settings: settings,
          borderRadius: radius,
          backdrop: wallpaper,
          stripSample: stripSample,
          edges: ends,
          opacityOverride: backgroundOpacity,
          concaveEdge: settings.concaveEdge && attached,
          side: side,
          surfaceId: surfaceId,
          surfaceMaterial: surfaceMaterial,
          child: pad + clear == 0
              ? hosted
              : Padding(
                  padding: along(pad + clear, pad + clear),
                  child: hosted,
                ),
        ),
      ),
    );
  }

  final hostedBar = separate ? BarHost(builders: builders, child: bar) : bar;
  final feather = BarFeather(
    tint: ink == const Color(0xffffffff)
        ? const Color(BarTokens.plateDark)
        : const Color(BarTokens.plateLight),
    height: bodyHeight,
    visible: settings.ground == BarGround.none && horizontal,
    side: side,
  );
  final stripAlignment = switch (side) {
    PanelEdge.bottom => Alignment.bottomCenter,
    PanelEdge.left => Alignment.centerLeft,
    PanelEdge.right => Alignment.centerRight,
    _ => Alignment.topCenter,
  };
  final sizedBar = horizontal
      ? SizedBox(key: stripKey, height: thickness, child: hostedBar)
      : SizedBox(key: stripKey, width: thickness, child: hostedBar);
  final showLengthHandles =
      kitDesktopEditMode.value &&
      (settings.shape != BarShape.strip ||
          (lengthPercent != null && lengthPercent < 99.9));
  final strip = LayoutBuilder(
    builder: (context, constraints) {
      final maxMain = horizontal
          ? (constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : MediaQuery.sizeOf(context).width)
          : (constraints.maxHeight.isFinite
                ? constraints.maxHeight
                : MediaQuery.sizeOf(context).height);
      final effPct = (lengthPercent ?? 100.0).clamp(20.0, 100.0).toDouble();
      final barWithHandles = !showLengthHandles
          ? sizedBar
          : Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                sizedBar,
                Positioned(
                  left: horizontal ? -12 : 0,
                  top: horizontal ? 0 : -12,
                  bottom: horizontal ? 0 : null,
                  right: horizontal ? null : 0,
                  child: Center(
                    child: BarLengthDragHandle(
                      surfaceId: surfaceId,
                      isLeading: true,
                      horizontal: horizontal,
                      maxMainExtent: maxMain,
                      currentLengthPercent: effPct,
                      align: align,
                    ),
                  ),
                ),
                Positioned(
                  right: horizontal ? -12 : 0,
                  bottom: horizontal ? 0 : -12,
                  top: horizontal ? 0 : null,
                  left: horizontal ? null : 0,
                  child: Center(
                    child: BarLengthDragHandle(
                      surfaceId: surfaceId,
                      isLeading: false,
                      horizontal: horizontal,
                      maxMainExtent: maxMain,
                      currentLengthPercent: effPct,
                      align: align,
                    ),
                  ),
                ),
              ],
            );
      return Align(
        alignment: stripAlignment,
        child: wrapBarStripLengthAlign(
          child: barWithHandles,
          horizontal: horizontal,
          lengthPercent: lengthPercent,
          align: align,
        ),
      );
    },
  );

  final body = Stack(
    children: <Widget>[
      if (settings.ground == BarGround.none && horizontal)
        Positioned(
          left: 0,
          right: 0,
          top: side == PanelEdge.bottom ? null : 0,
          bottom: side == PanelEdge.bottom ? 0 : null,
          height: thickness + 14,
          child: IgnorePointer(child: feather),
        ),
      strip,
      if (island != null)
        Positioned(
          left: 0,
          right: 0,
          top: settings.islandNotch && side == PanelEdge.top
              ? 0
              : margin + (bodyHeight - islandHeight) / 2,
          child: Align(
            alignment: Alignment.topCenter,
            child: MouseRegion(
              onEnter: (_) => onIslandHover(true),
              onExit: (_) => onIslandHover(false),
              child: island,
            ),
          ),
        ),
    ],
  );

  final away = thickness + shadowExtent;
  final direction = switch (side) {
    PanelEdge.bottom => const Offset(0, 1),
    PanelEdge.left => const Offset(-1, 0),
    PanelEdge.right => const Offset(1, 0),
    _ => const Offset(0, -1),
  };
  const d = Motion.snappy;
  final tuning = KitSpringTuning(
    d.stiffness / d.mass,
    d.damping / (2 * math.sqrt(d.stiffness * d.mass)),
  );

  final sceneBody = Stack(
    children: <Widget>[
      if (backdropProbe != null) backdropProbe,
      if (hidden)
        Positioned(
          left: horizontal ? 0 : (side == PanelEdge.left ? 0 : null),
          right: horizontal ? 0 : (side == PanelEdge.right ? 0 : null),
          top: !horizontal ? 0 : (side == PanelEdge.top ? 0 : null),
          bottom: !horizontal ? 0 : (side == PanelEdge.bottom ? 0 : null),
          child: ShellInputRegion(
            debugLabel: 'denial_topbar.sensor.$surfaceId',
            child: MouseRegion(
              onEnter: (_) => onSensorHover(true),
              onExit: (_) => onSensorHover(false),
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (event) =>
                    onSensorTap(event.kind != PointerDeviceKind.mouse),
                child: SizedBox(
                  width: horizontal ? double.infinity : thickness,
                  height: horizontal ? thickness : double.infinity,
                ),
              ),
            ),
          ),
        ),
      Positioned.fill(
        child: Sprung(
          target: hidden ? 1 : 0,
          tuning: tuning,
          builder: (context, t, child) => Transform.translate(
            offset: direction * (away * t),
            child: Opacity(
              opacity: (1 - t * 0.6).clamp(0.0, 1.0),
              child: IgnorePointer(ignoring: hidden, child: child),
            ),
          ),
          child: body,
        ),
      ),
    ],
  );

  final scoped = MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(settings.textScale),
    ),
    child: KitThemed(child: sceneBody),
  );
  final relativeScale = resolveKitScale(
        environment.shellScale,
        kitShellScale.value,
      ) /
      (environment.shellScale > 0 ? environment.shellScale : 1.0);
  return (relativeScale - 1.0).abs() > 0.005
      ? ShellScaleViewport(
          scale: relativeScale,
          child: ShellOverlayHost(child: scoped),
        )
      : scoped;
}
