import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/desktop_pack_loader.dart'
    show desktopPackRuntime;
import 'package:denial_module_engine/shell_surface_manifest.dart';

/// Applies ephemeral `look`, `appearance`, and `defaults` overrides when a
/// custom, directory-pack, or JS `mode: "shell"` [ShellManifest] becomes
/// active, without mutating persisted user look settings, and restores cleanly
/// when deactivated.
class ShellManifestAppearanceSync {
  String? _appliedSignature;
  bool _hasTransientOverride = false;

  void syncForManifest(ShellManifest? manifest, {required bool isOverrideActive}) {
    final activePackLook = desktopPackRuntime.activePack?.look;
    if (!isOverrideActive || manifest == null) {
      if (activePackLook != null) {
        final sig = 'pack_look:${activePackLook.id}:${activePackLook.hashCode}';
        if (sig != _appliedSignature) {
          _appliedSignature = sig;
          _hasTransientOverride = true;
          kitStyle.setManifestOverride(KitStyle(activePackLook));
        }
        return;
      }
      restore();
      return;
    }
    final sig =
        '${manifest.id}|${manifest.look}|${activePackLook?.id}|${manifest.appearance}|${manifest.defaults}';
    if (sig == _appliedSignature) return;

    final hasLook = manifest.look != null && manifest.look!.trim().isNotEmpty;
    final hasApp = manifest.appearance.isNotEmpty;
    final hasDef = manifest.defaults.isNotEmpty;
    if (!hasLook && activePackLook == null && !hasApp && !hasDef) {
      restore();
      return;
    }

    final baseStyle = activePackLook != null
        ? KitStyle(activePackLook)
        : KitStyle.byId(hasLook ? manifest.look!.trim() : kitStyle.chosen);
    if (!hasApp && !hasDef) {
      _appliedSignature = sig;
      _hasTransientOverride = true;
      kitStyle.setManifestOverride(baseStyle);
      return;
    }

    final merged = Map<String, Object?>.of(baseStyle.look.toJson());
    merged['id'] = 'script_override_${manifest.id}';
    merged['base'] = baseStyle.id;

    final app = manifest.appearance;
    final defs = manifest.defaults;

    final rawAccent = app['accentHex'] ?? app['accent'] ?? defs['accentHex'] ?? defs['accent'];
    if (rawAccent is String && rawAccent.trim().isNotEmpty) {
      merged['accent'] = rawAccent.trim();
    } else if (rawAccent is int) {
      final hex = (rawAccent & 0x00ffffff).toRadixString(16).padLeft(6, '0');
      merged['accent'] = '#$hex';
    }

    final rawDark = app['dark'] ?? defs['dark'];
    final rawBright = app['brightness'] ?? app['appearance'] ?? defs['brightness'];
    if (rawDark is bool) {
      merged['appearance'] = rawDark ? 'dark' : 'light';
    } else if (rawBright is String && rawBright.trim().isNotEmpty) {
      merged['appearance'] = rawBright.trim();
    }

    final rawSurfaceMode = app['surfaceMode'] ?? defs['surfaceMode'];
    if (rawSurfaceMode is String && rawSurfaceMode.trim().isNotEmpty) {
      merged['surfaceMode'] = rawSurfaceMode.trim();
    }

    final rawCornerScale =
        app['cornerScale'] ?? app['radiusScale'] ?? defs['cornerScale'];
    if (rawCornerScale is num && rawCornerScale.isFinite) {
      final corners = merged['corners'] is Map
          ? Map<String, Object?>.of((merged['corners'] as Map).cast<String, Object?>())
          : <String, Object?>{};
      corners['scale'] = rawCornerScale.toDouble().clamp(0.0, 2.5);
      merged['corners'] = corners;
    }

    final lookOverride = KitLook.fromJson(merged, base: baseStyle.look);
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
