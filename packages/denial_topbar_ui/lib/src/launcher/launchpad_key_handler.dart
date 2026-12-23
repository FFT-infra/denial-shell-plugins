import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'launchpad_model.dart';
import 'launchpad_prefs.dart';

/// Stateless keyboard dispatcher for [LaunchpadView]: handles Escape cascade,
/// type-to-search activation, search-grid arrow/Enter navigation, whole-page
/// flips, and 2D per-page grid cursor navigation.
KeyEventResult handleLaunchpadKeyEvent(
  KeyEvent event, {
  required bool folderOpen,
  required bool menuOpen,
  required bool jiggleOrBatchActive,
  required TextEditingController searchCtrl,
  required FocusNode searchFocus,
  required FocusNode rootFocus,
  required int currentPage,
  required LaunchpadGridCursor? cursor,
  required int searchSelectedIndex,
  required List<List<LaunchpadGridEntry>> pages,
  required List<LaunchpadSearchHit> searchHits,
  required VoidCallback onDismissMenu,
  required VoidCallback onExitJiggle,
  required VoidCallback onClearCursor,
  required VoidCallback onCloseLaunchpad,
  required ValueChanged<int> onGoToPage,
  required ValueChanged<LaunchpadGridCursor> onSetCursor,
  required ValueChanged<int> onSetSearchIndex,
  required ValueChanged<String> onLaunchApp,
  required void Function(String folderId, int localIndex) onOpenFolderByKey,
  int? columns,
  int? rows,
  VoidCallback? onRefresh,
}) {
  if (folderOpen) return KeyEventResult.ignored;
  if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
    return KeyEventResult.ignored;
  }
  final key = event.logicalKey;
  final hw = HardwareKeyboard.instance;
  final hasMod = hw.isMetaPressed || hw.isControlPressed;

  if (key == LogicalKeyboardKey.escape) {
    if (menuOpen) {
      onDismissMenu();
      return KeyEventResult.handled;
    }
    if (jiggleOrBatchActive) {
      onExitJiggle();
      return KeyEventResult.handled;
    }
    if (searchCtrl.text.isNotEmpty) {
      searchCtrl.clear();
      searchFocus.unfocus();
      rootFocus.requestFocus();
      return KeyEventResult.handled;
    }
    if (cursor != null) {
      onClearCursor();
      return KeyEventResult.handled;
    }
    onCloseLaunchpad();
    return KeyEventResult.handled;
  }

  // Command/Ctrl shortcuts: Focus Search (F), Refresh (R), Direct Page Jump (1-9).
  if (hasMod && !hw.isAltPressed) {
    if (key == LogicalKeyboardKey.keyF) {
      searchFocus.requestFocus();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyR && onRefresh != null) {
      onRefresh();
      return KeyEventResult.handled;
    }
    final digitPage = switch (key) {
      LogicalKeyboardKey.digit1 => 0,
      LogicalKeyboardKey.digit2 => 1,
      LogicalKeyboardKey.digit3 => 2,
      LogicalKeyboardKey.digit4 => 3,
      LogicalKeyboardKey.digit5 => 4,
      LogicalKeyboardKey.digit6 => 5,
      LogicalKeyboardKey.digit7 => 6,
      LogicalKeyboardKey.digit8 => 7,
      LogicalKeyboardKey.digit9 => 8,
      _ => null,
    };
    if (digitPage != null && pages.isNotEmpty) {
      onGoToPage(digitPage.clamp(0, pages.length - 1));
      return KeyEventResult.handled;
    }
  }

  // Type-to-search (or Backspace while browsing search results from rootFocus).
  if (!searchFocus.hasFocus && !hasMod && !hw.isAltPressed) {
    if (key == LogicalKeyboardKey.backspace && searchCtrl.text.isNotEmpty) {
      searchFocus.requestFocus();
      final text = searchCtrl.text;
      searchCtrl.text = text.substring(0, text.length - 1);
      searchCtrl.selection = TextSelection.collapsed(
        offset: searchCtrl.text.length,
      );
      return KeyEventResult.handled;
    }
    if (event.character != null &&
        event.character!.trim().isNotEmpty &&
        event.character!.codeUnitAt(0) >= 32) {
      searchFocus.requestFocus();
      searchCtrl.text = searchCtrl.text + event.character!;
      searchCtrl.selection = TextSelection.collapsed(
        offset: searchCtrl.text.length,
      );
      return KeyEventResult.handled;
    }
  }

  if (searchCtrl.text.trim().isNotEmpty) {
    if (searchHits.isEmpty) return KeyEventResult.ignored;
    final cols = columns ?? shellLaunchpadPrefs.columns;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      onLaunchApp(
        searchHits[searchSelectedIndex.clamp(0, searchHits.length - 1)].app.id,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab) {
      if (searchFocus.hasFocus) {
        searchFocus.unfocus();
        rootFocus.requestFocus();
      }
      final step = hw.isShiftPressed ? -1 : 1;
      final next = (searchSelectedIndex + step) % searchHits.length;
      onSetSearchIndex(next < 0 ? next + searchHits.length : next);
      return KeyEventResult.handled;
    }
    final delta = switch (key) {
      LogicalKeyboardKey.arrowRight => 1,
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowDown => cols,
      LogicalKeyboardKey.arrowUp => -cols,
      _ => 0,
    };
    if (delta == 0) return KeyEventResult.ignored;
    if (searchFocus.hasFocus &&
        (key == LogicalKeyboardKey.arrowDown ||
            key == LogicalKeyboardKey.arrowUp)) {
      searchFocus.unfocus();
      rootFocus.requestFocus();
    }
    onSetSearchIndex(
      (searchSelectedIndex + delta).clamp(0, searchHits.length - 1),
    );
    return KeyEventResult.handled;
  }

  if (key == LogicalKeyboardKey.tab && pages.isNotEmpty) {
    if (searchFocus.hasFocus) {
      searchFocus.unfocus();
      rootFocus.requestFocus();
    }
    final next = launchpadNextPageCursor(
      current: cursor,
      dir: hw.isShiftPressed ? LaunchpadNavDir.left : LaunchpadNavDir.right,
      pages: pages,
      columns: columns ?? shellLaunchpadPrefs.columns,
      rows: rows ?? shellLaunchpadPrefs.rows,
      fallbackPage: currentPage,
    );
    if (next != null) {
      onSetCursor(next);
      onGoToPage(next.page);
    }
    return KeyEventResult.handled;
  }

  if (key == LogicalKeyboardKey.home && pages.isNotEmpty) {
    onGoToPage(0);
    return KeyEventResult.handled;
  }
  if (key == LogicalKeyboardKey.end && pages.isNotEmpty) {
    onGoToPage(pages.length - 1);
    return KeyEventResult.handled;
  }
  if (key == LogicalKeyboardKey.pageDown ||
      (hasMod && key == LogicalKeyboardKey.arrowRight)) {
    onGoToPage(currentPage + 1);
    return KeyEventResult.handled;
  }
  if (key == LogicalKeyboardKey.pageUp ||
      (hasMod && key == LogicalKeyboardKey.arrowLeft)) {
    onGoToPage(currentPage - 1);
    return KeyEventResult.handled;
  }

  LaunchpadNavDir? dir;
  if (key == LogicalKeyboardKey.arrowRight) dir = LaunchpadNavDir.right;
  if (key == LogicalKeyboardKey.arrowLeft) dir = LaunchpadNavDir.left;
  if (key == LogicalKeyboardKey.arrowDown) dir = LaunchpadNavDir.down;
  if (key == LogicalKeyboardKey.arrowUp) dir = LaunchpadNavDir.up;
  if (dir != null && pages.isNotEmpty) {
    if (searchFocus.hasFocus) {
      searchFocus.unfocus();
      rootFocus.requestFocus();
    }
    final next = launchpadNextPageCursor(
      current: cursor,
      dir: dir,
      pages: pages,
      columns: columns ?? shellLaunchpadPrefs.columns,
      rows: rows ?? shellLaunchpadPrefs.rows,
      fallbackPage: currentPage,
    );
    if (next != null) {
      onSetCursor(next);
      onGoToPage(next.page);
    }
    return KeyEventResult.handled;
  }

  if ((key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter) &&
      cursor != null &&
      cursor.page < pages.length &&
      cursor.localIndex < pages[cursor.page].length) {
    final focused = pages[cursor.page][cursor.localIndex];
    if (focused.isFolder) {
      onOpenFolderByKey(focused.folderId!, cursor.localIndex);
    } else {
      onLaunchApp(focused.appId!);
    }
    return KeyEventResult.handled;
  }
  return KeyEventResult.ignored;
}
