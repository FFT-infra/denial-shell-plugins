import 'package:denial_design/kit_monitor_overrides.dart';

void _expect(bool ok, String message) {
  if (!ok) throw StateError('FAIL: $message');
}

void main() {
  _expect(
    KitMonitorScope.parse('activeMonitorOnly') ==
        KitMonitorScope.activeMonitorOnly,
    'parse activeMonitorOnly',
  );
  _expect(
    KitMonitorScope.parse('primaryOnly') == KitMonitorScope.primaryOnly,
    'parse primaryOnly',
  );
  _expect(
    KitMonitorScope.parse('bogus') == KitMonitorScope.all,
    'fallback to all',
  );

  const barOv = KitBarMonitorOverride(
    hidden: false,
    barHeight: 36,
    textScale: 1.15,
    barSide: 'bottom',
    shape: 'floating',
    hideIsland: true,
    partPill: true,
    backgroundOpacity: 0.72,
    radiusTopLeft: 12,
    radiusTopRight: 16,
    radiusBottomLeft: 8,
    radiusBottomRight: 20,
    autoHide: true,
    zoneOverrides: <String, List<String>>{
      'left': <String>['workspaces', 'apps'],
      'center': <String>['clock'],
      'right': <String>['tray', 'controlCenter'],
    },
  );
  _expect(barOv.hasOverrides, 'bar override non-empty');
  _expect(barOv.hasCustomCorners, 'bar override has custom corners');
  _expect(
    KitBarMonitorOverride.fromJson(barOv.toJson()) == barOv,
    'bar override JSON roundtrip',
  );
  _expect(
    barOv == KitBarMonitorOverride.fromJson(barOv.toJson()),
    'bar override equality preserves hash/zones',
  );
  _expect(
    KitBarMonitorOverride.fromJson(barOv.toJson()).hashCode == barOv.hashCode,
    'bar override hashCode stable across roundtrip',
  );
  final barAliasZones = const KitBarMonitorOverride(
    zoneOverrides: <String, List<String>>{
      'start': <String>['  workspaces ', ''],
      'end': <String>['controlCenter'],
      'unknown': <String>['ignored'],
    },
  ).normalized();
  _expect(
    barAliasZones.zoneOverrides?['left']?.length == 1 &&
        barAliasZones.zoneOverrides?['left']?.first == 'workspaces' &&
        barAliasZones.zoneOverrides?['right']?.first == 'controlCenter' &&
        !barAliasZones.zoneOverrides!.containsKey('unknown'),
    'bar zoneOverrides aliases and trimming normalized',
  );
  final clampedBar = const KitBarMonitorOverride(
    barHeight: 999,
    textScale: 0.1,
    barSide: 'invalid',
    shape: 'bogus',
    backgroundOpacity: 1.5,
    radiusTopLeft: -4,
    radiusBottomRight: 120,
  ).normalized();
  _expect(clampedBar.barHeight == 56.0, 'barHeight clamped max');
  _expect(clampedBar.textScale == 0.75, 'textScale clamped min');
  _expect(clampedBar.barSide == null, 'invalid barSide stripped');
  _expect(clampedBar.shape == null, 'invalid shape stripped');
  _expect(clampedBar.backgroundOpacity == 1.0, 'bar opacity clamped max');
  _expect(clampedBar.radiusTopLeft == 0.0, 'bar radiusTopLeft clamped min');
  _expect(clampedBar.radiusBottomRight == 48.0, 'bar radiusBottomRight max');
  _expect(
    barOv.copyWith(partPill: () => null, zoneOverrides: () => null).partPill ==
        null,
    'bar copyWith clears nullable fields',
  );

  const dockOv = KitDockMonitorOverride(
    hidden: false,
    iconSize: 52,
    position: 'left',
    pinned: <String>['firefox.desktop', 'kitty.desktop'],
    autoHide: true,
    backgroundOpacity: 0.65,
    radiusTopLeft: 18,
    radiusTopRight: 18,
    radiusBottomLeft: 6,
    radiusBottomRight: 6,
  );
  _expect(dockOv.hasOverrides, 'dock override non-empty');
  _expect(dockOv.hasCustomCorners, 'dock custom corners');
  _expect(
    KitDockMonitorOverride.fromJson(dockOv.toJson()) == dockOv,
    'dock override JSON roundtrip',
  );
  _expect(
    KitDockMonitorOverride.fromJson(dockOv.toJson()).hashCode ==
        dockOv.hashCode,
    'dock override hashCode stable',
  );
  final clampedDock = const KitDockMonitorOverride(
    iconSize: 8,
    position: 'diagonal',
    backgroundOpacity: -0.4,
    radiusTopRight: 99,
  ).normalized();
  _expect(clampedDock.iconSize == 24.0, 'dock iconSize clamped min');
  _expect(clampedDock.position == null, 'invalid dock position stripped');
  _expect(clampedDock.backgroundOpacity == 0.0, 'dock opacity clamped min');
  _expect(clampedDock.radiusTopRight == 48.0, 'dock radius clamped max');
  _expect(KitDockMonitorOverride.empty.isEmpty, 'empty dock override');

  const islandOv = KitIslandMonitorOverride(
    hidden: false,
    placement: 'topFloating',
    style: 'capsule',
    height: 34,
    backgroundOpacity: 0.85,
    radiusTopLeft: 16,
    radiusTopRight: 16,
    radiusBottomLeft: 12,
    radiusBottomRight: 12,
    autoHide: false,
    cardModules: <String>['media', 'timer', 'notifications'],
  );
  _expect(islandOv.hasOverrides, 'island override non-empty');
  _expect(islandOv.hasCustomCorners, 'island custom corners');
  _expect(
    KitIslandMonitorOverride.fromJson(islandOv.toJson()) == islandOv,
    'island override JSON roundtrip',
  );
  _expect(
    KitIslandMonitorOverride.fromJson(islandOv.toJson()).hashCode ==
        islandOv.hashCode,
    'island override hashCode stable',
  );
  final clampedIsland = const KitIslandMonitorOverride(
    placement: 'floatingSomewhere',
    style: 'hexagon',
    height: 120,
    backgroundOpacity: 2.0,
    radiusTopLeft: -2,
    radiusBottomLeft: 70,
  ).normalized();
  _expect(clampedIsland.placement == null, 'invalid island placement stripped');
  _expect(clampedIsland.style == null, 'invalid island style stripped');
  _expect(clampedIsland.height == 56.0, 'island height clamped max');
  _expect(clampedIsland.backgroundOpacity == 1.0, 'island opacity clamped max');
  _expect(clampedIsland.radiusTopLeft == 0.0, 'island radius clamped min');
  _expect(clampedIsland.radiusBottomLeft == 48.0, 'island radius clamped max');
  _expect(KitIslandMonitorOverride.empty.isEmpty, 'empty island override');
}
