import 'kit_style.dart';

import 'package:flutter/widgets.dart';

/// SF Symbols-shaped glyphs taken from the vendored Cupertino icon font.
///
/// The font is vendored in `packages/denial_design/assets/CupertinoIcons.ttf`
/// and declared under `denial_design` so every shell surface and declarative
/// module renders identical crisp vector glyphs without depending on
/// `cupertino_icons` or Material icons.
abstract final class KitIcons {
  static const IconData batteryFull = IconData(
    0xf113,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData battery75 = IconData(
    0xf114,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData batteryEmpty = IconData(
    0xf112,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData volumeUp = IconData(
    0xf3ba,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData volumeDown = IconData(
    0xf3b7,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData volumeMute = IconData(
    0xf3b8,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData wifi = IconData(
    0xf89b,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData wifiSlash = IconData(
    0xf89d,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData wifiWarning = IconData(
    0xf89c,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData bluetooth = IconData(
    0xf116,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData bell = IconData(
    0xf3e1,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData bellFill = IconData(
    0xf3e2,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData bellSlash = IconData(
    0xf58c,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData gear = IconData(
    0xf43c,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData search = IconData(
    0xf4a5,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData chevronLeft = IconData(
    0xf3d2,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData chevronRight = IconData(
    0xf3d3,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData chevronDown = IconData(
    0xf5d5,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData chevronUp = IconData(
    0xf5e5,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData play = IconData(
    0xf487,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData playFill = IconData(
    0xf488,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData pause = IconData(
    0xf477,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData pauseFill = IconData(
    0xf478,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData forward = IconData(
    0xf3d1,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData backward = IconData(
    0xf577,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData forwardFill = IconData(
    0xf683,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData backwardFill = IconData(
    0xf57c,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData moon = IconData(
    0xf716,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData moonFill = IconData(
    0xf719,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData lock = IconData(
    0xf4c8,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData power = IconData(
    0xf785,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData ellipsis = IconData(
    0xf46a,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData sunMax = IconData(
    0xf4b6,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData sunMaxFill = IconData(
    0xf4b7,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData airplane = IconData(
    0xf4d4,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData arrowClockwise = IconData(
    0xf49a,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData plus = IconData(
    0xf489,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData minus = IconData(
    0xf70f,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData checkmark = IconData(
    0xf3fd,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData xmark = IconData(
    0xf404,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData folder = IconData(
    0xf434,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData clipboard = IconData(
    0xf632,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData doc = IconData(
    0xf62d,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData chevronLeft2 = IconData(
    0xf5da,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData chevronRight2 = IconData(
    0xf5e0,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData trash = IconData(
    0xf4c4,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData speaker1Fill = IconData(
    0xf3b7,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData speaker3Fill = IconData(
    0xf3ba,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData headphones = IconData(
    0xf6bb,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData lockFill = IconData(
    0xf4c9,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData desktopcomputer = IconData(
    0xf625,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData circleHalf = IconData(
    0xf5f0,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData rectangleStack = IconData(
    0xf7b0,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData tv = IconData(
    0xf881,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData xmarkCircleFill = IconData(
    0xf36e,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData resize = IconData(
    0xf386,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData stopFill = IconData(
    0xf82b,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData eyeSlash = IconData(
    0xf662,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData timer = IconData(
    0xf868,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData speakerSlashFill = IconData(
    0xf3b9,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData camera = IconData(
    0xf3f5,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const IconData bolt = IconData(
    0xf593,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData boltFill = IconData(
    0xf598,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData arrowUp = IconData(
    0xf366,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData arrowDown = IconData(
    0xf35d,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData grid = IconData(
    0xf804,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData circleFill = IconData(
    0xf400,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData person = IconData(
    0xf47d,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData house = IconData(
    0xf447,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData sliderHorizontal3 = IconData(
    0xf7dc,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData display = IconData(
    0xf7dd,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData capslock = IconData(
    0xf5ba,
    fontFamily: _family,
    fontPackage: _package,
  );

  static const String _family = 'CupertinoIcons';
  static const String _package = 'denial_design';
  static const IconData calendar = IconData(
    0xf5b0,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData globe = IconData(
    0xf68d,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData clock = IconData(
    0xf4be,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData paintbrushFill = IconData(
    0xf72f,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData capsuleFill = IconData(
    0xf5bd,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData squareGrid = IconData(
    0xf805,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData appBadgeFill = IconData(
    0xf4df,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData rectangle3 = IconData(
    0xf79d,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData lineHorizontal3 = IconData(
    0xf6e1,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData macwindow = IconData(
    0xf702,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData cpu = IconData(
    0xf7f5,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData heartFill = IconData(
    0xf443,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData flameFill = IconData(
    0xf66f,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData sparkles = IconData(
    0xf7f0,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData plusCircle = IconData(
    0xf48a,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData minusCircle = IconData(
    0xf463,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData photo = IconData(
    0xf74d,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData terminal = IconData(
    0xf5dc,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData cloud = IconData(
    0xf5f4,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData cloudFill = IconData(
    0xf5fb,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData cloudSunFill = IconData(
    0xf611,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData cloudDrizzleFill = IconData(
    0xf5fa,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData cloudRainFill = IconData(
    0xf609,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData cloudHeavyrainFill = IconData(
    0xf601,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData cloudSnowFill = IconData(
    0xf60d,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData cloudFogFill = IconData(
    0xf5fd,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData cloudBoltFill = IconData(
    0xf5f6,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData cloudBoltRainFill = IconData(
    0xf5f8,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData snowflake = IconData(
    0xf7e7,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData dropFill = IconData(
    0xf8d9,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData wind = IconData(
    0xf89e,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData shield = IconData(
    0xf7cf,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData shieldFill = IconData(
    0xf7d0,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData lockShieldFill = IconData(
    0xf6ff,
    fontFamily: _family,
    fontPackage: _package,
  );
  static const IconData keyboard = IconData(
    0xf6d1,
    fontFamily: _family,
    fontPackage: _package,
  );
}

/// Legacy alias retained while callers migrate from `BarIcons` to [KitIcons].
typedef BarIcons = KitIcons;

/// Resolves a symbolic SF-style or descriptive icon name into a vendored
/// [KitIcons] glyph so declarative modules and native panels share one crisp
/// icon vocabulary.
IconData kitIconForName(
  String? name, {
  IconData fallback = KitIcons.squareGrid,
}) {
  if (name == null || name.trim().isEmpty) return fallback;
  return switch (name.trim().toLowerCase()) {
    'battery.full' ||
    'battery_charging_full' ||
    'battery' => KitIcons.batteryFull,
    'battery.75' => KitIcons.battery75,
    'battery.empty' => KitIcons.batteryEmpty,
    'cpu' => KitIcons.cpu,
    'memory' ||
    'memorychip' ||
    'rectangle.stack' ||
    'internaldrive' ||
    'storage' => KitIcons.rectangleStack,
    'play.fill' || 'play' || 'playpause' || 'media' => KitIcons.playFill,
    'pause.fill' || 'pause' => KitIcons.pauseFill,
    'stop.fill' || 'stop' => KitIcons.stopFill,
    'backward' => KitIcons.backward,
    'forward' => KitIcons.forward,
    'backward.fill' || 'backward.end' => KitIcons.backwardFill,
    'forward.fill' || 'forward.end' => KitIcons.forwardFill,
    'speaker.wave.3.fill' ||
    'speaker.wave.3' ||
    'speaker.wave.2' ||
    'speaker' ||
    'volume' ||
    'audio' => KitIcons.volumeUp,
    'speaker.wave.1' => KitIcons.volumeDown,
    'speaker.slash' || 'volume.mute' => KitIcons.speakerSlashFill,
    'headphones' => KitIcons.headphones,
    'sun.max.fill' ||
    'sun.max' ||
    'sun' ||
    'brightness' ||
    'cup.and.saucer' => KitIcons.sunMaxFill,
    'moon.fill' ||
    'moon' ||
    'focus' ||
    'dnd' ||
    'circle.lefthalf.filled' => KitIcons.moonFill,
    'wifi' || 'network' => KitIcons.wifi,
    'wifi.slash' => KitIcons.wifiSlash,
    'bluetooth' => KitIcons.bluetooth,
    'airplane' => KitIcons.airplane,
    'clock' || 'time' => KitIcons.clock,
    'timer' || 'stopwatch' => KitIcons.timer,
    'calendar' => KitIcons.calendar,
    'terminal' => KitIcons.terminal,
    'exposure_plus_1' || 'plus' => KitIcons.plus,
    'minus' => KitIcons.minus,
    'plus.circle' => KitIcons.plusCircle,
    'minus.circle' => KitIcons.minusCircle,
    'info' || 'info.circle' => KitIcons.ellipsis,
    'camera' || 'camera.fill' || 'screenshot' => KitIcons.camera,
    'photo' || 'image' => KitIcons.photo,
    'paintbrush' ||
    'paintbrush.fill' ||
    'eyedropper' ||
    'colorize' => KitIcons.paintbrushFill,
    'gearshape' || 'gear' || 'settings' => KitIcons.gear,
    'bell.fill' || 'bell' || 'notifications' => KitIcons.bellFill,
    'bell.slash' || 'eye.slash' => KitIcons.bellSlash,
    'folder' => KitIcons.folder,
    'doc' || 'doc.text' => KitIcons.doc,
    'clipboard' || 'doc.on.clipboard' => KitIcons.clipboard,
    'globe' => KitIcons.globe,
    'vpn' || 'lock.shield' || 'lock.shield.fill' => KitIcons.lockShieldFill,
    'shield' => KitIcons.shield,
    'shield.fill' => KitIcons.shieldFill,
    'keyboard' => KitIcons.keyboard,
    'cloud' => KitIcons.cloud,
    'cloud.fill' => KitIcons.cloudFill,
    'cloud.sun' || 'cloud.sun.fill' => KitIcons.cloudSunFill,
    'cloud.drizzle' || 'cloud.drizzle.fill' => KitIcons.cloudDrizzleFill,
    'cloud.rain' || 'cloud.rain.fill' || 'rain' => KitIcons.cloudRainFill,
    'cloud.heavyrain' || 'cloud.heavyrain.fill' || 'showers' =>
      KitIcons.cloudHeavyrainFill,
    'cloud.snow' || 'cloud.snow.fill' => KitIcons.cloudSnowFill,
    'snowflake' || 'snow' => KitIcons.snowflake,
    'cloud.fog' || 'cloud.fog.fill' || 'fog' => KitIcons.cloudFogFill,
    'cloud.bolt' || 'cloud.bolt.fill' => KitIcons.cloudBoltFill,
    'cloud.bolt.rain' || 'cloud.bolt.rain.fill' || 'thunderstorm' =>
      KitIcons.cloudBoltRainFill,
    'drop' || 'drop.fill' || 'humidity' => KitIcons.dropFill,
    'wind' => KitIcons.wind,
    'magnifyingglass' ||
    'plus.magnifyingglass' ||
    'search' => KitIcons.search,
    'bolt' || 'bolt.fill' || 'bolt.circle' || 'gauge' => KitIcons.boltFill,
    'power' || 'power.circle' || 'shutdown' => KitIcons.power,
    'lock' || 'lock.fill' => KitIcons.lockFill,
    'heart.fill' || 'heart' => KitIcons.heartFill,
    'star.fill' || 'star' || 'sparkles' || 'leaf' || 'pin' => KitIcons.sparkles,
    'flame.fill' || 'flame' || 'temp' => KitIcons.flameFill,
    'checkmark' || 'checklist' => KitIcons.checkmark,
    'xmark' || 'close' => KitIcons.xmark,
    'chevron.right' => KitIcons.chevronRight,
    'chevron.left' => KitIcons.chevronLeft,
    'chevron.down' => KitIcons.chevronDown,
    'chevron.up' => KitIcons.chevronUp,
    'display' || 'desktopcomputer' => KitIcons.desktopcomputer,
    'macwindow' ||
    'window' ||
    'capsule' ||
    'menubar.rectangle' ||
    'dock.rectangle' ||
    'dock.arrow.down.rectangle' ||
    'sidebar.left' ||
    'rectangle.3.group' => KitIcons.macwindow,
    'square.grid' ||
    'square.grid.2x2' ||
    'square.grid.3x3' ||
    'grid' => KitIcons.squareGrid,
    'sliders' ||
    'slider.horizontal.3' ||
    'switch.2' ||
    'list.bullet' => KitIcons.sliderHorizontal3,
    'trash' => KitIcons.trash,
    'person' || 'user' => KitIcons.person,
    'house' || 'home' => KitIcons.house,
    'arrow.clockwise' || 'refresh' => KitIcons.arrowClockwise,
    _ => fallback,
  };
}

/// A glyph sized for shell surfaces and controls.
class KitGlyph extends StatelessWidget {
  const KitGlyph(
    this.icon, {
    required this.size,
    required this.color,
    this.semanticLabel,
    super.key,
  });

  final IconData icon;
  final double size;
  final Color color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final weight = KitStyle.of(context).look.iconWeight;
    return Icon(
      icon,
      size: size * (0.92 + 0.08 * weight),
      color: color,
      semanticLabel: semanticLabel,
    );
  }
}

/// Legacy alias retained while callers migrate from `BarGlyph` to [KitGlyph].
typedef BarGlyph = KitGlyph;
