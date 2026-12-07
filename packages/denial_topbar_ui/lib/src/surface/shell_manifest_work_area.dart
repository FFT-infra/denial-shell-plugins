import 'dart:async';

import 'package:denial_design/kit_layer.dart' show KitEdgeOfPanelEdge;
import 'package:denial_design/kit_panel_place.dart' show KitEdge;
import 'package:denial_design/kit_style.dart'
    show kitDockEnabled, kitShellScale, resolveKitScale;
import 'package:denial_flutter_sdk/models.dart' show DisplayOutput, PanelEdge;
import 'package:denial_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:denial_flutter_sdk/state.dart'
    show ShellEdgeReservation, displayLayoutProvider;
import 'package:denial_flutter_sdk/surfaces.dart'
    show ShellLayoutSettings, ShellWorkAreaReservation;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart' show barSettingsProvider;
import '../bar_settings.dart' show BarSide;

extension BarSideEdge on BarSide {
  PanelEdge? get explicitEdge => switch (this) {
    BarSide.top => PanelEdge.top,
    BarSide.bottom => PanelEdge.bottom,
    BarSide.left => PanelEdge.left,
    BarSide.right => PanelEdge.right,
    BarSide.auto => null,
  };

  PanelEdge resolve(PanelEdge? hostSide) =>
      explicitEdge ??
      ((hostSide == null || hostSide == PanelEdge.hidden)
          ? PanelEdge.top
          : hostSide);
}

double _reserveLastHostScale = 1.0;
PanelEdge _hostDefaultBarSide = PanelEdge.top;
PanelEdge? _lastBarSideOverride;
bool _returningToHostDefault = false;

/// Records live host scale, bar height, and bar edge override so synchronous
/// `ShellWorkArea` edge queries agree with async manifest reservation updates.
void rememberBarReserveContext({
  double? hostScale,
  double? barHeight,
  BarSide? barSide,
  PanelEdge? layoutSystemBarSide,
}) {
  if (hostScale != null && hostScale.isFinite && hostScale > 0) {
    _reserveLastHostScale = hostScale;
  }
  if (barSide != null) {
    final nextOverride = barSide.explicitEdge;
    if (_lastBarSideOverride != null && nextOverride == null) {
      _returningToHostDefault = true;
    } else if (nextOverride != null) {
      _returningToHostDefault = false;
    }
    _lastBarSideOverride = nextOverride;
  }
  if (layoutSystemBarSide != null && layoutSystemBarSide != PanelEdge.hidden) {
    if (_lastBarSideOverride == null) {
      if (_returningToHostDefault) {
        if (layoutSystemBarSide == _hostDefaultBarSide) {
          _returningToHostDefault = false;
        }
      } else {
        _hostDefaultBarSide = layoutSystemBarSide;
      }
    }
  }
}

/// Resolves the screen edge the primary bar occupies.
PanelEdge effectiveTopBarSide(ShellLayoutSettings layout) {
  if (_lastBarSideOverride != null) return _lastBarSideOverride!;
  if (_returningToHostDefault) return _hostDefaultBarSide;
  return layout.systemBarSide ?? _hostDefaultBarSide;
}

ShellSurfaceEdge? _surfaceEdgeFromPanelEdge(PanelEdge? edge) => switch (edge) {
  PanelEdge.top => ShellSurfaceEdge.top,
  PanelEdge.bottom => ShellSurfaceEdge.bottom,
  PanelEdge.left => ShellSurfaceEdge.left,
  PanelEdge.right => ShellSurfaceEdge.right,
  PanelEdge.hidden || null => null,
};

/// Resolves the active [PanelEdge] for a `bar.strip` surface honoring
/// `surface.placement.edge` on overrides, secondary bars, and non-top manifests.
PanelEdge resolveBarStripPanelEdge({
  required ShellSurfaceSpec? surface,
  required BarSide configuredSide,
  required ShellLayoutSettings layout,
  required bool isOverrideActive,
}) {
  final hostSide = effectiveTopBarSide(layout);
  final resolved = resolvePrimaryBarEdge(
    surfaceEdge: surface?.placement.edge,
    isPrimaryBar: surface == null || surface.slot == 'primaryBar',
    isOverrideActive: isOverrideActive,
    configuredEdge: _surfaceEdgeFromPanelEdge(configuredSide.explicitEdge),
    hostEdge: _surfaceEdgeFromPanelEdge(hostSide),
    hostHidden: hostSide == PanelEdge.hidden,
  );
  if (resolved == null) return PanelEdge.hidden;
  return _toPanelEdge(resolved);
}

/// Computes the current relative scale ratio `(effectiveScale / hostScale)`.
double currentBarScaleRatio({double? hostScale}) {
  final base = (hostScale != null && hostScale.isFinite && hostScale > 0)
      ? hostScale
      : _reserveLastHostScale;
  final effective = resolveKitScale(base, kitShellScale.value);
  return effective / base;
}

PanelEdge _toPanelEdge(ShellSurfaceEdge edge) => switch (edge) {
  ShellSurfaceEdge.top => PanelEdge.top,
  ShellSurfaceEdge.bottom => PanelEdge.bottom,
  ShellSurfaceEdge.left => PanelEdge.left,
  ShellSurfaceEdge.right => PanelEdge.right,
};

KitEdge _toKitEdge(ShellSurfaceEdge edge) => switch (edge) {
  ShellSurfaceEdge.top => KitEdge.top,
  ShellSurfaceEdge.bottom => KitEdge.bottom,
  ShellSurfaceEdge.left => KitEdge.left,
  ShellSurfaceEdge.right => KitEdge.right,
};

ShellSurfaceEdge _fromKitEdge(KitEdge edge) => switch (edge) {
  KitEdge.top => ShellSurfaceEdge.top,
  KitEdge.bottom => ShellSurfaceEdge.bottom,
  KitEdge.left => ShellSurfaceEdge.left,
  KitEdge.right => ShellSurfaceEdge.right,
};

ShellSurfaceSpec _cloneWithEdge({
  required ShellSurfaceSpec s,
  required bool enabled,
  required ShellSurfaceEdge edge,
  required double thickness,
  ShellOutputSelector? outputs,
  ShellSurfaceLifecycleSpec? lifecycle,
}) => s.copyWith(
  enabled: enabled,
  outputs: outputs,
  placement: ShellSurfacePlacementSpec.edge(
    edge: edge,
    order: s.placement.order,
    thickness: thickness,
    lengthMode: s.placement.lengthMode,
    lengthPercent: s.placement.lengthPercent,
    align: s.placement.align,
    insets: s.placement.insets,
    width: s.placement.width,
    height: s.placement.height,
    maxWidth: s.placement.maxWidth,
    maxHeight: s.placement.maxHeight,
  ),
  lifecycle: lifecycle,
);

/// Unified multi-edge, multi-instance work-area reservation coordinator
/// delegating aggregation to pure-Dart [resolveManifestReservations].
///
/// Serves both the 4 `@Provides(ShellWorkArea)` edge delegates (`top`,
/// `bottom`, `left`, `right`) in `denial_shell.dart` and dynamic runtime
/// `applyShellConfiguration(reservations:)` updates.
class ShellManifestWorkAreaCoordinator {
  ShellManifestWorkAreaCoordinator();

  double? _lastBarHeight;
  BarSide? _lastBarSide;
  double _lastHostScale = 1.0;

  void rememberBar({
    double? hostScale,
    double? barHeight,
    BarSide? barSide,
    PanelEdge? layoutSide,
  }) {
    if (hostScale != null && hostScale.isFinite && hostScale > 0) {
      _lastHostScale = hostScale;
    }
    _lastBarHeight = barHeight;
    _lastBarSide = barSide;
    rememberBarReserveContext(
      hostScale: hostScale,
      barHeight: barHeight,
      barSide: barSide,
      layoutSystemBarSide: layoutSide,
    );
  }

  ShellManifestReservationResult computeForManifest({
    required ShellManifest manifest,
    required ShellLayoutSettings settings,
    required List<ShellOutputDescriptor> outputs,
    double? scaleRatio,
  }) {
    final ratio = scaleRatio ?? currentBarScaleRatio(hostScale: _lastHostScale);
    final safeRatio = ratio.isFinite && ratio > 0 ? ratio : 1.0;
    final barMode = shellSurfaceRuntime.effectiveBarMode(
      dockEnabled: kitDockEnabled.value,
    );
    final barThickness = _lastBarHeight ?? settings.systemBarThickness;
    final primaryDock = kitDockEnabled.value
        ? shellSurfaceRuntime.dockRuntime().hostState
        : null;

    final isOverrideActive = shellManifestRegistry.activeOverrideId != null;
    final adjustedSurfaces = <ShellSurfaceSpec>[];
    for (final s in manifest.surfaces) {
      if (s.slot == 'primaryBar') {
        final effectivePanelSide = resolveBarStripPanelEdge(
          surface: s,
          configuredSide: _lastBarSide ?? BarSide.auto,
          layout: settings,
          isOverrideActive: isOverrideActive,
        );
        final effectiveThickness =
            isOverrideActive && s.placement.thickness > 0
            ? s.placement.thickness
            : barThickness;
        final barVisible =
            barMode == KitBarMode.shown &&
            effectivePanelSide != PanelEdge.hidden &&
            effectiveThickness.isFinite &&
            effectiveThickness > 0;
        final barEdge = effectivePanelSide == PanelEdge.hidden
            ? s.placement.edge
            : _fromKitEdge(effectivePanelSide.kitEdge);
        adjustedSurfaces.add(
          _cloneWithEdge(
            s: s,
            enabled: s.enabled && barVisible,
            edge: barEdge,
            thickness: barVisible ? effectiveThickness : 0,
            outputs: settings.systemBarOutputNames.isEmpty
                ? s.outputs
                : ShellOutputSelector(
                    scope: ShellOutputScope.include,
                    names: settings.systemBarOutputNames,
                  ),
          ),
        );
      } else if (s.slot == 'primaryDock') {
        final pinned = primaryDock != null && primaryDock.pinned;
        adjustedSurfaces.add(
          _cloneWithEdge(
            s: s,
            enabled: s.enabled && kitDockEnabled.value,
            edge: primaryDock == null
                ? s.placement.edge
                : _fromKitEdge(primaryDock.edge),
            thickness:
                primaryDock == null ? s.placement.thickness : primaryDock.thickness,
            lifecycle: ShellSurfaceLifecycleSpec(
              reserveWorkArea: pinned,
              workAreaStackMode: s.lifecycle.workAreaStackMode,
              autoHide: pinned
                  ? ShellAutoHideMode.never
                  : ShellAutoHideMode.smart,
              hideOnFullscreen: s.lifecycle.hideOnFullscreen,
              showInOverview: s.lifecycle.showInOverview,
              showOnDesktop: s.lifecycle.showOnDesktop,
              occupiesDesktop: s.lifecycle.occupiesDesktop,
              clickThrough: s.lifecycle.clickThrough,
              dismissOnOutsideTap: s.lifecycle.dismissOnOutsideTap,
            ),
          ),
        );
      } else {
        adjustedSurfaces.add(s);
      }
    }

    final patched = manifest.copyWith(surfaces: adjustedSurfaces);
    final scaledOutputs = <ShellOutputDescriptor>[
      for (final o in outputs)
        ShellOutputDescriptor(
          name: o.name,
          isPrimary: o.isPrimary,
          isActive: o.isActive,
          inputOnly: o.inputOnly,
          logicalWidth: o.logicalWidth,
          logicalHeight: o.logicalHeight,
          relativeScale: safeRatio,
        ),
    ];
    return resolveManifestReservations(
      manifest: patched,
      outputs: scaledOutputs,
      runtime: shellSurfaceRuntime,
    );
  }

  ShellEdgeReservationPlan? _planForEdge(
    PanelEdge edge,
    ShellManifestReservationResult res,
  ) {
    final target = _fromKitEdge(edge.kitEdge);
    final allPlans = <ShellEdgeReservationPlan>[
      if (res.primary != null) res.primary!,
      ...res.extra,
    ];
    ShellEdgeReservationPlan? chosen;
    for (final p in allPlans) {
      if (p.edge != target || p.thickness <= 0) continue;
      if (chosen == null || p.thickness > chosen.thickness) {
        chosen = p;
      }
    }
    return chosen;
  }

  /// Synchronously reserves [edge] for Denial's 4 `@Provides(ShellWorkArea)`
  /// edge delegates.
  ShellWorkAreaReservation? reserveEdge(
    PanelEdge edge,
    ShellLayoutSettings settings, {
    List<DisplayOutput>? outputs,
  }) {
    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    if (manifest == null) return null;
    final descriptors = outputs == null || outputs.isEmpty
        ? <ShellOutputDescriptor>[
            const ShellOutputDescriptor(
              name: '__default__',
              isPrimary: true,
              isActive: true,
            ),
          ]
        : <ShellOutputDescriptor>[
            for (var i = 0; i < outputs.length; i++)
              ShellOutputDescriptor(
                name: outputs[i].name,
                isPrimary: i == 0,
                isActive: i == 0,
                inputOnly: outputs[i].inputOnly,
                logicalWidth: outputs[i].logicalRect.width,
                logicalHeight: outputs[i].logicalRect.height,
              ),
          ];
    final res = computeForManifest(
      manifest: manifest,
      settings: settings,
      outputs: descriptors,
    );
    final plan = _planForEdge(edge, res);
    if (plan == null) return null;
    return ShellWorkAreaReservation(
      edge: _toPanelEdge(plan.edge),
      thickness: plan.thickness,
      outputNames: plan.outputNames.isNotEmpty
          ? plan.outputNames
          : settings.systemBarOutputNames,
    );
  }

  /// Synchronizes active reservations from [manifest] and live shell state to
  /// Denial's compositor (`applyShellConfiguration`) and records active
  /// reservations in [shellSurfaceRuntime].
  void sync(WidgetRef ref, ShellLayoutSettings settings) {
    final current = ref.read(displayLayoutProvider);
    final mainId = current?.mainOutput?.monitorId;
    final hostScale = mainId == null ? 1.0 : current!.shellScaleOf(mainId);
    final bar = ref.read(barSettingsProvider).value;
    rememberBar(
      hostScale: hostScale,
      barHeight: bar?.barHeight,
      barSide: bar?.barSide,
      layoutSide: settings.systemBarSide,
    );
    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    if (manifest == null) return;
    final layoutOutputs = current?.outputs ?? const <DisplayOutput>[];
    final descriptors = layoutOutputs.isEmpty
        ? const <ShellOutputDescriptor>[
            ShellOutputDescriptor(name: '__default__', isPrimary: true),
          ]
        : <ShellOutputDescriptor>[
            for (final o in layoutOutputs)
              ShellOutputDescriptor(
                name: o.name,
                isPrimary: current?.mainOutput?.monitorId == o.monitorId,
                isActive: current?.mainOutput?.monitorId == o.monitorId,
                inputOnly: o.inputOnly,
                logicalWidth: o.logicalRect.width,
                logicalHeight: o.logicalRect.height,
              ),
          ];
    final safeRatio = resolveKitScale(hostScale, kitShellScale.value) /
        (hostScale > 0 ? hostScale : 1.0);
    final res = computeForManifest(
      manifest: manifest,
      settings: settings,
      outputs: descriptors,
      scaleRatio: safeRatio,
    );
    final barShown =
        shellSurfaceRuntime.effectiveBarMode(
          dockEnabled: kitDockEnabled.value,
        ) ==
        KitBarMode.shown;
    final snapshots = <ShellSurfaceReservationSnapshot>[
      if (barShown && res.primary != null)
        ShellSurfaceReservationSnapshot(
          ownerId: KitReservationOwner.bar,
          edge: _toKitEdge(res.primary!.edge),
          thickness: res.primary!.thickness,
        )
      else ...<ShellSurfaceReservationSnapshot>[
        const ShellSurfaceReservationSnapshot(
          ownerId: KitReservationOwner.bar,
          edge: KitEdge.top,
          thickness: 0,
        ),
        if (res.primary != null)
          ShellSurfaceReservationSnapshot(
            ownerId: KitReservationOwner.dock,
            edge: _toKitEdge(res.primary!.edge),
            thickness: res.primary!.thickness,
          ),
      ],
      for (final e in res.extra)
        ShellSurfaceReservationSnapshot(
          ownerId: e.edge.name,
          edge: _toKitEdge(e.edge),
          thickness: e.thickness,
        ),
    ];
    scheduleMicrotask(() {
      shellSurfaceRuntime.setActiveReservations(snapshots);
    });

    final primary = res.primary;
    final side = primary != null ? _toPanelEdge(primary.edge) : PanelEdge.hidden;
    final thickness = primary?.thickness ?? 0.0;
    final extraReservations = <ShellEdgeReservation>[
      for (final e in res.extra)
        (
          side: _toPanelEdge(e.edge),
          thickness: e.thickness,
          outputNames: List<String>.unmodifiable(
            e.outputNames.isNotEmpty
                ? e.outputNames
                : settings.systemBarOutputNames,
          ),
        ),
    ];
    final sameExtra =
        current != null &&
        current.edgeReservations.length == extraReservations.length &&
        Iterable<int>.generate(extraReservations.length).every(
          (i) =>
              current.edgeReservations[i].side == extraReservations[i].side &&
              (current.edgeReservations[i].thickness -
                      extraReservations[i].thickness)
                  .abs() <
                  0.5,
        );
    if (current != null &&
        current.systemBarSide == side &&
        (side == PanelEdge.hidden ||
            (current.systemBarThickness - thickness).abs() < 0.5) &&
        sameExtra) {
      return;
    }
    final scales = ref.read(shellSettingsProvider).appearance.shellScales;
    ref
        .read(displayLayoutProvider.notifier)
        .applyShellConfiguration(
          side: side,
          outputNames: primary?.outputNames.isNotEmpty == true
              ? primary!.outputNames
              : settings.systemBarOutputNames,
          systemBarThickness: thickness,
          maximizePadding: current?.maximizePadding ?? settings.maximizePadding,
          shellScales: scales,
          reservations: extraReservations,
        );
  }
}

/// Shared unified work-area coordinator instance used by `denial_shell.dart`.
final ShellManifestWorkAreaCoordinator shellManifestWorkArea =
    ShellManifestWorkAreaCoordinator();
