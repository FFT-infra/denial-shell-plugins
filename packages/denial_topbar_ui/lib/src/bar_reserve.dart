import 'dart:async';

import 'package:denial_flutter_sdk/models.dart' show DisplayLayout;
import 'package:denial_flutter_sdk/settings.dart'
    show ShellScale, shellSettingsProvider;
import 'package:denial_flutter_sdk/state.dart'
    show ShellEdgeReservation, displayLayoutProvider;
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_module_engine/kit_host.dart';
import 'package:denial_design/kit_layer.dart' show KitEdgeOfPanelEdge;
import 'package:denial_design/kit_panel_place.dart' show KitEdge;
import 'package:denial_design/kit_style.dart'
    show kitShellScale, resolveKitScale;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_preferences.dart' show barSettingsProvider;
import 'bar_settings.dart' show BarSide;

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

double _lastHostScale = 1.0;
double? _lastBarHeight;
PanelEdge _hostDefaultBarSide = PanelEdge.top;
PanelEdge? _lastBarSideOverride;
bool _returningToHostDefault = false;

/// Records the live host scale, custom bar height, and bar edge override so
/// [TopBarWorkArea.reserve] computes the exact same edge & thickness as
/// [syncBarReservation].
void rememberBarReserveContext({
  double? hostScale,
  double? barHeight,
  BarSide? barSide,
  PanelEdge? layoutSystemBarSide,
}) {
  if (hostScale != null && hostScale.isFinite && hostScale > 0) {
    _lastHostScale = hostScale;
  }
  _lastBarHeight = barHeight;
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

/// Resolves the screen edge the top bar currently occupies, honouring any
/// preset/user `barSide` override while preserving the host's default edge.
PanelEdge effectiveTopBarSide(ShellLayoutSettings layout) {
  if (_lastBarSideOverride != null) return _lastBarSideOverride!;
  if (_returningToHostDefault) return _hostDefaultBarSide;
  return layout.systemBarSide ?? _hostDefaultBarSide;
}

/// Computes the current relative scale ratio `(effectiveScale / hostScale)`.
double currentBarScaleRatio({double? hostScale}) {
  final base = (hostScale != null && hostScale.isFinite && hostScale > 0)
      ? hostScale
      : _lastHostScale;
  final effective = resolveKitScale(base, kitShellScale.value);
  return effective / base;
}

PanelEdge _panelEdgeOf(KitEdge edge) => switch (edge) {
  KitEdge.top => PanelEdge.top,
  KitEdge.bottom => PanelEdge.bottom,
  KitEdge.left => PanelEdge.left,
  KitEdge.right => PanelEdge.right,
};

/// The room the top bar keeps free of windows. In Denial 0.6.11+, the
/// compositor accepts multiple [ShellWorkArea] providers simultaneously so the
/// bar answers for its own edge while [DockWorkArea] answers for the dock's.
ShellWorkAreaReservation? barReservation(
  ShellLayoutSettings settings, {
  double? scaleRatio,
  double? barHeight,
  bool useStoredBarHeight = true,
}) {
  final side = effectiveTopBarSide(settings);
  final effectiveBarHeight =
      barHeight ?? (useStoredBarHeight ? _lastBarHeight : null);
  final all = kitResolveReservations(
    barEdge: side == PanelEdge.hidden ? null : side.kitEdge,
    barThickness: effectiveBarHeight ?? settings.systemBarThickness,
  );
  final barEntry =
      all.where((r) => r.ownerId == KitReservationOwner.bar).firstOrNull;
  final primary = all.isEmpty ? null : all.first;
  // Whoever asked may be in the middle of a build; the dock rebuilds when
  // this changes.
  scheduleMicrotask(() {
    kitReservations.value = all;
    kitReservation.value = primary;
  });
  if (barEntry == null) return null;
  final rawRatio = scaleRatio ?? currentBarScaleRatio();
  final ratio = rawRatio.isFinite && rawRatio > 0 ? rawRatio : 1.0;
  return ShellWorkAreaReservation(
    edge: _panelEdgeOf(barEntry.edge),
    thickness: barEntry.thickness * ratio,
    outputNames: settings.systemBarOutputNames,
  );
}

/// Has the shell take up all active edge reservations (bar + pinned dock) as
/// they stand now.
///
/// The shell asks [ShellWorkArea.reserve] only when its own layout settings
/// change. The bar's mode, the dock's switch and what the dock reports are not
/// among them, so after one of those changes the combined multi-edge answer is
/// handed over here via Denial 0.6.11's `applyShellConfiguration(reservations:)`.
void syncBarReservation(WidgetRef ref, ShellLayoutSettings settings) {
  final current = ref.read(displayLayoutProvider);
  final mainId = current?.mainOutput?.monitorId;
  final hostScale = mainId == null ? 1.0 : current!.shellScaleOf(mainId);
  final bar = ref.read(barSettingsProvider).value;
  final barHeight = bar?.barHeight;
  rememberBarReserveContext(
    hostScale: hostScale,
    barHeight: barHeight,
    barSide: bar?.barSide,
    layoutSystemBarSide: settings.systemBarSide,
  );
  final ratio = currentBarScaleRatio(hostScale: hostScale);
  final safeRatio = ratio.isFinite && ratio > 0 ? ratio : 1.0;
  final barRes = barReservation(
    settings,
    scaleRatio: safeRatio,
    barHeight: barHeight,
    useStoredBarHeight: false,
  );
  final dockEntry = kitDockReservation();
  final side = barRes?.edge ?? PanelEdge.hidden;
  final thickness = barRes?.thickness ?? 0.0;
  final outputNames = settings.systemBarOutputNames;
  final extraReservations = <ShellEdgeReservation>[
    if (dockEntry != null)
      (
        side: _panelEdgeOf(dockEntry.edge),
        thickness: dockEntry.thickness,
        outputNames: List<String>.unmodifiable(outputNames),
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
        outputNames: barRes?.outputNames ?? const <String>[],
        systemBarThickness: thickness,
        // The shell decides the padding by its own rules; keep its value.
        maximizePadding: current?.maximizePadding ?? settings.maximizePadding,
        // The call replaces the shell's scale on every output along with the
        // reservation, so the scales go back in as the shell has them.
        shellScales: scales,
        desktopPanels: _desktopPanels(current, scales),
        reservations: extraReservations,
      );
}

/// Whether the desktop shell has the built-in panels, read back from the
/// layout: the shell does not say so anywhere a plugin can ask. Where the
/// mobile shell has them, a built-in panel that would take a scale of its
/// own carries none.
bool _desktopPanels(DisplayLayout? layout, Map<String, double> scales) {
  if (layout == null) return true;
  for (final output in layout.outputs) {
    final name = output.name;
    final builtIn =
        name.startsWith('DSI-') ||
        name.startsWith('eDP-') ||
        name.startsWith('LVDS-');
    if (builtIn &&
        ShellScale.of(output, scales) != 1.0 &&
        layout.shellScaleOf(output.monitorId) == 1.0) {
      return false;
    }
  }
  return true;
}
