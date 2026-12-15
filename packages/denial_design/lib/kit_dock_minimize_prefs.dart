import 'package:flutter/foundation.dart' show ValueNotifier;

import 'kit_store.dart';

const String _minimizeEffectKey = 'dockMinimizeEffect';
const String _minimizeIntoAppIconKey = 'dockMinimizeIntoAppIcon';
const String _minimizeDurationMsKey = 'dockMinimizeDurationMs';

String _normalizeEffect(Object? raw) {
  final s = raw?.toString().trim().toLowerCase() ?? '';
  return switch (s) {
    'genie' => 'genie',
    'scale' => 'scale',
    'off' => 'off',
    _ => 'off',
  };
}

int _normalizeDuration(Object? raw) {
  final v = raw is num ? raw.round() : int.tryParse(raw?.toString() ?? '');
  if (v == null) return 340;
  return v.clamp(180, 600);
}

/// Active macOS Dock minimize animation style: `'off'` (default while Denial
/// compositor default minimize animation cannot be suppressed independently),
/// `'genie'`, or `'scale'`.
final ValueNotifier<String> kitDockMinimizeEffect = ValueNotifier<String>(
  _normalizeEffect(kitStore.read()[_minimizeEffectKey]),
);

void setKitDockMinimizeEffect(String mode) {
  final next = _normalizeEffect(mode);
  if (kitDockMinimizeEffect.value == next) return;
  kitDockMinimizeEffect.value = next;
  kitStore.put(_minimizeEffectKey, next);
}

/// Whether minimized windows fly directly into their application's Dock icon
/// instead of adding separate thumbnail slots at the trailing end of the Dock.
final ValueNotifier<bool> kitDockMinimizeIntoAppIcon = ValueNotifier<bool>(
  kitStore.read()[_minimizeIntoAppIconKey] == true,
);

void setKitDockMinimizeIntoAppIcon(bool intoApp) {
  if (kitDockMinimizeIntoAppIcon.value == intoApp) return;
  kitDockMinimizeIntoAppIcon.value = intoApp;
  kitStore.put(_minimizeIntoAppIconKey, intoApp);
}

/// Duration (in ms) of the Dock minimize/unminimize animation (`240`, `340`,
/// `460`).
final ValueNotifier<int> kitDockMinimizeDurationMs = ValueNotifier<int>(
  _normalizeDuration(kitStore.read()[_minimizeDurationMsKey]),
);

void setKitDockMinimizeDurationMs(int ms) {
  final next = _normalizeDuration(ms);
  if (kitDockMinimizeDurationMs.value == next) return;
  kitDockMinimizeDurationMs.value = next;
  kitStore.put(_minimizeDurationMsKey, next);
}
