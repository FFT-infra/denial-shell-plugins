import 'dart:io';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('Architecture guard failed: $message');
}

bool _hasRefReadInDispose(String source) {
  final disposePattern = RegExp(r'\bvoid\s+dispose\s*\(\s*\)\s*\{');
  for (final match in disposePattern.allMatches(source)) {
    var depth = 0;
    var index = match.end - 1;
    final start = index;
    while (index < source.length) {
      final ch = source.codeUnitAt(index);
      if (ch == 0x7b /* { */) {
        depth++;
      } else if (ch == 0x7d /* } */) {
        depth--;
        if (depth == 0) {
          final body = source.substring(start, index + 1);
          if (body.contains('ref.read(')) return true;
          break;
        }
      }
      index++;
    }
  }
  return false;
}

/// Enforces `denial_dock_ui` architectural invariants:
/// 1. No peer UI imports (`package:denial_topbar_ui/` or `package:denial_topbar/`).
/// 2. No raw `Process.run`, `Process.runSync`, or `Process.start` anywhere in
///    `lib/` (must go through `denial_services/detached_run.dart`).
/// 3. No `ref.read(` inside `dispose()`.
/// 4. Dock settings must register unconditionally in `denial_shell.dart` and
///    reuse canonical `denial_design` controls (no private `_DockSwitch`,
///    `_DockSlider`, `_SlidingSegments`, or `_LookGrid`).
/// 5. `pubspec.yaml` stays pinned at `version: 0.0.0`.
void main() {
  final libDir = Directory('lib');
  if (!libDir.existsSync()) {
    throw StateError('Run from packages/denial_dock_ui');
  }

  final topbarImport = RegExp(r'package:(denial_topbar|denial_topbar_ui)/');
  final rawProcess = RegExp(r'\bProcess\.(run|runSync|start)\s*\(');

  for (final entity in libDir.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final text = entity.readAsStringSync();
    _expect(
      !topbarImport.hasMatch(text),
      '${entity.path} must not import denial_topbar_ui directly',
    );
    _expect(
      !rawProcess.hasMatch(text),
      '${entity.path} must use denial_services/detached_run.dart instead of raw Process.*',
    );
    _expect(
      !_hasRefReadInDispose(text),
      '${entity.path} must not call ref.read() inside dispose()',
    );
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

  final pubspec = File('pubspec.yaml').readAsStringSync();
  _expect(
    RegExp(r'^version:\s*0\.0\.0\s*$', multiLine: true).hasMatch(pubspec),
    'packages/denial_dock_ui/pubspec.yaml must keep version: 0.0.0',
  );
}
