import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';

/// Applies ephemeral `look`, `appearance`, and `defaults` overrides when a
/// custom or JS `mode: "shell"` [ShellManifest] becomes active, without
/// mutating persisted user look settings, and restores cleanly when deactivated.
class ShellManifestAppearanceSync {
  String? _appliedSignature;
  bool _hasTransientOverride = false;

  void syncForManifest(ShellManifest? manifest, {required bool isOverrideActive}) {
    if (!isOverrideActive || manifest == null) {
      restore();
      return;
    }
    final sig = '${manifest.id}|${manifest.look}|${manifest.appearance}|${manifest.defaults}';
    if (sig == _appliedSignature) return;

    final hasLook = manifest.look != null && manifest.look!.trim().isNotEmpty;
    final hasApp = manifest.appearance.isNotEmpty;
    final hasDef = manifest.defaults.isNotEmpty;
    if (!hasLook && !hasApp && !hasDef) {
      restore();
      return;
    }

    final baseStyle = KitStyle.byId(hasLook ? manifest.look!.trim() : kitStyle.chosen);
    final stored = Map<String, Object?>.of(baseStyle.look.toStored());
    stored['id'] = 'script_override_${manifest.id}';
    stored['base'] = baseStyle.id;

    final app = manifest.appearance;
    final defs = manifest.defaults;

    final rawAccent = app['accentHex'] ?? app['accent'] ?? defs['accentHex'] ?? defs['accent'];
    if (rawAccent is String && rawAccent.trim().isNotEmpty) {
      stored['accent'] = rawAccent.trim();
    } else if (rawAccent is int) {
      final hex = (rawAccent & 0x00ffffff).toRadixString(16).padLeft(6, '0');
      stored['accent'] = '#$hex';
    }

    final rawDark = app['dark'] ?? defs['dark'];
    final rawBright = app['brightness'] ?? app['appearance'] ?? defs['brightness'];
    if (rawDark is bool) {
      stored['appearance'] = rawDark ? 'dark' : 'light';
    } else if (rawBright is String && rawBright.trim().isNotEmpty) {
      stored['appearance'] = rawBright.trim();
    }

    final rawSurfaceMode = app['surfaceMode'] ?? defs['surfaceMode'];
    if (rawSurfaceMode is String && rawSurfaceMode.trim().isNotEmpty) {
      stored['surfaceMode'] = rawSurfaceMode.trim();
    }

    final rawCornerScale =
        app['cornerScale'] ?? app['radiusScale'] ?? defs['cornerScale'];
    if (rawCornerScale is num && rawCornerScale.isFinite) {
      final corners = stored['corners'] is Map
          ? Map<String, Object?>.of((stored['corners'] as Map).cast<String, Object?>())
          : <String, Object?>{};
      corners['scale'] = rawCornerScale.toDouble().clamp(0.0, 2.5);
      stored['corners'] = corners;
    }

    final lookOverride = KitLook.stored(stored['id'] as String, stored);
    _appliedSignature = sig;
    _hasTransientOverride = true;
    kitStyle.setManifestOverride(KitStyle(lookOverride));
  }

  void restore() {
    if (!_hasTransientOverride) {
      _appliedSignature = null;
      return;
    }
    _hasTransientOverride = false;
    _appliedSignature = null;
    kitStyle.setManifestOverride(null);
  }
}
