import 'dart:async';
import 'dart:io';

import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_shell_kit/detached_run.dart';
import 'package:denial_shell_kit/kit_custom_modules.dart';
import 'package:denial_shell_kit/kit_module_runtime.dart'
    show syncKitDeclarativeModules;
import 'package:denial_shell_kit/kit_module_schema.dart' show kitModules;
import 'package:denial_shell_kit/kit_settings_ui.dart';
import 'package:denial_shell_kit/kit_store.dart';
import 'package:denial_shell_kit/kit_widgets.dart';
import 'package:denial_shell_kit/shell_preset.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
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
    if (kitWidgetRegistry.customDefs.isEmpty) {
      kitWidgetRegistry.loadCustomJson(
        kitStore.read()['customWidgets'],
        notify: false,
      );
    }
    final base = widget.settings.exportBundle(
      customWidgets: kitWidgetRegistry.exportCustomJson(),
    );
    final declarative = kitModules.exportJson();
    if (declarative.isEmpty) return base;
    return <String, Object?>{
      ...base,
      'declarativeModules': declarative,
    };
  }

  void _import(String Function() read) {
    try {
      final (:preset, :extras) = kitPresets.importBundle(read());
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
        if (extras.containsKey('customWidgets')) {
          final customWidgets = BarSettings.bundleCustomWidgets(extras);
          kitWidgetRegistry.loadCustomJson(customWidgets);
          kitStore.put('customWidgets', kitWidgetRegistry.exportCustomJson());
        }
        unawaited(
          ref.read(barSettingsProvider.notifier).save((current) {
            final applied = current.applyBundle(extras);
            kitCustomBarModules.loadJson(applied.customBarModules);
            kitModules.migrateLegacy(
              barModules: applied.customBarModules,
              ccTiles: applied.ccCustomTiles,
              customWidgets: BarSettings.bundleCustomWidgets(extras),
            );
            syncKitDeclarativeModules();
            return applied;
          }),
        );
      }
      _done(context.tr('Imported “{}”.', sound.label));
    } on ShellPresetException catch (error) {
      _done(_fault(error.fault), failed: true);
    } on FileSystemException {
      _done(_fault(ShellPresetFault.notPreset), failed: true);
    }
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
