import 'dart:async';
import 'dart:convert';

import 'package:denial_design/kit_desktop_widgets.dart'
    show KitDesktopWidgetKind;
import 'package:denial_design/kit_layer.dart' show dispatchKitPanelKey;
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_output_target.dart'
    show resolveTargetOutputMonitorId;
import 'package:denial_design/kit_settings.dart' show openKitSettingsPage;
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:denial_flutter_sdk/state.dart'
    show displayLayoutProvider, shellControllerProvider;
import 'package:denial_module_engine/desktop_icons_spec.dart';
import 'package:denial_module_engine/desktop_pack_loader.dart'
    show desktopPackRuntime;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_services/desktop_files_service.dart'
    show shellDesktopFilesService;
import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/kit_event_hooks.dart';
import 'package:denial_services/kit_event_hooks_store.dart';
import 'package:denial_services/kit_ipc.dart';
import 'package:denial_services/kit_requests.dart';
import 'package:flutter/widgets.dart' show VoidCallback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_hud.dart';
import '../bar_preferences.dart';
import 'shell_window_frame_sync.dart' show setKitGtkWindowControlsSync;
import '../bar_settings.dart';
import '../desktop/desktop_icons_prefs.dart';
import '../launcher/launchpad_warm_host.dart' show shellLaunchpadRuntime;
import 'bar_ipc_extra_commands.dart';
import 'bar_runtime_bridge.dart';
import 'cua_ui_bridge.dart';
import 'dock_minimize_genie_overlay.dart' show debugGeniePreview;
import 'shell_data_bus_bridge.dart';
import 'shell_desktop_widgets_store.dart';
import 'shell_ime_switch_hud.dart';
import 'stage_manager_overlay.dart'
    show
        debugStageManagerDemoMonitor,
        setStageManagerMasterEnabled,
        toggleStageManagerMaster;

/// Handles `KitIpcServer` commands (`action`, `bus`, `manifest`, `preset`,
/// `panel`, `theme`, `dock`, `glassfrost`, `glasssurface`, `hook`, etc.) and
/// legacy `debugWords` commands for a [ShellRuntimeController].
class BarIpcCommandDispatcher {
  BarIpcCommandDispatcher({
    required this.ref,
    required this.monitorId,
    required this.outputName,
    required this.isMounted,
    required this.dataBusBridge,
    required this.fallbackOpenDeclarativeSlot,
    required this.fallbackOpenAbout,
    required this.fallbackOpenSettings,
    required this.fallbackCloseAll,
  });

  final WidgetRef ref;
  final int monitorId;
  final String outputName;
  final bool Function() isMounted;
  final ShellDataBusBridge? Function() dataBusBridge;
  final void Function(String slot) fallbackOpenDeclarativeSlot;
  final VoidCallback fallbackOpenAbout;
  final void Function({int? page, String? pageId}) fallbackOpenSettings;
  final VoidCallback fallbackCloseAll;

  String? _preOverridePreset;

  ({int monitorId, String outputName, BarRuntimeHooks? hooks})
  _resolveTargetOutput() {
    final layout = ref.read(displayLayoutProvider);
    final realOutputs = <int>[
      if (layout != null)
        for (final o in layout.outputs)
          if (!o.inputOnly) o.monitorId,
    ];
    final focusedMonitorId =
        ref.read(shellControllerProvider).foregroundWindow?.monitorId;
    final targetId =
        resolveTargetOutputMonitorId(
          focusedMonitorId: focusedMonitorId,
          mainMonitorId: monitorId,
          availableMonitorIds: realOutputs,
        ) ??
        monitorId;
    var targetName = outputName;
    if (layout != null) {
      for (final o in layout.outputs) {
        if (o.monitorId == targetId) {
          targetName = o.name;
          break;
        }
      }
    }
    final hooks =
        BarRuntimeBridge.forMonitor(targetId) ??
        BarRuntimeBridge.forMonitor(monitorId);
    return (monitorId: targetId, outputName: targetName, hooks: hooks);
  }

  Future<String> handleIpcCommand(KitIpcCommand cmd) async {
    if (!isMounted()) return 'err: unmounted';
    switch (cmd.verb) {
      case 'help':
        return 'commands: action <id> [arg|json] | bus [topic|demands] | config <get|set|list|reset> ... | pack <list|status|enable|disable|reload|activate|deactivate> [id] | palette <export|restore> | usb <list|eject> [dev] | launcher [mode|toggle] [query] | wallpaper next | ui <snapshot|act|status> [json] | windows <list|activate|close|minimize|place|maximize|fullscreen|restore> [...] | manifest <set <json>|reset> | script <status|list|activate <id>|deactivate|reload [id]> | preset <id> | editmode [on|off|toggle|bar|dock] | panel <cc|nc|wifi|bt|volume|battery|clipboard|settings|about|tray|close> | settings <page> [tab] | focus <anchorId> [page] | theme <dark|light|toggle> | dock <on|off|toggle> | glassfrost <0..1> | glasssurface ... | hook <trigger> | list-actions | status';
      case 'ui':
        return CuaUiBridge.handleUiCommand(cmd);
      case 'windows':
        return CuaUiBridge.handleWindowsCommand(cmd, ref);
      case 'launchpad':
        final target = _resolveTargetOutput();
        final res = await shellActions.dispatch(
          ShellActionEnvelope(
            id: 'launchpad.toggle',
            target: ShellActionTarget(
              outputName: target.outputName,
              monitorId: target.monitorId,
            ),
          ),
        );
        return res.isOk
            ? 'ok'
            : 'err: ${res.message.isNotEmpty ? res.message : 'failed'}';
      case 'force_quit':
        KitRequests.send(BarRequests.forceQuit);
        return 'ok';
      case 'ime_hud':
        final mode = cmd.args.isNotEmpty ? cmd.args.first.trim().toLowerCase() : 'zh';
        final active = mode != 'en' && mode != 'abc';
        showMacImeSwitchHud(
          badge: active ? '拼' : 'ABC',
          label: active ? '简体拼音' : 'ABC 英文',
          imActive: active,
          hold: const Duration(milliseconds: 2200),
        );
        return 'ok';
      case 'genie_demo':
        if (cmd.args.isEmpty || cmd.args.first == 'clear') {
          debugGeniePreview.value = null;
          return 'ok: cleared';
        }
        var effectMode = 'genie';
        var progRaw = cmd.args.first;
        if (progRaw == 'scale' || progRaw == 'genie') {
          effectMode = progRaw;
          progRaw = cmd.args.length > 1 ? cmd.args[1] : '0.52';
        }
        final progress = (double.tryParse(progRaw) ?? 0.52).clamp(0.0, 1.0);
        debugGeniePreview.value = (
          monitorId: _resolveTargetOutput().monitorId,
          progress: progress,
          mode: effectMode,
        );
        return 'ok: $effectMode @ $progress';
      case 'stage':
        final sub = cmd.args.isNotEmpty
            ? cmd.args.first.trim().toLowerCase()
            : 'toggle';
        switch (sub) {
          case 'on':
            await setStageManagerMasterEnabled(true);
            return 'ok: stage on';
          case 'off':
            await setStageManagerMasterEnabled(false);
            debugStageManagerDemoMonitor.value = null;
            return 'ok: stage off';
          case 'demo':
            debugStageManagerDemoMonitor.value =
                _resolveTargetOutput().monitorId;
            return 'ok: stage demo';
          case 'clear':
            debugStageManagerDemoMonitor.value = null;
            return 'ok: stage demo cleared';
          default:
            await toggleStageManagerMaster();
            return 'ok: stage toggled';
        }
      case 'config':
      case 'pack':
      case 'palette':
      case 'usb':
      case 'launcher':
      case 'shortcut':
      case 'wallpaper':
        final target = _resolveTargetOutput();
        final extraReply = await dispatchExtraIpcCommand(
          cmd,
          ref: ref,
          monitorId: target.monitorId,
          outputName: target.outputName,
          openSlot: (slot) {
            fallbackOpenDeclarativeSlot(slot);
            return true;
          },
        );
        if (extraReply != null) return extraReply;
        return 'err: unhandled command ${cmd.verb}';
      case 'list-actions':
        return <String>[
          for (final id in <String>{
            ...kitActions.specs.map((s) => s.id),
            ...shellActions.registeredIds,
          }.toList()
            ..sort())
            id,
        ].join('\n');
      case 'bus':
        return _handleBus(cmd);
      case 'manifest':
        return _handleManifest(cmd);
      case 'script':
        return _handleScript(cmd);
      case 'status':
        return jsonEncode(<String, Object?>{
          'preset': kitPreset.value,
          'manifest': shellManifestRegistry.activeOverrideId ?? kitPreset.value,
          'paletteOverride': kitPaletteOverride.value,
          'dark': kitSystemIsDark(ref.read(shellSettingsProvider)),
          'dock': kitDockEnabled.value,
          'editMode': kitDesktopEditMode.value,
          'glassFrost': kitGlassFrost.value,
          'activeHooks': kitEventHooks.value.where((r) => r.enabled).length,
          'busActiveTopics': shellDataBus.activeTopics.toList()..sort(),
          'scriptRuntime': shellScriptManager.statusSummary(),
        });
      case 'theme-palette':
        final arg = cmd.args.isNotEmpty ? cmd.args.first.trim().toLowerCase() : '';
        if (arg.isEmpty || arg == 'reset' || arg == 'default' || arg == 'auto') {
          kitPaletteOverride.set(null);
          return 'ok: default';
        }
        kitPaletteOverride.set(arg);
        return kitPaletteOverride.value == arg ? 'ok: $arg' : 'err: unknown palette $arg';
      case 'action':
        final env = ShellActionEnvelope.parseIpcCommand(cmd.rawLine);
        if (env == null) return 'err: invalid action';
        final target = _resolveTargetOutput();
        final res = await shellActions.dispatch(
          env.withDefaultTarget(
            ShellActionTarget(
              outputName: target.outputName,
              monitorId: target.monitorId,
            ),
          ),
          caller: ShellActionCaller.ipc,
        );
        return res.isOk
            ? 'ok'
            : 'err: ${res.message.isNotEmpty ? res.message : 'unknown or unhandled action ${env.id}'}';
      case 'panelkey':
        if (cmd.args.isEmpty) return 'err: missing key';
        final handled = dispatchKitPanelKey(cmd.args.first.trim());
        return handled ? 'ok' : 'err: no active panel or unhandled key';
      case 'hook':
        if (cmd.args.isEmpty) return 'err: missing trigger';
        final trigger = KitEventTrigger.tryParse(cmd.args.first);
        if (trigger == null) return 'err: unknown trigger ${cmd.args.first}';
        final matching = KitEventHookEngine.rulesForTrigger(
          trigger,
          kitEventHooks.value,
        );
        for (final r in matching) {
          await kitActions.invokeBinding(r.binding, monitorId: monitorId);
        }
        return 'ok: fired ${matching.length}';
      case 'desktopicons':
        return _handleDesktopIcons(cmd);
      default:
        runCommandWords(cmd.words);
        return 'ok';
    }
  }

  Future<String> _handleDesktopIcons(KitIpcCommand cmd) async {
    final presetId = kitPreset.value;
    final sub = cmd.args.isEmpty ? 'status' : cmd.args.first.trim().toLowerCase();
    switch (sub) {
      case 'status':
        return jsonEncode(<String, Object?>{
          'preset': presetId,
          'enabled': effectiveDesktopIconsEnabled(presetId),
          'flow': effectiveDesktopIconsFlow(presetId).name,
          'size': effectiveDesktopIconsSize(presetId).id,
          'sortBy': kitDesktopIconsSortBy.value.id,
          'autoArrange': effectiveDesktopIconsAutoArrange(presetId),
          'snapToGrid': effectiveDesktopIconsSnapToGrid(presetId),
          'useStacks': effectiveDesktopIconsUseStacks(presetId),
          'showHome': effectiveDesktopIconsShowHome(presetId),
          'showTrash': effectiveDesktopIconsShowTrash(presetId),
          'showVolumes': effectiveDesktopIconsShowVolumes(presetId),
          'showHidden': kitDesktopIconsShowHidden.value,
          'primaryOutputOnly': kitDesktopIconsPrimaryOutputOnly.value,
          'desktopDir': shellDesktopFilesService.desktopDir,
          'itemCount': shellDesktopFilesService.items.length,
          'items': <String>[
            for (final it in shellDesktopFilesService.items) it.displayName,
          ],
          'trashCount': shellDesktopFilesService.trashCount,
        });
      case 'enable':
      case 'on':
        setKitDesktopIconsEnabled(true);
        return 'ok: desktopicons enabled';
      case 'disable':
      case 'off':
        setKitDesktopIconsEnabled(false);
        return 'ok: desktopicons disabled';
      case 'toggle':
        final next = !effectiveDesktopIconsEnabled(presetId);
        setKitDesktopIconsEnabled(next);
        return 'ok: desktopicons ${next ? 'enabled' : 'disabled'}';
      case 'stacks':
        final val = cmd.args.length >= 2 ? cmd.args[1].trim().toLowerCase() : '';
        final next = val == 'on' || val == 'true'
            ? true
            : (val == 'off' || val == 'false'
                  ? false
                  : !effectiveDesktopIconsUseStacks(presetId));
        setKitDesktopIconsUseStacks(next);
        return 'ok: stacks ${next ? 'on' : 'off'}';
      case 'snap':
        final val = cmd.args.length >= 2 ? cmd.args[1].trim().toLowerCase() : '';
        final next = val == 'on' || val == 'true'
            ? true
            : (val == 'off' || val == 'false'
                  ? false
                  : !effectiveDesktopIconsSnapToGrid(presetId));
        setKitDesktopIconsSnapToGrid(next);
        return 'ok: snap ${next ? 'on' : 'off'}';
      case 'size':
        if (cmd.args.length < 2) return 'err: missing size';
        final parsed = DesktopIconsSizePreset.fromId(
          cmd.args[1].trim(),
          effectiveDesktopIconsSize(presetId),
        );
        setKitDesktopIconsSize(parsed);
        return 'ok: size ${parsed.id}';
      case 'flow':
        if (cmd.args.length < 2) return 'err: missing flow';
        final f = cmd.args[1].trim().toLowerCase().contains('right')
            ? DesktopIconsFlow.topRightVertical
            : DesktopIconsFlow.topLeftVertical;
        setKitDesktopIconsFlow(f);
        return 'ok: flow ${f.name}';
      case 'sort':
        if (cmd.args.length < 2) return 'err: missing sort';
        final s = DesktopIconsSortBy.fromId(cmd.args[1].trim().toLowerCase());
        setKitDesktopIconsSort(s);
        return 'ok: sort ${s.id}';
      case 'refresh':
        await shellDesktopFilesService.refresh();
        return 'ok: ${shellDesktopFilesService.items.length} items';
      case 'reset':
        resetKitDesktopIconsToPresetDefaults(clearPositions: true);
        return 'ok: reset to preset defaults';
      case 'menu':
      case 'quicklook':
      case 'rename':
      case 'newfolder':
      case 'place':
      case 'close':
        final arg = cmd.args.length >= 2 ? cmd.args.sublist(1).join(' ') : '';
        dispatchDesktopIconsCommand(sub, arg);
        return 'ok: $sub${arg.isEmpty ? '' : ' $arg'}';
      default:
        return 'err: usage: desktopicons status|enable|disable|toggle|stacks|snap|size|flow|sort|refresh|reset|menu|quicklook|rename|newfolder|place|close';
    }
  }

  String _handleBus(KitIpcCommand cmd) {
    if (cmd.args.isEmpty) {
      return jsonEncode(<String, Object?>{
        'defaultOutput': shellDataBus.defaultOutputName,
        'activeTopics': shellDataBus.activeTopics.toList()..sort(),
        'needsSecondTick': shellDataBus.needsSecondTick,
      });
    }
    final arg = cmd.args.first.trim();
    if (arg == 'demands') {
      return jsonEncode(<String, Object?>{
        'hasAny': shellDataBus.hasAnySubscribers,
        'activeTopics': shellDataBus.activeTopics.toList()..sort(),
        'needsSecondTick': shellDataBus.needsSecondTick,
      });
    }
    dataBusBridge()?.publishTopicSnapshotOnce(arg);
    return jsonEncode(shellDataBus.readTopic(arg, outputName: outputName));
  }

  String _handleManifest(KitIpcCommand cmd) {
    final trimmed = cmd.rawLine.trim();
    final lower = trimmed.toLowerCase();
    if (lower == 'manifest reset' ||
        (cmd.args.isNotEmpty && cmd.args.first == 'reset')) {
      shellScriptManager.deactivateShell();
      shellManifestRegistry.clearAllOverrides(persist: true);
      final restoreId = _preOverridePreset;
      _preOverridePreset = null;
      final targetPreset = restoreId != null && restoreId.isNotEmpty
          ? restoreId
          : 'mac';
      if (restoreId != null && restoreId.isNotEmpty) {
        applyShellPreset(ref, ShellPreset.byId(targetPreset));
      }
      return 'ok: reset to $targetPreset';
    }
    if (lower.startsWith('manifest set ')) {
      final rawJson = trimmed.substring('manifest set '.length).trim();
      if (rawJson.isEmpty) return 'err: missing manifest json';
      final parsed = ShellManifestGuard.parseJsonString(
        rawJson,
        resolveFallback: shellManifestRegistry.resolve,
      );
      if (parsed.manifest == null || parsed.usedFallback) {
        final detail = parsed.diagnostics.isEmpty
            ? 'invalid manifest'
            : parsed.diagnostics.join('; ');
        return 'err: $detail';
      }
      final manifest = parsed.manifest!;
      _preOverridePreset ??= kitPreset.value;
      shellManifestRegistry.setActiveOverride(manifest, persist: true);
      return 'ok: ${manifest.id} (${manifest.surfaces.length} surfaces)';
    }
    return 'err: usage: manifest set <json> | manifest reset';
  }

  Future<String> _handleScript(KitIpcCommand cmd) async {
    final sub = cmd.args.isEmpty ? 'status' : cmd.args.first.trim().toLowerCase();
    switch (sub) {
      case 'status':
      case 'list':
        return jsonEncode(shellScriptManager.statusSnapshot());
      case 'deactivate':
        shellScriptManager.deactivateShell();
        return 'ok';
      case 'activate':
        final id = cmd.args.length > 1 ? cmd.args[1].trim() : '';
        if (id.isEmpty) return 'err: missing script shell id';
        final ok = await shellScriptManager.activateShell(id);
        return ok ? 'ok: $id' : 'err: failed activating script shell $id';
      case 'tryon':
        final id = cmd.args.length > 1 ? cmd.args[1].trim() : '';
        if (id.isEmpty) return 'err: missing script shell id';
        final ok = await shellScriptManager.activateShellWithTryOn(
          id,
          previousPresetId: kitPreset.value,
        );
        return ok ? 'ok: tryon $id' : 'err: failed try-on $id';
      case 'keep':
        shellScriptManager.tryOn.confirmKeep();
        return 'ok';
      case 'revert':
        await shellScriptManager.tryOn.revertNow();
        return 'ok';
      case 'reload':
        final id = cmd.args.length > 1 ? cmd.args[1].trim() : '';
        final root = kitStore.file?.parent;
        if (root != null && root.existsSync()) {
          final activeBefore = desktopPackRuntime.activePackId;
          desktopPackRuntime.scanAndRegister(root, restoreActive: false);
          if (activeBefore != null) {
            final refreshed = desktopPackRuntime.byId(activeBefore);
            if (refreshed != null) {
              desktopPackRuntime.activate(
                refreshed,
                persist: false,
                playStartupSound: false,
              );
            }
          }
        }
        if (id.isEmpty) {
          await shellScriptManager.reloadAll();
        } else {
          await shellScriptManager.reloadPack(id);
        }
        return jsonEncode(shellScriptManager.statusSnapshot());
      case 'launcher':
        final query = cmd.args.length > 1 ? cmd.args.sublist(1).join(' ') : '';
        final items = await shellScriptManager.searchLauncher(query);
        return jsonEncode(<Map<String, Object?>>[
          for (final item in items) item.toJson(),
        ]);
      default:
        return 'err: usage: script <status|list|activate <id>|tryon <id>|keep|revert|deactivate|reload [id]|launcher [q]>';
    }
  }

  void runCommandWords(List<String> words) {
    if (words.isEmpty || !isMounted()) return;
    final number = words.length > 1 ? int.tryParse(words[1]) ?? 0 : 0;
    final target = _resolveTargetOutput();
    final hooks = target.hooks;
    switch (words.first) {
      case 'desktopwidget':
        final sub = words.length > 1 ? words[1].toLowerCase() : '';
        if (sub == 'clear') {
          clearAllUserDesktopWidgets();
        } else if (sub == 'remove' && words.length > 2) {
          removeUserDesktopWidget(words[2]);
        } else if (sub == 'add') {
          final kind =
              KitDesktopWidgetKind.tryParse(
                words.length > 2 ? words[2] : 'weather',
              ) ??
              KitDesktopWidgetKind.weather;
          addUserDesktopWidget(kind);
        }
      case 'close':
        shellLaunchpadRuntime.close();
        fallbackCloseAll();
      case 'editmode':
        final arg = words.length > 1 ? words[1] : 'toggle';
        if (arg == 'off') {
          kitDesktopEditMode.value = false;
        } else if (arg == 'dock') {
          kitDesktopEditSelected.value = 'dock';
          kitDesktopEditMode.value = true;
        } else if (arg == 'widgets') {
          kitDesktopEditSelected.value = 'widgets';
          kitDesktopEditMode.value = true;
        } else if (arg == 'bar') {
          kitDesktopEditSelected.value = 'bar';
          kitDesktopEditMode.value = true;
        } else if (arg == 'on') {
          kitDesktopEditSelected.value = '';
          kitDesktopEditMode.value = true;
        } else {
          kitDesktopEditMode.value = !kitDesktopEditMode.value;
        }
      case 'barhud':
        final kind = words.length > 1 ? words[1] : 'volume';
        final pct = words.length > 2 ? (int.tryParse(words[2]) ?? 55) : 55;
        final forceHover = words.length > 3 && words[3] == 'hover';
        if (hooks != null) {
          hooks.onShowHud(kind, pct, forceHover);
        } else if (kind == 'close') {
          BarHudHost.dismiss(ref);
        }
      case 'dark':
        setKitSystemDarkMode(ref, true);
      case 'light':
        setKitSystemDarkMode(ref, false);
      case 'theme':
        final mode = words.length > 1 ? words[1].toLowerCase() : 'toggle';
        if (mode == 'dark') {
          setKitSystemDarkMode(ref, true);
        } else if (mode == 'light') {
          setKitSystemDarkMode(ref, false);
        } else {
          final cur = kitSystemIsDark(ref.read(shellSettingsProvider));
          setKitSystemDarkMode(ref, !cur);
        }
      case 'panel':
        if (words.length > 1) {
          final target = words[1].toLowerCase();
          runCommandWords(<String>[
            switch (target) {
              'nc' || 'notifications' => 'clock',
              'bt' => 'bluetooth',
              'vol' => 'volume',
              'bat' => 'battery',
              'clip' => 'clipboard',
              _ => target,
            },
            if (words.length > 2) ...words.sublist(2),
          ]);
        }
      case 'panelkey':
        if (words.length > 1) {
          dispatchKitPanelKey(words[1].trim());
        }
      case 'hook':
        if (words.length > 1) {
          final trigger = KitEventTrigger.tryParse(words[1]);
          if (trigger != null) {
            for (final rule in KitEventHookEngine.rulesForTrigger(
              trigger,
              kitEventHooks.value,
            )) {
              unawaited(
                kitActions.invokeBinding(rule.binding, monitorId: monitorId),
              );
            }
          }
        }
      case 'ask':
        if (words.length > 1) {
          KitRequests.send(words[1], monitorId: monitorId);
        }
      case 'action':
        final binding = kitActions.parseCommand(words.join(' '));
        if (binding != null) {
          unawaited(kitActions.invokeBinding(binding, monitorId: monitorId));
        }
      case 'preset':
        if (words.length > 1) {
          final requestedId = words[1].trim();
          var pack = desktopPackRuntime.byId(requestedId);
          if (pack == null) {
            final root = kitStore.file?.parent;
            if (root != null && root.existsSync()) {
              desktopPackRuntime.scanAndRegister(root, restoreActive: false);
              pack = desktopPackRuntime.byId(requestedId);
            }
          }
          if (pack != null) {
            shellScriptManager.deactivateShell();
            desktopPackRuntime.activate(pack, persist: true);
            break;
          }
          _preOverridePreset = null;
          final fresh =
              words.length > 2 && words[2].toLowerCase() == 'fresh';
          applyShellPreset(ref, ShellPreset.byId(requestedId), fresh: fresh);
        }
      case 'dock':
        if (words.length > 1 && words[1] == 'toggle') {
          kitDockEnabled.value = !kitDockEnabled.value;
        } else {
          kitDockEnabled.value = words.length < 2 || words[1] != 'off';
        }
      case 'windowcontrols':
        if (words.length > 1) {
          final arg = words[1].toLowerCase();
          setKitGtkWindowControlsSync(arg == 'on' || arg == 'true' || arg == '1');
        }
      case 'glassfrost':
        final parsed = words.length > 1 ? double.tryParse(words[1]) : null;
        if (parsed != null && parsed.isFinite) {
          kitGlassFollowSystem.value = false;
          kitGlassFrost.value = parsed.clamp(0.0, 1.0).toDouble();
        }
      case 'glasssurface':
        if (words.length > 1 && words[1] == 'reset') {
          kitGlassSurfaces.clearAll();
        } else if (words.length > 2) {
          final tier = switch (words[1]) {
            'dock' => KitTier.dock,
            'menu' => KitTier.menu,
            'popover' => KitTier.popover,
            'card' => KitTier.card,
            _ => null,
          };
          if (tier != null) {
            if (words[2] == 'reset') {
              kitGlassSurfaces.clearTier(tier);
            } else if (words.length > 3) {
              final val = words[3] == 'null' ? null : double.tryParse(words[3]);
              kitGlassSurfaces.updateTier(
                tier,
                (cur) => switch (words[2]) {
                  'frost' => cur.copyWith(frost: () => val),
                  'refraction' => cur.copyWith(refraction: () => val),
                  'rim' => cur.copyWith(rim: () => val),
                  'blur' => cur.copyWith(blur: () => val),
                  _ => cur,
                },
              );
            }
          }
        }
      case 'cc':
        if (hooks != null) {
          hooks.onOpenControlCenter();
        } else {
          fallbackOpenDeclarativeSlot('primaryPanel');
        }
      case 'clock':
        if (hooks != null) {
          hooks.onOpenNotifications();
        } else {
          fallbackOpenDeclarativeSlot('notificationPanel');
        }
      case 'wifi':
        hooks?.onOpenWifi();
      case 'bluetooth':
        hooks?.onOpenBluetooth();
      case 'volume':
        hooks?.onOpenVolume();
      case 'battery':
        hooks?.onOpenBattery();
      case 'clipboard':
        hooks?.onOpenClipboard();
      case 'system':
        hooks?.onOpenSystemMenu();
      case 'about':
        if (hooks != null) {
          hooks.onOpenAbout();
        } else {
          fallbackOpenAbout();
        }
      case 'focus':
        if (words.length > 1) {
          openKitSettingsPage(
            words.length > 2 ? words[2] : 'system',
            focusId: words[1],
          );
        }
      case 'settings':
        if (words.length > 1 && int.tryParse(words[1]) == null) {
          final targetPage = words.length > 2
              ? '${words[1]}#${words[2]}'
              : words[1];
          if (hooks != null) {
            hooks.onOpenSettings(pageId: targetPage);
          } else {
            fallbackOpenSettings(pageId: targetPage);
          }
        } else {
          if (hooks != null) {
            hooks.onOpenSettings(page: number);
          } else {
            fallbackOpenSettings(page: number);
          }
        }
      case 'tray':
        final hosted =
            BarRuntimeBridge.hostedTrayForMonitor(target.monitorId) ??
            BarRuntimeBridge.hostedTrayForMonitor(monitorId);
        final barHidden =
            shellSurfaceRuntime.effectiveBarMode(
              dockEnabled: kitDockEnabled.value,
            ) ==
            KitBarMode.hidden;
        final openTray = barHidden
            ? (hosted?.onOpenTray() ?? hooks?.onOpenTray())
            : (hooks?.onOpenTray() ?? hosted?.onOpenTray());
        openTray?.call();
      case 'trayfold':
        final fold = words.length > 1
            ? BarTrayFold.parse(words[1])
            : BarTrayFold.floatingBar;
        ref
            .read(barSettingsProvider.notifier)
            .save((s) => s.copyWith(collapseItems: true, trayFold: fold));
    }
  }
}
