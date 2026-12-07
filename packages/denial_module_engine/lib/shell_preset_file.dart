/// Portable preset JSON file codec and rollback snapshot helpers for
/// [ShellPreset].
library;

import 'dart:convert';

import 'shell_preset.dart';

/// Why a preset file could not be read.
enum ShellPresetFault {
  /// The text is not JSON.
  notJson,

  /// It is JSON, but not a preset of this shell.
  notPreset,

  /// It was written by a newer build than this one.
  newer,
}

class ShellPresetException implements Exception {
  const ShellPresetException(this.fault);

  final ShellPresetFault fault;

  @override
  String toString() => 'ShellPresetException(${fault.name})';
}

/// Known top-level keys for portable shell extension payloads bundled with a
/// preset export. Arbitrary additional keys are also preserved cleanly.
const List<String> kitPresetExtensionKeys = <String>[
  'declarativeModules',
  'declarativeModuleState',
  'partOptions',
  'widgetOptions',
  'workspaceNames',
  'controls',
  'widgets',
  'tileSizes',
  'dockCustomShortcuts',
];

/// A preset as one JSON document, to keep as a file or pass through the
/// clipboard:
///
///     {"format": "denial-shell-preset", "version": 1,
///      "preset": {"id", "label", "look", "barMode", "bar", "dock"},
///      "look": { a whole look, when the preset's look is the user's own },
///      "extras": { optional shell extension payloads }}
///
/// The look is opaque here; the kit reads it with `KitLook.fromJson`.
class ShellPresetFile {
  const ShellPresetFile(
    this.preset, {
    this.look,
    this.extras = const <String, Object?>{},
  });

  static const String format = 'denial-shell-preset';
  static const int version = 1;

  /// The most text a preset is read from, so that a clipboard holding
  /// something else entirely is turned away before it is parsed.
  static const int longest = 400000;

  final ShellPreset preset;

  /// The preset's look in full, when it does not ship with the shell.
  final Map<String, Object?>? look;

  /// Optional portable extension payloads (`declarativeModules`,
  /// `declarativeModuleState`, `partOptions`, `widgetOptions`,
  /// `workspaceNames`, `controls`, `widgets`, `tileSizes`,
  /// `dockCustomShortcuts`, etc.).
  final Map<String, Object?> extras;

  static Map<String, Object?> sanitizeExtras(Object? raw) {
    if (raw is! Map) return const <String, Object?>{};
    final out = <String, Object?>{};
    for (final entry in raw.entries) {
      if (entry.key is! String) continue;
      final key = (entry.key as String).trim();
      if (key.isEmpty) continue;
      final value = _sanitizeJsonValue(entry.value, depth: 0);
      if (value != null || entry.value == null) {
        out[key] = value;
      }
    }
    return Map<String, Object?>.unmodifiable(out);
  }

  static Object? _sanitizeJsonValue(Object? value, {required int depth}) {
    if (depth > 8) return null;
    if (value == null || value is bool || value is String) return value;
    if (value is int) return value;
    if (value is num) return value.isFinite ? value.toDouble() : null;
    if (value is List) {
      return List<Object?>.unmodifiable(<Object?>[
        for (final item in value) _sanitizeJsonValue(item, depth: depth + 1),
      ]);
    }
    if (value is Map) {
      return Map<String, Object?>.unmodifiable(<String, Object?>{
        for (final entry in value.entries)
          if (entry.key is String)
            entry.key as String: _sanitizeJsonValue(
              entry.value,
              depth: depth + 1,
            ),
      });
    }
    return value.toString();
  }

  String encode() {
    final cleanExtras = sanitizeExtras(extras);
    return const JsonEncoder.withIndent('  ').convert(
      <String, Object?>{
        'format': format,
        'version': version,
        'preset': preset.toJson(),
        if (look != null) 'look': look,
        if (cleanExtras.isNotEmpty) 'extras': cleanExtras,
      },
    );
  }

  /// Reads [text]. What is wrong with a preset inside a sound document is
  /// put right (see [ShellPreset.fromJson]); a document that is no preset
  /// throws a [ShellPresetException] that says why.
  static ShellPresetFile decode(String text) {
    if (text.length > longest) {
      throw const ShellPresetException(ShellPresetFault.notPreset);
    }
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const ShellPresetException(ShellPresetFault.notJson);
    }
    if (json is! Map || json['format'] != format) {
      throw const ShellPresetException(ShellPresetFault.notPreset);
    }
    final found = json['version'];
    if (found is! int || found < 1) {
      throw const ShellPresetException(ShellPresetFault.notPreset);
    }
    if (found > version) {
      throw const ShellPresetException(ShellPresetFault.newer);
    }
    final preset = ShellPreset.fromJson(json['preset']);
    if (preset == null) {
      throw const ShellPresetException(ShellPresetFault.notPreset);
    }
    final look = json['look'];
    final rootExtras = <String, Object?>{
      for (final key in kitPresetExtensionKeys)
        if (json.containsKey(key)) key: json[key],
    };
    final rawExtras = json['extras'];
    final mergedExtras = <String, Object?>{
      ...rootExtras,
      if (rawExtras is Map) ...sanitizeExtras(rawExtras),
    };
    return ShellPresetFile(
      preset,
      look: look is Map
          ? <String, Object?>{
              for (final entry in look.entries)
                if (entry.key is String) entry.key as String: entry.value,
            }
          : null,
      extras: sanitizeExtras(mergedExtras),
    );
  }

  /// A file name for [label]: its letters and digits, lower case, with
  /// everything else a dash; `preset` when nothing is left.
  static String fileName(String label) {
    final slug = label
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\u4e00-\u9fff]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final short = slug.length > 48 ? slug.substring(0, 48) : slug;
    return '${short.isEmpty ? 'preset' : short}.json';
  }
}

/// Portable rollback snapshot captured immediately before applying an imported
/// [ShellPresetFile] bundle so the user can try any community pack risk-free
/// and revert in one click.
class ShellPackSnapshot {
  const ShellPackSnapshot({
    required this.preset,
    required this.barLayout,
    required this.declarativeModules,
    required this.extras,
    this.look,
  });

  final ShellPreset preset;
  final Map<String, Object?>? look;
  final Map<String, Object?> barLayout;
  final List<Map<String, Object?>> declarativeModules;
  final Map<String, Object?> extras;

  String encode() => const JsonEncoder.withIndent('  ').convert(<String, Object?>{
    'preset': preset.toJson(),
    if (look != null) 'look': look,
    'barLayout': barLayout,
    'declarativeModules': declarativeModules,
    if (extras.isNotEmpty) 'extras': ShellPresetFile.sanitizeExtras(extras),
  });

  static ShellPackSnapshot? decode(String text) {
    try {
      final raw = jsonDecode(text);
      if (raw is! Map) return null;
      final preset = ShellPreset.fromJson(raw['preset']);
      if (preset == null) return null;
      final rawLook = raw['look'];
      final rawLayout = raw['barLayout'];
      final rawMods = raw['declarativeModules'];
      return ShellPackSnapshot(
        preset: preset,
        look: rawLook is Map
            ? <String, Object?>{
                for (final e in rawLook.entries)
                  if (e.key is String) e.key as String: e.value,
              }
            : null,
        barLayout: rawLayout is Map
            ? <String, Object?>{
                for (final e in rawLayout.entries)
                  if (e.key is String) e.key as String: e.value,
              }
            : const <String, Object?>{},
        declarativeModules: <Map<String, Object?>>[
          if (rawMods is List)
            for (final m in rawMods)
              if (m is Map)
                <String, Object?>{
                  for (final e in m.entries)
                    if (e.key is String) e.key as String: e.value,
                },
        ],
        extras: ShellPresetFile.sanitizeExtras(raw['extras']),
      );
    } on FormatException {
      return null;
    }
  }
}
