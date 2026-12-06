import 'dart:math' as math;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart' show SessionPowerAction;
import 'package:denial_flutter_sdk/system_services.dart' show WifiNetwork;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens any [ShellSurfaceSpec] generically using [showKitLayer], completely
/// detached from `ControlCenterPanel` and `PresetPanelPacks`.
///
/// Placement, directional border radii, backdrop material, entrance motion,
/// and drill-in subpage navigation are derived solely from the pure-data
/// [ShellSurfaceSpec] and [KitStyle], with zero preset-specific branches.
void showDeclarativePanelSurface({
  required WidgetRef ref,
  required ShellSurfaceSpec surface,
  required ShellServices services,
  required DisplayOutput output,
  required PanelEdge barSide,
  required double barExtent,
  GlobalKey? anchorKey,
  VoidCallback? onSettings,
  ValueChanged<String?>? onSettingsPage,
  ValueChanged<SessionPowerAction>? onConfirmPower,
  ValueChanged<WifiNetwork>? onJoinNetwork,
}) {
  final resolved = surface.resolvedForOutput(output.name);
  final anchorRect = anchorKey != null ? kitSceneRect(anchorKey) : null;
  shellSurfaceRuntime.clearSubpages(resolved.id, outputName: output.name);
  showKitLayer(
    ref: ref,
    keyName: kitPanelKey,
    panelId: resolved.id,
    debugLabel: 'Manifest ${resolved.id}',
    near: anchorRect?.center,
    dismissOnOutsideTap: resolved.dismissOnOutsideTap,
    scrim: resolved.scrimOpacity > 0
        ? Colors.black.withValues(alpha: resolved.scrimOpacity)
        : null,
    builder: (context, close) => _DeclarativePanelHost(
      surface: resolved,
      services: services,
      output: output,
      barSide: barSide,
      barExtent: barExtent,
      onClose: close,
      onSettings: onSettings,
      onSettingsPage: onSettingsPage,
      onConfirmPower: onConfirmPower,
      onJoinNetwork: onJoinNetwork,
    ),
  );
}

class _DeclarativePanelHost extends StatefulWidget {
  const _DeclarativePanelHost({
    required this.surface,
    required this.services,
    required this.output,
    required this.barSide,
    required this.barExtent,
    required this.onClose,
    this.onSettings,
    this.onSettingsPage,
    this.onConfirmPower,
    this.onJoinNetwork,
  });

  final ShellSurfaceSpec surface;
  final ShellServices services;
  final DisplayOutput output;
  final PanelEdge barSide;
  final double barExtent;
  final VoidCallback onClose;
  final VoidCallback? onSettings;
  final ValueChanged<String?>? onSettingsPage;
  final ValueChanged<SessionPowerAction>? onConfirmPower;
  final ValueChanged<WifiNetwork>? onJoinNetwork;

  @override
  State<_DeclarativePanelHost> createState() => _DeclarativePanelHostState();
}

class _DeclarativePanelHostState extends State<_DeclarativePanelHost> {
  @override
  void initState() {
    super.initState();
    shellSurfaceRuntime.addListener(_onRuntimeChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    KitLayer.of(context).interceptBack?.call(
      () => shellSurfaceRuntime.popSubpage(
        widget.surface.id,
        outputName: widget.output.name,
      ),
    );
  }

  @override
  void dispose() {
    shellSurfaceRuntime.removeListener(_onRuntimeChanged);
    shellSurfaceRuntime.clearSubpages(
      widget.surface.id,
      outputName: widget.output.name,
    );
    super.dispose();
  }

  void _onRuntimeChanged() {
    if (mounted) setState(() {});
  }

  BorderRadius _borderRadius(double radius) {
    final c = Radius.circular(radius);
    return switch (widget.surface.edgeAttachment) {
      ShellEdgeAttachment.none => BorderRadius.all(c),
      ShellEdgeAttachment.leftEdge => BorderRadius.only(
        topRight: c,
        bottomRight: c,
      ),
      ShellEdgeAttachment.rightEdge => BorderRadius.only(
        topLeft: c,
        bottomLeft: c,
      ),
      ShellEdgeAttachment.topEdge => BorderRadius.only(
        bottomLeft: c,
        bottomRight: c,
      ),
      ShellEdgeAttachment.bottomEdge => BorderRadius.only(
        topLeft: c,
        topRight: c,
      ),
    };
  }

  Widget _buildMaterialShell({
    required BuildContext context,
    required double radius,
    required Widget child,
  }) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final scaledRadius = style.corner(radius);
    final br = _borderRadius(scaledRadius);
    final mat = widget.surface.material == ShellSurfaceMaterial.inherit
        ? (style.surfaceMode == KitSurfaceMode.solid
              ? ShellSurfaceMaterial.solid
              : ShellSurfaceMaterial.liquidGlass)
        : widget.surface.material;

    switch (mat) {
      case ShellSurfaceMaterial.frameless:
        return ClipRRect(borderRadius: br, child: child);
      case ShellSurfaceMaterial.solid:
      case ShellSurfaceMaterial.translucent:
        final alpha = mat == ShellSurfaceMaterial.solid ? 1.0 : 0.90;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colors.panelBackground.withValues(alpha: alpha),
            borderRadius: br,
            border: Border.all(color: theme.colors.hairlineSoft, width: 0.9),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: theme.brightness == Brightness.dark ? 0.36 : 0.16,
                ),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: ClipRRect(borderRadius: br, child: child),
        );
      case ShellSurfaceMaterial.blur:
      case ShellSurfaceMaterial.liquidGlass:
      case ShellSurfaceMaterial.wallpaperAdaptive:
      case ShellSurfaceMaterial.inherit:
        final mode = mat == ShellSurfaceMaterial.blur
            ? KitSurfaceMode.blur
            : null;
        return ClipRRect(
          borderRadius: br,
          child: GlassCard(
            radius: scaledRadius,
            tier: KitTier.popover,
            surfaceMode: mode,
            fade: KitLayer.of(context).animation,
            child: child,
          ),
        );
    }
  }

  Widget _buildContent(BuildContext context, double maxScrollHeight) {
    final surface = widget.surface;
    final outName = widget.output.name;
    final subId = shellSurfaceRuntime.activeSubpage(
      surface.id,
      outputName: outName,
    );
    final subSpec = subId == null ? null : surface.subpages[subId];
    final theme = context.shellTheme;
    final callbacks = KitModPanelCallbacks(
      surfaceId: surface.id,
      output: widget.output,
      onClose: widget.onClose,
      onOpenPage: (pageId) {
        if (surface.subpages.containsKey(pageId)) {
          shellSurfaceRuntime.pushSubpage(
            surface.id,
            pageId,
            outputName: outName,
          );
        }
      },
      onBack: () =>
          shellSurfaceRuntime.popSubpage(surface.id, outputName: outName),
      onSettings: widget.onSettings,
      onSettingsPage: widget.onSettingsPage,
      onConfirmPower: widget.onConfirmPower,
      onJoinNetwork: widget.onJoinNetwork,
    );

    final body = KitModPanelScope(
      callbacks: callbacks,
      child: Padding(
        padding: EdgeInsets.all(surface.padding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (subSpec != null) ...<Widget>[
              _SubpageBackHeader(
                title: kitIsChinese(context) ? subSpec.zhTitle : subSpec.title,
                onBack: () => shellSurfaceRuntime.popSubpage(
                  surface.id,
                  outputName: outName,
                ),
              ),
              Divider(
                height: 16,
                thickness: 0.7,
                color: theme.colors.hairlineSoft,
              ),
            ],
            Flexible(
              fit: FlexFit.loose,
              child: SingleChildScrollView(
                child: KitModRenderer(
                  key: ValueKey('${surface.id}:${subSpec?.id ?? 'root'}'),
                  spec: surface.toModSpec(subpageId: subSpec?.id),
                  host: surface.role == ShellSurfaceRole.drawer
                      ? KitModHost.drawer
                      : KitModHost.controlCenter,
                  interactive: true,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxScrollHeight),
      child: _buildMaterialShell(
        context: context,
        radius: surface.cornerRadius,
        child: body,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = widget.surface;
    final scene = MediaQuery.sizeOf(context);
    final barTop = widget.barSide == PanelEdge.top ? widget.barExtent : 0.0;
    final barBottom =
        widget.barSide == PanelEdge.bottom ? widget.barExtent : 0.0;
    final barLeft = widget.barSide == PanelEdge.left ? widget.barExtent : 0.0;
    final barRight = widget.barSide == PanelEdge.right ? widget.barExtent : 0.0;

    final leftPad = barLeft + surface.insets.left;
    final rightPad = barRight + surface.insets.right;
    final topPad = barTop + surface.insets.top;
    final bottomPad = barBottom + surface.insets.bottom;

    final availW = math.max(200.0, scene.width - leftPad - rightPad);
    final availH = math.max(200.0, scene.height - topPad - bottomPad);
    final resolvedW = math.min(
      availW,
      surface.maxWidth != null
          ? math.min(surface.width ?? availW, surface.maxWidth!)
          : (surface.width ?? 392.0),
    );
    final resolvedMaxH = math.min(
      availH,
      surface.maxHeight ?? availH,
    );

    final anim = KitLayer.of(context).animation;
    final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
    final panel = _buildContent(context, resolvedMaxH);
    final animatedPanel = _wrapMotion(panel, curved);

    if (surface.placement.mode == ShellPlacementMode.relative) {
      final base = surface.placement.coordSpace == ShellCoordSpace.workArea
          ? ShellRect(
              left: barLeft,
              top: barTop,
              width: math.max(1.0, scene.width - barLeft - barRight),
              height: math.max(1.0, scene.height - barTop - barBottom),
            )
          : ShellRect(
              left: 0,
              top: 0,
              width: scene.width,
              height: scene.height,
            );
      final targetH = surface.height != null
          ? math.min(availH, surface.height!)
          : resolvedMaxH;
      final relRect = surface.placement.resolveRelativeRect(
        base: base,
        contentWidth: resolvedW,
        contentHeight: targetH,
      );
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Positioned(
            left: relRect.left,
            top: relRect.top,
            width: relRect.width,
            height: surface.height != null ? relRect.height : null,
            child: animatedPanel,
          ),
        ],
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        _positionSurface(
          child: animatedPanel,
          width: resolvedW,
          height: surface.height != null
              ? math.min(availH, surface.height!)
              : null,
          leftPad: leftPad,
          rightPad: rightPad,
          topPad: topPad,
          bottomPad: bottomPad,
        ),
      ],
    );
  }

  Widget _wrapMotion(Widget child, Animation<double> progress) {
    return FadeTransition(
      opacity: progress,
      child: AnimatedBuilder(
        animation: progress,
        builder: (context, inner) {
          final t = progress.value;
          final dx = switch (widget.surface.anchor) {
            ShellSurfaceAnchor.leftFullHeight ||
            ShellSurfaceAnchor.leftCenter => (t - 1.0) * 28.0,
            ShellSurfaceAnchor.rightFullHeight ||
            ShellSurfaceAnchor.rightCenter => (1.0 - t) * 28.0,
            _ => 0.0,
          };
          final dy = switch (widget.surface.anchor) {
            ShellSurfaceAnchor.topLeading ||
            ShellSurfaceAnchor.topCenter ||
            ShellSurfaceAnchor.topTrailing => (1.0 - t) * -10.0,
            ShellSurfaceAnchor.bottomLeading ||
            ShellSurfaceAnchor.bottomCenter ||
            ShellSurfaceAnchor.bottomTrailing => (1.0 - t) * 10.0,
            _ => 0.0,
          };
          return Transform.translate(offset: Offset(dx, dy), child: inner);
        },
        child: child,
      ),
    );
  }

  Widget _positionSurface({
    required Widget child,
    required double width,
    required double? height,
    required double leftPad,
    required double rightPad,
    required double topPad,
    required double bottomPad,
  }) {
    final sized = SizedBox(width: width, height: height, child: child);
    return switch (widget.surface.anchor) {
      ShellSurfaceAnchor.leftFullHeight => Positioned(
        left: leftPad,
        top: topPad,
        bottom: bottomPad,
        width: width,
        child: child,
      ),
      ShellSurfaceAnchor.rightFullHeight => Positioned(
        right: rightPad,
        top: topPad,
        bottom: bottomPad,
        width: width,
        child: child,
      ),
      ShellSurfaceAnchor.fullScreen => Positioned(
        left: leftPad,
        right: rightPad,
        top: topPad,
        bottom: bottomPad,
        child: child,
      ),
      ShellSurfaceAnchor.topLeading => Positioned(
        left: leftPad,
        top: topPad,
        child: sized,
      ),
      ShellSurfaceAnchor.topCenter => Positioned(
        left: leftPad,
        right: rightPad,
        top: topPad,
        child: Align(alignment: Alignment.topCenter, child: sized),
      ),
      ShellSurfaceAnchor.topTrailing => Positioned(
        right: rightPad,
        top: topPad,
        child: sized,
      ),
      ShellSurfaceAnchor.bottomLeading => Positioned(
        left: leftPad,
        bottom: bottomPad,
        child: sized,
      ),
      ShellSurfaceAnchor.bottomCenter => Positioned(
        left: leftPad,
        right: rightPad,
        bottom: bottomPad,
        child: Align(alignment: Alignment.bottomCenter, child: sized),
      ),
      ShellSurfaceAnchor.bottomTrailing => Positioned(
        right: rightPad,
        bottom: bottomPad,
        child: sized,
      ),
      ShellSurfaceAnchor.leftCenter => Positioned(
        left: leftPad,
        top: topPad,
        bottom: bottomPad,
        child: Align(alignment: Alignment.centerLeft, child: sized),
      ),
      ShellSurfaceAnchor.rightCenter => Positioned(
        right: rightPad,
        top: topPad,
        bottom: bottomPad,
        child: Align(alignment: Alignment.centerRight, child: sized),
      ),
      ShellSurfaceAnchor.center => Positioned(
        left: leftPad,
        right: rightPad,
        top: topPad,
        bottom: bottomPad,
        child: Center(child: sized),
      ),
    };
  }
}

class _SubpageBackHeader extends StatelessWidget {
  const _SubpageBackHeader({required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return Row(
      children: <Widget>[
        Pressable(
          onTap: onBack,
          scale: Pressable.small,
          shape: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  KitIcons.chevronLeft,
                  size: 14,
                  color: theme.colors.textPrimary,
                ),
                const SizedBox(width: 4),
                Text(
                  kitTr(context, 'Back'),
                  style: KitTypography.caption.copyWith(
                    color: theme.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: KitTypography.title.copyWith(
              fontSize: 13.5,
              color: theme.colors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
