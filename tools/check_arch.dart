// Automated architecture, hygiene, and zero-leak validator for this repository.
//
// Pure Dart (zero external dependencies). Run from repo root:
//   dart tools/check_arch.dart
//   dart tools/check_arch.dart --strict   (fails on oversized file warnings too)
import 'dart:io';

/// Strict package dependency layers (lower number = lower layer).
/// A package at layer N may only depend on packages at layer < N.
/// Standalone desktop pack plugins under `plugins/*` (other than `denial_shell`)
/// and `examples/plugins/*` are resolved dynamically as Layer 5 with stricter
/// L1-L3 dependency boundaries enforced by [_checkStandalonePlugins].
const Map<String, int> _layerRank = <String, int>{
  'denial_design': 1,
  'denial_services': 2,
  'denial_module_engine': 3,
  'denial_window_frame_ui': 3,
  'denial_topbar_ui': 4,
  'denial_dock_ui': 4,
  'denial_shell': 5,
  'denial_shell_window_frames': 5,
};

const String _shellNativeExtensionContract =
    'package:denial_module_engine/shell_native_extensions.dart#ShellNativeExtension';

const Set<String> _forbiddenStandalonePluginDeps = <String>{
  'denial_topbar_ui',
  'denial_dock_ui',
  'denial_shell',
};

/// Only `denial_services/lib/detached_run.dart` may call `Process.*` directly.
const String _canonicalProcessWrapper =
    'packages/denial_services/lib/detached_run.dart';

/// Generic synthetic fixture usernames allowed in `/home/<name>/` unit tests
/// and doc comments. Any real username or any `/Users/` or `/Volumes/` path
/// is rejected.
const Set<String> _syntheticHomeUsers = <String>{
  'user',
  'me',
  'u',
  'alice',
  'bob',
  'example',
  'test',
};

final RegExp _linuxHomePathRe = RegExp(r'/home/([A-Za-z0-9._-]+)/');
final RegExp _macAddressRe = RegExp(r'\b([0-9a-fA-F]{2})(?::[0-9a-fA-F]{2}){5}\b');

bool _isSyntheticMac(String mac, String firstOctetHex) {
  final lower = mac.toLowerCase();
  if (lower == '00:00:00:00:00:00' || lower == 'ff:ff:ff:ff:ff:ff') {
    return true;
  }
  final firstByte = int.tryParse(firstOctetHex, radix: 16) ?? 0;
  // IEEE 802 locally-administered bit (0x02) marks synthetic test fixtures.
  return (firstByte & 0x02) != 0;
}

/// Patterns that must NEVER appear in committed repository files.
final List<(String label, RegExp pattern)> _forbiddenLeakPatterns =
    <(String, RegExp)>[
      ('macOS absolute user path', RegExp(r'/Users/[A-Za-z0-9._-]+/')),
      ('macOS mounted volume path', RegExp(r'/Volumes/[A-Za-z0-9._-]+/')),
      (
        'Windows absolute user path',
        RegExp(r'[A-Za-z]:\\Users\\[A-Za-z0-9._-]+\\'),
      ),
      (
        'Private 198.18.x.x benchmark/proxy IP',
        RegExp(r'\b198\.18\.\d+\.\d+\b'),
      ),
      (
        'Tailscale CGNAT IP (100.64.0.0/10)',
        RegExp(
          r'\b100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.(?!0\.[12]\b)\d+\.\d+\b',
        ),
      ),
      (
        'Hardcoded SSH target',
        RegExp(r'\bssh\s+-[a-zA-Z0-9= ]*\s+[a-z0-9._-]+@[a-z0-9._-]+'),
      ),
    ];

/// Files/symbols retired during refactoring; re-introducing them fails CI.
final List<String> _retiredRelativePaths = <String>[
  'packages/denial_shell_kit',
  'plugins/denial_topbar',
  'plugins/denial_dock',
  'packages/denial_topbar_ui/lib/src/panels/custom_bar_module.dart',
  'packages/denial_topbar_ui/lib/src/panels/control_center_shells.dart',
  'packages/denial_topbar_ui/lib/src/panels/cc_shells',
  'packages/denial_topbar_ui/lib/src/panels/nc_shell_views.dart',
  'packages/denial_topbar_ui/lib/src/mod_atoms.dart',
  'packages/denial_dock_ui/lib/src/dock_core_settings.dart',
  'packages/denial_topbar_ui/lib/src/panels/setting_bits.dart',
  'packages/denial_topbar_ui/lib/src/panels/bar_settings_widgets.dart',
  'packages/denial_topbar_ui/lib/src/tethered.dart',
  'packages/denial_topbar_ui/lib/src/panels/control_center.dart',
  'packages/denial_topbar_ui/lib/src/panels/notification_center.dart',
  'packages/denial_topbar_ui/lib/src/panels/cc_tiles.dart',
  'packages/denial_topbar_ui/lib/src/panels/cc_tile_shell.dart',
  'packages/denial_module_engine/lib/preset_panel_packs.dart',
  'packages/denial_topbar_ui/lib/src/bar_surface.dart',
  'packages/denial_topbar_ui/lib/src/bar_actions.dart',
  'packages/denial_topbar_ui/lib/src/bar_reserve.dart',
  'packages/denial_module_engine/lib/kit_host.dart',
  'packages/denial_module_engine/lib/kit_dock_link.dart',
  'packages/denial_studio_ui',
  'packages/denial_module_engine/lib/tiling_shell_manifests.dart',
  'packages/denial_topbar_ui/lib/src/dux',
  'native_packs',
  'tools/sync_native_packs.dart',
  'plugins/denial_shell/lib/generated_native_extensions.g.dart',
  'shells',
  'examples/shells',
  'examples/extensions',
  'native/denial_qjs',
  'tools/build_qjs.sh',
  'docs/script-sdk',
  'packages/denial_module_engine/lib/src/script',
  'packages/denial_module_engine/lib/shell_script_runtime.dart',
  'packages/denial_module_engine/lib/script_packs_cards.dart',
  'packages/denial_module_engine/lib/desktop_shell_manifests.dart',
  'packages/denial_module_engine/lib/src/builtin_shell_packs.g.dart',
  'packages/denial_module_engine/tool/sync_builtin_shells.dart',
];

/// Preset data / manifest tables in `denial_module_engine` that legitimately
/// store per-preset schemas, blueprints, or pack mappings.
const Set<String> _presetDataManifestFiles = <String>{
  'packages/denial_module_engine/lib/shell_preset.dart',
  'packages/denial_module_engine/lib/kit_presets.dart',
  'packages/denial_module_engine/lib/core_shell_manifests.dart',
  'packages/denial_module_engine/lib/mac_shell_manifest.dart',
  'packages/denial_module_engine/lib/preset_dock_menu_packs.dart',
  'packages/denial_module_engine/lib/preset_popover_packs.dart',
};

/// Pure constant, token, glyph, localization, or manifest data files exempt
/// from general file-size and God-class/build() length guards.
const Set<String> _fileSizeExemptRelativePaths = <String>{
  'packages/denial_design/lib/kit_material.dart',
  'packages/denial_design/lib/kit_style.dart',
  'packages/denial_design/lib/kit_glyphs.dart',
  'packages/denial_design/lib/kit_layer.dart',
  'packages/denial_topbar_ui/lib/src/panels/linux_widgets.dart',
  'packages/denial_topbar_ui/lib/src/l10n/zh.dart',
  ..._presetDataManifestFiles,
};

final List<RegExp> _forbiddenPresetBranchPatterns = <RegExp>[
  RegExp(r'\bKitShellArchetype\.'),
  RegExp(r'''\b(?:preset|kitPreset\.value|presetId)\s*[!=]=\s*['"]'''),
  RegExp(
    r'''['"][A-Za-z0-9_-]+['"]\s*[!=]=\s*(?:preset|kitPreset\.value|presetId)\b''',
  ),
];

final RegExp _dartImportRe = RegExp(
  r'''^\s*(?:import|export)\s+['"]package:([a-z0-9_]+)/([^'"]+)['"]''',
  multiLine: true,
);

final RegExp _partOfRe = RegExp(r'^\s*part\s+of\b', multiLine: true);
final RegExp _relativeImportRe = RegExp(
  r'''^\s*(?:import|export|part)\s+['"]([^'"]+)['"]''',
  multiLine: true,
);

void main(List<String> args) {
  final strict = args.contains('--strict');
  final repoRoot = _findRepoRoot();
  if (repoRoot == null) {
    stderr.writeln('ERROR: Run check_arch.dart from inside the repository.');
    exit(2);
  }

  final errors = <String>[];
  final warnings = <String>[];

  _checkRepoHygiene(repoRoot, errors);
  _checkPrivacyLeaks(repoRoot, errors);
  _checkRetiredPaths(repoRoot, errors);
  _checkNoPresetBranchingInCoreAndSurface(repoRoot, errors);
  final packages = _discoverPackages(repoRoot);
  if (packages.isEmpty) {
    errors.add(
      'No packages/plugins discovered (refusing vacuously empty run).',
    );
  }
  final examplePlugins = _discoverExamplePlugins(repoRoot);
  final allDartUnits = <String, Directory>{...packages, ...examplePlugins};
  _checkPubspecVersions(repoRoot, packages, errors);
  _checkLayerDependencies(repoRoot, packages, errors);
  _checkRawProcessCalls(repoRoot, allDartUnits, errors);
  _checkStagecraftComposeBan(repoRoot, allDartUnits, errors);
  _checkBackdropFilterSafety(repoRoot, allDartUnits, errors);
  _checkRefReadInDispose(repoRoot, allDartUnits, errors);
  _checkConditionalTransformScale(repoRoot, allDartUnits, errors);
  _checkPureDartTests(repoRoot, packages, errors);
  _checkDocsSync(repoRoot, packages, errors);
  _checkBundledPacks(repoRoot, packages, errors);
  _checkStandalonePlugins(repoRoot, packages, examplePlugins, errors);
  _checkNoMiddleDotInDocsAndComments(repoRoot, errors);
  _checkOrphanSrcFiles(repoRoot, allDartUnits, warnings);
  _checkFileSizes(repoRoot, allDartUnits, warnings);

  stdout.writeln('=== Denial Architecture Guard ===');
  stdout.writeln(
    'Packages discovered (${packages.length}): '
    '${packages.keys.toList()..sort()}',
  );

  if (warnings.isNotEmpty) {
    stdout.writeln('\nWarnings (${warnings.length}):');
    for (final w in warnings) {
      stdout.writeln('  [WARN] $w');
    }
  }

  if (errors.isNotEmpty) {
    stderr.writeln('\nErrors (${errors.length}):');
    for (final e in errors) {
      stderr.writeln('  [FAIL] $e');
    }
    exit(1);
  }

  if (strict && warnings.isNotEmpty) {
    stderr.writeln('\nFailed in --strict mode due to warnings.');
    exit(1);
  }

  stdout.writeln('\nPASS: 0 architecture/privacy errors.');
}

Directory? _findRepoRoot() {
  var dir = Directory.current.absolute;
  while (true) {
    if (File('${dir.path}/plugins.yaml').existsSync() ||
        Directory('${dir.path}/.git').existsSync()) {
      return dir;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) return null;
    dir = parent;
  }
}

Map<String, Directory> _discoverPackages(Directory root) {
  final found = <String, Directory>{};
  for (final group in const <String>['packages', 'packs', 'plugins']) {
    final dir = Directory('${root.path}/$group');
    if (!dir.existsSync()) continue;
    for (final entity in dir.listSync()) {
      if (entity is! Directory) continue;
      final pubspec = File('${entity.path}/pubspec.yaml');
      if (!pubspec.existsSync()) continue;
      final nameMatch = RegExp(
        r'^name:\s*([a-z0-9_]+)\s*$',
        multiLine: true,
      ).firstMatch(pubspec.readAsStringSync());
      if (nameMatch != null) {
        found[nameMatch.group(1)!] = entity;
      }
    }
  }
  return found;
}

Iterable<File> _iterRepoTextFiles(Directory root) sync* {
  const skipDirs = <String>{'.git', '.dart_tool', 'build', 'assets'};
  const allowedExt = <String>{
    '.dart',
    '.yaml',
    '.yml',
    '.md',
    '.frag',
    '.json',
    '.sh',
  };

  void walk(Directory dir, List<File> acc) {
    for (final entity in dir.listSync(followLinks: false)) {
      final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (entity is Directory) {
        if (skipDirs.contains(name)) continue;
        walk(entity, acc);
      } else if (entity is File) {
        if (name == 'pubspec_overrides.yaml' || name == 'pubspec.lock') {
          continue;
        }
        final dot = name.lastIndexOf('.');
        final ext = dot >= 0 ? name.substring(dot) : '';
        if (allowedExt.contains(ext)) {
          acc.add(entity);
        }
      }
    }
  }

  final all = <File>[];
  walk(root, all);
  yield* all;
}

Iterable<File> _iterPackageDartFiles(
  Map<String, Directory> packages, {
  bool includeTest = false,
}) sync* {
  for (final pkgDir in packages.values) {
    final dirs = <Directory>[
      Directory('${pkgDir.path}/lib'),
      if (includeTest) Directory('${pkgDir.path}/test'),
    ];
    for (final dir in dirs) {
      if (!dir.existsSync()) continue;
      for (final entity in dir.listSync(recursive: true, followLinks: false)) {
        if (entity is File && entity.path.endsWith('.dart')) {
          yield entity;
        }
      }
    }
  }
}

/// Scans Dart [source], emitting code (when [emitCode] is true) and/or comment
/// contents (when [emitComments] is true) while keeping newlines aligned so
/// 1-based line numbers remain accurate for diagnostics.
String _scanDartSource(
  String source, {
  required bool emitCode,
  required bool emitComments,
}) {
  final out = StringBuffer();
  var i = 0;
  final n = source.length;

  void writeChar(String ch, bool active) {
    if (active || ch == '\n') out.write(ch);
  }

  bool isIdentChar(int index) {
    if (index < 0 || index >= n) return false;
    final c = source.codeUnitAt(index);
    return (c >= 48 && c <= 57) ||
        (c >= 65 && c <= 90) ||
        (c >= 97 && c <= 122) ||
        c == 95 ||
        c == 36;
  }

  while (i < n) {
    final ch = source[i];
    final next = i + 1 < n ? source[i + 1] : '';

    final isRaw =
        (ch == 'r' || ch == 'R') &&
        i + 1 < n &&
        (next == "'" || next == '"') &&
        !isIdentChar(i - 1);
    if (isRaw || ch == "'" || ch == '"') {
      final quote = isRaw ? next : ch;
      if (isRaw) {
        writeChar(ch, emitCode);
        i++;
      }
      final isTriple =
          i + 2 < n && source[i + 1] == quote && source[i + 2] == quote;
      final delimLen = isTriple ? 3 : 1;
      for (var k = 0; k < delimLen; k++) {
        writeChar(source[i++], emitCode);
      }
      while (i < n) {
        final c = source[i];
        if (!isRaw && c == r'\' && i + 1 < n) {
          writeChar(c, emitCode);
          writeChar(source[i + 1], emitCode);
          i += 2;
          continue;
        }
        if (isTriple) {
          if (i + 2 < n &&
              source[i] == quote &&
              source[i + 1] == quote &&
              source[i + 2] == quote) {
            for (var k = 0; k < 3; k++) {
              writeChar(source[i++], emitCode);
            }
            break;
          }
        } else {
          if (c == quote) {
            writeChar(c, emitCode);
            i++;
            break;
          }
          if (c == '\n') {
            writeChar(c, emitCode);
            i++;
            break;
          }
        }
        writeChar(c, emitCode);
        i++;
      }
      continue;
    }

    if (ch == '/' && next == '/') {
      while (i < n && source[i] != '\n') {
        writeChar(source[i], emitComments);
        i++;
      }
      if (i < n && source[i] == '\n') {
        out.write('\n');
        i++;
      }
      continue;
    }

    if (ch == '/' && next == '*') {
      writeChar('/', emitComments);
      writeChar('*', emitComments);
      i += 2;
      var depth = 1;
      while (i < n && depth > 0) {
        if (i + 1 < n && source[i] == '/' && source[i + 1] == '*') {
          writeChar('/', emitComments);
          writeChar('*', emitComments);
          i += 2;
          depth++;
          continue;
        }
        if (i + 1 < n && source[i] == '*' && source[i + 1] == '/') {
          writeChar('*', emitComments);
          writeChar('/', emitComments);
          i += 2;
          depth--;
          continue;
        }
        writeChar(source[i], emitComments);
        i++;
      }
      continue;
    }

    writeChar(ch, emitCode);
    i++;
  }
  return out.toString();
}

/// Strips `//` line comments and `/* ... */` block comments while preserving
/// newlines so static regex/brace scanners never fire on doc comments.
String _stripDartComments(String source) =>
    _scanDartSource(source, emitCode: true, emitComments: false);

String _extractDartComments(String source) =>
    _scanDartSource(source, emitCode: false, emitComments: true);

String _rel(Directory root, File f) {
  final p = f.path;
  final prefix = '${root.path}/';
  return p.startsWith(prefix) ? p.substring(prefix.length) : p;
}

void _checkRepoHygiene(Directory root, List<String> errors) {
  void walk(Directory dir) {
    for (final entity in dir.listSync(followLinks: false)) {
      final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (entity is Directory) {
        if (name == '.git' || name == '.dart_tool' || name == 'build') continue;
        walk(entity);
      } else if (entity is File) {
        if (name == '.DS_Store' || name.startsWith('._')) {
          errors.add('OS junk/AppleDouble file present: ${_rel(root, entity)}');
        }
      }
    }
  }

  walk(root);
}

void _checkPrivacyLeaks(Directory root, List<String> errors) {
  for (final file in _iterRepoTextFiles(root)) {
    final relPath = _rel(root, file);
    if (relPath == 'tools/check_arch.dart') continue;
    final lines = file.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      for (final (label, pattern) in _forbiddenLeakPatterns) {
        if (pattern.hasMatch(line)) {
          errors.add('Privacy leak ($label) in $relPath:${i + 1}');
        }
      }
      for (final m in _linuxHomePathRe.allMatches(line)) {
        final user = m.group(1)!;
        if (!_syntheticHomeUsers.contains(user)) {
          errors.add(
            'Privacy leak (Linux absolute user path /home/$user/) in $relPath:${i + 1}',
          );
        }
      }
      for (final m in _macAddressRe.allMatches(line)) {
        final mac = m.group(0)!;
        final firstOctet = m.group(1)!;
        if (!_isSyntheticMac(mac, firstOctet)) {
          errors.add(
            'Privacy leak (Hardware MAC/BSSID $mac; use locally-administered 02:.. in tests) in $relPath:${i + 1}',
          );
        }
      }
    }
  }
}

void _checkRetiredPaths(Directory root, List<String> errors) {
  for (final relPath in _retiredRelativePaths) {
    if (File('${root.path}/$relPath').existsSync() ||
        Directory('${root.path}/$relPath').existsSync()) {
      errors.add('Retired remnant still exists: $relPath');
    }
  }
}

void _checkNoPresetBranchingInCoreAndSurface(
  Directory root,
  List<String> errors,
) {
  final targetDirs = <Directory>[
    Directory('${root.path}/packages/denial_module_engine/lib'),
    Directory('${root.path}/packages/denial_dock_ui/lib'),
    Directory('${root.path}/packages/denial_topbar_ui/lib/src/surface'),
    Directory('${root.path}/packages/denial_topbar_ui/lib/src/desktop'),
    Directory('${root.path}/packages/denial_topbar_ui/lib/src/island'),
  ];
  for (final dir in targetDirs) {
    if (!dir.existsSync()) continue;
    final files =
        dir
            .listSync(recursive: true, followLinks: false)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    for (final file in files) {
      final relPath = _rel(root, file);
      if (_presetDataManifestFiles.contains(relPath)) continue;
      final codeLines = _stripDartComments(file.readAsStringSync()).split('\n');
      for (var i = 0; i < codeLines.length; i++) {
        final line = codeLines[i];
        for (final pattern in _forbiddenPresetBranchPatterns) {
          final m = pattern.firstMatch(line);
          if (m != null) {
            errors.add(
              'Preset hardcoding violation: $relPath:${i + 1} contains '
              'forbidden preset/archetype branching ("${m.group(0)}")',
            );
            break;
          }
        }
      }
    }
  }
}

void _checkPubspecVersions(
  Directory root,
  Map<String, Directory> packages,
  List<String> errors,
) {
  final versionRe = RegExp(r'^version:\s*0\.0\.0\s*$', multiLine: true);
  for (final entry in packages.entries) {
    final pubspec = File('${entry.value.path}/pubspec.yaml');
    if (!versionRe.hasMatch(pubspec.readAsStringSync())) {
      errors.add('${_rel(root, pubspec)} must stay pinned at version: 0.0.0');
    }
  }
}

String _normPath(String path) {
  final p = Uri.file(path).normalizePath().toFilePath();
  return p.length > 1 && p.endsWith(Platform.pathSeparator)
      ? p.substring(0, p.length - 1)
      : p;
}

String _dirName(Directory dir) =>
    dir.uri.pathSegments.where((s) => s.isNotEmpty).last;

bool _isBundledPackDir(Directory root, Directory pkgDir) {
  final parentNorm = _normPath(pkgDir.parent.path);
  final packsNorm = _normPath('${root.path}/packs');
  return parentNorm == packsNorm;
}

bool _isStandalonePluginDir(Directory root, Directory pkgDir) {
  final parentNorm = _normPath(pkgDir.parent.path);
  final pluginsNorm = _normPath('${root.path}/plugins');
  final examplesNorm = _normPath('${root.path}/examples/plugins');
  final name = _dirName(pkgDir);
  if (parentNorm == pluginsNorm &&
      name != 'denial_shell' &&
      name != 'denial_shell_window_frames') {
    return true;
  }
  return parentNorm == examplesNorm;
}

int? _resolveLayerRank(Directory root, String pkgName, Directory pkgDir) {
  final explicit = _layerRank[pkgName];
  if (explicit != null) return explicit;
  if (_isBundledPackDir(root, pkgDir)) return 4;
  if (_isStandalonePluginDir(root, pkgDir)) return 5;
  return null;
}

Map<String, Directory> _discoverExamplePlugins(Directory root) {
  final found = <String, Directory>{};
  final exDir = Directory('${root.path}/examples/plugins');
  if (!exDir.existsSync()) return found;
  for (final entity in exDir.listSync(followLinks: false)) {
    if (entity is! Directory) continue;
    final name = _dirName(entity);
    if (name.startsWith('.')) continue;
    final pubspec = File('${entity.path}/pubspec.yaml');
    if (!pubspec.existsSync()) continue;
    final nameMatch = RegExp(
      r'^name:\s*([a-z0-9_]+)\s*$',
      multiLine: true,
    ).firstMatch(pubspec.readAsStringSync());
    found[nameMatch?.group(1) ?? name] = entity;
  }
  return found;
}

void _checkLayerDependencies(
  Directory root,
  Map<String, Directory> packages,
  List<String> errors,
) {
  for (final entry in packages.entries) {
    final pkgName = entry.key;
    final pkgDir = entry.value;
    final pkgRank = _resolveLayerRank(root, pkgName, pkgDir);
    if (pkgRank == null) {
      errors.add('Package "$pkgName" is not registered in _layerRank.');
      continue;
    }

    for (final sub in const <String>['lib', 'test']) {
      final dir = Directory('${pkgDir.path}/$sub');
      if (!dir.existsSync()) continue;
      for (final entity in dir.listSync(recursive: true, followLinks: false)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final content = entity.readAsStringSync();
        final relPath = _rel(root, entity);
        for (final match in _dartImportRe.allMatches(content)) {
          final targetPkg = match.group(1)!;
          final targetPath = match.group(2)!;
          if (!packages.containsKey(targetPkg)) continue;
          if (targetPkg == pkgName) continue;

          final targetRank = _resolveLayerRank(
            root,
            targetPkg,
            packages[targetPkg]!,
          );
          if (targetRank == null) continue;
          if (targetRank >= pkgRank) {
            errors.add(
              'Layer violation: $relPath ($pkgName, L$pkgRank) imports '
              'package:$targetPkg/$targetPath (L$targetRank).',
            );
          }
          if (targetPath.startsWith('src/')) {
            errors.add(
              'Encapsulation violation: $relPath imports internal '
              'package:$targetPkg/$targetPath.',
            );
          }
        }
      }
    }
  }
}

void _checkRawProcessCalls(
  Directory root,
  Map<String, Directory> packages,
  List<String> errors,
) {
  final rawProcess = RegExp(r'\bProcess\.(run|runSync|start|killPid)\s*\(');
  for (final file in _iterPackageDartFiles(packages)) {
    final relPath = _rel(root, file);
    if (relPath == _canonicalProcessWrapper) continue;
    final clean = _stripDartComments(file.readAsStringSync());
    if (rawProcess.hasMatch(clean)) {
      errors.add(
        'Subprocess violation: $relPath calls raw Process.*; route through $_canonicalProcessWrapper.',
      );
    }
  }
}

void _checkStagecraftComposeBan(
  Directory root,
  Map<String, Directory> packages,
  List<String> errors,
) {
  final composeRe = RegExp(r'\bImageFilterConfig\.compose\s*\(');
  for (final file in _iterPackageDartFiles(packages)) {
    final clean = _stripDartComments(file.readAsStringSync());
    if (composeRe.hasMatch(clean)) {
      errors.add(
        'Stagecraft redline: ${_rel(root, file)} uses ImageFilterConfig.compose() (causes -37 material filter fallback); use ImageFilterConfig.glass or .blur.',
      );
    }
  }
}

void _checkBackdropFilterSafety(
  Directory root,
  Map<String, Directory> packages,
  List<String> errors,
) {
  // Matches any `Opacity(...)`, `FadeTransition(...)`, or `ImageFiltered(...)`
  // constructor across balanced parentheses (multi-line safe) and checks whether
  // `BackdropFilter(` or `BackdropFilter.grouped(` appears inside.
  final wrapperStartRe = RegExp(
    r'\b(?:Opacity|FadeTransition|ImageFiltered)\s*\(',
  );
  final backdropRe = RegExp(r'\bBackdropFilter(?:\.grouped)?\s*\(');

  for (final file in _iterPackageDartFiles(packages)) {
    final raw = file.readAsStringSync();
    if (!raw.contains('BackdropFilter')) continue;
    final clean = _stripDartComments(raw);
    for (final m in wrapperStartRe.allMatches(clean)) {
      final openIdx = m.end - 1;
      var depth = 0;
      var i = openIdx;
      var inSq = false;
      var inDq = false;
      var esc = false;
      var endIdx = clean.length;
      while (i < clean.length) {
        final ch = clean[i];
        if (inSq) {
          if (esc) {
            esc = false;
          } else if (ch == r'\') {
            esc = true;
          } else if (ch == "'") {
            inSq = false;
          }
        } else if (inDq) {
          if (esc) {
            esc = false;
          } else if (ch == r'\') {
            esc = true;
          } else if (ch == '"') {
            inDq = false;
          }
        } else {
          if (ch == "'") {
            inSq = true;
          } else if (ch == '"') {
            inDq = true;
          } else if (ch == '(') {
            depth++;
          } else if (ch == ')') {
            depth--;
            if (depth == 0) {
              endIdx = i + 1;
              break;
            }
          }
        }
        i++;
      }
      final expr = clean.substring(m.start, endIdx);
      if (backdropRe.hasMatch(expr)) {
        errors.add(
          'BackdropFilter safety violation: Opacity/FadeTransition/ImageFiltered '
          'wraps BackdropFilter in ${_rel(root, file)}.',
        );
      }
    }
  }
}

void _checkRefReadInDispose(
  Directory root,
  Map<String, Directory> packages,
  List<String> errors,
) {
  final disposeRe = RegExp(r'\bvoid\s+dispose\s*\(\s*\)\s*\{');
  final lazyLateRefReadRe = RegExp(
    r'\blate\s+final\b[^;\n]*=\s*[^;\n]*\bref\.read\s*\(',
  );
  for (final file in _iterPackageDartFiles(packages)) {
    final clean = _stripDartComments(file.readAsStringSync());
    if (lazyLateRefReadRe.hasMatch(clean)) {
      errors.add(
        'Lazy ref.read violation: ${_rel(root, file)} initializes `late final` with ref.read(); assign eagerly inside initState().',
      );
    }
    if (!clean.contains('dispose(') || !clean.contains('ref.read(')) continue;
    for (final match in disposeRe.allMatches(clean)) {
      var depth = 0;
      var index = match.end - 1;
      final start = index;
      while (index < clean.length) {
        final ch = clean.codeUnitAt(index);
        if (ch == 0x7b /* { */ ) {
          depth++;
        } else if (ch == 0x7d /* } */ ) {
          depth--;
          if (depth == 0) {
            final body = clean.substring(start, index + 1);
            if (body.contains('ref.read(')) {
              errors.add(
                'Dispose safety violation: ${_rel(root, file)} calls ref.read() inside dispose().',
              );
            }
            break;
          }
        }
        index++;
      }
    }
  }
}

void _checkConditionalTransformScale(
  Directory root,
  Map<String, Directory> packages,
  List<String> errors,
) {
  final conditionalScaleExact = RegExp(
    r'(?<!\.)\b(value|scale)\s*==\s*1(\.0)?\s*\?[^;]*Transform\.scale',
  );
  final conditionalScaleEps = RegExp(
    r'\([^)]*-\s*1(\.0)?\)\.abs\(\)\s*<[^;]*\?[^;]*Transform\.scale',
  );
  for (final file in _iterPackageDartFiles(packages)) {
    final clean = _stripDartComments(file.readAsStringSync());
    if (!clean.contains('Transform.scale')) continue;
    if (conditionalScaleExact.hasMatch(clean) ||
        conditionalScaleEps.hasMatch(clean)) {
      errors.add(
        'Widget tree stability violation: ${_rel(root, file)} conditionally swaps Transform.scale in/out of the widget tree.',
      );
    }
  }
}

void _checkPureDartTests(
  Directory root,
  Map<String, Directory> packages,
  List<String> errors,
) {
  final testFiles = <File>[];
  for (final pkgDir in packages.values) {
    final testDir = Directory('${pkgDir.path}/test');
    if (!testDir.existsSync()) continue;
    for (final e in testDir.listSync(recursive: true, followLinks: false)) {
      if (e is File && e.path.endsWith('_test.dart')) {
        testFiles.add(e);
      }
    }
  }
  if (testFiles.isEmpty) {
    errors.add(
      'Zero *_test.dart files found (refusing vacuously passing suite).',
    );
    return;
  }

  final flutterImportRe = RegExp(r'''['"]package:flutter(?:_test)?/''');
  for (final testFile in testFiles) {
    final testSrc = testFile.readAsStringSync();
    // Skip any explicit widget tests that opt into flutter_test.
    if (testSrc.contains("package:flutter_test/")) continue;

    final visited = <String>{};
    final queue = <File>[testFile];
    while (queue.isNotEmpty) {
      final current = queue.removeLast();
      final norm = Uri.file(current.path).normalizePath().toFilePath();
      if (!visited.add(norm)) continue;

      final content = current.readAsStringSync();
      if (flutterImportRe.hasMatch(content)) {
        errors.add(
          'Pure-Dart test violation: ${_rel(root, testFile)} transitively imports Flutter via ${_rel(root, current)}.',
        );
        break;
      }

      for (final m in _dartImportRe.allMatches(content)) {
        final targetPkg = m.group(1)!;
        final targetPath = m.group(2)!;
        final targetDir = packages[targetPkg];
        if (targetDir == null) continue;
        final targetFile = File('${targetDir.path}/lib/$targetPath');
        if (targetFile.existsSync()) queue.add(targetFile);
      }
      for (final m in _relativeImportRe.allMatches(content)) {
        final rel = m.group(1)!;
        if (rel.startsWith('dart:') || rel.startsWith('package:')) continue;
        final targetFile = File('${current.parent.path}/$rel');
        if (targetFile.existsSync()) queue.add(targetFile);
      }
    }
  }
}

void _checkDocsSync(
  Directory root,
  Map<String, Directory> packages,
  List<String> errors,
) {
  final archFile = File('${root.path}/ARCHITECTURE.md');
  if (!archFile.existsSync()) return;
  final archText = archFile.readAsStringSync();
  for (final pkgName in packages.keys) {
    if (!archText.contains(pkgName)) {
      errors.add('ARCHITECTURE.md is missing discovered package "$pkgName".');
    }
  }
}

const String _middleDot = '\u00B7';

void _checkNoMiddleDotInDocsAndComments(Directory root, List<String> errors) {
  for (final file in _iterRepoTextFiles(root)) {
    final relPath = _rel(root, file);
    if (relPath.endsWith('.md')) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].contains(_middleDot)) {
          errors.add(
            'Middle-dot typography ("$_middleDot") forbidden in Markdown: '
            '$relPath:${i + 1} (use spaces, hyphens, colons, or pipes instead)',
          );
        }
      }
    } else if (relPath.endsWith('.dart')) {
      final lines = _extractDartComments(file.readAsStringSync()).split('\n');
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].contains(_middleDot)) {
          errors.add(
            'Middle-dot typography ("$_middleDot") forbidden in Dart comment: '
            '$relPath:${i + 1}',
          );
        }
      }
    }
  }
}

String _stripYamlComments(String source) {
  final out = StringBuffer();
  for (final line in source.split('\n')) {
    var inSq = false;
    var inDq = false;
    var cut = line.length;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == "'" && !inDq) {
        inSq = !inSq;
      } else if (ch == '"' && !inSq) {
        inDq = !inDq;
      } else if (ch == '#' &&
          !inSq &&
          !inDq &&
          (i == 0 || line[i - 1] == ' ' || line[i - 1] == '\t')) {
        cut = i;
        break;
      }
    }
    out.writeln(line.substring(0, cut));
  }
  return out.toString();
}

void _checkBundledPacks(
  Directory root,
  Map<String, Directory> packages,
  List<String> errors,
) {
  final packsDir = Directory('${root.path}/packs');
  if (!packsDir.existsSync()) return;
  final entries =
      packsDir.listSync(followLinks: false).whereType<Directory>().toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  for (final dir in entries) {
    final name = _dirName(dir);
    if (name.startsWith('.')) continue;
    final relDir = _normPath(dir.path).substring(_normPath(root.path).length + 1);
    final pubspec = File('${dir.path}/pubspec.yaml');
    if (!pubspec.existsSync()) {
      errors.add('Bundled pack missing pubspec.yaml: $relDir');
      continue;
    }
    final pubspecNoComments = _stripYamlComments(pubspec.readAsStringSync());
    if (RegExp(r'^denial_plugin:\s*$', multiLine: true)
        .hasMatch(pubspecNoComments)) {
      errors.add(
        'Bundled pack must not declare denial_plugin (bundled inside denial_shell): $relDir/pubspec.yaml',
      );
    }
    for (final dep in const <String>{
      'denial_topbar_ui',
      'denial_dock_ui',
      'denial_shell',
      'denial_shell_window_frames',
    }) {
      if (RegExp('^\\s*$dep:\\s*', multiLine: true)
          .hasMatch(pubspecNoComments)) {
        errors.add(
          'Bundled pack boundary violation: $relDir/pubspec.yaml must not depend on $dep (L1-L3 only).',
        );
      }
    }
    final libDir = Directory('${dir.path}/lib');
    if (!libDir.existsSync()) continue;
    for (final f in libDir.listSync(recursive: true, followLinks: false)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final cleanSrc = _stripDartComments(f.readAsStringSync());
      if (cleanSrc.contains('@Plugin()') || cleanSrc.contains('@Provides(')) {
        errors.add(
          'Bundled pack must not declare @Plugin() or @Provides(...): ${_rel(root, f)}',
        );
      }
    }
  }
}

void _checkStandalonePlugins(
  Directory root,
  Map<String, Directory> packages,
  Map<String, Directory> examplePlugins,
  List<String> errors,
) {
  final standaloneDirs = <Directory>[];
  for (final group in const <String>['plugins', 'examples/plugins']) {
    final groupDir = Directory('${root.path}/$group');
    if (!groupDir.existsSync()) continue;
    final entries =
        groupDir.listSync(followLinks: false).whereType<Directory>().toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    for (final dir in entries) {
      final name = _dirName(dir);
      if (name.startsWith('.')) continue;
      if (group == 'plugins' &&
          (name == 'denial_shell' || name == 'denial_shell_window_frames')) {
        continue;
      }
      standaloneDirs.add(dir);
    }
  }

  for (final dir in standaloneDirs) {
    final relDir = _normPath(dir.path).substring(_normPath(root.path).length + 1);
    final pubspec = File('${dir.path}/pubspec.yaml');
    if (!pubspec.existsSync()) {
      errors.add('Standalone plugin missing pubspec.yaml: $relDir');
      continue;
    }
    final rawPubspec = pubspec.readAsStringSync();
    final pubspecNoComments = _stripYamlComments(rawPubspec);
    if (!RegExp(
      r'^version:\s*0\.0\.0\s*$',
      multiLine: true,
    ).hasMatch(pubspecNoComments)) {
      errors.add(
        'Standalone plugin version must be pinned to 0.0.0: $relDir/pubspec.yaml',
      );
    }
    if (!RegExp(
      r'^denial_plugin:\s*$',
      multiLine: true,
    ).hasMatch(pubspecNoComments)) {
      errors.add(
        'Standalone plugin missing denial_plugin manifest section: $relDir/pubspec.yaml',
      );
    }
    if (!pubspecNoComments.contains(_shellNativeExtensionContract)) {
      errors.add(
        'Standalone plugin must declare ShellNativeExtension contract '
        '($_shellNativeExtensionContract): $relDir/pubspec.yaml',
      );
    }
    for (final dep in _forbiddenStandalonePluginDeps) {
      if (RegExp('^\\s*$dep:\\s*', multiLine: true).hasMatch(pubspecNoComments)) {
        errors.add(
          'Standalone plugin boundary violation: $relDir/pubspec.yaml must not depend on $dep (L1-L3 only).',
        );
      }
    }

    final pkgNameMatch = RegExp(
      r'^name:\s*([a-z0-9_]+)\s*$',
      multiLine: true,
    ).firstMatch(pubspecNoComments);
    final pkgName = pkgNameMatch?.group(1) ?? _dirName(dir);
    final isExample = examplePlugins.containsKey(pkgName);

    final libDir = Directory('${dir.path}/lib');
    var hasPluginMarker = false;
    for (final sub in const <String>['lib', 'test']) {
      final subDir = Directory('${dir.path}/$sub');
      if (!subDir.existsSync()) continue;
      for (final f in subDir.listSync(recursive: true, followLinks: false)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final rawSrc = f.readAsStringSync();
        final cleanSrc = _stripDartComments(rawSrc);
        if (sub == 'lib' &&
            cleanSrc.contains('@Plugin()') &&
            cleanSrc.contains('@Provides(')) {
          hasPluginMarker = true;
        }
        final relFile = _rel(root, f);
        for (final match in _dartImportRe.allMatches(cleanSrc)) {
          final targetPkg = match.group(1)!;
          final targetPath = match.group(2)!;
          if (targetPkg == pkgName) continue;
          if (_forbiddenStandalonePluginDeps.contains(targetPkg)) {
            errors.add(
              'Standalone plugin boundary violation: $relFile imports '
              'package:$targetPkg/$targetPath (L1-L3 only).',
            );
            continue;
          }
          final targetDir = packages[targetPkg];
          if (targetDir == null) continue;
          final targetRank = _resolveLayerRank(root, targetPkg, targetDir);
          if (targetRank != null && targetRank >= 4) {
            errors.add(
              'Standalone plugin boundary violation: $relFile imports '
              'package:$targetPkg/$targetPath (L$targetRank; L1-L3 only).',
            );
          }
          if (isExample && targetPath.startsWith('src/')) {
            errors.add(
              'Encapsulation violation: $relFile imports internal '
              'package:$targetPkg/$targetPath.',
            );
          }
        }
      }
    }
    if (!libDir.existsSync() || !hasPluginMarker) {
      errors.add(
        'Standalone plugin missing @Plugin() + @Provides(...) entrypoint: $relDir/lib/',
      );
    }
  }
}

void _checkOrphanSrcFiles(
  Directory root,
  Map<String, Directory> packages,
  List<String> warnings,
) {
  for (final entry in packages.entries) {
    final pkgDir = entry.value;
    final libDir = Directory('${pkgDir.path}/lib');
    if (!libDir.existsSync()) continue;

    final allDart = <File>[
      for (final e in libDir.listSync(recursive: true, followLinks: false))
        if (e is File && e.path.endsWith('.dart')) e,
    ];
    final referenced = <String>{};

    for (final f in allDart) {
      final content = f.readAsStringSync();
      final dirPath = f.parent.path;
      for (final m in _relativeImportRe.allMatches(content)) {
        final target = m.group(1)!;
        if (target.startsWith('dart:') || target.startsWith('package:')) {
          continue;
        }
        final resolved = Uri.file('$dirPath/$target')
            .normalizePath()
            .toFilePath();
        referenced.add(resolved);
      }
    }
    final testDir = Directory('${pkgDir.path}/test');
    if (testDir.existsSync()) {
      for (final e in testDir.listSync(recursive: true, followLinks: false)) {
        if (e is! File || !e.path.endsWith('.dart')) continue;
        final content = e.readAsStringSync();
        for (final m in _dartImportRe.allMatches(content)) {
          if (m.group(1) == entry.key) {
            final resolved = Uri.file('${libDir.path}/${m.group(2)!}')
                .normalizePath()
                .toFilePath();
            referenced.add(resolved);
          }
        }
      }
    }

    for (final f in allDart) {
      final relToLib = f.path.substring('${libDir.path}/'.length);
      if (!relToLib.startsWith('src/')) continue;
      final content = f.readAsStringSync();
      if (_partOfRe.hasMatch(content)) continue;
      if (!referenced.contains(Uri.file(f.path).normalizePath().toFilePath())) {
        warnings.add('Unreferenced internal file: ${_rel(root, f)}');
      }
    }
  }
}

bool _isDartIdentChar(int codeUnit) =>
    (codeUnit >= 48 && codeUnit <= 57) ||
    (codeUnit >= 65 && codeUnit <= 90) ||
    (codeUnit >= 97 && codeUnit <= 122) ||
    codeUnit == 95 ||
    codeUnit == 36;

bool _isDartIdentStart(int codeUnit) =>
    (codeUnit >= 65 && codeUnit <= 90) ||
    (codeUnit >= 97 && codeUnit <= 122) ||
    codeUnit == 95 ||
    codeUnit == 36;

/// Returns [source] with all `//` comments, nested `/* ... */` block comments,
/// and string literals (including raw strings, triple-quoted strings, and
/// nested `${...}` interpolations) replaced by spaces while preserving every
/// `\n` so 1-based line numbers remain exact.
String _blankDartCommentsAndStrings(String source) {
  final out = StringBuffer();
  var i = 0;
  final n = source.length;

  void writeSpace(String ch) {
    out.write(ch == '\n' ? '\n' : ' ');
  }

  bool isRawStringAt(int idx) {
    if (idx + 1 >= n) return false;
    final ch = source[idx];
    final next = source[idx + 1];
    if (ch != 'r' || (next != "'" && next != '"')) return false;
    return idx == 0 || !_isDartIdentChar(source.codeUnitAt(idx - 1));
  }

  void skipLineComment() {
    while (i < n && source[i] != '\n') {
      out.write(' ');
      i++;
    }
    if (i < n && source[i] == '\n') {
      out.write('\n');
      i++;
    }
  }

  void skipBlockComment() {
    writeSpace(source[i++]);
    writeSpace(source[i++]);
    var depth = 1;
    while (i < n && depth > 0) {
      if (i + 1 < n && source[i] == '/' && source[i + 1] == '*') {
        writeSpace(source[i++]);
        writeSpace(source[i++]);
        depth++;
        continue;
      }
      if (i + 1 < n && source[i] == '*' && source[i + 1] == '/') {
        writeSpace(source[i++]);
        writeSpace(source[i++]);
        depth--;
        continue;
      }
      writeSpace(source[i++]);
    }
  }

  late void Function() scanString;

  void scanInterpolation() {
    var depth = 1;
    while (i < n && depth > 0) {
      final ch = source[i];
      final next = i + 1 < n ? source[i + 1] : '';
      if (isRawStringAt(i) || ch == "'" || ch == '"') {
        scanString();
        continue;
      }
      if (ch == '/' && next == '/') {
        skipLineComment();
        continue;
      }
      if (ch == '/' && next == '*') {
        skipBlockComment();
        continue;
      }
      if (ch == '{') {
        depth++;
      } else if (ch == '}') {
        depth--;
      }
      writeSpace(source[i++]);
    }
  }

  scanString = () {
    final isRaw = isRawStringAt(i);
    if (isRaw) {
      writeSpace(source[i++]);
    }
    final quote = source[i];
    final isTriple =
        i + 2 < n && source[i + 1] == quote && source[i + 2] == quote;
    final delimLen = isTriple ? 3 : 1;
    for (var k = 0; k < delimLen; k++) {
      writeSpace(source[i++]);
    }
    while (i < n) {
      final c = source[i];
      if (!isRaw && c == r'\' && i + 1 < n) {
        writeSpace(c);
        writeSpace(source[i + 1]);
        i += 2;
        continue;
      }
      if (!isRaw && c == r'$' && i + 1 < n && source[i + 1] == '{') {
        writeSpace(source[i++]);
        writeSpace(source[i++]);
        scanInterpolation();
        continue;
      }
      if (isTriple) {
        if (i + 2 < n &&
            source[i] == quote &&
            source[i + 1] == quote &&
            source[i + 2] == quote) {
          for (var k = 0; k < 3; k++) {
            writeSpace(source[i++]);
          }
          break;
        }
      } else {
        if (c == quote) {
          writeSpace(source[i++]);
          break;
        }
        if (c == '\n') {
          writeSpace(source[i++]);
          break;
        }
      }
      writeSpace(source[i++]);
    }
  };

  while (i < n) {
    final ch = source[i];
    final next = i + 1 < n ? source[i + 1] : '';
    if (isRawStringAt(i) || ch == "'" || ch == '"') {
      scanString();
      continue;
    }
    if (ch == '/' && next == '/') {
      skipLineComment();
      continue;
    }
    if (ch == '/' && next == '*') {
      skipBlockComment();
      continue;
    }
    out.write(ch);
    i++;
  }
  return out.toString();
}

typedef _ClassMetric = ({String name, int lines});
typedef _BuildMetric = ({String className, int lines});

({List<_ClassMetric> classes, List<_BuildMetric> builds})
_scanClassAndBuildMetrics(String source) {
  final code = _blankDartCommentsAndStrings(source);
  final n = code.length;
  final classes = <_ClassMetric>[];
  final builds = <_BuildMetric>[];

  var i = 0;
  var line = 1;
  var braceDepth = 0;
  var parenDepth = 0;
  var bracketDepth = 0;

  String? pendingClassName;
  var pendingClassLine = 0;

  String? activeClassName;
  var activeClassStartLine = 0;
  var activeClassBodyDepth = 0;

  int? pendingBuildLine;
  var pendingBuildTriggerIdx = -1;
  var pendingBuildIsArrow = false;

  int? activeBuildStartLine;
  int? activeBuildBodyDepth;
  var activeBuildIsArrow = false;

  var prevTok = '';

  const nonMethodPrevTokens = <String>{
    '.',
    '..',
    '?.',
    '=',
    '=>',
    'get',
    'set',
    'operator',
    'return',
    ':',
    ',',
    '(',
    '[',
  };

  bool isWs(int codeUnit) =>
      codeUnit == 32 || codeUnit == 9 || codeUnit == 13 || codeUnit == 10;

  (int idx, int nextLine) skipWs(int start, int curLine) {
    var idx = start;
    var ln = curLine;
    while (idx < n && isWs(code.codeUnitAt(idx))) {
      if (code.codeUnitAt(idx) == 10) ln++;
      idx++;
    }
    return (idx, ln);
  }

  while (i < n) {
    final cu = code.codeUnitAt(i);
    if (cu == 10 /* \n */ ) {
      line++;
      i++;
      continue;
    }
    if (cu == 32 || cu == 9 || cu == 13) {
      i++;
      continue;
    }

    if (i == pendingBuildTriggerIdx) {
      pendingBuildTriggerIdx = -1;
      if (pendingBuildIsArrow &&
          activeClassName != null &&
          i + 1 < n &&
          code[i] == '=' &&
          code[i + 1] == '>') {
        activeBuildStartLine = pendingBuildLine;
        activeBuildBodyDepth = activeClassBodyDepth;
        activeBuildIsArrow = true;
        pendingBuildLine = null;
        pendingBuildIsArrow = false;
        prevTok = '=>';
        i += 2;
        continue;
      } else if (!pendingBuildIsArrow &&
          activeClassName != null &&
          code[i] == '{') {
        activeBuildStartLine = pendingBuildLine;
        activeBuildBodyDepth = activeClassBodyDepth + 1;
        activeBuildIsArrow = false;
        pendingBuildLine = null;
        braceDepth++;
        prevTok = '{';
        i++;
        continue;
      }
      pendingBuildLine = null;
      pendingBuildIsArrow = false;
    }

    if (_isDartIdentStart(cu)) {
      final tokLine = line;
      var j = i + 1;
      while (j < n && _isDartIdentChar(code.codeUnitAt(j))) {
        j++;
      }
      final tok = code.substring(i, j);

      if (tok == 'class' &&
          braceDepth == 0 &&
          parenDepth == 0 &&
          bracketDepth == 0) {
        final (k, nextLine) = skipWs(j, line);
        if (k < n && _isDartIdentStart(code.codeUnitAt(k))) {
          var m = k + 1;
          while (m < n && _isDartIdentChar(code.codeUnitAt(m))) {
            m++;
          }
          pendingClassName = code.substring(k, m);
          pendingClassLine = tokLine;
          prevTok = pendingClassName;
          i = m;
          line = nextLine;
          continue;
        }
      }

      if (tok == 'build' &&
          activeClassName != null &&
          braceDepth == activeClassBodyDepth &&
          parenDepth == 0 &&
          bracketDepth == 0 &&
          !nonMethodPrevTokens.contains(prevTok)) {
        final (k, _) = skipWs(j, line);
        if (k < n && code[k] == '(') {
          var p = 1;
          var q = k + 1;
          while (q < n && p > 0) {
            final qCh = code[q];
            if (qCh == '(') {
              p++;
            } else if (qCh == ')') {
              p--;
            }
            q++;
          }
          if (p == 0) {
            final (q2, _) = skipWs(q, line);
            if (q2 < n && code[q2] == '{') {
              pendingBuildLine = tokLine;
              pendingBuildTriggerIdx = q2;
              pendingBuildIsArrow = false;
            } else if (q2 + 1 < n && code[q2] == '=' && code[q2 + 1] == '>') {
              pendingBuildLine = tokLine;
              pendingBuildTriggerIdx = q2;
              pendingBuildIsArrow = true;
            }
          }
        }
      }

      prevTok = tok;
      i = j;
      continue;
    }

    final ch = code[i];
    if (ch == '{') {
      if (braceDepth == 0 &&
          parenDepth == 0 &&
          bracketDepth == 0 &&
          pendingClassName != null) {
        activeClassName = pendingClassName;
        activeClassStartLine = pendingClassLine;
        activeClassBodyDepth = 1;
        pendingClassName = null;
      }
      braceDepth++;
      prevTok = '{';
      i++;
      continue;
    }
    if (ch == '}') {
      braceDepth--;
      final cls = activeClassName;
      if (activeBuildStartLine != null &&
          !activeBuildIsArrow &&
          activeBuildBodyDepth != null &&
          braceDepth < activeBuildBodyDepth &&
          cls != null) {
        builds.add((
          className: cls,
          lines: line - activeBuildStartLine + 1,
        ));
        activeBuildStartLine = null;
        activeBuildBodyDepth = null;
      }
      if (cls != null && braceDepth < activeClassBodyDepth) {
        classes.add((
          name: cls,
          lines: line - activeClassStartLine + 1,
        ));
        activeClassName = null;
        activeBuildStartLine = null;
        activeBuildBodyDepth = null;
        activeBuildIsArrow = false;
      }
      prevTok = '}';
      i++;
      continue;
    }
    if (ch == ';') {
      if (braceDepth == 0 && parenDepth == 0 && bracketDepth == 0) {
        pendingClassName = null;
      }
      final cls = activeClassName;
      if (activeBuildStartLine != null &&
          activeBuildIsArrow &&
          activeBuildBodyDepth != null &&
          braceDepth == activeBuildBodyDepth &&
          parenDepth == 0 &&
          bracketDepth == 0 &&
          cls != null) {
        builds.add((
          className: cls,
          lines: line - activeBuildStartLine + 1,
        ));
        activeBuildStartLine = null;
        activeBuildBodyDepth = null;
        activeBuildIsArrow = false;
      }
      prevTok = ';';
      i++;
      continue;
    }
    if (ch == '(') {
      parenDepth++;
      prevTok = '(';
      i++;
      continue;
    }
    if (ch == ')') {
      parenDepth--;
      prevTok = ')';
      i++;
      continue;
    }
    if (ch == '[') {
      bracketDepth++;
      prevTok = '[';
      i++;
      continue;
    }
    if (ch == ']') {
      bracketDepth--;
      prevTok = ']';
      i++;
      continue;
    }
    if (i + 1 < n) {
      final two = code.substring(i, i + 2);
      if (two == '=>' || two == '?.' || two == '..') {
        prevTok = two;
        i += 2;
        continue;
      }
    }
    prevTok = ch;
    i++;
  }

  return (classes: classes, builds: builds);
}

void _checkFileSizes(
  Directory root,
  Map<String, Directory> packages,
  List<String> warnings,
) {
  const fileThreshold = 2000;
  const classThreshold = 1000;
  const buildThreshold = 300;
  var oversizedFiles = 0;
  var oversizedClasses = 0;
  var oversizedBuilds = 0;
  for (final pkgDir in packages.values) {
    final libDir = Directory('${pkgDir.path}/lib');
    if (!libDir.existsSync()) continue;
    final files = libDir
        .listSync(recursive: true, followLinks: false)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final file in files) {
      final relPath = _rel(root, file);
      if (_fileSizeExemptRelativePaths.contains(relPath)) continue;
      final lines = file.readAsLinesSync().length;
      if (lines > fileThreshold) {
        oversizedFiles++;
        warnings.add(
          'Oversized file ($lines LOC > $fileThreshold): $relPath',
        );
      }
      final metrics = _scanClassAndBuildMetrics(file.readAsStringSync());
      for (final cls in metrics.classes) {
        if (cls.lines > classThreshold) {
          oversizedClasses++;
          warnings.add(
            'Oversized class (${cls.lines} LOC > $classThreshold): '
            '$relPath::${cls.name}',
          );
        }
      }
      for (final b in metrics.builds) {
        if (b.lines > buildThreshold) {
          oversizedBuilds++;
          warnings.add(
            'Oversized build() (${b.lines} LOC > $buildThreshold): '
            '$relPath::${b.className}.build',
          );
        }
      }
    }
  }
  if (oversizedFiles > 0 || oversizedClasses > 0 || oversizedBuilds > 0) {
    stdout.writeln(
      'Tech-debt metric: $oversizedFiles files > $fileThreshold LOC, '
      '$oversizedClasses classes > $classThreshold LOC, '
      '$oversizedBuilds build() > $buildThreshold LOC.',
    );
  }
}
