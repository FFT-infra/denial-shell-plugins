import 'package:denial_design/kit_notification_routing.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('kit_notification_routing_test: $message');
  }
}

void main() {
  // 1. Serialization round-trip + safe default fallback.
  for (final mode in KitNotificationDeliveryMode.values) {
    _expect(
      KitNotificationDeliveryMode.fromKey(mode.key) == mode,
      'round-trip for ${mode.key}',
    );
  }
  _expect(
    KitNotificationDeliveryMode.fromKey(null) ==
        KitNotificationDeliveryMode.topRight,
    'null defaults to macOS topRight mode',
  );
  _expect(
    KitNotificationDeliveryMode.fromKey('unknown_mode') ==
        KitNotificationDeliveryMode.topRight,
    'unknown key defaults safely to topRight',
  );

  // 2. macOS default mode always routes to topRight, even if Island is on.
  for (final critical in const <bool>[false, true]) {
    _expect(
      resolveNotificationBannerTarget(
            mode: KitNotificationDeliveryMode.topRight,
            islandPresent: true,
            islandNotificationsAllowed: true,
            isCritical: critical,
          ) ==
          KitNotificationTarget.topRight,
      'topRight mode keeps critical=$critical banners at top-right',
    );
  }

  // 3. Hybrid criticalInIsland routes only critical alerts to Island.
  _expect(
    resolveNotificationBannerTarget(
          mode: KitNotificationDeliveryMode.criticalInIsland,
          islandPresent: true,
          islandNotificationsAllowed: true,
          isCritical: false,
        ) ==
        KitNotificationTarget.topRight,
    'criticalInIsland sends normal notifications to top-right',
  );
  _expect(
    resolveNotificationBannerTarget(
          mode: KitNotificationDeliveryMode.criticalInIsland,
          islandPresent: true,
          islandNotificationsAllowed: true,
          isCritical: true,
        ) ==
        KitNotificationTarget.island,
    'criticalInIsland sends critical notifications to Island when present',
  );
  _expect(
    resolveNotificationBannerTarget(
          mode: KitNotificationDeliveryMode.criticalInIsland,
          islandPresent: false,
          islandNotificationsAllowed: true,
          isCritical: true,
        ) ==
        KitNotificationTarget.topRight,
    'criticalInIsland falls back to top-right when Island is absent',
  );

  // 4. Island-first mode routes to Island when active, falls back cleanly when absent.
  _expect(
    resolveNotificationBannerTarget(
          mode: KitNotificationDeliveryMode.island,
          islandPresent: true,
          islandNotificationsAllowed: true,
          isCritical: false,
        ) ==
        KitNotificationTarget.island,
    'island mode routes to Island when present and permitted',
  );
  _expect(
    resolveNotificationBannerTarget(
          mode: KitNotificationDeliveryMode.island,
          islandPresent: false,
          islandNotificationsAllowed: true,
          isCritical: false,
        ) ==
        KitNotificationTarget.topRight,
    'island mode falls back to top-right in fullscreen / when Island hidden',
  );
  _expect(
    resolveNotificationBannerTarget(
          mode: KitNotificationDeliveryMode.island,
          islandPresent: true,
          islandNotificationsAllowed: false,
          isCritical: true,
        ) ==
        KitNotificationTarget.topRight,
    'island mode falls back to top-right when island notifications disabled',
  );

  // 5. Display-adaptive geometry: exact macOS AXUIElement baseline at 2560x1440.
  final ref = resolveMacBannerGeometry(
    logicalWidth: 2560,
    logicalHeight: 1440,
  );
  _expect(ref.width == 344.0, '2560x1440 width matches 344 pt');
  _expect(ref.stackGap == 6.0, '2560x1440 stack gap matches 6.0 pt');
  _expect(ref.padLeft == 10.0 && ref.appIconSize == 38.0 && ref.iconTextGap == 10.0,
      '2560x1440 textX equals 58.0 pt');
  _expect(ref.padTop == 12.0 && ref.padBottom == 13.0,
      '2560x1440 vertical padding matches 12/13 pt');

  // 6. 1920x1080 scales down smoothly so banners stay sleek on 1080p screens.
  final fhd = resolveMacBannerGeometry(
    logicalWidth: 1920,
    logicalHeight: 1080,
  );
  _expect(fhd.width >= 300.0 && fhd.width <= 312.0,
      '1920x1080 banner width scales to ~305 px (got ${fhd.width})');
  _expect(fhd.stackGap >= 5.0 && fhd.stackGap <= 6.0,
      '1920x1080 stack gap scales to ~5.5 px (got ${fhd.stackGap})');
  _expect(fhd.width < ref.width && fhd.appIconSize < ref.appIconSize,
      '1080p scales down proportionally relative to 2560x1440');

  // 7. 3440x1440 ultrawide stays height-anchored at 344 pt (never bloated).
  final uw = resolveMacBannerGeometry(
    logicalWidth: 3440,
    logicalHeight: 1440,
  );
  _expect(uw.width == 344.0, '3440x1440 ultrawide stays 344 pt');

  // 8. 3840x2160 unscaled 4K scales up cleanly for legibility.
  final uhd = resolveMacBannerGeometry(
    logicalWidth: 3840,
    logicalHeight: 2160,
  );
  _expect(uhd.width > ref.width && uhd.width <= 430.0,
      '3840x2160 1x scales up cleanly (got ${uhd.width})');
}
