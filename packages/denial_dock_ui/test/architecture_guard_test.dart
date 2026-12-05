import 'dart:io';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('Architecture guard failed: $message');
}

/// Enforces `denial_dock_ui` UI/wiring invariants (repo-wide layer DAG,
/// raw `Process.*`, `ref.read` in `dispose()`, and version pins run in
/// `tools/check_arch.dart`):
/// 1. Dock settings must register unconditionally in `denial_shell.dart`.
/// 2. `dock_settings_panel.dart` must reuse canonical `denial_design` controls.
void main() {
  final libDir = Directory('lib');
  if (!libDir.existsSync()) {
    throw StateError('Run from packages/denial_dock_ui');
  }

  final shellEntry = File('../../plugins/denial_shell/lib/denial_shell.dart')
      .readAsStringSync();
  _expect(
    shellEntry.contains('registerDockSettingsPages()'),
    'denial_shell.dart must register Dock settings unconditionally',
  );

  final settingsPanel = File(
    'lib/src/dock_settings_panel.dart',
  ).readAsStringSync();
  for (final forbidden in const <String>[
    '_DockSwitch',
    '_DockSlider',
    '_SlidingSegments',
    '_LookGrid',
  ]) {
    _expect(
      !settingsPanel.contains(forbidden),
      'dock_settings_panel.dart must use canonical kit controls instead of $forbidden',
    );
  }

  final surface = File('lib/src/dock_container_surface.dart').readAsStringSync();
  _expect(
    surface.contains('surfaceMain: slot.center') &&
        !surface.contains('surfaceMain: main + slot.half'),
    'dock divider context menu must anchor to surface-global slot.center, not capsule-local main',
  );
}
