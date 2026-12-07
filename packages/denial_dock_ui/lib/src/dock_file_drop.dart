import 'dart:async';

import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/drops.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/shell_action_envelope.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dock_drop_logic.dart';
import 'dock_extras.dart';
import 'dock_preferences.dart';

const List<String> _uriDropMimeTypes = <String>[
  'text/uri-list',
  'text/plain',
];

const Duration _springLoadHoverDelay = Duration(milliseconds: 500);

List<Uri> _urisFromDrop(ApplicationDrop drop) {
  if (drop.mimeType == 'text/uri-list') {
    final direct = drop.uris;
    if (direct.isNotEmpty) return direct;
  }
  return DockDropUriParser.parsePayload(drop.text);
}

void _emitDockDropToast({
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
/// - Shows a crisp accent drop halo and subtle `1.06x` scale while hovered.
/// - Runs a `500ms` spring-loaded hover timer to raise/restore an existing
///   window of the application so the user can drop straight into it.
/// - On drop, expands the app's `.desktop` `Exec=` entry via `runDetached`
///   (falling back cleanly to `gio open`) and displays a Toast confirmation.
class DockAppDropTarget extends StatefulWidget {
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
  State<DockAppDropTarget> createState() => _DockAppDropTargetState();
}

class _DockAppDropTargetState extends State<DockAppDropTarget> {
  Timer? _springTimer;
  bool _wasHovered = false;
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
    final targets = DockDropUriParser.extractOpenableTargets(
      _urisFromDrop(drop),
    );
    if (targets.isEmpty) return;
    final launched = await DockDropExecResolver.openTargetsWithApp(
      appId: widget.launchId ?? widget.appId,
      targets: targets,
    );
    if (!launched) return;
    _emitDockDropToast(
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
    return ApplicationDropTarget(
      mimeTypes: _uriDropMimeTypes,
      onDrop: (drop) => unawaited(_handleDrop(drop)),
      builder: (context, hovered) {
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
    final paths = DockDropUriParser.extractLocalFilePaths(_urisFromDrop(drop));
    if (paths.isEmpty) return;
    var moved = 0;
    for (final path in paths) {
      if (await DockExtras.trashPath(path)) moved++;
    }
    if (moved <= 0) return;
    await onTrashed?.call();
    _emitDockDropToast(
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
      mimeTypes: _uriDropMimeTypes,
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

/// Wayland external file/folder drop target for the Dock trailing / folder zone
/// and open capsule surface.
///
/// Pins dropped local directories as [DockFolder] stacks and local files as
/// [DockFile] shortcuts via [dockSettingsProvider] with duplicate protection.
class DockPinDropTarget extends ConsumerWidget {
  const DockPinDropTarget({
    required this.zh,
    required this.child,
    this.borderRadius = 14,
    super.key,
  });

  final bool zh;
  final double borderRadius;
  final Widget child;

  Future<void> _handleDrop(WidgetRef ref, ApplicationDrop drop) async {
    final paths = DockDropUriParser.extractLocalFilePaths(_urisFromDrop(drop));
    if (paths.isEmpty) return;
    final settings = ref.read(dockSettingsProvider).value ?? DockSettings.defaults;
    if (settings.lockItems) return;
    final plan = DockPinDropPlanner.planPins(
      paths: paths,
      existingFolders: settings.folders,
      existingFiles: settings.files,
      labelFor: (path) => folderLabel(path, homeLabel: zh ? '主目录' : 'Home'),
    );
    if (plan.isEmpty) return;
    final controller = ref.read(dockSettingsProvider.notifier);
    for (final folder in plan.foldersToAdd) {
      await controller.addFolder(folder);
    }
    for (final file in plan.filesToAdd) {
      await controller.addFile(file);
    }
    _emitDockDropToast(
      title: DockDropCopy.pinnedItems(
        folders: plan.foldersToAdd.length,
        files: plan.filesToAdd.length,
        zh: zh,
      ),
      icon: plan.foldersToAdd.isNotEmpty ? 'folder' : 'file',
      tone: 'accent',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    return ApplicationDropTarget(
      mimeTypes: _uriDropMimeTypes,
      onDrop: (drop) => unawaited(_handleDrop(ref, drop)),
      builder: (context, hovered) {
        return DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: hovered
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(borderRadius),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.90),
                    width: 2,
                  ),
                  color: accent.withValues(alpha: 0.12),
                )
              : const BoxDecoration(),
          child: child,
        );
      },
    );
  }
}
