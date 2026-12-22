import 'dart:async';
import 'dart:convert';

import 'package:denial_design/kit_l10n.dart' show kitIsChineseNoContext;
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_services/keyboard_ime_probe.dart';
import 'package:denial_services/kit_palette_export.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/vpn_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'shell_data_bus_extra_bridge.dart';
import 'shell_ime_switch_hud.dart';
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
    final actionLabel = env.stringParam('actionLabel');
    final undoActionId = env.stringParam('undoActionId');
    final rawUndoParams = env.params['undoActionParams'];
    final undoParams = rawUndoParams is Map
        ? <String, Object?>{
            for (final e in rawUndoParams.entries) '${e.key}': e.value,
          }
        : const <String, Object?>{};
    final durationMs =
        env.intParam('durationMs') ??
        (actionLabel != null && actionLabel.isNotEmpty ? 5000 : 3500);
    final id = shellToastStore.show(
      title: title,
      body: body,
      icon: icon,
      tone: tone,
      durationMs: durationMs,
      actionLabel: actionLabel,
      onAction: undoActionId != null && undoActionId.isNotEmpty
          ? () => unawaited(
              shellActions.dispatch(
                ShellActionEnvelope(id: undoActionId, params: undoParams),
              ),
            )
          : null,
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

  bind('keyboard.next_layout', (_) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    ref.read(denialBridgeProvider).nextKeyboardLayout();
    notifyShellKeyboardImeChanged();
    final cfg = ref.read(keyboardConfigurationProvider).configuration;
    final layouts = cfg?.layouts ?? const [];
    final nextIdx = layouts.isEmpty ? 0 : ((cfg!.activeLayout + 1) % layouts.length);
    final cur = layouts.isNotEmpty ? layouts[nextIdx] : null;
    final zh = kitIsChineseNoContext();
    final data = <String, Object?>{
      'imActive': false,
      'layout': cur?.layout ?? 'us',
      'layoutLabel': cur?.label ?? 'English (US)',
    };
    final layoutEntries = <({String layout, String label})>[
      for (final l in layouts) (layout: l.layout, label: l.label),
    ];
    final glyph = formatMacImeGlyph(data);
    final label = formatMacImeLabel(data, zh: zh);
    showMacImeSwitchHud(
      badge: formatMacImeBadge(data),
      glyph: glyph,
      label: label,
      imActive: false,
      sources: buildMacImeSwitchSources(
        activeGlyph: glyph,
        activeLabel: label,
        imActive: false,
        zh: zh,
        layouts: layoutEntries,
      ),
    );
    return ShellActionResult.okResult;
  });

  bind('keyboard.toggle_im', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final active = env.boolParam('active');
    final ok = await toggleInputMethod(active: active);
    if (ok) {
      notifyShellKeyboardImeChanged();
      if (kitStore.read()['keyboardLedOsd'] != false) {
        final ime = await probeKeyboardIme();
        final zh = kitIsChineseNoContext();
        final data = <String, Object?>{
          'imActive': ime.imActive,
          'imName': ime.imName,
          'layout': 'us',
        };
        final cfg = ref.read(keyboardConfigurationProvider).configuration;
        final layoutEntries = <({String layout, String label})>[
          for (final l in cfg?.layouts ?? const [])
            (layout: l.layout, label: l.label),
        ];
        final glyph = formatMacImeGlyph(data);
        final label = formatMacImeLabel(data, zh: zh);
        showMacImeSwitchHud(
          badge: formatMacImeBadge(data),
          glyph: glyph,
          label: label,
          imActive: ime.imActive,
          sources: buildMacImeSwitchSources(
            activeGlyph: glyph,
            activeLabel: label,
            imActive: ime.imActive,
            zh: zh,
            rememberedImName: ime.imName,
            layouts: layoutEntries,
          ),
        );
      }
    }
    return ok
        ? ShellActionResult.okResult
        : ShellActionResult.error('fcitx5/ibus unavailable or failed');
  });

  bind('palette.restore_backup', (_) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final restored = await KitPaletteExport.restoreLastBackup();
    return ShellActionResult.ok(<String, Object?>{'restored': restored});
  });

  bind('night_light.set', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final ok = await NightLight.setConfig(
      nextKelvin: env.doubleParam('kelvin'),
      nextGamma: env.doubleParam('gamma'),
      nextContrast: env.doubleParam('contrast'),
      isEnabled: env.boolParam('enabled'),
    );
    return ok
        ? ShellActionResult.ok(<String, Object?>{
            'enabled': NightLight.enabled.value,
            'kelvin': NightLight.kelvin.value,
            'gamma': NightLight.gamma.value,
            'contrast': NightLight.contrast.value,
          })
        : ShellActionResult.error('night_light.set failed');
  });

  bind('vpn.connect', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final name = env.stringParam('name', fallbackToArg: true) ?? '';
    final kind = env.stringParam('kind') ?? '';
    final ok = await connectVpnProfile(name: name, kind: kind);
    return ok
        ? ShellActionResult.okResult
        : ShellActionResult.error('vpn.connect failed');
  });

  bind('vpn.disconnect', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final name = env.stringParam('name', fallbackToArg: true) ?? '';
    final kind = env.stringParam('kind') ?? '';
    final ok = await disconnectVpnProfile(name: name, kind: kind);
    return ok
        ? ShellActionResult.okResult
        : ShellActionResult.error('vpn.disconnect failed');
  });

  bind('vpn.toggle', (env) async {
    if (!isMounted()) return ShellActionResult.error('unmounted');
    final targetName = env.stringParam('name', fallbackToArg: true) ?? '';
    final targetKind = env.stringParam('kind') ?? '';
    final snap = await probeVpnStatus();
    if (snap.connections.isEmpty && targetName.isEmpty) {
      return ShellActionResult.error('no VPN profiles configured');
    }
    final activeMatch = snap.connections
        .where((c) => c.active && (targetName.isEmpty || c.name == targetName))
        .firstOrNull;
    if (activeMatch != null) {
      final ok = await disconnectVpnProfile(
        name: activeMatch.name,
        kind: activeMatch.kind,
      );
      return ok
          ? ShellActionResult.ok(<String, Object?>{'connected': false})
          : ShellActionResult.error('vpn.disconnect failed');
    }
    final nextProfile = targetName.isNotEmpty
        ? snap.connections.where((c) => c.name == targetName).firstOrNull
        : snap.connections.firstOrNull;
    final ok = await connectVpnProfile(
      name: nextProfile?.name ?? targetName,
      kind: nextProfile?.kind ?? targetKind,
    );
    return ok
        ? ShellActionResult.ok(<String, Object?>{'connected': true})
        : ShellActionResult.error('vpn.connect failed');
  });
}
