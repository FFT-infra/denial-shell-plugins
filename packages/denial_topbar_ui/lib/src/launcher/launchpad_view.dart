import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show KitLayer, closeKitPanel;
import 'package:denial_design/kit_settings.dart' show showKitSettings;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show KitModPanelScope;
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions;
import 'package:denial_module_engine/shell_cross_surface_drag.dart';
import 'package:denial_services/recent_items.dart' show openPath;
import 'package:flutter/gestures.dart'
    show
        PointerDeviceKind,
        PointerPanZoomEndEvent,
        PointerPanZoomStartEvent,
        PointerPanZoomUpdateEvent,
        PointerScrollEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_wallpaper_strip.dart';
import 'launchpad_context_menu.dart';
import 'launchpad_folder_overlays.dart';
import 'launchpad_folder_ui.dart';
import 'launchpad_grid_surface.dart';
import 'launchpad_key_handler.dart';
import 'launchpad_model.dart';
import 'launchpad_physics.dart';
import 'launchpad_prefs.dart';
import 'launchpad_render_cache.dart';
import 'launchpad_warm_host.dart';
import 'omni_launcher_models.dart';
import 'omni_spotlight_grids.dart';

part 'launchpad_view_interactions.dart';

enum _PointerMode { idle, tileCandidate, itemDrag, blankCandidate, pageDrag }

/// Classic macOS Launchpad (`omni.launchpad`) with locked-120fps rendering:
/// - Isolated `RepaintBoundary` backdrop and per-page layers + localized
///   `ValueNotifier` scroll/drag transforms (zero per-pixel root rebuilds).
/// - Single-source-of-truth drop preview with `150ms` insert dwell debounce,
///   immediate folder-merge feedback with hysteresis, `450ms` calm parting
///   curve, `180ms` landing glide, `240ms` folder dissolve expansion, and
///   damped spring page snapping.
/// - Fullscreen blurred wallpaper or floating 4:3 glass card presentation,
///   Liquid Glass 3x3 folders, folder right-click quick-launch, Mandarin
///   pinyin + folder search, Jiggle & batch multi-select, and keyboard nav.
class LaunchpadView extends ConsumerStatefulWidget {
  const LaunchpadView({
    required this.services,
    this.presentAnimation,
    this.warmOpenEpoch = 0,
    this.topReserve = 0.0,
    this.bottomReserve = 0.0,
    this.onRequestClose,
    super.key,
  });

  final ShellServices services;
  final Animation<double>? presentAnimation;
  final int warmOpenEpoch;
  final double topReserve;
  final double bottomReserve;
  final VoidCallback? onRequestClose;

  @override
  ConsumerState<LaunchpadView> createState() => _LaunchpadViewState();
}

class _LaunchpadViewState extends ConsumerState<LaunchpadView>
    with TickerProviderStateMixin {
  late final AnimationController _snapCtrl;
  late final AnimationController _landingCtrl;
  late final AnimationController _dissolveCtrl;
  late final AnimationController _mergeCtrl;
  late final AnimationController _jiggleCtrl;
  Animation<double>? _boundLayerAnim;
  CurvedAnimation? _layerFadeAnim;
  Animation<double>? _layerScaleAnim;
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final FocusNode _rootFocus = FocusNode();
  final GlobalKey _rootKey = GlobalKey();
  final GlobalKey _gridAreaKey = GlobalKey();
  final GlobalKey _searchPillKey = GlobalKey();
  final GlobalKey _rightToolsKey = GlobalKey();
  final GlobalKey _pageDotsKey = GlobalKey();
  int _refreshSpinEpoch = 0;
  bool _lastSearchHitsEmpty = false;
  PointerDeviceKind _pointerKind = PointerDeviceKind.mouse;

  // High-frequency 120Hz motion notifiers (bypass root setState completely).
  final ValueNotifier<double> _scrollXNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<Offset?> _dragPointerNotifier = ValueNotifier<Offset?>(
    null,
  );

  bool _crossDragActive = false;
  bool _dockPeeked = false;
  bool _panZoomActive = false;
  double _panZoomStartScrollX = 0;
  double _panZoomAccumX = 0;
  double _panZoomLastDelta = 0;

  int _currentPage = 0;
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
  LaunchpadDropPreview _displayedPreview = const LaunchpadDropPreview.none();
  LaunchpadDropPreview? _pendingPreview;
  Timer? _hoverPreviewTimer;
  String? _holdCreationTargetKey;
  Timer? _creationHoldTimer;
  int _edgeFlipDir = 0;
  Timer? _edgeFlipTimer;
  Timer? _longPressTimer;
  bool _suppressNextTap = false;
  LaunchpadDragLandingState? _landing;
  LaunchpadFolderDissolveState? _dissolve;
  LaunchpadFolderMergeState? _mergeLanding;

  // Trackpad / wheel 1:1 continuous scroll state.
  bool _wheelScrolling = false;
  double _wheelStartScrollX = 0;
  double _wheelAccumX = 0;
  double _wheelLastDelta = 0;
  Timer? _wheelSnapTimer;

  // Context menu state.
  Offset? _menuAnchor;
  List<LaunchpadMenuAction>? _menuActions;

  // Memoized reconciliation cache (avoid O(N log N) work on non-data builds).
  List<LaunchableApplication>? _cachedRawApps;
  int _cachedLayoutRev = -1;
  int _cachedPrefsRev = -1;
  int _categoryRev = 0;
  int _cachedCategoryRev = -1;
  bool? _cachedZh;
  List<LaunchableApplication> _cachedSortedApps =
      const <LaunchableApplication>[];
  Map<String, LaunchableApplication> _cachedAppById =
      const <String, LaunchableApplication>{};
  List<LaunchpadAppMeta> _cachedAppMetas = const <LaunchpadAppMeta>[];
  List<List<LaunchpadGridEntry>> _cachedPages =
      const <List<LaunchpadGridEntry>>[];

  List<List<LaunchpadGridEntry>> _lastPages = const <List<LaunchpadGridEntry>>[];
  Map<String, LaunchableApplication> _lastAppById =
      const <String, LaunchableApplication>{};
  double _lastHorizPad = 120;
  double _lastIconSize = 86;
  bool _lastLightText = true;
  Rect? _lastCardRect;

  @override
  void initState() {
    super.initState();
    shellLaunchpadLayout.ensureLoaded();
    shellLaunchpadPrefs.ensureLoaded();
    unawaited(shellSpotlightAppCategories.ensureLoaded());
    shellLaunchpadLayout.addListener(_onStoreChanged);
    shellLaunchpadPrefs.addListener(_onStoreChanged);
    BarWallpaperStripCache.addListener(_onStoreChanged);
    LaunchpadBlurredWallpaperCache.addListener(_onStoreChanged);
    shellSpotlightAppCategories.addListener(_onCategoryStoreChanged);
    _searchCtrl.addListener(_onSearchChanged);
    _currentPage = shellLaunchpadPrefs.rememberLastPage
        ? shellLaunchpadLayout.lastPage
        : 0;

    _snapCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: kLaunchpadPageSnapDurationMs),
    )..addListener(() {
        final t = const LaunchpadSpringCurve().transform(_snapCtrl.value);
        _scrollXNotifier.value = ui.lerpDouble(_snapFromX, _snapToX, t)!;
      });
    _landingCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: kLaunchpadLandingDurationMs),
    )..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) {
          setState(() => _landing = null);
        }
      });
    _dissolveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: kLaunchpadDissolveDurationMs),
    )..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) {
          setState(() => _dissolve = null);
        }
      });
    _mergeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: kLaunchpadMergeDurationMs),
    )..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) {
          setState(() => _mergeLanding = null);
        }
      });
    _jiggleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 135),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _bindPresentAnimation() {
    final layerAnim =
        widget.presentAnimation ??
        context.dependOnInheritedWidgetOfExactType<KitLayer>()?.animation;
    if (!identical(layerAnim, _boundLayerAnim)) {
      _layerFadeAnim?.dispose();
      _boundLayerAnim = layerAnim;
      if (layerAnim != null) {
        _layerFadeAnim = CurvedAnimation(
          parent: layerAnim,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        _layerScaleAnim = Tween<double>(
          begin: 1.045,
          end: 1.0,
        ).animate(_layerFadeAnim!);
      } else {
        _layerFadeAnim = null;
        _layerScaleAnim = null;
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bindPresentAnimation();
  }

  @override
  void didUpdateWidget(covariant LaunchpadView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.presentAnimation, widget.presentAnimation)) {
      _bindPresentAnimation();
    }
    if (oldWidget.warmOpenEpoch != widget.warmOpenEpoch) {
      _onWarmReopen();
    }
  }

  @override
  void dispose() {
    if (_crossDragActive) {
      _crossDragActive = false;
      shellCrossSurfaceDragBus.cancelDrag();
    }
    if (_dockPeeked) {
      _dockPeeked = false;
      shellLaunchpadRuntime.setDockPeek(false);
    }
    _edgeFlipTimer?.cancel();
    _longPressTimer?.cancel();
    _hoverPreviewTimer?.cancel();
    _creationHoldTimer?.cancel();
    _wheelSnapTimer?.cancel();
    _highlightTimer?.cancel();
    shellLaunchpadLayout.removeListener(_onStoreChanged);
    shellLaunchpadPrefs.removeListener(_onStoreChanged);
    BarWallpaperStripCache.removeListener(_onStoreChanged);
    LaunchpadBlurredWallpaperCache.removeListener(_onStoreChanged);
    shellSpotlightAppCategories.removeListener(_onCategoryStoreChanged);
    _searchCtrl.removeListener(_onSearchChanged);
    _scrollXNotifier.dispose();
    _dragPointerNotifier.dispose();
    _snapCtrl.dispose();
    _landingCtrl.dispose();
    _dissolveCtrl.dispose();
    _mergeCtrl.dispose();
    _jiggleCtrl.dispose();
    _layerFadeAnim?.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _rootFocus.dispose();
    super.dispose();
  }

  void _mutate(VoidCallback fn) => setState(fn);

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  void _onCategoryStoreChanged() {
    _categoryRev++;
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

  void _ensureMemoizedModel(
    List<LaunchableApplication> rawApps, {
    required LaunchpadPrefsStore prefs,
    required bool zh,
  }) {
    final layoutRev = shellLaunchpadLayout.revision;
    final prefsRev = prefs.revision;
    if (identical(rawApps, _cachedRawApps) &&
        layoutRev == _cachedLayoutRev &&
        prefsRev == _cachedPrefsRev &&
        _categoryRev == _cachedCategoryRev &&
        _cachedZh == zh &&
        _cachedPages.isNotEmpty) {
      return;
    }
    if (!identical(rawApps, _cachedRawApps)) {
      _cachedRawApps = rawApps;
      _cachedSortedApps = List<LaunchableApplication>.of(rawApps)
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      _cachedAppById = <String, LaunchableApplication>{
        for (final a in _cachedSortedApps) a.id: a,
      };
      _cachedAppMetas = <LaunchpadAppMeta>[
        for (final a in _cachedSortedApps)
          LaunchpadAppMeta(id: a.id, name: a.name, appId: a.appId),
      ];
      launchpadKnownAppNames
        ..clear()
        ..addEntries(
          _cachedSortedApps.map((a) => MapEntry<String, String>(a.id, a.name)),
        );
    }
    _cachedLayoutRev = layoutRev;
    _cachedPrefsRev = prefsRev;
    _cachedCategoryRev = _categoryRev;
    _cachedZh = zh;
    _cachedPages = shellLaunchpadLayout.reconcilePages(
      _cachedAppMetas,
      perPage: prefs.perPage,
      zh: zh,
      deferPersist: true,
      categoriesForApp: (app) => shellSpotlightAppCategories.rawCategoriesFor(
        id: app.id,
        appId: app.appId,
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) shellLaunchpadLayout.flushPendingPersist();
    });
  }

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
    _hoverPreviewTimer?.cancel();
    _creationHoldTimer?.cancel();
    _wheelSnapTimer?.cancel();
    if (_dockPeeked) {
      _dockPeeked = false;
      shellLaunchpadRuntime.setDockPeek(false);
    }
    if (shellLaunchpadPrefs.rememberLastPage) {
      shellLaunchpadLayout.setLastPage(_currentPage);
    }
    _searchFocus.unfocus();
    _rootFocus.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
    if (!mounted) return;
    if (widget.onRequestClose != null) {
      widget.onRequestClose!();
      return;
    }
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
    showKitSettings(ref: ref, page: 'launcher', focusId: 'launchpad.section');
  }

  void _refreshApps() {
    KitHaptics.tick();
    LaunchpadFolderBitmapCache.clear();
    LaunchpadBlurredWallpaperCache.clear();
    _cachedRawApps = null;
    _cachedLayoutRev = -1;
    _refreshSpinEpoch++;
    shellLaunchpadLayout.reloadFromStore();
    unawaited(shellSpotlightAppCategories.ensureLoaded());
    if (mounted) setState(() {});
  }

  Offset _globalToLocal(Offset globalPos) {
    final root = _rootKey.currentContext?.findRenderObject() as RenderBox?;
    if (root == null || !root.hasSize) return globalPos;
    return root.globalToLocal(globalPos);
  }

  Offset _localToGlobal(Offset localPos) {
    final root = _rootKey.currentContext?.findRenderObject() as RenderBox?;
    if (root == null || !root.hasSize) return localPos;
    return root.localToGlobal(localPos);
  }

  Rect? _gridAreaLocalRect() {
    final box = _gridAreaKey.currentContext?.findRenderObject() as RenderBox?;
    final root = _rootKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final origin = root != null
        ? box.localToGlobal(Offset.zero, ancestor: root)
        : box.localToGlobal(Offset.zero);
    return origin & box.size;
  }

  Rect? _cellLocalRect(int localIndex) {
    final area = _gridAreaLocalRect();
    if (area == null) return null;
    final prefs = shellLaunchpadPrefs;
    final b = launchpadCellBounds(
      areaLeft: area.left,
      areaTop: area.top,
      areaWidth: area.width,
      areaHeight: area.height,
      horizPad: _lastHorizPad,
      columns: prefs.columns,
      rows: prefs.rows,
      localIndex: localIndex,
      columnSpacing: prefs.columnSpacing,
      rowSpacing: prefs.rowSpacing,
    );
    return Rect.fromLTWH(b.left, b.top, b.width, b.height);
  }

  ({int local, bool inMergeBox})? _hitTestGridSlot(Offset localPos) {
    final area = _gridAreaLocalRect();
    if (area == null) return null;
    final prefs = shellLaunchpadPrefs;
    final currentMergeSlot =
        (_displayedPreview.isMerge && _displayedPreview.page == _currentPage)
        ? _displayedPreview.local
        : null;
    return launchpadHitTestSlot(
      posX: localPos.dx,
      posY: localPos.dy,
      areaLeft: area.left,
      areaTop: area.top,
      areaWidth: area.width,
      areaHeight: area.height,
      horizPad: _lastHorizPad,
      iconSize: _lastIconSize,
      columns: prefs.columns,
      rows: prefs.rows,
      columnSpacing: prefs.columnSpacing,
      rowSpacing: prefs.rowSpacing,
      folderDropZoneScale: prefs.folderDropZoneScale,
      currentlyMergingSlot: currentMergeSlot,
    );
  }

  void _openFolder(
    String folderId, {
    int? localIndex,
    bool startEditingName = false,
    bool byKeyboard = false,
    String? highlightAppId,
  }) {
    final rect = localIndex != null ? _cellLocalRect(localIndex) : null;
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

  bool _globalPointHitsKey(GlobalKey key, Offset globalPos, {double pad = 4.0}) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    return rect.inflate(pad).contains(globalPos);
  }

  void _onRootPointerDown(PointerDownEvent e, Size screen) {
    if (e.buttons != 1 || _openFolderId != null || _menuActions != null) return;
    final localPos = e.localPosition;
    final globalPos = e.position;
    _pointerKind = e.kind;
    _suppressNextTap = false;
    _pointerDownPos = localPos;
    _lastDragVelocityX = 0;

    // Exact RenderBox hit checks for interactive header controls & page dots
    // so buttons like `合成文件夹`, `完成`, `刷新`, `...`, and `搜索 ×` never
    // get misclassified as blank-canvas dismissals.
    if (_globalPointHitsKey(_searchPillKey, globalPos) ||
        _globalPointHitsKey(_rightToolsKey, globalPos, pad: 6.0) ||
        _globalPointHitsKey(_pageDotsKey, globalPos, pad: 6.0)) {
      _pointerMode = _PointerMode.idle;
      return;
    }

    // In windowed mode, tapping outside the floating 4:3 card dismisses cleanly.
    final cardRect = _lastCardRect;
    if (cardRect != null && !cardRect.contains(localPos)) {
      _pointerMode = _PointerMode.blankCandidate;
      _pageDragStartScrollX = _scrollXNotifier.value;
      return;
    }

    final area = _gridAreaLocalRect();
    final contentLeft = cardRect?.left ?? 0.0;
    final contentRight = cardRect?.right ?? screen.width;

    if (area != null && (localPos.dy < area.top || localPos.dy > area.bottom)) {
      _pointerMode = _PointerMode.blankCandidate;
      _pageDragStartScrollX = _scrollXNotifier.value;
      return;
    }

    if (_searchCtrl.text.isNotEmpty) {
      if (_lastSearchHitsEmpty ||
          localPos.dx < contentLeft + _lastHorizPad ||
          localPos.dx > contentRight - _lastHorizPad) {
        _pointerMode = _PointerMode.blankCandidate;
        _pageDragStartScrollX = _scrollXNotifier.value;
      } else {
        _pointerMode = _PointerMode.idle;
      }
      return;
    }

    final hit = _hitTestGridSlot(localPos);
    final pageItems = _currentPage < _lastPages.length
        ? _lastPages[_currentPage]
        : const <LaunchpadGridEntry>[];
    if (_tryInterceptMidFlightLanding(localPos, screen, pageItems)) {
      return;
    }
    if (hit != null && hit.local < pageItems.length) {
      _pointerMode = _PointerMode.tileCandidate;
      _dragSourcePage = _currentPage;
      _dragSourceLocal = hit.local;
      _handoffFromFolderId = null;
      _dragEntry = pageItems[hit.local];
      _longPressTimer?.cancel();
      if (!shellLaunchpadPrefs.lockLayout) {
        final holdMs = e.kind == PointerDeviceKind.touch ? 320 : 460;
        _longPressTimer = Timer(Duration(milliseconds: holdMs), () {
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
    _pageDragStartScrollX = _scrollXNotifier.value;
  }

  void _onRootPointerMove(PointerMoveEvent e, Size screen) {
    if (_pointerMode == _PointerMode.idle) return;
    final localPos = e.localPosition;
    final start = _pointerDownPos;
    if (_pointerMode == _PointerMode.tileCandidate && start != null) {
      final isTouch =
          e.kind == PointerDeviceKind.touch ||
          _pointerKind == PointerDeviceKind.touch;
      final slop = isTouch ? 14.0 : 7.0;
      if ((localPos - start).distance < slop) return;
      _longPressTimer?.cancel();
      final delta = localPos - start;
      final isMultiPageTouchSwipe =
          isTouch &&
          !_jiggleMode &&
          !_batchMode &&
          _lastPages.length > 1 &&
          delta.dx.abs() > delta.dy.abs() * 1.25;
      if (shellLaunchpadPrefs.lockLayout || isMultiPageTouchSwipe) {
        if (_lastPages.length > 1 && delta.dx.abs() >= 8) {
          _snapCtrl.stop();
          _pageDragStartScrollX = _scrollXNotifier.value;
          _pointerMode = _PointerMode.pageDrag;
          _suppressNextTap = true;
          _lastDragVelocityX = e.localDelta.dx;
          _applyRubberBandScroll(
            _pageDragStartScrollX + delta.dx,
            math.max(1, _lastPages.length),
          );
        } else {
          _pointerMode = _PointerMode.idle;
        }
        return;
      }
      _pointerMode = _PointerMode.itemDrag;
      _suppressNextTap = true;
      _displayedPreview = const LaunchpadDropPreview.none();
      _pendingPreview = null;
      _hoverPreviewTimer?.cancel();
      setState(() => _cursor = null);
      _updateItemDrag(localPos, screen);
      return;
    }
    if (_pointerMode == _PointerMode.itemDrag) {
      _updateItemDrag(localPos, screen);
      return;
    }
    if (_pointerMode == _PointerMode.blankCandidate && start != null) {
      if (_lastCardRect != null && !_lastCardRect!.contains(start)) return;
      if ((localPos.dx - start.dx).abs() < 8) return;
      _snapCtrl.stop();
      _pointerMode = _PointerMode.pageDrag;
      _suppressNextTap = true;
    }
    if (_pointerMode == _PointerMode.pageDrag && start != null) {
      _lastDragVelocityX = e.localDelta.dx;
      _applyRubberBandScroll(
        _pageDragStartScrollX + (localPos.dx - start.dx),
        math.max(1, _lastPages.length),
      );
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
      final deltaX = _scrollXNotifier.value - _pageDragStartScrollX;
      final threshold = _pageStride * 0.14;
      final target = (deltaX < -threshold || _lastDragVelocityX < -6)
          ? _currentPage + 1
          : ((deltaX > threshold || _lastDragVelocityX > 6)
                ? _currentPage - 1
                : _currentPage);
      _goToPage(target, math.max(1, _lastPages.length));
    } else if (mode == _PointerMode.blankCandidate) {
      if (_jiggleMode || _batchMode) {
        _setJiggleMode(false);
      } else {
        unawaited(_closeLaunchpad());
      }
    }
  }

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
    onRefresh: _refreshApps,
  );

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final prefs = shellLaunchpadPrefs;
    final rawApps = ref.watch(widget.services.applications);
    _ensureMemoizedModel(rawApps, prefs: prefs, zh: zh);

    final sortedApps = _cachedSortedApps;
    final appById = _cachedAppById;
    final appMetas = _cachedAppMetas;
    final pages = _cachedPages;

    final basePageCount = math.max(1, pages.length);
    final effectivePageCount = _pointerMode == _PointerMode.itemDrag
        ? basePageCount + 1
        : basePageCount;
    if (_currentPage >= effectivePageCount) {
      _currentPage = effectivePageCount - 1;
    }

    final screen = MediaQuery.sizeOf(context);
    final windowed = prefs.isWindowed;
    final winSize = windowed
        ? computeLaunchpadWindowSize(
            screenWidth: screen.width,
            screenHeight: screen.height,
          )
        : (width: screen.width, height: screen.height);
    _lastCardRect = windowed
        ? Rect.fromCenter(
            center: Offset(screen.width / 2, screen.height / 2),
            width: winSize.width,
            height: winSize.height,
          )
        : null;

    final viewportWidth = winSize.width;
    final viewportHeight = winSize.height;
    final viewportChanged = (_lastViewportWidth - viewportWidth).abs() > 0.5;
    _lastViewportWidth = viewportWidth;
    if (!_scrollInitialized ||
        (viewportChanged &&
            !_snapCtrl.isAnimating &&
            _pointerMode != _PointerMode.pageDrag &&
            !_wheelScrolling &&
            !_panZoomActive)) {
      _scrollInitialized = true;
      _scrollXNotifier.value = -_currentPage * _pageStride;
    }

    final horizPad = windowed
        ? 28.0
        : (viewportWidth * 0.088).clamp(52.0, 184.0);
    final topPad = windowed
        ? 16.0
        : (viewportHeight * 0.044).clamp(24.0, 56.0);
    final effTopReserve = windowed ? 0.0 : widget.topReserve;
    final effBottomReserve = windowed ? 0.0 : widget.bottomReserve;
    final iconSize = computeLaunchpadIconSize(
      screenWidth: viewportWidth,
      screenHeight: math.max(
        240.0,
        viewportHeight - effTopReserve - effBottomReserve,
      ),
      columns: prefs.columns,
      rows: prefs.rows,
      iconScale: prefs.iconScale,
      horizPad: horizPad,
      topPad: topPad,
      columnSpacing: prefs.columnSpacing,
      rowSpacing: prefs.rowSpacing,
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
      darkAppearance: theme.brightness == Brightness.dark,
    );
    final lightText = wp.lightText;
    final labelShadow = wp.labelShadow;
    _lastLightText = lightText;

    final query = _searchCtrl.text.trim();
    final searchHits = query.isEmpty
        ? const <LaunchpadSearchHit>[]
        : launchpadSearchApps(
            apps: appMetas,
            query: query,
            hiddenAppIds: shellLaunchpadLayout.hiddenAppIds,
            folderNameByAppId: shellLaunchpadLayout.folderNameByAppId(),
            includeHidden: prefs.showHiddenAppsInSearch,
            fuzzyEnabled: prefs.fuzzySearchEnabled,
          );
    _lastSearchHitsEmpty = query.isNotEmpty && searchHits.isEmpty;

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

    final surfaceBody = _buildLaunchpadSurfaceBody(
      prefs: prefs,
      windowed: windowed,
      winSize: winSize,
      query: query,
      searchHits: searchHits,
      pages: pages,
      appById: appById,
      basePageCount: basePageCount,
      effectivePageCount: effectivePageCount,
      viewportWidth: viewportWidth,
      topPad: topPad,
      topReserve: effTopReserve,
      bottomReserve: effBottomReserve,
      horizPad: horizPad,
      iconSize: iconSize,
      lightText: lightText,
      labelShadow: labelShadow,
      folderOpen: openFolder != null,
      zh: zh,
    );

    return SizedBox(
      key: _rootKey,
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
          onPointerDown: (e) => _onRootPointerDown(e, screen),
          onPointerMove: (e) => _onRootPointerMove(e, screen),
          onPointerUp: (_) => _onRootPointerUp(zh: zh),
          onPointerCancel: (_) => _onRootPointerUp(zh: zh),
          onPointerPanZoomStart: (e) => _handlePanZoomStart(e, basePageCount),
          onPointerPanZoomUpdate: (e) => _handlePanZoomUpdate(e, basePageCount),
          onPointerPanZoomEnd: (e) => _handlePanZoomEnd(e, basePageCount),
          onPointerSignal: (sig) {
            if (sig is PointerScrollEvent) {
              _handlePointerScroll(sig, basePageCount);
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (windowed)
                (_layerFadeAnim != null && prefs.animationsEnabled)
                    ? FadeTransition(
                        opacity: _layerFadeAnim!,
                        child: const ColoredBox(color: Color(0x22000000)),
                      )
                    : const ColoredBox(color: Color(0x22000000))
              else
                LaunchpadBackdropLayer(
                  wallpaper: wp.resource,
                  wallpaperAlignment: wp.alignment,
                  wallpaperDarkness: wp.darkness,
                  backdropBlurEnabled: theme.backdropBlurEnabled,
                  blurSigma: prefs.blurSigma,
                  scrimOpacity: prefs.scrimOpacity,
                  lightText: lightText,
                  backgroundStyle: prefs.backgroundStyle,
                  fadeAnimation: prefs.animationsEnabled
                      ? _layerFadeAnim
                      : null,
                ),
              if (windowed)
                (_layerScaleAnim != null && prefs.animationsEnabled)
                    ? ScaleTransition(
                        scale: _layerScaleAnim!,
                        child: surfaceBody,
                      )
                    : surfaceBody
              else
                (_layerFadeAnim != null &&
                        _layerScaleAnim != null &&
                        prefs.animationsEnabled)
                    ? FadeTransition(
                        opacity: _layerFadeAnim!,
                        child: ScaleTransition(
                          scale: _layerScaleAnim!,
                          child: RepaintBoundary(child: surfaceBody),
                        ),
                      )
                    : surfaceBody,
              LaunchpadDragOverlays(
                screen: screen,
                services: widget.services,
                appById: appById,
                iconSize: iconSize,
                currentPage: _currentPage,
                edgeFlipDir: _edgeFlipDir,
                dragEntry: _dragEntry,
                dragPointerListenable: _dragPointerNotifier,
                mergingDrag: _displayedPreview.isMerge,
                batchDragCount:
                    (_batchMode &&
                        _dragEntry != null &&
                        _batchSelectedKeys.contains(_dragEntry!.key))
                    ? _batchSelectedKeys.length
                    : 1,
                folderLiquidGlass: prefs.folderLiquidGlass,
                lightText: lightText,
                hideFloatingDragIcon: _crossDragActive,
                landing: _landing,
                landingAnimation: _landingCtrl,
                dissolve: _dissolve,
                dissolveAnimation: _dissolveCtrl,
                mergeLanding: _mergeLanding,
                mergeAnimation: _mergeCtrl,
              ),
              if (openFolder != null)
                _buildFolderOverlay(
                  openFolder,
                  sortedApps: sortedApps,
                  iconSize: iconSize,
                  prefs: prefs,
                  lightText: lightText,
                  labelShadow: labelShadow,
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
    );
  }
}
