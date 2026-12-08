import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/input.dart'
    show
        ShellCompositorPolicy,
        ShellInputRegion,
        ShellKeyboardPolicy,
        ShellPointerPolicy;
import 'package:denial_flutter_sdk/state.dart'
    show
        ScreenshotSelectionPhase,
        ScreenshotSelectionSession,
        screenshotSelectionProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'screenshot_bridge.dart';

/// Compositor-native frozen-frame region screenshot overlay (`4A`) mounted on
/// `aboveWindows` beside `ScreenshotFloatingCardHost`.
///
/// Strictly Zero-Idle (`SizedBox.shrink()`) when no owned selection session is
/// active. Yields automatically when built-in `denial_desktop` owns the
/// selection session so overlays never duplicate.
class ScreenshotSelectionOverlayHost extends ConsumerStatefulWidget {
  const ScreenshotSelectionOverlayHost({super.key});

  @override
  ConsumerState<ScreenshotSelectionOverlayHost> createState() =>
      _ScreenshotSelectionOverlayHostState();
}

class _ScreenshotSelectionOverlayHostState
    extends ConsumerState<ScreenshotSelectionOverlayHost> {
  late final DenialScreenshotBridge _bridge;

  @override
  void initState() {
    super.initState();
    _bridge = DenialScreenshotBridge(ref)..start();
  }

  @override
  void dispose() {
    _bridge.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(screenshotSelectionProvider);
    if (session == null ||
        session.phase != ScreenshotSelectionPhase.selecting ||
        session.textureId == null ||
        !_bridge.ownsRequest(session.requestId)) {
      return const SizedBox.shrink();
    }
    return Positioned.fill(
      child: _FrozenSelectionSurface(
        key: ValueKey<int>(session.requestId),
        session: session,
        bridge: _bridge,
      ),
    );
  }
}

class _FrozenSelectionSurface extends ConsumerStatefulWidget {
  const _FrozenSelectionSurface({
    required this.session,
    required this.bridge,
    super.key,
  });

  final ScreenshotSelectionSession session;
  final DenialScreenshotBridge bridge;

  @override
  ConsumerState<_FrozenSelectionSurface> createState() =>
      _FrozenSelectionSurfaceState();
}

class _FrozenSelectionSurfaceState
    extends ConsumerState<_FrozenSelectionSurface> {
  final FocusNode _focusNode = FocusNode(
    debugLabel: 'denial_shell.screenshot_region',
  );
  int? _pointer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  Offset _clamp(Offset p, Size s) => Offset(
    p.dx.clamp(0.0, s.width).toDouble(),
    p.dy.clamp(0.0, s.height).toDouble(),
  );

  void _onDown(PointerDownEvent e, Size size) {
    if (e.buttons & kSecondaryMouseButton != 0) {
      _cancel();
      return;
    }
    if (e.buttons & kPrimaryMouseButton == 0 || _pointer != null) return;
    _pointer = e.pointer;
    ref
        .read(screenshotSelectionProvider.notifier)
        .start(_clamp(e.localPosition, size));
  }

  void _onMove(PointerMoveEvent e, Size size) {
    if (_pointer != e.pointer) return;
    ref
        .read(screenshotSelectionProvider.notifier)
        .update(_clamp(e.localPosition, size));
  }

  void _onUp(PointerUpEvent e, Size size) {
    if (_pointer != e.pointer) return;
    _pointer = null;
    final ctrl = ref.read(screenshotSelectionProvider.notifier);
    ctrl.update(_clamp(e.localPosition, size));
    final rect = ctrl.complete(minimumExtent: 4);
    if (rect == null) return;
    _focusNode.unfocus();
    widget.bridge.finishRegion(widget.session.requestId, rect);
  }

  void _onCancelPointer(PointerCancelEvent e) {
    if (_pointer != e.pointer) return;
    _pointer = null;
    ref.read(screenshotSelectionProvider.notifier).resetDrag();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _cancel();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _cancel() {
    _pointer = null;
    _focusNode.unfocus();
    widget.bridge.cancelRegion(widget.session.requestId);
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final selection = widget.session.selection;

    return ShellInputRegion(
      debugLabel: 'denial_shell.screenshot_selection',
      pointerPolicy: ShellPointerPolicy.fullScene,
      keyboardPolicy: ShellKeyboardPolicy.capture,
      compositorPolicy: ShellCompositorPolicy.exclusive,
      child: Focus(
        focusNode: _focusNode,
        onKeyEvent: _onKey,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            return MouseRegion(
              cursor: SystemMouseCursors.precise,
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (e) => _onDown(e, size),
                onPointerMove: (e) => _onMove(e, size),
                onPointerUp: (e) => _onUp(e, size),
                onPointerCancel: _onCancelPointer,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Texture(
                      textureId: widget.session.textureId!,
                      freeze: true,
                    ),
                    CustomPaint(
                      painter: _SelectionScrimPainter(
                        selection: selection,
                        accent: accent,
                      ),
                    ),
                    if (selection == null)
                      Align(
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 56),
                          child: _SelectionBadge(
                            text: zh
                                ? '拖动选择截屏区域，右键或 Esc 取消'
                                : 'Drag to select region, right-click or Esc to cancel',
                          ),
                        ),
                      )
                    else
                      Positioned(
                        left: (selection.left + 8).clamp(
                          12.0,
                          (size.width - 120).clamp(12.0, double.infinity),
                        ),
                        top: (selection.top - 34 >= 12)
                            ? selection.top - 34
                            : (selection.bottom + 8).clamp(
                                12.0,
                                (size.height - 36).clamp(12.0, double.infinity),
                              ),
                        child: _SelectionBadge(
                          text:
                              '${selection.width.round()} x ${selection.height.round()}',
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SelectionBadge extends StatelessWidget {
  const _SelectionBadge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xCC111318),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x40FFFFFF), width: 0.8),
      ),
      child: Text(
        text,
        style: KitTypography.caption.copyWith(
          color: const Color(0xFFFFFFFF),
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

class _SelectionScrimPainter extends CustomPainter {
  const _SelectionScrimPainter({
    required this.selection,
    required this.accent,
  });

  final Rect? selection;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    final scrimPaint = Paint()..color = const Color(0x66000000);
    final rect = selection;
    if (rect == null || rect.isEmpty) {
      canvas.drawRect(full, scrimPaint);
      return;
    }
    final path = Path()
      ..addRect(full)
      ..addRect(rect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, scrimPaint);
    canvas.drawRect(
      rect,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_SelectionScrimPainter oldDelegate) =>
      oldDelegate.selection != selection || oldDelegate.accent != accent;
}
