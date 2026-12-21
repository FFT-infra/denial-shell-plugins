/// Asynchronous cached dynamic font loader for external desktop pack `fonts/`
/// directories (`.ttf` and `.otf`), ensuring zero synchronous disk I/O during
/// 120fps widget builds.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show FontLoader;

class KitModFontLoader {
  KitModFontLoader._();

  static final Set<String> _loadedKeys = <String>{};

  /// Loads every `.ttf` / `.otf` file in [fontsDir] into Flutter's font engine.
  ///
  /// The font family name is derived from the file stem unless explicitly
  /// mapped via [familyOverrides] (`filename -> familyName`). Already-loaded
  /// `(family, filePath)` pairs are skipped idempotently.
  static Future<List<String>> loadPackFonts(
    Directory fontsDir, {
    Map<String, String> familyOverrides = const <String, String>{},
  }) async {
    if (!await fontsDir.exists()) return const <String>[];
    final byFamily = <String, List<File>>{};
    await for (final entity in fontsDir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.isEmpty
          ? ''
          : entity.uri.pathSegments.last;
      final lower = name.toLowerCase();
      if (!lower.endsWith('.ttf') && !lower.endsWith('.otf')) continue;
      final stem = name.substring(0, name.lastIndexOf('.'));
      final family = (familyOverrides[name] ?? stem).trim();
      if (family.isEmpty) continue;
      final cacheKey = '$family::${entity.path}';
      if (_loadedKeys.contains(cacheKey)) continue;
      byFamily.putIfAbsent(family, () => <File>[]).add(entity);
    }

    final loadedFamilies = <String>[];
    for (final entry in byFamily.entries) {
      final loader = FontLoader(entry.key);
      for (final file in entry.value) {
        final bytes = await file.readAsBytes();
        loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
        _loadedKeys.add('${entry.key}::${file.path}');
      }
      await loader.load();
      loadedFamilies.add(entry.key);
    }
    return loadedFamilies;
  }
}
