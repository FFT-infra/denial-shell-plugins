import 'package:denial_flutter_sdk/models.dart' show DisplayOutput;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/surfaces.dart' show ShellSurfaceEnvironment;
import 'package:flutter/widgets.dart';

import 'shell_surface_manifest.dart';

/// Inherited Layer-3 host context passed into declarative Layer-4 surface
/// widgets (`bar.strip`, `dock.surface`, `island.host`, `desktopLayer`) so each
/// surface instance receives its resolved [ShellSurfaceSpec], output
/// [ShellSurfaceEnvironment], shared [ShellServices], stacked [edgeOffset], and
/// computed [workArea] without global singletons or cross-sibling imports.
class ShellSurfaceHostScope extends InheritedWidget {
  const ShellSurfaceHostScope({
    required this.surface,
    required this.environment,
    required this.services,
    required this.edgeOffset,
    required this.workArea,
    required super.child,
    super.key,
  });

  final ShellSurfaceSpec surface;
  final ShellSurfaceEnvironment environment;
  final ShellServices services;
  final double edgeOffset;
  final ShellRect workArea;

  DisplayOutput get output => environment.output;

  static ShellSurfaceHostScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellSurfaceHostScope>();

  @override
  bool updateShouldNotify(ShellSurfaceHostScope oldWidget) =>
      surface != oldWidget.surface ||
      environment != oldWidget.environment ||
      services != oldWidget.services ||
      edgeOffset != oldWidget.edgeOffset ||
      workArea != oldWidget.workArea;
}
