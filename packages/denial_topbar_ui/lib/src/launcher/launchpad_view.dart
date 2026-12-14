import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show closeKitPanel;
import 'package:denial_design/kit_settings.dart' show openKitSettingsPage;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show KitModPanelScope;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'launchpad_context_menu.dart';
import 'launchpad_folder_ui.dart';
import 'launchpad_grid_surface.dart';
import 'launchpad_key_handler.dart';
import 'launchpad_model.dart';
import 'launchpad_physics.dart';
import 'launchpad_prefs.dart';
import 'omni_launcher_models.dart';

enum _PointerMode { idle, tileCandidate, itemDrag, blankCandidate, pageDrag }

/// 1:1 classic macOS Sequoia full-screen Launchpad (`omni.launchpad`):
/// - Pure Gaussian-blurred desktop wallpaper (no leaked topbar/widgets/windows)
///   with real wallpaper luminance sampling for adaptive contrast.
/// - Single unified pointer & scroll physics engine (zero PageView vs drag
///   arena conflicts, 1:1 trackpad/wheel rubber-band page follow).
/// - True per-page layout with smart macOS default folders, real trailing new
///   page creation, continuous folder drag-out handoff, macOS Jiggle & batch
///   multi-select, Mandarin pinyin + folder search with "Show in Layout", and
///   last-page recall.
class LaunchpadView extends ConsumerStatefulWidget {
  const LaunchpadView({required this.services, super.key});

  final ShellServices services;

  @override
  ConsumerState<LaunchpadView> createState() => _LaunchpadViewState();
}

class _LaunchpadViewState extends ConsumerState<LaunchpadView>
    with TickerProviderStateMixin {
  late final AnimationController _openCtrl;
  late final AnimationController _snapCtrl;
  late final AnimationController _landingCtrl;
  late final AnimationController _jiggleCtrl;
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final FocusNode _rootFocus = FocusNode();
  final GlobalKey _gridAreaKey = GlobalKey();

  int _currentPage = 0;
  double _scrollOffsetX = 0;
  double _snapFromX = 0;
  double _snapToX = 0;
  double _lastViewportWidth = 1440;
  bool _scrollInitialized = false;
  bool _closing = false;

  LaunchpadGridCursor? _cursor;
  int _searchSelectedIndex = 0;
  String? _highlightedAppKey;
  Timer? _highlightTimer;

  // Open folder modal state.
  String? _openFolderId;
  Rect? _openFolderOriginRect;
  bool _openFolderEditName = false;
  bool _openFolderByKeyboard = false;
  String? _openFolderHighlightAppId;

  // Edit / Jiggle & Batch multi-select state.
  bool _jiggleMode = false;
  bool _batchMode = false;
  final Set<String> _batchSelectedKeys = <String>{};

  // Unified pointer & drag state machine.
  _PointerMode _pointerMode = _PointerMode.idle;
  Offset? _pointerDownPos;
  double _pageDragStartScrollX = 0;
  double _lastDragVelocityX = 0;
  int? _dragSourcePage;
  int? _dragSourceLocal;
  String? _handoffFromFolderId;
  LaunchpadGridEntry? _dragEntry;
  Offset? _dragPointerGlobal;
  int? _dragHoverReorderLocal;
  int? _dragMergeTargetPage;
  int? _dragMergeTargetLocal;
  int _edgeFlipDir = 0;
  Timer? _edgeFlipTimer;
  Timer? _longPressTimer;
  bool _suppressNextTap = false;
  LaunchpadDragLandingState? _landing;

  // Trackpad / wheel 1:1 continuous scroll state.
  bool _wheelScrolling = false;
  double _wheelStartScrollX = 0;
  double _wheelAccumX = 0;
  double _wheelLastDelta = 0;
  Timer? _wheelSnapTimer;

  // Context menu state.
  Offset? _menuAnchor;
  List<LaunchpadMenuAction>? _menuActions;

  List<List<LaunchpadGridEntry>> _lastPages = const <List<LaunchpadGridEntry>>[];
  Map<String, LaunchableApplication> _lastAppById =
      const <String, LaunchableApplication>{};
  double _lastHorizPad = 120;
  double _lastIconSize = 86;

  @override
  void initState() {
    super.initState();
    shellLaunchpadLayout.ensureLoaded();
    shellLaunchpadPrefs.ensureLoaded();
    shellLaunchpadLayout.addListener(_onStoreChanged);
    shellLaunchpadPrefs.addListener(_onStoreChanged);
    _searchCtrl.addListener(_onSearchChanged);
    _currentPage = shellLaunchpadLayout.lastPage;

    _openCtrl = AnimationController(
      vsync: this,
      duration: shellLaunchpadPrefs.animationsEnabled
          ? const Duration(milliseconds: 220)
          : Duration.zero,
    );
    _snapCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    )..addListener(() {
        final t = Curves.easeOutCubic.transform(_snapCtrl.value);
        if (mounted) {
          setState(() => _scrollOffsetX = ui.lerpDouble(_snapFromX, _snapToX, t)!);
        }
      });
    _landingCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    )..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) {
          setState(() => _landing = null);
        }
      });
    _jiggleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 135),
    );
    unawaited(_openCtrl.forward());

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _rootFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _edgeFlipTimer?.cancel();
    _longPressTimer?.cancel();
    _wheelSnapTimer?.cancel();
    _highlightTimer?.cancel();
    shellLaunchpadLayout.removeListener(_onStoreChanged);
    shellLaunchpadPrefs.removeListener(_onStoreChanged);
    _searchCtrl.removeListener(_onSearchChanged);
    _openCtrl.dispose();
    _snapCtrl.dispose();
    _landingCtrl.dispose();
    _jiggleCtrl.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _rootFocus.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  void _onSearchChanged() {
    _searchSelectedIndex = 0;
    if (_openFolderId != null && _searchCtrl.text.isNotEmpty) {
      _openFolderId = null;
    }
    if (_searchCtrl.text.isNotEmpty) _cursor = null;
    if (mounted) setState(() {});
  }

  double get _pageStride => _lastViewportWidth + kLaunchpadPageSpacing;

  void _setJiggleMode(bool enabled) {
    if (_jiggleMode == enabled) return;
    setState(() {
      _jiggleMode = enabled;
      if (!enabled) {
        _batchMode = false;
        _batchSelectedKeys.clear();
      }
    });
    if (enabled && shellLaunchpadPrefs.animationsEnabled) {
      unawaited(_jiggleCtrl.repeat(reverse: true));
    } else {
      _jiggleCtrl.stop();
      _jiggleCtrl.value = 0.5;
    }
  }

  void _toggleBatchMode(bool enabled, {String? initialKey}) {
    setState(() {
      _batchMode = enabled;
      if (!enabled) {
        _batchSelectedKeys.clear();
      } else if (initialKey != null) {
        _batchSelectedKeys.add(initialKey);
      }
    });
    _setJiggleMode(enabled);
  }

  Future<void> _closeLaunchpad() async {
    if (_closing) return;
    _closing = true;
    _edgeFlipTimer?.cancel();
    _longPressTimer?.cancel();
    _wheelSnapTimer?.cancel();
    shellLaunchpadLayout.setLastPage(_currentPage);
    if (shellLaunchpadPrefs.animationsEnabled) {
      _openCtrl.duration = const Duration(milliseconds: 170);
      await _openCtrl.reverse();
    }
    if (!mounted) return;
    final sid = KitModPanelScope.of(context).surfaceId;
    if (sid != null && sid.isNotEmpty) {
      closeKitPanel(sid);
    } else {
      closeKitPanel();
    }
  }

  void _launchApp(String desktopId) {
    final mid = KitModPanelScope.of(context).output?.monitorId;
    shellOmniFrecency.recordLaunch('app:$desktopId');
    unawaited(_closeLaunchpad());
    unawaited(widget.services.launchApplication(desktopId, monitorId: mid));
  }

  void _openSettings() {
    unawaited(_closeLaunchpad());
    openKitSettingsPage('launcher');
  }

  void _goToPage(int page, int maxPages, {bool animated = true}) {
    final target = page.clamp(0, math.max<int>(0, maxPages - 1)).toInt();
    _currentPage = target;
    if (target < _lastPages.length) {
      shellLaunchpadLayout.setLastPage(target);
    }
    final destX = -target * _pageStride;
    if (!animated || !shellLaunchpadPrefs.animationsEnabled) {
      _snapCtrl.stop();
      setState(() => _scrollOffsetX = destX);
      return;
    }
    _snapFromX = _scrollOffsetX;
    _snapToX = destX;
    _snapCtrl.forward(from: 0);
  }

  void _applyRubberBandScroll(double rawOffset, int maxPages) {
    final minX = -math.max<int>(0, maxPages - 1) * _pageStride;
    const maxX = 0.0;
    double clamped = rawOffset;
    if (rawOffset > maxX) {
      clamped = maxX +
          launchpadRubberBand(rawOffset - maxX, limit: _lastViewportWidth * 0.22);
    } else if (rawOffset < minX) {
      clamped = minX +
          launchpadRubberBand(rawOffset - minX, limit: _lastViewportWidth * 0.22);
    }
    setState(() => _scrollOffsetX = clamped);
  }

  void _handlePointerScroll(PointerScrollEvent event, int pageCount) {
    if (_openFolderId != null ||
        _menuActions != null ||
        _searchCtrl.text.isNotEmpty ||
        pageCount <= 1) {
      return;
    }
    final dx = event.scrollDelta.dx;
    final dy = event.scrollDelta.dy;
    final raw = dx.abs() > dy.abs() ? dx : dy;
    if (raw.abs() < 0.5) return;
    final dir = shellLaunchpadPrefs.naturalScrollPaging ? -1.0 : 1.0;
    final deltaX = raw * dir * 2.2;

    if (!_wheelScrolling) {
      _snapCtrl.stop();
      _wheelScrolling = true;
      _wheelStartScrollX = _scrollOffsetX;
      _wheelAccumX = 0;
    }
    _wheelAccumX += deltaX;
    _wheelLastDelta = deltaX;
    _applyRubberBandScroll(_wheelStartScrollX + _wheelAccumX, pageCount);

    _wheelSnapTimer?.cancel();
    _wheelSnapTimer = Timer(const Duration(milliseconds: 130), () {
      if (!mounted) return;
      final threshold = _pageStride * 0.14;
      var target = _currentPage;
      if (_wheelAccumX < -threshold || _wheelLastDelta < -28) {
        target = _currentPage + 1;
      } else if (_wheelAccumX > threshold || _wheelLastDelta > 28) {
        target = _currentPage - 1;
      }
      _wheelScrolling = false;
      _wheelAccumX = 0;
      _goToPage(target, pageCount);
    });
  }

  Rect? _gridAreaGlobalRect() {
    final box = _gridAreaKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Rect? _cellGlobalRect(int localIndex) {
    final area = _gridAreaGlobalRect();
    if (area == null) return null;
    final b = launchpadCellBounds(
      areaLeft: area.left,
      areaTop: area.top,
      areaWidth: area.width,
      areaHeight: area.height,
      horizPad: _lastHorizPad,
      columns: shellLaunchpadPrefs.columns,
      rows: shellLaunchpadPrefs.rows,
      localIndex: localIndex,
    );
    return Rect.fromLTWH(b.left, b.top, b.width, b.height);
  }

  ({int local, bool inMergeBox})? _hitTestGridSlot(Offset globalPos) {
    final area = _gridAreaGlobalRect();
    if (area == null) return null;
    return launchpadHitTestSlot(
      posX: globalPos.dx,
      posY: globalPos.dy,
      areaLeft: area.left,
      areaTop: area.top,
      areaWidth: area.width,
      areaHeight: area.height,
      horizPad: _lastHorizPad,
      iconSize: _lastIconSize,
      columns: shellLaunchpadPrefs.columns,
      rows: shellLaunchpadPrefs.rows,
    );
  }

  void _openFolder(
    String folderId, {
    int? localIndex,
    bool startEditingName = false,
    bool byKeyboard = false,
    String? highlightAppId,
  }) {
    final rect = localIndex != null ? _cellGlobalRect(localIndex) : null;
    setState(() {
      _menuActions = null;
      _openFolderId = folderId;
      _openFolderOriginRect = rect;
      _openFolderEditName = startEditingName;
      _openFolderByKeyboard = byKeyboard;
      _openFolderHighlightAppId = highlightAppId;
    });
  }

  void _showInLayout(String appId) {
    final loc = shellLaunchpadLayout.locateApp(appId);
    if (loc == null) return;
    _searchCtrl.clear();
    _searchFocus.unfocus();
    _rootFocus.requestFocus();
    _goToPage(loc.pageIndex, math.max(1, _lastPages.length));
    if (loc.folderId != null) {
      Future<void>.delayed(const Duration(milliseconds: 200), () {
        if (!mounted) return;
        _openFolder(
          loc.folderId!,
          localIndex: loc.localIndex,
          highlightAppId: appId,
        );
      });
    } else {
      setState(() {
        _cursor = LaunchpadGridCursor(loc.pageIndex, loc.localIndex);
        _highlightedAppKey = 'app:$appId';
      });
      _highlightTimer?.cancel();
      _highlightTimer = Timer(const Duration(milliseconds: 1800), () {
        if (mounted) setState(() => _highlightedAppKey = null);
      });
    }
  }

  // ── Unified Pointer State Machine ─────────────────────────────────────────

  void _onRootPointerDown(PointerDownEvent e) {
    if (e.buttons != 1 || _openFolderId != null || _menuActions != null || _searchCtrl.text.isNotEmpty) return;
    _suppressNextTap = false;
    _pointerDownPos = e.position;
    _lastDragVelocityX = 0;
    final area = _gridAreaGlobalRect();
    if (area == null || !area.contains(e.position)) {
      _pointerMode = _PointerMode.idle;
      return;
    }
    final hit = _hitTestGridSlot(e.position);
    final pageItems = _currentPage < _lastPages.length ? _lastPages[_currentPage] : const <LaunchpadGridEntry>[];
    if (hit != null && hit.local < pageItems.length) {
      _pointerMode = _PointerMode.tileCandidate;
      _dragSourcePage = _currentPage;
      _dragSourceLocal = hit.local;
      _handoffFromFolderId = null;
      _dragEntry = pageItems[hit.local];
      _longPressTimer?.cancel();
      if (!shellLaunchpadPrefs.lockLayout) {
        _longPressTimer = Timer(const Duration(milliseconds: 460), () {
          if (mounted && _pointerMode == _PointerMode.tileCandidate) {
            KitHaptics.tick();
            _setJiggleMode(true);
            _suppressNextTap = true;
          }
        });
      }
      return;
    }
    _pointerMode = _PointerMode.blankCandidate;
    _pageDragStartScrollX = _scrollOffsetX;
  }

  void _onRootPointerMove(PointerMoveEvent e, Size screen) {
    if (_pointerMode == _PointerMode.idle) return;
    final start = _pointerDownPos;
    if (_pointerMode == _PointerMode.tileCandidate && start != null) {
      if ((e.position - start).distance < 7) return;
      _longPressTimer?.cancel();
      if (shellLaunchpadPrefs.lockLayout) {
        _pointerMode = _PointerMode.idle;
        return;
      }
      _pointerMode = _PointerMode.itemDrag;
      _suppressNextTap = true;
      _updateItemDrag(e.position, screen);
      return;
    }
    if (_pointerMode == _PointerMode.itemDrag) {
      _updateItemDrag(e.position, screen);
      return;
    }
    if (_pointerMode == _PointerMode.blankCandidate && start != null) {
      if ((e.position.dx - start.dx).abs() < 8) return;
      _snapCtrl.stop();
      _pointerMode = _PointerMode.pageDrag;
      _suppressNextTap = true;
    }
    if (_pointerMode == _PointerMode.pageDrag && start != null) {
      _lastDragVelocityX = e.delta.dx;
      _applyRubberBandScroll(_pageDragStartScrollX + (e.position.dx - start.dx), math.max(1, _lastPages.length));
    }
  }

  void _onRootPointerUp({required bool zh}) {
    _longPressTimer?.cancel();
    final mode = _pointerMode;
    final start = _pointerDownPos;
    _pointerMode = _PointerMode.idle;
    _pointerDownPos = null;
    if (mode == _PointerMode.itemDrag) {
      _finishItemDrag(zh: zh);
    } else if (mode == _PointerMode.pageDrag && start != null) {
      final deltaX = _scrollOffsetX - _pageDragStartScrollX;
      final threshold = _pageStride * 0.14;
      final target = (deltaX < -threshold || _lastDragVelocityX < -6)
          ? _currentPage + 1
          : ((deltaX > threshold || _lastDragVelocityX > 6) ? _currentPage - 1 : _currentPage);
      _goToPage(target, math.max(1, _lastPages.length));
    } else if (mode == _PointerMode.blankCandidate) {
      if (_jiggleMode || _batchMode) {
        _setJiggleMode(false);
      } else {
        unawaited(_closeLaunchpad());
      }
    }
  }

  void _updateItemDrag(Offset globalPos, Size screen) {
    if (_dragEntry == null) return;
    const edgeZone = 62.0;
    final nextEdgeDir = globalPos.dx < edgeZone
        ? -1
        : (globalPos.dx > screen.width - edgeZone ? 1 : 0);
    if (nextEdgeDir != _edgeFlipDir) {
      _edgeFlipDir = nextEdgeDir;
      _edgeFlipTimer?.cancel();
      if (nextEdgeDir != 0) {
        _edgeFlipTimer = Timer.periodic(
          const Duration(milliseconds: 650),
          (_) {
            if (!mounted || _pointerMode != _PointerMode.itemDrag) return;
            final maxPages = _lastPages.length + 1;
            final next = (_currentPage + _edgeFlipDir).clamp(0, maxPages - 1);
            if (next != _currentPage) {
              KitHaptics.tick();
              _goToPage(next, maxPages);
            }
          },
        );
      }
    }

    int? nextMergePage;
    int? nextMergeLocal;
    int? nextReorderLocal;
    final hit = _hitTestGridSlot(globalPos);
    if (hit != null) {
      final pageItems = _currentPage < _lastPages.length
          ? _lastPages[_currentPage]
          : const <LaunchpadGridEntry>[];
      if (hit.local < pageItems.length) {
        final target = pageItems[hit.local];
        final isSelf = target.key == _dragEntry!.key ||
            _batchSelectedKeys.contains(target.key);
        if (!isSelf && hit.inMergeBox && !_dragEntry!.isFolder) {
          nextMergePage = _currentPage;
          nextMergeLocal = hit.local;
        } else {
          nextReorderLocal = hit.local;
        }
      } else {
        nextReorderLocal = pageItems.length;
      }
    }

    setState(() {
      _cursor = null;
      _dragPointerGlobal = globalPos;
      _dragMergeTargetPage = nextMergePage;
      _dragMergeTargetLocal = nextMergeLocal;
      _dragHoverReorderLocal = nextMergeLocal == null ? nextReorderLocal : null;
    });
  }

  void _finishItemDrag({required bool zh}) {
    _edgeFlipTimer?.cancel();
    _edgeFlipDir = 0;

    final entry = _dragEntry;
    final releasePos = _dragPointerGlobal;
    final fromPage = _dragSourcePage;
    final fromLocal = _dragSourceLocal;
    final handoffFolder = _handoffFromFolderId;
    final mergePage = _dragMergeTargetPage;
    final mergeLocal = _dragMergeTargetLocal;
    final reorderLocal = _dragHoverReorderLocal;
    final perPage = shellLaunchpadPrefs.perPage;

    final isBatchDrag = _batchMode &&
        entry != null &&
        !entry.isFolder &&
        _batchSelectedKeys.contains(entry.key) &&
        _batchSelectedKeys.length > 1;
    final batchKeys = isBatchDrag
        ? _batchSelectedKeys.toList()
        : const <String>[];
    final batchAppIds = isBatchDrag
        ? <String>[
            for (final k in batchKeys)
              if (k.startsWith('app:')) k.substring(4),
          ]
        : (entry != null && !entry.isFolder ? <String>[entry.appId!] : <String>[]);

    setState(() {
      _dragEntry = null;
      _dragSourcePage = null;
      _dragSourceLocal = null;
      _handoffFromFolderId = null;
      _dragPointerGlobal = null;
      _dragMergeTargetPage = null;
      _dragMergeTargetLocal = null;
      _dragHoverReorderLocal = null;
    });

    if (entry == null || releasePos == null) return;

    final result = commitLaunchpadDragDrop(
      store: shellLaunchpadLayout,
      entry: entry,
      currentPage: _currentPage,
      currentPageLength: _currentPage < _lastPages.length
          ? _lastPages[_currentPage].length
          : 0,
      perPage: perPage,
      zh: zh,
      fromPage: fromPage,
      fromLocal: fromLocal,
      handoffFolderId: handoffFolder,
      mergePage: mergePage,
      mergeLocal: mergeLocal,
      reorderLocal: reorderLocal,
      isBatchDrag: isBatchDrag,
      batchKeys: batchKeys,
      batchAppIds: batchAppIds,
    );
    if (result.dest != null) KitHaptics.tick();
    if (isBatchDrag) _toggleBatchMode(false);
    final dest = result.dest;
    final merging = result.merging;

    final livePages = shellLaunchpadLayout.pages;
    final targetPage = (dest?.page ?? _currentPage).clamp(
      0,
      math.max<int>(0, livePages.length - 1),
    );
    _goToPage(targetPage, math.max(1, livePages.length));

    if (dest != null && shellLaunchpadPrefs.animationsEnabled) {
      final destRect = _cellGlobalRect(dest.local);
      if (destRect != null) {
        setState(() {
          _landing = LaunchpadDragLandingState(
            entry: entry,
            iconId: entry.isFolder
                ? ''
                : (_lastAppById[entry.appId!]?.appId ?? entry.appId!),
            folderIconIds: entry.isFolder
                ? <String>[
                    for (final id in entry.folderAppIds)
                      _lastAppById[id]?.appId ?? id,
                  ]
                : const <String>[],
            fromCenter: releasePos,
            toCenter: Offset(destRect.center.dx, destRect.center.dy - 10),
            iconSize: _lastIconSize,
            merging: merging,
          );
        });
        _landingCtrl.forward(from: 0);
      }
    }
  }

  void _beginFolderHandoffDrag(String folderId, String appId, Offset globalPos) {
    setState(() {
      _openFolderId = null;
      _openFolderOriginRect = null;
      _pointerMode = _PointerMode.itemDrag;
      _suppressNextTap = true;
      _handoffFromFolderId = folderId;
      _dragSourcePage = null;
      _dragSourceLocal = null;
      _dragEntry = LaunchpadGridEntry.app(appId);
      _dragPointerGlobal = globalPos;
    });
  }

  // ── Context Menus ─────────────────────────────────────────────────────────

  void _showMenu(Offset anchor, List<LaunchpadMenuAction> actions) {
    setState(() {
      _menuAnchor = anchor;
      _menuActions = actions;
    });
  }

  void _showAppMenu(String appId, Offset anchor, {String? insideFolderId, bool showInLayoutOption = false, required bool zh}) =>
      _showMenu(anchor, buildLaunchpadAppMenuActions(
        appId: appId, zh: zh, batchMode: _batchMode, insideFolderId: insideFolderId, showInLayoutOption: showInLayoutOption,
        onLaunch: () => _launchApp(appId), onShowInLayout: () => _showInLayout(appId),
        onToggleBatch: () => _toggleBatchMode(!_batchMode, initialKey: 'app:$appId'), onOpenSettings: _openSettings,
      ));

  void _showFolderMenu(LaunchpadGridEntry folder, int localIndex, Offset anchor, {required bool zh}) =>
      _showMenu(anchor, buildLaunchpadFolderMenuActions(
        folderId: folder.folderId!, zh: zh,
        onOpen: () => _openFolder(folder.folderId!, localIndex: localIndex),
        onRename: () => _openFolder(folder.folderId!, localIndex: localIndex, startEditingName: true),
      ));

  void _showBlankMenu(Offset anchor, {required bool zh}) =>
      _showMenu(anchor, buildLaunchpadBlankMenuActions(
        zh: zh, jiggleMode: _jiggleMode, onToggleEdit: () => _toggleBatchMode(!_jiggleMode),
        onSortAZ: () => shellLaunchpadLayout.alphabetizeOrder((id) => _lastAppById[id]?.name ?? id, perPage: shellLaunchpadPrefs.perPage),
        onOpenSettings: _openSettings,
      ));

  KeyEventResult _handleKey(
    KeyEvent event, {
    required List<List<LaunchpadGridEntry>> pages,
    required List<LaunchpadSearchHit> searchHits,
  }) => handleLaunchpadKeyEvent(
    event,
    folderOpen: _openFolderId != null,
    menuOpen: _menuActions != null,
    jiggleOrBatchActive: _jiggleMode || _batchMode,
    searchCtrl: _searchCtrl,
    searchFocus: _searchFocus,
    rootFocus: _rootFocus,
    currentPage: _currentPage,
    cursor: _cursor,
    searchSelectedIndex: _searchSelectedIndex,
    pages: pages,
    searchHits: searchHits,
    onDismissMenu: () => setState(() => _menuActions = null),
    onExitJiggle: () => _setJiggleMode(false),
    onClearCursor: () => setState(() => _cursor = null),
    onCloseLaunchpad: () => unawaited(_closeLaunchpad()),
    onGoToPage: (p) => _goToPage(p, math.max(1, pages.length)),
    onSetCursor: (c) => setState(() => _cursor = c),
    onSetSearchIndex: (i) => setState(() => _searchSelectedIndex = i),
    onLaunchApp: _launchApp,
    onOpenFolderByKey: (fid, local) =>
        _openFolder(fid, localIndex: local, byKeyboard: true),
  );

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final prefs = shellLaunchpadPrefs;
    final sortedApps = List<LaunchableApplication>.of(
      ref.watch(widget.services.applications),
    )..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final appById = <String, LaunchableApplication>{
      for (final a in sortedApps) a.id: a,
    };
    final appMetas = <LaunchpadAppMeta>[
      for (final a in sortedApps)
        LaunchpadAppMeta(id: a.id, name: a.name, appId: a.appId),
    ];

    final pages = shellLaunchpadLayout.reconcilePages(
      appMetas,
      perPage: prefs.perPage,
      zh: zh,
    );
    final basePageCount = math.max(1, pages.length);
    final effectivePageCount = _pointerMode == _PointerMode.itemDrag
        ? basePageCount + 1
        : basePageCount;
    if (_currentPage >= effectivePageCount) {
      _currentPage = effectivePageCount - 1;
    }

    final screen = MediaQuery.sizeOf(context);
    _lastViewportWidth = screen.width;
    if (!_scrollInitialized) {
      _scrollInitialized = true;
      _scrollOffsetX = -_currentPage * _pageStride;
    }

    final horizPad = (screen.width * 0.088).clamp(52.0, 184.0);
    final topPad = (screen.height * 0.044).clamp(24.0, 56.0);
    final iconSize = computeLaunchpadIconSize(
      screenWidth: screen.width,
      screenHeight: screen.height,
      columns: prefs.columns,
      rows: prefs.rows,
      iconScale: prefs.iconScale,
      horizPad: horizPad,
      topPad: topPad,
    );

    _lastPages = pages;
    _lastAppById = appById;
    _lastHorizPad = horizPad;
    _lastIconSize = iconSize;

    final output = KitModPanelScope.of(context).output;
    final wp = resolveLaunchpadBackdropState(
      ref,
      monitorId: output?.monitorId ?? 0,
      outputName: output?.name ?? '',
      screen: screen,
      prefs: prefs,
    );
    final lightText = wp.lightText;

    final query = _searchCtrl.text.trim();
    final searchHits = query.isEmpty
        ? const <LaunchpadSearchHit>[]
        : launchpadSearchApps(
            apps: appMetas,
            query: query,
            hiddenAppIds: shellLaunchpadLayout.hiddenAppIds,
            folderNameByAppId: shellLaunchpadLayout.folderNameByAppId(),
          );

    LaunchpadGridEntry? openFolder;
    int? openFolderPage;
    int? openFolderLocal;
    if (_openFolderId != null) {
      for (var p = 0; p < pages.length; p++) {
        final idx = pages[p].indexWhere((e) => e.folderId == _openFolderId);
        if (idx >= 0) {
          openFolder = pages[p][idx];
          openFolderPage = p;
          openFolderLocal = idx;
          break;
        }
      }
      if (openFolder == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _openFolderId = null);
        });
      }
    }

    return SizedBox(
      width: screen.width,
      height: screen.height,
      child: Focus(
        focusNode: _rootFocus,
        onKeyEvent: (_, e) => _handleKey(
          e,
          pages: pages,
          searchHits: searchHits,
        ),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onRootPointerDown,
          onPointerMove: (e) => _onRootPointerMove(e, screen),
          onPointerUp: (_) => _onRootPointerUp(zh: zh),
          onPointerCancel: (_) => _onRootPointerUp(zh: zh),
          onPointerSignal: (sig) {
            if (sig is PointerScrollEvent) {
              _handlePointerScroll(sig, basePageCount);
            }
          },
          child: AnimatedBuilder(
            animation: _openCtrl,
            builder: (context, child) {
              final t = Curves.easeOutCubic.transform(_openCtrl.value);
              return Opacity(
                opacity: t.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: ui.lerpDouble(1.06, 1.0, t)!,
                  child: child,
                ),
              );
            },
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                LaunchpadBackdropLayer(
                  wallpaper: wp.resource,
                  wallpaperAlignment: wp.alignment,
                  wallpaperDarkness: wp.darkness,
                  backdropBlurEnabled: theme.backdropBlurEnabled,
                  blurSigma: prefs.blurSigma,
                  scrimOpacity: prefs.scrimOpacity,
                  lightText: lightText,
                ),
                LaunchpadMainChrome(
                  gridAreaKey: _gridAreaKey,
                  searchController: _searchCtrl,
                  searchFocus: _searchFocus,
                  prefs: prefs,
                  query: query,
                  searchHits: searchHits,
                  searchSelectedIndex: _searchSelectedIndex,
                  pages: pages,
                  appById: appById,
                  services: widget.services,
                  basePageCount: basePageCount,
                  effectivePageCount: effectivePageCount,
                  currentPage: _currentPage,
                  viewportWidth: screen.width,
                  pageStride: _pageStride,
                  scrollOffsetX: _scrollOffsetX,
                  topPad: topPad,
                  horizPad: horizPad,
                  iconSize: iconSize,
                  lightText: lightText,
                  folderOpen: openFolder != null,
                  zh: zh,
                  jiggleMode: _jiggleMode,
                  batchMode: _batchMode,
                  batchSelectedKeys: _batchSelectedKeys,
                  isDraggingItem: _pointerMode == _PointerMode.itemDrag,
                  dragEntry: _dragEntry,
                  dragHoverReorderLocal: _dragHoverReorderLocal,
                  landingKey: _landing?.entry.key,
                  openFolderId: _openFolderId,
                  mergeTargetPage: _dragMergeTargetPage,
                  mergeTargetLocal: _dragMergeTargetLocal,
                  cursor: _cursor,
                  highlightedAppKey: _highlightedAppKey,
                  jiggleAnimation: _jiggleCtrl,
                  onDoneEditing: () => _setJiggleMode(false),
                  onSelectPage: (p) => _goToPage(p, basePageCount),
                  onLaunchApp: _launchApp,
                  onSecondaryTapHit: (hit, pos) => _showAppMenu(
                    hit.app.id,
                    pos,
                    showInLayoutOption: true,
                    zh: zh,
                  ),
                  onTapEntry: (entry, localIdx) {
                    if (_suppressNextTap) {
                      _suppressNextTap = false;
                      return;
                    }
                    if (_batchMode && !entry.isFolder) {
                      setState(() {
                        if (!_batchSelectedKeys.remove(entry.key)) {
                          _batchSelectedKeys.add(entry.key);
                        }
                      });
                      return;
                    }
                    if (entry.isFolder) {
                      _openFolder(entry.folderId!, localIndex: localIdx);
                    } else {
                      _launchApp(entry.appId!);
                    }
                  },
                  onSecondaryTapEntry: (entry, localIdx, pos) {
                    if (entry.isFolder) {
                      _showFolderMenu(entry, localIdx, pos, zh: zh);
                    } else {
                      _showAppMenu(entry.appId!, pos, zh: zh);
                    }
                  },
                  onSecondaryTapBlank: (pos) => _showBlankMenu(pos, zh: zh),
                ),
                LaunchpadDragOverlays(
                  screen: screen,
                  services: widget.services,
                  appById: appById,
                  iconSize: iconSize,
                  currentPage: _currentPage,
                  edgeFlipDir: _edgeFlipDir,
                  dragEntry: _dragEntry,
                  dragPointerGlobal: _dragPointerGlobal,
                  mergingDrag: _dragMergeTargetLocal != null,
                  batchDragCount:
                      (_batchMode &&
                          _dragEntry != null &&
                          _batchSelectedKeys.contains(_dragEntry!.key))
                      ? _batchSelectedKeys.length
                      : 1,
                  landing: _landing,
                  landingAnimation: _landingCtrl,
                ),
                if (openFolder != null)
                  _buildFolderOverlay(
                    openFolder,
                    sortedApps: sortedApps,
                    iconSize: iconSize,
                    prefs: prefs,
                    zh: zh,
                    openFolderPage: openFolderPage,
                    openFolderLocal: openFolderLocal,
                  ),
                if (_menuActions != null && _menuAnchor != null)
                  LaunchpadContextMenuOverlay(
                    anchor: _menuAnchor!,
                    actions: _menuActions!,
                    onDismiss: () => setState(() => _menuActions = null),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFolderOverlay(
    LaunchpadGridEntry openFolder, {
    required List<LaunchableApplication> sortedApps,
    required double iconSize,
    required LaunchpadPrefsStore prefs,
    required bool zh,
    required int? openFolderPage,
    required int? openFolderLocal,
  }) => LaunchpadFolderOverlay(
    folder: openFolder,
    appTitles: <String, String>{for (final a in sortedApps) a.id: a.name},
    appIconIds: <String, String>{for (final a in sortedApps) a.id: a.appId},
    services: widget.services,
    iconSize: iconSize,
    labelFontSize: prefs.labelFontSize,
    showLabels: prefs.showLabels,
    zh: zh,
    animationsEnabled: prefs.animationsEnabled,
    originRect: _openFolderOriginRect,
    startEditingName: _openFolderEditName,
    openedByKeyboard: _openFolderByKeyboard,
    highlightAppId: _openFolderHighlightAppId,
    onLaunchApp: _launchApp,
    onRename: (name) =>
        shellLaunchpadLayout.renameFolder(openFolder.folderId!, name),
    onReorderApp: (from, to) =>
        shellLaunchpadLayout.reorderInsideFolder(openFolder.folderId!, from, to),
    onBeginHandoffDrag: (appId, pos) =>
        _beginFolderHandoffDrag(openFolder.folderId!, appId, pos),
    onSecondaryTapApp: (appId, pos) => _showAppMenu(
      appId,
      pos,
      insideFolderId: openFolder.folderId,
      zh: zh,
    ),
    onClose: () => setState(() {
      _openFolderId = null;
      _openFolderOriginRect = null;
      _openFolderEditName = false;
      _openFolderByKeyboard = false;
      _openFolderHighlightAppId = null;
      if (openFolderPage != null && openFolderLocal != null) {
        _cursor = LaunchpadGridCursor(openFolderPage, openFolderLocal);
      }
      _rootFocus.requestFocus();
    }),
  );
}
