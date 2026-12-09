/// Cross-architecture QuickJS-ng shared library locator for Linux x86_64 and
/// aarch64 (`libdenial_qjs.so`), supporting strict graceful degradation when
/// absent.
library;

import 'dart:ffi';
import 'dart:io';

import 'package:denial_design/kit_store.dart' show kitStore;

/// Result of probing candidate locations for `libdenial_qjs.so`.
class QjsLibraryProbeResult {
  const QjsLibraryProbeResult({
    required this.abiArch,
    required this.searchedPaths,
    this.libraryPath,
    this.diagnostic,
  });

  final String abiArch;
  final List<String> searchedPaths;
  final String? libraryPath;
  final String? diagnostic;

  bool get found => libraryPath != null && libraryPath!.isNotEmpty;
}

/// Locates `libdenial_qjs.so` in deterministic precedence order:
/// 1. Explicit env override (`DENIAL_SCRIPT_RUNTIME_LIB` / `DENIAL_QJS_LIB`)
/// 2. `<pluginRootDir>/libs/<arch>/libdenial_qjs.so` and `<pluginRootDir>/libs/libdenial_qjs.so`
/// 3. User data/lib dirs (`$XDG_DATA_HOME/denial/libs/...`, `$HOME/.local/...`)
/// 4. System dynamic linker & standard `/usr/local/lib`, `/usr/lib` paths
abstract final class QjsLibraryLocator {
  static String get libraryFileName =>
      Platform.isMacOS ? 'libdenial_qjs.dylib' : 'libdenial_qjs.so';

  /// Returns canonical CPU architecture folder tag matching `uname -m`.
  static String currentArchTag() {
    final abi = Abi.current();
    if (abi == Abi.linuxX64) return 'x86_64';
    if (abi == Abi.linuxArm64) return 'aarch64';
    if (abi == Abi.macosArm64) return 'arm64';
    if (abi == Abi.macosX64) return 'x86_64';
    return abi.toString();
  }

  /// Builds ordered candidate library paths without probing the filesystem.
  static List<String> candidatePaths({
    Map<String, String>? environment,
    Directory? pluginRootDir,
    String? archTag,
  }) {
    final env = environment ?? Platform.environment;
    final arch = archTag ?? currentArchTag();
    final out = <String>[];
    final seen = <String>{};

    void addCandidate(String? raw) {
      final path = raw?.trim() ?? '';
      if (path.isEmpty) return;
      if (seen.add(path)) out.add(path);
    }

    // 1. Environment variable overrides.
    addCandidate(env['DENIAL_SCRIPT_RUNTIME_LIB']);
    addCandidate(env['DENIAL_QJS_LIB']);

    // 2. Adjacent to kitStore.file (e.g. ~/.config/denial/plugins/libs/).
    final rootDir = pluginRootDir ?? kitStore.file?.parent;
    if (rootDir != null) {
      addCandidate('${rootDir.path}/libs/$arch/$libraryFileName');
      addCandidate('${rootDir.path}/libs/$libraryFileName');
    }

    // 3. User data / library directories.
    final xdgData = env['XDG_DATA_HOME']?.trim();
    final home = env['HOME']?.trim();
    if (xdgData != null && xdgData.startsWith('/')) {
      addCandidate('$xdgData/denial/libs/$arch/$libraryFileName');
      addCandidate('$xdgData/denial/libs/$libraryFileName');
    }
    if (home != null && home.startsWith('/')) {
      addCandidate('$home/.local/share/denial/libs/$arch/$libraryFileName');
      addCandidate('$home/.local/share/denial/libs/$libraryFileName');
      addCandidate('$home/.local/lib/$arch/$libraryFileName');
      addCandidate('$home/.local/lib/$libraryFileName');
    }

    // 4. Standard system library paths & linker fallback.
    addCandidate('/usr/local/lib/$arch/$libraryFileName');
    addCandidate('/usr/local/lib/$libraryFileName');
    addCandidate('/usr/lib/$arch-linux-gnu/$libraryFileName');
    addCandidate('/usr/lib/$libraryFileName');
    addCandidate(libraryFileName);

    return List<String>.unmodifiable(out);
  }

  /// Probes candidate paths and returns the first loadable `libdenial_qjs.so`,
  /// or a structured non-throwing diagnostic when absent.
  static QjsLibraryProbeResult locate({
    Map<String, String>? environment,
    Directory? pluginRootDir,
    String? archTag,
    bool verifyDynamicOpen = true,
  }) {
    final env = environment ?? Platform.environment;
    final arch = archTag ?? currentArchTag();
    final explicitOverride =
        (env['DENIAL_SCRIPT_RUNTIME_LIB'] ?? env['DENIAL_QJS_LIB'] ?? '')
            .trim();
    final candidates = candidatePaths(
      environment: env,
      pluginRootDir: pluginRootDir,
      archTag: arch,
    );
    final errors = <String>[];

    // If caller set DENIAL_SCRIPT_RUNTIME_LIB="" explicitly to a non-existent
    // sentinel path in tests, do not fall through to system libs when explicit
    // path was given and missing.
    final pathsToCheck = explicitOverride.isNotEmpty
        ? <String>[explicitOverride]
        : candidates;

    for (final path in pathsToCheck) {
      final isBareName = !path.contains('/');
      if (!isBareName && !File(path).existsSync()) {
        continue;
      }
      if (!verifyDynamicOpen) {
        return QjsLibraryProbeResult(
          abiArch: arch,
          searchedPaths: pathsToCheck,
          libraryPath: path,
        );
      }
      try {
        DynamicLibrary.open(path);
        return QjsLibraryProbeResult(
          abiArch: arch,
          searchedPaths: pathsToCheck,
          libraryPath: path,
        );
      } on Object catch (err) {
        errors.add('$path ($err)');
      }
    }

    final installHint = (pluginRootDir ?? kitStore.file?.parent)?.path;
    final targetDir = installHint != null
        ? '$installHint/libs/$libraryFileName'
        : 'libs/$libraryFileName';
    final diag = errors.isNotEmpty
        ? 'Failed opening $libraryFileName for $arch: ${errors.join('; ')}'
        : '$libraryFileName not found for $arch (run tools/build_qjs.sh to install $targetDir)';
    return QjsLibraryProbeResult(
      abiArch: arch,
      searchedPaths: pathsToCheck,
      diagnostic: diag,
    );
  }
}
