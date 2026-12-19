import 'dart:async';

import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_layer.dart' show kitSceneRect;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_flutter_sdk/drops.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart' show denialBridgeProvider;
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellCrossSurfaceDropTarget,
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDropAction,
        ShellDropHover,
        shellCrossSurfaceDragBus;
import 'package:denial_services/desktop_files_service.dart'
    show shellDesktopFilesService;
import 'package:denial_services/shell_action_envelope.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dock_drop_logic.dart';
import 'dock_extras.dart';
import 'dock_mime_drop.dart';
import 'dock_settings.dart' show DockFolder;

const List<String> dockUriDropMimeTypes = <String>[
  'text/uri-list',
  'text/plain',
];

const Duration _springLoadHoverDelay = Duration(milliseconds: 500);
const Duration _transportHoverVisualDelay = Duration(milliseconds: 140);

List<Uri> urisFromApplicationDrop(ApplicationDrop drop) {
  if (drop.mimeType == 'text/uri-list') {
    final direct = drop.uris;
    if (direct.isNotEmpty) return direct;
  }
  return DockDropUriParser.parsePayload(drop.text);
}

/// Live mirror of [DockSettings.showActionToasts] (default `false` to match
/// macOS's silent Dock interactions). Users can opt in via Dock Settings.
final ValueNotifier<bool> dockActionToastsEnabled = ValueNotifier<bool>(false);

void emitDockDropToast({
  required String title,
  required String icon,
  String tone = 'neutral',
  bool alwaysShow = false,
}) {
  if (!alwaysShow && !dockActionToastsEnabled.value) return;
  if (title.trim().isEmpty) return;
  unawaited(
    shellActions.dispatch(
      ShellActionEnvelope(
        id: 'toast.show',
        params: <String, Object?>{
          'title': title,
          'icon': icon,
          'tone': tone,
          'durationMs': 2800,
        },
      ),
    ),
  );
}

/// Wayland external file drop target for a Dock / Taskbar application icon.
///
/// - Inspects the application's cached `.desktop` `MimeType=` entries and stays
///   completely still (`hovered = false`, no halo, no `1.06x` scale, no
///   spring-load raise) when the dragged type is incompatible.
/// - Runs a `500ms` spring-loaded hover timer to raise/restore an existing
///   window of the application when compatible.
/// - On drop, filters targets against `.desktop` `MimeType=` and expands `Exec=`
///   via `runDetached` (falling back cleanly to `gio open`) with a Toast.
class DockAppDropTarget extends ConsumerStatefulWidget {
  const DockAppDropTarget({
    required this.appId,
    required this.appName,
    required this.windows,
    required this.services,
    required this.zh,
    required this.child,
    this.launchId,
    this.onActivateWindow,
    this.internalFileHovered = false,
    super.key,
  });

  final String appId;
  final String? launchId;
  final String appName;
  final List<ApplicationWindow> windows;
  final ShellServices services;
  final bool zh;
  final ValueChanged<int>? onActivateWindow;
  final bool internalFileHovered;
  final Widget child;

  @override
  ConsumerState<DockAppDropTarget> createState() => _DockAppDropTargetState();
}

class _DockAppDropTargetState extends ConsumerState<DockAppDropTarget> {
  final GlobalKey _busKey = GlobalKey(debugLabel: 'dock_app_bus_drop');
  late final Listenable _dragListenable;
  Timer? _springTimer;
  Timer? _springTickTimer;
  DateTime? _springStartedAt;
  Timer? _visualTimer;
  bool _wasHovered = false;
  bool _deferredVisual = false;
  bool _springFired = false;
  bool _busHovered = false;

  String get _effectiveAppId => widget.launchId ?? widget.appId;
  String get _busTargetKey => 'dock.app:$_effectiveAppId:${identityHashCode(this)}';

  @override
  void initState() {
    super.initState();
    _dragListenable = ref.read(denialBridgeProvider).shellDrops.drag;
    shellCrossSurfaceDragBus.addListener(_onBusChanged);
    _registerBusTarget();
  }

  @override
  void didUpdateWidget(covariant DockAppDropTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.launchId ?? oldWidget.appId) != _effectiveAppId) {
      shellCrossSurfaceDragBus.unregisterTarget(
        'dock.app:${oldWidget.launchId ?? oldWidget.appId}:${identityHashCode(this)}',
      );
      _registerBusTarget();
    }
  }

  @override
  void dispose() {
    shellCrossSurfaceDragBus.removeListener(_onBusChanged);
    shellCrossSurfaceDragBus.unregisterTarget(_busTargetKey);
    _cancelSpringTimer();
    _cancelVisualTimer();
    super.dispose();
  }

  List<String> _targetsForPayload(ShellDragPayload payload) {
    if (payload.kind == ShellDragPayloadKind.file ||
        payload.kind == ShellDragPayloadKind.dockFile) {
      return payload.filePaths;
    }
    if (payload.kind == ShellDragPayloadKind.text) {
      final raw = payload.textPayload?.trim() ?? '';
      if (raw.startsWith('http://') || raw.startsWith('https://')) {
        return <String>[raw];
      }
    }
    return const <String>[];
  }

  void _registerBusTarget() {
    shellCrossSurfaceDragBus.registerTarget(
      _busTargetKey,
      ShellCrossSurfaceDropTarget(
        surfaceId: 'dock.app',
        zone: _effectiveAppId,
        priority: 25,
        accepts: (payload) {
          final paths = _targetsForPayload(payload);
          if (paths.isEmpty) return false;
          return DockMimeDrop.filterAcceptedTargetsSync(
            _effectiveAppId,
            paths,
          ).isNotEmpty;
        },
        hitTest: (pos, payload) {
          final rect = kitSceneRect(_busKey);
          if (rect == null || !rect.inflate(4).contains(Offset(pos.dx, pos.dy))) {
            return null;
          }
          return ShellDropHover(
            targetSurfaceId: 'dock.app',
            targetZone: _effectiveAppId,
            action: ShellDropAction.openWith,
            actionLabel: widget.zh
                ? '用 ${widget.appName} 打开'
                : 'Open with ${widget.appName}',
          );
        },
        onDrop: (payload, _) =>
            unawaited(_openTargets(_targetsForPayload(payload))),
      ),
    );
  }

  void _onBusChanged() {
    final hover = shellCrossSurfaceDragBus.hover;
    final next =
        hover != null &&
        hover.targetSurfaceId == 'dock.app' &&
        hover.targetZone == _effectiveAppId;
    if (next == _busHovered) return;
    _busHovered = next;
    _syncSpringHover(next, immediateVisual: true);
    if (mounted) setState(() {});
  }

  void _cancelSpringTimer() {
    _springTimer?.cancel();
    _springTimer = null;
    _springTickTimer?.cancel();
    _springTickTimer = null;
    _springStartedAt = null;
    if (shellCrossSurfaceDragBus.springLoadTargetKey == _busTargetKey) {
      shellCrossSurfaceDragBus.setSpringLoadProgress(_busTargetKey, 0.0);
    }
  }

  void _cancelVisualTimer() {
    _visualTimer?.cancel();
    _visualTimer = null;
  }

  ApplicationWindow? _pickRaiseTarget() {
    if (widget.windows.isEmpty) return null;
    for (final w in widget.windows) {
      if (w.active && !w.minimized) return w;
    }
    for (final w in widget.windows) {
      if (!w.minimized) return w;
    }
    return widget.windows.first;
  }

  void _syncSpringHover(bool hovered, {required bool immediateVisual}) {
    if (hovered == _wasHovered) return;
    _wasHovered = hovered;
    if (!hovered) {
      _springFired = false;
      _cancelSpringTimer();
      _cancelVisualTimer();
      if (_deferredVisual) {
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_wasHovered && _deferredVisual) {
            setState(() => _deferredVisual = false);
          }
        });
      }
      return;
    }
    if (!immediateVisual && !_deferredVisual) {
      _cancelVisualTimer();
      _visualTimer = Timer(_transportHoverVisualDelay, () {
        _visualTimer = null;
        if (!mounted || !_wasHovered) return;
        setState(() => _deferredVisual = true);
      });
    }
    if (_springFired || widget.windows.isEmpty) return;
    _cancelSpringTimer();
    _springStartedAt = DateTime.now();
    final totalMs = _springLoadHoverDelay.inMilliseconds;
    if (_busHovered && totalMs > 0) {
      _springTickTimer = Timer.periodic(
        const Duration(milliseconds: 40),
        (_) {
          final started = _springStartedAt;
          if (!mounted || !_wasHovered || !_busHovered || started == null) {
            _cancelSpringTimer();
            return;
          }
          final elapsed = DateTime.now().difference(started).inMilliseconds;
          shellCrossSurfaceDragBus.setSpringLoadProgress(
            _busTargetKey,
            (elapsed / totalMs).clamp(0.0, 1.0),
          );
        },
      );
    }
    _springTimer = Timer(_springLoadHoverDelay, () {
      _cancelSpringTimer();
      if (!mounted || !_wasHovered) return;
      final target = _pickRaiseTarget();
      if (target == null) return;
      _springFired = true;
      final activate = widget.onActivateWindow;
      if (activate != null) {
        activate(target.id);
      } else {
        widget.services.activateWindow(target.id);
      }
    });
  }

  Future<void> _openTargets(List<String> allTargets) async {
    final targets = DockMimeDrop.filterAcceptedTargetsSync(
      _effectiveAppId,
      allTargets,
    );
    if (targets.isEmpty) return;
    final launched = await DockDropExecResolver.openTargetsWithApp(
      appId: _effectiveAppId,
      targets: targets,
    );
    if (!launched) return;
    KitHaptics.click();
    emitDockDropToast(
      title: DockDropCopy.openedWithApp(
        appName: widget.appName,
        count: targets.length,
        zh: widget.zh,
      ),
      icon: 'file',
      tone: 'accent',
    );
  }

  Future<void> _handleDrop(ApplicationDrop drop) async {
    _cancelSpringTimer();
    _cancelVisualTimer();
    _wasHovered = false;
    _deferredVisual = false;
    _springFired = false;
    final allTargets = DockDropUriParser.extractOpenableTargets(
      urisFromApplicationDrop(drop),
    );
    await _openTargets(allTargets);
  }

  @override
  Widget build(BuildContext context) {
    final duration = KitMotion.duration(context, KitMotion.tap);
    return ListenableBuilder(
      listenable: _dragListenable,
      builder: (context, _) {
        final offered = ref.read(denialBridgeProvider).shellDrops.drag.value?.mimeTypes;
        final canHover = offered != null &&
            DockMimeDrop.acceptsHoverOfferSync(_effectiveAppId, offered);
        final immediateVisual = offered != null &&
            DockMimeDrop.acceptsImmediateHoverVisualSync(_effectiveAppId, offered);
        return ApplicationDropTarget(
          mimeTypes: canHover ? dockUriDropMimeTypes : const <String>[],
          onDrop: (drop) => unawaited(_handleDrop(drop)),
          builder: (context, rawHovered) {
            final hovered = (canHover && rawHovered) || _busHovered;
            _syncSpringHover(
              hovered,
              immediateVisual: immediateVisual || _busHovered,
            );
            final showVeil = widget.internalFileHovered ||
                _busHovered ||
                (hovered && (immediateVisual || _deferredVisual));
            // Authentic macOS Dock app drop target feedback: zero blue neon
            // border, zero artificial scale pop, only a restrained in-place
            // darkening veil on compatible apps while Wave magnification
            // handles natural icon sizing.
            return AnimatedContainer(
              key: _busKey,
              duration: duration,
              curve: KitMotion.outCubic,
              foregroundDecoration: showVeil
                  ? BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: const Color(0x3D000000),
                    )
                  : const BoxDecoration(),
              child: widget.child,
            );
          },
        );
      },
    );
  }
}

/// Wayland external file drop target wrapping the Dock Trash icon.
///
/// Moves all dropped local files into XDG Trash via [DockExtras.trashPath],
/// refreshes the Trash watcher immediately, and emits a Toast confirmation.
class DockTrashDropTarget extends StatefulWidget {
  const DockTrashDropTarget({
    required this.zh,
    required this.child,
    this.onTrashed,
    super.key,
  });

  final bool zh;
  final Future<void> Function()? onTrashed;
  final Widget child;

  @override
  State<DockTrashDropTarget> createState() => _DockTrashDropTargetState();
}

class _DockTrashDropTargetState extends State<DockTrashDropTarget> {
  final GlobalKey _busKey = GlobalKey(debugLabel: 'dock_trash_bus_drop');
  bool _busHovered = false;

  String get _busTargetKey => 'dock.trash:${identityHashCode(this)}';

  @override
  void initState() {
    super.initState();
    shellCrossSurfaceDragBus.addListener(_onBusChanged);
    shellCrossSurfaceDragBus.registerTarget(
      _busTargetKey,
      ShellCrossSurfaceDropTarget(
        surfaceId: 'dock.trash',
        zone: 'trash',
        priority: 30,
        accepts: (payload) =>
            (payload.kind == ShellDragPayloadKind.file ||
                payload.kind == ShellDragPayloadKind.dockFile) &&
            payload.filePaths.isNotEmpty,
        hitTest: (pos, payload) {
          final rect = kitSceneRect(_busKey);
          if (rect == null || !rect.inflate(6).contains(Offset(pos.dx, pos.dy))) {
            return null;
          }
          return const ShellDropHover(
            targetSurfaceId: 'dock.trash',
            targetZone: 'trash',
            action: ShellDropAction.trash,
          );
        },
        onDrop: (payload, _) => unawaited(_trashPaths(payload.filePaths)),
      ),
    );
  }

  @override
  void dispose() {
    shellCrossSurfaceDragBus.removeListener(_onBusChanged);
    shellCrossSurfaceDragBus.unregisterTarget(_busTargetKey);
    super.dispose();
  }

  void _onBusChanged() {
    final next = shellCrossSurfaceDragBus.hover?.targetSurfaceId == 'dock.trash';
    if (next == _busHovered) return;
    _busHovered = next;
    if (mounted) setState(() {});
  }

  Future<void> _trashPaths(List<String> paths) async {
    if (paths.isEmpty) return;
    var moved = 0;
    for (final path in paths) {
      if (await DockExtras.trashPath(path)) moved++;
    }
    if (moved <= 0) return;
    KitHaptics.click();
    await widget.onTrashed?.call();
    unawaited(shellDesktopFilesService.refresh());
    emitDockDropToast(
      title: DockDropCopy.movedToTrash(count: moved, zh: widget.zh),
      icon: 'trash',
      tone: 'neutral',
    );
  }

  Future<void> _handleDrop(ApplicationDrop drop) async {
    final paths = DockDropUriParser.extractLocalFilePaths(
      urisFromApplicationDrop(drop),
    );
    await _trashPaths(paths);
  }

  @override
  Widget build(BuildContext context) {
    final duration = KitMotion.duration(context, KitMotion.tap);
    return ApplicationDropTarget(
      mimeTypes: dockUriDropMimeTypes,
      onDrop: (drop) => unawaited(_handleDrop(drop)),
      builder: (context, hovered) {
        final active = hovered || _busHovered;
        return AnimatedContainer(
          key: _busKey,
          duration: duration,
          curve: KitMotion.outCubic,
          foregroundDecoration: active
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: const Color(0x3D000000),
                )
              : const BoxDecoration(),
          child: widget.child,
        );
      },
    );
  }
}

/// Dedicated Wayland external file drop target for a pinned Dock folder.
///
/// - Hovering external files directly over the center of the folder for 500ms
///   triggers spring-loaded opening of its [DockStackView] via
///   [onSpringLoadOpen].
/// - Dropping files directly onto the folder copies (or moves when Shift is
///   held) them safely into [DockFolder.path] without overwriting or pinning
///   them separately, then refreshes the stack and shows a Toast.
/// - Outer main-axis edges ([insetRatio]) remain clear so hovering between
///   folders yields smoothly to the right-zone parting gap.
class DockFolderDropTarget extends StatefulWidget {
  const DockFolderDropTarget({
    required this.folder,
    required this.zh,
    required this.child,
    this.vertical = false,
    this.insetRatio = 0.25,
    this.externalHoveredOverride,
    this.handleOwnDropTarget = true,
    this.onSpringLoadOpen,
    this.onSpringLoadClose,
    this.onFilesTransferred,
    this.onExternalHoverChanged,
    super.key,
  });

  final DockFolder folder;
  final bool zh;
  final bool vertical;
  final double insetRatio;
  final bool? externalHoveredOverride;
  final bool handleOwnDropTarget;
  final VoidCallback? onSpringLoadOpen;
  final VoidCallback? onSpringLoadClose;
  final Future<void> Function()? onFilesTransferred;
  final ValueChanged<bool>? onExternalHoverChanged;
  final Widget child;

  @override
  State<DockFolderDropTarget> createState() => _DockFolderDropTargetState();
}

class _DockFolderDropTargetState extends State<DockFolderDropTarget> {
  final GlobalKey _busKey = GlobalKey(debugLabel: 'dock_folder_bus_drop');
  Timer? _springTimer;
  bool _wasHovered = false;
  bool _visualHovered = false;
  bool _springFired = false;
  bool _busHovered = false;

  String get _busTargetKey =>
      'dock.folder:${widget.folder.path}:${identityHashCode(this)}';

  @override
  void initState() {
    super.initState();
    shellCrossSurfaceDragBus.addListener(_onBusChanged);
    _registerBusTarget();
  }

  @override
  void didUpdateWidget(covariant DockFolderDropTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.folder.path != widget.folder.path) {
      shellCrossSurfaceDragBus.unregisterTarget(
        'dock.folder:${oldWidget.folder.path}:${identityHashCode(this)}',
      );
      _registerBusTarget();
    }
  }

  @override
  void dispose() {
    shellCrossSurfaceDragBus.removeListener(_onBusChanged);
    shellCrossSurfaceDragBus.unregisterTarget(_busTargetKey);
    _cancelSpringTimer();
    super.dispose();
  }

  void _registerBusTarget() {
    shellCrossSurfaceDragBus.registerTarget(
      _busTargetKey,
      ShellCrossSurfaceDropTarget(
        surfaceId: 'dock.folder',
        zone: widget.folder.path,
        priority: 28,
        accepts: (payload) {
          if (payload.kind != ShellDragPayloadKind.file &&
              payload.kind != ShellDragPayloadKind.dockFile) {
            return false;
          }
          final paths = payload.filePaths;
          return paths.isNotEmpty && !paths.contains(widget.folder.path);
        },
        hitTest: (pos, payload) {
          final rect = kitSceneRect(_busKey);
          if (rect == null || !rect.inflate(4).contains(Offset(pos.dx, pos.dy))) {
            return null;
          }
          return ShellDropHover(
            targetSurfaceId: 'dock.folder',
            targetZone: widget.folder.path,
            action: ShellDropAction.copy,
            actionLabel: widget.zh
                ? '拷贝到 ${widget.folder.label}'
                : 'Copy to ${widget.folder.label}',
          );
        },
        onDrop: (payload, _) => unawaited(_transferPaths(payload.filePaths)),
      ),
    );
  }

  void _onBusChanged() {
    final hover = shellCrossSurfaceDragBus.hover;
    final next =
        hover != null &&
        hover.targetSurfaceId == 'dock.folder' &&
        hover.targetZone == widget.folder.path;
    if (next == _busHovered) return;
    _busHovered = next;
    _syncHover(next);
    if (mounted) setState(() {});
  }

  void _cancelSpringTimer() {
    _springTimer?.cancel();
    _springTimer = null;
  }

  void _syncHover(bool hovered) {
    if (hovered == _wasHovered) return;
    _wasHovered = hovered;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_visualHovered != _wasHovered) {
        setState(() => _visualHovered = _wasHovered);
      }
      widget.onExternalHoverChanged?.call(_wasHovered);
    });
    if (!hovered) {
      _cancelSpringTimer();
      if (_springFired) {
        _springFired = false;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_wasHovered) widget.onSpringLoadClose?.call();
        });
      }
      return;
    }
    if (_springFired) return;
    _cancelSpringTimer();
    _springTimer = Timer(_springLoadHoverDelay, () {
      _springTimer = null;
      if (!mounted || !_wasHovered) return;
      _springFired = true;
      widget.onSpringLoadOpen?.call();
    });
  }

  Future<void> _transferPaths(List<String> paths) async {
    if (paths.isEmpty) return;
    final move = HardwareKeyboard.instance.isShiftPressed;
    final count = await DockFolderTransfer.transferIntoFolder(
      sourcePaths: paths,
      targetDir: widget.folder.path,
      move: move,
    );
    if (count <= 0) return;
    KitHaptics.click();
    await widget.onFilesTransferred?.call();
    if (move) unawaited(shellDesktopFilesService.refresh());
    emitDockDropToast(
      title: DockDropCopy.copiedToFolder(
        count: count,
        folderName: widget.folder.label,
        move: move,
        zh: widget.zh,
      ),
      icon: 'folder',
      tone: 'accent',
    );
  }

  Future<void> _handleDrop(ApplicationDrop drop) async {
    _cancelSpringTimer();
    _wasHovered = false;
    _springFired = false;
    if (mounted) {
      setState(() => _visualHovered = false);
      widget.onExternalHoverChanged?.call(false);
    }
    final paths = DockDropUriParser.extractLocalFilePaths(
      urisFromApplicationDrop(drop),
    );
    await _transferPaths(paths);
  }

  @override
  Widget build(BuildContext context) {
    final duration = KitMotion.duration(context, KitMotion.tap);
    final showVeil =
        _busHovered || (widget.externalHoveredOverride ?? _visualHovered);
    final body = AnimatedContainer(
      key: _busKey,
      duration: duration,
      curve: KitMotion.outCubic,
      foregroundDecoration: showVeil
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: const Color(0x3D000000),
            )
          : const BoxDecoration(),
      child: widget.child,
    );
    if (!widget.handleOwnDropTarget) {
      return body;
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final mainExtent = widget.vertical
            ? constraints.maxHeight
            : constraints.maxWidth;
        final inset = mainExtent.isFinite
            ? (mainExtent * widget.insetRatio).clamp(0.0, 12.0)
            : 0.0;
        return Stack(
          fit: StackFit.passthrough,
          clipBehavior: Clip.none,
          children: <Widget>[
            body,
            Positioned(
              left: widget.vertical ? 0 : inset,
              right: widget.vertical ? 0 : inset,
              top: widget.vertical ? inset : 0,
              bottom: widget.vertical ? inset : 0,
              child: ApplicationDropTarget(
                mimeTypes: dockUriDropMimeTypes,
                onDrop: (drop) => unawaited(_handleDrop(drop)),
                builder: (context, hovered) {
                  _syncHover(hovered);
                  return const SizedBox.expand();
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
