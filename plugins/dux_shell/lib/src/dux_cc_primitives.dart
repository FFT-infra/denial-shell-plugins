import 'dart:io';

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';

import 'dux_theme.dart';

/// 1:1 translation of `Modules/ControlCenter/CcMetrics.qml`.
abstract final class DuxCcMetrics {
  static const int defaultColumns = 7;
  static const double sheetPadding = 14.0;
  static const double gridGap = 8.0;
  static const double tileHeight = 64.0;
  static const double smallRowHeight = 48.0;
  static const double iconBoxSize = 46.0;
  static const double tilePadding = 9.0;
  static const double pillRadius = 32.0;
  static const double tileActiveRadius = 22.0;
  static const double iconBoxActiveRadius = 14.0;
  static const double pressRadius = 14.0;
  static const double detailBandRadius = 20.0;
  static const double sliderTrackHeight = 24.0;
  static const double sliderActionSize = 44.0;
  static const double sheetWidthDefault = 520.0;

  /// `sheetWidthFor(columns)`: padding on both sides, one tile per column,
  /// and the gaps between columns.
  static double sheetWidthFor(int columns) =>
      sheetPadding * 2 + columns * tileHeight + (columns - 1) * gridGap;
}

/// 1:1 translation of `Modules/ControlCenter/Widgets/CcTile.qml`.
///
/// Supports three authentic Dux tile modes:
/// - **Split expandable tile (`hasIconBox: true`)**: left circular/squircle
///   icon box toggles the state (and morphs circle -> 13px squircle when active),
///   while tapping the right body expands/collapses the inline `DuxCcDetailBand`.
/// - **Full toggle tile (`hasIconBox: false`, `small: false`)**: tapping anywhere
///   toggles state; when active, the entire pill fills with `primary` pastel
///   accent and dark ink, morphing corner radius from `28px -> 18px`.
/// - **Compact icon button (`small: true`)**: square/circular 42px action pill
///   (`settings`, `lock`, `power`, `colorPicker`, `edit`).
class DuxCcTile extends StatefulWidget {
  const DuxCcTile({
    required this.icon,
    required this.title,
    this.subtitle = '',
    this.active = false,
    this.hasIconBox = false,
    this.expanded = false,
    this.small = false,
    this.tall = false,
    this.available = true,
    this.editMode = false,
    this.onTap,
    this.onExpandTap,
    this.onWheel,
    this.onMoveLeft,
    this.onMoveRight,
    this.onHide,
    this.semanticLabel,
    super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool active;
  final bool hasIconBox;
  final bool expanded;
  final bool small;
  final bool tall;
  final bool available;
  final bool editMode;
  final VoidCallback? onTap;
  final VoidCallback? onExpandTap;
  final ValueChanged<double>? onWheel;
  final VoidCallback? onMoveLeft;
  final VoidCallback? onMoveRight;
  final VoidCallback? onHide;
  final String? semanticLabel;

  @override
  State<DuxCcTile> createState() => _DuxCcTileState();
}

class _DuxCcTileState extends State<DuxCcTile>
    with SingleTickerProviderStateMixin {
  bool _bodyHover = false;
  bool _bodyPressed = false;
  bool _boxHover = false;
  bool _boxPressed = false;
  Offset? _rippleOrigin;
  late final AnimationController _rippleCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  @override
  void dispose() {
    _rippleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final height = widget.tall
        ? (DuxCcMetrics.tileHeight * 2 + DuxCcMetrics.gridGap)
        : widget.small
        ? DuxCcMetrics.smallRowHeight
        : DuxCcMetrics.tileHeight;
    final showsActive = widget.active && widget.available;
    final bodyActive = showsActive && !widget.hasIconBox;

    final bodyBg = !widget.available
        ? c.ccPillInactiveBg.withValues(alpha: 0.45)
        : bodyActive
        ? (_bodyHover
              ? Color.lerp(c.ccTileActiveBg, const Color(0xFFFFFFFF), 0.08)!
              : c.ccTileActiveBg)
        : (_bodyHover || widget.expanded
              ? c.ccPillHoverBg
              : c.ccPillInactiveBg);

    final bodyRadius = _bodyPressed
        ? DuxCcMetrics.pressRadius
        : (bodyActive || widget.expanded)
        ? DuxCcMetrics.tileActiveRadius
        : (height / 2);

    final titleColor = !widget.available
        ? c.textMuted.withValues(alpha: 0.55)
        : bodyActive
        ? c.ccTileActiveText
        : c.text;
    final subtitleColor = !widget.available
        ? c.textMuted.withValues(alpha: 0.45)
        : bodyActive
        ? c.ccTileActiveText.withValues(alpha: 0.82)
        : c.textMuted;

    // Authentic Dux tiles are borderless pure tonal M3; only edit and expand
    // states draw an accent ring.
    final borderColor = widget.editMode
        ? c.primary.withValues(alpha: 0.65)
        : widget.expanded
        ? c.primary.withValues(alpha: 0.60)
        : const Color(0x00000000);

    Widget content;
    if (widget.small) {
      content = Center(
        child: BarGlyph(
          widget.icon,
          size: 16,
          color: bodyActive ? c.ccTileActiveText : c.text,
        ),
      );
    } else if (widget.hasIconBox) {
      final boxBg = showsActive
          ? (_boxHover
                ? Color.lerp(c.ccTileActiveBg, const Color(0xFFFFFFFF), 0.08)!
                : c.ccTileActiveBg)
          : (_boxHover ? c.ccPillHoverBg : c.ccIconBoxInactiveBg);
      final boxIconColor = showsActive ? c.ccTileActiveText : c.text;
      final boxRadius = _boxPressed
          ? 10.0
          : showsActive
          ? DuxCcMetrics.iconBoxActiveRadius
          : (DuxCcMetrics.iconBoxSize / 2);

      content = Padding(
        padding: const EdgeInsets.symmetric(horizontal: DuxCcMetrics.tilePadding),
        child: Row(
          children: <Widget>[
            MouseRegion(
              cursor: widget.available && !widget.editMode
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.basic,
              onEnter: (_) => setState(() => _boxHover = true),
              onExit: (_) => setState(() {
                _boxHover = false;
                _boxPressed = false;
              }),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (_) => setState(() => _boxPressed = true),
                onTapUp: (_) => setState(() => _boxPressed = false),
                onTapCancel: () => setState(() => _boxPressed = false),
                onTap: widget.editMode || !widget.available ? null : widget.onTap,
                child: AnimatedContainer(
                  duration: DuxBarMetrics.fastSpatial,
                  curve: Curves.easeOutCubic,
                  width: DuxCcMetrics.iconBoxSize,
                  height: DuxCcMetrics.iconBoxSize,
                  decoration: BoxDecoration(
                    color: boxBg,
                    borderRadius: BorderRadius.circular(boxRadius),
                  ),
                  child: Center(
                    child: BarGlyph(widget.icon, size: 17, color: boxIconColor),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: titleColor,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  if (widget.subtitle.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 1.5),
                    Text(
                      widget.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
                        color: subtitleColor,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // Upstream CcTile draws no chevron: the icon box toggles, the body
            // opens the inline detail band.
          ],
        ),
      );
    } else {
      content = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: <Widget>[
            BarGlyph(
              widget.icon,
              size: 17,
              color: bodyActive ? c.ccTileActiveText : c.text,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: titleColor,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  if (widget.subtitle.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 1.5),
                    Text(
                      widget.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
                        color: subtitleColor,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

    final tapTarget = widget.hasIconBox
        ? (widget.onExpandTap ?? widget.onTap)
        : widget.onTap;

    Widget tile = Semantics(
      button: true,
      label: widget.semanticLabel ?? widget.title,
      child: Listener(
        onPointerSignal: widget.onWheel == null
            ? null
            : (signal) {
                if (signal is PointerScrollEvent && signal.scrollDelta.dy != 0) {
                  widget.onWheel!(signal.scrollDelta.dy);
                }
              },
        child: MouseRegion(
          cursor: widget.available && !widget.editMode
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter: (_) => setState(() => _bodyHover = true),
          onExit: (_) => setState(() {
            _bodyHover = false;
            _bodyPressed = false;
          }),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) {
              if (!widget.editMode && widget.available) {
                setState(() => _bodyPressed = true);
                _rippleOrigin = details.localPosition;
                _rippleCtrl.forward(from: 0.0);
              }
            },
            onTapUp: (_) => setState(() => _bodyPressed = false),
            onTapCancel: () => setState(() => _bodyPressed = false),
            onTap: widget.editMode || !widget.available ? null : tapTarget,
            child: AnimatedScale(
              scale: _bodyPressed ? 0.965 : 1.0,
              duration: DuxBarMetrics.fastSpatial,
              curve: DuxBarMetrics.fastSpatialCurve,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(bodyRadius),
                child: Stack(
                  children: <Widget>[
                    AnimatedContainer(
                      duration: DuxBarMetrics.fastSpatial,
                      curve: DuxBarMetrics.fastSpatialCurve,
                      height: height,
                      decoration: BoxDecoration(
                        color: bodyBg,
                        borderRadius: BorderRadius.circular(bodyRadius),
                        border: borderColor.a > 0
                            ? Border.all(
                                color: borderColor,
                                width: widget.editMode || widget.expanded
                                    ? 1.2
                                    : 1.0,
                              )
                            : null,
                      ),
                      child: content,
                    ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: AnimatedBuilder(
                          animation: _rippleCtrl,
                          builder: (_, _) => CustomPaint(
                            painter: DuxStateLayerPainter(
                              origin: _rippleOrigin,
                              progress: _rippleCtrl.value,
                              color: bodyActive ? c.ccTileActiveText : c.text,
                              hovered: _bodyHover,
                              pressed: _bodyPressed,
                            ),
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
      ),
    );

    if (!widget.editMode) return tile;

    return _wrapWithEditBadges(c, tile);
  }

  Widget _wrapWithEditBadges(DuxThemeColors c, Widget tile) {
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        tile,
        Positioned(
          right: 4,
          top: 4,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (widget.onMoveLeft != null)
                _editBadge(c, KitIcons.chevronLeft, widget.onMoveLeft!),
              if (widget.onMoveRight != null) ...<Widget>[
                const SizedBox(width: 3),
                _editBadge(c, KitIcons.chevronRight, widget.onMoveRight!),
              ],
              if (widget.onHide != null) ...<Widget>[
                const SizedBox(width: 3),
                _editBadge(c, KitIcons.xmark, widget.onHide!, danger: true),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _editBadge(
    DuxThemeColors c,
    IconData icon,
    VoidCallback onTap, {
    bool danger = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: danger ? c.danger : c.popoutBg.withValues(alpha: 0.92),
          shape: BoxShape.circle,
          border: Border.all(
            color: danger ? c.danger : c.primary.withValues(alpha: 0.7),
          ),
        ),
        child: Center(
          child: BarGlyph(
            icon,
            size: 9,
            color: danger ? c.onError : c.text,
          ),
        ),
      ),
    );
  }
}

/// 1:1 translation of `Modules/ControlCenter/Widgets/CcSliderRow.qml`.
///
/// Renders a circular left action button (`40px`) + rounded capsule track with
/// `primary` fill, crisp thumb indicator, drag/tap/wheel input, and percentage
/// readout.
class DuxCcSliderRow extends StatefulWidget {
  const DuxCcSliderRow({
    required this.icon,
    required this.value,
    required this.label,
    required this.onChanged,
    this.onCommit,
    this.onIconTap,
    this.onExpandTap,
    this.expanded = false,
    this.enabled = true,
    this.muted = false,
    super.key,
  });

  final IconData icon;
  final double value;
  final String label;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onCommit;
  final VoidCallback? onIconTap;
  final VoidCallback? onExpandTap;
  final bool expanded;
  final bool enabled;
  final bool muted;

  @override
  State<DuxCcSliderRow> createState() => _DuxCcSliderRowState();
}

class _DuxCcSliderRowState extends State<DuxCcSliderRow> {
  double? _dragValue;
  bool _iconHover = false;

  double _valueForLocalX(double dx, double width) {
    if (width <= 0) return widget.value;
    return (dx / width).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final v = (_dragValue ?? widget.value).clamp(0.0, 1.0);
    final pct = (v * 100).round();

    return Semantics(
      label: '${widget.label} $pct%',
      child: Listener(
        onPointerSignal: (signal) {
          if (!widget.enabled) return;
          if (signal is PointerScrollEvent && signal.scrollDelta.dy != 0) {
            final next = (v + (signal.scrollDelta.dy < 0 ? 0.05 : -0.05))
                .clamp(0.0, 1.0);
            widget.onChanged(next);
            widget.onCommit?.call(next);
          }
        },
        child: SizedBox(
          height: DuxCcMetrics.sliderActionSize,
          child: Row(
            children: <Widget>[
              MouseRegion(
                cursor: widget.enabled
                    ? SystemMouseCursors.click
                    : SystemMouseCursors.basic,
                onEnter: (_) => setState(() => _iconHover = true),
                onExit: (_) => setState(() => _iconHover = false),
                child: GestureDetector(
                  onTap: widget.enabled ? widget.onIconTap : null,
                  child: AnimatedContainer(
                    duration: DuxBarMetrics.fastSpatial,
                    width: DuxCcMetrics.sliderActionSize,
                    height: DuxCcMetrics.sliderActionSize,
                    decoration: BoxDecoration(
                      color: widget.muted
                          ? c.ccPillInactiveBg
                          : _iconHover
                          ? c.ccPillHoverBg
                          : c.ccPillInactiveBg,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: BarGlyph(
                        widget.icon,
                        size: 17,
                        color: !widget.enabled || widget.muted
                            ? c.textMuted
                            : c.text,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final trackWidth = constraints.maxWidth;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: !widget.enabled
                          ? null
                          : (d) {
                              final next = _valueForLocalX(
                                d.localPosition.dx,
                                trackWidth,
                              );
                              setState(() => _dragValue = next);
                              widget.onChanged(next);
                              widget.onCommit?.call(next);
                              setState(() => _dragValue = null);
                            },
                      onHorizontalDragStart: !widget.enabled
                          ? null
                          : (d) {
                              final next = _valueForLocalX(
                                d.localPosition.dx,
                                trackWidth,
                              );
                              setState(() => _dragValue = next);
                              widget.onChanged(next);
                            },
                      onHorizontalDragUpdate: !widget.enabled
                          ? null
                          : (d) {
                              final next = _valueForLocalX(
                                d.localPosition.dx,
                                trackWidth,
                              );
                              setState(() => _dragValue = next);
                              widget.onChanged(next);
                            },
                      onHorizontalDragEnd: !widget.enabled
                          ? null
                          : (_) {
                              final committed = _dragValue ?? widget.value;
                              widget.onCommit?.call(committed);
                              setState(() => _dragValue = null);
                            },
                      child: Container(
                        height: DuxCcMetrics.sliderTrackHeight,
                        decoration: BoxDecoration(
                          color: c.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(
                            DuxCcMetrics.sliderTrackHeight / 2,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          alignment: Alignment.centerLeft,
                          children: <Widget>[
                            FractionallySizedBox(
                              widthFactor: widget.muted ? 0.0 : v.clamp(0.0, 1.0),
                              heightFactor: 1.0,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: widget.enabled
                                      ? (widget.muted ? c.danger : c.primary)
                                      : c.textMuted.withValues(alpha: 0.35),
                                  borderRadius: BorderRadius.circular(
                                    DuxCcMetrics.sliderTrackHeight / 2,
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              child: Row(
                                children: <Widget>[
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1,
                                    ),
                                    decoration: (!widget.muted && v > 0.42 && v < 0.85)
                                        ? BoxDecoration(
                                            color: c.surfaceContainerLowest
                                                .withValues(alpha: 0.72),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          )
                                        : null,
                                    child: Text(
                                      widget.enabled ? '$pct%' : '--',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: (!widget.muted && v >= 0.85)
                                            ? c.onPrimary
                                            : c.text,
                                        fontFeatures: const <FontFeature>[
                                          FontFeature.tabularFigures(),
                                        ],
                                        decoration: TextDecoration.none,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (widget.onExpandTap != null) ...<Widget>[
                const SizedBox(width: 6),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onExpandTap,
                  child: AnimatedContainer(
                    duration: DuxBarMetrics.fastSpatial,
                    width: 28,
                    height: DuxCcMetrics.sliderActionSize,
                    decoration: BoxDecoration(
                      color: widget.expanded
                          ? c.secondaryContainer
                          : c.ccPillInactiveBg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: BarGlyph(
                        widget.expanded
                            ? KitIcons.chevronUp
                            : KitIcons.chevronDown,
                        size: 11,
                        color: widget.expanded
                            ? c.onSecondaryContainer
                            : c.textMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 1:1 translation of `Modules/ControlCenter/Widgets/UserTile.qml` +
/// `UserIdentity.qml`. Caches `/proc/uptime` once on mount (zero sync I/O in build).
class DuxCcUserTile extends StatefulWidget {
  const DuxCcUserTile({super.key});

  @override
  State<DuxCcUserTile> createState() => _DuxCcUserTileState();
}

class _DuxCcUserTileState extends State<DuxCcUserTile> {
  late final String _name;
  late final String _host;
  late final int _uptimeSeconds;

  @override
  void initState() {
    super.initState();
    final user = Platform.environment['USER']?.trim();
    _name = (user != null && user.isNotEmpty) ? user : 'denial';
    _host = Platform.localHostname;
    _uptimeSeconds = _readUptimeSeconds();
  }

  int _readUptimeSeconds() {
    try {
      final raw = File('/proc/uptime').readAsStringSync().trim();
      return double.tryParse(raw.split(' ').first)?.floor() ?? 0;
    } on Object {
      return 0;
    }
  }

  String _formatUptime(bool zh) {
    final secs = _uptimeSeconds;
    if (secs <= 0) return '';
    final days = secs ~/ 86400;
    final hrs = (secs % 86400) ~/ 3600;
    final mins = (secs % 3600) ~/ 60;
    if (zh) {
      if (days > 0) return '已运行 $days天 $hrs小时';
      if (hrs > 0) return '已运行 $hrs小时 $mins分钟';
      return '已运行 $mins分钟';
    }
    if (days > 0) return 'up ${days}d ${hrs}h';
    if (hrs > 0) return 'up ${hrs}h ${mins}m';
    return 'up ${mins}m';
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final initial = _name.substring(0, 1).toUpperCase();
    final uptime = _formatUptime(zh);
    final sub = uptime.isNotEmpty ? '$_host - $uptime' : _host;

    return SizedBox(
      height: DuxCcMetrics.iconBoxSize,
      child: Row(
        children: <Widget>[
          Container(
            width: DuxCcMetrics.iconBoxSize,
            height: DuxCcMetrics.iconBoxSize,
            decoration: BoxDecoration(
              color: c.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                initial,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: c.onPrimaryContainer,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  _name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: c.text,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: c.textMuted,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
