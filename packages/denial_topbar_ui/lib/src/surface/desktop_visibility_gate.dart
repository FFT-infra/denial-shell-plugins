import 'package:denial_flutter_sdk/surfaces.dart' show ShellSurfaceEnvironment;
import 'package:flutter/widgets.dart';

/// Inherited visibility and power-saver state propagated to desktop layer
/// widgets so 120/144Hz animations pause automatically when covered.
class DesktopVisibilityScope extends InheritedWidget {
  const DesktopVisibilityScope({
    required this.occluded,
    required this.lowBatteryDowngrade,
    required super.child,
    super.key,
  });

  final bool occluded;
  final bool lowBatteryDowngrade;

  static DesktopVisibilityScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DesktopVisibilityScope>();

  static DesktopVisibilityScope of(BuildContext context) =>
      maybeOf(context) ??
      const DesktopVisibilityScope(
        occluded: false,
        lowBatteryDowngrade: false,
        child: SizedBox.shrink(),
      );

  @override
  bool updateShouldNotify(DesktopVisibilityScope oldWidget) =>
      occluded != oldWidget.occluded ||
      lowBatteryDowngrade != oldWidget.lowBatteryDowngrade;
}

/// Pure gating predicate determining whether desktop widgets on an output are
/// completely covered and should halt high-frequency animation tickers.
bool resolveDesktopOccluded({
  required ShellSurfaceEnvironment env,
  required bool hasMaximizedWindowOnOutput,
  required bool editing,
}) =>
    env.fullscreen ||
    (hasMaximizedWindowOnOutput &&
        !env.desktopVisible &&
        !env.overview &&
        !editing);

/// Wraps desktop widgets in an isolated [RepaintBoundary], [TickerMode], and
/// [DesktopVisibilityScope] so covered 120/144Hz widgets consume zero frames.
class DesktopVisibilityGate extends StatelessWidget {
  const DesktopVisibilityGate({
    required this.occluded,
    required this.lowBatteryDowngrade,
    required this.child,
    super.key,
  });

  final bool occluded;
  final bool lowBatteryDowngrade;
  final Widget child;

  @override
  Widget build(BuildContext context) => DesktopVisibilityScope(
    occluded: occluded,
    lowBatteryDowngrade: lowBatteryDowngrade,
    child: RepaintBoundary(
      child: TickerMode(enabled: !occluded, child: child),
    ),
  );
}
