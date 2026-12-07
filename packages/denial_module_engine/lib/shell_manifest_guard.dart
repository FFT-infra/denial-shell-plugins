/// Pure-Dart anti-brick manifest loader and reachability guardrails for
/// `ShellManifest` v1.
///
/// Ensures malformed JSON, future incompatible `schemaVersion` values,
/// duplicate surface IDs, broken single surfaces, or zero-chrome outputs can
/// never lock out the desktop or silently overwrite the user's source file.
library;

import 'dart:convert';

import 'package:denial_design/kit_settings_blueprint.dart';

import 'kit_options.dart';
import 'mod_types.dart';
import 'shell_manifest_reservations.dart';
import 'shell_surface_manifest.dart';

/// Result of parsing a raw JSON manifest string through [ShellManifestGuard].
class ShellManifestParseResult {
  const ShellManifestParseResult({
    required this.manifest,
    this.usedFallback = false,
    this.shouldQuarantineSource = false,
    this.diagnostics = const <String>[],
    this.sourceSchemaVersion,
  });

  final ShellManifest? manifest;
  final bool usedFallback;
  final bool shouldQuarantineSource;
  final List<String> diagnostics;
  final int? sourceSchemaVersion;
}

/// Result of checking persistent chrome reachability on one output.
class ShellManifestReachabilityResult {
  const ShellManifestReachabilityResult({
    required this.outputName,
    required this.persistentSurfaceIds,
    required this.needsRescueBar,
  });

  final String outputName;
  final List<String> persistentSurfaceIds;
  final bool needsRescueBar;
}

/// Pure-Dart anti-brick validation and safe fallback utilities.
abstract final class ShellManifestGuard {
  static final RegExp _validManifestId = RegExp(r'^[a-z0-9._-]+$');

  /// Generates a non-destructive quarantine path for a broken user manifest
  /// file so the original content is preserved instead of overwritten.
  static String quarantinePath(String originalPath, int timestampMs) =>
      '$originalPath.broken.$timestampMs';

  /// Safely decodes [raw] into a [ShellManifest] v1 with 3-tier anti-brick
  /// protection:
  /// 1. Malformed JSON or unsupported `schemaVersion > kSupportedShellManifestSchemaVersion`
  ///    triggers fallback resolution and marks [shouldQuarantineSource].
  /// 2. Individual broken `ShellSurfaceSpec` entries or duplicate `surface.id`s
  ///    are skipped with diagnostics rather than aborting sibling surfaces.
  /// 3. Falls back to `fallbackManifestId` (default `'mac'`).
  static ShellManifestParseResult parseJsonString(
    String raw, {
    required ShellManifest? Function(String id) resolveFallback,
    String defaultFallbackId = 'mac',
  }) {
    final diagnostics = <String>[];
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (e) {
      diagnostics.add('Malformed manifest JSON: ${e.message}');
      return ShellManifestParseResult(
        manifest: resolveFallback(defaultFallbackId),
        usedFallback: true,
        shouldQuarantineSource: true,
        diagnostics: List<String>.unmodifiable(diagnostics),
      );
    }

    if (decoded is! Map) {
      diagnostics.add('Manifest root must be a JSON object');
      return ShellManifestParseResult(
        manifest: resolveFallback(defaultFallbackId),
        usedFallback: true,
        shouldQuarantineSource: true,
        diagnostics: List<String>.unmodifiable(diagnostics),
      );
    }

    final rawFallback = decoded['fallbackManifestId']?.toString().trim();
    final fallbackId = rawFallback != null && rawFallback.isNotEmpty
        ? rawFallback
        : defaultFallbackId;

    final rawVer = decoded['schemaVersion'] ?? decoded['version'];
    int schemaVersion;
    if (rawVer == null) {
      schemaVersion = kSupportedShellManifestSchemaVersion;
      diagnostics.add(
        'Missing schemaVersion; migrating with v$kSupportedShellManifestSchemaVersion defaults',
      );
    } else if (rawVer is num && rawVer.isFinite) {
      schemaVersion = rawVer.toInt();
    } else {
      diagnostics.add('Invalid non-numeric schemaVersion: $rawVer');
      return ShellManifestParseResult(
        manifest: resolveFallback(fallbackId) ?? resolveFallback(defaultFallbackId),
        usedFallback: true,
        shouldQuarantineSource: true,
        diagnostics: List<String>.unmodifiable(diagnostics),
      );
    }

    if (schemaVersion < 1 ||
        schemaVersion > kSupportedShellManifestSchemaVersion) {
      diagnostics.add(
        'Unsupported schemaVersion $schemaVersion '
        '(max supported: $kSupportedShellManifestSchemaVersion)',
      );
      return ShellManifestParseResult(
        manifest: resolveFallback(fallbackId) ?? resolveFallback(defaultFallbackId),
        usedFallback: true,
        shouldQuarantineSource: true,
        diagnostics: List<String>.unmodifiable(diagnostics),
        sourceSchemaVersion: schemaVersion,
      );
    }

    final rawId = decoded['id']?.toString().trim() ?? '';
    if (rawId.isEmpty) {
      diagnostics.add('Manifest id is missing or empty');
      return ShellManifestParseResult(
        manifest: resolveFallback(fallbackId) ?? resolveFallback(defaultFallbackId),
        usedFallback: true,
        shouldQuarantineSource: true,
        diagnostics: List<String>.unmodifiable(diagnostics),
        sourceSchemaVersion: schemaVersion,
      );
    }
    if (!_validManifestId.hasMatch(rawId)) {
      diagnostics.add(
        'Manifest id "$rawId" does not match ^[a-z0-9._-]+\$; loading anyway',
      );
    }

    // Per-surface fault isolation and duplicate `surface.id` deduplication.
    final validSurfaces = <ShellSurfaceSpec>[];
    final seenIds = <String>{};
    final rawSurfaces = decoded['surfaces'];
    if (rawSurfaces is List) {
      for (var i = 0; i < rawSurfaces.length; i++) {
        final item = rawSurfaces[i];
        final parsed = ShellSurfaceSpec.fromJson(item);
        if (parsed == null) {
          diagnostics.add('Skipped malformed surface entry at index $i');
          continue;
        }
        if (!seenIds.add(parsed.id)) {
          diagnostics.add(
            'Skipped duplicate surface id "${parsed.id}" at index $i',
          );
          continue;
        }
        validSurfaces.add(parsed);
      }
    } else if (rawSurfaces != null) {
      diagnostics.add('Manifest "surfaces" field is not a list; ignoring');
    }

    final appearance = decoded['appearance'] is Map
        ? Map<String, Object?>.unmodifiable(<String, Object?>{
            for (final e in (decoded['appearance'] as Map).entries)
              if (e.key is String) e.key as String: e.value,
          })
        : const <String, Object?>{};
    final defaults = decoded['defaults'] is Map
        ? Map<String, Object?>.unmodifiable(<String, Object?>{
            for (final e in (decoded['defaults'] as Map).entries)
              if (e.key is String) e.key as String: e.value,
          })
        : const <String, Object?>{};
    final extensions = decoded['extensions'] is Map
        ? Map<String, Object?>.unmodifiable(<String, Object?>{
            for (final e in (decoded['extensions'] as Map).entries)
              if (e.key is String) e.key as String: e.value,
          })
        : const <String, Object?>{};
    final sources = <KitModDataSource>[];
    if (decoded['dataSources'] is List) {
      for (final item in decoded['dataSources'] as List) {
        final parsed = KitModDataSource.fromJson(item);
        if (parsed != null) sources.add(parsed);
      }
    }
    final schema = <KitPartOption>[];
    if (decoded['settingsSchema'] is List) {
      for (final item in decoded['settingsSchema'] as List) {
        final parsed = KitPartOption.fromJson(item);
        if (parsed != null) schema.add(parsed);
      }
    }

    final manifest = ShellManifest(
      id: rawId,
      schemaVersion: schemaVersion,
      minEngineVersion: decoded['minEngineVersion']?.toString(),
      name: decoded['name']?.toString(),
      zhName: decoded['zhName']?.toString(),
      look: decoded['look']?.toString(),
      appearance: appearance,
      fallbackManifestId: fallbackId,
      screenCorners: ShellScreenCornersSpec.fromJson(decoded['screenCorners']),
      screenFrame: ShellScreenFrameSpec.fromJson(decoded['screenFrame']),
      defaults: defaults,
      dataSources: List<KitModDataSource>.unmodifiable(sources),
      settingsSchema: List<KitPartOption>.unmodifiable(schema),
      settingsBlueprint: ShellSettingsBlueprint.fromJson(
        decoded['settingsBlueprint'],
      ),
      surfaces: List<ShellSurfaceSpec>.unmodifiable(validSurfaces),
      extensions: extensions,
    );

    return ShellManifestParseResult(
      manifest: manifest,
      usedFallback: false,
      shouldQuarantineSource: false,
      diagnostics: List<String>.unmodifiable(diagnostics),
      sourceSchemaVersion: schemaVersion,
    );
  }

  /// Checks whether [output] has at least one enabled persistent interactive
  /// surface (`bar`, `dock`, or `island`). When none exists, sets
  /// [ShellManifestReachabilityResult.needsRescueBar] so the host can surface
  /// a read-only rescue bar and prevent desktop lock-out.
  static ShellManifestReachabilityResult checkOutputReachability({
    required ShellManifest manifest,
    required ShellOutputDescriptor output,
    int totalOutputCount = 1,
    ShellSurfaceRuntimeStore? runtime,
  }) {
    if (output.inputOnly) {
      return ShellManifestReachabilityResult(
        outputName: output.name,
        persistentSurfaceIds: const <String>[],
        needsRescueBar: false,
      );
    }
    final persistent = <String>[];
    for (final rawSurface in manifest.surfaces) {
      final s = rawSurface.resolvedForOutput(output.name);
      if (!s.enabled) continue;
      if (s.role != ShellSurfaceRole.bar &&
          s.role != ShellSurfaceRole.dock &&
          s.role != ShellSurfaceRole.island) {
        continue;
      }
      if (runtime != null && runtime.isHidden(output.name, s.id)) continue;
      if (!s.outputs.matches(
        outputName: output.name,
        isPrimary: output.isPrimary,
        isActive: output.isActive,
        inputOnly: output.inputOnly,
        totalOutputCount: totalOutputCount,
      )) {
        continue;
      }
      persistent.add(s.id);
    }
    return ShellManifestReachabilityResult(
      outputName: output.name,
      persistentSurfaceIds: List<String>.unmodifiable(persistent),
      needsRescueBar: persistent.isEmpty,
    );
  }
}
