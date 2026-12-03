// Automated architecture, hygiene, and zero-leak validator for this repository.
//
// Pure Dart (zero external dependencies). Run from repo root:
//   dart tools/check_arch.dart
//   dart tools/check_arch.dart --strict   (fails on oversized file warnings too)
import 'dart:io';

/// Strict package dependency layers (lower number = lower layer).
/// A package at layer N may only depend on packages at layer < N
/// (or same-layer peer ONLY when explicitly allowlisted during transition).
const Map<String, int> _layerRank = <String, int>{
  'denial_design': 1,
  'denial_services': 2,
  'denial_module_engine': 3,
  // Transitional package being dismantled into layers 1..4 (deleted in Step 5):
  'denial_shell_kit': 4,
  'denial_topbar_ui': 4,
  'denial_dock_ui': 4,
  'denial_panels_ui': 4,
  'denial_studio_ui': 4,
  'denial_shell': 5,
  // Transitional plugins being merged into denial_shell:
  'denial_topbar': 5,
  'denial_dock': 5,
};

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

/// Patterns that must NEVER appear in committed repository files.
/// Uses generic structural matchers so no local strings exist in this file.
final List<(String label, RegExp pattern)> _forbiddenLeakPatterns =
    <(String, RegExp)>[
      ('macOS absolute user path', RegExp(r'/Users/[A-Za-z0-9._-]+/')),
      ('macOS mounted volume path', RegExp(r'/Volumes/[A-Za-z0-9._-]+/')),
      ('Windows absolute user path', RegExp(r'[A-Za-z]:\\Users\\[A-Za-z0-9._-]+\\')),
      ('Private 198.18.x.x benchmark/proxy IP', RegExp(r'\b198\.18\.\d+\.\d+\b')),
      (
        'Tailscale CGNAT IP (100.64.0.0/10)',
        RegExp(r'\b100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.(?!0\.[12]\b)\d+\.\d+\b'),
      ),
      ('Hardcoded SSH target', RegExp(r'\bssh\s+-[a-zA-Z0-9= ]*\s+[a-z0-9._-]+@[a-z0-9._-]+')),
    ];

/// Files/symbols retired during refactoring; re-introducing them fails CI.
final List<String> _retiredRelativePaths = <String>[
  'packages/denial_shell_kit/lib/kit_custom_modules.dart',
  'plugins/denial_topbar/lib/src/panels/custom_bar_module.dart',
  'plugins/denial_dock/lib/src/dock_core_settings.dart',
  'plugins/denial_topbar/lib/src/panels/control_center_shells.dart',
  'plugins/denial_topbar/lib/src/panels/cc_shells',
  'plugins/denial_topbar/lib/src/panels/nc_shell_views.dart',
  'plugins/denial_topbar/lib/src/mod_atoms.dart',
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

  _checkPrivacyLeaks(repoRoot, errors);
  _checkRetiredPaths(repoRoot, errors);
  final packages = _discoverPackages(repoRoot);
  _checkLayerDependencies(repoRoot, packages, errors);
  _checkBackdropFilterSafety(repoRoot, packages, errors);
  _checkOrphanSrcFiles(repoRoot, packages, warnings);
  _checkFileSizes(repoRoot, packages, warnings);

  stdout.writeln('=== Denial Architecture Guard ===');
  stdout.writeln('Packages discovered (${packages.length}): '
      '${packages.keys.toList()..sort()}');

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
  for (final group in const <String>['packages', 'plugins']) {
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
  const skipDirs = <String>{
    '.git',
    '.dart_tool',
    'build',
    'assets',
    'LICENSES',
  };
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

String _rel(Directory root, File f) {
  final p = f.path;
  final prefix = '${root.path}/';
  return p.startsWith(prefix) ? p.substring(prefix.length) : p;
}

void _checkPrivacyLeaks(Directory root, List<String> errors) {
  for (final file in _iterRepoTextFiles(root)) {
    final relPath = _rel(root, file);
    // Do not flag regex definitions inside this validator itself.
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
          errors.add('Privacy leak (Linux absolute user path /home/$user/) in $relPath:${i + 1}');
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

void _checkLayerDependencies(
  Directory root,
  Map<String, Directory> packages,
  List<String> errors,
) {
  for (final entry in packages.entries) {
    final pkgName = entry.key;
    final pkgDir = entry.value;
    final pkgRank = _layerRank[pkgName];
    if (pkgRank == null) {
      errors.add('Package "$pkgName" is not registered in _layerRank.');
      continue;
    }

    final libDir = Directory('${pkgDir.path}/lib');
    if (!libDir.existsSync()) continue;

    for (final entity in libDir.listSync(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final content = entity.readAsStringSync();
      final relPath = _rel(root, entity);
      for (final match in _dartImportRe.allMatches(content)) {
        final targetPkg = match.group(1)!;
        final targetPath = match.group(2)!;
        if (!packages.containsKey(targetPkg)) continue;
        if (targetPkg == pkgName) continue;

        final targetRank = _layerRank[targetPkg]!;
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

void _checkBackdropFilterSafety(
  Directory root,
  Map<String, Directory> packages,
  List<String> errors,
) {
  // Flags direct single-expression wrappers: Opacity(..., child: BackdropFilter(...))
  // or FadeTransition(..., child: BackdropFilter(...)).
  final dangerousRe = RegExp(
    r'\b(?:Opacity|FadeTransition|ImageFiltered)\s*\([^;{]{0,240}\bBackdropFilter\s*\(',
    dotAll: true,
  );
  for (final pkgDir in packages.values) {
    final libDir = Directory('${pkgDir.path}/lib');
    if (!libDir.existsSync()) continue;
    for (final entity in libDir.listSync(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final content = entity.readAsStringSync();
      if (!content.contains('BackdropFilter')) continue;
      if (dangerousRe.hasMatch(content)) {
        errors.add(
          'Guard 7 violation: Opacity/FadeTransition/ImageFiltered directly '
          'wraps BackdropFilter in ${_rel(root, entity)}.',
        );
      }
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
        final resolved = Uri.file('$dirPath/$target').normalizePath().toFilePath();
        referenced.add(resolved);
      }
    }
    // Also count references from test/ so test-only helpers aren't falsely flagged.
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

void _checkFileSizes(
  Directory root,
  Map<String, Directory> packages,
  List<String> warnings,
) {
  const threshold = 1500;
  var oversizedCount = 0;
  for (final pkgDir in packages.values) {
    final libDir = Directory('${pkgDir.path}/lib');
    if (!libDir.existsSync()) continue;
    for (final entity in libDir.listSync(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final lines = entity.readAsLinesSync().length;
      if (lines > threshold) {
        oversizedCount++;
        warnings.add('Oversized file ($lines LOC > $threshold): ${_rel(root, entity)}');
      }
    }
  }
  if (oversizedCount > 0) {
    stdout.writeln('Tech-debt metric: $oversizedCount files exceed $threshold LOC.');
  }
}
