import 'dart:io';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('semantics_audit_test failed: $message');
}

/// Pure-Dart regression guard verifying that high-frequency user-facing shell
/// surfaces retain explicit Flutter accessibility [Semantics] / `semanticLabel`
/// annotations.
void main() {
  final root = Directory.current.path.endsWith('denial_topbar_ui')
      ? Directory.current.parent.parent.path
      : Directory.current.path;

  final targets = <String, int>{
    'packages/denial_topbar_ui/lib/src/launcher/omni_launcher_cards.dart': 1,
    'packages/denial_topbar_ui/lib/src/panels/nc_card.dart': 1,
    'packages/denial_topbar_ui/lib/src/panels/calendar_widget.dart': 3,
    'packages/denial_topbar_ui/lib/src/bar_button.dart': 1,
    'packages/denial_topbar_ui/lib/src/bar_status_cell.dart': 1,
    'packages/denial_topbar_ui/lib/src/panels/desktop_edit_studio_bar.dart': 2,
    'packages/denial_topbar_ui/lib/src/panels/shell_displays_windows_hub.dart':
        1,
    'packages/denial_topbar_ui/lib/src/panels/shell_displays_color_tabs.dart':
        1,
    'packages/denial_design/lib/src/kit_app_class_picker.dart': 2,
    'packages/denial_design/lib/src/kit_settings_sidebar.dart': 2,
    'packages/denial_dock_ui/lib/src/dock_item.dart': 1,
    'packages/denial_dock_ui/lib/src/dock_item_badge.dart': 1,
  };

  final pattern = RegExp(r'\bSemantics\s*\(|\bsemanticLabel\s*:');
  var totalMatches = 0;

  for (final entry in targets.entries) {
    final file = File('$root/${entry.key}');
    _expect(file.existsSync(), 'Missing audited file: ${entry.key}');
    final content = file.readAsStringSync();
    final count = pattern.allMatches(content).length;
    totalMatches += count;
    _expect(
      count >= entry.value,
      '${entry.key} has $count semantic annotations, expected >= ${entry.value}',
    );
  }

  stdout.writeln(
    'semantics_audit_test passed ($totalMatches annotations across ${targets.length} surfaces)',
  );
}
