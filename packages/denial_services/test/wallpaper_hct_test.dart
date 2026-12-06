import 'package:denial_services/wallpaper_hct.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw AssertionError('FAIL: $msg');
}

void main() {
  const seeds = <int>[
    0xff0a84ff, // Tahoe blue
    0xff6c5ce7, // Lavender violet
    0xffe06c75, // Coral rose
    0xffa3be8c, // Sage green
    0xffebcb8b, // Amber gold
  ];

  for (final seed in seeds) {
    for (final dark in const <bool>[true, false]) {
      final scheme = WallpaperHctScheme.fromSeed(seed, dark: dark);
      final roles = scheme.roles;
      _expect(roles.length == 26, 'generates all 26 M3 semantic roles');

      for (final entry in roles.entries) {
        _expect((entry.value & 0xff000000) == 0xff000000, '${entry.key} opaque ARGB');
      }

      final onPrimContrast = wcagContrastRatio(scheme.onPrimary, scheme.primary);
      final onSurfContrast = wcagContrastRatio(scheme.onSurface, scheme.surface);
      final onErrContrast = wcagContrastRatio(scheme.onError, scheme.error);
      _expect(onPrimContrast >= 4.5, 'onPrimary contrast >= 4.5 ($onPrimContrast)');
      _expect(onSurfContrast >= 7.0, 'onSurface contrast >= 7.0 ($onSurfContrast)');
      _expect(onErrContrast >= 4.5, 'onError contrast >= 4.5 ($onErrContrast)');

      // Deterministic repeatability check.
      final again = WallpaperHctScheme.fromSeed(seed, dark: dark);
      _expect(scheme.primary == again.primary, 'deterministic primary role');
      _expect(scheme.surface == again.surface, 'deterministic surface role');
    }
  }

  // Verify near-white and near-black anchors convert smoothly.
  final light = HctColor.fromArgb(0xffdfe8ff);
  _expect(light.tone > 75 && light.tone <= 100, 'light tone in upper range');
  final deep = HctColor.fromArgb(0xff101420);
  _expect(deep.tone >= 0 && deep.tone < 25, 'dark tone in lower range');
}
