import 'dart:io' show Platform;

import 'package:denial_shell_kit/detached_run.dart';

/// Native system file and folder picker for pinning arbitrary directories or
/// files onto the Dock without manually typing paths.
///
/// Probes standard desktop dialog providers (`zenity`, `kdialog`, `qarma`,
/// `yad`) in order and returns the chosen absolute path, or `null` if the user
/// cancelled or no dialog tool is available.
abstract final class DockFilePicker {
  static Future<String?>? _cachedBinary;

  /// Resolves the first available native dialog executable on `PATH`, or
  /// `null` if none is installed.
  static Future<String?> findProvider() => _cachedBinary ??= _probeProvider();

  static Future<String?> _probeProvider() async {
    for (final bin in const <String>['zenity', 'kdialog', 'qarma', 'yad']) {
      final result = await runDetached(
        'which',
        <String>[bin],
        timeout: const Duration(seconds: 2),
      );
      if (result.exitCode == 0 && result.stdout.trim().isNotEmpty) {
        return bin;
      }
    }
    return null;
  }

  /// Opens a native folder selection dialog and returns the selected directory
  /// path, or `null` if cancelled / unavailable.
  static Future<String?> pickFolder({
    required bool chinese,
    String? initialDirectory,
  }) => _pick(
    directory: true,
    title: chinese ? '选择要添加到程序坞的文件夹' : 'Choose Folder to Add to Dock',
    initialDirectory: initialDirectory,
  );

  /// Opens a native file selection dialog and returns the selected file path,
  /// or `null` if cancelled / unavailable.
  static Future<String?> pickFile({
    required bool chinese,
    String? initialDirectory,
  }) => _pick(
    directory: false,
    title: chinese ? '选择要添加到程序坞的文件' : 'Choose File to Add to Dock',
    initialDirectory: initialDirectory,
  );

  static Future<String?> _pick({
    required bool directory,
    required String title,
    String? initialDirectory,
  }) async {
    final bin = await findProvider();
    if (bin == null) return null;
    final start = _normalizedStart(initialDirectory);
    final args = switch (bin) {
      'kdialog' => <String>[
        directory ? '--getexistingdirectory' : '--getopenfilename',
        start,
        '--title',
        title,
      ],
      'yad' => <String>[
        '--file',
        if (directory) '--directory',
        '--title=$title',
        '--filename=$start/',
      ],
      // zenity and qarma share the same CLI flags.
      _ => <String>[
        '--file-selection',
        if (directory) '--directory',
        '--title=$title',
        '--filename=$start/',
      ],
    };
    final result = await runDetached(bin, args);
    if (result.exitCode != 0) return null;
    final picked = result.stdout.trim();
    return picked.isEmpty ? null : picked;
  }

  static String _normalizedStart(String? initialDirectory) {
    final candidate = (initialDirectory ?? Platform.environment['HOME'] ?? '/')
        .trim();
    if (candidate.isEmpty) return '/';
    return candidate.endsWith('/') && candidate.length > 1
        ? candidate.substring(0, candidate.length - 1)
        : candidate;
  }

  /// Derives a clean Dock tooltip label from an absolute file or folder path.
  static String displayLabel(String path) {
    var trimmed = path.trim();
    while (trimmed.length > 1 && trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (trimmed.isEmpty || trimmed == '/') return '/';
    final slash = trimmed.lastIndexOf('/');
    return slash >= 0 ? trimmed.substring(slash + 1) : trimmed;
  }
}
