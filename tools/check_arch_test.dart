// Non-vacuous verification test for `tools/check_arch.dart`.
// Builds an isolated synthetic repository in a temporary directory and asserts
// that EVERY rule enforced by `tools/check_arch.dart` passes when clean and
// exits non-zero when violated.
import 'dart:io';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('check_arch_test failed: $message');
  }
}

void _write(Directory root, String rel, String content) {
  final file = File('${root.path}/$rel');
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(content);
}

void _createCleanFixture(Directory root) {
  _write(root, 'plugins.yaml', 'schema: 1\n');
  _write(
    root,
    'ARCHITECTURE.md',
    'denial_design denial_services denial_module_engine '
        'denial_studio_ui denial_topbar_ui denial_dock_ui denial_shell\n',
  );
  _write(
    root,
    'packages/denial_design/pubspec.yaml',
    'name: denial_design\nversion: 0.0.0\n',
  );
  _write(
    root,
    'packages/denial_design/lib/a.dart',
    "String ok() => 'Song \u00B7 Artist';\nRegExp re() => RegExp(r'[|\u00B7]');\n",
  );
  _write(
    root,
    'packages/denial_services/pubspec.yaml',
    'name: denial_services\nversion: 0.0.0\n',
  );
  _write(
    root,
    'packages/denial_services/lib/detached_run.dart',
    'void run() {}\n',
  );
  _write(
    root,
    'packages/denial_module_engine/pubspec.yaml',
    'name: denial_module_engine\nversion: 0.0.0\n',
  );
  _write(
    root,
    'packages/denial_module_engine/lib/engine.dart',
    'int e() => 2;\n',
  );
  _write(
    root,
    'packages/denial_module_engine/lib/preset_popover_packs.dart',
    'const x = KitShellArchetype.macos;\n',
  );
  _write(
    root,
    'packages/denial_module_engine/test/engine_test.dart',
    "import 'package:denial_module_engine/engine.dart';\nvoid main() {}\n",
  );
  _write(
    root,
    'packages/denial_studio_ui/pubspec.yaml',
    'name: denial_studio_ui\nversion: 0.0.0\n',
  );
  _write(
    root,
    'packages/denial_topbar_ui/pubspec.yaml',
    'name: denial_topbar_ui\nversion: 0.0.0\n',
  );
  _write(
    root,
    'packages/denial_dock_ui/pubspec.yaml',
    'name: denial_dock_ui\nversion: 0.0.0\n',
  );
  _write(
    root,
    'plugins/denial_shell/pubspec.yaml',
    'name: denial_shell\nversion: 0.0.0\n',
  );
  _write(root, 'plugins/denial_shell/lib/shell.dart', 'void s() {}\n');
}

ProcessResult _runGuard(Directory fixtureRoot, File guardScript) =>
    Process.runSync(Platform.resolvedExecutable, <String>[
      guardScript.absolute.path,
    ], workingDirectory: fixtureRoot.path);

void _assertFailsWith(
  File guardScript,
  String name,
  String expectedSubstring,
  void Function(Directory root) mutate,
) {
  final tmp = Directory.systemTemp.createTempSync('check_arch_fault_');
  try {
    _createCleanFixture(tmp);
    mutate(tmp);
    final res = _runGuard(tmp, guardScript);
    _expect(
      res.exitCode != 0,
      '[$name] must exit non-zero on deliberate violation (got exitCode=${res.exitCode})',
    );
    final combined = '${res.stdout}\n${res.stderr}';
    _expect(
      combined.contains(expectedSubstring),
      '[$name] expected "$expectedSubstring" in output, got:\n$combined',
    );
  } finally {
    tmp.deleteSync(recursive: true);
  }
}

void main() {
  final guardScript = File('tools/check_arch.dart');
  if (!guardScript.existsSync()) {
    throw StateError('Run from repo root: dart tools/check_arch_test.dart');
  }

  // 1. Clean synthetic repo must pass with exit 0.
  final clean = Directory.systemTemp.createTempSync('check_arch_clean_');
  try {
    _createCleanFixture(clean);
    final res = _runGuard(clean, guardScript);
    _expect(
      res.exitCode == 0,
      'Clean synthetic repo should pass check_arch.dart, got:\n${res.stdout}\n${res.stderr}',
    );
  } finally {
    clean.deleteSync(recursive: true);
  }

  // 2. Every guard check must FAIL on deliberate fault injection (non-vacuous).
  _assertFailsWith(guardScript, 'AppleDouble junk', 'OS junk/AppleDouble', (r) {
    _write(r, 'packages/denial_design/._foo.dart', 'junk');
  });

  _assertFailsWith(guardScript, 'Privacy leak', 'Privacy leak', (r) {
    final fakeLeak =
        '/Us'
        'ers/alice/x';
    _write(r, 'packages/denial_design/lib/a.dart', "const p = '$fakeLeak';\n");
  });

  _assertFailsWith(guardScript, 'Retired path', 'Retired remnant', (r) {
    _write(r, 'packages/denial_shell_kit/lib/old.dart', '// legacy\n');
  });

  _assertFailsWith(guardScript, 'Pubspec version pin', 'version: 0.0.0', (r) {
    _write(
      r,
      'packages/denial_design/pubspec.yaml',
      'name: denial_design\nversion: 1.2.3\n',
    );
  });

  _assertFailsWith(guardScript, 'Layer inversion', 'Layer violation', (r) {
    _write(
      r,
      'packages/denial_design/lib/bad.dart',
      "import 'package:denial_topbar_ui/ui.dart';\n",
    );
  });

  _assertFailsWith(
    guardScript,
    'Cross-pkg src import',
    'Encapsulation violation',
    (r) {
      _write(
        r,
        'packages/denial_topbar_ui/lib/ui.dart',
        "import 'package:denial_design/src/internal.dart';\n",
      );
    },
  );

  _assertFailsWith(guardScript, 'Raw Process call', 'Subprocess violation', (
    r,
  ) {
    _write(
      r,
      'packages/denial_studio_ui/lib/bad.dart',
      "import 'dart:io';\nvoid f() { Process.runSync('ls', []); }\n",
    );
  });

  _assertFailsWith(
    guardScript,
    'ImageFilterConfig.compose ban',
    'Stagecraft redline',
    (r) {
      _write(
        r,
        'packages/denial_design/lib/bad_glass.dart',
        'final x = ImageFilterConfig.compose(outer: a, inner: b);\n',
      );
    },
  );

  _assertFailsWith(
    guardScript,
    'BackdropFilter inside Opacity',
    'BackdropFilter safety violation',
    (r) {
      _write(
        r,
        'packages/denial_topbar_ui/lib/bad_bf.dart',
        'Widget b() => Opacity(\n  opacity: 0.5,\n  child: BackdropFilter.grouped(child: child),\n);\n',
      );
    },
  );

  _assertFailsWith(
    guardScript,
    'ref.read in dispose()',
    'Dispose safety violation',
    (r) {
      _write(
        r,
        'packages/denial_studio_ui/lib/bad_disp.dart',
        'class S { void dispose() { ref.read(x); } }\n',
      );
    },
  );

  _assertFailsWith(
    guardScript,
    'Lazy late final ref.read',
    'Lazy ref.read violation',
    (r) {
      _write(
        r,
        'packages/denial_topbar_ui/lib/bad_late.dart',
        'class S { late final _b = ref.read(p); }\n',
      );
    },
  );

  _assertFailsWith(
    guardScript,
    'Conditional Transform.scale',
    'Widget tree stability violation',
    (r) {
      _write(
        r,
        'packages/denial_dock_ui/lib/bad_scale.dart',
        'Widget w(double scale) => scale == 1.0 ? child : Transform.scale(scale: scale, child: child);\n',
      );
    },
  );

  _assertFailsWith(
    guardScript,
    'Pure-Dart transitive Flutter import',
    'Pure-Dart test violation',
    (r) {
      _write(
        r,
        'packages/denial_module_engine/lib/engine.dart',
        "import 'package:flutter/widgets.dart';\n",
      );
    },
  );

  _assertFailsWith(
    guardScript,
    'Vacuously empty tests',
    'vacuously passing suite',
    (r) {
      File('${r.path}/packages/denial_module_engine/test/engine_test.dart')
          .deleteSync();
    },
  );

  _assertFailsWith(
    guardScript,
    'Docs package sync',
    'ARCHITECTURE.md is missing',
    (r) {
      _write(r, 'ARCHITECTURE.md', 'minimal empty doc\n');
    },
  );

  _assertFailsWith(
    guardScript,
    'Middle dot in Markdown',
    'forbidden in Markdown',
    (r) {
      _write(r, 'README.md', 'Title \u00B7 Subtitle\n');
    },
  );

  _assertFailsWith(
    guardScript,
    'Middle dot in Dart comment',
    'forbidden in Dart comment',
    (r) {
      _write(
        r,
        'packages/denial_design/lib/bad_doc.dart',
        '// Header \u00B7 Note\nint x() => 1;\n',
      );
    },
  );

  _assertFailsWith(
    guardScript,
    'Retired dual-track bar_surface.dart',
    'Retired remnant',
    (r) {
      _write(
        r,
        'packages/denial_topbar_ui/lib/src/bar_surface.dart',
        '// legacy\n',
      );
    },
  );

  _assertFailsWith(
    guardScript,
    'Preset archetype branch in surface/',
    'Preset hardcoding violation',
    (r) {
      _write(
        r,
        'packages/denial_topbar_ui/lib/src/surface/bar_strip_surface.dart',
        'final g = KitShellArchetype.gnome;\n',
      );
    },
  );

  _assertFailsWith(
    guardScript,
    'Preset string branch in module engine',
    'Preset hardcoding violation',
    (r) {
      _write(
        r,
        'packages/denial_module_engine/lib/engine.dart',
        "bool f(String preset) => preset == 'mac';\n",
      );
    },
  );

  _assertFailsWith(
    guardScript,
    'Retired dual-track kit_host.dart',
    'Retired remnant',
    (r) {
      _write(
        r,
        'packages/denial_module_engine/lib/kit_host.dart',
        '// legacy\n',
      );
    },
  );

  stdout.writeln(
    'PASS: all 21 negative + 1 clean guard tests verified non-vacuous.',
  );
}
