import 'package:denial_topbar_ui/src/surface/desktop_reveal_logic.dart';
import 'package:denial_topbar_ui/src/surface/ime_badge_format.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('Assertion failed: $message');
  }
}

void main() {
  // 1. DesktopRevealMode normalization
  _expect(
    DesktopRevealMode.normalize(null) == DesktopRevealMode.singleClick,
    'null defaults to single click',
  );
  _expect(
    DesktopRevealMode.normalize('double') == DesktopRevealMode.doubleClick,
    'double parses',
  );
  _expect(
    DesktopRevealMode.normalize('off') == DesktopRevealMode.off,
    'off parses',
  );

  // 2. DesktopRevealTracker hide -> restore -> no-op cycle
  final tracker = DesktopRevealTracker();
  final initial = <DesktopRevealWindow>[
    const DesktopRevealWindow(
      windowId: 101,
      objectId: 1001,
      monitorId: 1,
      minimized: false,
      isUserApp: true,
    ),
    const DesktopRevealWindow(
      windowId: 102,
      objectId: 1002,
      monitorId: 1,
      minimized: false,
      isUserApp: true,
    ),
    const DesktopRevealWindow(
      windowId: 201,
      objectId: 2001,
      monitorId: 2,
      minimized: false,
      isUserApp: true,
    ),
    const DesktopRevealWindow(
      windowId: 103,
      objectId: 1003,
      monitorId: 1,
      minimized: true,
      isUserApp: true,
    ),
  ];

  final hidePlan = tracker.toggle(monitorId: 1, windows: initial);
  _expect(hidePlan.kind == DesktopRevealActionKind.hide, 'hides visible windows');
  _expect(
    hidePlan.windowIds.length == 2 &&
        hidePlan.windowIds.contains(101) &&
        hidePlan.windowIds.contains(102),
    'only visible windows on monitor 1 are hidden',
  );
  _expect(tracker.isRevealed(1) && !tracker.isRevealed(2), 'per-monitor state');

  // After hiding, all monitor 1 windows are minimized -> second click restores only 1001 & 1002
  final afterHide = <DesktopRevealWindow>[
    const DesktopRevealWindow(
      windowId: 101,
      objectId: 1001,
      monitorId: 1,
      minimized: true,
      isUserApp: true,
    ),
    const DesktopRevealWindow(
      windowId: 102,
      objectId: 1002,
      monitorId: 1,
      minimized: true,
      isUserApp: true,
    ),
    const DesktopRevealWindow(
      windowId: 103,
      objectId: 1003,
      monitorId: 1,
      minimized: true,
      isUserApp: true,
    ),
  ];
  final restorePlan = tracker.toggle(monitorId: 1, windows: afterHide);
  _expect(
    restorePlan.kind == DesktopRevealActionKind.restore,
    'second click restores hidden set',
  );
  _expect(
    restorePlan.objectIds.length == 2 &&
        restorePlan.objectIds.contains(1001) &&
        restorePlan.objectIds.contains(1002) &&
        !restorePlan.objectIds.contains(1003),
    'does not restore windows that were already minimized beforehand',
  );
  _expect(!tracker.isRevealed(1), 'reveal memory cleared after restore');

  // 3. macOS IME badge & label formatting (no middle dots)
  _expect(
    formatMacImeBadge(<String, Object?>{'imActive': true, 'imName': 'pinyin'}) ==
        '拼',
    'pinyin maps to 拼',
  );
  _expect(
    formatMacImeBadge(<String, Object?>{'imActive': false, 'layout': 'us'}) ==
        'ABC',
    'us direct layout maps to ABC',
  );
  _expect(
    formatMacImeBadge(<String, Object?>{'imActive': false, 'layout': 'de'}) ==
        'DE',
    'non-US layout maps to uppercase code',
  );
  final zhPinyin = formatMacImeLabel(
    <String, Object?>{'imActive': true, 'imName': 'pinyin'},
    zh: true,
  );
  final zhAbc = formatMacImeLabel(
    <String, Object?>{'imActive': false, 'layout': 'us'},
    zh: true,
  );
  _expect(zhPinyin == '简体拼音' && !zhPinyin.contains('·'), 'zh pinyin label');
  _expect(zhAbc == 'ABC 英文' && !zhAbc.contains('·'), 'zh ABC label');

  print('wave1_macos_topbar_test: ALL PASSED');
}
