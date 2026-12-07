import 'package:flutter/foundation.dart';

import '../shell_cross_surface_drag.dart';

/// Flutter [Listenable] bridge backed by [shellCrossSurfaceDragBus] so widget
/// trees can rebuild cleanly via `ListenableBuilder`.
class ShellCrossSurfaceDragListenable extends ChangeNotifier {
  ShellCrossSurfaceDragListenable(this._bus) {
    _bus.addListener(_forward);
  }

  final ShellCrossSurfaceDragBus _bus;

  void _forward() => notifyListeners();

  @override
  void dispose() {
    _bus.removeListener(_forward);
    super.dispose();
  }
}

/// Shared Flutter [Listenable] mirroring [shellCrossSurfaceDragBus].
final ShellCrossSurfaceDragListenable kitCrossSurfaceDragListenable =
    ShellCrossSurfaceDragListenable(shellCrossSurfaceDragBus);
