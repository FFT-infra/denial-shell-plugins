import 'dart:math' as math;

import 'package:denial_design/desktop_snap_engine.dart' show DesktopRect;
import 'package:denial_design/kit_l10n.dart' show kitLocaleOverride;
import 'package:denial_design/kit_output_target.dart' show isTargetOutputActive;
import 'package:denial_design/kit_style.dart'
    show
        KitBarMonitorOverride,
        KitScaleScope,
        KitThemed,
        kitBarMonitorOverrides,
        kitDesktopEditMode,
        kitDockEnabled,
        kitDockMonitorOverrides,
        kitGlassBatterySaver,
        kitIslandMonitorOverrides,
        kitLowBatteryActive,
        kitMonitorSyncEnabled,
        kitShellScale,
        resolveKitScale;
import 'package:denial_flutter_sdk/input.dart'
    show ShellInputBelowWindows, ShellInputRegion;
import 'package:denial_flutter_sdk/models.dart' show DisplayOutput, PanelEdge;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show displayLayoutProvider, shellControllerProvider;
import 'package:denial_flutter_sdk/surfaces.dart'
    show ShellScaleViewport, ShellSurfaceEnvironment, ShellSurfacePlacement;
import 'package:denial_module_engine/kit_module_runtime.dart'
    show
        KitActionShortcutsScope,
        KitModPanelCallbacks,
        KitModPanelScope,
        KitModRenderer,
        ShellSurfaceHostScope;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/kit_action_registry.dart' show kitActions;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_hud.dart' show BarHudOverlayHost;
import '../bar_preferences.dart' show barSettingsProvider;
import '../bar_settings.dart' show BarSettings, BarSide;
import '../bar_tokens.dart';
import '../desktop/desktop_icons_layer.dart';
import '../desktop/desktop_icons_prefs.dart';
import '../island/island.dart' show islandReach;
import '../launcher/launchpad_prefs.dart';
import '../launcher/launchpad_warm_host.dart';
import 'bar_chrome_shell.dart';
import 'desktop_canvas_guides_overlay.dart';
import 'shell_fullscreen_reveal.dart';
import 'shell_notification_banner_host.dart';
import 'package:denial_window_frame_ui/denial_window_frame_ui.dart';
import 'desktop_reveal_controller.dart';
import 'desktop_visibility_gate.dart';
import 'dock_minimize_genie_overlay.dart';
import 'screen_corners_overlay.dart';
import 'screenshot_floating_card.dart';
import 'screenshot_selection_overlay.dart';
import 'stage_manager_overlay.dart';
import 'shell_ime_candidate_overlay.dart';
import 'shell_ime_switch_hud.dart';
import 'shell_overlay_slot_policy.dart';
import 'window_switcher_overlay.dart';
import 'shell_desktop_layer_helper.dart';
import 'shell_desktop_widgets_store.dart';
import 'shell_manifest_work_area.dart';
import 'shell_runtime_controller.dart';
import 'shell_toast_host.dart';

PanelEdge _panelEdgeFromSurfaceEdge(ShellSurfaceEdge edge) => switch (edge) {
  ShellSurfaceEdge.top => PanelEdge.top,
  ShellSurfaceEdge.bottom => PanelEdge.bottom,
  ShellSurfaceEdge.left => PanelEdge.left,
  ShellSurfaceEdge.right => PanelEdge.right,
};

/// Generic multi-instance Scene Layer Host mounting all enabled surfaces of
/// the active [ShellManifest] belonging to [layer] (`desktop`,
/// `desktopControls`, or `aboveWindows`) with zero preset-specific branches.
class ShellLayerHost extends ConsumerStatefulWidget {
  const ShellLayerHost({
    required this.layer,
    required this.environment,
    required this.services,
    super.key,
  });

  final ShellSurfaceLayerSpec layer;
  final ShellSurfaceEnvironment environment;
  final ShellServices services;

  @override
  ConsumerState<ShellLayerHost> createState() => _ShellLayerHostState();
}

class _ShellLayerHostState extends ConsumerState<ShellLayerHost> {
  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    kitPreset.addListener(_onChanged);
    kitLocaleOverride.addListener(_onChanged);
    shellManifestRegistry.addListener(_onChanged);
    shellSurfaceRuntime.addListener(_onChanged);
    shellSurfaceInstances.addListener(_onChanged);
    kitShellScale.addListener(_onChanged);
    kitDesktopEditMode.addListener(_onChanged);
    kitActions.addListener(_onChanged);
    if (widget.layer == ShellSurfaceLayerSpec.aboveWindows) {
      kitBarMonitorOverrides.addListener(_onChanged);
      kitDockMonitorOverrides.addListener(_onChanged);
      kitIslandMonitorOverrides.addListener(_onChanged);
      kitMonitorSyncEnabled.addListener(_onChanged);
      kitDockEnabled.addListener(_onChanged);
      shellLaunchpadRuntime.addListener(_onChanged);
      shellLaunchpadPrefs.addListener(_onChanged);
      kitFullscreenTopRevealedOutputs.addListener(_onChanged);
    } else {
      userDesktopWidgets.addListener(_onChanged);
      desktopSurfaceGeoVersion.addListener(_onChanged);
      selectedDesktopWidgetIds.addListener(_onChanged);
      desktopEditGridEnabled.addListener(_onChanged);
      kitLowBatteryActive.addListener(_onChanged);
      kitGlassBatterySaver.addListener(_onChanged);
      if (widget.layer == ShellSurfaceLayerSpec.desktop) {
        _lastDesktopWidgetDrag = _isDesktopWidgetDrag;
        shellCrossSurfaceDragBus.addListener(_onCrossSurfaceDragChanged);
        kitDesktopIconsRevision.addListener(_onChanged);
        kitDockEnabled.addListener(_onChanged);
      }
    }
  }

  @override
  void dispose() {
    kitPreset.removeListener(_onChanged);
    kitLocaleOverride.removeListener(_onChanged);
    shellManifestRegistry.removeListener(_onChanged);
    shellSurfaceRuntime.removeListener(_onChanged);
    shellSurfaceInstances.removeListener(_onChanged);
    kitShellScale.removeListener(_onChanged);
    kitDesktopEditMode.removeListener(_onChanged);
    kitActions.removeListener(_onChanged);
    if (widget.layer == ShellSurfaceLayerSpec.aboveWindows) {
      kitBarMonitorOverrides.removeListener(_onChanged);
      kitDockMonitorOverrides.removeListener(_onChanged);
      kitIslandMonitorOverrides.removeListener(_onChanged);
      kitMonitorSyncEnabled.removeListener(_onChanged);
      kitDockEnabled.removeListener(_onChanged);
      shellLaunchpadRuntime.removeListener(_onChanged);
      shellLaunchpadPrefs.removeListener(_onChanged);
      kitFullscreenTopRevealedOutputs.removeListener(_onChanged);
    } else {
      userDesktopWidgets.removeListener(_onChanged);
      desktopSurfaceGeoVersion.removeListener(_onChanged);
      selectedDesktopWidgetIds.removeListener(_onChanged);
      desktopEditGridEnabled.removeListener(_onChanged);
      kitLowBatteryActive.removeListener(_onChanged);
      kitGlassBatterySaver.removeListener(_onChanged);
      if (widget.layer == ShellSurfaceLayerSpec.desktop) {
        shellCrossSurfaceDragBus.removeListener(_onCrossSurfaceDragChanged);
        kitDesktopIconsRevision.removeListener(_onChanged);
        kitDockEnabled.removeListener(_onChanged);
      }
    }
    super.dispose();
  }

  bool _surfaceVisible(
    ShellSurfaceSpec surface,
    ShellSurfaceEnvironment env,
    int totalOutputCount, {
    required bool isActiveOutput,
  }) {
    if (!surface.enabled) return false;
    if (shellSurfaceRuntime.isHidden(env.output.name, surface.id)) return false;
    if (env.locked || env.wallpaperSelectorVisible) return false;
    final fullscreenTopBarReveal =
        surface.role == ShellSurfaceRole.bar &&
        surface.placement.edge == ShellSurfaceEdge.top &&
        kitFullscreenTopRevealedOutputs.value.contains(env.output.name);
    if (surface.lifecycle.hideOnFullscreen &&
        !fullscreenTopBarReveal &&
        env.fullscreen &&
        !env.overview &&
        !env.desktopVisible) {
      return false;
    }
    if (!surface.lifecycle.showInOverview && env.overview) return false;
    if (!surface.lifecycle.showOnDesktop && env.desktopVisible) return false;
    return surface.outputs.matches(
      outputName: env.output.name,
      isPrimary: env.isMainOutput,
      isActive: isActiveOutput,
      inputOnly: env.output.inputOnly,
      totalOutputCount: totalOutputCount,
    );
  }

  List<ShellSurfaceSpec> _collectDesktopMatching(
    List<ShellSurfaceSpec> manifestMatch,
    ShellSurfaceEnvironment env, {
    required bool includeUserDesktopWidgets,
  }) {
    if (widget.layer != ShellSurfaceLayerSpec.desktop) return manifestMatch;
    setDesktopOutputSize(
      env.output.name,
      env.output.logicalRect.width,
      env.output.logicalRect.height,
    );
    final combined = <ShellSurfaceSpec>[
      ...manifestMatch,
      if (includeUserDesktopWidgets)
        ...buildUserDesktopWidgetSurfaces(
          desktopWidgetsForOutput(
            env.output.name,
            isMainOutput: env.isMainOutput,
          ),
        ),
    ];
    final indexed = <({int idx, int z, ShellSurfaceSpec spec})>[
      for (var i = 0; i < combined.length; i++)
        (
          idx: i,
          z: (combined[i].config['zOrder'] as num?)?.toInt() ?? 0,
          spec: combined[i],
        ),
    ]..sort((a, b) => a.z != b.z ? a.z.compareTo(b.z) : a.idx.compareTo(b.idx));
    return <ShellSurfaceSpec>[for (final entry in indexed) entry.spec];
  }

  Widget _buildAboveWindowsSurface({
    required ShellSurfaceSpec surface,
    required ShellSurfaceEnvironment env,
    required ShellManifestReservationResult reservations,
    required ShellRect workArea,
    List<KitModDataSource> manifestDataSources = const <KitModDataSource>[],
  }) {
    final edgeOffset = reservations.edgeOffsetFor(env.output.name, surface.id);
    if (surface.role == ShellSurfaceRole.dock) {
      final isNativeDock =
          surface.root.kind == KitModNodeKind.atom &&
          surface.root.atomId == 'dock.surface';
      if (isNativeDock) {
        return Positioned.fill(
          child: ShellSurfaceHostScope(
            surface: surface,
            environment: env,
            services: widget.services,
            edgeOffset: edgeOffset,
            workArea: workArea,
            child: KitModRenderer(
              key: ValueKey<String>('${env.output.name}:${surface.id}'),
              spec: surface.toModSpec(manifestDataSources: manifestDataSources),
              host: KitModHost.dock,
              interactive: true,
            ),
          ),
        );
      }
      final dockThickness = math.max(
        36.0,
        surface.placement.thickness +
            surface.placement.insets.top +
            surface.placement.insets.bottom,
      );
      return _positionedEdgeBox(
        outputRect: env.output.logicalRect,
        edge: surface.placement.edge,
        thickness: dockThickness,
        edgeOffset: edgeOffset,
        child: ShellInputRegion(
          debugLabel: 'denial_shell.dock.${surface.id}',
          child: ShellSurfaceHostScope(
            surface: surface,
            environment: env,
            services: widget.services,
            edgeOffset: edgeOffset,
            workArea: workArea,
            child: KitModPanelScope(
              callbacks: KitModPanelCallbacks(
                surfaceId: surface.id,
                output: env.output,
              ),
              child: BarChromeShell(
                surface: surface,
                outputName: env.output.name,
                edge: _panelEdgeFromSurfaceEdge(surface.placement.edge),
                thickness: dockThickness,
                child: KitModRenderer(
                  key: ValueKey<String>('${env.output.name}:${surface.id}'),
                  spec: surface.toModSpec(
                    manifestDataSources: manifestDataSources,
                  ),
                  host: KitModHost.dock,
                  interactive: true,
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (surface.role == ShellSurfaceRole.bar) {
      final isNativeBarStrip =
          surface.root.kind == KitModNodeKind.atom &&
          surface.root.atomId == 'bar.strip';
      if (isNativeBarStrip) {
        final isPrimaryBar = surface.slot == 'primaryBar';
        final layout = env.settings.layout;
        final barSettings =
            ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
        final inst = shellSurfaceInstances.byId(surface.id);
        final monOv = isPrimaryBar
            ? kitBarMonitorOverrides.of(env.output.name)
            : KitBarMonitorOverride.empty;
        final applyMon =
            isPrimaryBar && (!kitMonitorSyncEnabled.value || monOv.hasOverrides);
        if ((inst != null && !inst.enabled) || (applyMon && monOv.hidden)) {
          return const SizedBox.shrink();
        }
        final isOverride = shellManifestRegistry.activeOverrideId != null;
        final configuredSide = applyMon && monOv.barSide != null
            ? BarSide.parse(monOv.barSide)
            : (inst != null
                  ? BarSide.parse(inst.edge.name)
                  : barSettings.barSide);
        final side = resolveBarStripPanelEdge(
          surface: surface,
          configuredSide: configuredSide,
          layout: layout,
          isOverrideActive: isOverride || !isPrimaryBar,
        );
        if (side == PanelEdge.hidden) return const SizedBox.shrink();
        if (isPrimaryBar &&
            layout.systemBarOutputNames.isNotEmpty &&
            inst?.outputs.names.isEmpty != false &&
            !env.outputSelected(layout.systemBarOutputNames)) {
          return const SizedBox.shrink();
        }
        final rel =
            resolveKitScale(env.shellScale, kitShellScale.value) /
            (env.shellScale > 0 ? env.shellScale : 1.0);
        final scalePad = rel > 1.0 ? rel : 1.0;
        final lockThickness = surface.config['lockThickness'] == true;
        final baseThickness =
            (applyMon && monOv.barHeight != null)
            ? monOv.barHeight!
            : (inst?.thickness ??
                  ((!isPrimaryBar || (isOverride && lockThickness)) &&
                          surface.placement.thickness > 0
                      ? surface.placement.thickness
                      : (barSettings.barHeight ?? layout.systemBarThickness)));
        final allowIslandReach = side == PanelEdge.top &&
            !(applyMon && monOv.hideIsland) &&
            (isPrimaryBar
                ? barSettings.islandEnabled
                : (inst?.centerItems?.contains('island') ?? false));
        final rawBounds = ShellSurfacePlacement.edgeBounds(
          Offset.zero & env.output.logicalRect.size,
          side,
          (math.max(baseThickness, 48.0) +
                  BarTokens.shadowExtent +
                  (allowIslandReach ? islandReach : 0)) *
              scalePad,
        );
        final bounds = edgeOffset <= 0
            ? rawBounds
            : switch (side) {
                PanelEdge.top => rawBounds.translate(0, edgeOffset),
                PanelEdge.bottom => rawBounds.translate(0, -edgeOffset),
                PanelEdge.left => rawBounds.translate(edgeOffset, 0),
                PanelEdge.right => rawBounds.translate(-edgeOffset, 0),
                PanelEdge.hidden => rawBounds,
              };
        Widget barChild = ShellSurfaceHostScope(
          surface: surface,
          environment: env,
          services: widget.services,
          edgeOffset: edgeOffset,
          workArea: workArea,
          child: KitModRenderer(
            key: ValueKey<String>('${env.output.name}:${surface.id}'),
            spec: surface.toModSpec(manifestDataSources: manifestDataSources),
            host: KitModHost.bar,
            interactive: true,
          ),
        );
        if (env.fullscreen &&
            side == PanelEdge.top &&
            kitFullscreenTopRevealedOutputs.value.contains(env.output.name)) {
          final h = (barSettings.barHeight ??
                  (surface.placement.thickness > 0
                      ? surface.placement.thickness
                      : baseThickness)) +
              surface.placement.insets.top +
              5.0;
          barChild = wrapFullscreenRevealedTopBar(
            context: context,
            outputName: env.output.name,
            barHeight: math.max(24.0, h),
            child: barChild,
          );
        }
        return Positioned.fromRect(rect: bounds, child: barChild);
      }

      final thickness = math.max(
        24.0,
        surface.placement.thickness +
            surface.placement.insets.top +
            surface.placement.insets.bottom,
      );
      return _positionedEdgeBox(
        outputRect: env.output.logicalRect,
        edge: surface.placement.edge,
        thickness: thickness,
        edgeOffset: edgeOffset,
        child: ShellInputRegion(
          debugLabel: 'denial_shell.bar.${surface.id}',
          child: ShellSurfaceHostScope(
            surface: surface,
            environment: env,
            services: widget.services,
            edgeOffset: edgeOffset,
            workArea: workArea,
            child: KitModPanelScope(
              callbacks: KitModPanelCallbacks(
                surfaceId: surface.id,
                output: env.output,
              ),
              child: BarChromeShell(
                surface: surface,
                outputName: env.output.name,
                edge: _panelEdgeFromSurfaceEdge(surface.placement.edge),
                thickness: thickness,
                child: KitModRenderer(
                  key: ValueKey<String>('${env.output.name}:${surface.id}'),
                  spec: surface.toModSpec(
                    manifestDataSources: manifestDataSources,
                  ),
                  host: KitModHost.bar,
                  interactive: true,
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (surface.role == ShellSurfaceRole.island) {
      final inst = shellSurfaceInstances.byId(surface.id);
      final monOv = kitIslandMonitorOverrides.of(env.output.name);
      final applyMon = !kitMonitorSyncEnabled.value || monOv.hasOverrides;
      if ((inst != null && !inst.enabled) || (applyMon && monOv.hidden)) {
        return const SizedBox.shrink();
      }
      final rawMode =
          (applyMon ? monOv.placement : null) ??
          inst?.islandMode ??
          surface.config['islandMode']?.toString() ??
          surface.config['placement']?.toString();
      if (rawMode == 'bar' || rawMode == 'barEmbedded') {
        return const SizedBox.shrink();
      }
      final effectivePlacement = switch (rawMode) {
        'bottomFloating' => ShellSurfacePlacementSpec.relative(
          xNorm: inst?.xNorm ?? 0.5,
          yNorm: inst?.yNorm ?? 0.96,
          pivotX: 0.5,
          pivotY: 1.0,
          coordSpace: ShellCoordSpace.workArea,
          width: surface.placement.width,
          height: surface.placement.height,
        ),
        'cornerHud' => () {
          final pivot = resolveCornerHudPivot(inst?.xNorm, inst?.yNorm);
          return ShellSurfacePlacementSpec.relative(
            xNorm: inst?.xNorm ?? 0.98,
            yNorm: inst?.yNorm ?? 0.03,
            pivotX: pivot.pivotX,
            pivotY: pivot.pivotY,
            coordSpace: ShellCoordSpace.workArea,
            width: surface.placement.width,
            height: surface.placement.height,
          );
        }(),
        'topFloating' => ShellSurfacePlacementSpec.relative(
          xNorm: inst?.xNorm ?? 0.5,
          yNorm: inst?.yNorm ?? 0.02,
          pivotX: 0.5,
          pivotY: 0.0,
          coordSpace: ShellCoordSpace.workArea,
          width: surface.placement.width,
          height: surface.placement.height,
        ),
        _ => surface.placement,
      };
      final outShell = ShellRect(
        left: 0,
        top: 0,
        width: math.max(1.0, env.output.logicalRect.width),
        height: math.max(1.0, env.output.logicalRect.height),
      );
      final base = effectivePlacement.coordSpace == ShellCoordSpace.workArea
          ? ShellRect(
              left: workArea.left - env.output.logicalRect.left,
              top: workArea.top - env.output.logicalRect.top,
              width: workArea.width,
              height: workArea.height,
            )
          : outShell;
      final cw = effectivePlacement.width ?? 420.0;
      final ch = effectivePlacement.height ?? 240.0;
      final rect = effectivePlacement.resolveRelativeRect(
        base: base,
        contentWidth: cw,
        contentHeight: ch,
      );
      Widget content = KitModRenderer(
        key: ValueKey<String>('${env.output.name}:${surface.id}'),
        spec: surface.toModSpec(manifestDataSources: manifestDataSources),
        host: KitModHost.island,
        interactive: true,
      );
      if (surface.material != ShellSurfaceMaterial.frameless) {
        content = BarChromeShell(
          surface: surface,
          outputName: env.output.name,
          edge: _panelEdgeFromSurfaceEdge(surface.placement.edge),
          thickness: ch,
          child: content,
        );
      }
      return Positioned(
        left: rect.left,
        top: rect.top,
        width: rect.width,
        height: rect.height,
        child: ShellInputRegion(
          debugLabel: 'denial_shell.island.${surface.id}',
          child: ShellSurfaceHostScope(
            surface: surface,
            environment: env,
            services: widget.services,
            edgeOffset: 0,
            workArea: workArea,
            child: KitModPanelScope(
              callbacks: KitModPanelCallbacks(
                surfaceId: surface.id,
                output: env.output,
              ),
              child: content,
            ),
          ),
        ),
      );
    }

    if (surface.role == ShellSurfaceRole.osd &&
        !(surface.root.kind == KitModNodeKind.atom &&
            (surface.root.atomId == 'osd.host' ||
                surface.root.atomId == 'osd.watcher'))) {
      if (surface.placement.mode == ShellPlacementMode.anchor &&
          surface.placement.anchor == ShellSurfaceAnchor.fullScreen) {
        return _buildFullScreenOsdSurface(
          surface: surface,
          env: env,
          services: widget.services,
          workArea: workArea,
          manifestDataSources: manifestDataSources,
        );
      }
      final base = ShellRect(
        left: 0,
        top: 0,
        width: math.max(1.0, env.output.logicalRect.width),
        height: math.max(1.0, env.output.logicalRect.height),
      );
      final cw = surface.placement.width ?? 280.0;
      final ch = surface.placement.height ?? 88.0;
      final rect = surface.placement.resolveRelativeRect(
        base: base,
        contentWidth: cw,
        contentHeight: ch,
      );
      Widget osdCard = ShellSurfaceHostScope(
        surface: surface,
        environment: env,
        services: widget.services,
        edgeOffset: 0,
        workArea: workArea,
        child: KitModPanelScope(
          callbacks: KitModPanelCallbacks(
            surfaceId: surface.id,
            output: env.output,
          ),
          child: BarChromeShell(
            surface: surface,
            outputName: env.output.name,
            edge: _panelEdgeFromSurfaceEdge(surface.placement.edge),
            thickness: ch,
            child: KitModRenderer(
              key: ValueKey<String>('${env.output.name}:${surface.id}'),
              spec: surface.toModSpec(manifestDataSources: manifestDataSources),
              host: KitModHost.widget,
              interactive: !surface.lifecycle.clickThrough,
            ),
          ),
        ),
      );
      if (surface.lifecycle.clickThrough) {
        osdCard = IgnorePointer(child: osdCard);
      } else {
        osdCard = ShellInputRegion(
          debugLabel: 'denial_shell.osd.${surface.id}',
          child: osdCard,
        );
      }
      return Positioned(
        left: rect.left,
        top: rect.top,
        width: rect.width,
        height: surface.placement.height != null ? rect.height : null,
        child: osdCard,
      );
    }

    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final env = widget.environment;
    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    if (manifest == null) return const SizedBox.shrink();
    final layoutOutputs =
        ref.watch(displayLayoutProvider)?.outputs ?? const <DisplayOutput>[];
    final realOutputs = layoutOutputs.where((o) => !o.inputOnly).toList();
    final totalOutputs = realOutputs.isEmpty ? 1 : realOutputs.length;
    final focusedMonitorId = ref.watch(
      shellControllerProvider.select((s) => s.foregroundWindow?.monitorId),
    );
    final availableMonitorIds = realOutputs.map((o) => o.monitorId).toList();
    final isActiveOverlayTarget = isTargetOutputActive(
      outputMonitorId: env.output.monitorId,
      isMainOutput: env.isMainOutput,
      focusedMonitorId: focusedMonitorId,
      availableMonitorIds: availableMonitorIds,
    );
    final descriptors = _buildOutputDescriptors(
      env: env,
      realOutputs: realOutputs,
      isActiveOverlayTarget: isActiveOverlayTarget,
      focusedMonitorId: focusedMonitorId,
      availableMonitorIds: availableMonitorIds,
    );
    final res = shellManifestWorkArea.computeForManifest(
      manifest: manifest,
      settings: env.settings.layout,
      outputs: descriptors,
    );
    final workArea = ShellRect(
      left: env.workArea.left,
      top: env.workArea.top,
      width: math.max(1.0, env.workArea.width),
      height: math.max(1.0, env.workArea.height),
    );

    final desktopWidgetsEnabled = manifest.capabilities.desktopWidgets;
    final matching = _collectDesktopMatching(
      <ShellSurfaceSpec>[
        for (final raw in manifest.surfaces)
          () {
            final resolved = raw.resolvedForOutput(env.output.name);
            return resolved;
          }(),
      ].where((resolved) {
        if (resolved.layer != widget.layer) return false;
        final isNativeOsd =
            resolved.role == ShellSurfaceRole.osd &&
            resolved.root.kind == KitModNodeKind.atom &&
            (resolved.root.atomId == 'osd.host' ||
                resolved.root.atomId == 'osd.watcher');
        if (resolved.role == ShellSurfaceRole.panel ||
            resolved.role == ShellSurfaceRole.drawer ||
            isNativeOsd ||
            resolved.role == ShellSurfaceRole.screenCorners) {
          return false;
        }
        return _surfaceVisible(
          resolved,
          env,
          totalOutputs,
          isActiveOutput: isActiveOverlayTarget,
        );
      }).toList(growable: false),
      env,
      includeUserDesktopWidgets: desktopWidgetsEnabled,
    );

    final editing = kitDesktopEditMode.value;
    final isDesktopSurfaceLayer =
        widget.layer == ShellSurfaceLayerSpec.desktop ||
        widget.layer == ShellSurfaceLayerSpec.desktopControls;
    final hasMaximized = isDesktopSurfaceLayer
        ? ref.watch(
            shellControllerProvider.select(
              (s) => s.openAppWindows.any(
                (w) =>
                    w.monitorId == env.output.monitorId &&
                    !w.minimized &&
                    (w.maximized || w.fullscreen),
              ),
            ),
          )
        : false;
    final desktopOccluded = resolveDesktopOccluded(
      env: env,
      hasMaximizedWindowOnOutput: hasMaximized,
      editing: editing,
    );
    final desktopIconsVisible =
        widget.layer == ShellSurfaceLayerSpec.desktop &&
        !env.locked &&
        !env.wallpaperSelectorVisible &&
        effectiveDesktopIconsEnabled(kitPreset.value) &&
        (!kitDesktopIconsPrimaryOutputOnly.value || env.isMainOutput);
    final lowBatteryDowngrade =
        kitGlassBatterySaver.value && kitLowBatteryActive.value;
    final desktopGeo = _resolveDesktopScale(
      env: env,
      workArea: workArea,
      isDesktopSurfaceLayer: isDesktopSurfaceLayer,
    );
    final desktopRelativeScale = desktopGeo.scale;
    final desktopWorkArea = desktopGeo.workArea;
    final outputWidgetBounds = isDesktopSurfaceLayer
        ? _resolveLiveWidgetBounds(
            matching,
            env,
            workArea,
            scale: desktopRelativeScale,
          )
        : const <String, DesktopRect>{};
    final allOutputs = <({String name, Rect logicalRect})>[
      for (final o in realOutputs) (name: o.name, logicalRect: o.logicalRect),
    ];

    final children = <Widget>[
      if (widget.layer == ShellSurfaceLayerSpec.aboveWindows)
        Positioned(
          left: 0,
          top: 0,
          width: 0,
          height: 0,
          child: ShellRuntimeController(
            key: ValueKey<int>(env.output.monitorId),
            environment: env,
            services: widget.services,
          ),
        ),
      if (widget.layer == ShellSurfaceLayerSpec.desktop &&
          !editing &&
          !env.locked &&
          !env.wallpaperSelectorVisible &&
          !_isDesktopWidgetDrag)
        Positioned.fill(
          key: ValueKey<String>('desktop_reveal_backdrop:${env.output.name}'),
          child: DesktopRevealBackdrop(
            monitorId: env.output.monitorId,
            outputRect: env.output.logicalRect,
            services: widget.services,
          ),
        ),
      if (desktopIconsVisible)
        _buildDesktopIconsOverlay(
          env: env,
          workArea: desktopWorkArea,
          manifest: manifest,
          occluded: desktopOccluded,
          editing: editing,
          lowBatteryDowngrade: lowBatteryDowngrade,
          outputWidgetBounds: outputWidgetBounds,
        ),
      if (widget.layer == ShellSurfaceLayerSpec.desktop &&
          desktopWidgetsEnabled &&
          (editing || _isDesktopWidgetDrag) &&
          !env.locked &&
          !env.wallpaperSelectorVisible) ...<Widget>[
        Positioned.fill(
          key: ValueKey<String>('desktop_drop_zone:${env.output.name}'),
          child: ShellDesktopDropZone(
            outputName: env.output.name,
            monitorId: env.output.monitorId,
            outputRect: env.output.logicalRect,
          ),
        ),
        if (editing)
          Positioned.fill(
            key: ValueKey<String>('desktop_lasso:${env.output.name}'),
            child: DesktopCanvasLassoBackdrop(outputName: env.output.name),
          ),
      ],
      if (widget.layer == ShellSurfaceLayerSpec.aboveWindows)
        ..._buildAboveWindowsChildren(
          matching: matching,
          env: env,
          reservations: res,
          workArea: workArea,
          manifestDataSources: manifest.dataSources,
          isActiveOverlayTarget: isActiveOverlayTarget,
        )
      else
        for (final s in matching)
          buildDesktopLayerSurface(
            surface: s,
            env: env,
            services: widget.services,
            workArea: workArea,
            occluded: desktopOccluded,
            lowBatteryDowngrade: lowBatteryDowngrade,
            outputWidgetBounds: outputWidgetBounds,
            allOutputs: allOutputs,
            onEditChanged: _onChanged,
            manifestDataSources: manifest.dataSources,
            scale: desktopRelativeScale,
          ),
      if (widget.layer == ShellSurfaceLayerSpec.desktopControls &&
          desktopWidgetsEnabled &&
          editing &&
          !env.locked &&
          !env.wallpaperSelectorVisible)
        Positioned.fill(
          child: DesktopCanvasGuidesOverlay(
            outputName: env.output.name,
            outputSize: Size(
              env.output.logicalRect.width / desktopRelativeScale,
              env.output.logicalRect.height / desktopRelativeScale,
            ),
          ),
        ),
      if (widget.layer == ShellSurfaceLayerSpec.aboveWindows &&
          !env.fullscreen &&
          !env.overview &&
          !env.desktopVisible &&
          !env.locked &&
          !env.wallpaperSelectorVisible)
        Positioned.fill(
          key: ValueKey<String>('window_color_probe:${env.output.name}'),
          child: ShellWindowColorProbe(environment: env),
        ),
      if (widget.layer == ShellSurfaceLayerSpec.aboveWindows &&
          env.fullscreen &&
          !env.overview &&
          !env.desktopVisible &&
          !env.locked &&
          !env.wallpaperSelectorVisible)
        Positioned.fill(
          key: ValueKey<String>('fullscreen_top_reveal:${env.output.name}'),
          child: ShellFullscreenTopReveal(
            environment: env,
            services: widget.services,
            menuBarHeight: resolveFullscreenMenuBarHeight(
              manifest: manifest,
              env: env,
              barSettings:
                  ref.watch(barSettingsProvider).value ?? BarSettings.defaults,
            ),
          ),
        ),
      if (widget.layer == ShellSurfaceLayerSpec.aboveWindows &&
          !env.locked &&
          !env.wallpaperSelectorVisible)
        Positioned.fill(
          child: DockMinimizeGenieOverlay(
            monitorId: env.output.monitorId,
            outputRect: env.output.logicalRect,
            services: widget.services,
          ),
        ),
      if (widget.layer == ShellSurfaceLayerSpec.aboveWindows && !env.locked)
        ..._buildOutputAboveWindowsOverlays(
          manifest: manifest,
          env: env,
          services: widget.services,
          isActiveOutput: isActiveOverlayTarget,
          showActiveOverlays: isActiveOverlayTarget,
          topBarHeight: resolveFullscreenMenuBarHeight(
            manifest: manifest,
            env: env,
            barSettings:
                ref.watch(barSettingsProvider).value ?? BarSettings.defaults,
          ),
          bottomBarHeight: _resolveBottomPanelHeight(manifest, env),
        ),
    ];

    if (children.isEmpty) return const SizedBox.shrink();
    Widget layerStack = Stack(fit: StackFit.expand, children: children);
    if (isDesktopSurfaceLayer) {
      layerStack = _wrapRelativeScale(
        env: env,
        child: ShellInputBelowWindows(child: layerStack),
      );
    }
    return KitActionShortcutsScope(
      outputName: env.output.name,
      monitorId: env.output.monitorId,
      child: KitThemed(
        key: ValueKey<String>('${env.output.monitorId}:${widget.layer.name}'),
        child: layerStack,
      ),
    );
  }

  bool _lastDesktopWidgetDrag = false;

  bool get _isDesktopWidgetDrag =>
      shellCrossSurfaceDragBus.isDragging &&
      shellCrossSurfaceDragBus.activePayload?.kind ==
          ShellDragPayloadKind.desktopWidget;

  void _onCrossSurfaceDragChanged() {
    final next = _isDesktopWidgetDrag;
    if (next == _lastDesktopWidgetDrag) return;
    _lastDesktopWidgetDrag = next;
    _onChanged();
  }

  Widget _buildDesktopIconsOverlay({
    required ShellSurfaceEnvironment env,
    required ShellRect workArea,
    required ShellManifest manifest,
    required bool occluded,
    required bool editing,
    required bool lowBatteryDowngrade,
    required Map<String, DesktopRect> outputWidgetBounds,
  }) => Positioned.fill(
    key: ValueKey<String>('desktop_icons_overlay:${env.output.name}'),
    child: DesktopVisibilityGate(
      occluded: occluded && !editing,
      lowBatteryDowngrade: lowBatteryDowngrade,
      child: DesktopIconsLayer(
        key: ValueKey<String>('desktop_icons:${env.output.name}'),
        env: env,
        services: widget.services,
        workArea: workArea,
        dockClearance: _resolveFloatingDockClearance(manifest),
        occluded: occluded,
        editing: editing,
        outputWidgetBounds: outputWidgetBounds,
      ),
    ),
  );

  EdgeInsets _resolveFloatingDockClearance(ShellManifest manifest) {
    if (!kitDockEnabled.value) return EdgeInsets.zero;
    final dock = manifest.surfaces
        .where((s) => s.role == ShellSurfaceRole.dock && s.enabled)
        .firstOrNull;
    if (dock == null || dock.lifecycle.reserveWorkArea) return EdgeInsets.zero;
    final pad = dock.placement.thickness + 14.0;
    return switch (dock.placement.edge) {
      ShellSurfaceEdge.bottom => EdgeInsets.only(bottom: pad),
      ShellSurfaceEdge.top => EdgeInsets.only(top: pad),
      ShellSurfaceEdge.left => EdgeInsets.only(left: pad),
      ShellSurfaceEdge.right => EdgeInsets.only(right: pad),
    };
  }

  Map<String, DesktopRect> _resolveLiveWidgetBounds(
    List<ShellSurfaceSpec> matching,
    ShellSurfaceEnvironment env,
    ShellRect workArea, {
    double scale = 1.0,
  }) => <String, DesktopRect>{
    for (final s in matching)
      s.id: resolveDesktopLayerSurfaceBounds(
        surface: s,
        env: env,
        workArea: workArea,
        scale: scale,
      ),
    ...desktopWidgetCanvasBoundsForOutput(env.output.name),
  };

  List<Widget> _buildAboveWindowsChildren({
    required List<ShellSurfaceSpec> matching,
    required ShellSurfaceEnvironment env,
    required ShellManifestReservationResult reservations,
    required ShellRect workArea,
    required List<KitModDataSource> manifestDataSources,
    required bool isActiveOverlayTarget,
  }) {
    final keepDockAbove = shellLaunchpadRuntime.shouldKeepDockAbove(
      monitorId: env.output.monitorId,
      isActiveOverlayTarget: isActiveOverlayTarget,
    );
    final keepTopBarAbove = shellLaunchpadRuntime.shouldKeepTopBarAbove(
      monitorId: env.output.monitorId,
      isActiveOverlayTarget: isActiveOverlayTarget,
    );
    final behindLaunchpad = <Widget>[];
    final aboveLaunchpad = <Widget>[];
    for (final s in matching) {
      final isDock = s.role == ShellSurfaceRole.dock;
      final isBar = s.role == ShellSurfaceRole.bar;
      final widgetNode = Positioned.fill(
        key: ValueKey<String>('above_surface:${s.id}'),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            _buildAboveWindowsSurface(
              surface: s,
              env: env,
              reservations: reservations,
              workArea: workArea,
              manifestDataSources: manifestDataSources,
            ),
          ],
        ),
      );
      if ((isDock && keepDockAbove) || (isBar && keepTopBarAbove)) {
        aboveLaunchpad.add(widgetNode);
      } else {
        behindLaunchpad.add(widgetNode);
      }
    }
    final topReserve = (keepTopBarAbove && !shellLaunchpadPrefs.isWindowed)
        ? 34.0
        : 0.0;
    final bottomReserve =
        (keepDockAbove &&
                !shellLaunchpadPrefs.isWindowed &&
                shellLaunchpadPrefs.showDockInFullscreen)
            ? 88.0
            : 0.0;
    return <Widget>[
      ...behindLaunchpad,
      if (!env.locked && !env.wallpaperSelectorVisible)
        Positioned.fill(
          key: ValueKey<String>('launchpad_warm:${env.output.name}'),
          child: LaunchpadWarmOverlayHost(
            output: env.output,
            isActiveOverlayTarget: isActiveOverlayTarget,
            services: widget.services,
            topInsetReserve: topReserve,
            bottomInsetReserve: bottomReserve,
          ),
        ),
      ...aboveLaunchpad,
    ];
  }
}

List<ShellOutputDescriptor> _buildOutputDescriptors({
  required ShellSurfaceEnvironment env,
  required List<DisplayOutput> realOutputs,
  required bool isActiveOverlayTarget,
  required int? focusedMonitorId,
  required List<int> availableMonitorIds,
}) => realOutputs.isEmpty
    ? <ShellOutputDescriptor>[
        ShellOutputDescriptor(
          name: env.output.name,
          isPrimary: env.isMainOutput,
          isActive: isActiveOverlayTarget,
          logicalWidth: env.output.logicalRect.width,
          logicalHeight: env.output.logicalRect.height,
        ),
      ]
    : <ShellOutputDescriptor>[
        for (var i = 0; i < realOutputs.length; i++)
          ShellOutputDescriptor(
            name: realOutputs[i].name,
            isPrimary: realOutputs[i].monitorId == env.output.monitorId
                ? env.isMainOutput
                : i == 0,
            isActive: isTargetOutputActive(
              outputMonitorId: realOutputs[i].monitorId,
              isMainOutput: realOutputs[i].monitorId == env.output.monitorId
                  ? env.isMainOutput
                  : i == 0,
              focusedMonitorId: focusedMonitorId,
              availableMonitorIds: availableMonitorIds,
            ),
            logicalWidth: realOutputs[i].logicalRect.width,
            logicalHeight: realOutputs[i].logicalRect.height,
          ),
      ];

Widget _buildFullScreenOsdSurface({
  required ShellSurfaceSpec surface,
  required ShellSurfaceEnvironment env,
  required ShellServices services,
  required ShellRect workArea,
  required List<KitModDataSource> manifestDataSources,
}) => Positioned.fill(
  child: _wrapRelativeScale(
    env: env,
    child: ShellSurfaceHostScope(
      surface: surface,
      environment: env,
      services: services,
      edgeOffset: 0,
      workArea: workArea,
      child: KitModPanelScope(
        callbacks: KitModPanelCallbacks(
          surfaceId: surface.id,
          output: env.output,
        ),
        child: KitModRenderer(
          key: ValueKey<String>('${env.output.name}:${surface.id}'),
          spec: surface.toModSpec(manifestDataSources: manifestDataSources),
          host: KitModHost.widget,
          interactive: true,
        ),
      ),
    ),
  ),
);

({double scale, ShellRect workArea}) _resolveDesktopScale({
  required ShellSurfaceEnvironment env,
  required ShellRect workArea,
  required bool isDesktopSurfaceLayer,
}) {
  if (!isDesktopSurfaceLayer) return (scale: 1.0, workArea: workArea);
  final hostScale = env.shellScale > 0 ? env.shellScale : 1.0;
  final effectiveScale = resolveKitScale(env.shellScale, kitShellScale.value);
  final rel = effectiveScale / hostScale;
  if ((rel - 1.0).abs() <= 0.005) return (scale: 1.0, workArea: workArea);
  final out = env.output.logicalRect;
  return (
    scale: rel,
    workArea: ShellRect(
      left: out.left + (workArea.left - out.left) / rel,
      top: out.top + (workArea.top - out.top) / rel,
      width: workArea.width / rel,
      height: workArea.height / rel,
    ),
  );
}

Widget _wrapRelativeScale({
  required ShellSurfaceEnvironment env,
  required Widget child,
  bool wrapInStack = false,
}) {
  final hostScale = env.shellScale > 0 ? env.shellScale : 1.0;
  final effectiveScale = resolveKitScale(env.shellScale, kitShellScale.value);
  final relativeScale = effectiveScale / hostScale;
  final inner = wrapInStack
      ? Stack(fit: StackFit.expand, children: <Widget>[child])
      : child;
  final scoped = KitScaleScope(effectiveScale: effectiveScale, child: inner);
  return (relativeScale - 1.0).abs() > 0.005
      ? ShellScaleViewport(scale: relativeScale, child: scoped)
      : scoped;
}

double _resolveBottomPanelHeight(
  ShellManifest manifest,
  ShellSurfaceEnvironment env,
) {
  if (env.fullscreen) return 0.0;
  var thickness = 0.0;
  for (final s in manifest.surfaces) {
    if (!s.enabled) continue;
    if (s.placement.mode == ShellPlacementMode.edge &&
        s.placement.edge == ShellSurfaceEdge.bottom &&
        (s.role == ShellSurfaceRole.bar || s.role == ShellSurfaceRole.dock)) {
      final t = s.placement.thickness;
      if (t > thickness) thickness = t;
    }
  }
  return thickness;
}

List<Widget> _buildOutputAboveWindowsOverlays({
  required ShellManifest manifest,
  required ShellSurfaceEnvironment env,
  required ShellServices services,
  required bool isActiveOutput,
  required bool showActiveOverlays,
  required double topBarHeight,
  required double bottomBarHeight,
}) {
  final policy = BaseOverlayFallbackPolicy.forManifest(manifest);
  return <Widget>[
    if (manifest.capabilities.stageManager &&
        !env.wallpaperSelectorVisible &&
        !env.fullscreen)
      Positioned.fill(
        child: _wrapRelativeScale(
          env: env,
          child: StageManagerOverlay(
            monitorId: env.output.monitorId,
            outputRect: env.output.logicalRect,
            services: services,
          ),
        ),
      ),
    if (!env.fullscreen)
      Positioned.fill(
        child: ScreenCornersOverlay(
          outputName: env.output.name,
          monitorId: env.output.monitorId,
          isPrimary: env.isMainOutput,
          isActive: isActiveOutput,
        ),
      ),
    if (policy.mountBaseOsdHud)
      Positioned.fill(
        child: BarHudOverlayHost(
          environment: env,
          isActiveOutput: isActiveOutput,
        ),
      ),
    if (showActiveOverlays)
      ..._buildActiveAboveWindowsOverlays(
        policy: policy,
        env: env,
        services: services,
        topBarHeight: topBarHeight,
        bottomBarHeight: bottomBarHeight,
      ),
  ];
}

List<Widget> _buildActiveAboveWindowsOverlays({
  required BaseOverlayFallbackPolicy policy,
  required ShellSurfaceEnvironment env,
  required ShellServices services,
  required double topBarHeight,
  required double bottomBarHeight,
}) => <Widget>[
  if (policy.mountBaseNotificationBanner)
    ShellNotificationBannerHost(
      environment: env,
      services: services,
      topBarHeight: topBarHeight,
      bottomBarHeight: bottomBarHeight,
    ),
  Positioned.fill(
    child: _wrapRelativeScale(
      env: env,
      wrapInStack: true,
      child: const ShellToastHost(),
    ),
  ),
  const ScreenshotSelectionOverlayHost(),
  Positioned.fill(
    child: _wrapRelativeScale(
      env: env,
      wrapInStack: true,
      child: const ScreenshotFloatingCardHost(),
    ),
  ),
  const ShellImeCandidateOverlay(),
  if (policy.mountBaseImeHud)
    Positioned.fill(
      child: _wrapRelativeScale(
        env: env,
        wrapInStack: true,
        child: const ShellImeSwitchHudOverlay(),
      ),
    ),
  if (policy.mountBaseWindowSwitcher)
    Positioned.fill(
      child: _wrapRelativeScale(
        env: env,
        wrapInStack: true,
        child: WindowSwitcherOverlayHost(services: services),
      ),
    ),
];

Widget _positionedEdgeBox({
  required Rect outputRect,
  required ShellSurfaceEdge edge,
  required double thickness,
  required double edgeOffset,
  required Widget child,
}) {
  final local = Offset.zero & outputRect.size;
  final box = switch (edge) {
    ShellSurfaceEdge.top => Rect.fromLTWH(
      local.left,
      local.top + edgeOffset,
      local.width,
      thickness,
    ),
    ShellSurfaceEdge.bottom => Rect.fromLTWH(
      local.left,
      local.bottom - edgeOffset - thickness,
      local.width,
      thickness,
    ),
    ShellSurfaceEdge.left => Rect.fromLTWH(
      local.left + edgeOffset,
      local.top,
      thickness,
      local.height,
    ),
    ShellSurfaceEdge.right => Rect.fromLTWH(
      local.right - edgeOffset - thickness,
      local.top,
      thickness,
      local.height,
    ),
  };
  return Positioned(
    left: box.left,
    top: box.top,
    width: box.width,
    height: box.height,
    child: child,
  );
}
