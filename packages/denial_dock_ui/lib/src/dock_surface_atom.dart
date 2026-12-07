import 'package:denial_design/kit_style.dart' show kitDockEnabled;
import 'package:denial_module_engine/kit_module_runtime.dart'
    show KitModAtomRegistry, KitModAtomSpec, ShellSurfaceHostScope, kitModAtoms;
import 'package:flutter/widgets.dart';

import 'dock_container.dart';

bool _dockAtomRegistered = false;

/// Registers `'dock.surface'` into Layer-3 [kitModAtoms] so [ShellLayerHost] can
/// instantiate one or more declarative `role: dock` surfaces via [DockContainer]
/// without cross-sibling package imports between `denial_topbar_ui` and `denial_dock_ui`.
void registerDockSurfaceAtom([KitModAtomRegistry? registry]) {
  if (_dockAtomRegistered) return;
  _dockAtomRegistered = true;
  (registry ?? kitModAtoms).registerAll(<KitModAtomSpec>[
    KitModAtomSpec(
      id: 'dock.surface',
      label: 'Dock Surface',
      zhLabel: '程序坞容器',
      icon: 'dock.rectangle',
      description: 'Declarative Dock surface host mounted inside ShellLayerHost',
      builder: (context, {required host, required options, required compact}) {
        final scope = ShellSurfaceHostScope.maybeOf(context);
        if (scope == null) return const SizedBox.shrink();
        final isPrimary = scope.surface.slot == 'primaryDock';
        final runtimeId = isPrimary ? 'primary' : scope.surface.id;
        return ValueListenableBuilder<bool>(
          key: ValueKey<String>('${scope.output.monitorId}:$runtimeId'),
          valueListenable: kitDockEnabled,
          builder: (_, shown, _) {
            if (isPrimary && !shown) return const SizedBox.shrink();
            return DockContainer(
              monitorId: scope.output.monitorId,
              services: scope.services,
              environment: scope.environment,
              surfaceId: runtimeId,
              surface: scope.surface,
            );
          },
        );
      },
    ),
  ]);
}
