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

/// Enforces `denial_dock` architectural invariants:
/// 1. No cross-plugin imports (`package:denial_topbar/`).
/// 2. No raw `Process.run`, `Process.runSync`, or `Process.start` anywhere in
///    `lib/` (must go through `denial_shell_kit/detached_run.dart`).
/// 3. No `ref.read(` inside `dispose()`.
/// 4. Dock settings must register unconditionally in `denial_dock.dart` and
///    reuse canonical `denial_shell_kit` controls (no private `_DockSwitch`,
///    `_DockSlider`, `_SlidingSegments`, or `_LookGrid`).
/// 5. `pubspec.yaml` stays pinned at `version: 0.0.0`.
void main() {
  final libDir = Directory('lib');
  if (!libDir.existsSync()) {
    throw StateError('Run from plugins/denial_dock');
  }

  final topbarImport = RegExp(r'package:denial_topbar/');
  final rawProcess = RegExp(r'\bProcess\.(run|runSync|start)\s*\(');

  for (final entity in libDir.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final text = entity.readAsStringSync();
    _expect(
      !topbarImport.hasMatch(text),
      '${entity.path} must not import denial_topbar directly',
    );
    _expect(
      !rawProcess.hasMatch(text),
      '${entity.path} must use denial_shell_kit/detached_run.dart instead of raw Process.*',
    );
    _expect(
      !_hasRefReadInDispose(text),
      '${entity.path} must not call ref.read() inside dispose()',
    );
  }

  final dockEntry = File('lib/denial_dock.dart').readAsStringSync();
  _expect(
    dockEntry.contains('registerDockSettingsPages()'),
    'denial_dock.dart must register Dock settings unconditionally in DockPlugin.build',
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
    'plugins/denial_dock/pubspec.yaml must keep version: 0.0.0',
  );
}
