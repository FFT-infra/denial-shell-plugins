/// Pure-Dart multi-output, per-edge work-area reservation aggregator for
/// `ShellManifest` v1.
///
/// Replaces the legacy 2-slot `KitReserver { bar, dock }` assumption with an
/// instance-agnostic pure function that stacks or merges any number of
/// reserving `edge`-mode surfaces per `(output, edge)` and groups identical
/// edges across outputs for Denial `0.6.14` `applyShellConfiguration`.
library;

import 'dart:math' as math;

import 'package:denial_design/kit_panel_place.dart' show KitEdge;

import 'shell_surface_manifest.dart';

KitEdge _kitEdgeOf(ShellSurfaceEdge edge) => switch (edge) {
  ShellSurfaceEdge.top => KitEdge.top,
  ShellSurfaceEdge.bottom => KitEdge.bottom,
  ShellSurfaceEdge.left => KitEdge.left,
  ShellSurfaceEdge.right => KitEdge.right,
};

/// Canonical reservation owner for a surface: `bar`, `dock`, or the surface id.
String _ownerIdFor(ShellSurfaceSpec surface) => switch (surface.role) {
  ShellSurfaceRole.bar => KitReservationOwner.bar,
  ShellSurfaceRole.dock => KitReservationOwner.dock,
  _ => surface.id,
};

/// Pure-Dart snapshot of one physical/logical display output.
class ShellOutputDescriptor {
  const ShellOutputDescriptor({
    required this.name,
    this.isPrimary = false,
    this.isActive = false,
    this.inputOnly = false,
    this.logicalWidth = 1920,
    this.logicalHeight = 1080,
    this.relativeScale = 1.0,
  });

  final String name;
  final bool isPrimary;
  final bool isActive;
  final bool inputOnly;
  final double logicalWidth;
  final double logicalHeight;
  final double relativeScale;

  ShellRect get logicalRect => ShellRect(
    left: 0,
    top: 0,
    width: logicalWidth,
    height: logicalHeight,
  );
}

/// Aggregated work-area reservation ready to submit to Denial's compositor.
///
/// An empty [outputNames] list means the reservation applies uniformly to all
/// non-`inputOnly` outputs.
class ShellEdgeReservationPlan {
  const ShellEdgeReservationPlan({
    required this.edge,
    required this.thickness,
    this.outputNames = const <String>[],
  });

  final ShellSurfaceEdge edge;
  final double thickness;
  final List<String> outputNames;
}

/// Computed inward offset and ownership for one reserving edge surface on a
/// specific output so multiple bars/docks along the same edge lay out cleanly
/// without overlap or self-avoidance.
class ShellSurfaceOffsetPlan {
  const ShellSurfaceOffsetPlan({
    required this.outputName,
    required this.surfaceId,
    required this.edge,
    required this.edgeOffset,
    required this.effectiveThickness,
    this.ownerId = '',
    this.stackMode = ShellWorkAreaStackMode.stack,
  });

  final String outputName;
  final String surfaceId;
  final ShellSurfaceEdge edge;
  final double edgeOffset;
  final double effectiveThickness;
  final String ownerId;
  final ShellWorkAreaStackMode stackMode;
}

/// Complete output of [resolveManifestReservations].
class ShellManifestReservationResult {
  const ShellManifestReservationResult({
    this.primary,
    this.extra = const <ShellEdgeReservationPlan>[],
    this.surfaceOffsets = const <ShellSurfaceOffsetPlan>[],
    this.perOutputByEdge =
        const <String, Map<ShellSurfaceEdge, double>>{},
  });

  final ShellEdgeReservationPlan? primary;
  final List<ShellEdgeReservationPlan> extra;
  final List<ShellSurfaceOffsetPlan> surfaceOffsets;
  final Map<String, Map<ShellSurfaceEdge, double>> perOutputByEdge;

  /// Looks up the computed inward edge offset for `(outputName, surfaceId)`.
  double edgeOffsetFor(String outputName, String surfaceId) {
    for (final entry in surfaceOffsets) {
      if (entry.outputName == outputName && entry.surfaceId == surfaceId) {
        return entry.edgeOffset;
      }
    }
    return 0.0;
  }

  /// Computes the usable work-area rectangle on [output] after subtracting all
  /// active edge reservations on that output.
  ShellRect workAreaFor(ShellOutputDescriptor output) {
    final edges = perOutputByEdge[output.name];
    final top = edges?[ShellSurfaceEdge.top] ?? 0.0;
    final bottom = edges?[ShellSurfaceEdge.bottom] ?? 0.0;
    final left = edges?[ShellSurfaceEdge.left] ?? 0.0;
    final right = edges?[ShellSurfaceEdge.right] ?? 0.0;
    return ShellRect(
      left: left,
      top: top,
      width: math.max(1.0, output.logicalWidth - left - right),
      height: math.max(1.0, output.logicalHeight - top - bottom),
    );
  }

  /// Builds per-surface runtime reservation snapshots for
  /// [ShellSurfaceRuntimeStore.setActiveReservations], grouping identical
  /// surface footprints across outputs while preserving each surface's
  /// independent [ShellSurfaceOffsetPlan.ownerId], `surfaceId`, and
  /// `edgeOffset` (completely decoupled from compositor `primary`/`extra`).
  List<ShellSurfaceReservationSnapshot> toRuntimeSnapshots({
    int totalRealOutputs = 0,
  }) {
    final grouped = <
      String,
      ({
        String ownerId,
        String surfaceId,
        ShellSurfaceEdge edge,
        double thickness,
        double edgeOffset,
        bool stacks,
        List<String> outputs,
      })
    >{};
    for (final entry in surfaceOffsets) {
      if (!entry.effectiveThickness.isFinite ||
          entry.effectiveThickness <= 0) {
        continue;
      }
      final owner = entry.ownerId.isNotEmpty ? entry.ownerId : entry.surfaceId;
      final stacks = entry.stackMode == ShellWorkAreaStackMode.stack;
      final rThick = (entry.effectiveThickness * 100).round();
      final rOff = (entry.edgeOffset * 100).round();
      final key =
          '$owner|${entry.surfaceId}|${entry.edge.name}|$rThick|$rOff|$stacks';
      final bucket = grouped.putIfAbsent(
        key,
        () => (
          ownerId: owner,
          surfaceId: entry.surfaceId,
          edge: entry.edge,
          thickness: entry.effectiveThickness,
          edgeOffset: entry.edgeOffset,
          stacks: stacks,
          outputs: <String>[],
        ),
      );
      if (!bucket.outputs.contains(entry.outputName)) {
        bucket.outputs.add(entry.outputName);
      }
    }
    return List<ShellSurfaceReservationSnapshot>.unmodifiable(<
      ShellSurfaceReservationSnapshot
    >[
      for (final b in grouped.values)
        ShellSurfaceReservationSnapshot(
          ownerId: b.ownerId,
          surfaceId: b.surfaceId,
          edge: _kitEdgeOf(b.edge),
          thickness: b.thickness,
          edgeOffset: b.edgeOffset,
          stacks: b.stacks,
          outputNames: totalRealOutputs > 0 &&
                  b.outputs.length >= totalRealOutputs
              ? const <String>[]
              : List<String>.unmodifiable(b.outputs),
        ),
    ]);
  }
}

/// Pure-Dart Section 5 reservation algorithm:
/// 1. Filters enabled, matched, `aboveWindows`, `edge`-mode, reserving,
///    non-autoHide, non-hidden surfaces per output (after `perOutputOverrides`).
/// 2. Sorts same `(output, edge)` surfaces by `placement.order` ascending and
///    accumulates `stack` vs `max` thicknesses (scaled by `relativeScale`),
///    recording each surface's inward `edgeOffset`.
/// 3. Groups identical `(edge, thickness)` pairs across outputs (`outputNames:
///    []` when all real outputs match) into `primary` + `extra`.
ShellManifestReservationResult resolveManifestReservations({
  required ShellManifest manifest,
  required List<ShellOutputDescriptor> outputs,
  ShellSurfaceRuntimeStore? runtime,
}) {
  final realOutputs = <ShellOutputDescriptor>[
    for (final o in outputs)
      if (!o.inputOnly) o,
  ];
  if (realOutputs.isEmpty) {
    return const ShellManifestReservationResult();
  }

  final totalCount = realOutputs.length;
  final offsets = <ShellSurfaceOffsetPlan>[];
  final perOutputByEdge = <String, Map<ShellSurfaceEdge, double>>{};

  for (final output in realOutputs) {
    final scale = output.relativeScale.isFinite && output.relativeScale > 0
        ? output.relativeScale
        : 1.0;
    final byEdge = <ShellSurfaceEdge, List<ShellSurfaceSpec>>{};

    for (final rawSurface in manifest.surfaces) {
      final surface = rawSurface.resolvedForOutput(output.name);
      if (!surface.enabled) continue;
      if (surface.layer != ShellSurfaceLayerSpec.aboveWindows) continue;
      if (surface.placement.mode != ShellPlacementMode.edge) continue;
      if (!surface.lifecycle.reserveWorkArea) continue;
      if (surface.lifecycle.autoHide != ShellAutoHideMode.never) continue;
      if (runtime != null && runtime.isHidden(output.name, surface.id)) {
        continue;
      }
      if (!surface.outputs.matches(
        outputName: output.name,
        isPrimary: output.isPrimary,
        isActive: output.isActive,
        inputOnly: output.inputOnly,
        totalOutputCount: totalCount,
      )) {
        continue;
      }
      byEdge
          .putIfAbsent(surface.placement.edge, () => <ShellSurfaceSpec>[])
          .add(surface);
    }

    final edgeTotals = <ShellSurfaceEdge, double>{};
    for (final edge in ShellSurfaceEdge.values) {
      final list = byEdge[edge];
      if (list == null || list.isEmpty) continue;
      list.sort((a, b) => a.placement.order.compareTo(b.placement.order));

      var running = 0.0;
      for (final surface in list) {
        final insets = surface.placement.insets;
        final axisInsets = edge.isHorizontal
            ? (insets.top + insets.bottom)
            : (insets.left + insets.right);
        final baseThickness =
            surface.placement.reserveThickness ?? surface.placement.thickness;
        final effective = (baseThickness + axisInsets) * scale;
        final ownerId = _ownerIdFor(surface);
        if (surface.lifecycle.workAreaStackMode ==
            ShellWorkAreaStackMode.stack) {
          offsets.add(
            ShellSurfaceOffsetPlan(
              outputName: output.name,
              surfaceId: surface.id,
              edge: edge,
              edgeOffset: running,
              effectiveThickness: effective,
              ownerId: ownerId,
              stackMode: ShellWorkAreaStackMode.stack,
            ),
          );
          running += effective;
        } else {
          offsets.add(
            ShellSurfaceOffsetPlan(
              outputName: output.name,
              surfaceId: surface.id,
              edge: edge,
              edgeOffset: 0.0,
              effectiveThickness: effective,
              ownerId: ownerId,
              stackMode: ShellWorkAreaStackMode.max,
            ),
          );
          running = math.max(running, effective);
        }
      }
      if (running > 0) {
        edgeTotals[edge] = running;
      }
    }
    if (edgeTotals.isNotEmpty) {
      perOutputByEdge[output.name] = Map<ShellSurfaceEdge, double>.unmodifiable(
        edgeTotals,
      );
    }
  }

  // Merge identical `(edge, roundedThickness)` across outputs.
  final grouped = <String, ({ShellSurfaceEdge edge, double thickness, List<String> names})>{};
  for (final output in realOutputs) {
    final edges = perOutputByEdge[output.name];
    if (edges == null) continue;
    for (final entry in edges.entries) {
      final rounded = (entry.value * 100).round();
      final key = '${entry.key.name}:$rounded';
      final bucket = grouped.putIfAbsent(
        key,
        () => (
          edge: entry.key,
          thickness: rounded / 100.0,
          names: <String>[],
        ),
      );
      bucket.names.add(output.name);
    }
  }

  final plans = <ShellEdgeReservationPlan>[
    for (final b in grouped.values)
      ShellEdgeReservationPlan(
        edge: b.edge,
        thickness: b.thickness,
        outputNames: b.names.length == totalCount
            ? const <String>[]
            : List<String>.unmodifiable(b.names),
      ),
  ];

  // Deterministic ordering: top, bottom, left, right; uniform (`[]`) first.
  plans.sort((a, b) {
    final edgeCmp = a.edge.index.compareTo(b.edge.index);
    if (edgeCmp != 0) return edgeCmp;
    final scopeCmp = (a.outputNames.isEmpty ? 0 : 1).compareTo(
      b.outputNames.isEmpty ? 0 : 1,
    );
    if (scopeCmp != 0) return scopeCmp;
    return b.thickness.compareTo(a.thickness);
  });

  return ShellManifestReservationResult(
    primary: plans.isEmpty ? null : plans.first,
    extra: plans.length <= 1
        ? const <ShellEdgeReservationPlan>[]
        : List<ShellEdgeReservationPlan>.unmodifiable(plans.sublist(1)),
    surfaceOffsets: List<ShellSurfaceOffsetPlan>.unmodifiable(offsets),
    perOutputByEdge: Map<String, Map<ShellSurfaceEdge, double>>.unmodifiable(
      perOutputByEdge,
    ),
  );
}
