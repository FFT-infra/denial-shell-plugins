part of 'dock_item.dart';

/// One row of the vertical preview style. The close badge only appears while
/// the row is hovered, so the column stays quiet.
class _PreviewRow extends StatelessWidget {
  const _PreviewRow({
    required this.window,
    required this.radius,
    required this.hovered,
    required this.titleStyle,
    required this.preview,
    required this.onActivate,
    required this.onClose,
    required this.showCloseButton,
    this.alwaysShowCloseButton = false,
    this.hitSlop = 0,
    required this.middleClose,
    required this.onHover,
    this.workspaceTag,
  });

  final bool showCloseButton;
  final bool alwaysShowCloseButton;
  final double hitSlop;
  final bool middleClose;

  final ApplicationWindow window;
  final BorderRadius radius;
  final bool hovered;
  final Widget preview;
  final TextStyle titleStyle;
  final VoidCallback onActivate;
  final VoidCallback onClose;
  final ValueChanged<bool> onHover;
  final String? workspaceTag;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return MouseRegion(
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: Semantics(
        label: window.title,
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onActivate,
          onTertiaryTapUp: middleClose ? (_) => onClose() : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: _PreviewFrame(
                        radius: radius,
                        hovered: hovered,
                        accent: theme.kitAccent,
                        child: ColoredBox(
                          color: theme.cardColor(
                            theme.colors.surfaceContainerHigh,
                          ),
                          child: preview,
                        ),
                      ),
                    ),
                    if (workspaceTag != null)
                      Positioned(
                        top: 4,
                        left: 4,
                        child: _PreviewWorkspaceBadge(label: workspaceTag!),
                      ),
                    if (showCloseButton && (hovered || alwaysShowCloseButton))
                      Positioned(
                        top: 4,
                        right: 4,
                        child: _PreviewCloseButton(
                          hitSlop: hitSlop,
                          onTap: onClose,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 11,
                child: Text(
                  window.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: titleStyle.copyWith(fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PreviewWorkspaceBadge extends StatelessWidget {
  const _PreviewWorkspaceBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xA6000000),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: const Color(0x2EFFFFFF),
          width: 0.6,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        child: Text(
          label,
          maxLines: 1,
          style: const TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            color: Color(0xFFFFFFFF),
            height: 1.05,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    ),
  );
}

/// One thumbnail; the pointer resting on it lifts it and draws an accent ring.
class _PreviewFrame extends StatelessWidget {
  const _PreviewFrame({
    required this.radius,
    required this.hovered,
    required this.accent,
    required this.child,
    this.active = false,
  });

  final BorderRadius radius;
  final bool hovered;
  final bool active;
  final Color accent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: hovered ? 1 : 0),
      duration: KitMotion.duration(context, KitMotion.fade),
      curve: KitMotion.outCubic,
      builder: (context, t, child) => Transform.scale(
        scale: 1 + 0.02 * t,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(borderRadius: radius, child: child),
            if (active || t > 0)
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: accent.withValues(
                        alpha: math.max(active ? 0.42 : 0.0, 0.9 * t),
                      ),
                      width: t > 0 ? 1.5 : 1,
                    ),
                  ),
                ),
              ),
            if (active)
              Positioned(
                left: 14,
                right: 14,
                bottom: 2,
                child: IgnorePointer(
                  child: Container(
                    height: 2,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      child: child,
    );
  }
}

class _PreviewCloseButton extends StatelessWidget {
  const _PreviewCloseButton({required this.onTap, this.hitSlop = 0});

  final VoidCallback onTap;
  final double hitSlop;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.all(hitSlop.clamp(0.0, 12.0)),
        child: Semantics(
          label: chinese ? '关闭窗口' : 'Close window',
          button: true,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              borderRadius: kitStyle.value.disc(18),
              color: theme.colors.background.withValues(alpha: 0.72),
              border: Border.all(color: theme.colors.hairline),
            ),
            child: Icon(
              Icons.close_rounded,
              size: 11,
              color: theme.colors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// One running marker. It grows in when its window appears, and its colour
/// eases when the application comes to the front or leaves it, so the row of
/// markers never blinks.
class _Dot extends StatelessWidget {
  const _Dot({required this.width, required this.height, required this.color});

  final double width;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: 0, end: 1),
    duration: KitMotion.duration(context, KitMotion.fill),
    // Only a liquid look lets the marker pop past its size.
    curve: KitMotion.growCurve(context),
    builder: (context, grown, child) => Transform.scale(
      scale: grown,
      child: Opacity(opacity: grown.clamp(0.0, 1.0), child: child),
    ),
    child: TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: color),
      duration: KitMotion.duration(context, KitMotion.fill),
      curve: KitMotion.out,
      // The length eases too, so the marker of an application coming to
      // the front stretches into place; a liquid look lets it overshoot.
      builder: (context, shade, _) => AnimatedContainer(
        duration: KitMotion.duration(context, KitMotion.swap),
        curve: KitMotion.growCurve(context),
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(
            KitStyle.of(context).pill(math.min(width, height)),
          ),
          color: shade ?? color,
        ),
      ),
    ),
  );
}

/// The bar an application's own progress fills across the foot of its icon.
class _Progress extends StatelessWidget {
  const _Progress({
    required this.value,
    required this.height,
    required this.track,
    required this.fill,
  });

  final double value;
  final double height;
  final Color track;
  final Color fill;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(kitStyle.value.pill(height)),
    child: SizedBox(
      height: height,
      child: ColoredBox(
        color: track,
        child: FractionallySizedBox(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: value.clamp(0.0, 1.0),
          child: ColoredBox(color: fill),
        ),
      ),
    ),
  );
}

/// The unread count macOS paints on an icon's corner: a red pill that stays
/// round until the number needs room.
class _Badge extends StatelessWidget {
  const _Badge({required this.count, required this.size, required this.style});

  final int count;
  final double size;
  final TextStyle style;

  static const Color _red = Color(0xFFFF3B30);

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minWidth: size, minHeight: size),
    padding: EdgeInsets.symmetric(horizontal: size * 0.28),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: _red,
      borderRadius: BorderRadius.circular(kitStyle.value.pill(size)),
    ),
    child: Text(
      count > 99 ? '99+' : '$count',
      maxLines: 1,
      style: style.copyWith(
        color: const Color(0xFFFFFFFF),
        fontSize: size * 0.52,
        fontWeight: FontWeight.w700,
        height: 1,
      ),
    ),
  );
}

Size _previewSize(Size source, double maxWidth, double maxHeight) {
  final ratio = !source.isEmpty && source.isFinite ? source.aspectRatio : 1.5;
  final height = math.min(maxHeight, maxWidth / ratio);
  return Size(height * ratio, height);
}

/// Top-right close button inside Windows 11 Fluent / Plasma taskbar window
/// thumbnail previews; highlights red (`#c42b1c`) on hover in Windows 11.
class _WindowsPreviewCloseButton extends StatefulWidget {
  const _WindowsPreviewCloseButton({
    required this.onTap,
    this.dangerRed = true,
    this.hitSlop = 0,
  });

  final VoidCallback onTap;
  final bool dangerRed;
  final double hitSlop;

  @override
  State<_WindowsPreviewCloseButton> createState() =>
      _WindowsPreviewCloseButtonState();
}

class _WindowsPreviewCloseButtonState
    extends State<_WindowsPreviewCloseButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final bg = _hovered
        ? (widget.dangerRed
              ? const Color(0xffc42b1c)
              : theme.colors.textPrimary.withValues(alpha: 0.14))
        : const Color(0x00000000);
    final fg = _hovered && widget.dangerRed
        ? const Color(0xffffffff)
        : theme.colors.textSecondary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.hitSlop * 0.4),
          child: Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(Icons.close_rounded, size: 13, color: fg),
          ),
        ),
      ),
    );
  }
}
