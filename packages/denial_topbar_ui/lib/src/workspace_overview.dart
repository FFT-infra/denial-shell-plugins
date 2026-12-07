import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/platform.dart' show DenialBridge;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:denial_design/kit_entrance.dart';
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_springs.dart';
import 'package:denial_design/kit_style.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_icons.dart';
import 'bar_panel.dart';
import 'bar_preferences.dart';
import 'bar_settings.dart';
import 'package:denial_design/kit_typography.dart';
import 'l10n.dart';
import 'package:denial_design/mac_kit.dart';
import 'workspace_overview_layout.dart';

abstract final class OverviewTuning {
  static const double minimisedRow = 62;
  static const String panelId = 'spaces';
}

/// Coordinates hover state and leave-grace auto-close across both the
/// workspace indicator strip and the opened preview/overview popup.
class WorkspaceHoverSession {
  WorkspaceHoverSession({
    required this.openedByHover,
    required this.hoverClose,
    required this.leaveGrace,
    required this.onDismiss,
    int? initialWorkspace,
  }) : hoveredWorkspace = ValueNotifier<int?>(initialWorkspace);

  final bool openedByHover;
  final bool hoverClose;
  final Duration leaveGrace;
  final VoidCallback onDismiss;
  final ValueNotifier<int?> hoveredWorkspace;

  bool _indicatorHovered = false;
  bool _popupHovered = false;
  bool _pinned = false;
  bool _disposed = false;
  Timer? _leaveTimer;

  bool get pinned => _pinned;

  /// Promotes a hover-opened popup to pinned so leaving no longer auto-closes it.
  void pin() {
    if (_disposed || _pinned) return;
    _pinned = true;
    _leaveTimer?.cancel();
    _leaveTimer = null;
  }

  void setIndicatorHovered(bool value) {
    if (_disposed) return;
    if (_indicatorHovered == value) return;
    _indicatorHovered = value;
    _reconcile();
  }

  void setPopupHovered(bool value) {
    if (_disposed) return;
    if (_popupHovered == value) return;
    _popupHovered = value;
    _reconcile();
  }

  void _reconcile() {
    if (!openedByHover || !hoverClose || _pinned || _disposed) {
      _leaveTimer?.cancel();
      _leaveTimer = null;
      return;
    }
    if (_indicatorHovered || _popupHovered) {
      _leaveTimer?.cancel();
      _leaveTimer = null;
    } else {
      _leaveTimer ??= Timer(leaveGrace, () {
        _leaveTimer = null;
        if (!_disposed &&
            !_pinned &&
            !_indicatorHovered &&
            !_popupHovered) {
          onDismiss();
        }
      });
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _leaveTimer?.cancel();
    _leaveTimer = null;
    hoveredWorkspace.dispose();
  }
}

OverviewBarEdge _overviewEdge(PanelEdge side) => switch (side) {
  PanelEdge.bottom => OverviewBarEdge.bottom,
  PanelEdge.left => OverviewBarEdge.left,
  PanelEdge.right => OverviewBarEdge.right,
  PanelEdge.top || PanelEdge.hidden => OverviewBarEdge.top,
};

OverviewCardSizePreset _cardPreset(BarOverviewCardSize size) => switch (size) {
  BarOverviewCardSize.compact => OverviewCardSizePreset.compact,
  BarOverviewCardSize.standard => OverviewCardSizePreset.standard,
  BarOverviewCardSize.large => OverviewCardSizePreset.large,
};

({double maxWidth, double maxHeight, double aspect}) _resolveOverviewBounds({
  required WidgetRef ref,
  required BuildContext context,
  required GlobalKey anchor,
  required ShellServices services,
  required int monitorId,
  required PanelEdge side,
  required double barHeight,
}) {
  final displayLayout = ref.read(displayLayoutProvider);
  final anchorRect = kitSceneRect(anchor);
  final fallbackSize =
      displayLayout?.logicalSize ?? MediaQuery.sizeOf(context);
  final canvas = Offset.zero & fallbackSize;
  final kitOut = kitOutputAt(displayLayout, anchorRect?.center, canvas);
  DisplayOutput? matched;
  if (displayLayout != null) {
    for (final candidate in displayLayout.outputs) {
      if (candidate.monitorId == monitorId) {
        matched = candidate;
        break;
      }
    }
  }
  final bounds = ref.read(services.monitorBounds(monitorId));
  var outputRect = matched?.logicalRect ?? bounds ?? kitOut.rect;
  if (outputRect.isEmpty) {
    outputRect = Offset.zero & MediaQuery.sizeOf(context);
  }
  final rawScale = displayLayout?.shellScaleOf(monitorId) ?? kitOut.scale;
  final effectiveScale = resolveKitScale(rawScale, kitShellScale.value);
  final safeScale = effectiveScale > 0 ? effectiveScale : 1.0;

  final sceneWidth = outputRect.width / safeScale;
  final sceneHeight = outputRect.height / safeScale;
  final anchorTop = anchorRect == null
      ? null
      : (anchorRect.top - outputRect.top) / safeScale;
  final anchorBottom = anchorRect == null
      ? null
      : (anchorRect.bottom - outputRect.top) / safeScale;

  final available = overviewAvailableBounds(
    sceneWidth: sceneWidth,
    sceneHeight: sceneHeight,
    edge: _overviewEdge(side),
    barExtent: barHeight,
    anchorTop: anchorTop,
    anchorBottom: anchorBottom,
  );
  final aspect = sceneHeight > 0 ? sceneWidth / sceneHeight : 16 / 9;
  return (
    maxWidth: available.maxWidth,
    maxHeight: available.maxHeight,
    aspect: aspect,
  );
}

/// Opens the workspace preview popup according to [mode].
void showWorkspacePreview({
  required WidgetRef ref,
  required BuildContext context,
  required GlobalKey anchor,
  required ShellServices services,
  required int monitorId,
  required PanelEdge side,
  required double barHeight,
  required BarWorkspacePreviewMode mode,
  WorkspaceHoverSession? hoverSession,
}) {
  if (mode == BarWorkspacePreviewMode.overview) {
    showWorkspaceOverview(
      ref: ref,
      context: context,
      anchor: anchor,
      services: services,
      monitorId: monitorId,
      side: side,
      barHeight: barHeight,
      hoverSession: hoverSession,
    );
    return;
  }

  final settings = ref.read(barSettingsProvider).value ?? BarSettings.defaults;
  final frame = _resolveOverviewBounds(
    ref: ref,
    context: context,
    anchor: anchor,
    services: services,
    monitorId: monitorId,
    side: side,
    barHeight: barHeight,
  );

  if (mode == BarWorkspacePreviewMode.tooltip) {
    final width = math.min(frame.maxWidth, 248.0);
    showBarPanel(
      ref: ref,
      panelId: OverviewTuning.panelId,
      anchor: anchor,
      side: side,
      barHeight: barHeight,
      placement: BarPanelAnchor.centred,
      width: width,
      radius: 14,
      builder: (context, close) => _WorkspaceTooltipPreview(
        services: services,
        monitorId: monitorId,
        hoverSession: hoverSession,
        onOpenOverview: () {
          closeKitPanel(OverviewTuning.panelId);
          showWorkspaceOverview(
            ref: ref,
            context: context,
            anchor: anchor,
            services: services,
            monitorId: monitorId,
            side: side,
            barHeight: barHeight,
          );
        },
        onClose: close,
      ),
    );
    return;
  }

  // BarWorkspacePreviewMode.focusedSpace
  final cardBounds = overviewCardBounds(
    preset: _cardPreset(settings.overviewCardSize),
    baseWidth: settings.overviewCardWidth,
  );
  final width = math
      .min(frame.maxWidth, math.max(280.0, cardBounds.maxCard * 1.15))
      .toDouble();
  showBarPanel(
    ref: ref,
    panelId: OverviewTuning.panelId,
    anchor: anchor,
    side: side,
    barHeight: barHeight,
    placement: BarPanelAnchor.centred,
    width: width,
    builder: (context, close) => _FocusedWorkspacePreview(
      services: services,
      monitorId: monitorId,
      maxHeight: frame.maxHeight,
      aspect: frame.aspect,
      hoverSession: hoverSession,
      onExpandOverview: () {
        closeKitPanel(OverviewTuning.panelId);
        showWorkspaceOverview(
          ref: ref,
          context: context,
          anchor: anchor,
          services: services,
          monitorId: monitorId,
          side: side,
          barHeight: barHeight,
        );
      },
      onClose: close,
    ),
  );
}

/// Opens the overview from the indicator at [anchor].
void showWorkspaceOverview({
  required WidgetRef ref,
  required BuildContext context,
  required GlobalKey anchor,
  required ShellServices services,
  required int monitorId,
  required PanelEdge side,
  required double barHeight,
  WorkspaceHoverSession? hoverSession,
}) {
  final status = ref.read(services.workspace(monitorId));
  final settings = ref.read(barSettingsProvider).value ?? BarSettings.defaults;
  final frame = _resolveOverviewBounds(
    ref: ref,
    context: context,
    anchor: anchor,
    services: services,
    monitorId: monitorId,
    side: side,
    barHeight: barHeight,
  );
  final cardBounds = overviewCardBounds(
    preset: _cardPreset(settings.overviewCardSize),
    baseWidth: settings.overviewCardWidth,
  );
  final canAdd = status.count < maximumWorkspaceCount;
  final grid = overviewGrid(
    count: status.count + (canAdd ? 1 : 0),
    aspect: frame.aspect,
    maxWidth: frame.maxWidth,
    maxHeight: frame.maxHeight,
    minCard: cardBounds.minCard,
    maxCard: cardBounds.maxCard,
  );
  showBarPanel(
    ref: ref,
    panelId: OverviewTuning.panelId,
    anchor: anchor,
    side: side,
    barHeight: barHeight,
    placement: BarPanelAnchor.centred,
    width: grid.width,
    builder: (context, close) => WorkspaceOverview(
      services: services,
      monitorId: monitorId,
      maxHeight: frame.maxHeight,
      onClose: close,
      hoverSession: hoverSession,
    ),
  );
}

double _aspect(Rect? bounds, Size scene) {
  final size = bounds?.size ?? scene;
  return size.height > 0 ? size.width / size.height : 16 / 9;
}

OvRect _ov(Rect r) => OvRect(r.left, r.top, r.width, r.height);

class _Drag {
  _Drag(this.window, this.at);

  final DenialWindow window;
  Offset at;
  int? target;
  Offset? point;
}

class _MenuEntry {
  const _MenuEntry({
    required this.label,
    this.icon,
    this.checked = false,
    this.enabled = true,
    this.destructive = false,
    this.onTap,
    this.submenu,
  }) : isSeparator = false;

  const _MenuEntry.separator()
    : label = '',
      icon = null,
      checked = false,
      enabled = false,
      destructive = false,
      onTap = null,
      submenu = null,
      isSeparator = true;

  final String label;
  final IconData? icon;
  final bool checked;
  final bool enabled;
  final bool destructive;
  final VoidCallback? onTap;
  final List<_MenuEntry>? submenu;
  final bool isSeparator;
}

class _ContextMenuData {
  _ContextMenuData({required this.anchor, required this.entries});

  final Offset anchor;
  final List<_MenuEntry> entries;
}

/// Every workspace as a miniature of the screen, its windows where they
/// are. Tap a card to go there, tap a window to bring it up, drag a window
/// onto another card to move it.
class WorkspaceOverview extends ConsumerStatefulWidget {
  const WorkspaceOverview({
    required this.services,
    required this.monitorId,
    required this.maxHeight,
    required this.onClose,
    this.hoverSession,
    super.key,
  });

  final ShellServices services;
  final int monitorId;
  final double maxHeight;
  final VoidCallback onClose;
  final WorkspaceHoverSession? hoverSession;

  @override
  ConsumerState<WorkspaceOverview> createState() => _WorkspaceOverviewState();
}

class _WorkspaceOverviewState extends ConsumerState<WorkspaceOverview> {
  final FocusNode _focus = FocusNode(debugLabel: 'workspace overview');
  final GlobalKey _rootKey = GlobalKey();
  final GlobalKey _gridKey = GlobalKey();
  final Map<int, DenialWindow> _last = <int, DenialWindow>{};
  final Map<int, DenialWindow> _ghosts = <int, DenialWindow>{};
  final Set<int> _closing = <int>{};
  final List<Timer> _timers = <Timer>[];
  final TextEditingController _renameCtrl = TextEditingController();
  late final DenialBridge _bridge;

  OverviewGrid? _grid;
  Rect _bounds = Rect.zero;
  int _count = 0;
  int _selected = -1;
  int? _selectedWindowId;
  bool _keys = false;
  bool _settled = false;
  _Drag? _drag;
  ({DenialWindow window, int workspace})? _previewed;
  _ContextMenuData? _contextMenu;
  int? _renamingSpace;
  ValueChanged<bool Function()?>? _intercept;
  List<DenialWindow> _currentWindows = const <DenialWindow>[];

  @override
  void initState() {
    super.initState();
    _bridge = ref.read(denialBridgeProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      _settled = true;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final layer = context.dependOnInheritedWidgetOfExactType<KitLayer>();
    final hook = layer?.interceptBack;
    if (hook != _intercept) {
      _intercept?.call(null);
      _intercept = hook;
    }
    hook?.call(_handleBack);
  }

  @override
  void dispose() {
    _intercept?.call(null);
    _endPreview();
    for (final timer in _timers) {
      timer.cancel();
    }
    _renameCtrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool _handleBack() {
    if (_renamingSpace != null) {
      _cancelRename();
      return true;
    }
    if (_contextMenu != null) {
      _closeContextMenu();
      return true;
    }
    if (_drag != null) {
      _dragEnd(cancelled: true);
      return true;
    }
    return false;
  }

  void _later(Duration after, VoidCallback run) {
    late final Timer timer;
    timer = Timer(after, () {
      _timers.remove(timer);
      if (mounted) setState(run);
    });
    _timers.add(timer);
  }

  // ── Actions ──────────────────────────────────────────────────────────────

  void _go(int workspace, {bool? close}) {
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    final shouldClose = close ?? settings.overviewCloseOnSwitch;
    if (!shouldClose) widget.hoverSession?.pin();
    widget.services.switchWorkspace(
      monitorId: widget.monitorId,
      workspaceId: workspace,
    );
    if (shouldClose) widget.onClose();
  }

  void _raise(DenialWindow window, {bool close = true}) {
    if (!close) widget.hoverSession?.pin();
    widget.services.switchWorkspace(
      monitorId: widget.monitorId,
      workspaceId: window.workspaceId,
    );
    widget.services.activateWindow(window.objectId);
    if (close) widget.onClose();
  }

  void _closeWindow(DenialWindow window) {
    if (_closing.contains(window.objectId)) return;
    setState(() => _closing.add(window.objectId));
    _bridge.closeWindow(window);
    // A window that asks before closing may stay; show it again then.
    _later(
      const Duration(milliseconds: 1500),
      () => _closing.remove(window.objectId),
    );
  }

  void _addWorkspace() {
    if (_count >= maximumWorkspaceCount) return;
    widget.hoverSession?.pin();
    ref.read(shellSettingsProvider.notifier).setWorkspaceCount(_count + 1.0);
  }

  void _removeWorkspace() {
    if (_count <= minimumWorkspaceCount) return;
    widget.hoverSession?.pin();
    ref.read(shellSettingsProvider.notifier).setWorkspaceCount(_count - 1.0);
  }

  void _removeSpecificWorkspace(int space) {
    if (_count <= minimumWorkspaceCount || space < 1 || space > _count) return;
    widget.hoverSession?.pin();
    final spaceWindows = _currentWindows
        .where((w) => w.workspaceId == space)
        .toList();
    if (spaceWindows.isNotEmpty) return;

    if (space < _count) {
      for (final w in _currentWindows) {
        if (w.workspaceId > space) {
          _bridge.moveWindowToWorkspace(
            w,
            monitorId: widget.monitorId,
            workspaceId: w.workspaceId - 1,
            follow: false,
          );
        }
      }
      final status = ref.read(widget.services.workspace(widget.monitorId));
      if (status.active > space) {
        widget.services.switchWorkspace(
          monitorId: widget.monitorId,
          workspaceId: status.active - 1,
        );
      } else if (status.active == space) {
        widget.services.switchWorkspace(
          monitorId: widget.monitorId,
          workspaceId: math.min(space, _count - 1),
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
    ref.read(shellSettingsProvider.notifier).setWorkspaceCount(_count - 1.0);
  }

  void _closeAllInSpace(int space) {
    for (final w in _currentWindows) {
      if (w.workspaceId == space) _closeWindow(w);
    }
  }

  void _moveAllInSpace(int fromSpace, int toSpace) {
    if (fromSpace == toSpace) return;
    for (final w in _currentWindows) {
      if (w.workspaceId == fromSpace) {
        _bridge.moveWindowToWorkspace(
          w,
          monitorId: widget.monitorId,
          workspaceId: toSpace,
          follow: false,
        );
      }
    }
  }

  void _beginRename(int space) {
    widget.hoverSession?.pin();
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    _renameCtrl.text = settings.workspaceName(space) ?? '';
    setState(() {
      _contextMenu = null;
      _renamingSpace = space;
    });
  }

  void _commitRename() {
    final space = _renamingSpace;
    if (space == null) return;
    final text = _renameCtrl.text.trim();
    ref
        .read(barSettingsProvider.notifier)
        .save((s) => s.withWorkspaceName(space, text.isEmpty ? null : text));
    setState(() => _renamingSpace = null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _cancelRename() {
    setState(() => _renamingSpace = null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _activate(int index) {
    if (index < 0) return;
    if (index >= _count) {
      _addWorkspace();
    } else {
      _go(index + 1);
    }
  }

  // ── Context menus ────────────────────────────────────────────────────────

  void _openContextMenu(Offset globalPos, List<_MenuEntry> entries) {
    widget.hoverSession?.pin();
    final box = _rootKey.currentContext?.findRenderObject();
    final local = box is RenderBox ? box.globalToLocal(globalPos) : Offset.zero;
    setState(() {
      _contextMenu = _ContextMenuData(anchor: local, entries: entries);
    });
  }

  void _closeContextMenu() {
    if (_contextMenu == null) return;
    setState(() => _contextMenu = null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _showWindowContextMenu(DenialWindow window, Offset globalPos) {
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    final outputs =
        ref
            .read(displayLayoutProvider)
            ?.outputs
            .where((o) => !o.inputOnly)
            .toList() ??
        const <DisplayOutput>[];

    final moveWorkspaceEntries = <_MenuEntry>[
      for (var ws = 1; ws <= _count; ws++)
        _MenuEntry(
          label: WorkspaceNames.formatCardTitle(
            ws,
            names: settings.workspaceNames,
            defaultPrefix: context.tr('Desktop'),
            style: settings.workspaceIndicatorStyle,
          ),
          checked: ws == window.workspaceId,
          enabled: ws != window.workspaceId,
          onTap: () => _bridge.moveWindowToWorkspace(
            window,
            monitorId: widget.monitorId,
            workspaceId: ws,
            follow: false,
          ),
        ),
    ];

    final moveOutputEntries = <_MenuEntry>[
      for (final out in outputs)
        _MenuEntry(
          label: out.name,
          checked: out.monitorId == window.monitorId,
          enabled: out.monitorId != window.monitorId,
          onTap: () =>
              _bridge.moveWindowToOutput(window, monitorId: out.monitorId),
        ),
    ];

    _openContextMenu(globalPos, <_MenuEntry>[
      _MenuEntry(
        label: context.tr('Focus'),
        icon: BarIcons.macwindow,
        onTap: () => _raise(window, close: true),
      ),
      _MenuEntry(
        label: context.tr('Focus & keep open'),
        icon: BarIcons.eyeSlash,
        onTap: () => _raise(window, close: false),
      ),
      _MenuEntry(
        label: window.minimized
            ? context.tr('Restore')
            : context.tr('Minimize'),
        icon: BarIcons.minus,
        onTap: () => _bridge.minimizeWindow(window),
      ),
      if (_count > 1)
        _MenuEntry(
          label: context.tr('Move to Workspace'),
          icon: BarIcons.rectangleStack,
          submenu: moveWorkspaceEntries,
        ),
      if (outputs.length > 1)
        _MenuEntry(
          label: context.tr('Move to Output'),
          icon: BarIcons.display,
          submenu: moveOutputEntries,
        ),
      const _MenuEntry.separator(),
      _MenuEntry(
        label: context.tr('Close'),
        icon: BarIcons.xmark,
        destructive: true,
        onTap: () => _closeWindow(window),
      ),
    ]);
  }

  void _showCardContextMenu(int space, Offset globalPos) {
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    final spaceWindows = _currentWindows
        .where((w) => w.workspaceId == space)
        .toList();
    final hasWindows = spaceWindows.isNotEmpty;
    final canRemoveEmpty = !hasWindows && _count > minimumWorkspaceCount;

    final moveAllEntries = <_MenuEntry>[
      for (var ws = 1; ws <= _count; ws++)
        if (ws != space)
          _MenuEntry(
            label: WorkspaceNames.formatCardTitle(
              ws,
              names: settings.workspaceNames,
              defaultPrefix: context.tr('Desktop'),
              style: settings.workspaceIndicatorStyle,
            ),
            onTap: () => _moveAllInSpace(space, ws),
          ),
    ];

    _openContextMenu(globalPos, <_MenuEntry>[
      _MenuEntry(
        label: context.tr('Switch to Desktop'),
        icon: BarIcons.desktopcomputer,
        onTap: () => _go(space),
      ),
      _MenuEntry(
        label: context.tr('Rename…'),
        icon: BarIcons.paintbrushFill,
        onTap: () => _beginRename(space),
      ),
      const _MenuEntry.separator(),
      _MenuEntry(
        label: context.tr('Move all windows to…'),
        icon: BarIcons.rectangleStack,
        enabled: hasWindows && moveAllEntries.isNotEmpty,
        submenu: moveAllEntries,
      ),
      _MenuEntry(
        label: context.tr('Close all windows'),
        icon: BarIcons.xmarkCircleFill,
        enabled: hasWindows,
        destructive: true,
        onTap: () => _closeAllInSpace(space),
      ),
      _MenuEntry(
        label: context.tr('Remove empty space'),
        icon: BarIcons.trash,
        enabled: canRemoveEmpty,
        destructive: true,
        onTap: () => _removeSpecificWorkspace(space),
      ),
    ]);
  }

  // ── Keyboard ─────────────────────────────────────────────────────────────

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

  List<DenialWindow> _windowsInCard(int space) {
    final list = <DenialWindow>[
      for (final w in _currentWindows)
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
    final id = _selectedWindowId;
    if (id == null) return null;
    for (final w in _currentWindows) {
      if (w.objectId == id) return w;
    }
    return null;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final grid = _grid;
    if (grid == null || event is KeyUpEvent) return KeyEventResult.ignored;
    if (_renamingSpace != null) return KeyEventResult.ignored;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (_handleBack()) return KeyEventResult.handled;
      widget.onClose();
      return KeyEventResult.handled;
    }

    if (_contextMenu != null) return KeyEventResult.ignored;
    widget.hoverSession?.pin();

    // Tab / Shift+Tab traverses windows inside cards.
    if (key == LogicalKeyboardKey.tab) {
      final reverse = HardwareKeyboard.instance.isShiftPressed;
      setState(() {
        _keys = true;
        final cardSpace = _selected + 1;
        final cardWins = _selected < _count
            ? _windowsInCard(cardSpace)
            : const <DenialWindow>[];
        if (_selectedWindowId == null) {
          if (cardWins.isNotEmpty) {
            _selectedWindowId = reverse
                ? cardWins.last.objectId
                : cardWins.first.objectId;
          } else if (grid.count > 0) {
            _selected = (_selected + (reverse ? -1 : 1)) % grid.count;
            if (_selected < 0) _selected += grid.count;
            final nextWins = _selected < _count
                ? _windowsInCard(_selected + 1)
                : const <DenialWindow>[];
            _selectedWindowId = nextWins.isEmpty
                ? null
                : (reverse ? nextWins.last.objectId : nextWins.first.objectId);
          }
        } else {
          final idx = cardWins.indexWhere(
            (w) => w.objectId == _selectedWindowId,
          );
          final nextIdx = idx + (reverse ? -1 : 1);
          if (nextIdx >= 0 && nextIdx < cardWins.length) {
            _selectedWindowId = cardWins[nextIdx].objectId;
          } else {
            _selected = (_selected + (reverse ? -1 : 1)) % grid.count;
            if (_selected < 0) _selected += grid.count;
            final nextWins = _selected < _count
                ? _windowsInCard(_selected + 1)
                : const <DenialWindow>[];
            _selectedWindowId = nextWins.isEmpty
                ? null
                : (reverse ? nextWins.last.objectId : nextWins.first.objectId);
          }
        }
      });
      return KeyEventResult.handled;
    }

    final move = _moves[key];
    if (move != null) {
      setState(() {
        _keys = true;
        if (_selectedWindowId != null && _selected < _count) {
          final cardWins = _windowsInCard(_selected + 1);
          final idx = cardWins.indexWhere(
            (w) => w.objectId == _selectedWindowId,
          );
          if (idx >= 0) {
            if (move == OverviewMove.left || move == OverviewMove.up) {
              if (idx > 0) {
                _selectedWindowId = cardWins[idx - 1].objectId;
                return;
              }
              if (move == OverviewMove.up) {
                _selectedWindowId = null;
                return;
              }
            } else if (move == OverviewMove.right || move == OverviewMove.down) {
              if (idx + 1 < cardWins.length) {
                _selectedWindowId = cardWins[idx + 1].objectId;
                return;
              }
            }
          }
        }
        final nextCard = overviewMoveSelection(
          index: _selected,
          count: grid.count,
          columns: grid.columns,
          move: move,
        );
        if (nextCard == _selected &&
            move == OverviewMove.down &&
            _selectedWindowId == null &&
            _selected < _count) {
          final cardWins = _windowsInCard(_selected + 1);
          if (cardWins.isNotEmpty) {
            _selectedWindowId = cardWins.first.objectId;
            return;
          }
        }
        _selected = nextCard;
        _selectedWindowId = null;
      });
      return KeyEventResult.handled;
    }

    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    if (key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.backspace) {
      final win = _focusedWindow();
      if (win != null) {
        final cardWins = _windowsInCard(win.workspaceId);
        final idx = cardWins.indexWhere((w) => w.objectId == win.objectId);
        int? nextId;
        if (cardWins.length > 1) {
          nextId = cardWins[idx + 1 < cardWins.length ? idx + 1 : idx - 1]
              .objectId;
        }
        setState(() => _selectedWindowId = nextId);
        _closeWindow(win);
        return KeyEventResult.handled;
      }
      if (_selected >= 0 && _selected < _count) {
        final space = _selected + 1;
        final hasAny = _currentWindows.any((w) => w.workspaceId == space);
        if (!hasAny && _count > minimumWorkspaceCount) {
          _removeSpecificWorkspace(space);
          return KeyEventResult.handled;
        }
      }
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      final win = _focusedWindow();
      if (win != null) {
        _raise(win);
      } else {
        _activate(_selected);
      }
      return KeyEventResult.handled;
    }

    final pad = _numpad.indexOf(key);
    final digit = pad >= 0 ? pad : int.tryParse(key.keyLabel);
    final target = digit == null ? null : overviewDigitTarget(digit, _count);
    if (target != null) {
      setState(() {
        _keys = true;
        _selected = target - 1;
        _selectedWindowId = null;
      });
      _go(target, close: false);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ── Dragging a window to another workspace ───────────────────────────────

  void _dragStart(DenialWindow window, Offset global) {
    widget.hoverSession?.pin();
    setState(() {
      _contextMenu = null;
      _drag = _Drag(window, global)..target = null;
    });
    _dragMove(global);
  }

  void _dragMove(Offset global) {
    final drag = _drag;
    final grid = _grid;
    final box = _gridKey.currentContext?.findRenderObject();
    if (drag == null || grid == null || box is! RenderBox) return;
    final local = box.globalToLocal(global);
    final hit = grid.cardAt(local.dx, local.dy);
    final canAdd = _count < maximumWorkspaceCount;
    final maxTarget = canAdd ? _count : _count - 1;
    final target = hit != null && hit <= maxTarget ? hit : null;
    Offset? point;
    int? space;
    if (target != null &&
        (target == _count ||
            drag.window.minimized ||
            target + 1 != drag.window.workspaceId)) {
      space = target + 1;
      final card = grid.cardRect(target);
      final p = cardPointToScreen(
        x: local.dx - card.left,
        y: local.dy - card.top,
        screen: _ov(_bounds),
        cardWidth: card.width,
        cardHeight: card.height,
      );
      point = Offset(p.x, p.y);
    }
    final moved = point != drag.point || target != drag.target;
    setState(() {
      drag
        ..at = global
        ..target = target
        ..point = point;
    });
    if (!moved) return;
    if (point == null || space == null || target == _count) {
      _endPreview();
    } else {
      final previous = _previewed;
      if (previous != null && previous.workspace != space) _endPreview();
      _previewed = (window: drag.window, workspace: space);
      _bridge.previewWindowDropOnWorkspace(
        drag.window,
        monitorId: widget.monitorId,
        workspaceId: space,
        point: point,
      );
    }
  }

  void _endPreview() {
    final previewed = _previewed;
    if (previewed == null) return;
    _previewed = null;
    _bridge.previewWindowDropOnWorkspace(
      previewed.window,
      monitorId: widget.monitorId,
      workspaceId: previewed.workspace,
    );
  }

  void _dragEnd({bool cancelled = false}) {
    final drag = _drag;
    if (drag == null) return;
    _endPreview();
    setState(() => _drag = null);
    final target = drag.target;
    final point = drag.point;
    if (cancelled || target == null || point == null) return;

    if (target == _count && _count < maximumWorkspaceCount) {
      final nextSpace = _count + 1;
      ref
          .read(shellSettingsProvider.notifier)
          .setWorkspaceCount(nextSpace.toDouble());
      if (drag.window.minimized) {
        _bridge.minimizeWindow(drag.window);
      }
      _bridge.moveWindowToWorkspace(
        drag.window,
        monitorId: widget.monitorId,
        workspaceId: nextSpace,
        follow: false,
      );
      return;
    }

    if (drag.window.minimized) {
      _bridge.minimizeWindow(drag.window);
    }
    _bridge.dropWindowOnWorkspace(
      drag.window,
      monitorId: widget.monitorId,
      workspaceId: target + 1,
      point: point,
    );
  }

  // ── Windows that went away keep their place while they fade ──────────────

  void _track(List<DenialWindow> windows, Duration exit) {
    final now = <int, DenialWindow>{for (final w in windows) w.objectId: w};
    for (final entry in _last.entries) {
      if (now.containsKey(entry.key) || exit == Duration.zero) continue;
      final id = entry.key;
      _ghosts[id] = entry.value;
      _later(exit, () {
        _ghosts.remove(id);
        _closing.remove(id);
      });
    }
    for (final id in now.keys) {
      _ghosts.remove(id);
    }
    _last
      ..clear()
      ..addAll(now);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final services = widget.services;
    final status = ref.watch(services.workspace(widget.monitorId));
    final scene = MediaQuery.sizeOf(context);
    final bounds =
        ref.watch(services.monitorBounds(widget.monitorId)) ??
        (Offset.zero & scene);
    final windows = ref
        .watch(shellControllerProvider)
        .openAppWindows
        .where((w) => w.monitorId == widget.monitorId)
        .toList();
    _currentWindows = windows;
    _track(windows, KitMotion.duration(context, KitMotion.enterLarge));
    _bounds = bounds;
    _count = status.count;
    if (_selected < 0) _selected = status.active - 1;
    final barSettings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;

    final minimised = barSettings.overviewShowMinimised
        ? windows.where((w) => w.minimized).toList()
        : const <DenialWindow>[];
    final canAdd = status.count < maximumWorkspaceCount;
    final radius = style.radius(theme, 12);
    final inner = math.max(0.0, radius - 2);
    final frame = math.max(2.0, style.borderWidth);
    final drag = _drag;
    final wallpaper = barSettings.overviewShowWallpaper
        ? _resolveOutputWallpaper(ref, widget.monitorId)
        : null;

    return MouseRegion(
      onEnter: (_) => widget.hoverSession?.setPopupHovered(true),
      onExit: (_) => widget.hoverSession?.setPopupHovered(false),
      child: Listener(
        onPointerDown: (_) => widget.hoverSession?.pin(),
        child: Focus(
          focusNode: _focus,
          onKeyEvent: _onKey,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final cardBounds = overviewCardBounds(
                preset: _cardPreset(barSettings.overviewCardSize),
                baseWidth: barSettings.overviewCardWidth,
              );
              final effectiveMaxHeight = constraints.maxHeight.isFinite
                  ? math.min(widget.maxHeight, constraints.maxHeight)
                  : widget.maxHeight;
              final grid = overviewGrid(
                count: status.count + (canAdd ? 1 : 0),
                aspect: _aspect(bounds, scene),
                maxWidth: constraints.maxWidth,
                maxHeight: effectiveMaxHeight,
                footer: minimised.isEmpty ? 0 : OverviewTuning.minimisedRow,
                minCard: cardBounds.minCard,
                maxCard: cardBounds.maxCard,
              );
              _grid = grid;
              _selected = _selected.clamp(0, grid.count - 1).toInt();

              Widget thumb(
                DenialWindow window,
                OvRect rect, {
                required bool live,
                required bool current,
                bool ghost = false,
                bool movable = true,
              }) {
                final leaving = ghost || _closing.contains(window.objectId);
                return AnimatedPositioned(
                  key: ValueKey<int>(window.objectId),
                  duration: KitMotion.duration(context, KitMotion.fill),
                  curve: KitMotion.outCubic,
                  left: rect.left,
                  top: rect.top,
                  width: rect.width,
                  height: rect.height,
                  child: _Pop(
                    appear: _settled,
                    leaving: leaving,
                    child: _WindowThumb(
                      services: services,
                      window: window,
                      live: live && !leaving,
                      standIn: !current || !live,
                      faded: drag?.window.objectId == window.objectId,
                      focused: _keys && _selectedWindowId == window.objectId,
                      radius: math.max(0.0, style.corner(5)),
                      middleClickCloses: barSettings.overviewMiddleClickCloses,
                      showWindowTitles: barSettings.overviewShowWindowTitles,
                      onTap: () => _raise(window),
                      onClose: () => _closeWindow(window),
                      onSecondaryTap: (pos) =>
                          _showWindowContextMenu(window, pos),
                      onDragStart: movable
                          ? (at) => _dragStart(window, at)
                          : null,
                      onDragMove: _dragMove,
                      onDragEnd: () => _dragEnd(),
                      onDragCancel: () => _dragEnd(cancelled: true),
                    ),
                  ),
                );
              }

              Widget card(int index) {
                final space = index + 1;
                final rect = grid.cardRect(index);
                final active = space == status.active;
                final hot = drag != null && drag.target == index;
                final mine = <DenialWindow>[
                  for (final w in windows)
                    if (w.workspaceId == space && !w.minimized) w,
                ];
                final gone = <DenialWindow>[
                  for (final w in _ghosts.values)
                    if (w.workspaceId == space && !w.minimized) w,
                ];
                final allowLive = active
                    ? barSettings.overviewLiveCurrentWorkspace
                    : barSettings.overviewLiveOtherWorkspaces;
                OvRect place(DenialWindow w) => mapWindowToCard(
                  window: _ov(w.presentationCoordinateRect),
                  screen: _ov(bounds),
                  cardWidth: rect.width,
                  cardHeight: rect.height,
                );
                Widget? slot;
                if (drag != null && hot && drag.point != null) {
                  final size = place(drag.window);
                  final box = _gridKey.currentContext?.findRenderObject();
                  final at = box is RenderBox
                      ? box.globalToLocal(drag.at)
                      : Offset.zero;
                  slot = Positioned(
                    left: (at.dx - rect.left - size.width / 2)
                        .clamp(0.0, rect.width - size.width)
                        .toDouble(),
                    top: (at.dy - rect.top - size.height / 2)
                        .clamp(0.0, rect.height - size.height)
                        .toDouble(),
                    width: size.width,
                    height: size.height,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(style.corner(5)),
                        border: Border.all(color: accent, width: 1.5),
                      ),
                    ),
                  );
                }
                final cardTitle = WorkspaceNames.formatCardTitle(
                  space,
                  names: barSettings.workspaceNames,
                  defaultPrefix: context.tr('Desktop'),
                  style: barSettings.workspaceIndicatorStyle,
                );
                return Positioned(
                  left: rect.left,
                  top: rect.top,
                  width: rect.width,
                  height: grid.cellHeight,
                  child: KitEntranceItem(
                    row: index ~/ grid.columns,
                    col: index % grid.columns,
                    child: Column(
                      children: <Widget>[
                        GestureDetector(
                          onSecondaryTapUp: (d) =>
                              _showCardContextMenu(space, d.globalPosition),
                          child: Pressable(
                            scale: Pressable.large,
                            wash: true,
                            shape: BorderRadius.circular(radius),
                            onTap: () => _go(space),
                            child: AnimatedContainer(
                              duration: KitMotion.duration(
                                context,
                                KitMotion.fill,
                              ),
                              width: rect.width,
                              height: rect.height,
                              decoration: BoxDecoration(
                                color: hot
                                    ? accent.withValues(alpha: 0.16)
                                    : ink.withValues(alpha: active ? 0.09 : 0.06),
                                borderRadius: BorderRadius.circular(radius),
                                border: Border.all(
                                  color: hot
                                      ? accent
                                      : style.borderFromAccent
                                      ? accent.withValues(alpha: 0.4)
                                      : ink.withValues(alpha: 0.10),
                                  width: hot ? frame : 1,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(inner),
                                child: Stack(
                                  children: <Widget>[
                                    if (wallpaper != null)
                                      Positioned.fill(
                                        child: _CardWallpaper(
                                          wallpaper: wallpaper,
                                          width: rect.width,
                                          height: rect.height,
                                        ),
                                      ),
                                    if (mine.isEmpty && gone.isEmpty)
                                      Center(
                                        child: Text(
                                          WorkspaceNames.formatIndex(
                                            space,
                                            barSettings
                                                        .workspaceIndicatorStyle ==
                                                    WorkspaceLabelStyle.dots
                                                ? WorkspaceLabelStyle.numbers
                                                : barSettings
                                                      .workspaceIndicatorStyle,
                                          ),
                                          style: BarType.caption.copyWith(
                                            fontSize: rect.height * 0.34,
                                            fontWeight: FontWeight.w600,
                                            color: wallpaper != null
                                                ? const Color(
                                                    0xffffffff,
                                                  ).withValues(alpha: 0.38)
                                                : ink.withValues(alpha: 0.12),
                                          ),
                                        ),
                                      ),
                                    for (var i = 0; i < mine.length; i++)
                                      thumb(
                                        mine[i],
                                        place(mine[i]),
                                        current: active,
                                        live:
                                            _hasSurface(mine[i]) &&
                                            allowLive &&
                                            overviewLiveSlot(
                                              i,
                                              mine.length,
                                              barSettings.overviewLiveLimit,
                                            ),
                                      ),
                                    for (final w in gone)
                                      thumb(
                                        w,
                                        place(w),
                                        current: active,
                                        live: false,
                                        ghost: true,
                                      ),
                                    ?slot,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          height: grid.labelHeight,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onSecondaryTapUp: (d) =>
                                _showCardContextMenu(space, d.globalPosition),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: <Widget>[
                                Flexible(
                                  child: Text(
                                    cardTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: BarType.caption.copyWith(
                                      fontSize: 12,
                                      fontWeight: active
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: active
                                          ? ink
                                          : theme.colors.textSecondary,
                                    ),
                                  ),
                                ),
                                if (space == status.count &&
                                    status.count > minimumWorkspaceCount)
                                  Pressable(
                                    scale: Pressable.small,
                                    wash: true,
                                    shape: style.disc(21),
                                    onTap: _removeWorkspace,
                                    child: Padding(
                                      padding: const EdgeInsets.all(5),
                                      child: BarGlyph(
                                        BarIcons.minus,
                                        size: 11,
                                        color: theme.colors.textSecondary,
                                        semanticLabel: context.tr('Remove'),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              Widget addCard() {
                final rect = grid.cardRect(status.count);
                final hot = drag != null && drag.target == status.count;
                return Positioned(
                  left: rect.left,
                  top: rect.top,
                  width: rect.width,
                  height: rect.height,
                  child: KitEntranceItem(
                    row: status.count ~/ grid.columns,
                    col: status.count % grid.columns,
                    child: Pressable(
                      scale: Pressable.large,
                      wash: true,
                      shape: BorderRadius.circular(radius),
                      onTap: _addWorkspace,
                      child: AnimatedContainer(
                        duration: KitMotion.duration(context, KitMotion.fill),
                        decoration: BoxDecoration(
                          color: hot
                              ? accent.withValues(alpha: 0.16)
                              : ink.withValues(alpha: 0.03),
                          borderRadius: BorderRadius.circular(radius),
                          border: Border.all(
                            color: hot ? accent : ink.withValues(alpha: 0.08),
                            width: hot ? frame : 1,
                          ),
                        ),
                        child: Center(
                          child: BarGlyph(
                            BarIcons.plus,
                            size: math.min(22, rect.height * 0.3),
                            color: hot ? accent : ink.withValues(alpha: 0.45),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }

              final activeRect = grid.cardRect(
                (status.active - 1).clamp(0, grid.count - 1).toInt(),
              );
              final selectedRect = grid.cardRect(_selected);
              final tuning = style.panelGrow;

              Widget floating() {
                final box = _gridKey.currentContext?.findRenderObject();
                if (drag == null || box is! RenderBox) {
                  return const SizedBox.shrink();
                }
                final at = box.globalToLocal(drag.at);
                final size = mapWindowToCard(
                  window: _ov(drag.window.presentationCoordinateRect),
                  screen: _ov(bounds),
                  cardWidth: grid.cardWidth,
                  cardHeight: grid.cardHeight,
                );
                return Positioned(
                  left: at.dx - size.width / 2,
                  top: at.dy - size.height / 2,
                  width: size.width,
                  height: size.height,
                  child: IgnorePointer(
                    child: _WindowBlock(
                      services: services,
                      window: drag.window,
                      radius: style.corner(5),
                      lifted: true,
                    ),
                  ),
                );
              }

              final gridBody = Center(
                child: SizedBox(
                  key: _gridKey,
                  width: grid.width,
                  height: grid.height,
                  child: KitEntrance(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        for (var i = 0; i < status.count; i++) card(i),
                        if (canAdd) addCard(),
                        // The current workspace's frame travels between cards.
                        Sprung(
                          target: activeRect.left,
                          tuning: tuning,
                          tolerance: 0.05,
                          builder: (context, x, _) => Sprung(
                            target: activeRect.top,
                            tuning: tuning,
                            tolerance: 0.05,
                            builder: (context, y, _) => Positioned(
                              left: x,
                              top: y,
                              width: activeRect.width,
                              height: activeRect.height,
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(radius),
                                    border: Border.all(
                                      color: accent,
                                      width: frame,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (_keys && _selectedWindowId == null)
                          Positioned(
                            left: selectedRect.left - 4,
                            top: selectedRect.top - 4,
                            width: selectedRect.width + 8,
                            height: selectedRect.height + 8,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    radius == 0 ? 0 : radius + 4,
                                  ),
                                  border: Border.all(
                                    color: ink.withValues(alpha: 0.6),
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (minimised.isNotEmpty)
                          Positioned(
                            left: grid.pad,
                            right: grid.pad,
                            bottom: grid.pad,
                            height: OverviewTuning.minimisedRow - 14,
                            child: _MinimisedRow(
                              windows: minimised,
                              ink: ink,
                              item: (window, size) => SizedBox(
                                width: size.width,
                                height: size.height,
                                child: Stack(
                                  children: <Widget>[
                                    thumb(
                                      window,
                                      OvRect(0, 0, size.width, size.height),
                                      current: false,
                                      live:
                                          _hasSurface(window) &&
                                          barSettings.overviewLiveLimit > 0,
                                      movable: true,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        floating(),
                      ],
                    ),
                  ),
                ),
              );

              final needsScroll = grid.height > effectiveMaxHeight;
              final viewHeight = math.min(grid.height, effectiveMaxHeight);
              final viewWidth = math.min(grid.width, constraints.maxWidth);

              return SizedBox(
                key: _rootKey,
                height: viewHeight,
                child: Stack(
                  children: <Widget>[
                    if (needsScroll)
                      SingleChildScrollView(child: gridBody)
                    else
                      gridBody,
                    if (_contextMenu != null)
                      _OverviewContextMenuOverlay(
                        menu: _contextMenu!,
                        bounds: Size(viewWidth, viewHeight),
                        onClose: _closeContextMenu,
                      ),
                    if (_renamingSpace != null)
                      _RenameWorkspaceOverlay(
                        space: _renamingSpace!,
                        controller: _renameCtrl,
                        hasExisting:
                            barSettings.workspaceName(_renamingSpace!) != null,
                        onSave: _commitRename,
                        onClear: () {
                          _renameCtrl.clear();
                          _commitRename();
                        },
                        onCancel: _cancelRename,
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Single-workspace live preview card shown on hover when
/// [BarWorkspacePreviewMode.focusedSpace] is active.
class _FocusedWorkspacePreview extends ConsumerStatefulWidget {
  const _FocusedWorkspacePreview({
    required this.services,
    required this.monitorId,
    required this.maxHeight,
    required this.aspect,
    required this.onExpandOverview,
    required this.onClose,
    this.hoverSession,
  });

  final ShellServices services;
  final int monitorId;
  final double maxHeight;
  final double aspect;
  final VoidCallback onExpandOverview;
  final VoidCallback onClose;
  final WorkspaceHoverSession? hoverSession;

  @override
  ConsumerState<_FocusedWorkspacePreview> createState() =>
      _FocusedWorkspacePreviewState();
}

class _FocusedWorkspacePreviewState
    extends ConsumerState<_FocusedWorkspacePreview> {
  final GlobalKey _rootKey = GlobalKey();
  late final DenialBridge _bridge;
  _ContextMenuData? _contextMenu;

  @override
  void initState() {
    super.initState();
    _bridge = ref.read(denialBridgeProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final status = ref.watch(widget.services.workspace(widget.monitorId));
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final bounds =
        ref.watch(widget.services.monitorBounds(widget.monitorId)) ??
        (Offset.zero & MediaQuery.sizeOf(context));
    final windows = ref
        .watch(shellControllerProvider)
        .openAppWindows
        .where((w) => w.monitorId == widget.monitorId)
        .toList();
    final wallpaper = settings.overviewShowWallpaper
        ? _resolveOutputWallpaper(ref, widget.monitorId)
        : null;

    Widget buildForHovered(int? hovered) {
      final space = (hovered ?? status.active)
          .clamp(1, math.max(1, status.count))
          .toInt();
      final active = space == status.active;
      final spaceWindows = <DenialWindow>[
        for (final w in windows)
          if (w.workspaceId == space && !w.minimized) w,
      ];
      final title = WorkspaceNames.formatCardTitle(
        space,
        names: settings.workspaceNames,
        defaultPrefix: context.tr('Desktop'),
        style: settings.workspaceIndicatorStyle,
      );
      final countLabel = spaceWindows.isEmpty
          ? context.tr('Empty')
          : (spaceWindows.length == 1
                ? context.tr('1 window')
                : context.tr('{} windows', spaceWindows.length));

      return LayoutBuilder(
        builder: (context, constraints) {
          final cardW = math.max(160.0, constraints.maxWidth - 24);
          final maxCardH = math.max(90.0, widget.maxHeight - 62);
          final rawH = cardW / (widget.aspect > 0 ? widget.aspect : 16 / 9);
          final cardH = math.min(maxCardH, rawH);
          final totalH = cardH + 54;
          final radius = style.radius(theme, 10);
          final allowLive = active
              ? settings.overviewLiveCurrentWorkspace
              : settings.overviewLiveOtherWorkspaces;

          return SizedBox(
            key: _rootKey,
            width: constraints.maxWidth,
            height: totalH,
            child: Stack(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SizedBox(
                        height: 22,
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BarType.title.copyWith(
                                  fontSize: 12.5,
                                  color: ink,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              countLabel,
                              style: BarType.caption.copyWith(
                                fontSize: 11,
                                color: theme.colors.textSecondary,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Pressable(
                              scale: Pressable.small,
                              wash: true,
                              shape: BorderRadius.circular(style.corner(6)),
                              onTap: widget.onExpandOverview,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                child: BarGlyph(
                                  BarIcons.squareGrid,
                                  size: 12,
                                  color: theme.colors.textSecondary,
                                  semanticLabel: context.tr('Open Overview'),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Pressable(
                        scale: Pressable.large,
                        wash: true,
                        shape: BorderRadius.circular(radius),
                        onTap: () {
                          widget.services.switchWorkspace(
                            monitorId: widget.monitorId,
                            workspaceId: space,
                          );
                          if (settings.overviewCloseOnSwitch) {
                            widget.onClose();
                          }
                        },
                        child: Container(
                          width: cardW,
                          height: cardH,
                          decoration: BoxDecoration(
                            color: ink.withValues(alpha: active ? 0.09 : 0.06),
                            borderRadius: BorderRadius.circular(radius),
                            border: Border.all(
                              color: active
                                  ? accent
                                  : ink.withValues(alpha: 0.14),
                              width: active ? 1.8 : 1,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              math.max(0.0, radius - 1.5),
                            ),
                            child: Stack(
                              children: <Widget>[
                                if (wallpaper != null)
                                  Positioned.fill(
                                    child: _CardWallpaper(
                                      wallpaper: wallpaper,
                                      width: cardW,
                                      height: cardH,
                                    ),
                                  ),
                                if (spaceWindows.isEmpty)
                                  Center(
                                    child: Text(
                                      '$space',
                                      style: BarType.caption.copyWith(
                                        fontSize: cardH * 0.34,
                                        fontWeight: FontWeight.w600,
                                        color: wallpaper != null
                                            ? const Color(
                                                0xffffffff,
                                              ).withValues(alpha: 0.38)
                                            : ink.withValues(alpha: 0.16),
                                      ),
                                    ),
                                  ),
                                for (var i = 0; i < spaceWindows.length; i++)
                                  () {
                                    final w = spaceWindows[i];
                                    final r = mapWindowToCard(
                                      window: _ov(w.presentationCoordinateRect),
                                      screen: _ov(bounds),
                                      cardWidth: cardW,
                                      cardHeight: cardH,
                                    );
                                    final isLive =
                                        _hasSurface(w) &&
                                        allowLive &&
                                        overviewLiveSlot(
                                          i,
                                          spaceWindows.length,
                                          settings.overviewLiveLimit,
                                        );
                                    return Positioned(
                                      left: r.left,
                                      top: r.top,
                                      width: r.width,
                                      height: r.height,
                                      child: _WindowThumb(
                                        services: widget.services,
                                        window: w,
                                        live: isLive,
                                        standIn: !active || !isLive,
                                        faded: false,
                                        focused: false,
                                        radius: math.max(0.0, style.corner(5)),
                                        middleClickCloses:
                                            settings.overviewMiddleClickCloses,
                                        showWindowTitles:
                                            settings.overviewShowWindowTitles,
                                        onTap: () {
                                          widget.services.switchWorkspace(
                                            monitorId: widget.monitorId,
                                            workspaceId: w.workspaceId,
                                          );
                                          widget.services.activateWindow(
                                            w.objectId,
                                          );
                                          widget.onClose();
                                        },
                                        onClose: () => _bridge.closeWindow(w),
                                        onSecondaryTap: (pos) {
                                          widget.hoverSession?.pin();
                                          final box = _rootKey.currentContext
                                              ?.findRenderObject();
                                          final local = box is RenderBox
                                              ? box.globalToLocal(pos)
                                              : Offset.zero;
                                          setState(() {
                                            _contextMenu = _ContextMenuData(
                                              anchor: local,
                                              entries: <_MenuEntry>[
                                                _MenuEntry(
                                                  label: context.tr('Focus'),
                                                  icon: BarIcons.macwindow,
                                                  onTap: () {
                                                    widget.services
                                                        .switchWorkspace(
                                                          monitorId:
                                                              widget.monitorId,
                                                          workspaceId:
                                                              w.workspaceId,
                                                        );
                                                    widget.services
                                                        .activateWindow(
                                                          w.objectId,
                                                        );
                                                    widget.onClose();
                                                  },
                                                ),
                                                _MenuEntry(
                                                  label: context.tr('Minimize'),
                                                  icon: BarIcons.minus,
                                                  onTap: () =>
                                                      _bridge.minimizeWindow(w),
                                                ),
                                                _MenuEntry(
                                                  label: context.tr('Close'),
                                                  icon: BarIcons.xmark,
                                                  destructive: true,
                                                  onTap: () =>
                                                      _bridge.closeWindow(w),
                                                ),
                                              ],
                                            );
                                          });
                                        },
                                        onDragStart: null,
                                        onDragMove: (_) {},
                                        onDragEnd: () {},
                                        onDragCancel: () {},
                                      ),
                                    );
                                  }(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_contextMenu != null)
                  _OverviewContextMenuOverlay(
                    menu: _contextMenu!,
                    bounds: Size(constraints.maxWidth, totalH),
                    onClose: () => setState(() => _contextMenu = null),
                  ),
              ],
            ),
          );
        },
      );
    }

    final hoveredListenable = widget.hoverSession?.hoveredWorkspace;
    return MouseRegion(
      onEnter: (_) => widget.hoverSession?.setPopupHovered(true),
      onExit: (_) => widget.hoverSession?.setPopupHovered(false),
      child: Listener(
        onPointerDown: (_) => widget.hoverSession?.pin(),
        child: hoveredListenable == null
            ? buildForHovered(status.active)
            : ValueListenableBuilder<int?>(
                valueListenable: hoveredListenable,
                builder: (context, hovered, _) => buildForHovered(hovered),
              ),
      ),
    );
  }
}

/// Compact glass tooltip pill shown on hover when
/// [BarWorkspacePreviewMode.tooltip] is active.
class _WorkspaceTooltipPreview extends ConsumerWidget {
  const _WorkspaceTooltipPreview({
    required this.services,
    required this.monitorId,
    required this.onOpenOverview,
    required this.onClose,
    this.hoverSession,
  });

  final ShellServices services;
  final int monitorId;
  final VoidCallback onOpenOverview;
  final VoidCallback onClose;
  final WorkspaceHoverSession? hoverSession;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final status = ref.watch(services.workspace(monitorId));
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final windows = ref
        .watch(shellControllerProvider)
        .openAppWindows
        .where((w) => w.monitorId == monitorId)
        .toList();

    Widget buildForHovered(int? hovered) {
      final space = (hovered ?? status.active)
          .clamp(1, math.max(1, status.count))
          .toInt();
      final spaceWindows = <DenialWindow>[
        for (final w in windows)
          if (w.workspaceId == space && !w.minimized) w,
      ];
      final title = WorkspaceNames.formatCardTitle(
        space,
        names: settings.workspaceNames,
        defaultPrefix: context.tr('Desktop'),
        style: settings.workspaceIndicatorStyle,
      );
      final countText = spaceWindows.isEmpty
          ? context.tr('Empty')
          : (spaceWindows.length == 1
                ? context.tr('1 window')
                : context.tr('{} windows', spaceWindows.length));
      const maxIcons = 5;
      final shownIcons = spaceWindows.take(maxIcons).toList();
      final extra = spaceWindows.length - shownIcons.length;

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (space != status.active) {
            services.switchWorkspace(monitorId: monitorId, workspaceId: space);
            onClose();
          } else {
            onOpenOverview();
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.title.copyWith(fontSize: 12.5, color: ink),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: (space == status.active ? style.accent(theme) : ink)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(style.corner(8)),
                    ),
                    child: Text(
                      countText,
                      style: BarType.caption.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: space == status.active
                            ? style.accent(theme)
                            : theme.colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              if (shownIcons.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    for (final w in shownIcons) ...<Widget>[
                      SizedBox.square(
                        dimension: 16,
                        child: services.buildApplicationIcon(context, w.appId),
                      ),
                      const SizedBox(width: 5),
                    ],
                    if (extra > 0)
                      Text(
                        '+$extra',
                        style: BarType.caption.copyWith(
                          fontSize: 10.5,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    }

    final hoveredListenable = hoverSession?.hoveredWorkspace;
    return MouseRegion(
      onEnter: (_) => hoverSession?.setPopupHovered(true),
      onExit: (_) => hoverSession?.setPopupHovered(false),
      child: hoveredListenable == null
          ? buildForHovered(status.active)
          : ValueListenableBuilder<int?>(
              valueListenable: hoveredListenable,
              builder: (context, hovered, _) => buildForHovered(hovered),
            ),
    );
  }
}

/// Wallpaper descriptor resolved for one output.
typedef _OutputWallpaper = ({
  WallpaperResource resource,
  Alignment alignment,
  double darkness,
});

_OutputWallpaper _resolveOutputWallpaper(WidgetRef ref, int monitorId) {
  final assignment = ref.watch(
    wallpaperControllerProvider.select((state) => state.assignment),
  );
  final outputs = ref.watch(displayLayoutProvider)?.outputs;
  String? outputName;
  if (outputs != null) {
    for (final output in outputs) {
      if (output.monitorId == monitorId) {
        outputName = output.name;
        break;
      }
    }
  }
  final resource = outputName != null
      ? assignment.forOutput(outputName)
      : assignment.all;
  final spanAlign = outputName != null
      ? assignment.alignmentForOutput(outputName)
      : assignment.spanAlignment;
  final darkness = outputName != null
      ? assignment.darknessForOutput(outputName)
      : assignment.allDarkness;
  return (
    resource: resource,
    alignment: Alignment(spanAlign.x, spanAlign.y),
    darkness: darkness,
  );
}

class _CardWallpaper extends StatelessWidget {
  const _CardWallpaper({
    required this.wallpaper,
    required this.width,
    required this.height,
  });

  final _OutputWallpaper wallpaper;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final targetW = math.max(64.0, width * 2);
    final targetH = math.max(40.0, height * 2);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Image(
          image: wallpaperImageProvider(
            wallpaper.resource,
            targetPixelSize: Size(targetW, targetH),
          ),
          fit: BoxFit.cover,
          alignment: wallpaper.alignment,
          filterQuality: FilterQuality.low,
          gaplessPlayback: true,
          errorBuilder: (context, error, stack) => const SizedBox.shrink(),
        ),
        ColoredBox(
          color: const Color(0xff000000).withValues(
            alpha: (0.18 + wallpaper.darkness * 0.45).clamp(0.18, 0.72),
          ),
        ),
      ],
    );
  }
}

class _OverviewContextMenuOverlay extends StatefulWidget {
  const _OverviewContextMenuOverlay({
    required this.menu,
    required this.bounds,
    required this.onClose,
  });

  final _ContextMenuData menu;
  final Size bounds;
  final VoidCallback onClose;

  @override
  State<_OverviewContextMenuOverlay> createState() =>
      _OverviewContextMenuOverlayState();
}

class _OverviewContextMenuOverlayState
    extends State<_OverviewContextMenuOverlay> {
  int? _expandedSubmenu;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final entries = widget.menu.entries;
    const menuWidth = 204.0;
    const rowH = 27.0;
    const sepH = 9.0;
    final rawHeight = entries.fold<double>(
      10.0,
      (sum, e) => sum + (e.isSeparator ? sepH : rowH),
    );
    final maxH = math.max(80.0, widget.bounds.height - 12);
    final menuHeight = math.min(rawHeight, maxH);
    final left = widget.menu.anchor.dx
        .clamp(6.0, math.max(6.0, widget.bounds.width - menuWidth - 6))
        .toDouble();
    final top = widget.menu.anchor.dy
        .clamp(6.0, math.max(6.0, widget.bounds.height - menuHeight - 6))
        .toDouble();

    final subEntries = _expandedSubmenu != null
        ? entries[_expandedSubmenu!].submenu
        : null;

    Widget buildCard(List<_MenuEntry> items, double cardWidth, double maxCardH) {
      return ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: cardWidth,
          maxWidth: cardWidth,
          maxHeight: maxCardH,
        ),
        child: KitCard(
          radius: style.corner(11),
          tier: KitTier.menu,
          elevation: 0.85,
          fill: theme.panelColor(theme.colors.surfaceContainer),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (var i = 0; i < items.length; i++)
                  if (items[i].isSeparator)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: SizedBox(
                        height: 1,
                        child: ColoredBox(color: theme.colors.hairline),
                      ),
                    )
                  else
                    _ContextMenuRow(
                      entry: items[i],
                      active: _expandedSubmenu == i && items == entries,
                      onHover: () {
                        if (items == entries) {
                          setState(() {
                            _expandedSubmenu =
                                items[i].submenu != null && items[i].enabled
                                ? i
                                : null;
                          });
                        }
                      },
                      onTap: () {
                        final item = items[i];
                        if (!item.enabled) return;
                        if (item.submenu != null) {
                          if (items == entries) {
                            setState(() {
                              _expandedSubmenu = _expandedSubmenu == i ? null : i;
                            });
                          }
                          return;
                        }
                        widget.onClose();
                        item.onTap?.call();
                      },
                    ),
              ],
            ),
          ),
        ),
      );
    }

    const subWidth = 176.0;
    final subRight = left + menuWidth + 4 + subWidth <= widget.bounds.width - 6;
    final subLeft = subRight
        ? left + menuWidth + 4
        : math.max(6.0, left - subWidth - 4);
    final subTop = _expandedSubmenu == null
        ? top
        : (top + _expandedSubmenu! * rowH)
              .clamp(6.0, math.max(6.0, widget.bounds.height - 140))
              .toDouble();

    return Positioned.fill(
      child: Stack(
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onClose,
            onSecondaryTap: widget.onClose,
            child: const SizedBox.expand(),
          ),
          Positioned(
            left: left,
            top: top,
            child: buildCard(entries, menuWidth, maxH),
          ),
          if (subEntries != null && subEntries.isNotEmpty)
            Positioned(
              left: subLeft,
              top: subTop,
              child: buildCard(
                subEntries,
                subWidth,
                math.max(80.0, widget.bounds.height - subTop - 6),
              ),
            ),
        ],
      ),
    );
  }
}

class _ContextMenuRow extends StatefulWidget {
  const _ContextMenuRow({
    required this.entry,
    required this.active,
    required this.onHover,
    required this.onTap,
  });

  final _MenuEntry entry;
  final bool active;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  State<_ContextMenuRow> createState() => _ContextMenuRowState();
}

class _ContextMenuRowState extends State<_ContextMenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final entry = widget.entry;
    final lit = (_hovered || widget.active) && entry.enabled;
    final row = style.menuRow(theme, hot: lit, enabled: entry.enabled);
    final ink = entry.destructive && entry.enabled
        ? (lit ? row.ink : macRed)
        : row.ink;
    return MouseRegion(
      cursor: entry.enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) {
        setState(() => _hovered = true);
        widget.onHover();
      },
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: entry.enabled ? widget.onTap : null,
        child: Container(
          height: 27,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: row.fill,
            borderRadius: BorderRadius.circular(style.corner(7)),
          ),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 16,
                child: entry.checked
                    ? BarGlyph(BarIcons.checkmark, size: 11, color: ink)
                    : (entry.icon != null
                          ? BarGlyph(entry.icon!, size: 13, color: ink)
                          : null),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  entry.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.menuRow.copyWith(fontSize: 12, color: ink),
                ),
              ),
              if (entry.submenu != null)
                BarGlyph(BarIcons.chevronRight, size: 11, color: row.dim),
            ],
          ),
        ),
      ),
    );
  }
}

class _RenameWorkspaceOverlay extends StatelessWidget {
  const _RenameWorkspaceOverlay({
    required this.space,
    required this.controller,
    required this.hasExisting,
    required this.onSave,
    required this.onClear,
    required this.onCancel,
  });

  final int space;
  final TextEditingController controller;
  final bool hasExisting;
  final VoidCallback onSave;
  final VoidCallback onClear;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onCancel,
        child: ColoredBox(
          color: const Color(0xff000000).withValues(alpha: 0.28),
          child: Center(
            child: GestureDetector(
              onTap: () {},
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: KitCard(
                  radius: style.corner(14),
                  elevation: 1.0,
                  tier: KitTier.popover,
                  fill: theme.panelColor(theme.colors.surfaceContainer),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Text(
                          context.tr('Rename Workspace'),
                          style: BarType.title.copyWith(
                            fontSize: 13.5,
                            color: theme.colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        KitSettingsTextField(
                          controller: controller,
                          hint: context.tr('Desktop {}', space),
                          onSubmitted: onSave,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: <Widget>[
                            if (hasExisting) ...<Widget>[
                              KitSettingsButton(
                                label: context.tr('Clear'),
                                onTap: onClear,
                              ),
                              const Spacer(),
                            ],
                            KitSettingsButton(
                              label: context.tr('Cancel'),
                              onTap: onCancel,
                            ),
                            const SizedBox(width: 6),
                            KitSettingsButton(
                              label: context.tr('Save'),
                              primary: true,
                              onTap: onSave,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Whether the host has something to draw for [window]. Where it has not,
/// it would draw a bare icon; the overview draws its own stand-in instead.
bool _hasSurface(DenialWindow window) =>
    !window.isLocalFlutter &&
    !window.presentationCoordinateRect.size.isEmpty &&
    window.mainVisibleSurfaceIds.isNotEmpty;

/// Minimised windows, side by side under the cards.
class _MinimisedRow extends StatelessWidget {
  const _MinimisedRow({
    required this.windows,
    required this.ink,
    required this.item,
  });

  final List<DenialWindow> windows;
  final Color ink;
  final Widget Function(DenialWindow window, Size size) item;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        return Row(
          children: <Widget>[
            BarGlyph(
              BarIcons.minus,
              size: 12,
              color: ink.withValues(alpha: 0.45),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final window in windows) ...<Widget>[
                      item(
                        window,
                        Size(_width(window, height), height),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  static double _width(DenialWindow window, double height) {
    final size = window.presentationCoordinateRect.size;
    final ratio = size.isEmpty ? 1.5 : size.width / size.height;
    return (height * ratio).clamp(height, height * 2.2).toDouble();
  }
}

/// Grows its child in when it is new and shrinks it out when it leaves.
class _Pop extends StatefulWidget {
  const _Pop({
    required this.appear,
    required this.leaving,
    required this.child,
  });

  /// Whether to grow in; the windows a panel opens with are simply there.
  final bool appear;
  final bool leaving;
  final Widget child;

  @override
  State<_Pop> createState() => _PopState();
}

class _PopState extends State<_Pop> with SingleTickerProviderStateMixin {
  late final KitSpring _shown = KitSpring(
    widget.appear && !widget.leaving ? 0 : 1,
    kitStyle.value.panelGrow,
  );
  late final KitSprings _springs = KitSprings(this, <KitSpring>[_shown]);

  @override
  void initState() {
    super.initState();
    _head();
  }

  @override
  void didUpdateWidget(_Pop old) {
    super.didUpdateWidget(old);
    if (old.leaving != widget.leaving) _head();
  }

  void _head() {
    final style = kitStyle.value;
    _shown
      ..tune(widget.leaving ? style.panelShrink : style.panelGrow)
      ..target = widget.leaving ? 0 : 1;
    if (_shown.value == _shown.target) return;
    _springs.kick(reduceMotion: KitMotion.now.reduced);
  }

  @override
  void dispose() {
    _springs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: widget.leaving,
      child: AnimatedBuilder(
        animation: _springs,
        builder: (context, child) {
          final v = _shown.value;
          if (v >= 1 && !_springs.moving) return child!;
          return Opacity(
            opacity: v.clamp(0.0, 1.0).toDouble(),
            child: Transform.scale(scale: 0.6 + 0.4 * v, child: child),
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// A window drawn without its picture: a block in its place and shape, with
/// the application's icon and, where there is room, its title.
class _WindowBlock extends StatelessWidget {
  const _WindowBlock({
    required this.services,
    required this.window,
    required this.radius,
    this.lifted = false,
    this.mark = true,
    this.showBlockTitle = true,
    this.child,
  });

  final ShellServices services;
  final DenialWindow window;
  final double radius;
  final bool lifted;

  /// Whether the icon and title are drawn.
  final bool mark;
  final bool showBlockTitle;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final urgent = window.wantsAttention;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          ink.withValues(alpha: 0.14),
          theme.colors.surfaceContainer,
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: urgent
              ? const Color(0xFFFF8C00)
              : ink.withValues(alpha: 0.18),
          width: urgent ? 1.5 : 0.6,
        ),
        boxShadow: lifted && style.shadow > 0
            ? <BoxShadow>[
                BoxShadow(
                  color: theme.colors.shadow.withValues(
                    alpha: 0.4 * style.shadow,
                  ),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final h = constraints.maxHeight;
            final icon = math.min(30.0, math.min(w, h) * 0.5);
            final titled =
                showBlockTitle && w >= 72 && h >= 58 && window.title.isNotEmpty;
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (mark)
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      SizedBox.square(
                        dimension: icon,
                        child: services.buildApplicationIcon(
                          context,
                          window.appId,
                        ),
                      ),
                      if (titled)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
                          child: Text(
                            window.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BarType.caption.copyWith(
                              fontSize: 10,
                              color: theme.colors.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ?child,
                if (urgent)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: IgnorePointer(
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFF8C00),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One window inside a card: its picture or stand-in, its title and a close
/// button under the pointer, and the gestures that raise, close or move it.
class _WindowThumb extends StatefulWidget {
  const _WindowThumb({
    required this.services,
    required this.window,
    required this.live,
    required this.standIn,
    required this.faded,
    required this.focused,
    required this.radius,
    required this.middleClickCloses,
    required this.showWindowTitles,
    required this.onTap,
    required this.onClose,
    required this.onSecondaryTap,
    required this.onDragStart,
    required this.onDragMove,
    required this.onDragEnd,
    required this.onDragCancel,
  });

  final ShellServices services;
  final DenialWindow window;

  /// Whether the host's live picture is drawn.
  final bool live;

  /// Whether the icon and title sit under the picture, to show through
  /// where the picture has nothing.
  final bool standIn;

  /// Left behind while a copy is dragged.
  final bool faded;
  final bool focused;
  final double radius;
  final bool middleClickCloses;
  final BarOverviewWindowTitles showWindowTitles;
  final VoidCallback onTap;
  final VoidCallback onClose;
  final ValueChanged<Offset> onSecondaryTap;
  final ValueChanged<Offset>? onDragStart;
  final ValueChanged<Offset> onDragMove;
  final VoidCallback onDragEnd;
  final VoidCallback onDragCancel;

  @override
  State<_WindowThumb> createState() => _WindowThumbState();
}

class _WindowThumbState extends State<_WindowThumb> {
  bool _hovered = false;

  // Which gesture owns the drag: the other one losing the arena also
  // reports a cancel, and that must not end this drag.
  bool _byPan = false;
  bool _byHold = false;

  static const Set<PointerDeviceKind> _pointers = <PointerDeviceKind>{
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final window = widget.window;
    final start = widget.onDragStart;
    final title = window.title.isEmpty ? window.appId : window.title;
    final lit = _hovered || widget.focused;

    final Widget body = _WindowBlock(
      services: widget.services,
      window: window,
      radius: widget.radius,
      mark: widget.standIn,
      showBlockTitle:
          widget.showWindowTitles != BarOverviewWindowTitles.never,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          final canShowClose = w >= 24 && h >= 20;
          final canShowTitle = w >= 42 && h >= 22;
          final showTitleBar = switch (widget.showWindowTitles) {
            BarOverviewWindowTitles.always => canShowTitle,
            BarOverviewWindowTitles.hover => lit && canShowTitle,
            BarOverviewWindowTitles.never => false,
          };
          final showFloatingClose =
              widget.showWindowTitles == BarOverviewWindowTitles.never &&
              lit &&
              canShowClose;

          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (widget.live)
                widget.services.buildWindowPreview(context, window.objectId),
              if (canShowTitle)
                Positioned(
                  left: 0,
                  top: 0,
                  right: 0,
                  child: AnimatedOpacity(
                    opacity: showTitleBar ? 1 : 0,
                    duration: KitMotion.duration(context, KitMotion.fade),
                    child: IgnorePointer(
                      ignoring: !showTitleBar,
                      child: Container(
                        height: 19,
                        padding: const EdgeInsets.only(left: 5),
                        color: theme.colors.panelBackground.withValues(
                          alpha: 0.86,
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BarType.caption.copyWith(
                                  fontSize: 9.5,
                                  color: theme.colors.textPrimary,
                                ),
                              ),
                            ),
                            if (canShowClose &&
                                (lit ||
                                    widget.showWindowTitles ==
                                        BarOverviewWindowTitles.always))
                              Pressable(
                                scale: Pressable.small,
                                wash: true,
                                shape: style.disc(19),
                                onTap: widget.onClose,
                                child: SizedBox.square(
                                  dimension: 19,
                                  child: Center(
                                    child: BarGlyph(
                                      BarIcons.xmark,
                                      size: 9,
                                      color: theme.colors.textPrimary,
                                      semanticLabel: context.tr('Close Window'),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              if (!canShowTitle && lit && canShowClose || showFloatingClose)
                Positioned(
                  top: 2,
                  right: 2,
                  child: Pressable(
                    scale: Pressable.small,
                    wash: true,
                    shape: style.disc(18),
                    onTap: widget.onClose,
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: theme.colors.panelBackground.withValues(
                          alpha: 0.88,
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: BarGlyph(
                          BarIcons.xmark,
                          size: 9,
                          color: theme.colors.textPrimary,
                          semanticLabel: context.tr('Close Window'),
                        ),
                      ),
                    ),
                  ),
                ),
              if (lit)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(widget.radius),
                        border: Border.all(
                          color: style
                              .accent(theme)
                              .withValues(alpha: widget.focused ? 1.0 : 0.9),
                          width: widget.focused ? 2.0 : 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Listener(
        onPointerDown: (event) {
          if (widget.middleClickCloses &&
              event.buttons == kMiddleMouseButton) {
            widget.onClose();
          }
        },
        // A finger holds, then drags; a pointer just drags.
        child: GestureDetector(
          onTap: widget.onTap,
          onSecondaryTapUp: (details) =>
              widget.onSecondaryTap(details.globalPosition),
          onLongPressStart: start == null
              ? null
              : (details) {
                  _byHold = true;
                  start(details.globalPosition);
                },
          onLongPressMoveUpdate: start == null
              ? null
              : (details) => widget.onDragMove(details.globalPosition),
          onLongPressEnd: start == null
              ? null
              : (_) {
                  _byHold = false;
                  widget.onDragEnd();
                },
          onLongPressCancel: start == null
              ? null
              : () {
                  if (!_byHold) return;
                  _byHold = false;
                  widget.onDragCancel();
                },
          child: GestureDetector(
            supportedDevices: _pointers,
            onPanStart: start == null
                ? null
                : (details) {
                    if (_byHold) return;
                    _byPan = true;
                    start(details.globalPosition);
                  },
            onPanUpdate: start == null
                ? null
                : (details) {
                    if (_byPan) widget.onDragMove(details.globalPosition);
                  },
            onPanEnd: start == null
                ? null
                : (_) {
                    if (!_byPan) return;
                    _byPan = false;
                    widget.onDragEnd();
                  },
            onPanCancel: start == null
                ? null
                : () {
                    if (!_byPan) return;
                    _byPan = false;
                    widget.onDragCancel();
                  },
            child: AnimatedOpacity(
              opacity: widget.faded ? 0.3 : 1,
              duration: KitMotion.duration(context, KitMotion.fade),
              child: body,
            ),
          ),
        ),
      ),
    );
  }
}
