/// Wayland native drag-and-drop widgets (`ui.dropZone` + `ui.dragSource`)
/// wired cleanly to Denial 0.6.14 `ApplicationDropTarget` and `clipboard.start_drag`.
library;

import 'dart:async';

import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/drops.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/shell_action_envelope.dart';
import 'package:flutter/widgets.dart';

import 'mod_actions.dart';
import 'mod_schema.dart';

/// Builds a [KitModNodeKind.dropZone] container powered by Denial's native
/// [ApplicationDropTarget], passing dropped MIME payloads & file URIs into
/// `node.onDrop`.
Widget buildKitModDropZone(
  BuildContext context, {
  required KitModSpec spec,
  required KitModNode node,
  required Map<String, Object?> ctx,
  Widget? child,
  Widget Function(BuildContext, KitModNode, Map<String, Object?>)? buildNode,
  CrossAxisAlignment crossAlign = CrossAxisAlignment.start,
  required bool interactive,
  required String surfaceId,
  required String outputName,
  required int? monitorId,
}) {
  final effectiveChild =
      child ??
      (node.children.isEmpty || buildNode == null
          ? const SizedBox.shrink()
          : node.children.length == 1
          ? buildNode(context, node.children.first, ctx)
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: crossAlign,
              children: <Widget>[
                for (var i = 0; i < node.children.length; i++) ...<Widget>[
                  if (i > 0 && node.gap > 0) SizedBox(height: node.gap),
                  buildNode(context, node.children[i], ctx),
                ],
              ],
            ));
  final style = KitStyle.of(context);
  final theme = context.shellTheme;
  final accent = style.accent(theme);
  final radius = style.corner(node.radius ?? 12);
  final mimes = node.mimeTypes.isNotEmpty
      ? node.mimeTypes
      : const <String>[
          'text/uri-list',
          'text/plain',
          'text/plain;charset=utf-8',
          'image/png',
          'image/jpeg',
        ];

  if (!interactive) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: theme.colors.textPrimary.withValues(alpha: 0.16),
          width: 1.0,
        ),
      ),
      child: effectiveChild,
    );
  }

  return ApplicationDropTarget(
    mimeTypes: mimes,
    onDrop: (drop) {
      final action = node.onDrop;
      if (action == null || !action.isActive) return;
      final uris = drop.uris;
      final uriStrings = <String>[for (final u in uris) u.toString()];
      final filePaths = <String>[];
      for (final u in uris) {
        if (u.scheme == 'file') {
          try {
            filePaths.add(u.toFilePath());
          } on Object {
            // Skip malformed file:// URIs without throwing during drag-drop.
          }
        }
      }
      final payload = <String, Object?>{
        'mimeType': drop.mimeType,
        'text': drop.text,
        'uris': uriStrings,
        'paths': filePaths,
        'byteLength': drop.data.length,
      };
      final baseEnv = action.toEnvelope();
      final patchedAction = baseEnv != null
          ? KitModAction(
              envelope: baseEnv.copyWith(
                params: <String, Object?>{...baseEnv.params, ...payload},
              ),
            )
          : action;
      unawaited(
        runKitModAction(
          context,
          spec,
          patchedAction,
          evalContext: <String, Object?>{...ctx, 'drop': payload},
          surfaceId: surfaceId.isNotEmpty ? surfaceId : null,
          outputName: outputName.isNotEmpty ? outputName : null,
          monitorId: monitorId,
        ),
      );
    },
    builder: (_, hovered) => AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      decoration: BoxDecoration(
        color: hovered ? accent.withValues(alpha: 0.14) : null,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: hovered
              ? accent.withValues(alpha: 0.85)
              : theme.colors.textPrimary.withValues(alpha: 0.16),
          width: hovered ? 1.8 : 1.0,
        ),
      ),
      child: effectiveChild,
    ),
  );
}

/// Minimum pointer travel in logical pixels before a drag source fires
/// `clipboard.start_drag` or `clipboard.set_text`, preventing normal taps from
/// clobbering the clipboard or hijacking pointer gestures.
const double kitModDragSourceSlop = 6.0;

/// Wraps [child] as a native Wayland copy-drag source when `node.dragSource`
/// is present (`clipboardItemId` starts Wayland compositor drag; `text`/`uri`
/// copies to clipboard once the pointer drags past [kitModDragSourceSlop]).
Widget wrapKitModDragSource(
  BuildContext context, {
  required KitModSpec spec,
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Widget child,
  required bool interactive,
  required String surfaceId,
  required String outputName,
  required int? monitorId,
}) {
  final drag = node.dragSource;
  if (!interactive || drag == null || drag.isEmpty) return child;
  return _KitModDragSlopSource(
    spec: spec,
    drag: drag,
    ctx: ctx,
    surfaceId: surfaceId,
    outputName: outputName,
    monitorId: monitorId,
    child: child,
  );
}

class _KitModDragSlopSource extends StatefulWidget {
  const _KitModDragSlopSource({
    required this.spec,
    required this.drag,
    required this.ctx,
    required this.surfaceId,
    required this.outputName,
    required this.monitorId,
    required this.child,
  });

  final KitModSpec spec;
  final Map<String, Object?> drag;
  final Map<String, Object?> ctx;
  final String surfaceId;
  final String outputName;
  final int? monitorId;
  final Widget child;

  @override
  State<_KitModDragSlopSource> createState() => _KitModDragSlopSourceState();
}

class _KitModDragSlopSourceState extends State<_KitModDragSlopSource> {
  int? _pointer;
  Offset? _downPos;
  bool _fired = false;

  void _reset() {
    _pointer = null;
    _downPos = null;
    _fired = false;
  }

  void _triggerDrag() {
    if (_fired) return;
    _fired = true;
    final drag = widget.drag;
    final itemIdRaw = drag['clipboardItemId'];
    final itemId = itemIdRaw is num ? itemIdRaw.toInt() : null;
    if (itemId != null) {
      unawaited(
        runKitModAction(
          context,
          widget.spec,
          KitModAction(
            envelope: ShellActionEnvelope(
              id: 'clipboard.start_drag',
              params: <String, Object?>{'id': itemId},
            ),
          ),
          evalContext: widget.ctx,
          surfaceId: widget.surfaceId.isNotEmpty ? widget.surfaceId : null,
          outputName: widget.outputName.isNotEmpty ? widget.outputName : null,
          monitorId: widget.monitorId,
        ),
      );
      return;
    }
    final rawText = drag['text'] ?? drag['uri'] ?? drag['path'];
    if (rawText is String && rawText.isNotEmpty) {
      unawaited(
        runKitModAction(
          context,
          widget.spec,
          KitModAction(
            envelope: ShellActionEnvelope(
              id: 'clipboard.set_text',
              params: <String, Object?>{'text': rawText},
            ),
          ),
          evalContext: widget.ctx,
          surfaceId: widget.surfaceId.isNotEmpty ? widget.surfaceId : null,
          outputName: widget.outputName.isNotEmpty ? widget.outputName : null,
          monitorId: widget.monitorId,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (event.buttons != 1) return;
        _pointer = event.pointer;
        _downPos = event.position;
        _fired = false;
      },
      onPointerMove: (event) {
        if (_fired || _pointer != event.pointer || _downPos == null) return;
        if ((event.position - _downPos!).distance >= kitModDragSourceSlop) {
          _triggerDrag();
        }
      },
      onPointerUp: (event) {
        if (_pointer == event.pointer) _reset();
      },
      onPointerCancel: (event) {
        if (_pointer == event.pointer) _reset();
      },
      child: widget.child,
    );
  }
}
