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

  // 5. Shell-pt macOS AXUIElement baseline across desktop widths (scaling delegated to ShellScaleViewport).
  for (final size in const <(double, double)>[(1920, 1080), (2560, 1440), (3440, 1440)]) {
    final g = resolveMacBannerGeometry(
      logicalWidth: size.$1,
      logicalHeight: size.$2,
    );
    _expect(g.width == 344.0, '${size.$1}x${size.$2} width matches 344 pt');
    _expect(g.stackGap == 6.0, '${size.$1}x${size.$2} stack gap matches 6.0 pt');
    _expect(
      g.padLeft == 10.0 && g.appIconSize == 38.0 && g.iconTextGap == 10.0,
      '${size.$1}x${size.$2} textX equals 58.0 pt',
    );
    _expect(
      g.padTop == 12.0 && g.padBottom == 13.0,
      '${size.$1}x${size.$2} vertical padding matches 12/13 pt',
    );
  }

  // 6. Narrow / portrait viewport safely clamps banner width to avoid edge overflow.
  final narrow = resolveMacBannerGeometry(
    logicalWidth: 320,
    logicalHeight: 640,
  );
  _expect(
    narrow.width == 288.0,
    '320pt narrow viewport clamps width cleanly to 320 - 32 = 288pt (got ${narrow.width})',
  );
}
