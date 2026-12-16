import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show KitCard;
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/system_services.dart'
    show clipboardHistoryServiceProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDragPoint,
        shellCrossSurfaceDragBus;
import 'package:denial_services/outbound_drag.dart' show ShellOutboundDrag;
import 'package:denial_services/screen_tools.dart';
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/material.dart' show Icons, Tooltip;
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// macOS Tahoe bottom-right 5-second floating screenshot preview card mounted
/// on `aboveWindows` for the primary output.
///
/// Zero-Idle (`SizedBox.shrink()`) whenever no recent screenshot capture is
/// active; auto-dismisses after 5 seconds (paused on hover or drag), supports
/// swipe-right dismiss, drag-out onto Dynamic Island / Dock / Workspaces /
/// Desktop widgets, native Wayland outbound drag into external apps, click to
/// open, Copy, Reveal Folder, and Move to Trash.
class ScreenshotFloatingCardHost extends ConsumerStatefulWidget {
  const ScreenshotFloatingCardHost({super.key});

  @override
  ConsumerState<ScreenshotFloatingCardHost> createState() =>
      _ScreenshotFloatingCardHostState();
}

class _ScreenshotFloatingCardHostState
    extends ConsumerState<ScreenshotFloatingCardHost> {
  static const Duration _autoDismissDuration = Duration(seconds: 5);

  ScreenshotCaptureEvent? _active;
  bool _activeFileExists = false;
  int _probeGen = 0;
  Timer? _dismissTimer;
  bool _hovered = false;
  double _dragDx = 0.0;

  // Unified pointer tracking supporting swipe-right dismiss vs drag-out.
  int? _pointerId;
  Offset _downPos = Offset.zero;
  bool _shellDragging = false;
  bool _swipingRight = false;

  @override
  void initState() {
    super.initState();
    ScreenTools.latestCapture.addListener(_onCaptureChanged);
    final initial = ScreenTools.latestCapture.value;
    if (initial != null) _showCapture(initial);
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    if (_shellDragging) {
      shellCrossSurfaceDragBus.cancelDrag();
      _shellDragging = false;
    }
    ScreenTools.latestCapture.removeListener(_onCaptureChanged);
    super.dispose();
  }

  void _onCaptureChanged() {
    final ev = ScreenTools.latestCapture.value;
    if (!mounted) return;
    if (ev == null) {
      _dismissTimer?.cancel();
      _probeGen++;
      setState(() {
        _active = null;
        _activeFileExists = false;
      });
      return;
    }
    _showCapture(ev);
  }

  void _showCapture(ScreenshotCaptureEvent ev) {
    _dismissTimer?.cancel();
    final gen = ++_probeGen;
    setState(() {
      _active = ev;
      _activeFileExists = false;
      _dragDx = 0.0;
      _shellDragging = false;
      _swipingRight = false;
    });
    unawaited(_probeFileExists(ev.path, gen));
    _scheduleDismiss();
  }

  Future<void> _probeFileExists(String path, int gen) async {
    bool exists = false;
    try {
      exists = await File(path).exists();
    } on FileSystemException {
      exists = false;
    }
    if (!mounted || gen != _probeGen || _active?.path != path) return;
    if (_activeFileExists != exists) {
      setState(() => _activeFileExists = exists);
    }
  }

  void _scheduleDismiss() {
    _dismissTimer?.cancel();
    if (_hovered || _shellDragging || _active == null) return;
    _dismissTimer = Timer(_autoDismissDuration, _dismiss);
  }

  void _dismiss() {
    _dismissTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _active = null;
      _dragDx = 0.0;
      _shellDragging = false;
      _swipingRight = false;
    });
    if (ScreenTools.latestCapture.value != null) {
      ScreenTools.latestCapture.value = null;
    }
  }

  Future<void> _open() async {
    final path = _active?.path;
    if (path == null) return;
    await ScreenTools.openScreenshot(path);
    _dismiss();
  }

  Future<void> _copy() async {
    final path = _active?.path;
    if (path == null) return;
    await ScreenTools.copyScreenshotToClipboard(path);
    _dismiss();
  }

  Future<void> _reveal() async {
    final path = _active?.path;
    if (path == null) return;
    await ScreenTools.revealScreenshotFolder(path);
    _dismiss();
  }

  Future<void> _trash() async {
    final path = _active?.path;
    if (path == null) return;
    await ScreenTools.trashScreenshot(path);
    _dismiss();
  }

  Future<void> _startOutboundDrag(String path) async {
    _dismissTimer?.cancel();
    final service = ref.read(clipboardHistoryServiceProvider);
    final ok = await ShellOutboundDrag.startForFiles(service, <String>[path]);
    if (ok) {
      KitHaptics.click();
    }
  }

  void _onThumbPointerDown(PointerDownEvent e) {
    if (e.buttons != kPrimaryButton) return;
    _pointerId = e.pointer;
    _downPos = e.position;
    _shellDragging = false;
    _swipingRight = false;
    _dismissTimer?.cancel();
  }

  void _onThumbPointerMove(
    PointerMoveEvent e,
    String path,
    String fileName,
  ) {
    if (_pointerId != e.pointer) return;
    final delta = e.position - _downPos;
    if (!_shellDragging && !_swipingRight) {
      if (delta.distance < 16.0) return;
      if (delta.dx > 16.0 && delta.dx > delta.dy.abs() * 1.45) {
        _swipingRight = true;
      } else if (HardwareKeyboard.instance.isShiftPressed) {
        _pointerId = null;
        unawaited(_startOutboundDrag(path));
        return;
      } else {
        _shellDragging = true;
        KitHaptics.click();
        shellCrossSurfaceDragBus.beginDrag(
          ShellDragPayload(
            kind: ShellDragPayloadKind.file,
            id: path,
            sourceSurfaceId: 'screenshotCard',
            label: fileName,
            iconName: 'photo',
            extra: <String, Object?>{
              'paths': <String>[path],
              'thumbnailPath': path,
              'count': 1,
            },
          ),
          ShellDragPoint(e.position.dx, e.position.dy),
        );
        if (mounted) setState(() {});
        return;
      }
    }
    if (_swipingRight) {
      setState(() => _dragDx = delta.dx.clamp(0.0, 260.0));
      return;
    }
    if (_shellDragging) {
      shellCrossSurfaceDragBus.updatePointer(
        ShellDragPoint(e.position.dx, e.position.dy),
      );
    }
  }

  void _onThumbPointerUp(PointerUpEvent e) {
    if (_pointerId != e.pointer) return;
    _pointerId = null;
    if (_swipingRight) {
      _swipingRight = false;
      if (_dragDx > 72) {
        _dismiss();
      } else {
        setState(() => _dragDx = 0.0);
        _scheduleDismiss();
      }
      return;
    }
    if (_shellDragging) {
      _shellDragging = false;
      final dropped = shellCrossSurfaceDragBus.endDrag(commit: true);
      if (dropped) {
        _dismiss();
      } else if (mounted) {
        setState(() {});
        _scheduleDismiss();
      }
      return;
    }
    _scheduleDismiss();
  }

  void _onThumbPointerCancel(PointerCancelEvent e) {
    if (_pointerId != e.pointer) return;
    _pointerId = null;
    final wasDragging = _shellDragging;
    _shellDragging = false;
    _swipingRight = false;
    if (wasDragging) {
      shellCrossSurfaceDragBus.cancelDrag();
    }
    if (mounted) {
      setState(() => _dragDx = 0.0);
      _scheduleDismiss();
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _active;
    if (active == null) return const SizedBox.shrink();
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    final file = File(active.path);
    final fileName = file.uri.pathSegments.isNotEmpty
        ? file.uri.pathSegments.last
        : 'screenshot.png';

    return Positioned(
      right: 20,
      bottom: 88,
      child: Semantics(
        liveRegion: true,
        label: zh ? '截图预览：$fileName' : 'Screenshot preview: $fileName',
        child: ShellInputRegion(
          debugLabel: 'screenshot-floating-card',
          child: MouseRegion(
            onEnter: (_) {
              _hovered = true;
              _dismissTimer?.cancel();
            },
            onExit: (_) {
              _hovered = false;
              _scheduleDismiss();
            },
            child: Transform.translate(
              offset: Offset(_dragDx, 0),
              child: AnimatedOpacity(
                duration: KitMotion.duration(context, KitMotion.tap),
                opacity: _shellDragging ? 0.50 : 1.0,
                child: TweenAnimationBuilder<double>(
                  key: ValueKey<String>(
                    '${active.path}:${active.capturedAtMs}',
                  ),
                  tween: Tween<double>(begin: 0.92, end: 1.0),
                  duration: KitMotion.duration(context, KitMotion.tap),
                  curve: KitMotion.outCubic,
                  builder: (context, scale, child) =>
                      Transform.scale(scale: scale, child: child),
                  child: SizedBox(
                    width: 244,
                    child: KitCard(
                      radius: style.corner(16),
                      tier: KitTier.popover,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Listener(
                              behavior: HitTestBehavior.translucent,
                              onPointerDown: _onThumbPointerDown,
                              onPointerMove: (e) => _onThumbPointerMove(
                                e,
                                active.path,
                                fileName,
                              ),
                              onPointerUp: _onThumbPointerUp,
                              onPointerCancel: _onThumbPointerCancel,
                              child: Pressable(
                                onTap: () => unawaited(_open()),
                                scale: Pressable.small,
                                shape: BorderRadius.circular(style.corner(11)),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    style.corner(11),
                                  ),
                                  child: SizedBox(
                                    height: 124,
                                    child: _activeFileExists
                                        ? Image.file(
                                            file,
                                            fit: BoxFit.cover,
                                            cacheWidth: 420,
                                            errorBuilder: (_, _, _) =>
                                                _fallbackThumb(ink, dark),
                                          )
                                        : _fallbackThumb(ink, dark),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    fileName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: KitTypography.caption.copyWith(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: ink.withValues(alpha: 0.86),
                                    ),
                                  ),
                                ),
                                Tooltip(
                                  message: zh
                                      ? '拖入外部应用'
                                      : 'Drag to External App',
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onPanStart: (_) => unawaited(
                                      _startOutboundDrag(active.path),
                                    ),
                                    onTap: () => unawaited(
                                      _startOutboundDrag(active.path),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(5),
                                      child: Icon(
                                        KitIcons.arrowUp,
                                        size: 13.5,
                                        color: style.accent(theme),
                                      ),
                                    ),
                                  ),
                                ),
                                _CardActionIcon(
                                  icon: Icons.content_copy_rounded,
                                  tooltip: zh ? '复制' : 'Copy',
                                  ink: ink,
                                  onTap: () => unawaited(_copy()),
                                ),
                                _CardActionIcon(
                                  icon: Icons.folder_open_rounded,
                                  tooltip: zh ? '打开目录' : 'Reveal',
                                  ink: ink,
                                  onTap: () => unawaited(_reveal()),
                                ),
                                _CardActionIcon(
                                  icon: KitIcons.trash,
                                  tooltip: zh ? '移到废纸篓' : 'Trash',
                                  ink: const Color(0xffff453a),
                                  onTap: () => unawaited(_trash()),
                                ),
                                _CardActionIcon(
                                  icon: Icons.close_rounded,
                                  tooltip: zh ? '关闭' : 'Dismiss',
                                  ink: ink.withValues(alpha: 0.65),
                                  onTap: _dismiss,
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
        ),
      ),
    );
  }

  Widget _fallbackThumb(Color ink, bool dark) => ColoredBox(
    color: ink.withValues(alpha: dark ? 0.09 : 0.06),
    child: Center(
      child: Icon(
        Icons.screenshot_monitor_rounded,
        size: 32,
        color: ink.withValues(alpha: 0.55),
      ),
    ),
  );
}

class _CardActionIcon extends StatelessWidget {
  const _CardActionIcon({
    required this.icon,
    required this.tooltip,
    required this.ink,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final Color ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onTap: onTap,
        scale: Pressable.small,
        wash: true,
        shape: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(icon, size: 13.5, color: ink),
        ),
      ),
    );
  }
}
