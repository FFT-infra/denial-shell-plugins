import 'dart:async';
import 'dart:convert';

import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/detached_run.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'shell_toast_host.dart';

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

  Timer? osdHideTimer;

  bind('toast.show', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final title = env.stringParam('title', fallbackToArg: true) ?? '';
    final body = env.stringParam('body') ?? env.stringParam('message') ?? '';
    final icon = env.stringParam('icon') ?? 'bell';
    final tone = env.stringParam('tone') ?? 'neutral';
    final durationMs = env.intParam('durationMs') ?? 3500;
    final id = shellToastStore.show(
      title: title,
      body: body,
      icon: icon,
      tone: tone,
      durationMs: durationMs,
    );
    if (id == 0) return ShellActionResult.error('empty toast message');
    return ShellActionResult.ok(<String, Object?>{'id': id});
  });

  bind('osd.show', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final label =
        env.stringParam('label', fallbackToArg: true) ??
        env.stringParam('title') ??
        '';
    final icon = env.stringParam('icon') ?? 'sliders';
    final unit = env.stringParam('unit') ?? '';
    final subtitle = env.stringParam('subtitle') ?? '';
    final value = env.doubleParam('value');
    final maxValue = env.doubleParam('maxValue') ?? 100.0;
    final durationMs = (env.intParam('durationMs') ?? 1600).clamp(300, 8000);
    osdHideTimer?.cancel();
    shellDataBus.publish('osd', <String, Object?>{
      'visible': true,
      'label': label,
      'icon': icon,
      'unit': unit,
      'subtitle': subtitle,
      if (value != null) 'value': value,
      'maxValue': maxValue,
      'timestampMs': DateTime.now().millisecondsSinceEpoch,
    });
    osdHideTimer = Timer(Duration(milliseconds: durationMs), () {
      shellDataBus.publish('osd', const <String, Object?>{'visible': false});
    });
    return ShellActionResult.okResult;
  });

  bind('notifications.send', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final summary =
        env.stringParam('summary', fallbackToArg: true) ??
        env.stringParam('title') ??
        '';
    final body = env.stringParam('body') ?? env.stringParam('message') ?? '';
    final urgency = env.stringParam('urgency') ?? 'normal';
    final icon = env.stringParam('icon') ?? '';
    if (summary.isEmpty && body.isEmpty) {
      return ShellActionResult.error('empty notification summary');
    }
    final args = <String>[
      '-a',
      'Denial',
      '-u',
      const <String>{'low', 'normal', 'critical'}.contains(urgency)
          ? urgency
          : 'normal',
      if (icon.isNotEmpty) ...<String>['-i', icon],
      summary.isEmpty ? 'Denial' : summary,
      if (body.isNotEmpty) body,
    ];
    final res = await runDetached(
      'notify-send',
      args,
      timeout: const Duration(seconds: 3),
    );
    if (res.exitCode != 0) {
      shellToastStore.show(
        title: summary.isEmpty ? body : summary,
        body: summary.isEmpty ? '' : body,
        icon: icon.isEmpty ? 'bell' : icon,
      );
      return ShellActionResult.ok(<String, Object?>{
        'fallback': 'toast',
        'exitCode': res.exitCode,
      });
    }
    return ShellActionResult.okResult;
  });
}
