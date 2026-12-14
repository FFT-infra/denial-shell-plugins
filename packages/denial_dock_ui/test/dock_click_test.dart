import 'package:denial_dock_ui/src/dock_click.dart';
import 'package:denial_dock_ui/src/dock_settings.dart';

void main() {
  // The outcome a click resolves to, per action.
  ({DockClickKind kind, int index}) click(
    DockClickAction action,
    int count,
    int active,
  ) => DockClick.resolve(action: action, count: count, activeIndex: active);
  _expect(
    click(DockClickAction.minimize, 2, 1) ==
        (kind: DockClickKind.minimize, index: 1),
    'front app minimizes its active window',
  );
  _expect(
    click(DockClickAction.minimize, 2, -1) ==
        (kind: DockClickKind.activate, index: 0),
    'background app comes forward',
  );
  _expect(
    click(DockClickAction.cycle, 3, 0) ==
        (kind: DockClickKind.activate, index: 1),
    'cycle advances',
  );
  _expect(
    click(DockClickAction.previews, 2, 0).kind == DockClickKind.previews &&
        click(DockClickAction.previews, 2, -1).kind == DockClickKind.previews,
    'several windows open the previews',
  );
  _expect(
    click(DockClickAction.previews, 1, 0) ==
        (kind: DockClickKind.minimize, index: 0),
    'one window falls back to minimize',
  );
  _expect(
    click(DockClickAction.raise, 2, 0).kind == DockClickKind.nothing &&
        click(DockClickAction.raise, 1, 0).kind == DockClickKind.nothing &&
        click(DockClickAction.raise, 2, -1) ==
            (kind: DockClickKind.activate, index: 0),
    'raise never minimizes',
  );
  _expect(
    click(DockClickAction.minimize, 0, -1).kind == DockClickKind.nothing,
    'no windows',
  );

  // Minimize mode: a front-most application minimizes, anything else comes
  // forward.
  _expect(
    DockClick.nextIndex(
          action: DockClickAction.minimize,
          count: 3,
          activeIndex: 1,
        ) ==
        null,
    'minimize active',
  );
  _expect(
    DockClick.nextIndex(
          action: DockClickAction.minimize,
          count: 3,
          activeIndex: -1,
        ) ==
        0,
    'minimize raises',
  );

  // A minimized window waits at the end of the visit order, so a click brings
  // a restored window up before a hidden one.
  _expect(
    DockClick.visitOrder(3, const [false, true, false]).toString() ==
        '[0, 2, 1]',
    'minimized last',
  );
  _expect(
    DockClick.nextIndex(
          action: DockClickAction.cycle,
          count: 3,
          activeIndex: 2,
          minimized: const [false, true, false],
        ) ==
        1,
    'cycle enters minimized last',
  );
  _expect(
    DockClick.nextIndex(
          action: DockClickAction.minimize,
          count: 2,
          activeIndex: -1,
          minimized: const [true, false],
        ) ==
        1,
    'background app raises its restored window',
  );

  // Cycle mode advances in stable order and wraps.
  for (var i = 0; i < 3; i++) {
    _expect(
      DockClick.nextIndex(
            action: DockClickAction.cycle,
            count: 3,
            activeIndex: i,
          ) ==
          (i + 1) % 3,
      'cycle $i',
    );
  }
  _expect(
    DockClick.nextIndex(
          action: DockClickAction.cycle,
          count: 1,
          activeIndex: 0,
        ) ==
        0,
    'cycle single window',
  );
  _expect(
    DockClick.nextIndex(
          action: DockClickAction.cycle,
          count: 0,
          activeIndex: 0,
        ) ==
        null,
    'cycle empty',
  );
  // An out-of-range active index falls back to raising the first window.
  _expect(
    DockClick.nextIndex(
          action: DockClickAction.cycle,
          count: 2,
          activeIndex: 7,
        ) ==
        0,
    'cycle stale index',
  );

  _expect(DockClick.activeIndex([false, true, false]) == 1, 'active index');
  _expect(DockClick.activeIndex([false, false]) == -1, 'no active');

  // Settings parse both values and fall back on garbage.
  _expect(
    DockClickAction.parse('cycle') == DockClickAction.cycle,
    'parse cycle',
  );
  _expect(
    DockClickAction.parse('nonsense') == DockClickAction.minimize,
    'parse fallback',
  );
  _expect(
    DockSettings.fromJson({'clickAction': 'cycle'}).clickAction ==
        DockClickAction.cycle,
    'json cycle',
  );
  _expect(
    DockSettings.fromJson({'clickAction': 42}).clickAction ==
        DockClickAction.minimize,
    'json garbage',
  );

  // Wheel scrolling walks the window list in both directions and wraps.
  _expect(
    DockClick.scrollIndex(count: 3, activeIndex: 1, down: true) == 2,
    'scroll down advances',
  );
  _expect(
    DockClick.scrollIndex(count: 3, activeIndex: 1, down: false) == 0,
    'scroll up retreats',
  );
  _expect(
    DockClick.scrollIndex(count: 3, activeIndex: 2, down: true) == 0,
    'scroll down wraps',
  );
  _expect(
    DockClick.scrollIndex(count: 3, activeIndex: 0, down: false) == 2,
    'scroll up wraps',
  );
  _expect(
    DockClick.scrollIndex(count: 3, activeIndex: -1, down: true) == 0,
    'scroll raises a background app',
  );
  _expect(
    DockClick.scrollIndex(count: 1, activeIndex: 0, down: false) == 0,
    'single window stays',
  );
  _expect(
    DockClick.scrollIndex(count: 0, activeIndex: -1, down: true) == null,
    'no windows',
  );

  // macOS raiseAll click action and Super/Cmd+Click modifier resolution.
  _expect(
    DockClick.resolve(
          action: DockClickAction.raiseAll,
          count: 3,
          activeIndex: 0,
        ).kind ==
        DockClickKind.raiseAll,
    'raiseAll raises all windows without minimizing',
  );
  _expect(
    DockClickAction.parse('raiseAll') == DockClickAction.raiseAll,
    'parse raiseAll',
  );
  _expect(
    DockClick.resolveModifier(
          shift: false,
          ctrl: false,
          meta: true,
          shiftAction: DockModifierClickAction.newWindow,
          ctrlAction: DockModifierClickAction.none,
          metaAction: DockModifierClickAction.showInFiles,
          hasWindows: false,
        ) ==
        DockModifierResult.showInFiles,
    'meta+click resolves showInFiles even when app has no windows',
  );
  _expect(
    DockClick.resolveModifier(
          shift: false,
          ctrl: false,
          alt: true,
          shiftAction: DockModifierClickAction.newWindow,
          ctrlAction: DockModifierClickAction.none,
          altAction: DockModifierClickAction.hideOthers,
          hasWindows: true,
        ) ==
        DockModifierResult.hideOthers,
    'alt+click resolves hideOthers',
  );

  _expect(
    DockScrollAction.parse('switch-workspace') ==
        DockScrollAction.switchWorkspace,
    'parse workspace scroll',
  );
  _expect(
    DockScrollAction.parse('nonsense') == DockScrollAction.nothing,
    'scroll parse fallback',
  );
  _expect(
    DockSettings.fromJson({'scrollAction': 'cycle-windows'}).scrollAction ==
        DockScrollAction.cycleWindows,
    'json scroll action',
  );
  _expect(
    DockSettings.defaults.scrollAction == DockScrollAction.nothing,
    'scroll default',
  );

  // A host that lists windows front-most first moves the activated one to
  // the head. Stepping through that list as it is bounces between two of
  // three windows; stepping through the id order visits all of them.
  for (final ordered in const [false, true]) {
    var stack = [30, 10, 20];
    final visited = <int>{};
    for (var clicks = 0; clicks < 6; clicks++) {
      final list = ordered ? DockClick.stable(stack, (id) => id) : stack;
      final next = DockClick.nextIndex(
        action: DockClickAction.cycle,
        count: list.length,
        activeIndex: list.indexOf(stack.first),
      )!;
      final raised = list[next];
      visited.add(raised);
      stack = [raised, ...stack.where((id) => id != raised)];
    }
    _expect(
      visited.length == (ordered ? 3 : 2),
      'cycling ${ordered ? 'by id' : 'by stacking'} visits ${visited.length}',
    );
  }
  _expect(
    DockClick.stable([3, 1, 2], (id) => id).join() == '123',
    'the stable order is by id',
  );

  // Modifier clicks support cycle, raise, and Alt+Click cleanly.
  _expect(
    DockClick.resolveModifier(
          shift: true,
          ctrl: false,
          shiftAction: DockModifierClickAction.cycle,
          ctrlAction: DockModifierClickAction.none,
          hasWindows: true,
        ) ==
        DockModifierResult.cycle,
    'shift+click resolves cycle when windows exist',
  );
  _expect(
    DockClick.resolveModifier(
          shift: false,
          ctrl: false,
          alt: true,
          shiftAction: DockModifierClickAction.newWindow,
          ctrlAction: DockModifierClickAction.none,
          altAction: DockModifierClickAction.raise,
          hasWindows: true,
        ) ==
        DockModifierResult.raise,
    'alt+click resolves raise when windows exist',
  );
  _expect(
    DockClick.resolveModifier(
          shift: false,
          ctrl: false,
          alt: true,
          shiftAction: DockModifierClickAction.newWindow,
          ctrlAction: DockModifierClickAction.none,
          altAction: DockModifierClickAction.cycle,
          hasWindows: false,
        ) ==
        DockModifierResult.nothing,
    'modifier window action returns nothing when no windows exist',
  );
  _expect(
    DockSettings.fromJson({
          'shiftClickAction': 'cycle',
          'altClickAction': 'raise',
        }).altClickAction ==
        DockModifierClickAction.raise &&
        DockSettings.fromJson({
              'shiftClickAction': 'cycle',
            }).shiftClickAction ==
            DockModifierClickAction.cycle,
    'DockSettings round-trips cycle and altClickAction',
  );
  _expect(
    DockClick.resolve(action: DockClickAction.raiseAll, count: 3, activeIndex: 0) ==
        (kind: DockClickKind.raiseAll, index: -1) &&
        DockClickAction.parse('raiseAll') == DockClickAction.raiseAll,
    'raiseAll brings all unminimized windows forward and parses cleanly',
  );
  _expect(
    DockSettings.fromJson({
          'shiftClickAction': 'cycle',
          'altClickAction': 'raise',
          'metaClickAction': 'hideOthers',
        }).metaClickAction ==
        DockModifierClickAction.hideOthers,
    'DockSettings round-trips metaClickAction',
  );
  _expect(
    DockClick.resolveModifier(
          shift: false,
          ctrl: false,
          alt: true,
          meta: true,
          shiftAction: DockModifierClickAction.newWindow,
          ctrlAction: DockModifierClickAction.none,
          altAction: DockModifierClickAction.none,
          metaAction: DockModifierClickAction.showInFiles,
          hasWindows: true,
        ) ==
        DockModifierResult.hideOthers,
    'Option+Cmd+Click resolves hideOthers when Alt is unbound',
  );
  _expect(
    DockClick.resolveModifier(
          shift: true,
          ctrl: false,
          meta: true,
          shiftAction: DockModifierClickAction.newWindow,
          ctrlAction: DockModifierClickAction.none,
          metaAction: DockModifierClickAction.none,
          hasWindows: true,
        ) ==
        DockModifierResult.newWindow,
    'unbound meta modifier does not shadow bound shift modifier',
  );
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}
