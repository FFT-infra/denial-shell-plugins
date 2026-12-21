import 'dart:async';
import 'dart:io';

import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/kit_material.dart'
    show KitGlassSurfaceOverride, KitSurfaceMode, KitTier;
import 'package:denial_design/kit_panel_style.dart'
    show KitPanelStyle, KitWidgetStyle;
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart'
    show
        KitStyle,
        kitGlassBlur,
        kitGlassConvexity,
        kitGlassDispersion,
        kitGlassFollowSystem,
        kitGlassFrost,
        kitGlassRefraction,
        kitGlassRim,
        kitGlassSaturation,
        kitGlassSurfaces,
        kitPanelStyle,
        kitSurfaceMode,
        kitWidgetStyle;
import 'package:denial_module_engine/kit_module_runtime.dart'
    show syncKitDeclarativeModules;
import 'package:denial_module_engine/kit_module_schema.dart' show kitModules;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_services/kit_action_registry.dart' show KitActionBinding;
import 'package:denial_services/kit_context_menu_actions.dart'
    show kitContextMenuActions;
import 'package:denial_services/kit_event_hooks.dart' show KitEventHookRule;
import 'package:denial_services/kit_event_hooks_store.dart' show kitEventHooks;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../island/island.dart'
    show
        islandHomeActions,
        islandHomeModuleId,
        setIslandHomeActions,
        setIslandHomeModuleId;
import '../l10n.dart';

enum _Tool { none, naming, importing, exporting, deleting }

/// Preset management toolbar embedded directly inside the Presets card.
class PresetTools extends ConsumerStatefulWidget {
  const PresetTools({
    required this.current,
    required this.modified,
    required this.settings,
    super.key,
  });

  final ShellPreset current;
  final bool modified;
  final BarSettings settings;

  @override
  ConsumerState<PresetTools> createState() => _PresetToolsState();
}

class _PresetToolsState extends ConsumerState<PresetTools> {
  static String? _lastImportRollbackJson;
  final TextEditingController _name = TextEditingController();
  _Tool _tool = _Tool.none;
  List<File> _files = const <File>[];
  String? _message;
  bool _failed = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _open(_Tool tool) => setState(() {
    _tool = _tool == tool ? _Tool.none : tool;
    _message = null;
    if (_tool == _Tool.importing) _files = kitPresets.files();
    if (_tool == _Tool.naming) _name.text = '';
  });

  void _done(String message, {bool failed = false}) {
    if (!mounted) return;
    setState(() {
      _tool = _Tool.none;
      _message = message;
      _failed = failed;
    });
  }

  String _fault(ShellPresetFault fault) => context.tr(switch (fault) {
    ShellPresetFault.notJson =>
      'That is not a preset: the text is not valid JSON.',
    ShellPresetFault.notPreset => 'That is not a preset of this shell.',
    ShellPresetFault.newer =>
      'That preset was written by a newer version and cannot be read here.',
  });

  void _saveAs() {
    final label = _name.text.trim();
    if (label.isEmpty) return;
    final preset = saveShellPresetAs(widget.settings, label);
    _done(context.tr('Saved as “{}”.', preset.label));
  }

  void _update() {
    final current = widget.current;
    kitPresets.save(
      snapshotShellPreset(
        widget.settings,
        id: current.id,
        label: current.label,
      ),
    );
    _done(context.tr('“{}” now holds the shell as it stands.', current.label));
  }

  Map<String, Object?> _bundleExtras() {
    final base = widget.settings.exportBundle();
    final declarative = kitModules.exportJson();
    final surfacesJson = <String, Map<String, double>>{
      for (final entry in kitGlassSurfaces.value.entries)
        if (entry.value.hasOverrides) entry.key.name: entry.value.toJson(),
    };
    final contextMenusJson = <String, List<Map<String, Object?>>>{
      for (final entry in kitContextMenuActions.value.entries)
        if (entry.value.isNotEmpty)
          entry.key: <Map<String, Object?>>[
            for (final b in entry.value) b.toJson(),
          ],
    };
    final hooksJson = <Map<String, Object?>>[
      for (final r in kitEventHooks.value) r.toJson(),
    ];
    return <String, Object?>{
      ...base,
      if (declarative.isNotEmpty) 'declarativeModules': declarative,
      'shellGlass': <String, Object?>{
        'frost': kitGlassFrost.value,
        'followSystem': kitGlassFollowSystem.value,
        'refraction': kitGlassRefraction.value,
        'rim': kitGlassRim.value,
        'blur': kitGlassBlur.value,
        'convexity': kitGlassConvexity.value,
        'dispersion': kitGlassDispersion.value,
        'saturation': kitGlassSaturation.value,
        if (kitSurfaceMode.value != null)
          'surfaceMode': kitSurfaceMode.value!.name,
        if (kitPanelStyle.value != null)
          'panelStyle': kitPanelStyle.value!.name,
        if (kitWidgetStyle.value != null)
          'widgetStyle': kitWidgetStyle.value!.name,
        if (surfacesJson.isNotEmpty) 'surfaces': surfacesJson,
      },
      'islandBundle': <String, Object?>{
        'homeActions': islandHomeActions.value,
        if (islandHomeModuleId.value != null)
          'homeModuleId': islandHomeModuleId.value,
      },
      if (contextMenusJson.isNotEmpty) 'contextMenuActions': contextMenusJson,
      if (hooksJson.isNotEmpty) 'eventHooks': hooksJson,
    };
  }

  void _applyShellBundleExtras(Map<String, Object?> extras) {
    final glass = extras['shellGlass'];
    if (glass is Map) {
      final frost = glass['frost'];
      if (frost is num && frost.isFinite) {
        kitGlassFrost.value = frost.toDouble().clamp(0.0, 1.0);
      }
      final follow = glass['followSystem'];
      if (follow is bool) kitGlassFollowSystem.value = follow;
      final refraction = glass['refraction'];
      if (refraction is num && refraction.isFinite) {
        kitGlassRefraction.value = refraction.toDouble().clamp(0.0, 1.5);
      }
      final rim = glass['rim'];
      if (rim is num && rim.isFinite) {
        kitGlassRim.value = rim.toDouble().clamp(0.0, 1.5);
      }
      final blur = glass['blur'];
      if (blur is num && blur.isFinite) {
        kitGlassBlur.value = blur.toDouble().clamp(0.0, 1.5);
      }
      final convexity = glass['convexity'];
      if (convexity is num && convexity.isFinite) {
        kitGlassConvexity.value = convexity.toDouble().clamp(0.0, 1.5);
      }
      final dispersion = glass['dispersion'];
      if (dispersion is num && dispersion.isFinite) {
        kitGlassDispersion.value = dispersion.toDouble().clamp(0.0, 1.0);
      }
      final saturation = glass['saturation'];
      if (saturation is num && saturation.isFinite) {
        kitGlassSaturation.value = saturation.toDouble().clamp(0.6, 2.0);
      }
      if (glass.containsKey('surfaceMode')) {
        kitSurfaceMode.value = KitSurfaceMode.tryParse(glass['surfaceMode']);
      }
      if (glass.containsKey('panelStyle')) {
        kitPanelStyle.value = KitPanelStyle.tryParse(glass['panelStyle']);
      }
      if (glass.containsKey('widgetStyle')) {
        kitWidgetStyle.value = KitWidgetStyle.tryParse(glass['widgetStyle']);
      }
      final surfaces = glass['surfaces'];
      if (surfaces is Map) {
        final next = <KitTier, KitGlassSurfaceOverride>{};
        for (final tier in KitTier.values) {
          final ov = KitGlassSurfaceOverride.fromJson(surfaces[tier.name]);
          if (ov.hasOverrides) next[tier] = ov;
        }
        kitGlassSurfaces.value = next;
      }
    }
    final island = extras['islandBundle'];
    if (island is Map) {
      final actions = island['homeActions'];
      if (actions is List) {
        setIslandHomeActions(<String>[
          for (final item in actions)
            if (item is String && item.isNotEmpty) item,
        ]);
      }
      if (island.containsKey('homeModuleId')) {
        final modId = island['homeModuleId'];
        setIslandHomeModuleId(modId is String ? modId : null);
      }
    }
    final menus = extras['contextMenuActions'];
    if (menus is Map) {
      final parsed = <String, List<KitActionBinding>>{};
      for (final entry in menus.entries) {
        if (entry.key is! String || entry.value is! List) continue;
        final list = <KitActionBinding>[];
        for (final raw in entry.value as List) {
          final b = KitActionBinding.fromJson(raw);
          if (!b.isNone) list.add(b);
        }
        if (list.isNotEmpty) parsed[entry.key as String] = list;
      }
      kitContextMenuActions.value = parsed;
    }
    final hooks = extras['eventHooks'];
    if (hooks is List) {
      final parsed = <KitEventHookRule>[];
      for (final raw in hooks) {
        final r = KitEventHookRule.fromJson(raw);
        if (r != null) parsed.add(r);
      }
      kitEventHooks.value = parsed;
    }
  }

  void _import(String Function() read) {
    try {
      final rawText = read();
      final (:preset, :extras) = kitPresets.importBundle(rawText);
      final curPreset = widget.current;
      final curLook = KitStyle.byId(curPreset.look);
      final rollbackSnap = ShellPackSnapshot(
        preset: curPreset,
        look: curLook.custom && curLook.id == curPreset.look
            ? curLook.look.toJson()
            : null,
        barLayout: widget.settings.layoutJson(),
        declarativeModules: kitModules.exportJson(),
        extras: _bundleExtras(),
      );
      _lastImportRollbackJson = rollbackSnap.encode();

      final validatedBar = BarSettings.defaults
          .withLayout(preset.bar)
          .layoutJson();
      final sound = ShellPreset.fromJson(<String, Object?>{
        ...preset.toJson(),
        'bar': validatedBar,
      }, id: preset.id)!;
      kitPresets.save(sound);
      applyShellPreset(ref, sound, fresh: true);
      if (extras.isNotEmpty) {
        if (extras.containsKey('declarativeModules')) {
          kitModules.loadJson(extras['declarativeModules'], persist: true);
        }
        // Migrate any legacy V1 keys carried in older exported preset files.
        final legacyBars = extras['customBarModules'];
        final legacyTiles = extras['ccCustomTiles'];
        final legacyWidgets = extras['customWidgets'];
        final legacyActions = extras['quickActionsCustom'];
        kitModules.migrateLegacy(
          barModules: legacyBars is List ? legacyBars : const <Object?>[],
          ccTiles: legacyTiles is List ? legacyTiles : const <Object?>[],
          customWidgets: legacyWidgets is List ? legacyWidgets : const <Object?>[],
          quickActions: legacyActions is List ? legacyActions : const <Object?>[],
        );
        _applyShellBundleExtras(extras);
        syncKitDeclarativeModules();
        unawaited(
          ref.read(barSettingsProvider.notifier).save(
            (current) => current.applyBundle(extras),
          ),
        );
      }
      _done(context.tr('Imported “{}”.', sound.label));
    } on ShellPresetException catch (error) {
      _done(_fault(error.fault), failed: true);
    } on FileSystemException {
      _done(_fault(ShellPresetFault.notPreset), failed: true);
    }
  }

  void _undoImport() {
    final raw = _lastImportRollbackJson;
    if (raw == null) return;
    final snap = ShellPackSnapshot.decode(raw);
    if (snap == null) {
      _lastImportRollbackJson = null;
      _done(context.tr('Nothing to restore.'), failed: true);
      return;
    }
    _lastImportRollbackJson = null;
    applyShellPreset(ref, snap.preset, fresh: true);
    kitModules.loadJson(snap.declarativeModules, persist: true);
    if (snap.extras.isNotEmpty) {
      _applyShellBundleExtras(snap.extras);
    }
    syncKitDeclarativeModules();
    unawaited(
      ref.read(barSettingsProvider.notifier).save(
        (current) => current.applyBundle(snap.extras).withLayout(snap.barLayout),
      ),
    );
    _done(context.tr('Restored “{}”.', snap.preset.label));
  }

  Future<void> _importClipboard() async {
    final pasted = await runDetached('wl-paste', const <String>[
      '-n',
      '-t',
      'text',
    ]);
    if (!mounted) return;
    if (pasted.exitCode != 0 || pasted.stdout.trim().isEmpty) {
      _done(context.tr('The clipboard holds no text.'), failed: true);
      return;
    }
    _import(() => pasted.stdout);
  }

  Future<void> _exportClipboard() async {
    final preset = widget.current;
    final copied = await runDetached(
      'wl-copy',
      const <String>[],
      input: kitPresets.exportBundle(preset, extras: _bundleExtras()),
    );
    if (!mounted) return;
    copied.exitCode == 0
        ? _done(context.tr('Copied “{}” to the clipboard.', preset.label))
        : _done(context.tr('Could not reach the clipboard.'), failed: true);
  }

  void _exportFile() {
    final file = kitPresets.exportFile(
      widget.current,
      extras: _bundleExtras(),
    );
    file == null
        ? _done(context.tr('Could not write the file.'), failed: true)
        : _done(context.tr('Written to {}', file.path));
  }

  void _delete() {
    final gone = widget.current;
    kitPresets.remove(gone.id);
    setState(() {});
    _done(context.tr('Deleted “{}”.', gone.label));
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final current = widget.current;
    final mine = current.group == ShellPresetGroup.user;
    final caption = KitSettingsType.caption(context);

    Widget row(List<Widget> children) => Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );

    final Widget? detail = switch (_tool) {
      _Tool.none => null,
      _Tool.naming => Row(
        children: <Widget>[
          Expanded(
            child: KitSettingsTextField(
              controller: _name,
              hint: context.tr('Name of the new preset'),
              onSubmitted: _saveAs,
            ),
          ),
          const SizedBox(width: 8),
          KitSettingsButton(
            label: context.tr('Save preset'),
            primary: true,
            onTap: _saveAs,
          ),
        ],
      ),
      _Tool.importing => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          row(<Widget>[
            KitSettingsButton(
              label: context.tr('From the clipboard'),
              icon: Icons.content_paste_rounded,
              onTap: _importClipboard,
            ),
            for (final file in _files)
              KitSettingsButton(
                label: file.uri.pathSegments.last,
                icon: Icons.description_outlined,
                onTap: () => _import(() {
                  if (file.lengthSync() > ShellPresetFile.longest) {
                    throw const ShellPresetException(
                      ShellPresetFault.notPreset,
                    );
                  }
                  return file.readAsStringSync();
                }),
              ),
          ]),
          const SizedBox(height: 6),
          Text(
            context.tr(
              'Preset files are read from {}',
              kitStore.presetsDirectory?.path ?? '—',
            ),
            style: KitSettingsType.note(context),
          ),
        ],
      ),
      _Tool.exporting => row(<Widget>[
        Text(context.tr('“{}”:', current.label), style: caption),
        KitSettingsButton(
          label: context.tr('Copy to the clipboard'),
          icon: Icons.content_copy_rounded,
          onTap: _exportClipboard,
        ),
        KitSettingsButton(
          label: context.tr('Write a file'),
          icon: Icons.save_alt_rounded,
          onTap: _exportFile,
        ),
      ]),
      _Tool.deleting => row(<Widget>[
        Text(context.tr('Delete “{}”?', current.label), style: caption),
        KitSettingsButton(
          label: context.tr('Delete preset'),
          danger: true,
          onTap: _delete,
        ),
      ]),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          row(<Widget>[
            KitSettingsButton(
              label: context.tr('Save as…'),
              icon: Icons.add_rounded,
              onTap: () => _open(_Tool.naming),
            ),
            if (widget.modified)
              KitSettingsButton(
                label: context.tr('Reset preset'),
                icon: Icons.restart_alt_rounded,
                onTap: () {
                  applyShellPreset(ref, current, fresh: true);
                  _done(context.tr('Reset “{}”.', current.label));
                },
              ),
            if (mine)
              KitSettingsButton(
                label: context.tr('Update “{}”', current.label),
                onTap: widget.modified ? _update : null,
              ),
            KitSettingsButton(
              label: context.tr('Import…'),
              icon: Icons.file_download_outlined,
              onTap: () => _open(_Tool.importing),
            ),
            KitSettingsButton(
              label: context.tr('Export…'),
              icon: Icons.file_upload_outlined,
              onTap: () => _open(_Tool.exporting),
            ),
            if (_lastImportRollbackJson != null)
              KitSettingsButton(
                label: context.tr('Undo Import'),
                icon: Icons.undo_rounded,
                onTap: _undoImport,
              ),
            if (mine)
              KitSettingsButton(
                label: context.tr('Delete…'),
                danger: true,
                onTap: () => _open(_Tool.deleting),
              ),
          ]),
          if (detail != null) ...<Widget>[const SizedBox(height: 10), detail],
          if (_message != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              _message!,
              style: caption.copyWith(
                color: _failed
                    ? const Color(0xffff453a)
                    : theme.colors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
