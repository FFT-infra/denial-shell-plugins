import 'dart:async';

import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/drops.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart' show denialBridgeProvider;
import 'package:denial_flutter_sdk/theme.dart';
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

List<Uri> urisFromApplicationDrop(ApplicationDrop drop) {
  if (drop.mimeType == 'text/uri-list') {
    final direct = drop.uris;
    if (direct.isNotEmpty) return direct;
  }
  return DockDropUriParser.parsePayload(drop.text);
}

void emitDockDropToast({
  required String title,
  required String icon,
  String tone = 'neutral',
}) {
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
    super.key,
  });

  final String appId;
  final String? launchId;
  final String appName;
  final List<ApplicationWindow> windows;
  final ShellServices services;
  final bool zh;
  final ValueChanged<int>? onActivateWindow;
  final Widget child;

  @override
  ConsumerState<DockAppDropTarget> createState() => _DockAppDropTargetState();
}

class _DockAppDropTargetState extends ConsumerState<DockAppDropTarget> {
  late final Listenable _dragListenable;
  Timer? _springTimer;
  bool _wasHovered = false;
  bool _springFired = false;

  String get _effectiveAppId => widget.launchId ?? widget.appId;

  @override
  void initState() {
    super.initState();
    _dragListenable = ref.read(denialBridgeProvider).shellDrops.drag;
  }

  @override
  void dispose() {
    _cancelSpringTimer();
    super.dispose();
  }

  void _cancelSpringTimer() {
    _springTimer?.cancel();
    _springTimer = null;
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

  void _syncSpringHover(bool hovered) {
    if (hovered == _wasHovered) return;
    _wasHovered = hovered;
    if (!hovered) {
      _springFired = false;
      _cancelSpringTimer();
      return;
    }
    if (_springFired || widget.windows.isEmpty) return;
    _cancelSpringTimer();
    _springTimer = Timer(_springLoadHoverDelay, () {
      _springTimer = null;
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

  Future<void> _handleDrop(ApplicationDrop drop) async {
    _cancelSpringTimer();
    _wasHovered = false;
    _springFired = false;
    final allTargets = DockDropUriParser.extractOpenableTargets(
      urisFromApplicationDrop(drop),
    );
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

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    final reduced = KitMotion.reduced(context);
    return ListenableBuilder(
      listenable: _dragListenable,
      builder: (context, _) {
        final offered = ref.read(denialBridgeProvider).shellDrops.drag.value?.mimeTypes;
        final canHover = offered == null
            ? true
            : DockMimeDrop.acceptsOfferedDragSync(_effectiveAppId, offered);
        return ApplicationDropTarget(
          mimeTypes: canHover ? dockUriDropMimeTypes : const <String>[],
          onDrop: (drop) => unawaited(_handleDrop(drop)),
          builder: (context, rawHovered) {
            final hovered = canHover && rawHovered;
            _syncSpringHover(hovered);
            return AnimatedScale(
              scale: hovered && !reduced ? 1.06 : 1.0,
              duration: KitMotion.duration(context, KitMotion.tap),
              curve: KitMotion.outCubic,
              child: DecoratedBox(
                decoration: hovered
                    ? BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: accent, width: 2),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: accent.withValues(alpha: 0.34),
                            blurRadius: 12,
                            spreadRadius: 1,
                          ),
                        ],
                      )
                    : const BoxDecoration(),
                child: widget.child,
              ),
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
class DockTrashDropTarget extends StatelessWidget {
  const DockTrashDropTarget({
    required this.zh,
    required this.child,
    this.onTrashed,
    super.key,
  });

  final bool zh;
  final Future<void> Function()? onTrashed;
  final Widget child;

  Future<void> _handleDrop(ApplicationDrop drop) async {
    final paths = DockDropUriParser.extractLocalFilePaths(
      urisFromApplicationDrop(drop),
    );
    if (paths.isEmpty) return;
    var moved = 0;
    for (final path in paths) {
      if (await DockExtras.trashPath(path)) moved++;
    }
    if (moved <= 0) return;
    await onTrashed?.call();
    emitDockDropToast(
      title: DockDropCopy.movedToTrash(count: moved, zh: zh),
      icon: 'trash',
      tone: 'neutral',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    final reduced = KitMotion.reduced(context);
    return ApplicationDropTarget(
      mimeTypes: dockUriDropMimeTypes,
      onDrop: (drop) => unawaited(_handleDrop(drop)),
      builder: (context, hovered) {
        return AnimatedScale(
          scale: hovered && !reduced ? 1.12 : 1.0,
          duration: KitMotion.duration(context, KitMotion.tap),
          curve: KitMotion.outCubic,
          child: DecoratedBox(
            decoration: hovered
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: accent, width: 2),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: accent.withValues(alpha: 0.40),
                        blurRadius: 14,
                        spreadRadius: 1.5,
                      ),
                    ],
                  )
                : const BoxDecoration(),
            child: child,
          ),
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
    this.insetRatio = 0.16,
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
  final VoidCallback? onSpringLoadOpen;
  final VoidCallback? onSpringLoadClose;
  final Future<void> Function()? onFilesTransferred;
  final ValueChanged<bool>? onExternalHoverChanged;
  final Widget child;

  @override
  State<DockFolderDropTarget> createState() => _DockFolderDropTargetState();
}

class _DockFolderDropTargetState extends State<DockFolderDropTarget> {
  Timer? _springTimer;
  bool _wasHovered = false;
  bool _visualHovered = false;
  bool _springFired = false;

  @override
  void dispose() {
    _cancelSpringTimer();
    super.dispose();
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
    if (paths.isEmpty) return;
    final move = HardwareKeyboard.instance.isShiftPressed;
    final count = await DockFolderTransfer.transferIntoFolder(
      sourcePaths: paths,
      targetDir: widget.folder.path,
      move: move,
    );
    if (count <= 0) return;
    await widget.onFilesTransferred?.call();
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

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    final reduced = KitMotion.reduced(context);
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
            AnimatedScale(
              scale: _visualHovered && !reduced ? 1.06 : 1.0,
              duration: KitMotion.duration(context, KitMotion.tap),
              curve: KitMotion.outCubic,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: _visualHovered
                    ? BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: accent, width: 2),
                        color: accent.withValues(alpha: 0.12),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: accent.withValues(alpha: 0.30),
                            blurRadius: 12,
                            spreadRadius: 1,
                          ),
                        ],
                      )
                    : const BoxDecoration(),
                child: widget.child,
              ),
            ),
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
