import 'dart:convert';

import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef BindExtraActionFn =
    void Function(String id, ShellActionEnvelopeHandler handler);

/// Registers Stage 4C extension action handlers (`clipboard.*` full parity, and
/// later `osd.*`, `toast.*`, `notifications.send`, `keyboard.*`, `night_light`,
/// `vpn.*`) keeping `shell_action_handlers.dart` well below 800 LOC.
void registerShellExtraActionHandlers({
  required BindExtraActionFn bind,
  required WidgetRef ref,
  required bool Function() isMounted,
}) {
  bind('clipboard.set_text', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final text = env.stringParam('text', fallbackToArg: true);
    if (text == null) return ShellActionResult.error('missing text');
    await ref.read(clipboardHistoryServiceProvider).setText(text);
    return ShellActionResult.okResult;
  });

  bind('clipboard.pause', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final explicit = env.boolParam('paused', fallbackToArg: true);
    final current = ref.read(clipboardHistoryProvider).snapshot?.paused ?? false;
    final next = explicit ?? !current;
    await ref.read(clipboardHistoryProvider.notifier).setPaused(paused: next);
    return ShellActionResult.ok(<String, Object?>{'paused': next});
  });

  bind('clipboard.start_drag', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final id = env.intParam('id', fallbackToArg: true);
    if (id == null) return ShellActionResult.error('missing clipboard id');
    final ok = await ref.read(clipboardHistoryProvider.notifier).startDrag(id);
    return ok
        ? ShellActionResult.okResult
        : ShellActionResult.error('start_drag failed');
  });

  bind('clipboard.read_full', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final id = env.intParam('id', fallbackToArg: true);
    if (id == null) return ShellActionResult.error('missing clipboard id');
    var mimeType = env.stringParam('mimeType') ?? '';
    if (mimeType.isEmpty) {
      final entry = ref
          .read(clipboardHistoryProvider)
          .entries
          .where((e) => e.id == id)
          .firstOrNull;
      mimeType = entry?.primaryMimeType ?? 'text/plain;charset=utf-8';
    }
    try {
      final data = await ref
          .read(clipboardHistoryServiceProvider)
          .readData(id, mimeType);
      final isText =
          data.mimeType.startsWith('text/') ||
          data.mimeType.contains('utf') ||
          data.mimeType == 'application/json';
      return ShellActionResult.ok(<String, Object?>{
        'id': data.itemId,
        'mimeType': data.mimeType,
        'byteLength': data.bytes.length,
        if (isText) 'text': utf8.decode(data.bytes, allowMalformed: true),
        'base64': base64Encode(data.bytes),
      });
    } on Object catch (err) {
      return ShellActionResult.error('read_full failed: $err');
    }
  });
}
