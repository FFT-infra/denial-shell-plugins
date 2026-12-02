import 'package:denial_shell_kit/kit_edit_mode.dart';

void _expect(bool ok, String message) {
  if (!ok) throw StateError('FAIL: $message');
}

void main() {
  // 1. Screen-edge snapping works symmetrically on wide and tall displays.
  _expect(
    kitSnapEdgeFromPoint(x: 960, y: 40, width: 1920, height: 1080) ==
        KitEditSnapEdge.top,
    'near top snaps top',
  );
  _expect(
    kitSnapEdgeFromPoint(x: 960, y: 1030, width: 1920, height: 1080) ==
        KitEditSnapEdge.bottom,
    'near bottom snaps bottom',
  );
  _expect(
    kitSnapEdgeFromPoint(x: 80, y: 540, width: 1920, height: 1080) ==
        KitEditSnapEdge.left,
    'near left snaps left',
  );
  _expect(
    kitSnapEdgeFromPoint(x: 1850, y: 540, width: 1920, height: 1080) ==
        KitEditSnapEdge.right,
    'near right snaps right',
  );

  // 2. Undo / Redo / Revert history tracks bar & dock snapshots atomically.
  final s0 = KitDesktopEditSnapshot(
    barModeKey: 'shown',
    dockEnabled: true,
    barLayout: const <String, Object?>{'side': 'top', 'barHeight': 30},
    dockLayout: const <String, Object?>{'position': 'bottom', 'iconSize': 42.0},
  );
  final s1 = KitDesktopEditSnapshot(
    barModeKey: 'shown',
    dockEnabled: true,
    barLayout: const <String, Object?>{'side': 'bottom', 'barHeight': 34},
    dockLayout: const <String, Object?>{'position': 'left', 'iconSize': 48.0},
  );
  final s2 = KitDesktopEditSnapshot(
    barModeKey: 'islandOnly',
    dockEnabled: false,
    barLayout: const <String, Object?>{'side': 'bottom', 'barHeight': 34},
    dockLayout: const <String, Object?>{'position': 'left', 'iconSize': 48.0},
  );

  final history = KitDesktopEditHistory(s0);
  _expect(!history.canUndo && !history.canRedo && !history.isDirty, 'clean init');
  history.record(s0);
  _expect(!history.canUndo, 'duplicate snapshot is ignored');
  history.record(s1);
  history.record(s2);
  _expect(history.canUndo && !history.canRedo && history.isDirty, 'recorded 2 edits');
  _expect(history.undo() == s1, 'first undo returns s1');
  _expect(history.canRedo, 'undo enables redo');
  _expect(history.undo() == s0, 'second undo returns baseline');
  _expect(!history.canUndo && !history.isDirty, 'back at baseline');
  _expect(history.redo() == s1, 'redo returns s1');
  _expect(history.revertToBaseline() == s0, 'revert returns baseline');
  _expect(history.canUndo, 'revert itself is undoable');
}
