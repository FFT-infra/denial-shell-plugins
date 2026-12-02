import 'package:denial_shell_kit/kit_monitor_overrides.dart';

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
  );
  _expect(barOv.hasOverrides, 'bar override non-empty');
  _expect(
    KitBarMonitorOverride.fromJson(barOv.toJson()) == barOv,
    'bar override JSON roundtrip',
  );
  final clampedBar = const KitBarMonitorOverride(
    barHeight: 999,
    textScale: 0.1,
    barSide: 'invalid',
  ).normalized();
  _expect(clampedBar.barHeight == 56.0, 'barHeight clamped max');
  _expect(clampedBar.textScale == 0.75, 'textScale clamped min');
  _expect(clampedBar.barSide == null, 'invalid barSide stripped');

  const dockOv = KitDockMonitorOverride(
    hidden: false,
    iconSize: 52,
    position: 'left',
  );
  _expect(dockOv.hasOverrides, 'dock override non-empty');
  _expect(
    KitDockMonitorOverride.fromJson(dockOv.toJson()) == dockOv,
    'dock override JSON roundtrip',
  );
  _expect(KitDockMonitorOverride.empty.isEmpty, 'empty dock override');
}
