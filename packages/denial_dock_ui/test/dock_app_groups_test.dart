import 'package:denial_dock_ui/src/dock_extras.dart';
import 'package:denial_dock_ui/src/dock_settings.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('dock_app_groups_test failed: $message');
}

void main() {
  // 1. DockAppGroup JSON round-trip & deduplication.
  const group = DockAppGroup(
    id: 'work',
    name: 'Productivity',
    appIds: <String>['org.mozilla.firefox', 'code'],
  );
  final parsed = DockAppGroup.fromJson(group.toJson());
  _expect(parsed == group, 'DockAppGroup round-trips cleanly');

  final updated = DockSettings.defaults.withUpsertedAppGroup(group);
  _expect(updated.appGroups.length == 1, 'upsert adds app group');
  final removedApp = updated.withoutAppInGroup('work', 'code');
  _expect(
    removedApp.appGroups.first.appIds.length == 1 &&
        removedApp.appGroups.first.appIds.first == 'org.mozilla.firefox',
    'withoutAppInGroup removes one member',
  );
  final cleared = removedApp.withoutAppGroup('work');
  _expect(cleared.appGroups.isEmpty, 'withoutAppGroup removes group');

  // 2. Drag-to-open command formatting.
  final cmd1 = DockExtras.openWithAppCommand('org.gnome.TextEditor', '/tmp/a.txt');
  _expect(
    cmd1.length == 3 &&
        cmd1[0] == 'gtk-launch' &&
        cmd1[1] == 'org.gnome.TextEditor.desktop' &&
        cmd1[2] == '/tmp/a.txt',
    'openWithAppCommand appends .desktop when missing',
  );
  final cmd2 = DockExtras.openWithAppCommand('code.desktop', '/tmp/b.dart');
  _expect(
    cmd2[1] == 'code.desktop',
    'openWithAppCommand preserves existing .desktop suffix',
  );
}
