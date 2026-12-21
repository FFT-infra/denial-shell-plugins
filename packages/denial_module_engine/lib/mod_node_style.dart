import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_convex_glass.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'mod_actions.dart';
import 'mod_atoms.dart';
import 'mod_eval.dart';
import 'mod_node_skin.dart';
import 'mod_schema.dart';
import 'mod_svg_painter.dart';
import 'shell_surface_manifest.dart';

/// Parses a `#RRGGBB` / `RRGGBB` color literal, or resolves a named HCT token
/// from `ctx['palette']['hct']`.
Color? resolveKitModHctOrHexColor(String role, Map<String, Object?> ctx) {
  final trimmed = role.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.startsWith('#')) {
    final hex = trimmed.substring(1);
    if (hex.length == 6) {
      final rgb = int.tryParse(hex, radix: 16);
      if (rgb != null) return Color(0xff000000 | rgb);
    } else if (hex.length == 8) {
      final argb = int.tryParse(hex, radix: 16);
      if (argb != null) return Color(argb);
    }
    return null;
  }
  final palette = ctx['palette'];
  if (palette is! Map) return null;
  final hct = palette['hct'];
  if (hct is! Map) return null;
  final key = trimmed.startsWith('hct.') ? trimmed.substring(4) : trimmed;
  final raw = hct[key];
  if (raw is! String) return null;
  final hex = raw.trim().replaceFirst('#', '');
  if (hex.length != 6) return null;
  final rgb = int.tryParse(hex, radix: 16);
  if (rgb == null) return null;
  return Color(0xff000000 | rgb);
}

Color resolveKitModColor(
  BuildContext context,
  String role,
  int? customRgb,
  Map<String, Object?> ctx, {
  Color? inkOverride,
}) {
  final theme = context.shellTheme;
  final style = KitStyle.of(context);
  final baseInk = inkOverride ?? theme.colors.textPrimary;
  return switch (role) {
    'accent' => style.accent(theme),
    'onAccent' => style.onAccent(theme),
    'secondary' => baseInk.withValues(alpha: 0.68),
    'tertiary' => baseInk.withValues(alpha: 0.44),
    'green' => const Color(0xff30d158),
    'orange' => const Color(0xffff9f0a),
    'red' => const Color(0xffff453a),
    'yellow' => const Color(0xffffd60a),
    'purple' => const Color(0xffbf5af2),
    'custom' =>
      customRgb != null ? Color(0xff000000 | customRgb) : style.accent(theme),
    'primary' || '' => baseInk,
    _ => resolveKitModHctOrHexColor(role, ctx) ?? baseInk,
  };
}

Color? resolveKitModBg(
  BuildContext context,
  String role,
  int? customRgb,
  Map<String, Object?> ctx,
) {
  final theme = context.shellTheme;
  final style = KitStyle.of(context);
  final ink = theme.colors.textPrimary;
  final dark = theme.brightness == Brightness.dark;
  return switch (role) {
    'none' || '' => null,
    'surface' => theme.colors.panelBackground.withValues(
      alpha: dark ? 0.56 : 0.72,
    ),
    'glass' => ink.withValues(alpha: dark ? 0.09 : 0.06),
    'pill' => ink.withValues(alpha: dark ? 0.11 : 0.08),
    'accent' => style.accent(theme).withValues(alpha: 0.20),
    'accentSolid' => style.accent(theme),
    'custom' => customRgb != null ? Color(0xff000000 | customRgb) : null,
    _ => resolveKitModHctOrHexColor(role, ctx),
  };
}

FontWeight resolveKitModWeight(String weight, KitStyle style) =>
    style.weight(switch (weight) {
      'medium' => FontWeight.w500,
      'semibold' => FontWeight.w600,
      'bold' => FontWeight.w700,
      _ => FontWeight.w400,
    });

/// Resolves an optional explicit node border (`borderWidth` / `borderColorRole`).
BoxBorder? resolveKitModBorder(
  BuildContext context,
  KitModNode node,
  Map<String, Object?> ctx, {
  Color? inkOverride,
  double? defaultWidth,
  Color? defaultColor,
}) {
  final w = node.borderWidth ?? defaultWidth;
  if (w == null || w <= 0) return null;
  final color = node.borderColorRole.isNotEmpty
      ? resolveKitModColor(
          context,
          node.borderColorRole,
          null,
          ctx,
          inkOverride: inkOverride,
        )
      : (defaultColor ??
            context.shellTheme.colors.textPrimary.withValues(alpha: 0.14));
  return Border.all(color: color, width: w);
}

/// Renders a [KitModNodeKind.card] node, including C1 `convexInteractive`
/// pointer-tracking Liquid Glass shell, flat/convex/solid `GlassCard`, or solid
/// bordered card container.
Widget buildKitModCard(
  BuildContext context, {
  required KitModNode node,
  required Widget content,
  required Color? bg,
  required Map<String, Object?> ctx,
  required bool interactive,
  Color? inkOverride,
}) {
  final style = KitStyle.of(context);
  final theme = context.shellTheme;
  final rad = node.atomOptions['exactRadius'] == true && node.radius != null
      ? node.radius!
      : style.corner(node.radius ?? 14);
  final pad = node.atomOptions['bleed'] == true
      ? 0.0
      : (node.padding > 0 ? node.padding : 10.0);
  final profile = node.glassProfile;
  final padded = pad > 0 ? Padding(padding: EdgeInsets.all(pad), child: content) : content;

  if (nodeHasRichSkin(node)) {
    return buildKitModSkinnedBox(
      context,
      node: node.copyWith(padding: pad),
      ctx: ctx,
      child: content,
      baseBg: bg,
      baseBorder: resolveKitModBorder(
        context,
        node,
        ctx,
        inkOverride: inkOverride,
      ),
      isBar: false,
      isSelfSized: false,
      interactive: interactive,
    );
  }

  if (profile == 'convexInteractive') {
    final highContrast = node.atomOptions['highContrastDarkGlass'] == true;
    final hoverDarken = node.atomOptions['hoverDarken'] == true;
    final grouped = node.atomOptions['grouped'] == true;
    return KitConvexGlassShell(
      radius: rad,
      tier: KitTier.popover,
      interactive: interactive,
      highContrastDarkGlass: highContrast,
      hoverDarken: hoverDarken,
      grouped: grouped,
      child: padded,
    );
  }

  final useGlass =
      profile == 'flat' ||
      profile == 'blur' ||
      profile == 'convex' ||
      profile == 'solid' ||
      node.bgRole == 'glass' ||
      node.bgRole == 'none' ||
      node.bgRole == 'surface';
  if (useGlass) {
    final cardTier =
        profile == 'convex' || node.atomOptions['tier'] == 'popover'
        ? KitTier.popover
        : KitTier.card;
    final cardSurfaceMode = switch (profile) {
      'solid' => KitSurfaceMode.solid,
      'blur' => KitSurfaceMode.blur,
      _ => null,
    };
    final double? cardConvexity = switch (profile) {
      'flat' || 'blur' => 0.0,
      'convex' => 1.2,
      _ => null,
    };
    Widget card = GlassCard(
      radius: rad,
      tier: cardTier,
      surfaceMode: cardSurfaceMode,
      convexityOverride: cardConvexity,
      fill: node.bgRole == 'surface' ? bg : null,
      child: padded,
    );
    if (node.borderWidth != null && node.borderWidth! > 0) {
      card = Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(rad),
          border: resolveKitModBorder(
            context,
            node,
            ctx,
            inkOverride: inkOverride,
          ),
        ),
        child: card,
      );
    }
    return card;
  }

  return Container(
    padding: EdgeInsets.all(pad),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(rad),
      border: resolveKitModBorder(
        context,
        node,
        ctx,
        inkOverride: inkOverride,
        defaultWidth: 0.75,
        defaultColor: theme.colors.textPrimary.withValues(alpha: 0.10),
      ),
    ),
    child: content,
  );
}

/// Renders a [KitModNodeKind.image] node (network URL, local file, or icon
/// fallback placeholder).
Widget buildKitModImage(
  BuildContext context, {
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Color fg,
  required bool isBar,
}) {
  final theme = context.shellTheme;
  final style = KitStyle.of(context);
  final w = node.width ?? (isBar ? 20.0 : 48.0);
  final h = node.height ?? (isBar ? 20.0 : 48.0);
  final url =
      KitModAssetResolver.resolveUrlOrPath(
        evalKitModTemplate(node.imageUrl, ctx).trim(),
      ) ??
      '';
  final rad = style.corner(node.radius ?? 8);
  Widget fallbackBox() => Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: theme.colors.textPrimary.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(rad),
    ),
    alignment: Alignment.center,
    child: Icon(
      kitIconForName(node.icon, fallback: KitIcons.photo),
      size: math.min(w, h) * 0.52,
      color: fg.withValues(alpha: 0.6),
    ),
  );
  final lowerUrl = url.toLowerCase();
  final pathOnly = lowerUrl.split('?').first.split('#').first;
  if (pathOnly.endsWith('.svg') ||
      url.trimLeft().startsWith('<svg') ||
      url.trimLeft().startsWith('<?xml')) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(rad),
      child: KitModSvgView(
        source: url,
        color: fg,
        width: w,
        height: h,
        fallback: fallbackBox(),
      ),
    );
  }
  if (url.startsWith('http://') || url.startsWith('https://')) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(rad),
      child: Image.network(
        url,
        width: w,
        height: h,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallbackBox(),
      ),
    );
  }
  if (url.startsWith('/') || url.startsWith('file://')) {
    final filePath = url.startsWith('file://') ? url.substring(7) : url;
    return ClipRRect(
      borderRadius: BorderRadius.circular(rad),
      child: Image.file(
        File(filePath),
        width: w,
        height: h,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallbackBox(),
      ),
    );
  }
  return fallbackBox();
}

void _captureSubpageAnchorIfNeeded(
  BuildContext nodeCtx,
  KitModNode node,
  KitModAction? action,
) {
  final env = action?.toEnvelope();
  if (env == null || env.canonicalId != 'surface.push_subpage') return;
  final cb = KitModPanelScope.of(nodeCtx);
  final sid = env.stringParam('surfaceId') ?? cb.surfaceId ?? '';
  if (sid.isEmpty) return;
  final box = nodeCtx.findRenderObject() as RenderBox?;
  if (box == null || !box.hasSize) return;
  final topLeft = box.localToGlobal(Offset.zero);
  final rad = KitStyle.of(nodeCtx).corner(node.radius ?? 14);
  shellSurfaceRuntime.setSubpageAnchor(
    cb.output?.name ?? '',
    sid,
    left: topLeft.dx,
    top: topLeft.dy,
    width: box.size.width,
    height: box.size.height,
    radius: rad,
  );
}

/// Wraps [child] with either Studio selection highlighting or live pointer,
/// scroll, secondary/middle/double/long gestures, and C2 subpage anchor
/// capture for `tileMorph` transitions.
Widget wrapKitModSelectionAndAction(
  BuildContext context, {
  required KitModSpec spec,
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Widget child,
  required bool interactive,
  required String? selectedNodeId,
  required ValueChanged<String>? onSelectNode,
  Widget Function(BuildContext context, KitModNode node, Widget child)?
  editorNodeWrapper,
  required VoidCallback? onOpenPopover,
  required String surfaceId,
  required String outputName,
  required int? monitorId,
}) {
  final style = KitStyle.of(context);
  final accent = style.accent(context.shellTheme);
  final isEditorSelect = onSelectNode != null;
  final selected = isEditorSelect && selectedNodeId == node.id;

  Widget out = child;
  if (isEditorSelect) {
    Widget editable = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onSelectNode(node.id),
      child: Container(
        decoration: selected
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(
                  style.corner(node.radius ?? 8),
                ),
                border: Border.all(color: accent, width: 1.6),
                color: accent.withValues(alpha: 0.07),
              )
            : null,
        child: out,
      ),
    );
    if (editorNodeWrapper != null) {
      editable = editorNodeWrapper(context, node, editable);
    }
    return editable;
  }

  final tapAction = node.onTap;
  final secAction = node.onSecondaryTap;
  final midAction = node.onMiddleTap;
  final dblAction = node.onDoubleTap;
  final longAction = node.onLongPress;
  final scrollUp = node.onScrollUp;
  final scrollDown = node.onScrollDown;
  final hasTap =
      interactive &&
      node.kind != KitModNodeKind.button &&
      tapAction != null &&
      tapAction.isActive;
  final hasSec = interactive && secAction != null && secAction.isActive;
  final hasMid = interactive && midAction != null && midAction.isActive;
  final hasDbl = interactive && dblAction != null && dblAction.isActive;
  final hasLong = interactive && longAction != null && longAction.isActive;
  final hasScroll =
      interactive &&
      ((scrollUp != null && scrollUp.isActive) ||
          (scrollDown != null && scrollDown.isActive));

  void fire(
    BuildContext nodeCtx,
    KitModAction? action, {
    VoidCallback? popover,
  }) {
    _captureSubpageAnchorIfNeeded(nodeCtx, node, action);
    unawaited(
      runKitModAction(
        nodeCtx,
        spec,
        action,
        evalContext: ctx,
        onOpenPopover: popover,
        surfaceId: surfaceId.isNotEmpty ? surfaceId : null,
        outputName: outputName.isNotEmpty ? outputName : null,
        monitorId: monitorId,
      ),
    );
  }

  if (hasScroll || hasMid) {
    out = Listener(
      onPointerSignal: hasScroll
          ? (event) {
              if (event is! PointerScrollEvent) return;
              final dy = event.scrollDelta.dy;
              if (dy < 0 && scrollUp != null && scrollUp.isActive) {
                fire(context, scrollUp);
              } else if (dy > 0 &&
                  scrollDown != null &&
                  scrollDown.isActive) {
                fire(context, scrollDown);
              }
            }
          : null,
      onPointerDown: hasMid
          ? (event) {
              if (event.buttons == kMiddleMouseButton) {
                fire(context, midAction);
              }
            }
          : null,
      child: out,
    );
  }
  if (!hasTap && !hasSec && !hasDbl && !hasLong) return out;

  return Builder(
    builder: (nodeCtx) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: hasTap
          ? () => fire(nodeCtx, tapAction, popover: onOpenPopover)
          : null,
      onSecondaryTap: hasSec ? () => fire(nodeCtx, secAction) : null,
      onDoubleTap: hasDbl ? () => fire(nodeCtx, dblAction) : null,
      onLongPress: hasLong ? () => fire(nodeCtx, longAction) : null,
      child: MouseRegion(cursor: SystemMouseCursors.click, child: out),
    ),
  );
}
