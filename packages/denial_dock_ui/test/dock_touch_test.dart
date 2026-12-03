import 'dart:convert';
import 'dart:io';

import 'package:denial_dock_ui/src/dock_settings.dart';
import 'package:denial_dock_ui/src/dock_touch_math.dart';

Future<void> main() async {
  // 1. Edge swipe classification across all 4 screen edges.
  for (final pos in DockPosition.values) {
    final (inDx, inDy) = switch (pos) {
      DockPosition.bottom => (0.0, -32.0),
      DockPosition.top => (0.0, 32.0),
      DockPosition.left => (32.0, 0.0),
      DockPosition.right => (-32.0, 0.0),
    };
    _expect(
      DockTouchMath.classifyEdgeSwipe(pos, dx: inDx, dy: inDy, threshold: 28) ==
          DockSwipeDirection.inward,
      '$pos inward swipe',
    );
    _expect(
      DockTouchMath.classifyEdgeSwipe(
            pos,
            dx: -inDx,
            dy: -inDy,
            threshold: 28,
          ) ==
          DockSwipeDirection.outward,
      '$pos outward swipe',
    );
    _expect(
      DockTouchMath.isInwardIconSwipe(pos, dx: inDx, dy: inDy, threshold: 28) &&
          !DockTouchMath.isInwardIconSwipe(
            pos,
            dx: -inDx,
            dy: -inDy,
            threshold: 28,
          ),
      '$pos inward icon swipe detection',
    );
  }

  // Sub-threshold or mostly horizontal scrub along bottom dock must NOT fire.
  _expect(
    DockTouchMath.classifyEdgeSwipe(
          DockPosition.bottom,
          dx: 2,
          dy: -20,
          threshold: 28,
        ) ==
        DockSwipeDirection.none,
    'short vertical drag below threshold stays none',
  );
  _expect(
    DockTouchMath.classifyEdgeSwipe(
          DockPosition.bottom,
          dx: 60,
          dy: -35,
          threshold: 28,
        ) ==
        DockSwipeDirection.none,
    'diagonal scrub along bottom dock does not trigger edge swipe',
  );
  _expect(
    DockTouchMath.classifyEdgeSwipe(
          DockPosition.left,
          dx: 35,
          dy: 60,
          threshold: 28,
        ) ==
        DockSwipeDirection.none,
    'diagonal scrub along left dock does not trigger edge swipe',
  );

  // Label clearance moves bubble clear of fingertip when touch-scrubbing.
  _expect(
    DockTouchMath.labelClearOffset(touchActive: false, iconSize: 48) == 0.0 &&
        DockTouchMath.labelClearOffset(touchActive: true, iconSize: 48) >= 28.0 &&
        DockTouchMath.labelClearOffset(touchActive: true, iconSize: 64) > 30.0,
    'labelClearOffset clears finger on touch scrub',
  );

  // 2. Touch settings defaults, enum roundtrip, clamping, and JSON persistence.
  const defaults = DockSettings.defaults;
  _expect(
    defaults.touchEdgeSwipeReveal &&
        defaults.touchEdgeSwipeThreshold == 28.0 &&
        defaults.touchMagnify &&
        defaults.touchLongPressMs == 420 &&
        defaults.touchLongPressAction == DockTouchLongPressAction.menuAndDrag &&
        defaults.touchSwipeInwardAction == DockTouchSwipeAction.previews &&
        defaults.touchHitSlop == 6.0,
    'touch defaults',
  );

  for (final action in DockTouchLongPressAction.values) {
    _expect(
      DockTouchLongPressAction.parse(action.key) == action,
      'touchLongPressAction roundtrip ${action.key}',
    );
  }
  _expect(
    DockTouchLongPressAction.parse('invalid') ==
        DockTouchLongPressAction.menuAndDrag,
    'touchLongPressAction fallback',
  );
  for (final swipe in DockTouchSwipeAction.values) {
    _expect(
      DockTouchSwipeAction.parse(swipe.key) == swipe,
      'touchSwipeInwardAction roundtrip ${swipe.key}',
    );
  }
  _expect(
    DockTouchSwipeAction.parse('invalid') == DockTouchSwipeAction.previews,
    'touchSwipeInwardAction fallback',
  );

  _expect(
    DockSettings.clampTouchEdgeSwipeThreshold(2) == 12.0 &&
        DockSettings.clampTouchEdgeSwipeThreshold(150) == 80.0 &&
        DockSettings.clampTouchLongPressMs(50) == 200 &&
        DockSettings.clampTouchLongPressMs(2000) == 900 &&
        DockSettings.clampTouchHitSlop(-4) == 0.0 &&
        DockSettings.clampTouchHitSlop(50) == 16.0,
    'touch settings clamping bounds',
  );

  final customTouch = defaults.copyWith(
    touchEdgeSwipeReveal: false,
    touchEdgeSwipeThreshold: 44.0,
    touchMagnify: false,
    touchLongPressMs: 640,
    touchLongPressAction: DockTouchLongPressAction.previews,
    touchSwipeInwardAction: DockTouchSwipeAction.menu,
    touchHitSlop: 12.0,
  );
  final tempDir = Directory.systemTemp.createTempSync('dock_touch_test_');
  try {
    final file = File('${tempDir.path}/denial_dock.json');
    final store = DockPreferencesStore(file);
    await store.write(customTouch);
    final raw = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    _expect(raw['touchLongPressAction'] == 'previews', 'serialized enum key');
    final reloaded = await store.read();
    _expect(
      !reloaded.touchEdgeSwipeReveal &&
          reloaded.touchEdgeSwipeThreshold == 44.0 &&
          !reloaded.touchMagnify &&
          reloaded.touchLongPressMs == 640 &&
          reloaded.touchLongPressAction == DockTouchLongPressAction.previews &&
          reloaded.touchSwipeInwardAction == DockTouchSwipeAction.menu &&
          reloaded.touchHitSlop == 12.0,
      'DockPreferencesStore roundtrips all touch settings',
    );
  } finally {
    tempDir.deleteSync(recursive: true);
  }
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}
