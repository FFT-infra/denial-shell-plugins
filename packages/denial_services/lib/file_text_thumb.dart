import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'file_thumbs.dart' show dockThumbsRevision;

/// Pure-Dart, zero-subprocess text/code snippet cache for rendering macOS-style
/// mini document sheets inside Dock folder stacks and pinned files.
///
/// Lookups during `build()` ([snippet]) are strictly in-memory; file reads run
/// asynchronously via [request] and broadcast completion through
/// [dockThumbsRevision].
abstract final class DockTextThumb {
  static const int _maxBytes = 1536;
  static const int _maxLines = 10;
  static const int _maxLineChars = 42;
  static const int _maxCache = 256;

  static const Set<String> textExtensions = <String>{
    'txt',
    'md',
    'markdown',
    'json',
    'yaml',
    'yml',
    'toml',
    'ini',
    'conf',
    'cfg',
    'log',
    'csv',
    'xml',
    'html',
    'htm',
    'css',
    'js',
    'mjs',
    'ts',
    'tsx',
    'jsx',
    'dart',
    'py',
    'sh',
    'bash',
    'zsh',
    'fish',
    'c',
    'h',
    'cpp',
    'hpp',
    'rs',
    'go',
    'java',
    'kt',
    'swift',
    'sql',
    'ps1',
    'cmd',
    'bat',
    'patch',
    'diff',
    'cmake',
    'gradle',
    'mk',
    'nix',
    'zig',
    'lua',
    'rb',
    'php',
    'tex',
    'bib',
    'rst',
    'env',
    'proto',
    'graphql',
  };

  static final LinkedHashMap<String, String?> _cache =
      LinkedHashMap<String, String?>();
  static final Set<String> _inFlight = <String>{};

  static bool isTextExtension(String ext) =>
      textExtensions.contains(ext.trim().toLowerCase());

  static String _extOf(String path) {
    final slash = path.lastIndexOf('/');
    final name = slash >= 0 ? path.substring(slash + 1) : path;
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot >= name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  /// Cached printable text preview for [path], or `null` if unavailable.
  static String? snippet(String path) => _cache[path];

  /// Extracts a clean multi-line preview from raw [bytes], returning `null` if
  /// the content appears binary or empty.
  static String? extractSnippet(List<int> bytes) {
    if (bytes.isEmpty) return null;
    // Reject obvious binary files containing NUL bytes.
    final checkLen = bytes.length < 512 ? bytes.length : 512;
    for (var i = 0; i < checkLen; i++) {
      if (bytes[i] == 0) return null;
    }
    final text = utf8.decode(bytes, allowMalformed: true);
    final lines = <String>[];
    for (final raw in const LineSplitter().convert(text)) {
      final cleaned = raw.replaceAll('\t', '  ').trimRight();
      if (cleaned.trim().isEmpty && lines.isEmpty) continue;
      final clipped = cleaned.length > _maxLineChars
          ? cleaned.substring(0, _maxLineChars)
          : cleaned;
      lines.add(clipped);
      if (lines.length >= _maxLines) break;
    }
    if (lines.isEmpty) return null;
    return lines.join('\n');
  }

  /// Asynchronously loads text snippets for supported paths in [paths].
  static Future<void> request(Iterable<String> paths) async {
    var updated = false;
    for (final path in paths) {
      if (path.isEmpty || _cache.containsKey(path) || !_inFlight.add(path)) {
        continue;
      }
      if (!isTextExtension(_extOf(path))) {
        _inFlight.remove(path);
        continue;
      }
      try {
        final file = File(path);
        if (!await file.exists()) {
          _put(path, null);
          continue;
        }
        final raf = await file.open();
        List<int> bytes;
        try {
          bytes = await raf.read(_maxBytes);
        } finally {
          await raf.close();
        }
        final parsed = extractSnippet(bytes);
        _put(path, parsed);
        if (parsed != null) updated = true;
      } on FileSystemException {
        _put(path, null);
      } finally {
        _inFlight.remove(path);
      }
    }
    if (updated) dockThumbsRevision.notify();
  }

  static void _put(String path, String? value) {
    _cache.remove(path);
    _cache[path] = value;
    while (_cache.length > _maxCache) {
      _cache.remove(_cache.keys.first);
    }
  }
}
