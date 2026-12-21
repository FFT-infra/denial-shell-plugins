/// Multi-preset Desktop File Icons layer mounted on `ShellSurfaceLayerSpec.desktop`.
///
/// Aligned directly with open-source desktop icon architectures (macOS Finder,
/// KDE Plasma 6 `FolderView`, GNOME `gtk4-ding`) and Denial Shell's native UI
/// primitives:
/// - **Top-layer native menus & Quick Look**: delegates context menus to
///   `showBarMenu` (with real nested submenus & Liquid Glass) and Quick Look to
///   `showKitDialog`, so overlays render above desktop widgets & windows.
/// - **Exact `clientPointerPressed` focus state machine**: desktop keyboard
///   shortcuts work even when small windows are open once the user clicks an
///   exposed desktop icon, and immediately relinquish keyboard capture the
///   moment the user clicks any client window or opens any panel/dialog.
/// - **Memoized grid layout**: avoids recomputing item assembly, sorting, and
///   widget-avoidance cells during 120/144Hz pointer drag & marquee updates.
/// - **Relative multi-item drag formation & unique multi-monitor ownership**.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_design/desktop_snap_engine.dart' show DesktopRect;
import 'package:denial_design/kit_icons.dart' show KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_layer.dart'
    show
        closeKitDialog,
        closeKitPanel,
        hasAnyKitDialogOpen,
        kitOpenPanel;
import 'package:denial_design/kit_stage_manager_prefs.dart'
    show kitStageManagerBuiltinActive, kitStageManagerWallpaperRevealLink;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/drops.dart' show ApplicationDrop;
import 'package:denial_flutter_sdk/input.dart'
    show ShellInputRegion, ShellKeyboardPolicy;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show denialBridgeProvider, shellControllerProvider;
import 'package:denial_flutter_sdk/surfaces.dart' show ShellSurfaceEnvironment;
import 'package:denial_flutter_sdk/system_services.dart'
    show clipboardHistoryServiceProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/desktop_icons_spec.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellCrossSurfaceDropTarget,
        ShellDragEndOutcome,
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDragPoint,
        ShellDropAction,
        ShellDropHover,
        ShellRect,
        shellCrossSurfaceDragBus;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/desktop_file_actions.dart'
    show
        desktopTagById,
        saveDroppedContentToDirectory,
        shellDesktopUndoStack;
import 'package:denial_services/desktop_files_service.dart';
import 'package:denial_services/desktop_open_with.dart'
    show openPathsWithDesktopFile, shellDesktopAppIndex;
import 'package:denial_services/mime_icon_resolver.dart'
    show mimeIconResolverRevision;
import 'package:denial_services/removable_storage_service.dart'
    show shellRemovableStorage;
import 'package:denial_services/shell_data_bus.dart'
    show ShellBusSubscription, shellDataBus;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerDownEvent,
        PointerEvent,
        PointerHoverEvent,
        PointerUpEvent;
import 'package:material_ui/material_ui.dart' show Colors;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../surface/desktop_reveal_controller.dart'
    show
        DesktopRevealMode,
        kitClickWallpaperRevealDesktop,
        toggleDesktopReveal;
import '../surface/desktop_visibility_gate.dart' show DesktopVisibilityScope;
import '../surface/shell_toast_host.dart' show shellToastStore;
import 'desktop_icon_tile.dart';
import 'desktop_icons_menu_builder.dart';
import 'desktop_icons_prefs.dart';
import 'desktop_icons_quicklook.dart';
import 'desktop_info_dialog.dart';

part 'desktop_icons_drag_bridge.dart';
part 'desktop_icons_overlays.dart';
part 'desktop_icons_overlay_widgets.dart';

sealed class _DesktopCanvasEntry {
  const _DesktopCanvasEntry(this.id);
  final String id;
}

class _ItemCanvasEntry extends _DesktopCanvasEntry {
  _ItemCanvasEntry(this.item) : super(item.id);
  final DesktopFileItem item;
}

class _StackCanvasEntry extends _DesktopCanvasEntry {
  _StackCanvasEntry({
    required this.stackKey,
    required this.title,
    required this.items,
    required this.expanded,
  }) : super('stack:$stackKey');

  final String stackKey;
  final String title;
  final List<DesktopFileItem> items;
  final bool expanded;
}

class _LayoutSnapshot {
  const _LayoutSnapshot({
    required this.cacheKey,
    required this.allItems,
    required this.byId,
    required this.entries,
    required this.layout,
  });

  final int cacheKey;
  final List<DesktopFileItem> allItems;
  final Map<String, DesktopFileItem> byId;
  final List<_DesktopCanvasEntry> entries;
  final DesktopIconsLayoutResult layout;
}

/// Interactive desktop file icons canvas mounted on `ShellSurfaceLayerSpec.desktop`.
class DesktopIconsLayer extends ConsumerStatefulWidget {
  const DesktopIconsLayer({
    required this.env,
    required this.services,
    required this.workArea,
    required this.dockClearance,
    required this.occluded,
    required this.editing,
    required this.outputWidgetBounds,
    super.key,
  });

  final ShellSurfaceEnvironment env;
  final ShellServices services;
  final ShellRect workArea;
  final EdgeInsets dockClearance;
  final bool occluded;
  final bool editing;
  final Map<String, DesktopRect> outputWidgetBounds;

  @override
  ConsumerState<DesktopIconsLayer> createState() => _DesktopIconsLayerState();
}

class _DesktopIconsLayerState extends ConsumerState<DesktopIconsLayer> {
  final FocusNode _canvasFocusNode = FocusNode(
    debugLabel: 'desktop_icons_canvas',
  );
  final Set<String> _selectedIds = <String>{};
  final Set<String> _expandedStacks = <String>{};

  int _dataSeq = 0;
  _LayoutSnapshot? _layoutCache;
  bool _desktopHasFocus = false;
  bool _serviceStarted = false;

  String? _lastTapId;
  DateTime? _lastTapAt;
  bool _wasSingleSelectedBeforeTapDown = false;
  Timer? _slowRenameTimer;
  String? _pendingCollapseToId;
  String? _selectionAnchorId;
  String _typeAheadBuffer = '';
  DateTime? _typeAheadAt;

  Timer? _springLoadTimer;
  Timer? _springLoadTickTimer;
  Timer? _springBlinkTimer;
  DateTime? _springLoadStartedAt;
  String? _springLoadTargetId;
  String? _springBlinkHiddenTargetId;
  bool _springSpaceKeyBound = false;
  final Set<String> _springOpenedTargetIds = <String>{};

  String? _busDropHoverTargetId;
  bool _busDropHoverCanvas = false;
  Offset? _busDropLastLocalPos;
  String _busDropTargetKey = '';
  bool _lastZh = false;
  String? _externalDropHoverTargetId;
  Offset? _externalDropLastLocalPos;
  bool _pointerOverDesktop = false;
  final Object _externalDropToken = Object();
  int? _externalAcceptedDragId;
  String? _externalAcceptedMime;
  ValueListenable<Object?>? _externalDragListenable;
  StreamSubscription<Offset>? _externalDragCursorSub;
  String? _dropPulseTargetId;
  Timer? _dropPulseTimer;

  final ValueNotifier<Rect?> _marqueeRectNotifier = ValueNotifier<Rect?>(null);
  final ValueNotifier<DesktopGridRect?> _dragSnapCellNotifier =
      ValueNotifier<DesktopGridRect?>(null);
  final ValueNotifier<bool> _snapPreviewCopyNotifier =
      ValueNotifier<bool>(false);
  final ValueNotifier<_DropSettleData?> _dropSettleNotifier =
      ValueNotifier<_DropSettleData?>(null);

  Offset? _marqueeStart;
  Set<String> _marqueeBaseSelection = const <String>{};

  final ValueNotifier<bool> _dragCollapsedNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _dragCopyModeNotifier = ValueNotifier<bool>(false);
  List<DesktopFileItem> _dragPileCache = const <DesktopFileItem>[];
  List<_DragFormationMember> _dragFormationCache =
      const <_DragFormationMember>[];

  String? _dragLeaderId;
  Set<String> _dragIds = const <String>{};
  Offset? _dragStartLocal;
  Offset _dragGrabOffset = Offset.zero;
  Offset? _dragLastPointerLocal;
  bool _dragActive = false;
  bool _crossSurfaceStarted = false;
  bool _detachedDragActive = false;
  DateTime? _detachedDragStartedAt;
  StreamSubscription<Offset>? _detachedDragCursorSub;
  bool _detachedDragPointerBound = false;
  bool _detachedDragKeyBound = false;
  Timer? _detachedDragWatchdog;
  String? _hoverDropTargetId;
  DesktopGridCoord? _hoverDropCell;
  int _settleSeq = 0;
  Timer? _settleTimer;
  // Set right before a drop is committed so the tile appears at its final
  // position in the same frame instead of gliding there from the old slot.
  bool _instantPositionOnNextBuild = false;
  String? _launchingItemId;
  Timer? _launchPulseTimer;

  String? _renamingId;
  TextEditingController? _renameController;
  FocusNode? _renameFocusNode;

  VoidCallback? _filesUnsub;
  VoidCallback? _mimeUnsub;
  ShellBusSubscription? _storageSub;
  StreamSubscription<Object?>? _clientPressSub;
  int? _lastForegroundWindowId;

  @override
  void initState() {
    super.initState();
    _filesUnsub = shellDesktopFilesService.changes.listen(_onDataChanged);
    _mimeUnsub = mimeIconResolverRevision.listen(_onDataChanged);
    _canvasFocusNode.addListener(_onFocusChanged);
    kitDesktopIconsRevision.addListener(_onPrefsChanged);
    kitDesktopIconsCommand.addListener(_onDesktopCommand);
    kitPreset.addListener(_onPrefsChanged);
    kitOpenPanel.addListener(_onPanelChanged);
    shellCrossSurfaceDragBus.addListener(_onCrossSurfaceBusChanged);
    _registerDesktopBusDropTarget();
    _attachExternalDragCursorWatch();
    _syncStorageSubscription();
    // Pre-warm the desktop app index so "Open With" renders on frame 1 with
    // zero mid-menu insertion jump when the user right-clicks a file.
    unawaited(shellDesktopAppIndex.ensureLoaded());
    // Immediately release desktop keyboard capture whenever the user clicks
    // inside any external Wayland/X11 application window.
    _clientPressSub = ref
        .read(denialBridgeProvider)
        .shellActions
        .where((event) => event.action.name == 'clientPointerPressed')
        .listen((_) => _relinquishDesktopFocus());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final zh = kitIsChinese(context);
    if (!_serviceStarted) {
      _serviceStarted = true;
      unawaited(
        shellDesktopFilesService.acquire(
          preferChinese: zh,
          showHidden: kitDesktopIconsShowHidden.value,
        ),
      );
    } else {
      shellDesktopFilesService.configure(
        preferChinese: zh,
        showHidden: kitDesktopIconsShowHidden.value,
      );
    }
  }

  @override
  void dispose() {
    if (_serviceStarted) {
      _serviceStarted = false;
      unawaited(shellDesktopFilesService.release());
    }
    if (_crossSurfaceStarted) {
      _crossSurfaceStarted = false;
      shellCrossSurfaceDragBus.endDrag(commit: false);
    }
    _filesUnsub?.call();
    _mimeUnsub?.call();
    _storageSub?.cancel();
    _clientPressSub?.cancel();
    _canvasFocusNode.removeListener(_onFocusChanged);
    kitDesktopIconsRevision.removeListener(_onPrefsChanged);
    kitDesktopIconsCommand.removeListener(_onDesktopCommand);
    kitPreset.removeListener(_onPrefsChanged);
    kitOpenPanel.removeListener(_onPanelChanged);
    shellCrossSurfaceDragBus.removeListener(_onCrossSurfaceBusChanged);
    _unregisterDesktopBusDropTarget();
    _detachExternalDragCursorWatch();
    _teardownDetachedDesktopDrag();
    _settleTimer?.cancel();
    _launchPulseTimer?.cancel();
    _slowRenameTimer?.cancel();
    _dropPulseTimer?.cancel();
    _springLoadTimer?.cancel();
    _springLoadTickTimer?.cancel();
    _springBlinkTimer?.cancel();
    if (_springSpaceKeyBound) {
      HardwareKeyboard.instance.removeHandler(_onSpringLoadSpaceKey);
      _springSpaceKeyBound = false;
    }
    _disposeRename();
    _marqueeRectNotifier.dispose();
    _dragSnapCellNotifier.dispose();
    _snapPreviewCopyNotifier.dispose();
    _dropSettleNotifier.dispose();
    _dragCollapsedNotifier.dispose();
    _dragCopyModeNotifier.dispose();
    _canvasFocusNode.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (!mounted) return;
    if (!_canvasFocusNode.hasFocus && _desktopHasFocus && _renamingId == null) {
      _desktopHasFocus = false;
    }
    setState(() {});
  }

  void _onDataChanged() {
    if (!mounted) return;
    _dataSeq++;
    _layoutCache = null;
    if (_selectedIds.isNotEmpty) {
      final live = _liveDesktopItemIds();
      _selectedIds.removeWhere((id) => !live.contains(id));
    }
    setState(() {});
  }

  void _onPrefsChanged() {
    if (!mounted) return;
    _dataSeq++;
    _layoutCache = null;
    _syncStorageSubscription();
    shellDesktopFilesService.configure(preferChinese: kitIsChinese(context), showHidden: kitDesktopIconsShowHidden.value);
    setState(() {});
  }

  void _onPanelChanged() {
    if (kitOpenPanel.value != null) {
      _relinquishDesktopFocus();
    } else if (mounted) {
      // Re-evaluate `hasShellOverlay` immediately once a context menu/panel
      // clears in its microtask so tiles (especially an inline rename box
      // opened from the context menu) reclaim ShellInputRegion & keyboard focus.
      setState(() {});
      final focus = _renameFocusNode;
      if (_renamingId != null && focus != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _renameFocusNode == focus) focus.requestFocus();
        });
      }
    }
  }

  void _relinquishDesktopFocus() {
    if (!mounted) return;
    final had = _desktopHasFocus || _renamingId != null;
    _desktopHasFocus = false;
    if (_renamingId != null) _disposeRename();
    if (_canvasFocusNode.hasFocus) _canvasFocusNode.unfocus();
    if (had) setState(() {});
  }

  void _claimDesktopFocus() {
    _desktopHasFocus = true;
    _canvasFocusNode.requestFocus();
  }

  void _syncStorageSubscription() {
    final needVolumes = effectiveDesktopIconsShowVolumes(kitPreset.value);
    if (needVolumes && _storageSub == null) {
      _storageSub = shellDataBus.subscribe(const <String>['storage'], _onDataChanged);
      shellRemovableStorage.attachToBus();
    } else if (!needVolumes && _storageSub != null) {
      _storageSub?.cancel();
      _storageSub = null;
    }
  }

  bool get _hasShellOverlayOpen =>
      kitOpenPanel.value != null || hasAnyKitDialogOpen();

  DesktopGridRect _effectiveWorkArea() {
    final outRect = widget.env.output.logicalRect;
    final c = widget.dockClearance;
    final left = (widget.workArea.left - outRect.left) + c.left;
    final top = (widget.workArea.top - outRect.top) + c.top;
    final width = math.max(200.0, widget.workArea.width - c.left - c.right);
    final height = math.max(200.0, widget.workArea.height - c.top - c.bottom);
    return DesktopGridRect(left, top, width, height);
  }

  _LayoutSnapshot _resolveLayoutSnapshot({
    required String presetId,
    required bool zh,
    required DesktopGridRect workArea,
    required DesktopIconsPresetPolicy policy,
    required DesktopIconsSizePreset sizePreset,
    required DesktopIconDimensions dimensions,
    required String layoutKey,
    required bool validSize,
  }) {
    final snap = _computeOrReuseLayoutSnapshot(
      cached: _layoutCache,
      dataSeq: _dataSeq,
      presetId: presetId,
      zh: zh,
      outputName: widget.env.output.name,
      isMainOutput: widget.env.isMainOutput,
      workArea: workArea,
      policy: policy,
      sizePreset: sizePreset,
      dimensions: dimensions,
      layoutKey: layoutKey,
      validSize: validSize,
      outputWidgetBounds: widget.outputWidgetBounds,
      expandedStacks: _expandedStacks,
    );
    _layoutCache = snap;
    return snap;
  }

  void _onDesktopCommand() {
    if (!mounted || !widget.env.isMainOutput) return;
    final cmd = kitDesktopIconsCommand.value;
    if (cmd == null) return;
    final presetId = kitPreset.value;
    final zh = kitIsChinese(context);
    final items = _assembleDesktopItems(presetId: presetId, zh: zh, outputName: widget.env.output.name, isMainOutput: widget.env.isMainOutput);
    final outRect = widget.env.output.logicalRect;
    switch (cmd.op) {
      case 'close':
        closeKitPanel();
        closeKitDialog(kDesktopQuickLookDialogKey);
        _relinquishDesktopFocus();
      case 'quicklook':
        final t = _findDesktopItem(items, cmd.arg);
        if (t != null) {
          _openQuickLookFor(t, items, zh);
        }
      case 'rename':
        final t = _findDesktopItem(items, cmd.arg);
        if (t != null && t.canRename) _beginRename(t);
      case 'newfolder':
        unawaited(_createAndRename(() => shellDesktopFilesService.createNewFolder(zh: zh)));
      case 'place':
        _applyPlaceCommandArg(
          arg: cmd.arg,
          items: items,
          layoutKey: DesktopIconsGridEngine.layoutKeyForOutput(
            widget.env.output.name,
            outRect.width,
            outRect.height,
          ),
        );
      case 'menu':
        final localAnchor = Offset(outRect.width * 0.5, outRect.height * 0.35);
        final anchor = outRect.topLeft + localAnchor;
        final t = cmd.arg.isNotEmpty ? _findDesktopItem(items, cmd.arg) : null;
        if (t != null) {
          _openItemMenu(
            t,
            anchor,
            <String, DesktopFileItem>{for (final it in items) it.id: it},
            items,
            effectiveDesktopIconsPolicy(presetId),
            zh,
          );
        } else {
          _openBlankMenu(
            anchor,
            localAnchor,
            presetId,
            DesktopIconsGridEngine.layoutKeyForOutput(widget.env.output.name, outRect.width, outRect.height),
            zh,
          );
        }
    }
  }

  void _beginRename(DesktopFileItem item) {
    if (!item.canRename) return;
    _disposeRename();
    final ctrl = TextEditingController(text: item.name);
    final dot = item.kind == DesktopItemKind.directory
        ? -1
        : item.name.lastIndexOf('.');
    ctrl.selection = TextSelection(
      baseOffset: 0,
      extentOffset: dot > 0 ? dot : item.name.length,
    );
    final focus = FocusNode(debugLabel: 'desktop_icon_rename');
    setState(() {
      _renamingId = item.id;
      _renameController = ctrl;
      _renameFocusNode = focus;
      _desktopHasFocus = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _renameFocusNode == focus) focus.requestFocus();
    });
  }

  Future<void> _commitRename(DesktopFileItem item, String value, bool zh) async {
    if (_renamingId != item.id) return;
    final trimmed = value.trim();
    _disposeRename();
    if (mounted) setState(() {});
    if (trimmed.isEmpty || trimmed == item.name) return;
    final res = await shellDesktopFilesService.renameItem(item, trimmed);
    if (!mounted) return;
    if (res.ok) {
      final newId = 'file:$trimmed';
      migrateDesktopIconPositionId(item.id, newId);
      setState(() {
        _selectedIds
          ..remove(item.id)
          ..add(newId);
      });
    } else {
      shellToastStore.show(
        title: zh ? '重命名失败' : 'Rename Failed',
        body: res.error ?? '',
        icon: 'warning',
        tone: 'error',
      );
    }
  }

  void _cancelRename() {
    if (_renamingId == null) return;
    _disposeRename();
    if (mounted) setState(() {});
  }

  void _disposeRename() {
    _renamingId = null;
    _renameController?.dispose();
    _renameController = null;
    _renameFocusNode?.dispose();
    _renameFocusNode = null;
  }

  void _openItems(Iterable<DesktopFileItem> items) {
    for (final it in items) {
      unawaited(shellDesktopFilesService.openItem(it));
    }
  }

  void _trashSelected(Map<String, DesktopFileItem> byId, bool zh) {
    final paths = _extractRealPaths(_selectedIds, byId);
    if (paths.isEmpty) return;
    setState(() => _selectedIds.clear());
    _trashPathsWithToast(paths, zh: zh);
  }

  Future<void> _createAndRename(
    Future<DesktopFileOpResult> Function() createOp, {
    Offset? atLocalPos,
    String? layoutKey,
    DesktopIconsLayoutResult? layout,
    bool snapToGrid = true,
  }) async {
    final res = await createOp();
    if (!res.ok || res.path == null || !mounted) return;
    await shellDesktopFilesService.refresh();
    if (!mounted) return;
    final base = res.path!.split('/').last;
    final created = shellDesktopFilesService.items
        .where((it) => it.name == base)
        .firstOrNull;
    if (created != null) {
      if (atLocalPos != null &&
          layoutKey != null &&
          layout != null &&
          !effectiveDesktopIconsAutoArrange(kitPreset.value)) {
        _placeCreatedItemAt(
          itemId: created.id,
          atLocalPos: atLocalPos,
          layoutKey: layoutKey,
          layout: layout,
          snapToGrid: snapToGrid,
        );
      }
      setState(() {
        _selectedIds
          ..clear()
          ..add(created.id);
      });
      _beginRename(created);
    }
  }

  void _handleTypeAhead(String ch, Map<String, DesktopFileItem> byId) {
    final now = DateTime.now();
    final fresh = _typeAheadAt == null ||
        now.difference(_typeAheadAt!) > const Duration(milliseconds: 800);
    _typeAheadBuffer =
        fresh ? ch.toLowerCase() : '$_typeAheadBuffer${ch.toLowerCase()}';
    _typeAheadAt = now;
    final match = byId.values
        .where((it) => it.displayName.toLowerCase().startsWith(_typeAheadBuffer))
        .firstOrNull;
    if (match != null) {
      setState(() {
        _selectionAnchorId = match.id;
        _selectedIds
          ..clear()
          ..add(match.id);
      });
    }
  }

  void _mutateState(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  void _onItemTapDown(DesktopFileItem item, List<String> orderedIds) {
    _slowRenameTimer?.cancel();
    final toggleMod =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final shiftMod = HardwareKeyboard.instance.isShiftPressed && !toggleMod;
    _wasSingleSelectedBeforeTapDown =
        !toggleMod &&
        !shiftMod &&
        _desktopHasFocus &&
        _selectedIds.length == 1 &&
        _selectedIds.contains(item.id);
    setState(() {
      _pendingCollapseToId = null;
      if (shiftMod && _selectionAnchorId != null) {
        _selectedIds
          ..clear()
          ..addAll(_selectRangeIds(orderedIds, _selectionAnchorId!, item.id));
      } else if (toggleMod) {
        if (!_selectedIds.remove(item.id)) _selectedIds.add(item.id);
        _selectionAnchorId = item.id;
      } else if (_selectedIds.contains(item.id) && _selectedIds.length > 1) {
        _pendingCollapseToId = item.id;
      } else {
        _selectionAnchorId = item.id;
        _selectedIds
          ..clear()
          ..add(item.id);
      }
    });
    _claimDesktopFocus();
  }

  void _onItemTapUp(DesktopFileItem item, bool hitLabelArea) {
    _slowRenameTimer?.cancel();
    if (_pendingCollapseToId == item.id) {
      setState(() {
        _pendingCollapseToId = null;
        _selectedIds
          ..clear()
          ..add(item.id);
      });
    }
    final now = DateTime.now();
    if (_lastTapId == item.id &&
        _lastTapAt != null &&
        now.difference(_lastTapAt!) <= const Duration(milliseconds: 380)) {
      _lastTapId = null;
      _lastTapAt = null;
      _wasSingleSelectedBeforeTapDown = false;
      _launchPulseTimer?.cancel();
      setState(() => _launchingItemId = item.id);
      _launchPulseTimer = Timer(const Duration(milliseconds: 170), () {
        if (mounted && _launchingItemId == item.id) {
          setState(() => _launchingItemId = null);
        }
      });
      _openItems(<DesktopFileItem>[item]);
    } else {
      final canSlowRename =
          _wasSingleSelectedBeforeTapDown &&
          hitLabelArea &&
          item.canRename &&
          !_dragActive;
      _wasSingleSelectedBeforeTapDown = false;
      _lastTapId = item.id;
      _lastTapAt = now;
      if (canSlowRename) {
        // macOS Finder slow-click-on-label-to-rename: wait just past the
        // double-click window so a real double-click still opens the item.
        _slowRenameTimer = Timer(const Duration(milliseconds: 420), () {
          if (!mounted ||
              _dragActive ||
              _renamingId != null ||
              _selectedIds.length != 1 ||
              !_selectedIds.contains(item.id)) {
            return;
          }
          _beginRename(item);
        });
      }
    }
  }

  void _onBlankTapUp(Offset localPos, bool desktopVisible, String revealMode) {
    if (_hitsVisibleWindow(localPos)) return;
    if (_renamingId != null || _selectedIds.isNotEmpty) {
      _relinquishDesktopFocus();
      setState(() => _selectedIds.clear());
      return;
    }
    if (desktopVisible || revealMode == DesktopRevealMode.singleClick) {
      toggleDesktopReveal(
        ref: ref,
        services: widget.services,
        monitorId: widget.env.output.monitorId,
      );
    }
  }

  void _onMarqueeStart(Offset localPos) {
    if (_hitsVisibleWindow(localPos)) return;
    final additive =
        HardwareKeyboard.instance.isShiftPressed ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    _marqueeStart = localPos;
    _marqueeBaseSelection =
        additive ? Set<String>.of(_selectedIds) : const <String>{};
    _marqueeRectNotifier.value = Rect.fromPoints(localPos, localPos);
    if (!additive && _selectedIds.isNotEmpty) {
      setState(() => _selectedIds.clear());
    }
  }

  void _onMarqueeUpdate(Offset localPos, DesktopIconsLayoutResult layout) {
    final start = _marqueeStart;
    if (start == null) return;
    final r = Rect.fromPoints(start, localPos);
    _marqueeRectNotifier.value = r;
    final hits = DesktopIconsGridEngine.idsIntersectingMarquee(
      layout.rects,
      DesktopGridRect(r.left, r.top, r.width, r.height),
    );
    final next = <String>{..._marqueeBaseSelection, ...hits};
    if (!_setsEqual(next, _selectedIds)) {
      setState(() {
        _selectedIds
          ..clear()
          ..addAll(next);
      });
    }
  }

  void _onMarqueeEnd() {
    if (_marqueeStart == null) return;
    _marqueeStart = null;
    _marqueeBaseSelection = const <String>{};
    _marqueeRectNotifier.value = null;
    if (_selectedIds.isNotEmpty) _claimDesktopFocus();
  }

  @override
  Widget build(BuildContext context) {
    final presetId = kitPreset.value;
    if (!effectiveDesktopIconsEnabled(presetId)) return const SizedBox.shrink();
    if (kitDesktopIconsPrimaryOutputOnly.value && !widget.env.isMainOutput) {
      return const SizedBox.shrink();
    }

    final fgWindowId = ref.watch(
      shellControllerProvider.select((s) => s.foregroundWindow?.objectId),
    );
    if (fgWindowId != null && fgWindowId != _lastForegroundWindowId) {
      _lastForegroundWindowId = fgWindowId;
      if (_desktopHasFocus && _renamingId == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _relinquishDesktopFocus();
        });
      }
    }

    final zh = kitIsChinese(context);
    _lastZh = zh;
    final policy = effectiveDesktopIconsPolicy(presetId);
    final sizePreset = effectiveDesktopIconsSize(presetId);
    final dimensions = effectiveDesktopIconDimensions(presetId);
    final outRect = widget.env.output.logicalRect;
    final validSize = DesktopIconsGridEngine.isValidDisplaySize(
      outRect.width,
      outRect.height,
    );
    final layoutKey = DesktopIconsGridEngine.layoutKeyForOutput(
      widget.env.output.name,
      outRect.width,
      outRect.height,
    );
    final workArea = _effectiveWorkArea();
    final snap = _resolveLayoutSnapshot(
      presetId: presetId,
      zh: zh,
      workArea: workArea,
      policy: policy,
      sizePreset: sizePreset,
      dimensions: dimensions,
      layoutKey: layoutKey,
      validSize: validSize,
    );
    final layout = snap.layout;
    final byId = snap.byId;
    final desktopVisible = ref.watch(widget.services.desktopVisible);
    final revealMode = kitStageManagerBuiltinActive
        ? (kitStageManagerWallpaperRevealLink.value
              ? DesktopRevealMode.singleClick
              : DesktopRevealMode.off)
        : kitClickWallpaperRevealDesktop.value;
    final accent = KitStyle.of(context).accent(ShellTheme.of(context));
    final lowPower = DesktopVisibilityScope.of(context).lowBatteryDowngrade;
    final settlingIds =
        _dropSettleNotifier.value?.settlingIds ?? const <String>{};
    final orderedIds = layout.coords.keys.toList(growable: false);
    final cutSet = shellDesktopFilesService.cutPathSet;
    final animatePosition =
        !lowPower && !widget.occluded && !_dragActive &&
        !_instantPositionOnNextBuild;
    if (_instantPositionOnNextBuild) {
      // Keep instant placement for every build in this frame (the drop both
      // clears drag state and saves positions), then resume gliding.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _instantPositionOnNextBuild = false;
      });
    }

    final stack = RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
        if (!widget.editing)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) =>
                  _onBlankTapUp(d.localPosition, desktopVisible, revealMode),
              onDoubleTap:
                  !desktopVisible && revealMode == DesktopRevealMode.doubleClick
                  ? () => toggleDesktopReveal(
                      ref: ref,
                      services: widget.services,
                      monitorId: widget.env.output.monitorId,
                    )
                  : null,
              onSecondaryTapUp: (d) {
                if (_hitsVisibleWindow(d.localPosition)) return;
                _openBlankMenu(
                  outRect.topLeft + d.localPosition,
                  d.localPosition,
                  presetId,
                  layoutKey,
                  zh,
                  layout: layout,
                );
              },
              onPanStart: (d) => _onMarqueeStart(d.localPosition),
              onPanUpdate: (d) => _onMarqueeUpdate(d.localPosition, layout),
              onPanEnd: (_) => _onMarqueeEnd(),
              child: const SizedBox.expand(),
            ),
          ),
        _DesktopDragSnapOverlay(
          listenable: _dragSnapCellNotifier,
          copyListenable: _snapPreviewCopyNotifier,
          style: policy.visualStyle,
          accent: accent,
        ),
        for (final entry in _orderedEntriesForZOrder(
          snap.entries,
          selectedIds: _selectedIds,
          renamingId: _renamingId,
        ))
          if (layout.rects[entry.id] != null)
            _buildDesktopEntryTile(
              entry: entry,
              rect: layout.rects[entry.id]!,
              outRect: outRect,
              editing: widget.editing,
              occluded: widget.occluded,
              hasShellOverlay: _hasShellOverlayOpen,
              policy: policy,
              sizePreset: sizePreset,
              dimensions: dimensions,
              selectedIds: _selectedIds,
              renamingId: _renamingId,
              renameController: _renameController,
              renameFocusNode: _renameFocusNode,
              desktopHasFocus: _desktopHasFocus,
              dragActive: _dragActive,
              dragIds: _dragIds,
              settlingIds: settlingIds,
              launchingItemId: _launchingItemId,
              animatePosition: animatePosition,
              hoverDropTargetId: () {
                final raw =
                    _hoverDropTargetId ??
                    _busDropHoverTargetId ??
                    _externalDropHoverTargetId ??
                    _dropPulseTargetId;
                return raw != null && raw == _springBlinkHiddenTargetId
                    ? null
                    : raw;
              }(),
              cutSet: cutSet,
              zh: zh,
              onToggleStack: (stackKey) => setState(() {
                _layoutCache = null;
                if (!_expandedStacks.remove(stackKey)) {
                  _expandedStacks.add(stackKey);
                }
              }),
              onStackSecondaryTapUp: (stack, localAnchor) =>
                  showDesktopStackContextMenu(
                    ref: ref,
                    globalAnchor: outRect.topLeft + localAnchor,
                    presetId: presetId,
                    stackTitle: stack.title,
                    items: stack.items,
                    expanded: stack.expanded,
                    zh: zh,
                    onToggleExpand: () => setState(() {
                      _layoutCache = null;
                      if (!_expandedStacks.remove(stack.stackKey)) {
                        _expandedStacks.add(stack.stackKey);
                      }
                    }),
                    onOpenAll: _openItems,
                    onTrashAll: () {
                      final paths = _extractRealPaths(
                        stack.items.map((e) => e.id),
                        byId,
                      );
                      if (paths.isNotEmpty) {
                        _trashPathsWithToast(paths, zh: zh);
                      }
                    },
                  ),
              onRenameSubmitted: (item, val) =>
                  unawaited(_commitRename(item, val, zh)),
              onRenameCancelled: _cancelRename,
              onTapDown: (item) => _onItemTapDown(item, orderedIds),
              onTapUp: (item, hitLabel) => _onItemTapUp(item, hitLabel),
              onSecondaryTapUp: (item, localAnchor) => _openItemMenu(
                item,
                outRect.topLeft + localAnchor,
                byId,
                snap.allItems,
                policy,
                zh,
              ),
              onPanStart: (item, pos, rect) {
                _slowRenameTimer?.cancel();
                _pendingCollapseToId = null;
                _startItemDrag(item.id, pos, rect);
              },
              onPanUpdate: (pos) => _updateItemDrag(
                localPos: pos,
                layout: layout,
                byId: byId,
                workArea: workArea,
              ),
              onPanEnd: () => _endItemDrag(
                layout: layout,
                byId: byId,
                workArea: workArea,
                layoutKey: layoutKey,
                validDisplaySize: validSize,
                zh: zh,
              ),
              onPanCancel: () => _onItemDragCancelled(
                layout: layout,
                byId: byId,
                workArea: workArea,
                layoutKey: layoutKey,
                validDisplaySize: validSize,
                zh: zh,
              ),
            ),
        _DesktopMarqueeOverlay(
          listenable: _marqueeRectNotifier,
          style: policy.visualStyle,
          accent: accent,
        ),
        _DesktopDropSettleOverlay(
          settleListenable: _dropSettleNotifier,
          style: policy.visualStyle,
          sizePreset: sizePreset,
          dimensions: dimensions,
          accent: accent,
        ),
      ],
    ),
    );

    if (widget.editing) {
      return IgnorePointer(child: Opacity(opacity: 0.42, child: stack));
    }

    return Focus(
      focusNode: _canvasFocusNode,
      canRequestFocus: true,
      onKeyEvent: (_, ev) => _dispatchDesktopIconsKeyEvent(
        event: ev,
        isRenaming: _renamingId != null,
        selectedIds: _selectedIds,
        byId: byId,
        layout: layout,
        policy: policy,
        onCancelRename: _cancelRename,
        onSelect: (ids) => setState(() {
          _selectedIds
            ..clear()
            ..addAll(ids);
        }),
        onToggleQuickLook: (item) {
          if (item != null) {
            _openQuickLookFor(item, snap.allItems, zh);
          }
        },
        onBeginRename: _beginRename,
        onOpen: _openItems,
        onTrash: () => _trashSelected(byId, zh),
        onDeleteImmediately: (targets) => showDesktopDeleteImmediatelyDialog(
          ref: ref,
          targets: targets,
          zh: zh,
        ),
        onShowInfo: (targets) {
          if (targets.length == 1) {
            final item = targets.first;
            showDesktopGetInfoDialog(
              ref: ref,
              item: item,
              zh: zh,
              onRename: item.canRename ? () => _beginRename(item) : null,
            );
          } else {
            showDesktopMultiGetInfoDialog(ref: ref, items: targets, zh: zh);
          }
        },
        onNewFolder: () => unawaited(
          _createAndRename(() => shellDesktopFilesService.createNewFolder(zh: zh)),
        ),
        onNewFolderWithSelection: (paths) => unawaited(
          _createAndRename(
            () => shellDesktopFilesService.createNewFolderWithItems(paths, zh: zh),
          ),
        ),
        onUndo: () => _performDesktopUndo(zh),
        onTypeAheadChar: (ch) => _handleTypeAhead(ch, byId),
      ),
      child: _wrapExternalDropTarget(stack: stack, accent: accent),
    );
  }

  Widget _wrapExternalDropTarget({
    required Widget stack,
    required Color accent,
  }) => MouseRegion(
    opaque: false,
    onEnter: (ev) => _onDesktopExternalPointerEnter(ev.localPosition),
    onHover: (ev) => _onDesktopExternalPointerHover(ev.localPosition),
    onExit: (_) => _onDesktopExternalPointerExit(),
    child: stack,
  );
}

Widget _buildDesktopEntryTile({
  required _DesktopCanvasEntry entry,
  required DesktopGridRect rect,
  required Rect outRect,
  required bool editing,
  required bool occluded,
  required bool hasShellOverlay,
  required DesktopIconsPresetPolicy policy,
  required DesktopIconsSizePreset sizePreset,
  required DesktopIconDimensions dimensions,
  required Set<String> selectedIds,
  required String? renamingId,
  required TextEditingController? renameController,
  required FocusNode? renameFocusNode,
  required bool desktopHasFocus,
  required bool dragActive,
  required Set<String> dragIds,
  required Set<String> settlingIds,
  required String? launchingItemId,
  required bool animatePosition,
  required String? hoverDropTargetId,
  required Set<String> cutSet,
  required bool zh,
  required ValueChanged<String> onToggleStack,
  required void Function(_StackCanvasEntry stack, Offset localAnchor)
  onStackSecondaryTapUp,
  required void Function(DesktopFileItem item, String value) onRenameSubmitted,
  required VoidCallback onRenameCancelled,
  required ValueChanged<DesktopFileItem> onTapDown,
  required void Function(DesktopFileItem item, bool hitLabel) onTapUp,
  required void Function(DesktopFileItem item, Offset localAnchor)
  onSecondaryTapUp,
  required void Function(
    DesktopFileItem item,
    Offset pos,
    DesktopGridRect rect,
  )
  onPanStart,
  required ValueChanged<Offset> onPanUpdate,
  required VoidCallback onPanEnd,
  required VoidCallback onPanCancel,
}) {
  // Hosted inside ShellInputBelowWindows on ShellSurfaceLayerSpec.desktop, so
  // Denial 0.7.5 natively routes pointer hits to any app window above this tile
  // without polling or rebuilding on window drags.
  final isActivelyDragged = dragActive && dragIds.contains(entry.id);
  final covered =
      !isActivelyDragged && (editing || occluded || hasShellOverlay);

  if (entry is _StackCanvasEntry) {
    return _DesktopPositionedShellTile(
      key: ValueKey<String>(entry.id),
      entryId: entry.id,
      rect: rect,
      active: !covered,
      captureKeyboard: false,
      animatePosition: animatePosition,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onToggleStack(entry.stackKey),
        onSecondaryTapUp: (d) => onStackSecondaryTapUp(
          entry,
          Offset(rect.left + d.localPosition.dx, rect.top + d.localPosition.dy),
        ),
        child: DesktopStackTile(
          title: entry.title,
          items: entry.items,
          expanded: entry.expanded,
          style: policy.visualStyle,
          sizePreset: sizePreset,
          dimensions: dimensions,
          zh: zh,
        ),
      ),
    );
  }

  final item = (entry as _ItemCanvasEntry).item;
  final isRenaming = renamingId == item.id;
  final isSettling = settlingIds.contains(item.id);
  final captureKeyboard =
      !covered &&
      (isRenaming ||
          (desktopHasFocus &&
              selectedIds.contains(item.id) &&
              !hasShellOverlay));

  return _DesktopPositionedShellTile(
    key: ValueKey<String>(item.id),
    entryId: item.id,
    rect: rect,
    active: !covered,
    captureKeyboard: captureKeyboard,
    animatePosition: animatePosition && !isSettling,
    expandForRename: isRenaming,
    expandForSelected:
        !isRenaming &&
        policy.visualStyle == DesktopIconsVisualStyle.macSplit &&
        selectedIds.contains(item.id),
    child: _DesktopItemGestureWrapper(
      item: item,
      rect: rect,
      isRenaming: isRenaming,
      isDraggedOut: dragActive && dragIds.contains(item.id),
      isSettling: isSettling,
      isCut: cutSet.contains(item.path),
      isLaunching: launchingItemId == item.id,
      selected: selectedIds.contains(item.id),
      hasDesktopFocus: desktopHasFocus,
      isDropTarget: hoverDropTargetId == item.id,
      style: policy.visualStyle,
      sizePreset: sizePreset,
      dimensions: dimensions,
      renameController: isRenaming ? renameController : null,
      renameFocusNode: isRenaming ? renameFocusNode : null,
      onRenameSubmitted: (val) => onRenameSubmitted(item, val),
      onRenameCancelled: onRenameCancelled,
      onTapDown: () => onTapDown(item),
      onTapUp: (hitLabel) => onTapUp(item, hitLabel),
      onSecondaryTapUp: (localAnchor) => onSecondaryTapUp(item, localAnchor),
      onPanStart: (pos) => onPanStart(item, pos, rect),
      onPanUpdate: onPanUpdate,
      onPanEnd: onPanEnd,
      onPanCancel: onPanCancel,
    ),
  );
}

_LayoutSnapshot _computeOrReuseLayoutSnapshot({
  required _LayoutSnapshot? cached,
  required int dataSeq,
  required String presetId,
  required bool zh,
  required String outputName,
  required bool isMainOutput,
  required DesktopGridRect workArea,
  required DesktopIconsPresetPolicy policy,
  required DesktopIconsSizePreset sizePreset,
  required DesktopIconDimensions dimensions,
  required String layoutKey,
  required bool validSize,
  required Map<String, DesktopRect> outputWidgetBounds,
  required Set<String> expandedStacks,
}) {
  final boundsHash = Object.hashAllUnordered(<Object>[
    for (final e in outputWidgetBounds.entries)
      Object.hash(e.key, e.value.left, e.value.top, e.value.width, e.value.height),
  ]);
  final gap = effectiveDesktopGridGap(presetId);
  final stackGroupBy = kitDesktopIconsStackGroupBy.value;
  final key = Object.hash(
    dataSeq,
    kitDesktopIconsRevision.value,
    presetId,
    zh,
    workArea,
    sizePreset,
    dimensions,
    gap.gapX,
    gap.gapY,
    stackGroupBy,
    layoutKey,
    validSize,
    boundsHash,
    Object.hashAllUnordered(expandedStacks),
  );
  if (cached != null && cached.cacheKey == key) return cached;

  final metrics = DesktopIconsGridEngine.computeMetrics(
    workArea: workArea,
    flow: effectiveDesktopIconsFlow(presetId),
    sizePreset: sizePreset,
    dimensions: dimensions,
    gapX: gap.gapX,
    gapY: gap.gapY,
    edgePadding: policy.edgePadding,
  );
  final allItems = _assembleDesktopItems(
    presetId: presetId,
    zh: zh,
    outputName: outputName,
    isMainOutput: isMainOutput,
  );
  final byId = <String, DesktopFileItem>{for (final it in allItems) it.id: it};
  final useStacks = effectiveDesktopIconsUseStacks(presetId);
  final entries = _buildDesktopCanvasEntries(
    allItems: allItems,
    useStacks: useStacks,
    groupBy: stackGroupBy,
    expandedStacks: expandedStacks,
    zh: zh,
  );
  final layout = DesktopIconsGridEngine.layout(
    orderedIds: <String>[for (final e in entries) e.id],
    metrics: metrics,
    savedCoords: validSize
        ? (kitDesktopIconsPositions.value[layoutKey] ??
              const <String, DesktopGridCoord>{})
        : const <String, DesktopGridCoord>{},
    savedFreePositions: validSize
        ? (kitDesktopIconsFreePositions.value[layoutKey] ??
              const <String, DesktopFreePos>{})
        : const <String, DesktopFreePos>{},
    autoArrange: effectiveDesktopIconsAutoArrange(presetId) || useStacks,
    snapToGrid: effectiveDesktopIconsSnapToGrid(presetId),
    avoidRects: <DesktopGridRect>[
      for (final r in outputWidgetBounds.values)
        DesktopGridRect(r.left, r.top, r.width, r.height),
    ],
  );
  return _LayoutSnapshot(
    cacheKey: key,
    allItems: allItems,
    byId: byId,
    entries: entries,
    layout: layout,
  );
}

// ── Top-Level Pure Helpers & Stateless Subwidgets ─────────────────────────────

Iterable<_DesktopCanvasEntry> _orderedEntriesForZOrder(
  List<_DesktopCanvasEntry> entries, {
  required Set<String> selectedIds,
  required String? renamingId,
}) {
  if (renamingId == null && selectedIds.isEmpty) return entries;
  final normal = <_DesktopCanvasEntry>[];
  final selected = <_DesktopCanvasEntry>[];
  _DesktopCanvasEntry? renaming;
  for (final e in entries) {
    if (e.id == renamingId) {
      renaming = e;
    } else if (selectedIds.contains(e.id)) {
      selected.add(e);
    } else {
      normal.add(e);
    }
  }
  return <_DesktopCanvasEntry>[
    ...normal,
    ...selected,
    if (renaming != null) renaming,
  ];
}

List<DesktopFileItem> _buildDragPile(
  String leaderId,
  Set<String> dragIds,
  Map<String, DesktopFileItem> byId,
) {
  final pile = <DesktopFileItem>[];
  final lead = byId[leaderId];
  if (lead != null) pile.add(lead);
  for (final id in dragIds) {
    if (id == leaderId) continue;
    final it = byId[id];
    if (it != null) pile.add(it);
    if (pile.length >= 3) break;
  }
  return pile;
}

List<_DragFormationMember> _buildDragFormation({
  required String leaderId,
  required Set<String> dragIds,
  required Map<String, DesktopFileItem> byId,
  required Map<String, DesktopGridRect> rects,
}) {
  final leaderItem = byId[leaderId];
  final leaderRect = rects[leaderId];
  if (leaderItem == null || leaderRect == null) {
    return const <_DragFormationMember>[];
  }
  final out = <_DragFormationMember>[
    (item: leaderItem, relativeOffset: Offset.zero),
  ];
  for (final id in dragIds) {
    if (id == leaderId) continue;
    final item = byId[id];
    final r = rects[id];
    if (item == null || r == null) continue;
    out.add((
      item: item,
      relativeOffset: Offset(
        r.left - leaderRect.left,
        r.top - leaderRect.top,
      ),
    ));
    if (out.length >= 12) break;
  }
  return out;
}

bool _setsEqual(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

Set<String> _liveDesktopItemIds() => <String>{
  'virtual:home',
  'virtual:trash',
  for (final it in shellDesktopFilesService.items) it.id,
  for (final d in shellRemovableStorage.drives)
    if (d.isMounted) 'virtual:vol:${d.mountPoints.first}',
};

List<String> _extractRealPaths(
  Iterable<String> ids,
  Map<String, DesktopFileItem> byId,
) => <String>[
  for (final id in ids)
    if (byId[id] != null && !byId[id]!.isVirtual) byId[id]!.path,
];

String? _hitTestFolderOrTrashTarget({
  required Offset localPos,
  required Set<String> dragIds,
  required Map<String, DesktopGridRect> rects,
  required Map<String, DesktopFileItem> byId,
}) {
  for (final entry in rects.entries) {
    if (dragIds.contains(entry.key)) continue;
    if (!entry.value.containsPoint(localPos.dx, localPos.dy)) continue;
    final candidate = byId[entry.key];
    if (candidate != null &&
        (candidate.kind == DesktopItemKind.directory ||
            candidate.kind == DesktopItemKind.virtualHome ||
            candidate.kind == DesktopItemKind.virtualTrash ||
            (candidate.kind == DesktopItemKind.desktopEntry &&
                candidate.desktopUrl.isEmpty &&
                candidate.path.startsWith('/')))) {
      return candidate.id;
    }
  }
  return null;
}

void _beginCrossSurfaceFileDrag({
  required DesktopFileItem? leader,
  required Set<String> dragIds,
  required List<DesktopFileItem> pile,
  required List<_DragFormationMember> formation,
  required List<String> realPaths,
  required Offset originGlobalPt,
  required Offset currentGlobalPt,
  required Offset grabOffset,
  required DesktopIconsVisualStyle style,
  required DesktopIconsSizePreset sizePreset,
  required DesktopIconDimensions dimensions,
  required ValueNotifier<bool> collapsed,
  required ValueNotifier<bool> copyMode,
}) {
  final visual = DesktopDragGhostVisual(
    pile: pile,
    formation: formation,
    style: style,
    sizePreset: sizePreset,
    dimensions: dimensions,
    grabOffset: grabOffset,
    collapsed: collapsed,
    copyMode: copyMode,
  );
  shellCrossSurfaceDragBus.beginDrag(
    ShellDragPayload(
      kind: ShellDragPayloadKind.file,
      id: realPaths.isNotEmpty
          ? realPaths.first
          : (leader?.id ?? 'desktop.item'),
      sourceSurfaceId: 'desktop.icons',
      label: leader?.displayName ??
          (realPaths.isNotEmpty ? realPaths.first.split('/').last : ''),
      extra: <String, Object?>{
        'paths': realPaths,
        'count': formation.isNotEmpty ? formation.length : pile.length,
        if (leader != null) 'leaderId': leader.id,
        'dragIds': dragIds.toList(growable: false),
        'grabOffsetX': grabOffset.dx,
        'grabOffsetY': grabOffset.dy,
        if (leader?.thumbnailPath != null)
          'thumbnailPath': leader!.thumbnailPath,
        'desktopVisual': visual,
      },
    ),
    ShellDragPoint(originGlobalPt.dx, originGlobalPt.dy),
  );
  if (currentGlobalPt != originGlobalPt) {
    shellCrossSurfaceDragBus.updatePointer(
      ShellDragPoint(currentGlobalPt.dx, currentGlobalPt.dy),
    );
  }
}

DesktopFileItem? _findDesktopItem(List<DesktopFileItem> items, String query) {
  if (query.isEmpty) return items.firstOrNull;
  final q = query.toLowerCase();
  return items
      .where(
        (it) =>
            it.name.toLowerCase() == q ||
            it.displayName.toLowerCase() == q ||
            it.id.toLowerCase() == q,
      )
      .firstOrNull;
}

/// Preserves relative `(dCol, dRow)` formation when dragging multiple icons,
/// falling back to nearest free cell only when a target cell is occupied or
/// out of bounds.
Map<String, DesktopGridCoord> _computeRelativeDroppedGridCoords({
  required DesktopIconsLayoutResult layout,
  required String leaderId,
  required Set<String> dragIds,
  required DesktopGridCoord dropCell,
}) {
  final updates = Map<String, DesktopGridCoord>.of(layout.coords);
  final occupied = <DesktopGridCoord>{
    for (final e in layout.coords.entries)
      if (!dragIds.contains(e.key)) e.value,
  };
  final origLeader = layout.coords[leaderId];
  updates[leaderId] = dropCell;
  occupied.add(dropCell);
  final leadRect = layout.metrics.rectForCell(dropCell);

  for (final id in dragIds) {
    if (id == leaderId) continue;
    final orig = layout.coords[id];
    DesktopGridCoord? chosen;
    if (orig != null && origLeader != null) {
      final candidate = DesktopGridCoord(
        dropCell.col + (orig.col - origLeader.col),
        dropCell.row + (orig.row - origLeader.row),
      );
      if (layout.metrics.inBounds(candidate) &&
          !occupied.contains(candidate) &&
          !layout.blockedCells.contains(candidate)) {
        chosen = candidate;
      }
    }
    chosen ??= DesktopIconsGridEngine.nearestFreeCellForPoint(
      x: leadRect.centerX,
      y: leadRect.centerY,
      metrics: layout.metrics,
      occupied: occupied,
      blocked: layout.blockedCells,
    );
    if (chosen != null) {
      updates[id] = chosen;
      occupied.add(chosen);
    }
  }
  return updates;
}

Set<String> _selectRangeIds(
  List<String> orderedIds,
  String anchorId,
  String targetId,
) {
  final a = orderedIds.indexOf(anchorId);
  final b = orderedIds.indexOf(targetId);
  if (a < 0 || b < 0) return <String>{targetId};
  return orderedIds.sublist(math.min(a, b), math.max(a, b) + 1).toSet();
}

KeyEventResult _dispatchDesktopIconsKeyEvent({
  required KeyEvent event,
  required bool isRenaming,
  required Set<String> selectedIds,
  required Map<String, DesktopFileItem> byId,
  required DesktopIconsLayoutResult layout,
  required DesktopIconsPresetPolicy policy,
  required VoidCallback onCancelRename,
  required ValueChanged<Iterable<String>> onSelect,
  required ValueChanged<DesktopFileItem?> onToggleQuickLook,
  required ValueChanged<DesktopFileItem> onBeginRename,
  required ValueChanged<Iterable<DesktopFileItem>> onOpen,
  required VoidCallback onTrash,
  required ValueChanged<List<DesktopFileItem>> onDeleteImmediately,
  required ValueChanged<List<DesktopFileItem>> onShowInfo,
  required VoidCallback onNewFolder,
  required ValueChanged<List<String>> onNewFolderWithSelection,
  required VoidCallback onUndo,
  required ValueChanged<String> onTypeAheadChar,
}) {
  if (event is! KeyDownEvent) return KeyEventResult.ignored;
  if (isRenaming) {
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      onCancelRename();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }
  if (kitOpenPanel.value != null || hasAnyKitDialogOpen()) {
    return KeyEventResult.ignored;
  }

  final key = event.logicalKey;
  final metaPressed = HardwareKeyboard.instance.isMetaPressed;
  final ctrlPressed = HardwareKeyboard.instance.isControlPressed;
  final metaOrCtrl = metaPressed || ctrlPressed;
  final shiftPressed = HardwareKeyboard.instance.isShiftPressed;
  final altPressed = HardwareKeyboard.instance.isAltPressed;

  if (key == LogicalKeyboardKey.escape) {
    if (selectedIds.isNotEmpty) {
      onSelect(const <String>[]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }
  if (metaOrCtrl && !shiftPressed && key == LogicalKeyboardKey.keyZ) {
    onUndo();
    return KeyEventResult.handled;
  }
  if (metaPressed &&
      ctrlPressed &&
      key == LogicalKeyboardKey.keyN &&
      selectedIds.isNotEmpty) {
    final paths = _extractRealPaths(selectedIds, byId);
    if (paths.isNotEmpty) {
      onNewFolderWithSelection(paths);
      return KeyEventResult.handled;
    }
  }
  if (metaOrCtrl && shiftPressed && key == LogicalKeyboardKey.keyN) {
    onNewFolder();
    return KeyEventResult.handled;
  }
  if (metaOrCtrl && key == LogicalKeyboardKey.keyA) {
    onSelect(layout.coords.keys);
    return KeyEventResult.handled;
  }
  if (metaOrCtrl && key == LogicalKeyboardKey.keyV) {
    unawaited(shellDesktopFilesService.pasteIntoDirectory());
    return KeyEventResult.handled;
  }
  if (selectedIds.isEmpty) return KeyEventResult.ignored;

  final realPaths = _extractRealPaths(selectedIds, byId);
  if (metaOrCtrl &&
      shiftPressed &&
      key == LogicalKeyboardKey.keyC &&
      realPaths.isNotEmpty) {
    unawaited(shellDesktopFilesService.copyPathsAsText(realPaths));
    return KeyEventResult.handled;
  }
  if (metaOrCtrl && key == LogicalKeyboardKey.keyC && realPaths.isNotEmpty) {
    unawaited(shellDesktopFilesService.copyItemsToClipboard(realPaths, cut: false));
    return KeyEventResult.handled;
  }
  if (metaOrCtrl && key == LogicalKeyboardKey.keyX && realPaths.isNotEmpty) {
    unawaited(shellDesktopFilesService.copyItemsToClipboard(realPaths, cut: true));
    return KeyEventResult.handled;
  }
  if (metaOrCtrl && key == LogicalKeyboardKey.keyD && realPaths.isNotEmpty) {
    unawaited(shellDesktopFilesService.duplicateItems(realPaths));
    return KeyEventResult.handled;
  }

  if (key == LogicalKeyboardKey.arrowUp ||
      key == LogicalKeyboardKey.arrowDown ||
      key == LogicalKeyboardKey.arrowLeft ||
      key == LogicalKeyboardKey.arrowRight) {
    final dx = key == LogicalKeyboardKey.arrowRight
        ? 1
        : (key == LogicalKeyboardKey.arrowLeft ? -1 : 0);
    final dy = key == LogicalKeyboardKey.arrowDown
        ? 1
        : (key == LogicalKeyboardKey.arrowUp ? -1 : 0);
    final next = DesktopIconsGridEngine.nextIdForArrow(
      currentId: selectedIds.first,
      rects: layout.rects,
      dx: dx,
      dy: dy,
    );
    if (next != null) {
      onSelect(<String>[next]);
      return KeyEventResult.handled;
    }
  }

  if (key == LogicalKeyboardKey.space) {
    onToggleQuickLook(byId[selectedIds.first]);
    return KeyEventResult.handled;
  }

  final single = selectedIds.length == 1 ? byId[selectedIds.first] : null;
  final selectedItems = <DesktopFileItem>[
    for (final id in selectedIds)
      if (byId[id] != null) byId[id]!,
  ];
  final realTargets = <DesktopFileItem>[
    for (final it in selectedItems)
      if (!it.isVirtual) it,
  ];

  // Cmd+I (macOS) or Alt+Enter (Windows/Linux) -> Get Info / Properties (single or multi).
  if (realTargets.isNotEmpty &&
      ((metaOrCtrl && key == LogicalKeyboardKey.keyI) ||
          (!policy.macKeybindings &&
              altPressed &&
              (key == LogicalKeyboardKey.enter ||
                  key == LogicalKeyboardKey.numpadEnter)))) {
    onShowInfo(realTargets);
    return KeyEventResult.handled;
  }

  if (policy.macKeybindings) {
    if ((key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter) &&
        single != null &&
        single.canRename) {
      onBeginRename(single);
      return KeyEventResult.handled;
    }
    if (metaOrCtrl && key == LogicalKeyboardKey.keyO) {
      onOpen(selectedItems);
      return KeyEventResult.handled;
    }
    if (metaOrCtrl &&
        (key == LogicalKeyboardKey.backspace ||
            key == LogicalKeyboardKey.delete)) {
      if (altPressed && realTargets.isNotEmpty) {
        onDeleteImmediately(realTargets);
      } else {
        onTrash();
      }
      return KeyEventResult.handled;
    }
  } else {
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      onOpen(selectedItems);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.f2 && single != null && single.canRename) {
      onBeginRename(single);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.delete) {
      if (shiftPressed && realTargets.isNotEmpty) {
        onDeleteImmediately(realTargets);
      } else {
        onTrash();
      }
      return KeyEventResult.handled;
    }
  }

  final ch = event.character;
  if (!metaOrCtrl &&
      !HardwareKeyboard.instance.isAltPressed &&
      ch != null &&
      ch.trim().isNotEmpty &&
      ch.codeUnitAt(0) >= 0x21) {
    onTypeAheadChar(ch);
    return KeyEventResult.handled;
  }
  return KeyEventResult.ignored;
}

List<DesktopFileItem> _assembleDesktopItems({
  required String presetId,
  required bool zh,
  required String outputName,
  required bool isMainOutput,
}) {
  bool ownsItem(String id) {
    if (kitDesktopIconsPrimaryOutputOnly.value) return isMainOutput;
    final owner = resolveDesktopItemOwnerOutput(id);
    return owner == null ? isMainOutput : owner == outputName;
  }

  final items = <DesktopFileItem>[];
  final home = Platform.environment['HOME']?.trim() ?? '';

  if (effectiveDesktopIconsShowHome(presetId) &&
      home.isNotEmpty &&
      ownsItem('virtual:home')) {
    items.add(
      DesktopFileItem(
        id: 'virtual:home',
        path: home,
        name: 'Home',
        displayName: zh ? '主目录' : 'Home',
        kind: DesktopItemKind.virtualHome,
        iconName: 'user-home',
      ),
    );
  }
  if (effectiveDesktopIconsShowTrash(presetId) && ownsItem('virtual:trash')) {
    final isTaskbar =
        effectiveDesktopIconsPolicy(presetId).usesRecycleBinTerminology;
    items.add(
      DesktopFileItem(
        id: 'virtual:trash',
        path: 'trash:///',
        name: 'Trash',
        displayName: isTaskbar
            ? (zh ? '回收站' : 'Recycle Bin')
            : (zh ? '废纸篓' : 'Trash'),
        kind: DesktopItemKind.virtualTrash,
        iconName: shellDesktopFilesService.trashCount > 0
            ? 'user-trash-full'
            : 'user-trash',
        trashCount: shellDesktopFilesService.trashCount,
      ),
    );
  }
  if (effectiveDesktopIconsShowVolumes(presetId)) {
    for (final drive in shellRemovableStorage.drives) {
      if (!drive.isMounted) continue;
      final mp = drive.mountPoints.first;
      final id = 'virtual:vol:$mp';
      if (!ownsItem(id)) continue;
      items.add(
        DesktopFileItem(
          id: id,
          path: mp,
          name: drive.displayName,
          displayName: drive.displayName,
          kind: DesktopItemKind.virtualVolume,
          sizeBytes: drive.sizeBytes,
          iconName: 'drive-removable-media',
          devicePath: drive.devicePath,
        ),
      );
    }
  }

  final real = <DesktopFileItem>[
    for (final it in shellDesktopFilesService.items)
      if (ownsItem(it.id)) it,
  ];
  final sortBy = kitDesktopIconsSortBy.value;
  final asc = kitDesktopIconsSortAsc.value;
  final dirsFirst =
      effectiveDesktopIconsPolicy(presetId).sortsDirectoriesFirst &&
      (sortBy == DesktopIconsSortBy.name || sortBy == DesktopIconsSortBy.kind);
  real.sort((a, b) {
    if (dirsFirst) {
      final aDir = a.kind == DesktopItemKind.directory;
      final bDir = b.kind == DesktopItemKind.directory;
      if (aDir != bDir) return aDir ? -1 : 1;
    }
    int cmp;
    switch (sortBy) {
      case DesktopIconsSortBy.name:
        cmp = a.displayName.toLowerCase().compareTo(
          b.displayName.toLowerCase(),
        );
      case DesktopIconsSortBy.kind:
        cmp = a.kind.index.compareTo(b.kind.index);
        if (cmp == 0) cmp = a.extension.compareTo(b.extension);
        if (cmp == 0) {
          cmp = a.displayName.toLowerCase().compareTo(
            b.displayName.toLowerCase(),
          );
        }
      case DesktopIconsSortBy.modified:
        cmp = a.modifiedMs.compareTo(b.modifiedMs);
      case DesktopIconsSortBy.size:
        cmp = a.sizeBytes.compareTo(b.sizeBytes);
    }
    return asc ? cmp : -cmp;
  });
  items.addAll(real);
  return items;
}

List<_DesktopCanvasEntry> _buildDesktopCanvasEntries({
  required List<DesktopFileItem> allItems,
  required bool useStacks,
  required DesktopStackGroupBy groupBy,
  required Set<String> expandedStacks,
  required bool zh,
}) {
  if (!useStacks) {
    return <_DesktopCanvasEntry>[
      for (final it in allItems) _ItemCanvasEntry(it),
    ];
  }
  final entries = <_DesktopCanvasEntry>[];
  final grouped = <String, List<DesktopFileItem>>{};
  final titles = <String, String>{};
  final order = <String>[];
  final now = DateTime.now();
  final todayStart = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
  final weekStart = todayStart - const Duration(days: 7).inMilliseconds;
  final monthStart = todayStart - const Duration(days: 30).inMilliseconds;

  ({String key, String title})? bucketFor(DesktopFileItem it) {
    if (it.isVirtual || it.kind == DesktopItemKind.directory) return null;
    switch (groupBy) {
      case DesktopStackGroupBy.kind:
        final cat = it.stackCategory;
        if (cat == null) return null;
        return (key: 'kind:${cat.name}', title: cat.label(zh: zh));
      case DesktopStackGroupBy.modified:
        if (it.modifiedMs >= todayStart) {
          return (key: 'date:today', title: zh ? '今天' : 'Today');
        }
        if (it.modifiedMs >= weekStart) {
          return (key: 'date:week', title: zh ? '过去 7 天' : 'Previous 7 Days');
        }
        if (it.modifiedMs >= monthStart) {
          return (key: 'date:month', title: zh ? '过去 30 天' : 'Previous 30 Days');
        }
        return (key: 'date:earlier', title: zh ? '更早' : 'Earlier');
      case DesktopStackGroupBy.tag:
        if (it.tags.isEmpty) {
          return (key: 'tag:none', title: zh ? '无标签' : 'No Tags');
        }
        final first = it.tags.first.trim();
        final label = desktopTagById(first)?.label(zh: zh) ?? first;
        return (key: 'tag:$first', title: label);
    }
  }

  for (final it in allItems) {
    final bucket = bucketFor(it);
    if (bucket == null) {
      entries.add(_ItemCanvasEntry(it));
      continue;
    }
    if (!grouped.containsKey(bucket.key)) {
      order.add(bucket.key);
      titles[bucket.key] = bucket.title;
      grouped[bucket.key] = <DesktopFileItem>[];
    }
    grouped[bucket.key]!.add(it);
  }
  for (final key in order) {
    final list = grouped[key]!;
    if (list.length == 1) {
      entries.add(_ItemCanvasEntry(list.first));
      continue;
    }
    final expanded = expandedStacks.contains(key);
    entries.add(
      _StackCanvasEntry(
        stackKey: key,
        title: titles[key]!,
        items: list,
        expanded: expanded,
      ),
    );
    if (expanded) {
      for (final m in list) {
        entries.add(_ItemCanvasEntry(m));
      }
    }
  }
  return entries;
}
