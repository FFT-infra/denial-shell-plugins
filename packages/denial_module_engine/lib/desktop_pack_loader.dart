/// Pure-Dart unified directory-based Desktop Pack loader, single-slot
/// mix-and-match override resolver, built-in preset cloner, and atomic external
/// app-theme (`GTK3`/`GTK4`/`Qt6`) backup/restore coordinator.
///
/// A desktop pack directory under `<root>/shells/<id>/` (or `<root>/slots/<id>/`)
/// can be 100% declarative JSON (zero Dart, zero JS required) while optionally
/// shipping `index.js` / `script.js` as a QuickJS escape hatch:
///   pack.json (or package.json)
///   look.json
///   window_frame.json
///   manifest.json
///   assets/   fonts/   sounds/   app-themes/
library;

import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_look.dart';
import 'package:denial_design/kit_store.dart' show kitStore;

import 'shell_surface_manifest.dart';
import 'src/builtin_shell_packs.g.dart';

export 'desktop_pack_composer.dart';

final RegExp _validPackIdRe = RegExp(r'^[a-z0-9_-]{1,64}$');

/// Per-slot error recorded while loading a desktop pack so one malformed file
/// never bricks the rest of the desktop.
class DesktopPackDiagnostic {
  const DesktopPackDiagnostic({
    required this.packId,
    required this.slot,
    required this.message,
  });

  final String packId;
  final String slot;
  final String message;

  @override
  String toString() => '[$packId/$slot] $message';
}

/// Optional external app-theme files bundled inside a pack's `app-themes/` dir.
class DesktopPackAppThemes {
  const DesktopPackAppThemes({
    this.gtk3CssPath,
    this.gtk4CssPath,
    this.qt6ConfPath,
    this.iconsDirPath,
    this.cursorsDirPath,
  });

  final String? gtk3CssPath;
  final String? gtk4CssPath;
  final String? qt6ConfPath;
  final String? iconsDirPath;
  final String? cursorsDirPath;

  bool get hasAny =>
      gtk3CssPath != null ||
      gtk4CssPath != null ||
      qt6ConfPath != null ||
      iconsDirPath != null ||
      cursorsDirPath != null;
}

/// Fully parsed directory-based desktop pack (full shell pack or single-slot
/// module pack). Both built-in official styles (`repo/shells/<id>/`) and user
/// directory styles (`~/.config/denial/plugins/shells/<id>/`) produce this
/// exact same record through the same JSON parsing pipeline.
class DesktopPackBundle {
  const DesktopPackBundle({
    required this.id,
    required this.name,
    required this.zhName,
    required this.directoryPath,
    required this.isSlotPack,
    this.isBuiltin = false,
    this.overridesBuiltin = false,
    this.description = '',
    this.author = '',
    this.version = '1.0.0',
    this.declaredSlots = const <String>[],
    this.composerMetadata,
    this.look,
    this.windowFrame,
    this.manifest,
    this.scriptEntryPath,
    this.fontsDirPath,
    this.soundsDirPath,
    this.assetsDirPath,
    this.appThemes = const DesktopPackAppThemes(),
    this.diagnostics = const <DesktopPackDiagnostic>[],
  });

  final String id;
  final String name;
  final String zhName;
  final String directoryPath;
  final bool isSlotPack;

  /// True for read-only official styles embedded from `repo/shells/<id>/`.
  final bool isBuiltin;

  /// True when a user directory pack shares its ID with an official style and
  /// cleanly overlays it (deleting the user folder restores the official style).
  final bool overridesBuiltin;

  final String description;
  final String author;
  final String version;
  final List<String> declaredSlots;
  final Map<String, Object?>? composerMetadata;
  final KitLook? look;
  final KitWindowFrameSpec? windowFrame;
  final ShellManifest? manifest;
  final String? scriptEntryPath;
  final String? fontsDirPath;
  final String? soundsDirPath;
  final String? assetsDirPath;
  final DesktopPackAppThemes appThemes;
  final List<DesktopPackDiagnostic> diagnostics;

  bool get hasErrors => diagnostics.isNotEmpty;
  bool get hasScript => scriptEntryPath != null;

  DesktopPackBundle copyWith({
    bool? isBuiltin,
    bool? overridesBuiltin,
  }) => DesktopPackBundle(
    id: id,
    name: name,
    zhName: zhName,
    directoryPath: directoryPath,
    isSlotPack: isSlotPack,
    isBuiltin: isBuiltin ?? this.isBuiltin,
    overridesBuiltin: overridesBuiltin ?? this.overridesBuiltin,
    description: description,
    author: author,
    version: version,
    declaredSlots: declaredSlots,
    composerMetadata: composerMetadata,
    look: look,
    windowFrame: windowFrame,
    manifest: manifest,
    scriptEntryPath: scriptEntryPath,
    fontsDirPath: fontsDirPath,
    soundsDirPath: soundsDirPath,
    assetsDirPath: assetsDirPath,
    appThemes: appThemes,
    diagnostics: diagnostics,
  );
}

/// Result of scanning `<root>/shells/` and `<root>/slots/`.
class DesktopPackScanResult {
  const DesktopPackScanResult({
    required this.packs,
    required this.diagnostics,
  });

  final List<DesktopPackBundle> packs;
  final List<DesktopPackDiagnostic> diagnostics;

  DesktopPackBundle? byId(String id) {
    for (final p in packs) {
      if (p.id == id) return p;
    }
    return null;
  }
}

/// Resolves a pack-relative asset path inside [packDirPath] cleanly without
/// path traversal outside [packDirPath].
String? resolvePackAssetPath(String packDirPath, String relativePath) {
  final trimmed = relativePath.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.startsWith('/')) return trimmed;
  final normalizedPack = Directory(packDirPath).absolute.uri.normalizePath();
  final candidate = normalizedPack.resolve(trimmed).normalizePath();
  if (!candidate.toFilePath().startsWith(normalizedPack.toFilePath())) {
    return null;
  }
  return candidate.toFilePath();
}

Object? _decodeJsonString(
  String? content,
  String packId,
  String slot,
  String fileName,
  List<DesktopPackDiagnostic> diags,
) {
  if (content == null) return null;
  try {
    return jsonDecode(content);
  } on Object catch (err) {
    diags.add(
      DesktopPackDiagnostic(
        packId: packId,
        slot: slot,
        message: 'Malformed JSON in $fileName: $err',
      ),
    );
    return null;
  }
}

/// Parses a desktop style bundle from raw JSON strings (`pack.json`,
/// `look.json`, `window_frame.json`, `manifest.json`) using the exact same
/// validation and fault-isolation pipeline for both embedded official folders
/// (`repo/shells/<id>/`) and on-disk user folders.
DesktopPackBundle? parseDesktopPackFromJsonStrings({
  required String fallbackId,
  String directoryPath = '',
  bool isSlotPack = false,
  bool isBuiltin = false,
  String? packJson,
  String? lookJson,
  String? windowFrameJson,
  String? manifestJson,
  String? scriptEntryPath,
  String? fontsDirPath,
  String? soundsDirPath,
  String? assetsDirPath,
  DesktopPackAppThemes appThemes = const DesktopPackAppThemes(),
}) {
  final diags = <DesktopPackDiagnostic>[];
  Map<String, Object?> meta = const <String, Object?>{};
  if (packJson != null) {
    final decoded = _decodeJsonString(
      packJson,
      fallbackId,
      'metadata',
      'pack.json',
      diags,
    );
    if (decoded is Map) {
      meta = <String, Object?>{
        for (final e in decoded.entries)
          if (e.key is String) e.key as String: e.value,
      };
    } else if (decoded != null) {
      diags.add(
        DesktopPackDiagnostic(
          packId: fallbackId,
          slot: 'metadata',
          message: 'Metadata root must be a JSON object',
        ),
      );
    }
  }

  final rawId = (meta['id'] is String ? meta['id'] as String : fallbackId)
      .trim()
      .toLowerCase();
  if (!_validPackIdRe.hasMatch(rawId)) {
    return DesktopPackBundle(
      id: fallbackId,
      name: fallbackId,
      zhName: fallbackId,
      directoryPath: directoryPath,
      isSlotPack: isSlotPack,
      isBuiltin: isBuiltin,
      diagnostics: <DesktopPackDiagnostic>[
        DesktopPackDiagnostic(
          packId: fallbackId,
          slot: 'metadata',
          message: 'Invalid pack id "$rawId" (expected [a-z0-9_-])',
        ),
      ],
    );
  }

  final name =
      (meta['name'] is String && (meta['name'] as String).trim().isNotEmpty)
      ? (meta['name'] as String).trim()
      : rawId;
  final zhName =
      (meta['zhName'] is String && (meta['zhName'] as String).trim().isNotEmpty)
      ? (meta['zhName'] as String).trim()
      : name;
  final declaredSlots = <String>[
    if (meta['slots'] is List)
      for (final s in meta['slots'] as List)
        if (s is String && s.trim().isNotEmpty) s.trim(),
  ];
  final composerMeta = meta['composer'] is Map
      ? <String, Object?>{
          for (final e in (meta['composer'] as Map).entries)
            if (e.key is String) e.key as String: e.value,
        }
      : null;

  // 1. Optional window_frame.json
  KitWindowFrameSpec? windowFrame;
  if (windowFrameJson != null) {
    final decoded = _decodeJsonString(
      windowFrameJson,
      rawId,
      'windowFrame',
      'window_frame.json',
      diags,
    );
    if (decoded is Map) {
      final patched = <String, Object?>{
        for (final e in decoded.entries)
          if (e.key is String) e.key as String: e.value,
      };
      if (directoryPath.isNotEmpty &&
          patched['nineSliceImage'] is String &&
          (patched['nineSliceImage'] as String).isNotEmpty) {
        final resolved = resolvePackAssetPath(
          directoryPath,
          patched['nineSliceImage'] as String,
        );
        if (resolved != null) patched['nineSliceImage'] = resolved;
      }
      windowFrame = KitWindowFrameSpec.fromJson(patched);
    } else if (decoded != null) {
      diags.add(
        DesktopPackDiagnostic(
          packId: rawId,
          slot: 'windowFrame',
          message: 'window_frame.json must be a JSON object',
        ),
      );
    }
  }

  // 2. Optional look.json
  KitLook? look;
  if (lookJson != null) {
    final decoded = _decodeJsonString(
      lookJson,
      rawId,
      'look',
      'look.json',
      diags,
    );
    if (decoded is Map) {
      final baseName = decoded['base'] is String ? decoded['base'] as String : null;
      final baseLook = KitLook.builtin(baseName) ?? KitLook.denial;
      final merged = <String, Object?>{
        for (final e in decoded.entries)
          if (e.key is String) e.key as String: e.value,
        'id': (decoded['id'] is String && (decoded['id'] as String).isNotEmpty)
            ? decoded['id']
            : rawId,
        if (windowFrame != null && !decoded.containsKey('windowFrame'))
          'windowFrame': windowFrame.toJson(),
      };
      look = KitLook.fromJson(merged, base: baseLook);
    } else if (decoded != null) {
      diags.add(
        DesktopPackDiagnostic(
          packId: rawId,
          slot: 'look',
          message: 'look.json must be a JSON object',
        ),
      );
    }
  }

  // 3. Optional manifest.json
  ShellManifest? manifest;
  if (manifestJson != null) {
    final decoded = _decodeJsonString(
      manifestJson,
      rawId,
      'manifest',
      'manifest.json',
      diags,
    );
    if (decoded is Map) {
      final patched = <String, Object?>{
        for (final e in decoded.entries)
          if (e.key is String) e.key as String: e.value,
        'id': (decoded['id'] is String && (decoded['id'] as String).isNotEmpty)
            ? decoded['id']
            : rawId,
        if (look != null && !decoded.containsKey('look')) 'look': look.id,
        if (windowFrame != null && !decoded.containsKey('windowFrame'))
          'windowFrame': windowFrame.toJson(),
      };
      manifest = ShellManifest.fromJson(patched);
      if (manifest == null) {
        diags.add(
          DesktopPackDiagnostic(
            packId: rawId,
            slot: 'manifest',
            message: 'manifest.json failed ShellManifest v1 validation',
          ),
        );
      }
    } else if (decoded != null) {
      diags.add(
        DesktopPackDiagnostic(
          packId: rawId,
          slot: 'manifest',
          message: 'manifest.json must be a JSON object',
        ),
      );
    }
  }

  final hasAnything =
      packJson != null ||
      look != null ||
      windowFrame != null ||
      manifest != null ||
      scriptEntryPath != null ||
      appThemes.hasAny;
  if (!hasAnything) return null;

  return DesktopPackBundle(
    id: rawId,
    name: name,
    zhName: zhName,
    directoryPath: directoryPath,
    isSlotPack: isSlotPack || meta['kind'] == 'slot',
    isBuiltin: isBuiltin || meta['builtin'] == true,
    description:
        meta['description'] is String ? meta['description'] as String : '',
    author: meta['author'] is String ? meta['author'] as String : '',
    version: meta['version'] is String ? meta['version'] as String : '1.0.0',
    declaredSlots: List<String>.unmodifiable(declaredSlots),
    composerMetadata: composerMeta,
    look: look,
    windowFrame: windowFrame ?? manifest?.windowFrame ?? look?.windowFrame,
    manifest: manifest,
    scriptEntryPath: scriptEntryPath,
    fontsDirPath: fontsDirPath,
    soundsDirPath: soundsDirPath,
    assetsDirPath: assetsDirPath,
    appThemes: appThemes,
    diagnostics: List<DesktopPackDiagnostic>.unmodifiable(diags),
  );
}

/// Parses a single desktop pack directory cleanly with per-slot fault isolation.
DesktopPackBundle? loadDesktopPackDirectory(
  Directory dir, {
  bool isSlotPack = false,
}) {
  if (!dir.existsSync()) return null;
  final dirName = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
  if (dirName.startsWith('.')) return null;

  String? readOptional(String rel) {
    final f = File('${dir.path}/$rel');
    return f.existsSync() ? f.readAsStringSync() : null;
  }

  final packJson = readOptional('pack.json') ?? readOptional('package.json');
  final wfJson = readOptional('window_frame.json');
  final lookJson = readOptional('look.json');
  final manifestJson = readOptional('manifest.json');

  String? mainEntry;
  if (packJson != null) {
    try {
      final decoded = jsonDecode(packJson);
      if (decoded is Map && decoded['main'] is String) {
        mainEntry = decoded['main'] as String;
      }
    } on Object {
      // Malformed metadata is reported cleanly by parseDesktopPackFromJsonStrings.
    }
  }

  String? scriptEntry;
  for (final cand in <String>[
    if (mainEntry != null) mainEntry,
    'script.js',
    'index.js',
  ]) {
    final f = File('${dir.path}/$cand');
    if (f.existsSync()) {
      scriptEntry = f.path;
      break;
    }
  }

  String? dirIfExists(String name) {
    final d = Directory('${dir.path}/$name');
    return d.existsSync() ? d.path : null;
  }

  String? fileIfExists(String rel) {
    final f = File('${dir.path}/$rel');
    return f.existsSync() ? f.path : null;
  }

  final appThemes = DesktopPackAppThemes(
    gtk3CssPath: fileIfExists('app-themes/gtk3.css'),
    gtk4CssPath: fileIfExists('app-themes/gtk4.css'),
    qt6ConfPath: fileIfExists('app-themes/qt6ct.conf'),
    iconsDirPath: dirIfExists('app-themes/icons'),
    cursorsDirPath: dirIfExists('app-themes/cursors'),
  );

  return parseDesktopPackFromJsonStrings(
    fallbackId: dirName,
    directoryPath: dir.path,
    isSlotPack: isSlotPack,
    packJson: packJson,
    lookJson: lookJson,
    windowFrameJson: wfJson,
    manifestJson: manifestJson,
    scriptEntryPath: scriptEntry,
    fontsDirPath: dirIfExists('fonts'),
    soundsDirPath: dirIfExists('sounds'),
    assetsDirPath: dirIfExists('assets'),
    appThemes: appThemes,
  );
}

/// Scans `<rootDir>/shells/` (full desktop packs) and `<rootDir>/slots/`
/// (single-slot module packs).
DesktopPackScanResult discoverDesktopPacks(Directory rootDir) {
  final packs = <DesktopPackBundle>[];
  final diags = <DesktopPackDiagnostic>[];
  final seen = <String>{};

  void scanSub(String subName, bool isSlot) {
    final sub = Directory('${rootDir.path}/$subName');
    if (!sub.existsSync()) return;
    final dirs = sub.listSync(followLinks: false).whereType<Directory>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final dir in dirs) {
      final bundle = loadDesktopPackDirectory(dir, isSlotPack: isSlot);
      if (bundle == null) continue;
      diags.addAll(bundle.diagnostics);
      if (seen.add(bundle.id)) {
        packs.add(bundle);
      } else {
        diags.add(
          DesktopPackDiagnostic(
            packId: bundle.id,
            slot: 'metadata',
            message: 'Duplicate desktop pack id "${bundle.id}" ignored',
          ),
        );
      }
    }
  }

  scanSub('shells', false);
  scanSub('slots', true);
  return DesktopPackScanResult(
    packs: List<DesktopPackBundle>.unmodifiable(packs),
    diagnostics: List<DesktopPackDiagnostic>.unmodifiable(diags),
  );
}

/// Pure-Dart single-slot mix-and-match resolver combining a base [ShellManifest]
/// and [KitLook] with optional per-slot overrides (`windowFrame`, `primaryBar`,
/// `primaryDock`, `primaryPanel`, `primaryDrawer`, `primaryIsland`, etc.).
class DesktopSlotOverrideRegistry {
  DesktopSlotOverrideRegistry();

  final Map<String, String> _slotToPackId = <String, String>{};
  final Map<String, DesktopPackBundle> _packsById = <String, DesktopPackBundle>{};
  final List<void Function()> _listeners = <void Function()>[];

  Map<String, String> get activeSlotOverrides =>
      Map<String, String>.unmodifiable(_slotToPackId);

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final l in List<void Function()>.of(_listeners)) {
      l();
    }
  }

  /// Registers discovered [packs] so slot overrides and full packs resolve
  /// against them (also registers each pack's `look.json` into [KitLook]).
  void registerPacks(Iterable<DesktopPackBundle> packs) {
    _packsById.clear();
    for (final pack in packs) {
      _packsById[pack.id] = pack;
      if (pack.look != null) {
        KitLook.registerBuiltin(pack.look!);
      }
    }
    _notify();
  }

  /// Assigns [packId] as the override for [slot] (or clears it when `packId` is
  /// null/empty), persisting to `kitStore['desktopSlotOverrides']`.
  void setSlotOverride(String slot, String? packId, {bool persist = true}) {
    final key = slot.trim();
    if (key.isEmpty) return;
    final cleanPack = packId?.trim() ?? '';
    if (cleanPack.isEmpty) {
      if (_slotToPackId.remove(key) != null) {
        if (persist) _persist();
        _notify();
      }
      return;
    }
    if (_slotToPackId[key] == cleanPack) return;
    _slotToPackId[key] = cleanPack;
    if (persist) _persist();
    _notify();
  }

  void clearAllOverrides({bool persist = true}) {
    if (_slotToPackId.isEmpty) return;
    _slotToPackId.clear();
    if (persist) _persist();
    _notify();
  }

  void loadPersistedOverrides() {
    final raw = kitStore.read()['desktopSlotOverrides'];
    if (raw is! Map) return;
    _slotToPackId.clear();
    for (final e in raw.entries) {
      if (e.key is String && e.value is String && (e.value as String).isNotEmpty) {
        _slotToPackId[e.key as String] = e.value as String;
      }
    }
  }

  void _persist() {
    kitStore.put(
      'desktopSlotOverrides',
      _slotToPackId.isEmpty ? null : Map<String, String>.of(_slotToPackId),
    );
  }

  /// Resolves the effective [KitWindowFrameSpec] following the strict chain:
  /// `windowFrame slot override -> baseManifest.windowFrame -> baseLook.windowFrame`.
  KitWindowFrameSpec? resolveWindowFrame({
    ShellManifest? baseManifest,
    KitLook? baseLook,
  }) {
    final slotPackId = _slotToPackId['windowFrame'];
    if (slotPackId != null) {
      final pack = _packsById[slotPackId];
      if (pack?.windowFrame != null) return pack!.windowFrame;
    }
    return baseManifest?.windowFrame ?? baseLook?.windowFrame;
  }

  /// Applies any active surface-slot overrides (`primaryBar`, `primaryDock`,
  /// `primaryPanel`, `primaryDrawer`, `primaryIsland`, etc.) onto [base],
  /// returning a composite [ShellManifest].
  ShellManifest composeManifest(ShellManifest base, {KitLook? baseLook}) {
    if (_slotToPackId.isEmpty) return base;
    var surfaces = List<ShellSurfaceSpec>.of(base.surfaces);
    var changed = false;

    for (final entry in _slotToPackId.entries) {
      final slot = entry.key;
      if (slot == 'windowFrame') continue;
      final pack = _packsById[entry.value];
      final overrideSurface = pack?.manifest?.surfaceBySlot(slot);
      if (overrideSurface == null) continue;
      final idx = surfaces.indexWhere((s) => s.slot == slot);
      if (idx >= 0) {
        surfaces[idx] = overrideSurface;
      } else {
        surfaces.add(overrideSurface);
      }
      changed = true;
    }

    final resolvedWf = resolveWindowFrame(
      baseManifest: base,
      baseLook: baseLook,
    );
    if (!changed && resolvedWf == base.windowFrame) return base;
    return base.copyWith(
      windowFrame: resolvedWf,
      surfaces: List<ShellSurfaceSpec>.unmodifiable(surfaces),
    );
  }
}

/// Process-wide desktop slot override coordinator.
final DesktopSlotOverrideRegistry desktopSlotOverrides =
    DesktopSlotOverrideRegistry();

/// Parses all 8 embedded official single-folder desktop styles
/// (`repo/shells/<id>/`) through the exact same pure-JSON pipeline as user
/// directory styles under `~/.config/denial/plugins/shells/<id>/`.
List<DesktopPackBundle> loadBuiltinDesktopPacks() {
  final out = <DesktopPackBundle>[];
  for (final files in kBuiltinShellPackFiles) {
    final parsed = parseDesktopPackFromJsonStrings(
      fallbackId: files.id,
      isBuiltin: true,
      packJson: files.packJson,
      lookJson: files.lookJson,
      windowFrameJson: files.windowFrameJson,
      manifestJson: files.manifestJson,
    );
    if (parsed != null) out.add(parsed);
  }
  return List<DesktopPackBundle>.unmodifiable(out);
}

/// Clones any built-in or active [ShellManifest] + [KitLook] into a complete,
/// pure-JSON hot-editable desktop pack directory under
/// `<rootDirectory>/shells/<packId>/` (`pack.json`, `look.json`,
/// `window_frame.json`, `manifest.json`).
DesktopPackBundle clonePresetToDesktopPack({
  required Directory rootDirectory,
  required ShellManifest manifest,
  required KitLook look,
  Map<String, Object?>? composerMetadata,
  String? targetId,
  String? targetName,
  String? targetZhName,
}) {
  final shellsDir = Directory('${rootDirectory.path}/shells')
    ..createSync(recursive: true);
  final rawBase = (targetId != null && targetId.trim().isNotEmpty)
      ? targetId.trim().toLowerCase()
      : 'custom_${manifest.id}';
  final cleanBase = rawBase
      .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^[_-]+|[_-]+$'), '');
  final baseId = cleanBase.isEmpty ? 'custom_desktop' : cleanBase;
  var packId = baseId;
  for (var n = 2; Directory('${shellsDir.path}/$packId').existsSync(); n++) {
    packId = '${baseId}_$n';
  }

  final packDir = Directory('${shellsDir.path}/$packId')
    ..createSync(recursive: true);
  const enc = JsonEncoder.withIndent('  ');

  final name = (targetName != null && targetName.trim().isNotEmpty)
      ? targetName.trim()
      : '${manifest.name ?? manifest.id} Style';
  final zhName = (targetZhName != null && targetZhName.trim().isNotEmpty)
      ? targetZhName.trim()
      : '${manifest.zhName ?? manifest.name ?? manifest.id} 副本';

  final wf = manifest.windowFrame ??
      look.windowFrame ??
      KitWindowFrameSpec.forArchetype(look.archetype);

  final effectiveComposer =
      composerMetadata ??
      desktopPackRuntime.builtinById(manifest.id)?.composerMetadata;
  final clonedComposer = effectiveComposer == null
      ? null
      : <String, Object?>{
          ...effectiveComposer,
          'id': packId,
          'name': name,
          'zhName': zhName,
        };

  final packMeta = <String, Object?>{
    'id': packId,
    'name': name,
    'zhName': zhName,
    'version': '1.0.0',
    'kind': 'shell',
    'slots': <String>[
      'windowFrame',
      for (final s in manifest.surfaces)
        if (s.slot.isNotEmpty) s.slot,
    ],
    if (clonedComposer != null) 'composer': clonedComposer,
  };

  final lookJson = <String, Object?>{
    ...look.toJson(),
    'id': packId,
    'label': name,
    'base': look.id,
  };
  final manifestJson = manifest
      .copyWith(id: packId, name: name, zhName: zhName, look: packId, windowFrame: wf)
      .toJson();

  File('${packDir.path}/pack.json').writeAsStringSync('${enc.convert(packMeta)}\n');
  File('${packDir.path}/look.json').writeAsStringSync('${enc.convert(lookJson)}\n');
  File('${packDir.path}/window_frame.json')
      .writeAsStringSync('${enc.convert(wf.toJson())}\n');
  File('${packDir.path}/manifest.json')
      .writeAsStringSync('${enc.convert(manifestJson)}\n');

  return loadDesktopPackDirectory(packDir)!;
}

/// Atomic backup-and-restore manager for optional external application theme
/// files (`gtk3.css`, `gtk4.css`, `qt6ct.conf`) bundled in a desktop pack.
///
/// Only runs when the user explicitly opts in (`syncExternalAppThemes`), backs
/// up existing target files before first write, and restores them byte-for-byte
/// when switching back to a built-in desktop or turning the option off.
class DesktopAppThemeLinker {
  DesktopAppThemeLinker({
    required this.configHome,
    required this.backupDir,
  });

  final Directory configHome;
  final Directory backupDir;

  File get _stateFile => File('${backupDir.path}/active_backup.json');

  Map<String, String> _targetMap(DesktopPackAppThemes themes) => <String, String>{
    if (themes.gtk3CssPath != null)
      'gtk3': '${configHome.path}/gtk-3.0/gtk.css',
    if (themes.gtk4CssPath != null)
      'gtk4': '${configHome.path}/gtk-4.0/gtk.css',
    if (themes.qt6ConfPath != null)
      'qt6': '${configHome.path}/qt6ct/qt6ct.conf',
  };

  /// Applies [themes] from [packId] atomically after backing up any original
  /// user files (if not already backed up by a prior active pack).
  bool applyPackThemes({
    required String packId,
    required DesktopPackAppThemes themes,
  }) {
    if (!themes.hasAny) return false;
    // Restore previous pack first so backup always reflects the user's true
    // pre-pack configuration.
    if (_stateFile.existsSync()) restoreOriginalThemes();

    backupDir.createSync(recursive: true);
    final targets = _targetMap(themes);
    final sources = <String, String>{
      if (themes.gtk3CssPath != null) 'gtk3': themes.gtk3CssPath!,
      if (themes.gtk4CssPath != null) 'gtk4': themes.gtk4CssPath!,
      if (themes.qt6ConfPath != null) 'qt6': themes.qt6ConfPath!,
    };

    final records = <String, Object?>{};
    for (final entry in targets.entries) {
      final key = entry.key;
      final dst = File(entry.value);
      final src = File(sources[key]!);
      if (!src.existsSync()) continue;
      final existed = dst.existsSync();
      String? backupPath;
      if (existed) {
        backupPath = '${backupDir.path}/orig_$key.bak';
        File(backupPath).writeAsBytesSync(dst.readAsBytesSync());
      }
      dst.parent.createSync(recursive: true);
      final tmp = File('${dst.path}.denial.tmp');
      tmp.writeAsBytesSync(src.readAsBytesSync());
      tmp.renameSync(dst.path);
      records[key] = <String, Object?>{
        'target': dst.path,
        'existed': existed,
        if (backupPath != null) 'backup': backupPath,
      };
    }

    _stateFile.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(<String, Object?>{
        'packId': packId,
        'files': records,
      }),
    );
    return records.isNotEmpty;
  }

  /// Restores the user's original GTK/Qt files byte-for-byte (or removes files
  /// created by the pack if none existed originally).
  bool restoreOriginalThemes() {
    if (!_stateFile.existsSync()) return false;
    try {
      final decoded = jsonDecode(_stateFile.readAsStringSync());
      if (decoded is Map && decoded['files'] is Map) {
        for (final entry in (decoded['files'] as Map).entries) {
          final rec = entry.value;
          if (rec is! Map) continue;
          final targetPath = rec['target']?.toString() ?? '';
          if (targetPath.isEmpty) continue;
          final dst = File(targetPath);
          if (rec['existed'] == true && rec['backup'] is String) {
            final bak = File(rec['backup'] as String);
            if (bak.existsSync()) {
              dst.parent.createSync(recursive: true);
              final tmp = File('${dst.path}.denial.tmp');
              tmp.writeAsBytesSync(bak.readAsBytesSync());
              tmp.renameSync(dst.path);
              bak.deleteSync();
            }
          } else if (dst.existsSync()) {
            dst.deleteSync();
          }
        }
      }
      _stateFile.deleteSync();
      return true;
    } on Object {
      return false;
    }
  }
}

/// Pure-Dart unified runtime coordinator for directory-based Desktop Packs
/// (`<root>/shells/<id>/` and `<root>/slots/<id>/`), giving external pure-JSON
/// packs 100% activation, `look.json`, `window_frame.json`, `fonts/`, `sounds/`,
/// and cold-start persistence parity with built-in presets.
class DesktopPackRuntime {
  static const String activePackStoreKey = 'activeDesktopPackId';

  final List<void Function()> _listeners = <void Function()>[];
  List<DesktopPackBundle> _builtinPacks = const <DesktopPackBundle>[];
  List<DesktopPackBundle> _packs = const <DesktopPackBundle>[];
  List<DesktopPackDiagnostic> _diagnostics = const <DesktopPackDiagnostic>[];
  Directory? _rootDir;
  String? _activePackId;

  /// Optional host hooks wired by the UI/runtime controller (kept decoupled so
  /// pure-Dart engine tests never import Flutter).
  void Function(ShellManifest manifest, {required bool persist})?
  onSetActiveManifest;
  void Function(ShellManifest manifest)? onRegisterManifest;
  void Function(ShellManifest manifest)? onRegisterBuiltinManifest;
  void Function({required bool persist})? onClearActiveManifest;
  void Function(KitLook? look)? onApplyLookOverride;
  void Function(KitWindowFrameSpec? frame)? onApplyWindowFrameOverride;
  void Function(String? soundsDirPath)? onApplySoundsDir;
  void Function(String? fontsDirPath)? onLoadFontsDir;
  void Function(DesktopPackBundle? pack)? onSyncAppThemes;
  void Function()? onPlayStartupSound;
  void Function()? onDismissOverlays;
  void Function()? onAfterChange;
  void Function(DesktopPackBundle next, DesktopPackBundle? previous)?
  onBeforeActivate;
  void Function(ShellManifest manifest)? onApplySurfaceDefaults;
  void Function(String packId, {required bool persist})? onActivateScriptPack;
  void Function({required bool persist})? onDeactivateScriptPack;

  Directory? get rootDirectory => _rootDir;

  /// All 8 embedded read-only official single-folder desktop styles
  /// (`repo/shells/<id>/`), transparently replaced when a user directory pack
  /// with the same ID exists under `<root>/shells/<id>/`.
  List<DesktopPackBundle> get builtinPacks {
    if (_builtinPacks.isEmpty) {
      _builtinPacks = loadBuiltinDesktopPacks();
    }
    return List<DesktopPackBundle>.unmodifiable(<DesktopPackBundle>[
      for (final b in _builtinPacks)
        userOverrideForBuiltin(b.id) ?? b,
    ]);
  }

  /// User-authored directory packs discovered under `<root>/shells/` & `<root>/slots/`.
  List<DesktopPackBundle> get packs => _packs;
  List<DesktopPackBundle> get fullPacks => _packs
      .where((p) => !p.isSlotPack)
      .toList(growable: false);
  List<DesktopPackBundle> get slotPacks => _packs
      .where((p) => p.isSlotPack)
      .toList(growable: false);

  /// Unified view of all official + user desktop styles (user layer overrides
  /// same-ID official styles).
  List<DesktopPackBundle> get allPacks {
    final merged = <String, DesktopPackBundle>{
      for (final b in builtinPacks) b.id: b,
    };
    for (final p in _packs) {
      merged[p.id] = p;
    }
    return List<DesktopPackBundle>.unmodifiable(merged.values);
  }

  List<DesktopPackDiagnostic> get diagnostics => _diagnostics;
  String? get activePackId => _activePackId;
  DesktopPackBundle? get activePack =>
      _activePackId == null ? null : byId(_activePackId!);

  /// Localized display label of the currently active external desktop pack, or
  /// null when a built-in preset is active.
  String? activeDisplayName({required bool zh}) {
    final p = activePack;
    if (p == null) return null;
    return zh && p.zhName.isNotEmpty ? p.zhName : p.name;
  }

  /// Returns the raw read-only official single-folder pack for [id], if any.
  DesktopPackBundle? builtinById(String id) {
    final clean = id.trim();
    if (clean.isEmpty) return null;
    if (_builtinPacks.isEmpty) {
      _builtinPacks = loadBuiltinDesktopPacks();
    }
    for (final b in _builtinPacks) {
      if (b.id == clean) return b;
    }
    return null;
  }

  /// Returns a user directory pack that overrides the official style [id], if
  /// the user created `<root>/shells/<id>/`.
  DesktopPackBundle? userOverrideForBuiltin(String id) {
    final clean = id.trim();
    if (clean.isEmpty) return null;
    for (final p in _packs) {
      if (!p.isSlotPack && p.id == clean && p.overridesBuiltin) return p;
    }
    return null;
  }

  /// Looks up a user directory pack by [id] (falling back to official packs
  /// only when [includeBuiltin] is true).
  DesktopPackBundle? byId(String id, {bool includeBuiltin = false}) {
    final clean = id.trim();
    if (clean.isEmpty) return null;
    for (final p in _packs) {
      if (p.id == clean) return p;
    }
    if (includeBuiltin) {
      return builtinById(clean);
    }
    return null;
  }

  /// Loads all 8 embedded official single-folder desktop styles through the
  /// exact same JSON parser as user directory packs and registers their looks
  /// and manifests into the unified runtime registries.
  List<DesktopPackBundle> loadBuiltinPacks() {
    _builtinPacks = loadBuiltinDesktopPacks();
    for (final pack in _builtinPacks) {
      if (pack.look != null) {
        KitLook.registerBuiltin(pack.look!, replace: true);
      }
      final effectiveManifest = _effectiveManifestFor(pack);
      if (effectiveManifest != null) {
        onRegisterBuiltinManifest?.call(effectiveManifest);
      }
    }
    return _builtinPacks;
  }

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  /// Scans [rootDir], registers every discovered pack's `look.json`, slot
  /// contributions, and `manifest.json`, and restores the previously active
  /// external pack across restarts when [restoreActive] is true.
  DesktopPackScanResult scanAndRegister(
    Directory rootDir, {
    bool restoreActive = true,
  }) {
    _rootDir = rootDir;
    if (_builtinPacks.isEmpty) {
      loadBuiltinPacks();
    }
    final builtinIds = <String>{for (final b in _builtinPacks) b.id};
    final scan = discoverDesktopPacks(rootDir);
    _packs = List<DesktopPackBundle>.unmodifiable(<DesktopPackBundle>[
      for (final p in scan.packs)
        (!p.isSlotPack && builtinIds.contains(p.id))
            ? p.copyWith(isBuiltin: false, overridesBuiltin: true)
            : p,
    ]);
    _diagnostics = scan.diagnostics;

    for (final pack in _packs) {
      if (pack.look != null) {
        KitLook.registerBuiltin(pack.look!, replace: true);
      }
      final effectiveManifest = _effectiveManifestFor(pack);
      if (!pack.hasScript && effectiveManifest != null) {
        onRegisterManifest?.call(effectiveManifest);
      }
    }

    desktopSlotOverrides
      ..loadPersistedOverrides()
      ..registerPacks(allPacks);

    if (restoreActive) {
      final storedId = _readPersistedActivePackId();
      final persisted = storedId != null ? byId(storedId) : null;
      if (persisted != null) {
        activate(persisted, persist: false, playStartupSound: false);
      } else if (_activePackId != null && byId(_activePackId!) == null) {
        deactivate(persist: true, clearManifestOverride: true);
      } else {
        _notify();
      }
    } else {
      _notify();
    }
    return DesktopPackScanResult(packs: _packs, diagnostics: _diagnostics);
  }

  /// Activates [pack] end-to-end (look, window frame, manifest, fonts, sounds,
  /// optional app themes) and persists its ID so restarts restore it verbatim.
  bool activate(
    DesktopPackBundle pack, {
    bool persist = true,
    bool playStartupSound = true,
  }) {
    final previous = activePack;
    if (persist) {
      onBeforeActivate?.call(pack, previous);
    }
    if (pack.look != null) {
      KitLook.registerBuiltin(pack.look!, replace: true);
    }
    final effectiveManifest = _effectiveManifestFor(pack);
    final effectiveFrame = pack.windowFrame ?? effectiveManifest?.windowFrame;

    _activePackId = pack.id;
    if (persist) {
      kitStore.put(activePackStoreKey, pack.id);
    }

    if (playStartupSound) {
      onDismissOverlays?.call();
    }
    if (pack.fontsDirPath != null) {
      onLoadFontsDir?.call(pack.fontsDirPath);
    }
    onApplySoundsDir?.call(pack.soundsDirPath);
    onApplyLookOverride?.call(pack.look);
    onApplyWindowFrameOverride?.call(effectiveFrame);
    if (effectiveManifest != null) {
      onDeactivateScriptPack?.call(persist: persist);
      onSetActiveManifest?.call(effectiveManifest, persist: persist);
      onApplySurfaceDefaults?.call(effectiveManifest);
    } else if (pack.hasScript) {
      onActivateScriptPack?.call(pack.id, persist: persist);
    }
    onSyncAppThemes?.call(pack);
    if (playStartupSound) {
      onPlayStartupSound?.call();
    }
    onAfterChange?.call();
    _notify();
    return true;
  }

  /// Deactivates any active external desktop pack and cleanly restores built-in
  /// look, window frame, sound directory, and backed-up app themes.
  void deactivate({
    bool persist = true,
    bool clearManifestOverride = true,
  }) {
    final hadActive = _activePackId != null || _readPersistedActivePackId() != null;
    _activePackId = null;
    if (persist) {
      kitStore.put(activePackStoreKey, null);
    }
    if (!hadActive && !clearManifestOverride) return;
    onDeactivateScriptPack?.call(persist: persist);
    if (clearManifestOverride) {
      onClearActiveManifest?.call(persist: persist);
    }
    onApplyLookOverride?.call(null);
    onApplyWindowFrameOverride?.call(null);
    onApplySoundsDir?.call(null);
    onSyncAppThemes?.call(null);
    onAfterChange?.call();
    _notify();
  }

  /// Builds the pack's effective manifest with `look` and `windowFrame` linked
  /// so downstream appearance and window-frame sync stay 100% consistent.
  ShellManifest? _effectiveManifestFor(DesktopPackBundle pack) {
    final m = pack.manifest;
    if (m == null) return null;
    final nextLook = (m.look == null || m.look!.trim().isEmpty)
        ? pack.look?.id
        : m.look;
    final nextFrame = m.windowFrame ?? pack.windowFrame;
    if (nextLook == m.look && identical(nextFrame, m.windowFrame)) return m;
    return m.copyWith(look: nextLook, windowFrame: nextFrame);
  }

  String? _readPersistedActivePackId() {
    final raw = kitStore.read()[activePackStoreKey];
    if (raw is! String) return null;
    final clean = raw.trim();
    return clean.isEmpty ? null : clean;
  }
}

/// Process-wide directory Desktop Pack runtime coordinator.
final DesktopPackRuntime desktopPackRuntime = DesktopPackRuntime();
