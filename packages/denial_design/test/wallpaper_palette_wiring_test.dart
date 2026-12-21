import 'package:denial_design/kit_look.dart';
import 'package:denial_design/kit_palette.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('wallpaper_palette_wiring_test failed: $message');
  }
}

void main() {
  // 1. Dynamically registered wallpaper-synced looks follow live wallpaper HCT
  //    palette while built-in macOS stays strictly fixed.
  _expect(
    KitLook.mac.accentSource == KitAccentSource.fixed,
    'mac look must remain fixed accent',
  );
  const dynamicWallpaperLook = KitLook(
    id: 'wallpaper-sync-plugin',
    label: 'Wallpaper Sync Plugin',
    accentSource: KitAccentSource.wallpaper,
    palette: KitPalette.midnight,
  );
  KitLook.registerBuiltin(dynamicWallpaperLook);
  try {
    final look = KitLook.builtin('wallpaper-sync-plugin');
    _expect(look != null, 'dynamic wallpaper look registered');
    _expect(
      look!.accentSource == KitAccentSource.wallpaper,
      'dynamic wallpaper look must follow live wallpaper HCT palette',
    );
  } finally {
    KitLook.unregisterBuiltin('wallpaper-sync-plugin');
  }

  // 2. Reactive KitWallpaperPaletteSlot updates and notifies listeners once per
  //    unique sourceKey.
  var notifications = 0;
  void onUpdate() => notifications++;
  kitWallpaperPalette.addListener(onUpdate);
  try {
    kitWallpaperPalette.clear();
    const greenPalette = KitPalette(
      id: 'wallpaper_hct',
      label: 'Wallpaper HCT',
      dark: KitTones(
        background: 0x0f1713,
        surface: 0x17211c,
        raised: 0x202d27,
        text: 0xe2efe8,
        subtext: 0xb6c9bf,
        faint: 0x7e9489,
        outline: 0x3b4d44,
        accent: 0x6dd5a3,
        onAccent: 0x003824,
      ),
      light: KitTones(
        background: 0xf4fbf6,
        surface: 0xe8f3ec,
        raised: 0xdceae1,
        text: 0x16201b,
        subtext: 0x3d4f46,
        faint: 0x687a70,
        outline: 0xb8c9bf,
        accent: 0x196b47,
        onAccent: 0xffffff,
      ),
    );
    kitWallpaperPalette.update(greenPalette, sourceKey: 'img:green.png');
    _expect(notifications == 1, 'notifies on initial wallpaper sample');
    _expect(
      kitWallpaperPalette.current?.dark.accent == 0x6dd5a3,
      'stores dark HCT primary accent',
    );

    // Same sourceKey should be deduplicated.
    kitWallpaperPalette.update(greenPalette, sourceKey: 'img:green.png');
    _expect(notifications == 1, 'deduplicates identical sourceKey');

    // Contrasting warm palette shifts the active tones and notifies listeners.
    const warmPalette = KitPalette(
      id: 'wallpaper_hct',
      label: 'Wallpaper HCT',
      dark: KitTones(
        background: 0x1a120d,
        surface: 0x251b15,
        raised: 0x32251d,
        text: 0xf3e4dc,
        subtext: 0xcbb8ad,
        faint: 0x948075,
        outline: 0x52423a,
        accent: 0xffb68c,
        onAccent: 0x522300,
      ),
      light: KitTones(
        background: 0xfff8f5,
        surface: 0xfaeae1,
        raised: 0xf0dcd1,
        text: 0x231914,
        subtext: 0x54433a,
        faint: 0x857268,
        outline: 0xd8c3b8,
        accent: 0x994613,
        onAccent: 0xffffff,
      ),
    );
    kitWallpaperPalette.update(warmPalette, sourceKey: 'img:warm.png');
    _expect(notifications == 2, 'notifies on wallpaper switch');
    _expect(
      kitWallpaperPalette.current?.dark.accent == 0xffb68c,
      'contrasting wallpaper updates dark accent',
    );
    _expect(
      kitWallpaperPalette.current?.dark.surface == 0x251b15,
      'contrasting wallpaper updates dark surface',
    );
  } finally {
    kitWallpaperPalette.removeListener(onUpdate);
    kitWallpaperPalette.clear();
  }
}
