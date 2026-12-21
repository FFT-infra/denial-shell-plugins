import 'dart:async';

import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'mod_actions.dart';
import 'mod_eval.dart';
import 'mod_node_skin.dart';
import 'mod_node_style.dart';
import 'mod_painters.dart';
import 'mod_registry.dart';
import 'mod_schema.dart';
import 'shell_surface_runtime.dart';

export 'mod_node_style.dart';

typedef KitModNodeBuildFn =
    Widget Function(
      BuildContext context,
      KitModNode node,
      Map<String, Object?> evalContext,
    );

typedef KitModTogglePopoverFn =
    void Function(KitModNode node, Map<String, Object?> evalContext);

Widget buildKitModRing(
  BuildContext context, {
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Color fg,
  required bool isBar,
}) {
  final theme = context.shellTheme;
  final maxV = node.maxValue <= 0 ? 100.0 : node.maxValue;
  final ratio = (evalKitModNumber(node.valueExpr, ctx) / maxV).clamp(0.0, 1.0);
  final dim = node.width ?? (isBar ? 20.0 : 54.0);
  final label = node.text.isNotEmpty ? evalKitModTemplate(node.text, ctx) : '';
  return SizedBox(
    width: dim,
    height: dim,
    child: CustomPaint(
      painter: KitModRingPainter(
        progress: ratio,
        color: fg,
        trackColor: theme.colors.textPrimary.withValues(alpha: 0.14),
        strokeWidth: isBar ? 2.6 : 5.5,
      ),
      child: label.isEmpty
          ? null
          : Center(
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.fade,
                style: TextStyle(
                  fontSize: (dim * 0.24).clamp(9.0, 14.0),
                  fontWeight: FontWeight.w600,
                  color: theme.colors.textPrimary,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
    ),
  );
}

Widget buildKitModBar(
  BuildContext context, {
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Color fg,
  required bool isBar,
}) {
  final theme = context.shellTheme;
  final maxV = node.maxValue <= 0 ? 100.0 : node.maxValue;
  final ratio = (evalKitModNumber(node.valueExpr, ctx) / maxV).clamp(0.0, 1.0);
  final vertical = node.orientation == 'vertical';
  final trackColor = theme.colors.textPrimary.withValues(alpha: 0.13);

  if (node.barStyle == 'wavy') {
    final w = vertical
        ? (node.width ?? (isBar ? 12.0 : 14.0))
        : (node.width ?? (isBar ? 54.0 : double.infinity));
    final h = vertical
        ? (node.height ?? (isBar ? 54.0 : 96.0))
        : (node.height ?? (isBar ? 10.0 : 14.0));
    return SizedBox(
      width: w,
      height: h,
      child: CustomPaint(
        painter: KitModWavyBarPainter(
          progress: ratio,
          color: fg,
          trackColor: trackColor,
          vertical: vertical,
          strokeWidth: isBar ? 2.2 : 2.8,
        ),
      ),
    );
  }

  if (vertical) {
    final barW = node.width ?? (isBar ? 5.0 : 8.0);
    final barH = node.height ?? (isBar ? 54.0 : 96.0);
    return Container(
      width: barW,
      height: barH,
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(barW / 2),
      ),
      alignment: Alignment.bottomCenter,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: ratio),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        builder: (_, animR, _) => FractionallySizedBox(
          widthFactor: 1,
          heightFactor: animR.clamp(0.0, 1.0),
          child: Container(
            decoration: BoxDecoration(
              color: fg,
              borderRadius: BorderRadius.circular(barW / 2),
            ),
          ),
        ),
      ),
    );
  }

  final barH = node.height ?? (isBar ? 5.0 : 8.0);
  return Container(
    width: node.width ?? (isBar ? 54.0 : double.infinity),
    height: barH,
    decoration: BoxDecoration(
      color: trackColor,
      borderRadius: BorderRadius.circular(barH / 2),
    ),
    alignment: Alignment.centerLeft,
    child: TweenAnimationBuilder<double>(
      tween: Tween<double>(end: ratio),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      builder: (_, animR, _) => FractionallySizedBox(
        widthFactor: animR.clamp(0.0, 1.0),
        heightFactor: 1,
        child: Container(
          decoration: BoxDecoration(
            color: fg,
            borderRadius: BorderRadius.circular(barH / 2),
          ),
        ),
      ),
    ),
  );
}

Widget buildKitModChart(
  BuildContext context, {
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Color fg,
  required bool isBar,
  Color? inkOverride,
}) {
  final w = node.width ?? (isBar ? 56.0 : double.infinity);
  final h = node.height ?? (isBar ? 18.0 : 38.0);

  if (node.seriesExprs.isNotEmpty) {
    final defaultPalette = <Color>[
      fg,
      const Color(0xff30d158),
      const Color(0xffff9f0a),
      const Color(0xffbf5af2),
    ];
    final seriesList = <List<double>>[];
    final colors = <Color>[];
    for (var i = 0; i < node.seriesExprs.length; i++) {
      final pts = evalKitModSeries(node.seriesExprs[i], ctx);
      seriesList.add(
        pts.isNotEmpty ? pts : const <double>[18, 28, 22, 35, 31, 42, 36],
      );
      final cRole = i < node.seriesColors.length ? node.seriesColors[i] : '';
      colors.add(
        cRole.isNotEmpty
            ? resolveKitModColor(
                context,
                cRole,
                null,
                ctx,
                inkOverride: inkOverride,
              )
            : defaultPalette[i % defaultPalette.length],
      );
    }
    return SizedBox(
      width: w,
      height: h,
      child: CustomPaint(
        painter: KitModMultiSeriesChartPainter(
          seriesList: seriesList,
          colors: colors,
        ),
      ),
    );
  }

  final rawSeries = evalKitModSeries(node.seriesExpr, ctx);
  final series = rawSeries.isNotEmpty
      ? rawSeries
      : const <double>[18, 28, 22, 35, 31, 42, 36];
  return SizedBox(
    width: w,
    height: h,
    child: CustomPaint(
      painter: KitModSparklinePainter(series: series, color: fg),
    ),
  );
}

Widget buildKitModButton(
  BuildContext context, {
  required KitModSpec spec,
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Color fg,
  required Color? bg,
  required bool isBar,
  required ValueChanged<String>? onSelectNode,
  required KitModTogglePopoverFn onTogglePopover,
  required String surfaceId,
  required String outputName,
  required int? monitorId,
}) {
  final style = KitStyle.of(context);
  final theme = context.shellTheme;
  final rad = style.corner(node.radius ?? 10);
  final rawText = kitIsChinese(context) && node.zhText.isNotEmpty
      ? node.zhText
      : node.text;
  final textStr = evalKitModTemplate(rawText, ctx);
  final btnBg = bg ?? style.accent(theme);
  final btnFg = bg == null && node.colorRole == 'primary'
      ? style.onAccent(theme)
      : fg;
  final labelWidget = Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      if (node.icon.isNotEmpty) ...<Widget>[
        Icon(kitIconForName(node.icon), size: 14, color: btnFg),
        if (textStr.isNotEmpty) const SizedBox(width: 5),
      ],
      if (textStr.isNotEmpty)
        Flexible(
          child: Text(
            textStr,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: node.fontFamily.isNotEmpty
                  ? node.fontFamily
                  : style.fontFamily,
              package: node.fontFamily.isNotEmpty
                  ? null
                  : (style.fontFamily == null ? null : style.fontPackage),
              fontSize: (node.fontSize ?? 12.5) * style.fontScale,
              fontWeight: resolveKitModWeight(
                node.fontWeight == 'normal' ? 'semibold' : node.fontWeight,
                style,
              ),
              color: btnFg,
              shadows: resolveKitModTextShadows(context, node.textShadow, ctx),
              decoration: TextDecoration.none,
            ),
          ),
        ),
    ],
  );
  final borderRadius = resolveKitModBorderRadius(
    node,
    style,
    defaultRadius: node.radius ?? 10,
  );
  final Widget buttonFace = nodeHasRichSkin(node)
      ? buildKitModSkinnedBox(
          context,
          node: node.copyWith(padding: 0),
          ctx: ctx,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: node.padding > 0 ? node.padding : 10,
              vertical: isBar ? 3 : 7,
            ),
            child: labelWidget,
          ),
          baseBg: btnBg,
          baseBorder: resolveKitModBorder(context, node, ctx),
          isBar: isBar,
          isSelfSized: false,
          interactive: onSelectNode == null,
        )
      : Container(
          padding: EdgeInsets.symmetric(
            horizontal: node.padding > 0 ? node.padding : 10,
            vertical: isBar ? 3 : 7,
          ),
          decoration: BoxDecoration(
            color: btnBg,
            borderRadius: BorderRadius.circular(rad),
            border: resolveKitModBorder(context, node, ctx),
          ),
          child: labelWidget,
        );
  return Pressable(
    onTap: onSelectNode != null
        ? () => onSelectNode(node.id)
        : () => unawaited(
            runKitModAction(
              context,
              spec,
              node.onTap,
              evalContext: ctx,
              onOpenPopover: node.popoverContent != null
                  ? () => onTogglePopover(node, ctx)
                  : null,
              surfaceId: surfaceId.isNotEmpty ? surfaceId : null,
              outputName: outputName.isNotEmpty ? outputName : null,
              monitorId: monitorId,
            ),
          ),
    scale: 0.96,
    shape: borderRadius,
    child: buttonFace,
  );
}

Widget buildKitModToggle(
  BuildContext context, {
  required KitModSpec spec,
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Color fg,
  required bool isBar,
  required bool interactive,
  required ValueChanged<String>? onSelectNode,
  required String surfaceId,
  required String outputName,
  required int? monitorId,
}) {
  final style = KitStyle.of(context);
  final val = evalKitModBool(node.valueExpr, ctx);
  final action = node.onChanged ??
      node.onTap ??
      const KitModAction(kind: KitModActionKind.toggleState, key: 'active');
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      if (node.text.isNotEmpty) ...<Widget>[
        Flexible(
          child: Text(
            evalKitModTemplate(node.text, ctx),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: (node.fontSize ?? 13.0) * style.fontScale,
              fontWeight: resolveKitModWeight(node.fontWeight, style),
              color: fg,
              decoration: TextDecoration.none,
            ),
          ),
        ),
        SizedBox(width: node.gap),
      ],
      KitSwitch(
        value: val,
        compact: true,
        onChanged: onSelectNode != null
            ? (_) => onSelectNode(node.id)
            : interactive
            ? (next) => unawaited(
                runKitModAction(
                  context,
                  spec,
                  action,
                  evalContext: ctx,
                  newValue: next,
                  surfaceId: surfaceId.isNotEmpty ? surfaceId : null,
                  outputName: outputName.isNotEmpty ? outputName : null,
                  monitorId: monitorId,
                ),
              )
            : null,
      ),
    ],
  );
}

Widget buildKitModSlider(
  BuildContext context, {
  required KitModSpec spec,
  required KitModNode node,
  required Map<String, Object?> ctx,
  required bool isBar,
  required bool interactive,
  required ValueChanged<String>? onSelectNode,
  required String surfaceId,
  required String outputName,
  required int? monitorId,
}) {
  final maxV = node.maxValue <= 0 ? 100.0 : node.maxValue;
  final norm = (evalKitModNumber(node.valueExpr, ctx) / maxV).clamp(0.0, 1.0);
  final action = node.onChanged ??
      const KitModAction(kind: KitModActionKind.setStateValue, key: 'value');
  final ValueChanged<double> handleChange = onSelectNode != null
      ? (_) => onSelectNode(node.id)
      : interactive
      ? (v) => unawaited(
          runKitModAction(
            context,
            spec,
            action,
            evalContext: ctx,
            newValue: (v * maxV).round(),
            surfaceId: surfaceId.isNotEmpty ? surfaceId : null,
            outputName: outputName.isNotEmpty ? outputName : null,
            monitorId: monitorId,
          ),
        )
      : (_) {};

  final isM3Expressive =
      node.barStyle == 'm3Expressive' ||
      node.atomOptions['style'] == 'm3Expressive';
  final Widget slider;
  if (isM3Expressive) {
    final theme = context.shellTheme;
    final activeColor = node.colorRole.isNotEmpty
        ? resolveKitModColor(context, node.colorRole, node.customColorRgb, ctx)
        : theme.accent;
    final trackColor = node.bgRole.isNotEmpty && node.bgRole != 'none'
        ? resolveKitModColor(context, node.bgRole, null, ctx)
        : theme.colors.textPrimary.withValues(alpha: 0.16);
    final trackH = (node.height ?? 24.0).clamp(12.0, 48.0);
    slider = IgnorePointer(
      ignoring: !interactive && onSelectNode == null,
      child: _M3ExpressiveSlider(
        value: norm,
        activeColor: activeColor,
        trackColor: trackColor,
        trackHeight: trackH,
        onChanged: handleChange,
      ),
    );
  } else {
    slider = IgnorePointer(
      ignoring: !interactive && onSelectNode == null,
      child: KitSlider(
        value: norm,
        inList: true,
        onChanged: handleChange,
      ),
    );
  }
  if (node.orientation == 'vertical') {
    final trackLen = node.height ?? (isBar ? 80.0 : 120.0);
    final trackW = node.width ?? 28.0;
    return SizedBox(
      width: trackW,
      height: trackLen,
      child: RotatedBox(quarterTurns: 3, child: slider),
    );
  }
  return ConstrainedBox(
    constraints: BoxConstraints(
      minWidth: isBar ? 64 : 88,
      maxWidth: node.width ?? (isBar ? 110 : 380),
    ),
    child: slider,
  );
}

/// Generic Material 3 Expressive segmented thick-track slider with a vertical
/// pill handle, handle gaps, crisp inner corners, and end-stop indicator dot.
class _M3ExpressiveSlider extends StatefulWidget {
  const _M3ExpressiveSlider({
    required this.value,
    required this.activeColor,
    required this.trackColor,
    required this.trackHeight,
    required this.onChanged,
  });

  final double value;
  final Color activeColor;
  final Color trackColor;
  final double trackHeight;
  final ValueChanged<double> onChanged;

  @override
  State<_M3ExpressiveSlider> createState() => _M3ExpressiveSliderState();
}

class _M3ExpressiveSliderState extends State<_M3ExpressiveSlider> {
  double? _dragValue;
  bool _pressed = false;

  void _updateFromLocalX(double dx, double width) {
    if (width <= 1) return;
    final next = (dx / width).clamp(0.0, 1.0);
    setState(() => _dragValue = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final val = (_dragValue ?? widget.value).clamp(0.0, 1.0);
    final totalH = widget.trackHeight + 10.0;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 160.0;
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerSignal: (event) {
              if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
                final step = event.scrollDelta.dy < 0 ? 0.05 : -0.05;
                final next = (val + step).clamp(0.0, 1.0);
                widget.onChanged(next);
              }
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) {
                setState(() => _pressed = true);
                _updateFromLocalX(d.localPosition.dx, w);
              },
              onTapUp: (_) => setState(() {
                _pressed = false;
                _dragValue = null;
              }),
              onHorizontalDragStart: (d) {
                setState(() => _pressed = true);
                _updateFromLocalX(d.localPosition.dx, w);
              },
              onHorizontalDragUpdate: (d) =>
                  _updateFromLocalX(d.localPosition.dx, w),
              onHorizontalDragEnd: (_) => setState(() {
                _pressed = false;
                _dragValue = null;
              }),
              onHorizontalDragCancel: () => setState(() {
                _pressed = false;
                _dragValue = null;
              }),
              child: SizedBox(
                width: w,
                height: totalH,
                child: CustomPaint(
                  painter: _M3ExpressiveSliderPainter(
                    value: val,
                    activeColor: widget.activeColor,
                    trackColor: widget.trackColor,
                    trackHeight: widget.trackHeight,
                    pressed: _pressed,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _M3ExpressiveSliderPainter extends CustomPainter {
  const _M3ExpressiveSliderPainter({
    required this.value,
    required this.activeColor,
    required this.trackColor,
    required this.trackHeight,
    required this.pressed,
  });

  final double value;
  final Color activeColor;
  final Color trackColor;
  final double trackHeight;
  final bool pressed;

  @override
  void paint(Canvas canvas, Size size) {
    final handleW = pressed ? 2.5 : 4.0;
    const handleGap = 5.0;
    const innerR = 2.5;
    final outerR = trackHeight / 2;
    final cy = size.height / 2;
    final trackTop = cy - trackHeight / 2;
    final trackBot = cy + trackHeight / 2;
    final usableW = (size.width - handleW).clamp(1.0, double.infinity);
    final handleCx = handleW / 2 + usableW * value;

    final leftEnd = handleCx - handleW / 2 - handleGap;
    if (leftEnd > 1.5) {
      final activeRect = Rect.fromLTRB(0, trackTop, leftEnd, trackBot);
      final rrect = RRect.fromRectAndCorners(
        activeRect,
        topLeft: Radius.circular(outerR),
        bottomLeft: Radius.circular(outerR),
        topRight: const Radius.circular(innerR),
        bottomRight: const Radius.circular(innerR),
      );
      canvas.drawRRect(rrect, Paint()..color = activeColor);
    }

    final rightStart = handleCx + handleW / 2 + handleGap;
    if (rightStart < size.width - 1.5) {
      final inactiveRect = Rect.fromLTRB(
        rightStart,
        trackTop,
        size.width,
        trackBot,
      );
      final rrect = RRect.fromRectAndCorners(
        inactiveRect,
        topLeft: const Radius.circular(innerR),
        bottomLeft: const Radius.circular(innerR),
        topRight: Radius.circular(outerR),
        bottomRight: Radius.circular(outerR),
      );
      canvas.drawRRect(rrect, Paint()..color = trackColor);
      // M3 Expressive end-stop indicator dot (Theme.sliderStopSize = 4)
      final stopCx = size.width - outerR.clamp(6.0, 12.0);
      if (stopCx > rightStart + 3) {
        canvas.drawCircle(
          Offset(stopCx, cy),
          2.0,
          Paint()..color = activeColor.withValues(alpha: 0.78),
        );
      }
    }

    // Vertical pill handle (Theme.sliderHandleWidth = 4, sliderHandleHeightS = trackH + 10)
    final handleRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(handleCx, cy),
        width: handleW,
        height: size.height,
      ),
      Radius.circular(handleW / 2),
    );
    canvas.drawRRect(handleRect, Paint()..color = activeColor);
  }

  @override
  bool shouldRepaint(covariant _M3ExpressiveSliderPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.trackHeight != trackHeight ||
      oldDelegate.pressed != pressed;
}

Widget buildKitModExpandable(
  BuildContext context, {
  required KitModSpec spec,
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Color fg,
  required bool interactive,
  required ValueChanged<String>? onSelectNode,
  required KitModNodeBuildFn buildNode,
  required CrossAxisAlignment crossAlign,
}) {
  final style = KitStyle.of(context);
  final theme = context.shellTheme;
  final stateKey = node.valueExpr.trim().isNotEmpty
      ? node.valueExpr.trim().replaceFirst(RegExp(r'^state\.'), '')
      : '${node.id}_open';
  final rawOpen = kitModules.stateFor(spec)[stateKey];
  final isOpen = rawOpen == true || onSelectNode != null;
  final titleStr = evalKitModTemplate(
    node.text.isEmpty ? 'Section' : node.text,
    ctx,
  );
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Pressable(
        onTap: onSelectNode != null
            ? () => onSelectNode(node.id)
            : interactive
            ? () => kitModules.toggleStateKey(spec, stateKey)
            : null,
        shape: BorderRadius.circular(style.corner(10)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: <Widget>[
              if (node.icon.isNotEmpty) ...<Widget>[
                Icon(kitIconForName(node.icon), size: 15, color: fg),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  titleStr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: (node.fontSize ?? 13.0) * style.fontScale,
                    fontWeight: resolveKitModWeight(
                      node.fontWeight == 'normal'
                          ? 'semibold'
                          : node.fontWeight,
                      style,
                    ),
                    color: fg,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              Icon(
                isOpen ? KitIcons.chevronDown : KitIcons.chevronRight,
                size: 13,
                color: theme.colors.textSecondary,
              ),
            ],
          ),
        ),
      ),
      AnimatedSize(
        duration: KitMotion.duration(context, KitMotion.enter),
        curve: KitMotion.outCubic,
        alignment: Alignment.topCenter,
        child: isOpen && node.children.isNotEmpty
            ? Padding(
                padding: EdgeInsets.only(top: node.gap),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: crossAlign,
                  children: <Widget>[
                    for (var i = 0; i < node.children.length; i++) ...<Widget>[
                      if (i > 0 && node.gap > 0) SizedBox(height: node.gap),
                      buildNode(context, node.children[i], ctx),
                    ],
                  ],
                ),
              )
            : const SizedBox.shrink(),
      ),
    ],
  );
}

Widget buildKitModTabs(
  BuildContext context, {
  required KitModSpec spec,
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Color fg,
  required bool interactive,
  required ValueChanged<String>? onSelectNode,
  required KitModNodeBuildFn buildNode,
}) {
  final style = KitStyle.of(context);
  final theme = context.shellTheme;
  final tabKey = node.valueExpr.trim().isNotEmpty
      ? node.valueExpr.trim().replaceFirst(RegExp(r'^state\.'), '')
      : '${node.id}_tab';
  final rawIdx = kitModules.stateFor(spec)[tabKey];
  final acceptExtTabs =
      node.atomOptions['acceptExtensionDashTabs'] == true ||
      node.id.contains('dash');
  Widget buildBody(BuildContext ctx2) {
    final tabs = <KitModNode>[
      ...node.children,
      if (acceptExtTabs) ...shellManifestRegistry.extensionDashTabs,
    ];
    final count = tabs.length;
    final activeIdx = count == 0
        ? 0
        : (rawIdx is num ? rawIdx.toInt() : 0).clamp(0, count - 1);
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final isPills = node.atomOptions['tabStyle'] == 'pills';
    const fastSpatial = Cubic(0.42, 1.67, 0.21, 0.90);
    const defaultSpatial = Cubic(0.38, 1.21, 0.22, 1.0);

    Widget buildTabLabel(KitModNode tabNode, bool selected) {
      final localized =
          kitIsChinese(ctx2) && tabNode.zhText.isNotEmpty
          ? tabNode.zhText
          : tabNode.text;
      final labelStr = evalKitModTemplate(
        localized.isNotEmpty ? localized : tabNode.id,
        ctx,
      );
      final textColor = isPills
          ? (selected ? onAccent : fg)
          : (selected ? accent : fg);
      final iconColor = isPills
          ? (selected ? onAccent : theme.colors.textSecondary)
          : textColor;
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (tabNode.icon.isNotEmpty) ...<Widget>[
            Icon(kitIconForName(tabNode.icon), size: 13.5, color: iconColor),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              labelStr,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12 * style.fontScale,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: textColor,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (count > 0)
          Container(
            padding: isPills ? EdgeInsets.zero : const EdgeInsets.all(2),
            decoration: isPills
                ? null
                : BoxDecoration(
                    color: theme.colors.textPrimary.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(style.corner(10)),
                  ),
            child: Row(
              children: <Widget>[
                for (var i = 0; i < count; i++) ...<Widget>[
                  if (isPills && i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: i == activeIdx,
                      label: kitIsChinese(ctx2) && tabs[i].zhText.isNotEmpty
                          ? tabs[i].zhText
                          : (tabs[i].text.isNotEmpty ? tabs[i].text : tabs[i].id),
                      child: Pressable(
                        onTap: onSelectNode != null
                            ? () => onSelectNode(tabs[i].id)
                            : interactive
                            ? () => kitModules.setStateKey(spec.id, tabKey, i)
                            : null,
                        shape: BorderRadius.circular(
                          isPills ? 17 : style.corner(8),
                        ),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          curve: fastSpatial,
                          height: isPills ? 34 : null,
                          padding: isPills
                              ? const EdgeInsets.symmetric(horizontal: 8)
                              : const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 5,
                                ),
                          decoration: BoxDecoration(
                            color: isPills
                                ? (i == activeIdx
                                      ? accent
                                      : theme.colors.panelBackground.withValues(
                                          alpha: 0.55,
                                        ))
                                : (i == activeIdx
                                      ? accent.withValues(alpha: 0.22)
                                      : null),
                            borderRadius: BorderRadius.circular(
                              isPills ? 17 : style.corner(8),
                            ),
                            border: isPills
                                ? Border.all(
                                    color: i == activeIdx
                                        ? accent
                                        : theme.colors.textPrimary.withValues(
                                            alpha: 0.12,
                                          ),
                                  )
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: buildTabLabel(tabs[i], i == activeIdx),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (count > 0) ...<Widget>[
          SizedBox(height: node.gap > 0 ? node.gap : 10),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: defaultSpatial,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              switchInCurve: defaultSpatial,
              switchOutCurve: Curves.easeOutCubic,
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0.04, 0),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              child: KeyedSubtree(
                key: ValueKey<int>(activeIdx),
                child: buildNode(ctx2, tabs[activeIdx], ctx),
              ),
            ),
          ),
        ],
      ],
    );
  }

  if (!acceptExtTabs) return buildBody(context);
  return _ShellRegistryRebuildScope(builder: buildBody);
}

class _ShellRegistryRebuildScope extends StatefulWidget {
  const _ShellRegistryRebuildScope({required this.builder});

  final WidgetBuilder builder;

  @override
  State<_ShellRegistryRebuildScope> createState() =>
      _ShellRegistryRebuildScopeState();
}

class _ShellRegistryRebuildScopeState extends State<_ShellRegistryRebuildScope> {
  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellManifestRegistry.addListener(_onChanged);
  }

  @override
  void dispose() {
    shellManifestRegistry.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

Widget buildKitModInput(
  BuildContext context, {
  required KitModSpec spec,
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Color fg,
  required bool interactive,
  required ValueChanged<String>? onSelectNode,
  required String surfaceId,
  required String outputName,
  required int? monitorId,
}) {
  final style = KitStyle.of(context);
  final fieldKey = node.valueExpr.trim().isNotEmpty
      ? node.valueExpr.trim().replaceFirst(RegExp(r'^state\.'), '')
      : '${node.id}_text';
  final current = node.value.isNotEmpty
      ? node.value
      : (kitModules.stateFor(spec)[fieldKey]?.toString() ?? '');
  final placeholderText = node.placeholder.isNotEmpty
      ? node.placeholder
      : (node.text.isEmpty ? 'Type here...' : node.text);
  return KitModTextInput(
    value: current,
    placeholder: evalKitModTemplate(placeholderText, ctx),
    icon: node.icon,
    fg: fg,
    radius: style.corner(node.radius ?? 9),
    enabled: interactive && !node.readOnly && onSelectNode == null,
    autofocus: node.autofocus,
    multiline: node.multiline,
    obscureText: node.obscureText,
    onChanged: (next) {
      kitModules.setStateKey(spec.id, fieldKey, next);
      if (node.onChanged != null && node.onChanged!.isActive) {
        unawaited(
          runKitModAction(
            context,
            spec,
            node.onChanged,
            evalContext: ctx,
            newValue: next,
            surfaceId: surfaceId.isNotEmpty ? surfaceId : null,
            outputName: outputName.isNotEmpty ? outputName : null,
            monitorId: monitorId,
          ),
        );
      }
    },
    onSubmitted: node.onSubmit != null && node.onSubmit!.isActive
        ? (val) {
            unawaited(
              runKitModAction(
                context,
                spec,
                node.onSubmit,
                evalContext: ctx,
                newValue: val,
                surfaceId: surfaceId.isNotEmpty ? surfaceId : null,
                outputName: outputName.isNotEmpty ? outputName : null,
                monitorId: monitorId,
              ),
            );
          }
        : null,
  );
}
