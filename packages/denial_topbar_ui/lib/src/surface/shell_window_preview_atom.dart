import 'dart:async';

import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Native `window.preview` atom exposing live Denial compositor client textures
/// ([ShellWindowServices.buildWindowPreview]) and hover window emphasis
/// ([ShellWindowServices.emphasizeWindow]) to any declarative Surface or
/// taskbar/workspace overview.
///
/// Options (`atomOptions`):
/// - `windowId` (`int?`): specific window ID; defaults to focused window on the
///   current output when omitted.
/// - `width` (`double`, default `180`) / `height` (`double`, default `110`)
/// - `radius` (`double`, default `10`)
/// - `emphasizeOnHover` (`bool`, default `true`)
/// - `activateOnTap` (`bool`, default `true`)
class ShellWindowPreviewAtom extends ConsumerStatefulWidget {
  const ShellWindowPreviewAtom({
    required this.services,
    required this.options,
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<ShellWindowPreviewAtom> createState() =>
      _ShellWindowPreviewAtomState();
}

class _ShellWindowPreviewAtomState
    extends ConsumerState<ShellWindowPreviewAtom> {
  VoidCallback? _releaseEmphasis;
  int? _emphasizedId;
  bool _clearScheduled = false;

  @override
  void dispose() {
    _clearEmphasis();
    super.dispose();
  }

  void _clearEmphasis() {
    _clearScheduled = false;
    final release = _releaseEmphasis;
    _releaseEmphasis = null;
    _emphasizedId = null;
    release?.call();
  }

  void _scheduleClearEmphasis() {
    if (_clearScheduled || _emphasizedId == null) return;
    _clearScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _clearEmphasis();
    });
  }

  void _applyEmphasis(int windowId, int monitorId) {
    if (_emphasizedId == windowId && _releaseEmphasis != null) return;
    _clearEmphasis();
    _emphasizedId = windowId;
    _releaseEmphasis = widget.services.emphasizeWindow(
      windowId,
      monitorId: monitorId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cb = KitModPanelScope.of(context);
    final monitorId = cb.output?.monitorId ?? 0;
    final rawWinId = widget.options['windowId'];
    var windowId = rawWinId is num
        ? rawWinId.toInt()
        : (rawWinId is String ? int.tryParse(rawWinId.trim()) : null);

    if (windowId == null) {
      final wins = ref.watch(widget.services.windows(monitorId));
      for (final w in wins) {
        if (w.active) {
          windowId = w.id;
          break;
        }
      }
      windowId ??= wins.isNotEmpty ? wins.first.id : null;
    }

    final width = (widget.options['width'] is num
            ? (widget.options['width'] as num).toDouble()
            : 180.0)
        .clamp(48.0, 640.0);
    final height = (widget.options['height'] is num
            ? (widget.options['height'] as num).toDouble()
            : 110.0)
        .clamp(36.0, 420.0);
    final radius = (widget.options['radius'] is num
            ? (widget.options['radius'] as num).toDouble()
            : 10.0)
        .clamp(0.0, 32.0);
    final emphasizeOnHover = widget.options['emphasizeOnHover'] is bool
        ? widget.options['emphasizeOnHover'] as bool
        : true;
    final activateOnTap = widget.options['activateOnTap'] is bool
        ? widget.options['activateOnTap'] as bool
        : true;

    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final scaledRadius = style.corner(radius);

    if (windowId == null) {
      _scheduleClearEmphasis();
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: theme.colors.textPrimary.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(scaledRadius),
          border: Border.all(color: theme.colors.hairlineSoft, width: 0.8),
        ),
      );
    }

    final targetId = windowId;
    Widget preview = ClipRRect(
      borderRadius: BorderRadius.circular(scaledRadius),
      child: SizedBox(
        width: width,
        height: height,
        child: widget.services.buildWindowPreview(context, targetId),
      ),
    );

    if (activateOnTap) {
      preview = Pressable(
        onTap: () => unawaited(
          shellActions.dispatch(
            ShellActionEnvelope(
              id: 'window.activate',
              params: <String, Object?>{'windowId': targetId},
              target: ShellActionTarget(monitorId: monitorId),
            ),
          ),
        ),
        scale: Pressable.small,
        shape: BorderRadius.circular(scaledRadius),
        child: preview,
      );
    }

    if (emphasizeOnHover) {
      preview = MouseRegion(
        onEnter: (_) => _applyEmphasis(targetId, monitorId),
        onExit: (_) => _clearEmphasis(),
        child: preview,
      );
    }

    return preview;
  }
}
