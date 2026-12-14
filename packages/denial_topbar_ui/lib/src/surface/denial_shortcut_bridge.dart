import 'dart:convert';

import 'package:denial_flutter_sdk/models.dart'
    show
        DenialShortcutAction,
        DenialShortcutActionTarget,
        DenialShortcutBinding,
        DenialShortcutConfiguration,
        DenialShortcutPluginActionTarget,
        DenialShortcutTarget;
import 'package:denial_flutter_sdk/state.dart'
    show shortcutConfigurationProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Live bridge helpers that read and mutate Denial compositor shortcuts via
/// [shortcutConfigurationProvider] so `deniald` updates its in-memory bindings
/// immediately and persists `~/.config/denial/shortcuts.json`.
abstract final class DenialShortcutBridge {
  static const String spotlightActionId = 'denial_shell.omni_launcher.toggle';
  static const String launchpadActionId = 'denial_shell.launchpad.toggle';
  static const String legacySpotlightActionId = 'denial_spotlight.toggle';

  static Future<DenialShortcutConfiguration?> _ensureConfig(
    WidgetRef ref,
  ) async {
    final notifier = ref.read(shortcutConfigurationProvider.notifier);
    await notifier.refresh();
    return ref.read(shortcutConfigurationProvider).configuration;
  }

  static DenialShortcutBinding? findByKey(
    DenialShortcutConfiguration config,
    String shortcut,
  ) {
    final needle = shortcut.trim().toLowerCase();
    for (final b in config.shortcuts) {
      if (b.shortcut.trim().toLowerCase() == needle) return b;
    }
    return null;
  }

  static DenialShortcutBinding? findByPluginAction(
    DenialShortcutConfiguration config,
    String actionId,
  ) {
    for (final b in config.shortcuts) {
      final t = b.target;
      if (t is DenialShortcutPluginActionTarget && t.id == actionId) {
        return b;
      }
    }
    return null;
  }

  static Future<bool> _upsertBinding(
    WidgetRef ref, {
    required String shortcut,
    required DenialShortcutTarget target,
  }) async {
    final notifier = ref.read(shortcutConfigurationProvider.notifier);
    final cfg = await _ensureConfig(ref);
    if (cfg == null) return false;
    final existing = findByKey(cfg, shortcut);
    final binding = DenialShortcutBinding(shortcut: shortcut, target: target);
    if (existing != null) {
      return notifier.updateShortcut(
        existingShortcut: existing.shortcut,
        shortcut: binding,
      );
    }
    return notifier.addShortcut(binding);
  }

  static Future<bool> removeKey(WidgetRef ref, String shortcut) async {
    final notifier = ref.read(shortcutConfigurationProvider.notifier);
    final cfg = await _ensureConfig(ref);
    if (cfg == null) return false;
    final existing = findByKey(cfg, shortcut);
    if (existing == null) return true;
    return notifier.removeShortcut(existing.shortcut);
  }

  /// Applies macOS-aligned live Spotlight shortcuts directly in `deniald`:
  /// - `Super+Space` -> `denial_shell.omni_launcher.toggle`
  /// - `Ctrl+Space` -> `nextKeyboardLayout`
  /// - `Ctrl+Shift+Space` -> `previousKeyboardLayout`
  /// - Cleans stale `Super+D -> denial_spotlight.toggle`
  /// - Keeps `Super` untouched (Denial default).
  static Future<({bool ok, String message})> applyMacOsSpotlightDefaults(
    WidgetRef ref,
  ) async {
    final cfg = await _ensureConfig(ref);
    if (cfg == null) {
      final err = ref.read(shortcutConfigurationProvider).error;
      return (ok: false, message: err ?? 'shortcut configuration unavailable');
    }

    // 1. Remove stale legacy denial_spotlight.toggle binding if present.
    final stale = findByPluginAction(cfg, legacySpotlightActionId);
    if (stale != null) {
      await removeKey(ref, stale.shortcut);
    }

    // 2. Move Super+Shift+Space keyboard layout switch to Ctrl+Shift+Space if
    //    currently bound to previousKeyboardLayout.
    final latest1 = await _ensureConfig(ref);
    if (latest1 != null) {
      final prevLayoutOnSuper = findByKey(latest1, 'Super+Shift+Space');
      if (prevLayoutOnSuper != null &&
          prevLayoutOnSuper.target is DenialShortcutActionTarget &&
          (prevLayoutOnSuper.target as DenialShortcutActionTarget).action ==
              DenialShortcutAction.previousKeyboardLayout) {
        await removeKey(ref, prevLayoutOnSuper.shortcut);
      }
      if (findByKey(latest1, 'Ctrl+Shift+Space') == null) {
        await _upsertBinding(
          ref,
          shortcut: 'Ctrl+Shift+Space',
          target: const DenialShortcutActionTarget(
            DenialShortcutAction.previousKeyboardLayout,
          ),
        );
      }
    }

    // 3. Ensure Ctrl+Space switches keyboard layout before reclaiming Super+Space.
    final latest2 = await _ensureConfig(ref);
    if (latest2 != null && findByKey(latest2, 'Ctrl+Space') == null) {
      await _upsertBinding(
        ref,
        shortcut: 'Ctrl+Space',
        target: const DenialShortcutActionTarget(
          DenialShortcutAction.nextKeyboardLayout,
        ),
      );
    }

    // 4. Bind Super+Space -> denial_shell.omni_launcher.toggle live in deniald.
    final bound = await _upsertBinding(
      ref,
      shortcut: 'Super+Space',
      target: const DenialShortcutPluginActionTarget(spotlightActionId),
    );
    if (!bound) {
      final err = ref.read(shortcutConfigurationProvider).error;
      return (ok: false, message: err ?? 'failed to bind Super+Space');
    }

    final finalCfg = await _ensureConfig(ref);
    final superSpace = finalCfg == null
        ? null
        : findByKey(finalCfg, 'Super+Space');
    return (
      ok: true,
      message:
          'applied: Super+Space -> ${superSpace?.target.toJson() ?? spotlightActionId} (rev ${finalCfg?.revision})',
    );
  }

  /// Handles `shortcut <list|bind|bind-denial|remove|apply-macos-spotlight>`
  /// IPC subcommands.
  static Future<String> handleIpc(List<String> args, WidgetRef ref) async {
    final sub = args.isEmpty ? 'list' : args.first.trim().toLowerCase();
    switch (sub) {
      case 'list':
        final cfg = await _ensureConfig(ref);
        if (cfg == null) return 'err: shortcut configuration unavailable';
        final rows = <Map<String, Object?>>[
          for (final b in cfg.shortcuts)
            <String, Object?>{'shortcut': b.shortcut, 'target': b.target.toJson()},
        ];
        return jsonEncode(<String, Object?>{
          'revision': cfg.revision,
          'actionGeneration': cfg.actionGeneration,
          'pluginActionsCount': cfg.pluginActions.length,
          'hasSpotlightAction': cfg.pluginActions.any(
            (a) => a.id == spotlightActionId,
          ),
          'hasLaunchpadAction': cfg.pluginActions.any(
            (a) => a.id == launchpadActionId,
          ),
          'shortcuts': rows,
        });
      case 'apply-macos-spotlight':
        final res = await applyMacOsSpotlightDefaults(ref);
        return res.ok ? 'ok: ${res.message}' : 'err: ${res.message}';
      case 'bind':
        if (args.length < 3) {
          return 'err: usage: shortcut bind <Shortcut> <pluginActionId>';
        }
        final ok = await _upsertBinding(
          ref,
          shortcut: args[1].trim(),
          target: DenialShortcutPluginActionTarget(args[2].trim()),
        );
        if (!ok) {
          final err = ref.read(shortcutConfigurationProvider).error;
          return 'err: ${err ?? 'bind failed'}';
        }
        return 'ok: bound ${args[1].trim()} -> ${args[2].trim()}';
      case 'bind-denial':
        if (args.length < 3) {
          return 'err: usage: shortcut bind-denial <Shortcut> <denialAction>';
        }
        DenialShortcutAction? action;
        for (final a in DenialShortcutAction.values) {
          if (a.name == args[2].trim()) {
            action = a;
            break;
          }
        }
        if (action == null) return 'err: unknown denial action ${args[2]}';
        final ok = await _upsertBinding(
          ref,
          shortcut: args[1].trim(),
          target: DenialShortcutActionTarget(action),
        );
        if (!ok) {
          final err = ref.read(shortcutConfigurationProvider).error;
          return 'err: ${err ?? 'bind failed'}';
        }
        return 'ok: bound ${args[1].trim()} -> ${action.name}';
      case 'remove':
        if (args.length < 2) return 'err: usage: shortcut remove <Shortcut>';
        final ok = await removeKey(ref, args[1].trim());
        return ok ? 'ok: removed ${args[1].trim()}' : 'err: remove failed';
      default:
        return 'err: usage: shortcut <list|apply-macos-spotlight|bind|bind-denial|remove>';
    }
  }
}
