import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:denial_design/kit_layer.dart'
    show closeKitPanel, kitOpenPanel, kitOverlayRect;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/shell_ui_sounds.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kPrimaryButton, kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dock_look_style.dart';
import 'dock_debug.dart';
import 'dock_extras.dart';
import 'dock_file_drop.dart';
import 'dock_icon.dart';
import 'dock_mac_icons.dart';
import 'dock_pile.dart';
import 'dock_menu.dart';
import 'dock_mime_icons.dart';
import 'dock_settings.dart';
import 'dock_stack_files.dart'
    show DockDownloadProgress, DockStackEntry, DockStackFiles;
import 'dock_stack_thumbs.dart';
import 'dock_stack_view.dart';
import 'dock_stack_watch.dart';
import 'dock_trash_watch.dart';

typedef DockAccessoryMenuBuilder = List<Widget> Function(
  BuildContext context,
  VoidCallback close,
);

/// A folder shortcut or the trash can at the accessory end of the dock. Both
/// share the same frame: a tinted tile, hover magnification supplied by the
/// parent, a right-click menu, and a long press that opens that menu on touch.
class DockAccessoryItem extends StatefulWidget {
  const DockAccessoryItem({
    required this.label,
    required this.icon,
    required this.size,
    required this.lift,
    required this.position,
    required this.onTap,
    required this.menuBuilder,
    required this.onOverlayChanged,
    required this.monitorBounds,
    this.badge = 0,
    this.glyph,
    this.fill,
    this.download,
    this.face,
    this.touchLongPressMs = DockSettings.defaultTouchLongPressMs,
    super.key,
  });

  final String label;
  final IconData icon;

  /// Drawn instead of [icon] when given, so a folder can show the newest file
  /// in it the way a macOS Stack does.
  final Widget? glyph;

  /// Painted behind [glyph] and clipped to the tile: a folder's newest file
  /// fills the tile instead of sitting in a circle inside it.
  final Widget? fill;

  /// Replaces the tinted tile with the caller's own artwork — the macOS-style
  /// stack, trash can or Launchpad grid. The press, menu and badge wiring
  /// around it stays the same.
  final Widget Function(bool pressed)? face;

  /// A transfer running into this folder, drawn as a bar along the tile's
  /// bottom edge.
  final DockDownloadProgress? download;
  final double size;
  final double lift;
  final DockPosition position;
  final VoidCallback onTap;
  final DockAccessoryMenuBuilder menuBuilder;
  final ValueChanged<bool> onOverlayChanged;
  final Rect monitorBounds;

  /// A small count drawn on the tile corner; zero hides it.
  final int badge;
  final int touchLongPressMs;

  @override
  State<DockAccessoryItem> createState() => _DockAccessoryItemState();
}

class _DockAccessoryItemState extends State<DockAccessoryItem> {
  final OverlayPortalController _portal = OverlayPortalController();
  bool _menuOpen = false;
  bool _pressed = false;
  Timer? _longPressTimer;
  Offset? _downPosition;

  StreamSubscription<List<String>>? _debug;

  @override
  void initState() {
    super.initState();
    _debug = DockDebug.commands.listen((words) {
      if (!mounted) return;
      if (words.first == 'close') return _closeMenu();
      if (words.first == 'menu' &&
          words.length > 1 &&
          widget.label.toLowerCase().contains(words[1])) {
        _openMenu();
      }
    });
  }

  @override
  void dispose() {
    unawaited(_debug?.cancel());
    _longPressTimer?.cancel();
    if (_menuOpen) widget.onOverlayChanged(false);
    super.dispose();
  }

  void _pressDown() {
    if (!_pressed) setState(() => _pressed = true);
  }

  void _pressUp() {
    if (!_pressed) return;
    setState(() => _pressed = false);
  }

  void _openMenu() {
    if (_menuOpen) return;
    setState(() => _menuOpen = true);
    if (!_portal.isShowing) _portal.show();
    widget.onOverlayChanged(true);
  }

  void _closeMenu() {
    if (!_menuOpen) return;
    setState(() => _menuOpen = false);
    _portal.hide();
    widget.onOverlayChanged(false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _portal,
      overlayChildBuilder: (context, layout) =>
          _menuOpen ? _buildMenu(context, layout) : const SizedBox.shrink(),
      child: Transform.translate(
        offset: switch (widget.position) {
          DockPosition.bottom => Offset(0, -widget.lift),
          DockPosition.top => Offset(0, widget.lift),
          DockPosition.left => Offset(widget.lift, 0),
          DockPosition.right => Offset(-widget.lift, 0),
        },
        child: Semantics(
          label: widget.label,
          button: true,
          child: Listener(
            onPointerDown: (event) {
              _downPosition = event.position;
              if (event.buttons == kPrimaryButton) _pressDown();
              if (event.kind != PointerDeviceKind.mouse &&
                  event.buttons == kPrimaryButton) {
                _longPressTimer?.cancel();
                _longPressTimer = Timer(
                  Duration(milliseconds: widget.touchLongPressMs),
                  () {
                    _longPressTimer = null;
                    if (mounted) _openMenu();
                  },
                );
              }
            },
            onPointerMove: (event) {
              if (_longPressTimer != null &&
                  _downPosition != null &&
                  (event.position - _downPosition!).distance > 6) {
                _longPressTimer?.cancel();
                _longPressTimer = null;
              }
            },
            onPointerUp: (_) {
              _pressUp();
              _longPressTimer?.cancel();
              _longPressTimer = null;
              _downPosition = null;
            },
            onPointerCancel: (_) {
              _pressUp();
              _longPressTimer?.cancel();
              _longPressTimer = null;
              _downPosition = null;
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (_menuOpen) {
                  _closeMenu();
                  return;
                }
                widget.onTap();
              },
              onSecondaryTapDown: (_) {
                if (!_menuOpen) _openMenu();
              },
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: () {
                      final face = DockIcon.maybeWrap(
                        context,
                        widget.face?.call(_pressed) ??
                            DockTile(
                              size: widget.size,
                              accent: theme.kitAccent,
                              fill: widget.fill,
                              pressed: _pressed,
                              // A full-bleed picture is the item's face; drawing
                              // the type icon over it would be two icons in one
                              // tile.
                              child: widget.fill != null
                                  ? const SizedBox.shrink()
                                  : widget.glyph ??
                                        Icon(
                                          widget.icon,
                                          size: widget.size * 0.46,
                                          color: theme.kitAccent,
                                        ),
                            ),
                      );
                      return _menuOpen
                          ? ColorFiltered(
                              colorFilter: const ColorFilter.mode(
                                Color(0x38000000),
                                BlendMode.srcATop,
                              ),
                              child: face,
                            )
                          : face;
                    }(),
                  ),
                  if (widget.download case final download?)
                    Positioned(
                      left: widget.size * 0.18,
                      right: widget.size * 0.18,
                      bottom: widget.size * 0.14,
                      child: _DownloadBar(
                        download: download,
                        color: theme.colors.background,
                        track: theme.colors.background.withValues(alpha: 0.3),
                      ),
                    ),
                  if (widget.badge > 0)
                    Positioned(
                      top: widget.size * 0.04,
                      right: widget.size * 0.04,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(
                            kitStyle.value.corner(7),
                          ),
                          color: theme.kitAccent,
                        ),
                        child: Text(
                          widget.badge > 99 ? '99+' : '${widget.badge}',
                          style: theme.text.systemBarCaption.inLook.copyWith(
                            color: theme.colors.background,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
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
    );
  }

  Widget _buildMenu(BuildContext context, OverlayChildLayoutInfo layout) {
    final theme = context.shellTheme;
    final anchor = MatrixUtils.transformRect(
      layout.childPaintTransform,
      Offset.zero & layout.childSize,
    );
    final scene = Offset.zero & layout.overlaySize;
    final output = widget.monitorBounds.intersect(scene);
    final bounds = output.isEmpty ? scene : output;
    final width = math.min(
      dockLookMetrics.menuWidth,
      math.max(0.0, bounds.width - 16),
    );
    final maxHeight = switch (widget.position) {
      DockPosition.bottom => math.max(0.0, anchor.top - bounds.top - 16),
      DockPosition.top => math.max(0.0, bounds.bottom - anchor.bottom - 16),
      DockPosition.left || DockPosition.right => math.max(0.0, bounds.height - 16),
    };
    if (width <= 0 || maxHeight <= 0) return const SizedBox.shrink();
    final placement = dockMenuAnchor(
      anchor: anchor,
      output: bounds,
      width: width,
      position: widget.position,
    );
    if (placement == null) return const SizedBox.shrink();
    return ShellInputRegion(
      debugLabel: 'Dock accessory menu',
      pointerPolicy: ShellPointerPolicy.fullScene,
      keyboardPolicy: ShellKeyboardPolicy.capture,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _closeMenu,
        },
        child: Focus(
          autofocus: true,
          child: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) {
                    if (event.buttons == kSecondaryMouseButton &&
                        anchor.contains(event.position)) {
                      return;
                    }
                    DockOverlayDismissTracker.record(event.position);
                    _closeMenu();
                  },
                  child: const ColoredBox(color: Color(0x00000000)),
                ),
              ),
              DockMenuLayer(
                anchor: placement,
                overlaySize: layout.overlaySize,
                child: DockMenuPanel(
                  radius: dockMenuRadius(context),
                  maxHeight: maxHeight,
                  tail: placement.tail,
                  tailAlignment: placement.tailAlignment,
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                            child: Text(
                              widget.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.text.systemBarCaption.inLook.copyWith(
                                color: theme.colors.textTertiary,
                              ),
                            ),
                          ),
                          ...widget.menuBuilder(context, _closeMenu),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A transfer's progress along the bottom of a stack icon.
///
/// A folder that reserves its final size shows a real fraction; a browser
/// download, which records no total anywhere, shows a short sweep instead of
/// a bar that would claim to know how far along it is.
class _DownloadBar extends StatefulWidget {
  const _DownloadBar({
    required this.download,
    required this.color,
    required this.track,
  });

  final DockDownloadProgress download;
  final Color color;
  final Color track;

  @override
  State<_DownloadBar> createState() => _DownloadBarState();
}

class _DownloadBarState extends State<_DownloadBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    // A loop: it keeps its rhythm and only the speed scales it.
    duration: KitMotion.now.scaled(KitMotion.sweep),
  );

  @override
  void initState() {
    super.initState();
    _syncSweep();
  }

  @override
  void didUpdateWidget(covariant _DownloadBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncSweep();
  }

  void _syncSweep() {
    if (widget.download.determinate) {
      if (_sweep.isAnimating) _sweep.stop();
    } else if (!_sweep.isAnimating) {
      _sweep.repeat();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 3,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(kitStyle.value.pill(3)),
        child: ColoredBox(
          color: widget.track,
          child: widget.download.determinate
              ? FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: widget.download.value,
                  child: ColoredBox(color: widget.color),
                )
              : AnimatedBuilder(
                  animation: _sweep,
                  builder: (context, _) => CustomPaint(
                    painter: _SweepPainter(
                      progress: _sweep.value,
                      color: widget.color,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// A short bar travelling left to right, for a transfer with no known total.
class _SweepPainter extends CustomPainter {
  const _SweepPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width * 0.35;
    final left = (size.width + width) * progress - width;
    canvas.drawRect(
      Rect.fromLTWH(left, 0, width, size.height),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _SweepPainter old) =>
      old.progress != progress || old.color != color;
}

/// The trash can. It counts its items when mounted, after emptying, and on a
/// slow poll, because the shell offers no trash-change event.
class DockTrashItem extends StatefulWidget {
  const DockTrashItem({
    required this.size,
    required this.lift,
    required this.position,
    required this.zh,
    required this.onOverlayChanged,
    required this.monitorBounds,
    required this.onOpenSettings,
    this.onFocusExistingTrash,
    this.onWillLaunchTrash,
    this.onRequestEmptyTrash,
    this.appearance = DockAppearance.macos,
    this.touchLongPressMs = DockSettings.defaultTouchLongPressMs,
    super.key,
  });

  final double size;
  final double lift;
  final DockPosition position;
  final bool zh;
  final ValueChanged<bool> onOverlayChanged;
  final Rect monitorBounds;
  final VoidCallback onOpenSettings;
  final bool Function()? onFocusExistingTrash;
  final VoidCallback? onWillLaunchTrash;
  final void Function(int count, Future<void> Function() onConfirm)?
      onRequestEmptyTrash;
  final DockAppearance appearance;
  final int touchLongPressMs;

  @override
  State<DockTrashItem> createState() => _DockTrashItemState();
}

class _DockTrashItemState extends State<DockTrashItem> {
  DockTrashWatcher? _trashWatcher;
  List<String>? _roots;
  int _count = 0;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _trashWatcher = DockTrashWatcher(
      resolveRoots: () => _trashRootsAsync(refresh: true),
      mountWatchDirs: defaultTrashMountWatchDirs(Platform.environment),
      onChange: () {
        if (!_disposed && mounted) unawaited(_refresh());
      },
    );
    unawaited(_initWatching());
    unawaited(DockExtras.defaultFileManagerId());
  }

  Future<void> _initWatching() async {
    if (!_disposed && mounted) await _refresh();
    await _trashWatcher?.start();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_trashWatcher?.dispose());
    _trashWatcher = null;
    super.dispose();
  }

  bool _refreshing = false;

  Future<List<String>> _trashRootsAsync({bool refresh = false}) async {
    if (!refresh) {
      final cached = _roots;
      if (cached != null) return cached;
    }
    final env = Platform.environment;
    final uid = await DockExtras.readUidAsync() ?? 1000;
    final mounts = await DockExtras.readMountPointsAsync();
    final roots = DockExtras.trashRoots(
      env: env,
      uid: uid,
      mountPoints: mounts,
    );
    _roots = roots;
    return roots;
  }

  List<DockTrashEntry> _trashEntries = const <DockTrashEntry>[];

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final roots = await _trashRootsAsync();
      final count = await DockExtras.countTrashAsync(roots);
      final entries = count > 0
          ? await DockExtras.listTrashEntries(roots, limit: 12)
          : const <DockTrashEntry>[];
      if (!mounted) return;
      if (count != _count || entries.length != _trashEntries.length) {
        setState(() {
          _count = count;
          _trashEntries = entries;
        });
      }
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _restoreEntry(DockTrashEntry entry) async {
    final restored = await DockExtras.restoreTrashEntry(entry);
    await _trashWatcher?.rescan();
    await _refresh();
    if (restored == null) return;
    emitDockDropToast(
      title: widget.zh ? '已放回原处: ${entry.name}' : 'Put back: ${entry.name}',
      icon: 'undo',
      tone: 'accent',
    );
  }

  String get _label => widget.zh ? '回收站' : 'Trash';

  bool _opening = false;
  DateTime? _lastLaunchAt;

  Future<void> _open() async {
    unawaited(_trashWatcher?.rescan());
    // macOS-style single-instance Trash: synchronously focus an already-open
    // Trash window across workspaces before launching a new one.
    if (widget.onFocusExistingTrash?.call() ?? false) return;
    // Debounce rapid repeated clicks while the first Trash window is spawning.
    final now = DateTime.now();
    if (_opening ||
        (_lastLaunchAt != null &&
            now.difference(_lastLaunchAt!) <
                const Duration(milliseconds: 1200))) {
      return;
    }
    _opening = true;
    _lastLaunchAt = now;
    widget.onWillLaunchTrash?.call();
    try {
      final opened = await DockExtras.openTrash();
      if (!opened) {
        final roots = await _trashRootsAsync();
        if (roots.isNotEmpty) {
          await DockExtras.openPath('${roots.first}/files');
        }
      }
    } finally {
      _opening = false;
    }
  }

  Future<void> _performEmpty() async {
    ShellUiSounds.play(ShellSoundCue.trashEmpty);
    await DockExtras.emptyTrash(await _trashRootsAsync());
    await _trashWatcher?.rescan();
    await _refresh();
  }

  Future<void> _onExternalDropTrashed() async {
    await _trashWatcher?.rescan();
    await _refresh();
  }

  void _requestEmpty(VoidCallback close) {
    if (_count == 0) return;
    close();
    final prompt = widget.onRequestEmptyTrash;
    if (prompt != null) {
      prompt(_count, _performEmpty);
      return;
    }
    unawaited(_performEmpty());
  }

  @override
  Widget build(BuildContext context) {
    final full = _count > 0;
    final mac = widget.appearance == DockAppearance.macos;
    return DockTrashDropTarget(
      zh: widget.zh,
      onTrashed: _onExternalDropTrashed,
      child: DockAccessoryItem(
        label: full ? '$_label ($_count)' : _label,
        icon: full ? Icons.delete_rounded : Icons.delete_outline_rounded,
        size: widget.size,
        lift: widget.lift,
        position: widget.position,
        // The macOS can shows its state in the artwork, so a count pill on top
        // of it would be a second, redundant badge.
        badge: mac ? 0 : _count,
        onTap: _open,
        onOverlayChanged: widget.onOverlayChanged,
        monitorBounds: widget.monitorBounds,
        touchLongPressMs: widget.touchLongPressMs,
        face: mac
            ? (pressed) =>
                  DockTrashIcon(size: widget.size, pressed: pressed, full: full)
            : null,
        menuBuilder: (context, close) => [
          DockMenuRow(
            icon: Icons.open_in_new,
            label: widget.zh ? '打开回收站' : 'Open Trash',
            onTap: () {
              close();
              _open();
            },
          ),
          if (_trashEntries.isNotEmpty)
            DockMenuSubmenuRow(
              icon: Icons.restore_from_trash_rounded,
              label: widget.zh ? '放回原处' : 'Put Back',
              submenu: (context) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final item in _trashEntries.take(8))
                    DockMenuRow(
                      icon: Icons.undo_rounded,
                      label: item.name,
                      onTap: () {
                        close();
                        unawaited(_restoreEntry(item));
                      },
                    ),
                ],
              ),
            ),
          Opacity(
            opacity: _count == 0 ? 0.45 : 1.0,
            child: DockMenuRow(
              icon: Icons.delete_forever_outlined,
              label: widget.zh ? '清倒废纸篓…' : 'Empty Trash…',
              onTap: _count == 0 ? () {} : () => _requestEmpty(close),
            ),
          ),
          DockMenuRow(
            icon: Icons.tune,
            label: widget.zh ? 'Dock 设置…' : 'Dock settings…',
            onTap: () {
              close();
              widget.onOpenSettings();
            },
          ),
        ],
      ),
    );
  }
}

/// Centered macOS 26 Tahoe confirmation alert for permanently emptying Trash.
class DockEmptyTrashDialog extends StatelessWidget {
  const DockEmptyTrashDialog({
    required this.zh,
    required this.onCancel,
    required this.onConfirm,
    super.key,
  });

  final bool zh;
  final VoidCallback onCancel;
  final Future<void> Function() onConfirm;

  void _confirmAndClose() {
    onCancel();
    unawaited(onConfirm());
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final colors = theme.colors;
    final accent = theme.kitAccent;
    final dark = theme.brightness == Brightness.dark;
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): onCancel,
        const SingleActivator(LogicalKeyboardKey.enter): _confirmAndClose,
        const SingleActivator(LogicalKeyboardKey.numpadEnter): _confirmAndClose,
      },
      child: Focus(
        autofocus: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const DockTrashIcon(size: 62, full: true),
              const SizedBox(height: 14),
              Text(
                zh
                    ? '确定要永久抹掉废纸篓中的项目吗？'
                    : 'Are you sure you want to permanently erase the items in the Trash?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  height: 1.32,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                zh ? '此操作无法撤销。' : "You can't undo this action.",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  height: 1.35,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _TrashAlertPillButton(
                      label: zh ? '取消' : 'Cancel',
                      background: dark
                          ? const Color(0x26ffffff)
                          : const Color(0x16000000),
                      foreground: colors.textPrimary,
                      fontWeight: FontWeight.w500,
                      focusRingColor: accent.withValues(alpha: 0.52),
                      onTap: onCancel,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _TrashAlertPillButton(
                      label: zh ? '清倒废纸篓' : 'Empty Trash',
                      background: accent,
                      foreground: const Color(0xffffffff),
                      fontWeight: FontWeight.w600,
                      onTap: _confirmAndClose,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrashAlertPillButton extends StatefulWidget {
  const _TrashAlertPillButton({
    required this.label,
    required this.background,
    required this.foreground,
    required this.fontWeight,
    required this.onTap,
    this.focusRingColor,
  });

  final String label;
  final Color background;
  final Color foreground;
  final FontWeight fontWeight;
  final Color? focusRingColor;
  final VoidCallback onTap;

  @override
  State<_TrashAlertPillButton> createState() => _TrashAlertPillButtonState();
}

class _TrashAlertPillButtonState extends State<_TrashAlertPillButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final overlayAlpha = _pressed ? 0.14 : (_hovered ? 0.08 : 0.0);
    final fill = overlayAlpha == 0
        ? widget.background
        : Color.alphaBlend(
            widget.foreground.withValues(alpha: overlayAlpha),
            widget.background,
          );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: widget.focusRingColor == null
              ? null
              : BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: widget.focusRingColor!, width: 2.5),
                ),
          child: Container(
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: widget.fontWeight,
                color: widget.foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A single file pinned to the dock: its own picture or type icon, opening in
/// whatever the system uses for that kind. macOS keeps a dragged-out file
/// beside the stacks, so the dock does the same.
class DockFileItem extends StatefulWidget {
  const DockFileItem({
    required this.file,
    required this.size,
    required this.lift,
    required this.position,
    required this.zh,
    required this.onOpen,
    required this.onReveal,
    required this.onRemove,
    required this.onOpenSettings,
    required this.onOverlayChanged,
    required this.monitorBounds,
    this.appearance = DockAppearance.macos,
    this.touchLongPressMs = DockSettings.defaultTouchLongPressMs,
    super.key,
  });

  final DockFile file;
  final double size;
  final double lift;
  final DockPosition position;
  final bool zh;
  final VoidCallback onOpen;
  final VoidCallback onReveal;
  final VoidCallback onRemove;
  final VoidCallback onOpenSettings;
  final ValueChanged<bool> onOverlayChanged;
  final Rect monitorBounds;
  final DockAppearance appearance;
  final int touchLongPressMs;

  @override
  State<DockFileItem> createState() => _DockFileItemState();
}

class _DockFileItemState extends State<DockFileItem> {
  String? _preview;

  @override
  void initState() {
    super.initState();
    _preview = DockStackThumbs.preview(widget.file.path);
    dockThumbsRevision.addListener(_onThumbs);
    unawaited(DockStackThumbs.request(<String>[widget.file.path]));
    unawaited(DockMimeIcons.request(<String>[widget.file.path]));
  }

  @override
  void didUpdateWidget(covariant DockFileItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file.path != widget.file.path) {
      _preview = DockStackThumbs.preview(widget.file.path);
      unawaited(DockStackThumbs.request(<String>[widget.file.path]));
      unawaited(DockMimeIcons.request(<String>[widget.file.path]));
    }
  }

  @override
  void dispose() {
    dockThumbsRevision.removeListener(_onThumbs);
    super.dispose();
  }

  void _onThumbs() {
    if (!mounted) return;
    final next = DockStackThumbs.preview(widget.file.path);
    if (next != _preview) setState(() => _preview = next);
  }

  @override
  Widget build(BuildContext context) {
    final extension = DockStackFiles.extensionOf(widget.file.path);
    final art = DockFileArt(
      path: widget.file.path,
      preview: _preview,
      icon: stackFileIcon(extension),
      color: stackFileColor(extension),
      size: widget.size,
    );
    return DockAccessoryItem(
      label: widget.file.label,
      icon: stackFileIcon(extension),
      size: widget.size,
      lift: widget.lift,
      position: widget.position,
      onTap: widget.onOpen,
      onOverlayChanged: widget.onOverlayChanged,
      monitorBounds: widget.monitorBounds,
      touchLongPressMs: widget.touchLongPressMs,
      // The macOS dock shows a pinned file as its own artwork; the Denial
      // look keeps the accent tile with the type glyph inside it.
      face: widget.appearance == DockAppearance.macos ? (pressed) => art : null,
      glyph: widget.appearance == DockAppearance.macos ? null : art,
      menuBuilder: (context, close) => [
        DockMenuRow(
          icon: Icons.open_in_new,
          label: widget.zh ? '打开' : 'Open',
          onTap: () {
            close();
            widget.onOpen();
          },
        ),
        DockMenuRow(
          icon: Icons.folder_open_outlined,
          label: widget.zh ? '在文件管理器中显示' : 'Show in Files',
          onTap: () {
            close();
            widget.onReveal();
          },
        ),
        DockMenuSeparator(),
        DockMenuSubmenuRow(
          icon: Icons.tune,
          label: widget.zh ? '选项' : 'Options',
          submenu: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DockMenuRow(
                icon: Icons.remove_circle_outline,
                label: widget.zh ? '从 Dock 中移除' : 'Remove from Dock',
                onTap: () {
                  close();
                  widget.onRemove();
                },
              ),
              DockMenuRow(
                icon: Icons.settings_outlined,
                label: widget.zh ? 'Dock 设置…' : 'Dock settings…',
                onTap: () {
                  close();
                  widget.onOpenSettings();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Maps a persisted icon name string onto a Material icon for custom Dock shortcuts.
IconData dockShortcutIcon(String iconName) => switch (iconName.trim()) {
  'link' || 'web' || 'globe' => Icons.public_rounded,
  'code' => Icons.code_rounded,
  'folder' => Icons.folder_open_rounded,
  'bolt' || 'script' => Icons.bolt_rounded,
  'play' => Icons.play_arrow_rounded,
  'settings' => Icons.tune_rounded,
  'music' => Icons.music_note_rounded,
  'screenshot' => Icons.screenshot_monitor_rounded,
  'search' => Icons.search_rounded,
  _ => Icons.terminal_rounded,
};

/// A user-defined command, script, or URL shortcut tile at the accessory end.
class DockCustomShortcutItem extends StatelessWidget {
  const DockCustomShortcutItem({
    required this.shortcut,
    required this.size,
    required this.lift,
    required this.position,
    required this.zh,
    required this.onRun,
    required this.onRemove,
    required this.onOpenSettings,
    required this.onOverlayChanged,
    required this.monitorBounds,
    this.appearance = DockAppearance.macos,
    this.touchLongPressMs = DockSettings.defaultTouchLongPressMs,
    super.key,
  });

  final DockCustomShortcut shortcut;
  final double size;
  final double lift;
  final DockPosition position;
  final bool zh;
  final VoidCallback onRun;
  final VoidCallback onRemove;
  final VoidCallback onOpenSettings;
  final ValueChanged<bool> onOverlayChanged;
  final Rect monitorBounds;
  final DockAppearance appearance;
  final int touchLongPressMs;

  @override
  Widget build(BuildContext context) {
    final icon = shortcut.isUrl && shortcut.iconName == 'terminal'
        ? Icons.public_rounded
        : dockShortcutIcon(shortcut.iconName);
    return DockAccessoryItem(
      label: shortcut.label,
      icon: icon,
      size: size,
      lift: lift,
      position: position,
      onTap: onRun,
      onOverlayChanged: onOverlayChanged,
      monitorBounds: monitorBounds,
      touchLongPressMs: touchLongPressMs,
      menuBuilder: (context, close) => <Widget>[
        DockMenuRow(
          icon: shortcut.isUrl ? Icons.open_in_new_rounded : Icons.play_arrow_rounded,
          label: shortcut.isUrl
              ? (zh ? '打开链接' : 'Open URL')
              : (zh ? '运行' : 'Run'),
          onTap: () {
            close();
            onRun();
          },
        ),
        const DockMenuSeparator(),
        DockMenuRow(
          icon: Icons.remove_circle_outline,
          label: zh ? '从 Dock 中移除' : 'Remove from Dock',
          onTap: () {
            close();
            onRemove();
          },
        ),
        DockMenuRow(
          icon: Icons.settings_outlined,
          label: zh ? 'Dock 设置…' : 'Dock settings…',
          onTap: () {
            close();
            onOpenSettings();
          },
        ),
      ],
    );
  }
}

/// A file's picture: its thumbnail, or the type glyph on a card when the file
/// has none. Clipped to the dock's tile radius so it reads as one item.
class DockFileArt extends StatelessWidget {
  const DockFileArt({
    required this.path,
    required this.preview,
    required this.icon,
    required this.color,
    required this.size,
    super.key,
  });

  final String path;
  final String? preview;
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final mimeIcon = preview == null ? DockMimeIcons.iconPathCached(path) : null;
    final glyph = Icon(icon, size: size * 0.52, color: color);
    final Widget fallback = DecoratedBox(
      decoration: BoxDecoration(
        color: theme.panelColor(theme.colors.surfaceContainerHigh),
        border: Border.all(color: theme.colors.hairline),
      ),
      child: Center(child: glyph),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: preview != null
          ? Image.file(
              File(preview!),
              width: size,
              height: size,
              fit: BoxFit.cover,
              cacheWidth: (size * 3).round(),
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => fallback,
            )
          : mimeIcon != null
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: theme.panelColor(theme.colors.surfaceContainerHigh),
                border: Border.all(color: theme.colors.hairline),
              ),
              child: Padding(
                padding: EdgeInsets.all(size * 0.14),
                child: Image.file(
                  File(mimeIcon),
                  fit: BoxFit.contain,
                  cacheWidth: (size * 2).round(),
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => Center(child: glyph),
                ),
              ),
            )
          : fallback,
    );
  }
}

/// A folder shortcut. Clicking fans the folder's contents out above the icon,
/// the way a macOS Stack does; the menu opens the folder in the file manager
/// or removes it from the dock.
class DockFolderItem extends StatefulWidget {
  const DockFolderItem({
    required this.folder,
    required this.size,
    required this.lift,
    required this.position,
    required this.zh,
    required this.onRemove,
    required this.onOverlayChanged,
    required this.monitorBounds,
    required this.onOpenSettings,
    required this.onSetView,
    required this.onSetSort,
    required this.onSetStacked,
    required this.onReorder,
    this.workArea,
    this.appearance = DockAppearance.macos,
    this.trashRect,
    this.touchLongPressMs = DockSettings.defaultTouchLongPressMs,
    this.touchHitSlop = DockSettings.defaultTouchHitSlop,
    this.touchEdgeSwipeThreshold = DockSettings.defaultTouchEdgeSwipeThreshold,
    this.showHiddenFiles = false,
    this.maxFanItems = DockSettings.defaultFolderMaxFanItems,
    this.maxGridColumns = DockSettings.defaultFolderGridColumns,
    this.springOpenTrigger,
    this.springCloseTrigger,
    this.refreshTrigger,
    this.externalDragActive,
    super.key,
  });

  final DockFolder folder;
  final double size;
  final double lift;
  final DockPosition position;
  final bool zh;
  final VoidCallback onRemove;
  final ValueChanged<bool> onOverlayChanged;
  final Rect monitorBounds;

  /// The output minus the system bar strip, which bounds the open fan.
  final Rect? workArea;

  /// Which icon language the stack draws itself in.
  final DockAppearance appearance;
  final VoidCallback onOpenSettings;
  final ValueChanged<DockStackMode> onSetView;
  final ValueChanged<DockStackSortMode> onSetSort;
  final ValueChanged<bool> onSetStacked;

  /// A dragged order from the open stack, in file names.
  final ValueChanged<List<String>> onReorder;

  /// The trash icon's rectangle in scene coordinates, so a row dragged out of
  /// the stack can be dropped on it. Null when the dock hides the trash, and
  /// then a drag reorders only.
  final Rect? trashRect;
  final int touchLongPressMs;
  final double touchHitSlop;
  final double touchEdgeSwipeThreshold;
  final bool showHiddenFiles;
  final int maxFanItems;
  final int maxGridColumns;
  final ValueListenable<int>? springOpenTrigger;
  final ValueListenable<int>? springCloseTrigger;
  final ValueListenable<int>? refreshTrigger;
  final ValueListenable<bool>? externalDragActive;

  @override
  State<DockFolderItem> createState() => _DockFolderItemState();
}

class _DockFolderItemState extends State<DockFolderItem> {
  static _DockFolderItemState? _activeStack;

  final OverlayPortalController _fan = OverlayPortalController();
  final GlobalKey<DockStackViewState> _stackKey =
      GlobalKey<DockStackViewState>();
  final ValueNotifier<double> _openProgress = ValueNotifier<double>(0.0);
  bool _fanOpen = false;
  bool _openedBySpring = false;
  List<DockStackEntry> _entries = const [];
  String? _preview;
  DockDownloadProgress? _download;
  Timer? _downloadPoll;
  DockStackWatch? _watch;

  StreamSubscription<List<String>>? _debug;

  /// A view asked for by a debug command, for this opening only.
  DockStackMode? _debugView;

  @override
  void initState() {
    super.initState();
    dockThumbsRevision.addListener(_onThumbs);
    kitOpenPanel.addListener(_onKitPanelOpened);
    widget.springOpenTrigger?.addListener(_onSpringOpen);
    widget.springCloseTrigger?.addListener(_onSpringClose);
    widget.refreshTrigger?.addListener(_onRefreshSignal);
    _scheduleRefresh();
    _debug = DockDebug.commands.listen((words) {
      if (!mounted) return;
      if (words.first == 'close') {
        _dismissAnimated();
        return;
      }
      if (words.first != 'folder' ||
          words.length < 2 ||
          !widget.folder.label.toLowerCase().contains(words[1])) {
        return;
      }
      final nextView = words.length > 2
          ? DockStackMode.values.asNameMap()[words[2]]
          : null;
      if (_fanOpen) {
        setState(() => _debugView = nextView);
        return;
      }
      _debugView = nextView;
      _toggleFan();
    });
  }

  void _onThumbs() {
    if (!mounted || _entries.isEmpty) return;
    final next = DockStackThumbs.preview(_entries.first.path);
    if (next != _preview) {
      setState(() => _preview = next);
    } else if (widget.folder.stacked) {
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant DockFolderItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.springOpenTrigger != widget.springOpenTrigger) {
      oldWidget.springOpenTrigger?.removeListener(_onSpringOpen);
      widget.springOpenTrigger?.addListener(_onSpringOpen);
    }
    if (oldWidget.springCloseTrigger != widget.springCloseTrigger) {
      oldWidget.springCloseTrigger?.removeListener(_onSpringClose);
      widget.springCloseTrigger?.addListener(_onSpringClose);
    }
    if (oldWidget.refreshTrigger != widget.refreshTrigger) {
      oldWidget.refreshTrigger?.removeListener(_onRefreshSignal);
      widget.refreshTrigger?.addListener(_onRefreshSignal);
    }
    if (oldWidget.folder.path != widget.folder.path) {
      _closeFan();
      _preview = null;
      _download = null;
      _scheduleRefresh();
      return;
    }
    // A sort or order change re-reads the listing whether or not the fan is
    // open: the icon's pile is drawn from the same list, and the sort menu
    // can be reached from the icon without ever opening the fan.
    if (oldWidget.folder.sort != widget.folder.sort ||
        oldWidget.showHiddenFiles != widget.showHiddenFiles ||
        !_sameOrder(oldWidget.folder.order, widget.folder.order)) {
      _reloadEntries();
    }
  }

  static bool _sameOrder(List<String> first, List<String> second) {
    if (first.length != second.length) return false;
    for (var i = 0; i < first.length; i++) {
      if (first[i] != second[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    if (identical(_activeStack, this)) _activeStack = null;
    kitOpenPanel.removeListener(_onKitPanelOpened);
    widget.springOpenTrigger?.removeListener(_onSpringOpen);
    widget.springCloseTrigger?.removeListener(_onSpringClose);
    widget.refreshTrigger?.removeListener(_onRefreshSignal);
    dockThumbsRevision.removeListener(_onThumbs);
    _downloadPoll?.cancel();
    unawaited(_debug?.cancel());
    _watch?.stop();
    _openProgress.dispose();
    if (_fanOpen) widget.onOverlayChanged(false);
    super.dispose();
  }

  void _onSpringOpen() {
    if (!mounted || _fanOpen) return;
    _openedBySpring = true;
    _toggleFan();
  }

  void _onSpringClose() {
    if (!mounted || !_fanOpen || !_openedBySpring) return;
    _dismissAnimated();
  }

  void _onRefreshSignal() {
    if (!mounted) return;
    unawaited(_reloadEntries());
  }

  /// Reads the icon's picture after the dock has painted: the walk is
  /// synchronous, and a large folder must not delay the first frame.
  void _scheduleRefresh() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refresh();
    });
  }

  void _requestPileThumbs(
    List<DockStackEntry> entries, {
    int maxCount = 12,
  }) {
    // Prewarm the leading slice only so opening large folders never queues
    // hundreds of stat/thumbnailer checks on frame 0.
    final slice = entries.take(maxCount);
    final paths = <String>[
      for (final e in slice)
        if (!e.isDirectory) e.path,
    ];
    if (paths.isNotEmpty) {
      unawaited(DockStackThumbs.request(paths));
      unawaited(DockMimeIcons.request(paths));
    }
  }

  /// Re-reads the folder for the icon and the download bar off the UI thread.
  Future<void> _refresh() async {
    final entries = await DockStackFiles.listAsync(
      widget.folder.path,
      sort: widget.folder.sort,
      order: widget.folder.order,
      includeHidden: widget.showHiddenFiles,
    );
    if (!mounted) return;
    _requestPileThumbs(entries);
    final preview = entries.isEmpty
        ? null
        : DockStackThumbs.preview(entries.first.path);
    final download = await DockStackFiles.progressAsync(entries);
    if (!mounted) return;
    // The stacked icon draws the newest few entries, so the list has to be
    // kept here too, not only when the fan opens. A card in the pile can
    // change while the first and last names stay put.
    final shown = math.min(DockPile.count, entries.length);
    final sameEntries =
        _entries.length == entries.length &&
        _samePaths(_entries, entries, shown);
    if (preview == _preview &&
        _sameDownload(download, _download) &&
        sameEntries) {
      return;
    }
    setState(() {
      _entries = entries;
      _preview = preview;
      _download = download;
    });
    _watchDownloads(download);
  }

  /// Whether the first [count] entries of both listings name the same files.
  static bool _samePaths(
    List<DockStackEntry> first,
    List<DockStackEntry> second,
    int count,
  ) {
    for (var i = 0; i < count; i++) {
      if (first[i].path != second[i].path) return false;
    }
    return true;
  }

  static bool _sameDownload(
    DockDownloadProgress? first,
    DockDownloadProgress? second,
  ) {
    if (first == null || second == null) return first == second;
    return first.files == second.files && first.fraction == second.fraction;
  }

  /// Polls while a transfer is live, because the shell reports no file change
  /// and a bar that never moves is worse than none. Stops as soon as the folder
  /// has no live download, so an idle dock does no work.
  void _watchDownloads(DockDownloadProgress? download) {
    if (download == null) {
      _downloadPoll?.cancel();
      _downloadPoll = null;
      return;
    }
    _downloadPoll ??= Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted) return;
      _refresh();
    });
  }

  /// Whether two folder listings have the exact same ordered entries and mtimes.
  static bool _sameEntryList(
    List<DockStackEntry> first,
    List<DockStackEntry> second,
  ) {
    if (first.length != second.length) return false;
    for (var i = 0; i < first.length; i++) {
      if (first[i].path != second[i].path ||
          first[i].addedAt != second[i].addedAt) {
        return false;
      }
    }
    return true;
  }

  /// Re-reads the listing for an open stack: called on a sort change and by
  /// the folder watch when a file lands or leaves.
  Future<void> _reloadEntries() async {
    if (!mounted) return;
    final entries = await DockStackFiles.listAsync(
      widget.folder.path,
      sort: widget.folder.sort,
      order: widget.folder.order,
      includeHidden: widget.showHiddenFiles,
    );
    if (!mounted) return;
    _requestPileThumbs(entries, maxCount: _fanOpen ? 24 : 12);
    final preview = entries.isEmpty
        ? null
        : DockStackThumbs.preview(entries.first.path);
    final download = await DockStackFiles.progressAsync(entries);
    if (!mounted) return;
    if (preview == _preview &&
        _sameDownload(download, _download) &&
        _sameEntryList(_entries, entries)) {
      return;
    }
    setState(() {
      _entries = entries;
      _preview = preview;
      _download = download;
    });
    _watchDownloads(download);
  }

  Future<void> _openFolder() async {
    _dismissAnimated();
    await DockExtras.openPath(widget.folder.path);
  }

  void _onKitPanelOpened() {
    if (!mounted || !_fanOpen) return;
    if (kitOpenPanel.value != null) _dismissAnimated();
  }

  void _dismissAnimated() {
    if (!_fanOpen) return;
    final state = _stackKey.currentState;
    if (state != null) {
      state.dismiss();
    } else {
      _closeFan();
    }
  }

  /// Opens the stack immediately from cached entries and refreshes the listing
  /// asynchronously so large directories never block the first animation frame.
  void _toggleFan() {
    if (_fanOpen) {
      _dismissAnimated();
      return;
    }
    final previous = _activeStack;
    if (previous != null && !identical(previous, this)) {
      previous._dismissAnimated();
    }
    closeKitPanel();
    _activeStack = this;
    final entries = _entries;
    if (entries.isNotEmpty) {
      _requestPileThumbs(entries, maxCount: 24);
    }
    if (!mounted) return;
    setState(() {
      _preview = entries.isEmpty
          ? null
          : DockStackThumbs.preview(entries.first.path);
      _openProgress.value = 0.0;
      _fanOpen = true;
    });
    unawaited(_reloadEntries());
    // The folder is watched only while it is open: a stack nobody is looking
    // at has nothing to update.
    (_watch ??= DockStackWatch(widget.folder.path, _reloadEntries)).start();
    _fan.show();
    widget.onOverlayChanged(true);
  }

  void _closeFan() {
    if (identical(_activeStack, this)) _activeStack = null;
    if (!_fanOpen) return;
    _openedBySpring = false;
    _watch?.stop();
    _watch = null;
    _openProgress.value = 0.0;
    setState(() {
      _fanOpen = false;
      _debugView = null;
    });
    _fan.hide();
    widget.onOverlayChanged(false);
  }

  Future<void> _openEntry(DockStackEntry entry) async {
    _dismissAnimated();
    await DockExtras.openPath(entry.path);
  }

  /// A dragged order keeps the stack open, so the user sees the result and can
  /// keep dragging. The reorder is applied to the listing in place rather than
  /// re-walking the directory on disk.
  void _reorder(List<String> order) {
    widget.onReorder(order);
    final reordered = List<DockStackEntry>.of(_entries);
    DockStackFiles.applyOrder(reordered, order);
    setState(() {
      _entries = reordered;
      _preview = reordered.isEmpty
          ? null
          : DockStackThumbs.preview(reordered.first.path);
    });
  }

  /// A row dropped on the trash. The stack closes first: the file it was
  /// showing is gone, so the listing behind it is stale either way.
  Future<void> _trash(DockStackEntry entry) async {
    _closeFan();
    final removed = await DockExtras.trashPath(entry.path);
    if (removed && mounted) _refresh();
  }

  /// The icon's rect where it sits right now, in scene coordinates.
  ///
  /// The rect the portal measured when the fan opened is the icon at the
  /// moment it was clicked — magnified, and with the dock slid aside for its
  /// neighbours. By the time the cards fold back the pointer is elsewhere and
  /// the icon has moved, so a flight aimed at the old rect lands beside it.
  Rect _iconNow(Rect fallback) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return fallback;
    // In the overlay's own space, where the fan is laid out.
    return kitOverlayRect(context, box)?.rect ?? fallback;
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _fan,
      overlayChildBuilder: (context, layout) {
        if (!_fanOpen) return const SizedBox.shrink();
        final anchor = MatrixUtils.transformRect(
          layout.childPaintTransform,
          Offset.zero & layout.childSize,
        );
        final scene = Offset.zero & layout.overlaySize;
        final output = widget.monitorBounds.intersect(scene);
        final bounds = output.isEmpty ? scene : output;
        final work = widget.workArea?.intersect(scene);
        final region = ShellInputRegion(
          debugLabel: 'Dock folder stack',
          pointerPolicy: ShellPointerPolicy.fullScene,
          keyboardPolicy: ShellKeyboardPolicy.capture,
          child: DockStackView(
            key: _stackKey,
            entries: _entries,
            folderPath: widget.folder.path,
            sort: widget.folder.sort,
            order: widget.folder.order,
            anchor: anchor,
            anchorNow: () => _iconNow(anchor),
            bounds: bounds,
            workArea: work == null || work.isEmpty ? null : work,
            position: widget.position,
            mode: _debugView ?? widget.folder.view,
            title: widget.folder.label,
            zh: widget.zh,
            onDismiss: _closeFan,
            onOpenFolder: _openFolder,
            onOpenPath: (path) {
              _closeFan();
              unawaited(DockExtras.openPath(path));
            },
            onOpenEntry: _openEntry,
            onReorder: _reorder,
            trashRect: widget.trashRect,
            onTrash: widget.trashRect == null ? null : _trash,
            touchHitSlop: widget.touchHitSlop,
            touchEdgeSwipeThreshold: widget.touchEdgeSwipeThreshold,
            showHiddenFiles: widget.showHiddenFiles,
            maxFanItems: widget.maxFanItems,
            maxGridColumns: widget.maxGridColumns,
            onProgress: (progress) => _openProgress.value = progress,
          ),
        );
        final dragListenable = widget.externalDragActive;
        if (dragListenable == null) return region;
        return ValueListenableBuilder<bool>(
          valueListenable: dragListenable,
          builder: (context, dragging, child) =>
              IgnorePointer(ignoring: dragging, child: child),
          child: region,
        );
      },
      child: DockAccessoryItem(
        label: widget.folder.label,
        touchLongPressMs: widget.touchLongPressMs,
        // While the stack is out the plain tile shows the same chevron the
        // macOS-style face does, pointing at the rows.
        icon: !_fanOpen
            ? Icons.folder_rounded
            : switch (widget.position) {
                DockPosition.bottom => Icons.keyboard_arrow_down_rounded,
                DockPosition.top => Icons.keyboard_arrow_up_rounded,
                DockPosition.left => Icons.keyboard_arrow_left_rounded,
                DockPosition.right => Icons.keyboard_arrow_right_rounded,
              },
        fill: _fanOpen || _preview == null
            ? null
            : Image.file(
                File(_preview!),
                fit: BoxFit.cover,
                cacheWidth: (widget.size * 3).round(),
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
        face: widget.appearance == DockAppearance.macos
            ? (pressed) {
                // Strictly preserve folder sort order for the 3-card Dock pile
                // so Card 0, 1, 2 match Row 0, 1, 2 of the expanded Fan 1:1
                // (macOS Tahoe `img29` + `img30` parity).
                final coverEntries = widget.folder.stacked
                    ? _entries.take(DockPile.count).toList(growable: false)
                    : const <DockStackEntry>[];
                final previews = widget.folder.stacked
                    ? [
                        for (final entry in coverEntries)
                          () {
                            final thumbPath = entry.isDirectory
                                ? null
                                : DockStackThumbs.preview(entry.path);
                            return DockStackPreview(
                              folder: entry.isDirectory,
                              filePath: entry.isDirectory ? null : entry.path,
                              mimeIconPath: entry.isDirectory
                                  ? null
                                  : DockMimeIcons.iconPathCached(entry.path),
                              extension: entry.isDirectory
                                  ? null
                                  : entry.extension,
                              path: thumbPath,
                              aspectRatio: thumbPath == null
                                  ? null
                                  : DockStackThumbs.aspectRatioCached(
                                      thumbPath,
                                    ),
                              icon: entry.isDirectory
                                  ? null
                                  : stackFileIcon(entry.extension),
                              color: entry.isDirectory
                                  ? null
                                  : stackFileColor(entry.extension),
                            );
                          }(),
                      ]
                    : const <DockStackPreview>[];
                // Seamless 1:1 macOS Dock hand-off: while open/collapsing,
                // `DockStackOpenIcon` (`v` squircle) fades directly with the
                // stack's own progress so as Fan cards `0, 1, 2` compress down
                // onto the exact `DockPile` positions (`t -> 0`), they become
                // `DockStackIcon` with zero scale pop or cross-fade blink.
                if (!_fanOpen) {
                  return DockStackIcon(
                    key: const ValueKey('stack-pile'),
                    size: widget.size,
                    previews: previews,
                    folderPath: widget.folder.path,
                    pressed: pressed,
                  );
                }
                final quarterTurns = switch (widget.position) {
                  DockPosition.bottom => 0,
                  DockPosition.top => 2,
                  DockPosition.left => 1,
                  DockPosition.right => 3,
                };
                return ValueListenableBuilder<double>(
                  valueListenable: _openProgress,
                  builder: (context, p, _) {
                    final openAlpha = (p * 2.4).clamp(0.0, 1.0);
                    final activeMode = _debugView ?? widget.folder.view;
                    final maybeGridOrList =
                        activeMode == DockStackMode.grid ||
                        activeMode == DockStackMode.list ||
                        _entries.length + 1 > widget.maxFanItems;
                    return Stack(
                      fit: StackFit.expand,
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        if (maybeGridOrList && openAlpha < 0.99)
                          Opacity(
                            opacity: (1.0 - openAlpha).clamp(0.0, 1.0),
                            child: DockStackIcon(
                              size: widget.size,
                              previews: previews,
                              folderPath: widget.folder.path,
                            ),
                          ),
                        Opacity(
                          opacity: openAlpha,
                          child: DockStackOpenIcon(
                            key: const ValueKey('stack-open'),
                            size: widget.size,
                            quarterTurns: quarterTurns,
                          ),
                        ),
                      ],
                    );
                  },
                );
              }
            : null,
        size: widget.size,
        lift: widget.lift,
        position: widget.position,
        onTap: () {
          _openedBySpring = false;
          _toggleFan();
        },
        onOverlayChanged: widget.onOverlayChanged,
        monitorBounds: widget.monitorBounds,
        download: _download,
        menuBuilder: (context, close) => [
          // The same flat sections macOS puts on a stack's menu, in its order:
          // sort, then how the icon looks, then how the stack opens.
          DockMenuSectionLabel(widget.zh ? '排序方式' : 'Sort by'),
          for (final sort in [
            DockStackSortMode.name,
            DockStackSortMode.added,
            DockStackSortMode.modified,
            DockStackSortMode.kind,
            // A dragged order is a sort of its own; the four Finder orders
            // would otherwise all read unchecked after a drag.
            if (widget.folder.sort == DockStackSortMode.manual ||
                widget.folder.order.isNotEmpty)
              DockStackSortMode.manual,
          ])
            DockMenuRow(
              label: switch (sort) {
                DockStackSortMode.name => widget.zh ? '名称' : 'Name',
                DockStackSortMode.added => widget.zh ? '添加日期' : 'Date Added',
                DockStackSortMode.modified =>
                  widget.zh ? '修改日期' : 'Date Modified',
                DockStackSortMode.kind => widget.zh ? '种类' : 'Kind',
                DockStackSortMode.manual => widget.zh ? '自定顺序' : 'Custom Order',
              },
              selected: widget.folder.sort == sort,
              onTap: () {
                close();
                widget.onSetSort(sort);
              },
            ),
          DockMenuSeparator(),
          DockMenuSectionLabel(widget.zh ? '显示为' : 'Display as'),
          for (final stacked in const [true, false])
            DockMenuRow(
              label: stacked
                  ? (widget.zh ? '叠放' : 'Stack')
                  : (widget.zh ? '文件夹' : 'Folder'),
              selected: widget.folder.stacked == stacked,
              onTap: () {
                close();
                widget.onSetStacked(stacked);
              },
            ),
          DockMenuSeparator(),
          DockMenuSectionLabel(widget.zh ? '显示内容为' : 'View content as'),
          for (final view in const [
            DockStackMode.fan,
            DockStackMode.grid,
            DockStackMode.list,
            DockStackMode.auto,
          ])
            DockMenuRow(
              label: switch (view) {
                DockStackMode.fan => widget.zh ? '扇状' : 'Fan',
                DockStackMode.grid => widget.zh ? '网格' : 'Grid',
                DockStackMode.list => widget.zh ? '列表' : 'List',
                DockStackMode.auto => widget.zh ? '自动' : 'Automatic',
              },
              selected: widget.folder.view == view,
              onTap: () {
                close();
                widget.onSetView(view);
              },
            ),
          DockMenuSeparator(),
          DockMenuSubmenuRow(
            icon: Icons.tune,
            label: widget.zh ? '选项' : 'Options',
            submenu: (context) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DockMenuRow(
                  icon: Icons.remove_circle_outline,
                  label: widget.zh ? '从 Dock 中移除' : 'Remove from Dock',
                  onTap: () {
                    close();
                    widget.onRemove();
                  },
                ),
                DockMenuRow(
                  icon: Icons.settings_outlined,
                  label: widget.zh ? 'Dock 设置…' : 'Dock settings…',
                  onTap: () {
                    close();
                    widget.onOpenSettings();
                  },
                ),
              ],
            ),
          ),
          DockMenuRow(
            label: widget.zh
                ? '打开“${widget.folder.label}”'
                : 'Open “${widget.folder.label}”',
            onTap: () {
              close();
              _openFolder();
            },
          ),
        ],
      ),
    );
  }
}
