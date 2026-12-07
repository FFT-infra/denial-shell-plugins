import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/platform.dart' show DenialBridge;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_preferences.dart';
import 'bar_settings.dart';
import 'workspace_overview_cards.dart';
import 'workspace_overview_layout.dart';
import 'workspace_overview_overlays.dart';
import 'workspace_preview.dart';

/// Coordinates window tracking, workspace mutations, context menus, rename,
/// keyboard navigation, and drag-and-drop moves for `WorkspaceOverview`.
class WorkspaceOverviewController {
  WorkspaceOverviewController({
    required this.isMounted,
    required this.getRef,
    required this.getServices,
    required this.getMonitorId,
    required this.getHoverSession,
    required this.onClose,
    required this.onRequestState,
  });

  final bool Function() isMounted;
  final WidgetRef Function() getRef;
  final ShellServices Function() getServices;
  final int Function() getMonitorId;
  final WorkspaceHoverSession? Function() getHoverSession;
  final VoidCallback onClose;
  final VoidCallback onRequestState;

  final FocusNode focus = FocusNode(debugLabel: 'workspace overview');
  final GlobalKey rootKey = GlobalKey();
  final GlobalKey gridKey = GlobalKey();
  final Map<int, DenialWindow> _last = <int, DenialWindow>{};
  final Map<int, DenialWindow> ghosts = <int, DenialWindow>{};
  final Set<int> closing = <int>{};
  final List<Timer> _timers = <Timer>[];
  final TextEditingController renameCtrl = TextEditingController();
  late final DenialBridge _bridge;

  OverviewGrid? grid;
  Rect bounds = Rect.zero;
  int count = 0;
  int selected = -1;
  int? selectedWindowId;
  bool keys = false;
  bool settled = false;
  WorkspaceDragState? drag;
  ({DenialWindow window, int workspace})? _previewed;
  WorkspaceContextMenuData? contextMenu;
  int? renamingSpace;
  List<DenialWindow> currentWindows = const <DenialWindow>[];

  static final Map<LogicalKeyboardKey, OverviewMove> _moves =
      <LogicalKeyboardKey, OverviewMove>{
        LogicalKeyboardKey.arrowLeft: OverviewMove.left,
        LogicalKeyboardKey.arrowRight: OverviewMove.right,
        LogicalKeyboardKey.arrowUp: OverviewMove.up,
        LogicalKeyboardKey.arrowDown: OverviewMove.down,
      };

  static final List<LogicalKeyboardKey> _numpad = <LogicalKeyboardKey>[
    LogicalKeyboardKey.numpad0,
    LogicalKeyboardKey.numpad1,
    LogicalKeyboardKey.numpad2,
    LogicalKeyboardKey.numpad3,
    LogicalKeyboardKey.numpad4,
    LogicalKeyboardKey.numpad5,
    LogicalKeyboardKey.numpad6,
    LogicalKeyboardKey.numpad7,
    LogicalKeyboardKey.numpad8,
    LogicalKeyboardKey.numpad9,
  ];

  void init(WidgetRef ref) {
    _bridge = ref.read(denialBridgeProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!isMounted()) return;
      focus.requestFocus();
      settled = true;
    });
  }

  void dispose() {
    endPreview();
    for (final timer in _timers) {
      timer.cancel();
    }
    renameCtrl.dispose();
    focus.dispose();
  }

  bool handleBack() {
    if (renamingSpace != null) {
      cancelRename();
      return true;
    }
    if (contextMenu != null) {
      closeContextMenu();
      return true;
    }
    if (drag != null) {
      dragEnd(cancelled: true);
      return true;
    }
    return false;
  }

  void _later(Duration after, VoidCallback run) {
    late final Timer timer;
    timer = Timer(after, () {
      _timers.remove(timer);
      if (isMounted()) {
        run();
        onRequestState();
      }
    });
    _timers.add(timer);
  }

  void go(int workspace, {bool? close}) {
    final settings =
        getRef().read(barSettingsProvider).value ?? BarSettings.defaults;
    final shouldClose = close ?? settings.overviewCloseOnSwitch;
    if (!shouldClose) getHoverSession()?.pin();
    getServices().switchWorkspace(
      monitorId: getMonitorId(),
      workspaceId: workspace,
    );
    if (shouldClose) onClose();
  }

  void raise(DenialWindow window, {bool close = true}) {
    if (!close) getHoverSession()?.pin();
    getServices().switchWorkspace(
      monitorId: getMonitorId(),
      workspaceId: window.workspaceId,
    );
    getServices().activateWindow(window.objectId);
    if (close) onClose();
  }

  void closeWindow(DenialWindow window) {
    if (closing.contains(window.objectId)) return;
    closing.add(window.objectId);
    onRequestState();
    _bridge.closeWindow(window);
    _later(
      const Duration(milliseconds: 1500),
      () => closing.remove(window.objectId),
    );
  }

  void addWorkspace() {
    if (count >= maximumWorkspaceCount) return;
    getHoverSession()?.pin();
    getRef()
        .read(shellSettingsProvider.notifier)
        .setWorkspaceCount(count + 1.0);
  }

  void removeWorkspace() {
    if (count <= minimumWorkspaceCount) return;
    getHoverSession()?.pin();
    getRef()
        .read(shellSettingsProvider.notifier)
        .setWorkspaceCount(count - 1.0);
  }

  void removeSpecificWorkspace(int space) {
    if (count <= minimumWorkspaceCount || space < 1 || space > count) return;
    getHoverSession()?.pin();
    final spaceWindows = currentWindows
        .where((w) => w.workspaceId == space)
        .toList();
    if (spaceWindows.isNotEmpty) return;

    final ref = getRef();
    final monitorId = getMonitorId();
    final services = getServices();
    if (space < count) {
      for (final w in currentWindows) {
        if (w.workspaceId > space) {
          _bridge.moveWindowToWorkspace(
            w,
            monitorId: monitorId,
            workspaceId: w.workspaceId - 1,
            follow: false,
          );
        }
      }
      final status = ref.read(services.workspace(monitorId));
      if (status.active > space) {
        services.switchWorkspace(
          monitorId: monitorId,
          workspaceId: status.active - 1,
        );
      } else if (status.active == space) {
        services.switchWorkspace(
          monitorId: monitorId,
          workspaceId: math.min(space, count - 1),
        );
      }
    }
    ref.read(barSettingsProvider.notifier).save((s) {
      final shifted = <int, String>{};
      for (final entry in s.workspaceNames.entries) {
        if (entry.key < space) {
          shifted[entry.key] = entry.value;
        } else if (entry.key > space) {
          shifted[entry.key - 1] = entry.value;
        }
      }
      return s.copyWith(workspaceNames: shifted);
    });
    ref.read(shellSettingsProvider.notifier).setWorkspaceCount(count - 1.0);
  }

  void closeAllInSpace(int space) {
    for (final w in currentWindows) {
      if (w.workspaceId == space) closeWindow(w);
    }
  }

  void moveAllInSpace(int fromSpace, int toSpace) {
    if (fromSpace == toSpace) return;
    final monitorId = getMonitorId();
    for (final w in currentWindows) {
      if (w.workspaceId == fromSpace) {
        _bridge.moveWindowToWorkspace(
          w,
          monitorId: monitorId,
          workspaceId: toSpace,
          follow: false,
        );
      }
    }
  }

  void beginRename(int space) {
    getHoverSession()?.pin();
    final settings =
        getRef().read(barSettingsProvider).value ?? BarSettings.defaults;
    renameCtrl.text = settings.workspaceName(space) ?? '';
    contextMenu = null;
    renamingSpace = space;
    onRequestState();
  }

  void commitRename() {
    final space = renamingSpace;
    if (space == null) return;
    final text = renameCtrl.text.trim();
    getRef()
        .read(barSettingsProvider.notifier)
        .save((s) => s.withWorkspaceName(space, text.isEmpty ? null : text));
    renamingSpace = null;
    onRequestState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isMounted()) focus.requestFocus();
    });
  }

  void cancelRename() {
    renamingSpace = null;
    onRequestState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isMounted()) focus.requestFocus();
    });
  }

  void activate(int index) {
    if (index < 0) return;
    if (index >= count) {
      addWorkspace();
    } else {
      go(index + 1);
    }
  }

  void openContextMenu(Offset globalPos, List<WorkspaceMenuEntry> entries) {
    getHoverSession()?.pin();
    final box = rootKey.currentContext?.findRenderObject();
    final local = box is RenderBox ? box.globalToLocal(globalPos) : Offset.zero;
    contextMenu = WorkspaceContextMenuData(anchor: local, entries: entries);
    onRequestState();
  }

  void closeContextMenu() {
    if (contextMenu == null) return;
    contextMenu = null;
    onRequestState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isMounted()) focus.requestFocus();
    });
  }

  void showWindowContextMenu(
    BuildContext context,
    DenialWindow window,
    Offset globalPos,
  ) {
    final ref = getRef();
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    final outputs =
        ref
            .read(displayLayoutProvider)
            ?.outputs
            .where((o) => !o.inputOnly)
            .toList() ??
        const <DisplayOutput>[];
    openContextMenu(
      globalPos,
      buildWindowOverviewMenuEntries(
        context,
        window: window,
        count: count,
        monitorId: getMonitorId(),
        settings: settings,
        outputs: outputs,
        bridge: _bridge,
        onRaise: raise,
        onCloseWindow: closeWindow,
      ),
    );
  }

  void showCardContextMenu(
    BuildContext context,
    int space,
    Offset globalPos,
  ) {
    final settings =
        getRef().read(barSettingsProvider).value ?? BarSettings.defaults;
    final hasWindows = currentWindows.any((w) => w.workspaceId == space);
    openContextMenu(
      globalPos,
      buildCardOverviewMenuEntries(
        context,
        space: space,
        count: count,
        hasWindows: hasWindows,
        settings: settings,
        onGo: go,
        onBeginRename: beginRename,
        onMoveAllInSpace: moveAllInSpace,
        onCloseAllInSpace: closeAllInSpace,
        onRemoveSpecificWorkspace: removeSpecificWorkspace,
      ),
    );
  }

  List<DenialWindow> _windowsInCard(int space) {
    final list = <DenialWindow>[
      for (final w in currentWindows)
        if (w.workspaceId == space && !w.minimized) w,
    ];
    list.sort((a, b) {
      final dy = a.presentationCoordinateRect.center.dy.compareTo(
        b.presentationCoordinateRect.center.dy,
      );
      if (dy.abs() > 0 &&
          (a.presentationCoordinateRect.center.dy -
                      b.presentationCoordinateRect.center.dy)
                  .abs() >
              40) {
        return dy;
      }
      return a.presentationCoordinateRect.center.dx.compareTo(
        b.presentationCoordinateRect.center.dx,
      );
    });
    return list;
  }

  DenialWindow? _focusedWindow() {
    final id = selectedWindowId;
    if (id == null) return null;
    for (final w in currentWindows) {
      if (w.objectId == id) return w;
    }
    return null;
  }

  KeyEventResult onKey(FocusNode node, KeyEvent event) {
    final currentGrid = grid;
    if (currentGrid == null || event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    if (renamingSpace != null) return KeyEventResult.ignored;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (handleBack()) return KeyEventResult.handled;
      onClose();
      return KeyEventResult.handled;
    }

    if (contextMenu != null) return KeyEventResult.ignored;
    getHoverSession()?.pin();

    if (key == LogicalKeyboardKey.tab) {
      _handleTabKey(currentGrid);
      return KeyEventResult.handled;
    }

    final move = _moves[key];
    if (move != null) {
      _handleMoveKey(currentGrid, move);
      return KeyEventResult.handled;
    }

    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    if (key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.backspace) {
      return _handleDeleteKey();
    }

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      final win = _focusedWindow();
      if (win != null) {
        raise(win);
      } else {
        activate(selected);
      }
      return KeyEventResult.handled;
    }

    final pad = _numpad.indexOf(key);
    final digit = pad >= 0 ? pad : int.tryParse(key.keyLabel);
    final target = digit == null ? null : overviewDigitTarget(digit, count);
    if (target != null) {
      keys = true;
      selected = target - 1;
      selectedWindowId = null;
      onRequestState();
      go(target, close: false);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _handleTabKey(OverviewGrid currentGrid) {
    final reverse = HardwareKeyboard.instance.isShiftPressed;
    keys = true;
    final cardSpace = selected + 1;
    final cardWins = selected < count
        ? _windowsInCard(cardSpace)
        : const <DenialWindow>[];
    if (selectedWindowId == null) {
      if (cardWins.isNotEmpty) {
        selectedWindowId = reverse
            ? cardWins.last.objectId
            : cardWins.first.objectId;
      } else if (currentGrid.count > 0) {
        selected = (selected + (reverse ? -1 : 1)) % currentGrid.count;
        if (selected < 0) selected += currentGrid.count;
        final nextWins = selected < count
            ? _windowsInCard(selected + 1)
            : const <DenialWindow>[];
        selectedWindowId = nextWins.isEmpty
            ? null
            : (reverse ? nextWins.last.objectId : nextWins.first.objectId);
      }
    } else {
      final idx = cardWins.indexWhere((w) => w.objectId == selectedWindowId);
      final nextIdx = idx + (reverse ? -1 : 1);
      if (nextIdx >= 0 && nextIdx < cardWins.length) {
        selectedWindowId = cardWins[nextIdx].objectId;
      } else {
        selected = (selected + (reverse ? -1 : 1)) % currentGrid.count;
        if (selected < 0) selected += currentGrid.count;
        final nextWins = selected < count
            ? _windowsInCard(selected + 1)
            : const <DenialWindow>[];
        selectedWindowId = nextWins.isEmpty
            ? null
            : (reverse ? nextWins.last.objectId : nextWins.first.objectId);
      }
    }
    onRequestState();
  }

  void _handleMoveKey(OverviewGrid currentGrid, OverviewMove move) {
    keys = true;
    if (selectedWindowId != null && selected < count) {
      final cardWins = _windowsInCard(selected + 1);
      final idx = cardWins.indexWhere((w) => w.objectId == selectedWindowId);
      if (idx >= 0) {
        if (move == OverviewMove.left || move == OverviewMove.up) {
          if (idx > 0) {
            selectedWindowId = cardWins[idx - 1].objectId;
            onRequestState();
            return;
          }
          if (move == OverviewMove.up) {
            selectedWindowId = null;
            onRequestState();
            return;
          }
        } else if (move == OverviewMove.right || move == OverviewMove.down) {
          if (idx + 1 < cardWins.length) {
            selectedWindowId = cardWins[idx + 1].objectId;
            onRequestState();
            return;
          }
        }
      }
    }
    final nextCard = overviewMoveSelection(
      index: selected,
      count: currentGrid.count,
      columns: currentGrid.columns,
      move: move,
    );
    if (nextCard == selected &&
        move == OverviewMove.down &&
        selectedWindowId == null &&
        selected < count) {
      final cardWins = _windowsInCard(selected + 1);
      if (cardWins.isNotEmpty) {
        selectedWindowId = cardWins.first.objectId;
        onRequestState();
        return;
      }
    }
    selected = nextCard;
    selectedWindowId = null;
    onRequestState();
  }

  KeyEventResult _handleDeleteKey() {
    final win = _focusedWindow();
    if (win != null) {
      final cardWins = _windowsInCard(win.workspaceId);
      final idx = cardWins.indexWhere((w) => w.objectId == win.objectId);
      int? nextId;
      if (cardWins.length > 1) {
        nextId = cardWins[idx + 1 < cardWins.length ? idx + 1 : idx - 1]
            .objectId;
      }
      selectedWindowId = nextId;
      onRequestState();
      closeWindow(win);
      return KeyEventResult.handled;
    }
    if (selected >= 0 && selected < count) {
      final space = selected + 1;
      final hasAny = currentWindows.any((w) => w.workspaceId == space);
      if (!hasAny && count > minimumWorkspaceCount) {
        removeSpecificWorkspace(space);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void dragStart(DenialWindow window, Offset global) {
    getHoverSession()?.pin();
    contextMenu = null;
    drag = WorkspaceDragState(window, global)..target = null;
    onRequestState();
    dragMove(global);
  }

  void dragMove(Offset global) {
    final currentDrag = drag;
    final currentGrid = grid;
    final box = gridKey.currentContext?.findRenderObject();
    if (currentDrag == null || currentGrid == null || box is! RenderBox) {
      return;
    }
    final local = box.globalToLocal(global);
    final hit = currentGrid.cardAt(local.dx, local.dy);
    final canAdd = count < maximumWorkspaceCount;
    final maxTarget = canAdd ? count : count - 1;
    final target = hit != null && hit <= maxTarget ? hit : null;
    Offset? point;
    int? space;
    if (target != null &&
        (target == count ||
            currentDrag.window.minimized ||
            target + 1 != currentDrag.window.workspaceId)) {
      space = target + 1;
      final card = currentGrid.cardRect(target);
      final p = cardPointToScreen(
        x: local.dx - card.left,
        y: local.dy - card.top,
        screen: workspaceOvRect(bounds),
        cardWidth: card.width,
        cardHeight: card.height,
      );
      point = Offset(p.x, p.y);
    }
    final moved = point != currentDrag.point || target != currentDrag.target;
    currentDrag
      ..at = global
      ..target = target
      ..point = point;
    onRequestState();
    if (!moved) return;
    final monitorId = getMonitorId();
    if (point == null || space == null || target == count) {
      endPreview();
    } else {
      final previous = _previewed;
      if (previous != null && previous.workspace != space) endPreview();
      _previewed = (window: currentDrag.window, workspace: space);
      _bridge.previewWindowDropOnWorkspace(
        currentDrag.window,
        monitorId: monitorId,
        workspaceId: space,
        point: point,
      );
    }
  }

  void endPreview() {
    final previewed = _previewed;
    if (previewed == null) return;
    _previewed = null;
    _bridge.previewWindowDropOnWorkspace(
      previewed.window,
      monitorId: getMonitorId(),
      workspaceId: previewed.workspace,
    );
  }

  void dragEnd({bool cancelled = false}) {
    final currentDrag = drag;
    if (currentDrag == null) return;
    endPreview();
    drag = null;
    onRequestState();
    final target = currentDrag.target;
    final point = currentDrag.point;
    if (cancelled || target == null || point == null) return;

    final monitorId = getMonitorId();
    if (target == count && count < maximumWorkspaceCount) {
      final nextSpace = count + 1;
      getRef()
          .read(shellSettingsProvider.notifier)
          .setWorkspaceCount(nextSpace.toDouble());
      if (currentDrag.window.minimized) {
        _bridge.minimizeWindow(currentDrag.window);
      }
      _bridge.moveWindowToWorkspace(
        currentDrag.window,
        monitorId: monitorId,
        workspaceId: nextSpace,
        follow: false,
      );
      return;
    }

    if (currentDrag.window.minimized) {
      _bridge.minimizeWindow(currentDrag.window);
    }
    _bridge.dropWindowOnWorkspace(
      currentDrag.window,
      monitorId: monitorId,
      workspaceId: target + 1,
      point: point,
    );
  }

  void track(List<DenialWindow> windows, Duration exit) {
    final now = <int, DenialWindow>{for (final w in windows) w.objectId: w};
    for (final entry in _last.entries) {
      if (now.containsKey(entry.key) || exit == Duration.zero) continue;
      final id = entry.key;
      ghosts[id] = entry.value;
      _later(exit, () {
        ghosts.remove(id);
        closing.remove(id);
      });
    }
    for (final id in now.keys) {
      ghosts.remove(id);
    }
    _last
      ..clear()
      ..addAll(now);
  }
}
