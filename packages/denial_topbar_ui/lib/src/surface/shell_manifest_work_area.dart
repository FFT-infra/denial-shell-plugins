import 'dart:async';

import 'package:denial_design/kit_layer.dart' show KitEdgeOfPanelEdge;
import 'package:denial_design/kit_panel_place.dart' show KitEdge;
import 'package:denial_design/kit_style.dart'
    show
        KitDockMonitorOverride,
        KitMonitorScope,
        kitBarMonitorOverrides,
        kitBarMonitorScope,
        kitDockEnabled,
        kitDockMonitorOverrides,
        kitMonitorSyncEnabled,
        kitShellScale,
        resolveKitScale;
import 'package:denial_flutter_sdk/models.dart' show DisplayOutput, PanelEdge;
import 'package:denial_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:denial_flutter_sdk/state.dart'
    show ShellEdgeReservation, displayLayoutProvider, shellControllerProvider;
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
  List<DisplayOutput>? _lastOutputs;
  int? _lastActiveMonitorId;

  void rememberOutputs(List<DisplayOutput> outputs, {int? activeMonitorId}) {
    if (outputs.isNotEmpty) {
      _lastOutputs = List<DisplayOutput>.unmodifiable(outputs);
    }
    _lastActiveMonitorId = activeMonitorId;
  }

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
    final isOverrideActive = shellManifestRegistry.activeOverrideId != null;
    final realOutputs = <ShellOutputDescriptor>[
      for (final o in outputs)
        if (!o.inputOnly) o,
    ];

    final adjustedSurfaces = <ShellSurfaceSpec>[];
    for (final s in manifest.surfaces) {
      if (s.slot == 'primaryBar') {
        final inst = shellSurfaceInstances.byId(s.id);
        final baseBarHeight =
            inst?.thickness ??
            (isOverrideActive && s.placement.thickness > 0
                ? s.placement.thickness
                : barThickness);
        final baseSide = inst != null
            ? BarSide.parse(inst.edge.name)
            : (_lastBarSide ?? BarSide.auto);
        final baseOutputs =
            (inst != null &&
                (inst.outputs.scope != ShellOutputScope.all ||
                    inst.outputs.names.isNotEmpty))
            ? inst.outputs
            : (settings.systemBarOutputNames.isEmpty
                  ? s.outputs
                  : ShellOutputSelector(
                      scope: ShellOutputScope.include,
                      names: settings.systemBarOutputNames,
                    ));
        final perOutput = Map<String, Map<String, Object?>>.of(
          s.perOutputOverrides,
        );
        for (final o in realOutputs) {
          final monOv = kitBarMonitorOverrides.of(o.name);
          final applyMon = !kitMonitorSyncEnabled.value || monOv.hasOverrides;
          final scopeHidden =
              (kitBarMonitorScope.value == KitMonitorScope.primaryOnly &&
                  !o.isPrimary) ||
              (kitBarMonitorScope.value == KitMonitorScope.activeMonitorOnly &&
                  !o.isActive);
          final effSide = (applyMon && monOv.barSide != null)
              ? BarSide.parse(monOv.barSide)
              : baseSide;
          final effPanelSide = resolveBarStripPanelEdge(
            surface: s,
            configuredSide: effSide,
            layout: settings,
            isOverrideActive: isOverrideActive,
          );
          final effThick = (applyMon && monOv.barHeight != null)
              ? monOv.barHeight!
              : baseBarHeight;
          final effAutoHide = (applyMon && monOv.autoHide != null)
              ? (monOv.autoHide!
                    ? ShellAutoHideMode.dodge
                    : ShellAutoHideMode.never)
              : (inst != null ? inst.autoHide : s.lifecycle.autoHide);
          final visible =
              s.enabled &&
              (inst?.enabled ?? true) &&
              !scopeHidden &&
              !(applyMon && monOv.hidden) &&
              barMode == KitBarMode.shown &&
              effPanelSide != PanelEdge.hidden &&
              effThick.isFinite &&
              effThick > 0;
          final effEdge = effPanelSide == PanelEdge.hidden
              ? s.placement.edge
              : _fromKitEdge(effPanelSide.kitEdge);
          final effReserve = visible &&
              (applyMon && monOv.autoHide != null
                  ? !monOv.autoHide!
                  : (inst != null
                        ? inst.reserveWorkArea &&
                              effAutoHide == ShellAutoHideMode.never
                        : s.lifecycle.reserveWorkArea));
          perOutput[o.name] = <String, Object?>{
            ...?perOutput[o.name],
            'enabled': visible,
            'placement': <String, Object?>{
              'edge': effEdge.name,
              'thickness': visible ? effThick : 0.0,
            },
            'lifecycle': <String, Object?>{
              'reserveWorkArea': effReserve,
              'autoHide': effAutoHide.name,
            },
          };
        }
        adjustedSurfaces.add(
          s.copyWith(
            outputs: baseOutputs,
            perOutputOverrides: Map<String, Map<String, Object?>>.unmodifiable(
              perOutput,
            ),
          ),
        );
      } else if (s.slot == 'primaryDock' || s.role == ShellSurfaceRole.dock) {
        final isPrimaryDock = s.slot == 'primaryDock';
        final runtimeId = isPrimaryDock ? 'primary' : s.id;
        final dockRt = shellSurfaceRuntime.dockRuntime(runtimeId);
        final inst =
            shellSurfaceInstances.byId(s.id) ??
            (isPrimaryDock ? shellSurfaceInstances.byId('primary') : null);
        final globalEnabled = isPrimaryDock
            ? (s.enabled && kitDockEnabled.value && (inst?.enabled ?? true))
            : (s.enabled && (inst?.enabled ?? true));
        final perOutput = Map<String, Map<String, Object?>>.of(
          s.perOutputOverrides,
        );
        for (final o in realOutputs) {
          final hostState = dockRt.hostStateForOutput(o.name);
          final monOv = isPrimaryDock
              ? kitDockMonitorOverrides.of(o.name)
              : KitDockMonitorOverride.empty;
          final applyMon =
              isPrimaryDock &&
              (!kitMonitorSyncEnabled.value || monOv.hasOverrides);
          final hidden = !globalEnabled || (applyMon && monOv.hidden);
          final edge = (applyMon && monOv.position != null)
              ? ShellSurfaceEdge.parse(monOv.position)
              : (hostState != null
                    ? _fromKitEdge(hostState.edge)
                    : s.placement.edge);
          final pinned = (applyMon && monOv.autoHide != null)
              ? !monOv.autoHide!
              : (hostState != null
                    ? hostState.pinned
                    : (inst != null
                          ? inst.reserveWorkArea &&
                                inst.autoHide == ShellAutoHideMode.never
                          : s.lifecycle.reserveWorkArea &&
                                s.lifecycle.autoHide ==
                                    ShellAutoHideMode.never));
          final thickness = hostState != null
              ? hostState.thickness
              : (applyMon && monOv.iconSize != null
                    ? monOv.iconSize! + 16.0
                    : s.placement.thickness);
          perOutput[o.name] = <String, Object?>{
            ...?perOutput[o.name],
            'enabled': !hidden,
            'placement': <String, Object?>{
              'edge': edge.name,
              'thickness': thickness,
            },
            'lifecycle': <String, Object?>{
              'reserveWorkArea': pinned,
              'autoHide': (pinned
                      ? ShellAutoHideMode.never
                      : ShellAutoHideMode.smart)
                  .name,
            },
          };
        }
        adjustedSurfaces.add(
          s.copyWith(
            enabled: globalEnabled,
            perOutputOverrides: Map<String, Map<String, Object?>>.unmodifiable(
              perOutput,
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
    final sourceOutputs =
        (outputs != null && outputs.isNotEmpty) ? outputs : _lastOutputs;
    final descriptors = sourceOutputs == null || sourceOutputs.isEmpty
        ? <ShellOutputDescriptor>[
            const ShellOutputDescriptor(
              name: '__default__',
              isPrimary: true,
              isActive: true,
            ),
          ]
        : <ShellOutputDescriptor>[
            for (var i = 0; i < sourceOutputs.length; i++)
              ShellOutputDescriptor(
                name: sourceOutputs[i].name,
                isPrimary: i == 0,
                isActive: _lastActiveMonitorId != null
                    ? sourceOutputs[i].monitorId == _lastActiveMonitorId
                    : i == 0,
                inputOnly: sourceOutputs[i].inputOnly,
                logicalWidth: sourceOutputs[i].logicalRect.width,
                logicalHeight: sourceOutputs[i].logicalRect.height,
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

  List<int> _expectedMonitorIds(
    List<DisplayOutput> layoutOutputs,
    int? mainMonitorId,
    List<String> outputNames,
    List<int> currentIds,
  ) {
    final hosts = layoutOutputs.where((o) => !o.inputOnly).toList();
    if (hosts.isEmpty) return const <int>[];
    final availableIds = <int>{for (final o in hosts) o.monitorId};
    final selected = outputNames.isEmpty
        ? <int>[
            for (final id in currentIds)
              if (availableIds.contains(id)) id,
          ]
        : <int>[
            for (final o in hosts)
              if (outputNames.contains(o.name)) o.monitorId,
          ];
    if (selected.isNotEmpty) return selected;
    return <int>[
      hosts.any((o) => o.monitorId == mainMonitorId)
          ? mainMonitorId!
          : hosts.first.monitorId,
    ];
  }

  static bool _intListEq(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Synchronizes active reservations from [manifest] and live shell state to
  /// Denial's compositor (`applyShellConfiguration`) and records active
  /// reservations in [shellSurfaceRuntime].
  void sync(WidgetRef ref, ShellLayoutSettings settings) {
    final current = ref.read(displayLayoutProvider);
    final mainId = current?.mainOutput?.monitorId;
    final hostScale = mainId == null ? 1.0 : current!.shellScaleOf(mainId);
    final activeMonitorId =
        ref.read(shellControllerProvider).foregroundWindow?.monitorId ?? mainId;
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
    rememberOutputs(layoutOutputs, activeMonitorId: activeMonitorId);
    final descriptors = layoutOutputs.isEmpty
        ? const <ShellOutputDescriptor>[
            ShellOutputDescriptor(
              name: '__default__',
              isPrimary: true,
              isActive: true,
            ),
          ]
        : <ShellOutputDescriptor>[
            for (final o in layoutOutputs)
              ShellOutputDescriptor(
                name: o.name,
                isPrimary: mainId == o.monitorId,
                isActive: (activeMonitorId ?? mainId) == o.monitorId,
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
          outputNames: res.primary!.outputNames,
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
            outputNames: res.primary!.outputNames,
          ),
      ],
      for (final e in res.extra)
        ShellSurfaceReservationSnapshot(
          ownerId: e.edge.name,
          edge: _toKitEdge(e.edge),
          thickness: e.thickness,
          outputNames: e.outputNames,
        ),
    ];
    scheduleMicrotask(() {
      shellSurfaceRuntime.setActiveReservations(snapshots);
    });

    final allHostNames = List<String>.unmodifiable(<String>[
      for (final o in layoutOutputs)
        if (!o.inputOnly) o.name,
    ]);
    List<String> namesForPlan(ShellEdgeReservationPlan plan) {
      if (plan.outputNames.isNotEmpty) return plan.outputNames;
      if (settings.systemBarOutputNames.isNotEmpty) {
        return settings.systemBarOutputNames;
      }
      return allHostNames.length > 1 ? allHostNames : const <String>[];
    }

    final primary = res.primary;
    final side = primary != null ? _toPanelEdge(primary.edge) : PanelEdge.hidden;
    final thickness = primary?.thickness ?? 0.0;
    final primaryOutputNames = primary != null
        ? namesForPlan(primary)
        : settings.systemBarOutputNames;
    final extraReservations = <ShellEdgeReservation>[
      for (final e in res.extra)
        (
          side: _toPanelEdge(e.edge),
          thickness: e.thickness,
          outputNames: List<String>.unmodifiable(namesForPlan(e)),
        ),
    ];
    final expectedPrimaryIds = side == PanelEdge.hidden
        ? const <int>[]
        : _expectedMonitorIds(
            layoutOutputs,
            mainId,
            primaryOutputNames,
            current?.effectiveSystemBarMonitorIds ?? const <int>[],
          );
    final samePrimary =
        current != null &&
        current.systemBarSide == side &&
        (side == PanelEdge.hidden ||
            ((current.systemBarThickness - thickness).abs() < 0.5 &&
                _intListEq(
                  current.effectiveSystemBarMonitorIds,
                  expectedPrimaryIds,
                )));
    final sameExtra =
        current != null &&
        current.edgeReservations.length == extraReservations.length &&
        Iterable<int>.generate(extraReservations.length).every((i) {
          final cur = current.edgeReservations[i];
          final next = extraReservations[i];
          if (cur.side != next.side ||
              (cur.thickness - next.thickness).abs() >= 0.5) {
            return false;
          }
          final expIds = _expectedMonitorIds(
            layoutOutputs,
            mainId,
            next.outputNames,
            cur.monitorIds,
          );
          return _intListEq(cur.monitorIds, expIds);
        });
    if (samePrimary && sameExtra) {
      return;
    }
    final scales = ref.read(shellSettingsProvider).appearance.shellScales;
    ref
        .read(displayLayoutProvider.notifier)
        .applyShellConfiguration(
          side: side,
          outputNames: primaryOutputNames,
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
