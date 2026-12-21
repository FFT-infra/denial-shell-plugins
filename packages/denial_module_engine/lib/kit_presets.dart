import 'dart:io';

import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:flutter/foundation.dart';

import 'shell_preset.dart';

/// The presets the user saved, kept under `userPresets` in
/// `denial_shell_kit.json`, and their way in and out of the shell as JSON:
/// a file under `presets` in the configuration directory, or text on the
/// clipboard.
final KitPresetsNotifier kitPresets = KitPresetsNotifier._();

class KitPresetsNotifier extends ValueNotifier<List<ShellPreset>> {
  KitPresetsNotifier._()
    : super(ShellPreset.stored(kitStore.read()['userPresets'])) {
    ShellPreset.user = value;
    // A preset the user saved over a deleted look falls back to the base look
    // so it never silently degrades on next apply.
    kitLooks.addRemovedListener((removedId, fallbackId) {
      for (final preset in value) {
        if (preset.look == removedId) {
          save(preset.renamed(look: fallbackId), keepMemory: true);
        }
      }
    });
  }

  /// An id no preset has yet.
  String freshId() => _fresh('preset', <String>{
    for (final preset in ShellPreset.everything) preset.id,
  });

  void _write(List<ShellPreset> next) {
    value = List<ShellPreset>.unmodifiable(next);
    ShellPreset.user = value;
    kitStore.put('userPresets', <Object?>[
      for (final preset in next) preset.toJson(),
    ]);
  }

  /// Adds [preset], or puts it in place of the one with its id. Unless
  /// [keepMemory] is true, what the shell remembered of the replaced preset is
  /// dropped. A preset that ships cannot be replaced.
  void save(ShellPreset preset, {bool keepMemory = false}) {
    if (ShellPreset.all.any((one) => one.id == preset.id)) return;
    final replaced = value.any((one) => one.id == preset.id);
    _write(<ShellPreset>[
      for (final one in value)
        if (one.id == preset.id) preset else one,
      if (!replaced) preset,
    ]);
    if (replaced && !keepMemory) _forget(preset.id);
  }

  /// Drops the preset called [id] and what the shell remembered of it.
  void remove(String id) {
    if (!value.any((one) => one.id == id)) return;
    _write(<ShellPreset>[
      for (final one in value)
        if (one.id != id) one,
    ]);
    _forget(id);
  }

  void _forget(String id) {
    final memory = kitStore.read()['presets'];
    if (memory is! Map || !memory.containsKey(id)) return;
    kitStore.put('presets', <String, Object?>{
      for (final entry in memory.entries)
        if (entry.key is String && entry.key != id)
          entry.key as String: entry.value,
    });
  }

  /// [preset] as a document, with its look inside when the user made it and
  /// optional portable [extras] payloads.
  String export(
    ShellPreset preset, {
    Map<String, Object?> extras = const <String, Object?>{},
  }) {
    final look = KitStyle.byId(preset.look);
    return ShellPresetFile(
      preset,
      look: look.custom && look.id == preset.look ? look.look.toJson() : null,
      extras: extras,
    ).encode();
  }

  /// Exports [preset] together with portable shell extension [extras]
  /// (`declarativeModules`, `declarativeModuleState`, `partOptions`,
  /// `widgetOptions`, `workspaceNames`, `controls`, `widgets`, `tileSizes`,
  /// `dockCustomShortcuts`, etc.).
  String exportBundle(
    ShellPreset preset, {
    Map<String, Object?> extras = const <String, Object?>{},
  }) => export(preset, extras: extras);

  /// Reads a preset (and any bundled extension `extras`) from [text], keeping
  /// the preset under a fresh id.
  ({ShellPreset preset, Map<String, Object?> extras}) importBundle(
    String text,
  ) {
    final file = ShellPresetFile.decode(text);
    var look = file.preset.look;
    final carried = file.look;
    if (carried != null && KitLook.builtin(look) == null) {
      final base = carried['base'];
      final under =
          KitLook.builtin(base is String ? base : null) ?? KitLook.denial;
      final label = carried['label'];
      var read = KitLook.fromJson(<String, Object?>{
        ...carried,
        'base': under.id,
        'label': label is String && label.isNotEmpty
            ? label
            : file.preset.label,
      }, base: under);
      final same = kitLooks.value
          .where((one) => one.id == read.id && one.look == read)
          .firstOrNull;
      if (same == null) {
        read = read.change(<String, Object?>{'id': kitLooks.freshId()});
        look = kitLooks.save(read)?.id ?? KitLook.denial.id;
      } else {
        look = same.id;
      }
    } else if (KitStyle.byId(look).id != look) {
      look = KitLook.denial.id;
    }
    final preset = file.preset.renamed(id: freshId(), look: look);
    save(preset);
    return (preset: preset, extras: file.extras);
  }

  /// Reads a preset from [text] and keeps it under a new id. A look that
  /// came with it is kept too, unless the user already has that very look;
  /// a preset naming a look this shell lacks takes Denial's. Throws a
  /// [ShellPresetException] when [text] is no preset.
  ShellPreset import(String text) => importBundle(text).preset;

  /// Writes [preset] into the presets directory and returns the file, or
  /// null when there is nowhere to write or the write failed. A file of the
  /// same name is replaced.
  File? exportFile(
    ShellPreset preset, {
    Map<String, Object?> extras = const <String, Object?>{},
  }) {
    final directory = kitStore.presetsDirectory;
    if (directory == null) return null;
    try {
      directory.createSync(recursive: true);
      final file = File(
        '${directory.path}/${ShellPresetFile.fileName(preset.label)}',
      );
      final temp = File('${file.path}.$pid.tmp')
        ..writeAsStringSync('${export(preset, extras: extras)}\n');
      temp.renameSync(file.path);
      return file;
    } on FileSystemException {
      return null;
    }
  }

  /// The preset files in the presets directory, by name.
  List<File> files() {
    final directory = kitStore.presetsDirectory;
    if (directory == null || !directory.existsSync()) return const <File>[];
    try {
      return <File>[
        for (final entry in directory.listSync())
          if (entry is File && entry.path.endsWith('.json')) entry,
      ]..sort((a, b) => a.path.compareTo(b.path));
    } on FileSystemException {
      return const <File>[];
    }
  }

  /// Reads the preset in [file]; see [import]. A file that cannot be read
  /// counts as one that is no preset.
  ShellPreset importFile(File file) {
    final String text;
    try {
      if (file.lengthSync() > ShellPresetFile.longest) {
        throw const ShellPresetException(ShellPresetFault.notPreset);
      }
      text = file.readAsStringSync();
    } on FileSystemException {
      throw const ShellPresetException(ShellPresetFault.notPreset);
    } on FormatException {
      throw const ShellPresetException(ShellPresetFault.notJson);
    }
    return import(text);
  }
}

String _fresh(String prefix, Set<String> taken) {
  final stamp = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  var id = '$prefix-$stamp';
  for (var n = 2; taken.contains(id); n++) {
    id = '$prefix-$stamp-$n';
  }
  return id;
}

/// The preset last applied, by id. It only names where the arrangement
/// started from; the look and the bar's own settings are what is drawn.
final KitPresetNotifier kitPreset = KitPresetNotifier._();

class KitPresetNotifier extends KitStoredValue<String> {
  KitPresetNotifier._()
    : _desiredId = KitStore.textOf(kitStore.read(), 'preset'),
      super(
        storeKey: 'preset',
        initial: _read(),
        normalize: (next) => ShellPreset.byId(next).id,
        encode: (v) => v,
        rebuildShell: false,
      ) {
    ShellPreset.addBuiltinChangedListener((id) {
      if (id == _desiredId) _syncDesired();
    });
  }

  /// Preserves the raw persisted preset ID across cold boot so late-registered
  /// `@Provides(ShellNativeExtension)` presets automatically resolve without
  /// clobbering disk state when `kitPreset` initializes before plugin DI runs.
  String? _desiredId;

  /// Raw persisted or explicitly chosen preset ID.
  String get desiredId =>
      (_desiredId != null && _desiredId!.isNotEmpty) ? _desiredId! : value;

  static String _read() {
    kitPresets.value;
    return ShellPreset.byId(KitStore.textOf(kitStore.read(), 'preset')).id;
  }

  @override
  set value(String next) {
    _desiredId = ShellPreset.byId(next).id;
    super.value = next;
  }

  void _syncDesired() {
    final target = _desiredId;
    if (target == null || target.isEmpty) return;
    final resolved = ShellPreset.byId(target).id;
    if (resolved != value) {
      previewValue(resolved);
    }
  }

  /// Re-reads the persisted preset ID from `kitStore` and resolves it against
  /// currently registered presets.
  void rehydrateFromStore() {
    final stored = KitStore.textOf(kitStore.read(), 'preset');
    if (stored == null || stored.isEmpty) return;
    _desiredId = stored;
    _syncDesired();
  }
}
