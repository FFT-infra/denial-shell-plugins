import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_layer.dart' show KitLayerSpace, showKitLayer;
import 'package:denial_design/kit_window_frame_spec.dart';
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

/// Quick window tiling, multi-window arrangement, and full-screen presets
/// offered from decorated titlebars and macOS green zoom popovers.
enum WindowTilePreset {
  leftHalf,
  rightHalf,
  topHalf,
  bottomHalf,
  center,
  maximize,
  arrangeLeftRight,
  arrangeThreePane,
  arrangeQuarters,
  fullscreen,
  fullscreenLeft,
  fullscreenRight,
}

/// Computes the target logical window geometry inside [outputRect] for a
/// single-window [preset], reserving [topInset] for the top bar and
/// [bottomInset] for a dock or taskbar when provided.
Rect computeWindowTileRect(
  Rect outputRect,
  WindowTilePreset preset, {
  double topInset = 32.0,
  double bottomInset = 0.0,
}) {
  final usableTop = outputRect.top + topInset;
  final usableHeight = math.max(
    180.0,
    outputRect.height - topInset - bottomInset,
  );
  final halfWidth = (outputRect.width / 2.0).floorToDouble();
  final halfHeight = (usableHeight / 2.0).floorToDouble();
  return switch (preset) {
    WindowTilePreset.leftHalf ||
    WindowTilePreset.arrangeLeftRight ||
    WindowTilePreset.arrangeThreePane => Rect.fromLTWH(
      outputRect.left,
      usableTop,
      halfWidth,
      usableHeight,
    ),
    WindowTilePreset.rightHalf => Rect.fromLTWH(
      outputRect.left + halfWidth,
      usableTop,
      math.max(180.0, outputRect.width - halfWidth),
      usableHeight,
    ),
    WindowTilePreset.topHalf => Rect.fromLTWH(
      outputRect.left,
      usableTop,
      outputRect.width,
      halfHeight,
    ),
    WindowTilePreset.bottomHalf => Rect.fromLTWH(
      outputRect.left,
      usableTop + halfHeight,
      outputRect.width,
      math.max(120.0, usableHeight - halfHeight),
    ),
    WindowTilePreset.arrangeQuarters => Rect.fromLTWH(
      outputRect.left,
      usableTop,
      halfWidth,
      halfHeight,
    ),
    WindowTilePreset.center => () {
      final w = math.max(320.0, (outputRect.width * 0.68).roundToDouble());
      final h = math.max(220.0, (usableHeight * 0.74).roundToDouble());
      return Rect.fromLTWH(
        outputRect.left + (outputRect.width - w) / 2.0,
        usableTop + (usableHeight - h) / 2.0,
        w,
        h,
      );
    }(),
    WindowTilePreset.fullscreenLeft => Rect.fromLTWH(
      outputRect.left,
      outputRect.top,
      halfWidth,
      outputRect.height,
    ),
    WindowTilePreset.fullscreenRight => Rect.fromLTWH(
      outputRect.left + halfWidth,
      outputRect.top,
      math.max(180.0, outputRect.width - halfWidth),
      outputRect.height,
    ),
    WindowTilePreset.maximize || WindowTilePreset.fullscreen => Rect.fromLTWH(
      outputRect.left,
      usableTop,
      outputRect.width,
      usableHeight,
    ),
  };
}

/// Computes ordered slot rectangles inside [workArea] for multi-window
/// arrangement presets (`arrangeLeftRight`, `arrangeThreePane`,
/// `arrangeQuarters`).
List<Rect> computeWindowArrangeRects(
  Rect workArea,
  WindowTilePreset preset, {
  double gap = 6.0,
}) {
  final halfW = ((workArea.width - gap) / 2.0).floorToDouble();
  final rightW = math.max(160.0, workArea.width - halfW - gap);
  final halfH = ((workArea.height - gap) / 2.0).floorToDouble();
  final bottomH = math.max(120.0, workArea.height - halfH - gap);
  final leftX = workArea.left;
  final rightX = workArea.left + halfW + gap;
  final topY = workArea.top;
  final bottomY = workArea.top + halfH + gap;

  return switch (preset) {
    WindowTilePreset.arrangeLeftRight => <Rect>[
      Rect.fromLTWH(leftX, topY, halfW, workArea.height),
      Rect.fromLTWH(rightX, topY, rightW, workArea.height),
    ],
    WindowTilePreset.arrangeThreePane => <Rect>[
      Rect.fromLTWH(leftX, topY, halfW, workArea.height),
      Rect.fromLTWH(rightX, topY, rightW, halfH),
      Rect.fromLTWH(rightX, bottomY, rightW, bottomH),
    ],
    WindowTilePreset.arrangeQuarters => <Rect>[
      Rect.fromLTWH(leftX, topY, halfW, halfH),
      Rect.fromLTWH(rightX, topY, rightW, halfH),
      Rect.fromLTWH(leftX, bottomY, halfW, bottomH),
      Rect.fromLTWH(rightX, bottomY, rightW, bottomH),
    ],
    _ => <Rect>[computeWindowTileRect(workArea, preset, topInset: 0.0)],
  };
}

/// Compact inline tiling strip designed to fit strictly inside a decorated
/// window's titlebar margin (20px tall), so it stays 100% painted and
/// clickable without being occluded by the Wayland client surface.
class WindowFrameQuickTileStrip extends StatelessWidget {
  const WindowFrameQuickTileStrip({
    required this.palette,
    required this.accent,
    required this.maximized,
    required this.onSelect,
    required this.onHoverChanged,
    super.key,
  });

  final KitWindowFramePalette palette;
  final Color accent;
  final bool maximized;
  final ValueChanged<WindowTilePreset> onSelect;
  final ValueChanged<bool> onHoverChanged;

  @override
  Widget build(BuildContext context) {
    final borderColor = Color(palette.borderArgb);
    final bgColor = Color(palette.barArgb);
    final fgColor = Color(palette.textArgb);
    return MouseRegion(
      onEnter: (_) => onHoverChanged(true),
      onExit: (_) => onHoverChanged(false),
      child: Container(
        height: 20,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: borderColor, width: 0.8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _TileMiniButton(
              preset: WindowTilePreset.leftHalf,
              semanticLabel: 'Tile Left',
              fg: fgColor,
              accent: accent,
              hoverBg: Color(palette.buttonHoverArgb),
              onTap: () => onSelect(WindowTilePreset.leftHalf),
            ),
            _TileMiniButton(
              preset: WindowTilePreset.rightHalf,
              semanticLabel: 'Tile Right',
              fg: fgColor,
              accent: accent,
              hoverBg: Color(palette.buttonHoverArgb),
              onTap: () => onSelect(WindowTilePreset.rightHalf),
            ),
            _TileMiniButton(
              preset: WindowTilePreset.center,
              semanticLabel: 'Center Window',
              fg: fgColor,
              accent: accent,
              hoverBg: Color(palette.buttonHoverArgb),
              onTap: () => onSelect(WindowTilePreset.center),
            ),
            _TileMiniButton(
              preset: WindowTilePreset.maximize,
              semanticLabel: maximized ? 'Restore' : 'Fill Screen',
              fg: fgColor,
              accent: accent,
              hoverBg: Color(palette.buttonHoverArgb),
              onTap: () => onSelect(WindowTilePreset.maximize),
            ),
          ],
        ),
      ),
    );
  }
}

/// Presents [WindowFrameFloatingTilePopover] inside Denial's passthrough
/// overlay scene anchored beneath [anchor] with a zero-gap hover bridge and an
/// anchor-mirror region so Denial's popup barrier never drops hover over the
/// green zoom button.
void showWindowTilePopoverLayer({
  required WidgetRef ref,
  required String keyName,
  required int? monitorId,
  required Rect anchor,
  required bool dark,
  required Color accent,
  required bool maximized,
  required ValueChanged<VoidCallback> onCloseHandle,
  required ValueChanged<bool> onAnchorHoverChanged,
  required ValueChanged<bool> onPopoverHoverChanged,
  required VoidCallback onAnchorTap,
  required ValueChanged<WindowTilePreset> onSelect,
  required VoidCallback onDisposed,
}) {
  showKitLayer(
    ref: ref,
    keyName: keyName,
    debugLabel: 'Window Quick-Tile Popover',
    monitorId: monitorId,
    near: anchor.center,
    passthrough: true,
    dismissOnOutsideTap: true,
    builder: (layerCtx, close) {
      onCloseHandle(close);
      final localAnchor = KitLayerSpace.rectIn(layerCtx, anchor);
      final size = MediaQuery.sizeOf(layerCtx);
      const cardW = WindowFrameFloatingTilePopover.mainCardWidth;
      const subW = WindowFrameFloatingTilePopover.submenuWidth;
      const popH = 232.0;
      final desiredLeft = localAnchor.center.dx - 44.0;
      final left = desiredLeft
          .clamp(8.0, math.max(8.0, size.width - cardW - 8.0))
          .toDouble();
      final openSubmenuOnLeft = left + cardW + subW + 16.0 > size.width;
      final stackLeft = openSubmenuOnLeft
          ? math.max(8.0, left - subW - 6.0)
          : left;
      final caretOffsetX = localAnchor.center.dx - left;
      final top = (localAnchor.bottom - 2.0)
          .clamp(8.0, math.max(8.0, size.height - popH - 8.0))
          .toDouble();
      final anchorMirror = localAnchor.inflate(3.0);
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Positioned.fromRect(
            rect: anchorMirror,
            child: ShellInputRegion(
              debugLabel: 'Window Quick-Tile Anchor Mirror',
              child: MouseRegion(
                onEnter: (_) => onAnchorHoverChanged(true),
                onExit: (_) => onAnchorHoverChanged(false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    close();
                    onAnchorTap();
                  },
                ),
              ),
            ),
          ),
          Positioned(
            left: stackLeft,
            top: top,
            child: ShellInputRegion(
              debugLabel: 'Window Quick-Tile Popover',
              child: MouseRegion(
                onEnter: (_) => onPopoverHoverChanged(true),
                onExit: (_) => onPopoverHoverChanged(false),
                child: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: WindowFrameFloatingTilePopover(
                    dark: dark,
                    accent: accent,
                    maximized: maximized,
                    caretOffsetX: caretOffsetX,
                    openSubmenuOnLeft: openSubmenuOnLeft,
                    onDisposed: onDisposed,
                    onSelect: (preset) {
                      close();
                      onSelect(preset);
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// Floating macOS Liquid Glass window-management popover anchored beneath
/// the green zoom traffic light via Denial's overlay scene (`showKitLayer`).
///
/// Uses a single continuous bubble-plus-caret clip path with backdrop blur,
/// specular inner rim highlight, and soft multi-layered elevation shadow.
class WindowFrameFloatingTilePopover extends StatefulWidget {
  const WindowFrameFloatingTilePopover({
    required this.dark,
    required this.accent,
    required this.maximized,
    required this.onSelect,
    this.caretOffsetX = 44.0,
    this.openSubmenuOnLeft = false,
    this.onDisposed,
    super.key,
  });

  final bool dark;
  final Color accent;
  final bool maximized;
  final ValueChanged<WindowTilePreset> onSelect;
  final double caretOffsetX;
  final bool openSubmenuOnLeft;
  final VoidCallback? onDisposed;

  static const double mainCardWidth = 256.0;
  static const double submenuWidth = 148.0;
  static const double caretHeight = 8.0;
  static const double cornerRadius = 16.0;

  @override
  State<WindowFrameFloatingTilePopover> createState() =>
      _WindowFrameFloatingTilePopoverState();
}

class _WindowFrameFloatingTilePopoverState
    extends State<WindowFrameFloatingTilePopover>
    with SingleTickerProviderStateMixin {
  late final AnimationController _enter;
  bool _fullScreenRowHovered = false;
  bool _submenuHovered = false;
  bool _submenuPinnedByTap = false;

  bool get _showSubmenu =>
      _fullScreenRowHovered || _submenuHovered || _submenuPinnedByTap;

  @override
  void initState() {
    super.initState();
    _enter = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 145),
    )..forward();
  }

  @override
  void dispose() {
    _enter.dispose();
    widget.onDisposed?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final fg = widget.dark ? const Color(0xEEFFFFFF) : const Color(0xE01A1D24);
    final muted =
        widget.dark ? const Color(0x94FFFFFF) : const Color(0x801A1D24);
    final divider =
        widget.dark ? const Color(0x22FFFFFF) : const Color(0x16000000);

    final mainCard = _buildMainCard(
      zh: zh,
      fg: fg,
      muted: muted,
      divider: divider,
    );

    final submenu = _showSubmenu
        ? _buildFullScreenSubmenu(zh: zh, fg: fg)
        : null;

    final rowChildren = widget.openSubmenuOnLeft
        ? <Widget>[
            if (submenu != null) submenu,
            mainCard,
          ]
        : <Widget>[
            mainCard,
            if (submenu != null) submenu,
          ];

    return ScaleTransition(
      scale: Tween<double>(begin: 0.94, end: 1.0).animate(
        CurvedAnimation(parent: _enter, curve: Curves.easeOutCubic),
      ),
      alignment: Alignment.topLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: rowChildren,
      ),
    );
  }

  Widget _buildMainCard({
    required bool zh,
    required Color fg,
    required Color muted,
    required Color divider,
  }) {
    final moveItems = <({WindowTilePreset preset, String label})>[
      (preset: WindowTilePreset.leftHalf, label: zh ? '左半屏' : 'Left'),
      (preset: WindowTilePreset.rightHalf, label: zh ? '右半屏' : 'Right'),
      (preset: WindowTilePreset.topHalf, label: zh ? '上半屏' : 'Top'),
      (preset: WindowTilePreset.bottomHalf, label: zh ? '下半屏' : 'Bottom'),
    ];
    final arrangeItems = <({WindowTilePreset preset, String label})>[
      (
        preset: WindowTilePreset.maximize,
        label: widget.maximized ? (zh ? '还原' : 'Restore') : (zh ? '填充' : 'Fill'),
      ),
      (
        preset: WindowTilePreset.arrangeLeftRight,
        label: zh ? '左右排列' : 'Left & Right',
      ),
      (
        preset: WindowTilePreset.arrangeThreePane,
        label: zh ? '三栏排列' : 'Three Pane',
      ),
      (
        preset: WindowTilePreset.arrangeQuarters,
        label: zh ? '四宫格' : 'Quarters',
      ),
    ];

    final clampedCaret = widget.caretOffsetX.clamp(
      26.0,
      WindowFrameFloatingTilePopover.mainCardWidth - 26.0,
    );

    final glassColors = widget.dark
        ? const <Color>[Color(0xC22B303C), Color(0xB41E222B)]
        : const <Color>[Color(0xC4F6F9FE), Color(0xB0EBF1FA)];
    final innerRim =
        widget.dark ? const Color(0x32FFFFFF) : const Color(0xCCFFFFFF);
    final outerStroke =
        widget.dark ? const Color(0x46000000) : const Color(0x20000000);

    return CustomPaint(
      painter: _BubbleShadowPainter(
        caretX: clampedCaret,
        caretHeight: WindowFrameFloatingTilePopover.caretHeight,
        radius: WindowFrameFloatingTilePopover.cornerRadius,
        dark: widget.dark,
      ),
      child: ClipPath(
        clipper: _PopoverBubbleClipper(
          caretX: clampedCaret,
          caretHeight: WindowFrameFloatingTilePopover.caretHeight,
          radius: WindowFrameFloatingTilePopover.cornerRadius,
        ),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: CustomPaint(
            foregroundPainter: _BubbleBorderPainter(
              caretX: clampedCaret,
              caretHeight: WindowFrameFloatingTilePopover.caretHeight,
              radius: WindowFrameFloatingTilePopover.cornerRadius,
              innerRimColor: innerRim,
              outerStrokeColor: outerStroke,
            ),
            child: Container(
              width: WindowFrameFloatingTilePopover.mainCardWidth,
              padding: const EdgeInsets.fromLTRB(
                12,
                WindowFrameFloatingTilePopover.caretHeight + 11,
                12,
                10,
              ),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: glassColors,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _SectionHeader(
                    title: zh ? '移动与调整大小' : 'Move & Resize',
                    color: muted,
                  ),
                  const SizedBox(height: 7),
                  _TileGlyphRow(
                    items: moveItems,
                    fg: fg,
                    accent: widget.accent,
                    onSelect: widget.onSelect,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 9,
                    ),
                    child: SizedBox(
                      height: 0.75,
                      child: ColoredBox(color: divider),
                    ),
                  ),
                  _SectionHeader(
                    title: zh ? '填充与排列' : 'Fill & Arrange',
                    color: muted,
                  ),
                  const SizedBox(height: 7),
                  _TileGlyphRow(
                    items: arrangeItems,
                    fg: fg,
                    accent: widget.accent,
                    onSelect: widget.onSelect,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 9,
                    ),
                    child: SizedBox(
                      height: 0.75,
                      child: ColoredBox(color: divider),
                    ),
                  ),
                  _FullScreenTriggerRow(
                    label: zh ? '全屏幕' : 'Full Screen',
                    highlighted: _showSubmenu,
                    fg: fg,
                    accent: widget.accent,
                    onHoverChanged: (v) {
                      if (!mounted) return;
                      setState(() => _fullScreenRowHovered = v);
                    },
                    onTap: () {
                      setState(
                        () => _submenuPinnedByTap = !_submenuPinnedByTap,
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFullScreenSubmenu({
    required bool zh,
    required Color fg,
  }) {
    final entries = <({WindowTilePreset preset, String label})>[
      (preset: WindowTilePreset.fullscreen, label: zh ? '整个屏幕' : 'Entire Screen'),
      (
        preset: WindowTilePreset.fullscreenLeft,
        label: zh ? '屏幕左侧' : 'Left of Screen',
      ),
      (
        preset: WindowTilePreset.fullscreenRight,
        label: zh ? '屏幕右侧' : 'Right of Screen',
      ),
    ];

    final glassColors = widget.dark
        ? const <Color>[Color(0xC22B303C), Color(0xB41E222B)]
        : const <Color>[Color(0xC4F6F9FE), Color(0xB0EBF1FA)];
    final innerRim =
        widget.dark ? const Color(0x32FFFFFF) : const Color(0xCCFFFFFF);
    final outerStroke =
        widget.dark ? const Color(0x46000000) : const Color(0x20000000);

    return MouseRegion(
      onEnter: (_) {
        if (!mounted) return;
        setState(() => _submenuHovered = true);
      },
      onExit: (_) {
        if (!mounted) return;
        setState(() => _submenuHovered = false);
      },
      child: Padding(
        padding: EdgeInsets.only(
          left: widget.openSubmenuOnLeft ? 0 : 5,
          right: widget.openSubmenuOnLeft ? 5 : 0,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: widget.dark
                    ? const Color(0x52000000)
                    : const Color(0x24000000),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
              BoxShadow(
                color: widget.dark
                    ? const Color(0x28000000)
                    : const Color(0x10000000),
                blurRadius: 5,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: Container(
                width: WindowFrameFloatingTilePopover.submenuWidth,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: glassColors,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: outerStroke, width: 0.75),
                ),
                foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13.2),
                  border: Border.all(color: innerRim, width: 0.9),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (final item in entries)
                      _SubmenuOptionRow(
                        preset: item.preset,
                        label: item.label,
                        fg: fg,
                        accent: widget.accent,
                        onTap: () => widget.onSelect(item.preset),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Path _buildUnifiedBubblePath(
  Size size, {
  required double caretX,
  required double caretHeight,
  required double radius,
  double inset = 0.0,
}) {
  final left = inset;
  final right = size.width - inset;
  final top = caretHeight + inset;
  final bottom = size.height - inset;
  final r = math.max(0.0, radius - inset);
  const caretHalfW = 8.5;
  final cx = caretX.clamp(left + r + caretHalfW + 2, right - r - caretHalfW - 2);
  final peakY = inset + 0.6;

  return Path()
    ..moveTo(left + r, top)
    ..lineTo(cx - caretHalfW, top)
    ..cubicTo(
      cx - caretHalfW * 0.42,
      top,
      cx - 2.2,
      peakY,
      cx,
      peakY,
    )
    ..cubicTo(
      cx + 2.2,
      peakY,
      cx + caretHalfW * 0.42,
      top,
      cx + caretHalfW,
      top,
    )
    ..lineTo(right - r, top)
    ..arcToPoint(Offset(right, top + r), radius: Radius.circular(r))
    ..lineTo(right, bottom - r)
    ..arcToPoint(Offset(right - r, bottom), radius: Radius.circular(r))
    ..lineTo(left + r, bottom)
    ..arcToPoint(Offset(left, bottom - r), radius: Radius.circular(r))
    ..lineTo(left, top + r)
    ..arcToPoint(Offset(left + r, top), radius: Radius.circular(r))
    ..close();
}

class _PopoverBubbleClipper extends CustomClipper<Path> {
  const _PopoverBubbleClipper({
    required this.caretX,
    required this.caretHeight,
    required this.radius,
  });

  final double caretX;
  final double caretHeight;
  final double radius;

  @override
  Path getClip(Size size) => _buildUnifiedBubblePath(
    size,
    caretX: caretX,
    caretHeight: caretHeight,
    radius: radius,
  );

  @override
  bool shouldReclip(_PopoverBubbleClipper old) =>
      old.caretX != caretX ||
      old.caretHeight != caretHeight ||
      old.radius != radius;
}

class _BubbleShadowPainter extends CustomPainter {
  const _BubbleShadowPainter({
    required this.caretX,
    required this.caretHeight,
    required this.radius,
    required this.dark,
  });

  final double caretX;
  final double caretHeight;
  final double radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _buildUnifiedBubblePath(
      size,
      caretX: caretX,
      caretHeight: caretHeight,
      radius: radius,
    );
    canvas.drawShadow(
      path.shift(const Offset(0, 6)),
      dark ? const Color(0x8A000000) : const Color(0x36000000),
      18.0,
      false,
    );
    canvas.drawShadow(
      path.shift(const Offset(0, 1)),
      dark ? const Color(0x40000000) : const Color(0x18000000),
      4.0,
      false,
    );
  }

  @override
  bool shouldRepaint(_BubbleShadowPainter old) =>
      old.caretX != caretX || old.dark != dark;
}

class _BubbleBorderPainter extends CustomPainter {
  const _BubbleBorderPainter({
    required this.caretX,
    required this.caretHeight,
    required this.radius,
    required this.innerRimColor,
    required this.outerStrokeColor,
  });

  final double caretX;
  final double caretHeight;
  final double radius;
  final Color innerRimColor;
  final Color outerStrokeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final innerPath = _buildUnifiedBubblePath(
      size,
      caretX: caretX,
      caretHeight: caretHeight,
      radius: radius,
      inset: 1.0,
    );
    canvas.drawPath(
      innerPath,
      Paint()
        ..color = innerRimColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    final outerPath = _buildUnifiedBubblePath(
      size,
      caretX: caretX,
      caretHeight: caretHeight,
      radius: radius,
      inset: 0.35,
    );
    canvas.drawPath(
      outerPath,
      Paint()
        ..color = outerStrokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75,
    );
  }

  @override
  bool shouldRepaint(_BubbleBorderPainter old) =>
      old.caretX != caretX ||
      old.innerRimColor != innerRimColor ||
      old.outerStrokeColor != outerStrokeColor;
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.color});

  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
        color: color,
        decoration: TextDecoration.none,
      ),
    ),
  );
}

class _TileGlyphRow extends StatelessWidget {
  const _TileGlyphRow({
    required this.items,
    required this.fg,
    required this.accent,
    required this.onSelect,
  });

  final List<({WindowTilePreset preset, String label})> items;
  final Color fg;
  final Color accent;
  final ValueChanged<WindowTilePreset> onSelect;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: <Widget>[
      for (final item in items)
        _MacTileIconButton(
          preset: item.preset,
          semanticLabel: item.label,
          fg: fg,
          accent: accent,
          onTap: () => onSelect(item.preset),
        ),
    ],
  );
}

class _MacTileIconButton extends StatefulWidget {
  const _MacTileIconButton({
    required this.preset,
    required this.semanticLabel,
    required this.fg,
    required this.accent,
    required this.onTap,
  });

  final WindowTilePreset preset;
  final String semanticLabel;
  final Color fg;
  final Color accent;
  final VoidCallback onTap;

  @override
  State<_MacTileIconButton> createState() => _MacTileIconButtonState();
}

class _MacTileIconButtonState extends State<_MacTileIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final frameColor = _hovered
        ? const Color(0xFFFFFFFF)
        : widget.fg.withValues(alpha: 0.88);
    final fillColor = _hovered
        ? const Color(0xFFFFFFFF)
        : widget.fg.withValues(alpha: 0.88);
    final secondaryColor = _hovered
        ? const Color(0x7AFFFFFF)
        : widget.fg.withValues(alpha: 0.30);

    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 85),
            width: 54,
            height: 36,
            decoration: BoxDecoration(
              color: _hovered ? widget.accent : const Color(0x00000000),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Center(
              child: SizedBox(
                width: 36,
                height: 24,
                child: CustomPaint(
                  painter: _TileGlyphPainter(
                    preset: widget.preset,
                    frameColor: frameColor,
                    fillColor: fillColor,
                    secondaryFillColor: secondaryColor,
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

class _FullScreenTriggerRow extends StatelessWidget {
  const _FullScreenTriggerRow({
    required this.label,
    required this.highlighted,
    required this.fg,
    required this.accent,
    required this.onHoverChanged,
    required this.onTap,
  });

  final String label;
  final bool highlighted;
  final Color fg;
  final Color accent;
  final ValueChanged<bool> onHoverChanged;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textColor = highlighted ? const Color(0xFFFFFFFF) : fg;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: MouseRegion(
        onEnter: (_) => onHoverChanged(true),
        onExit: (_) => onHoverChanged(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 85),
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: highlighted ? accent : const Color(0x00000000),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 19,
                  height: 14,
                  child: CustomPaint(
                    painter: _TileGlyphPainter(
                      preset: WindowTilePreset.arrangeLeftRight,
                      frameColor: textColor.withValues(alpha: 0.92),
                      fillColor: textColor.withValues(alpha: 0.85),
                      secondaryFillColor: textColor.withValues(alpha: 0.25),
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.0,
                      fontWeight: FontWeight.w500,
                      color: textColor,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                CustomPaint(
                  size: const Size(7, 11),
                  painter: _ChevronRightPainter(
                    color: textColor.withValues(alpha: 0.82),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SubmenuOptionRow extends StatefulWidget {
  const _SubmenuOptionRow({
    required this.preset,
    required this.label,
    required this.fg,
    required this.accent,
    required this.onTap,
  });

  final WindowTilePreset preset;
  final String label;
  final Color fg;
  final Color accent;
  final VoidCallback onTap;

  @override
  State<_SubmenuOptionRow> createState() => _SubmenuOptionRowState();
}

class _SubmenuOptionRowState extends State<_SubmenuOptionRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final textColor = _hovered ? const Color(0xFFFFFFFF) : widget.fg;
    return Semantics(
      button: true,
      label: widget.label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 85),
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: _hovered ? widget.accent : const Color(0x00000000),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 19,
                  height: 14,
                  child: CustomPaint(
                    painter: _TileGlyphPainter(
                      preset: widget.preset,
                      frameColor: textColor.withValues(alpha: 0.92),
                      fillColor: textColor.withValues(alpha: 0.85),
                      secondaryFillColor: textColor.withValues(alpha: 0.25),
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.0,
                      fontWeight: FontWeight.w500,
                      color: textColor,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChevronRightPainter extends CustomPainter {
  const _ChevronRightPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(1.5, 1.5)
      ..lineTo(size.width - 1.5, size.height / 2)
      ..lineTo(1.5, size.height - 1.5);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_ChevronRightPainter old) => old.color != color;
}

class _TileMiniButton extends StatefulWidget {
  const _TileMiniButton({
    required this.preset,
    required this.semanticLabel,
    required this.fg,
    required this.accent,
    required this.hoverBg,
    required this.onTap,
  });

  final WindowTilePreset preset;
  final String semanticLabel;
  final Color fg;
  final Color accent;
  final Color hoverBg;
  final VoidCallback onTap;

  @override
  State<_TileMiniButton> createState() => _TileMiniButtonState();
}

class _TileMiniButtonState extends State<_TileMiniButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: 20,
            height: 16,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(
              color: _hovered ? widget.hoverBg : const Color(0x00000000),
              borderRadius: BorderRadius.circular(4),
            ),
            child: CustomPaint(
              painter: _TileGlyphPainter(
                preset: widget.preset,
                frameColor: widget.fg.withValues(alpha: _hovered ? 0.95 : 0.72),
                fillColor: _hovered
                    ? widget.accent
                    : widget.fg.withValues(alpha: 0.48),
                secondaryFillColor: widget.fg.withValues(alpha: 0.22),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TileGlyphPainter extends CustomPainter {
  const _TileGlyphPainter({
    required this.preset,
    required this.frameColor,
    required this.fillColor,
    required this.secondaryFillColor,
  });

  final WindowTilePreset preset;
  final Color frameColor;
  final Color fillColor;
  final Color secondaryFillColor;

  @override
  void paint(Canvas canvas, Size size) {
    final compact = size.width < 24;
    final strokeW = compact ? 1.15 : 1.5;
    final outerRadius = compact ? 2.4 : 4.2;
    final outer = Rect.fromLTWH(
      strokeW / 2,
      strokeW / 2,
      size.width - strokeW,
      size.height - strokeW,
    );
    final framePaint = Paint()
      ..color = frameColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW;
    final primaryPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    final secondaryPaint = Paint()
      ..color = secondaryFillColor
      ..style = PaintingStyle.fill;

    canvas.drawRRect(
      RRect.fromRectAndRadius(outer, Radius.circular(outerRadius)),
      framePaint,
    );

    final inset = compact ? 1.8 : 2.5;
    final inner = outer.deflate(inset);
    final gap = compact ? 1.3 : 2.0;
    final halfW = math.max(1.0, (inner.width - gap) / 2.0);
    final halfH = math.max(1.0, (inner.height - gap) / 2.0);
    final cellR = Radius.circular(compact ? 1.0 : 2.0);

    void drawPrimary(Rect r) =>
        canvas.drawRRect(RRect.fromRectAndRadius(r, cellR), primaryPaint);

    void drawSecondary(Rect r) =>
        canvas.drawRRect(RRect.fromRectAndRadius(r, cellR), secondaryPaint);

    switch (preset) {
      case WindowTilePreset.leftHalf || WindowTilePreset.fullscreenLeft:
        drawPrimary(Rect.fromLTWH(inner.left, inner.top, halfW, inner.height));
      case WindowTilePreset.rightHalf || WindowTilePreset.fullscreenRight:
        drawPrimary(
          Rect.fromLTWH(inner.left + halfW + gap, inner.top, halfW, inner.height),
        );
      case WindowTilePreset.topHalf:
        drawPrimary(Rect.fromLTWH(inner.left, inner.top, inner.width, halfH));
      case WindowTilePreset.bottomHalf:
        drawPrimary(
          Rect.fromLTWH(inner.left, inner.top + halfH + gap, inner.width, halfH),
        );
      case WindowTilePreset.center:
        drawPrimary(inner.deflate(2.0));
      case WindowTilePreset.maximize || WindowTilePreset.fullscreen:
        drawPrimary(inner);
      case WindowTilePreset.arrangeLeftRight:
        drawPrimary(Rect.fromLTWH(inner.left, inner.top, halfW, inner.height));
        drawSecondary(
          Rect.fromLTWH(inner.left + halfW + gap, inner.top, halfW, inner.height),
        );
      case WindowTilePreset.arrangeThreePane:
        drawPrimary(Rect.fromLTWH(inner.left, inner.top, halfW, inner.height));
        drawSecondary(
          Rect.fromLTWH(inner.left + halfW + gap, inner.top, halfW, halfH),
        );
        drawSecondary(
          Rect.fromLTWH(
            inner.left + halfW + gap,
            inner.top + halfH + gap,
            halfW,
            halfH,
          ),
        );
      case WindowTilePreset.arrangeQuarters:
        drawPrimary(Rect.fromLTWH(inner.left, inner.top, halfW, halfH));
        drawPrimary(
          Rect.fromLTWH(inner.left + halfW + gap, inner.top, halfW, halfH),
        );
        drawPrimary(
          Rect.fromLTWH(inner.left, inner.top + halfH + gap, halfW, halfH),
        );
        drawPrimary(
          Rect.fromLTWH(
            inner.left + halfW + gap,
            inner.top + halfH + gap,
            halfW,
            halfH,
          ),
        );
    }
  }

  @override
  bool shouldRepaint(_TileGlyphPainter old) =>
      old.preset != preset ||
      old.frameColor != frameColor ||
      old.fillColor != fillColor ||
      old.secondaryFillColor != secondaryFillColor;
}
