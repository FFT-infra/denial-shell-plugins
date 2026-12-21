import 'dart:io';

import 'package:denial_module_engine/core_shell_manifests.dart';
import 'package:denial_module_engine/mod_schema.dart';
import 'package:denial_module_engine/shell_persona_transaction.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_preset_catalog.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('shell_persona_transaction_test: $message');
  }
}

void main() {
  registerCoreShellManifests();

  final synthTaskbar = ShellPreset(
    id: 'synth_taskbar',
    label: 'Synthetic Taskbar',
    look: 'mac',
    barMode: 'hidden',
    dockVisible: true,
    bar: shellPresetBarWith(const <String, Object?>{
      'collapseItems': true,
      'trayFold': 'popover',
    }),
    dock: const <String, Object?>{
      'leading': <String>['taskbar.widgets_button', 'dock.launcher'],
      'trailing': <String>['status.tray', 'taskbar.clock_stacked'],
      'shape': 'bar',
      'align': 'center',
      'visibility': 'always',
      'showMinimizedWindows': false,
    },
  );
  final synthTiling = ShellPreset(
    id: 'synth_tiling',
    label: 'Synthetic Tiling',
    look: 'mac',
    dockVisible: false,
    bar: shellPresetBarWith(const <String, Object?>{
      'barHeight': 26,
      'cornerRadius': 0,
      'trayFold': 'hover',
    }),
    dock: const <String, Object?>{
      'leading': <String>[],
      'trailing': <String>['dock.stacks', 'dock.trash'],
      'shape': 'floating',
      'align': 'packed',
      'visibility': 'always',
      'showMinimizedWindows': false,
    },
  );

  ShellPreset.registerBuiltin(synthTaskbar);
  ShellPreset.registerBuiltin(synthTiling);
  shellManifestRegistry
    ..registerBuiltin(
      const ShellManifest(
        id: 'synth_taskbar',
        fallbackManifestId: 'mac',
        surfaces: <ShellSurfaceSpec>[
          ShellSurfaceSpec(
            id: 'synth_taskbar.dock',
            slot: 'primaryDock',
            role: ShellSurfaceRole.dock,
            root: KitModNode(
              id: 'synth_taskbar_dock_root',
              kind: KitModNodeKind.row,
            ),
          ),
        ],
      ),
    )
    ..registerBuiltin(
      const ShellManifest(
        id: 'synth_tiling',
        fallbackManifestId: 'mac',
        surfaces: <ShellSurfaceSpec>[
          ShellSurfaceSpec(
            id: 'synth_tiling.bar',
            slot: 'primaryBar',
            role: ShellSurfaceRole.bar,
            root: KitModNode(
              id: 'synth_tiling_bar_root',
              kind: KitModNodeKind.row,
            ),
          ),
        ],
      ),
    );

  try {
    var livePresetId = 'mac';
    var liveLookId = 'mac';
    var liveBarMode = 'shown';
    var liveDockVisible = true;
    var liveBarLayout = Map<String, Object?>.of(ShellPreset.mac.bar);
    var liveDockLayout = Map<String, Object?>.of(ShellPreset.mac.dock);
    var dismissCount = 0;
    var afterCount = 0;

    ShellPersonaSnapshot capture() => ShellPersonaSnapshot(
      presetId: livePresetId,
      lookId: liveLookId,
      barMode: liveBarMode,
      dockVisible: liveDockVisible,
      barLayout: Map<String, Object?>.of(liveBarLayout),
      dockLayout: Map<String, Object?>.of(liveDockLayout),
    );

    ShellPersonaTargetState stateOf(ShellPreset p) => ShellPersonaTargetState(
      lookId: p.look,
      barMode: p.barMode,
      dockVisible: p.dockVisible,
      barLayout: p.bar,
      dockLayout: p.dock,
    );

    final testPresets = <ShellPreset>[ShellPreset.mac, synthTaskbar, synthTiling];

    // 1. Rapid stress switch across mac + dynamically registered personas.
    for (var round = 0; round < 5; round++) {
      for (final preset in testPresets) {
        final result = executeShellPersonaTransaction(
          before: capture(),
          target: preset,
          targetState: stateOf(preset),
          registry: shellManifestRegistry,
          dismissOverlays: () => dismissCount++,
          applyLook: (v) => liveLookId = v,
          applyPresetId: (v) => livePresetId = v,
          applyDockVisible: (v) => liveDockVisible = v,
          applyBarMode: (v) => liveBarMode = v,
          applyDockLayout: (v) => liveDockLayout = Map<String, Object?>.of(v),
          applyBarLayout: (v) => liveBarLayout = Map<String, Object?>.of(v),
          afterApply: () => afterCount++,
        );
        _expect(
          result.committed &&
              !result.rolledBack &&
              result.resolvedPresetId == preset.id &&
              result.resolvedManifestId == preset.id,
          'persona "${preset.id}" round $round commits cleanly',
        );
        _expect(
          livePresetId == preset.id && liveLookId == preset.look,
          'live state matches "${preset.id}"',
        );
      }
    }
    final expectedSwitches = 5 * testPresets.length;
    _expect(
      dismissCount == expectedSwitches,
      'overlay dismissal ran on every switch',
    );
    _expect(
      afterCount == expectedSwitches,
      'afterApply ran on every switch',
    );

    // 2. Mid-switch failure rolls back every field atomically to `before`.
    final beforeSnap = capture();
    final failed = executeShellPersonaTransaction(
      before: beforeSnap,
      target: synthTaskbar,
      targetState: stateOf(synthTaskbar),
      registry: shellManifestRegistry,
      dismissOverlays: () {},
      applyLook: (v) => liveLookId = v,
      applyPresetId: (v) => livePresetId = v,
      applyDockVisible: (v) => liveDockVisible = v,
      applyBarMode: (v) => liveBarMode = v,
      applyDockLayout: (v) => liveDockLayout = Map<String, Object?>.of(v),
      applyBarLayout: (v) {
        if (v['trayFold'] == 'popover') {
          throw StateError('simulated bar persistence failure');
        }
        liveBarLayout = Map<String, Object?>.of(v);
      },
    );
    _expect(
      !failed.committed && failed.rolledBack && failed.error != null,
      'simulated failure triggers atomic rollback',
    );
    _expect(
      livePresetId == beforeSnap.presetId &&
          liveLookId == beforeSnap.lookId &&
          liveBarMode == beforeSnap.barMode &&
          liveDockVisible == beforeSnap.dockVisible,
      'all live fields restored identically after rollback',
    );

    // 3. Anti-brick guard rescues hidden bar + hidden dock -> shown bar.
    final brickedState = ShellPersonaTargetState(
      lookId: 'mac',
      barMode: 'hidden',
      dockVisible: false,
      barLayout: synthTiling.bar,
      dockLayout: synthTiling.dock,
    );
    final rescued = executeShellPersonaTransaction(
      before: capture(),
      target: synthTiling,
      targetState: brickedState,
      registry: shellManifestRegistry,
      dismissOverlays: () {},
      applyLook: (v) => liveLookId = v,
      applyPresetId: (v) => livePresetId = v,
      applyDockVisible: (v) => liveDockVisible = v,
      applyBarMode: (v) => liveBarMode = v,
      applyDockLayout: (v) => liveDockLayout = Map<String, Object?>.of(v),
      applyBarLayout: (v) => liveBarLayout = Map<String, Object?>.of(v),
    );
    _expect(
      rescued.committed && rescued.rescuedBarMode && liveBarMode == 'shown',
      'empty-shell combination rescued to visible bar',
    );

    // 4. Empty registry rejects before mutating live state.
    final emptyRegistry = ShellManifestRegistry();
    final snapBeforeEmpty = capture();
    var mutated = false;
    final rejected = executeShellPersonaTransaction(
      before: snapBeforeEmpty,
      target: synthTaskbar,
      targetState: stateOf(synthTaskbar),
      registry: emptyRegistry,
      dismissOverlays: () => mutated = true,
      applyLook: (_) => mutated = true,
      applyPresetId: (_) => mutated = true,
      applyDockVisible: (_) => mutated = true,
      applyBarMode: (_) => mutated = true,
      applyDockLayout: (_) => mutated = true,
      applyBarLayout: (_) => mutated = true,
    );
    _expect(
      !rejected.committed && !rejected.rolledBack && !mutated,
      'invalid manifest rejected cleanly with zero live mutations',
    );

    // 5. Passive taskbar -> macOS queues mac.dock in pending and delivers it on mount.
    final rt = ShellSurfaceRuntimeStore().dockRuntime('primary');
    Map<String, Object?>? receivedByDock;
    void dockApplier(Map<String, Object?> changes) {
      receivedByDock = Map<String, Object?>.of(changes);
    }
    void passiveTaskbar(Map<String, Object?> _) {}

    rt.attach(dockApplier);
    rt.apply(synthTaskbar.dock);
    rt.detach(dockApplier);
    rt.attach(passiveTaskbar, consumesLayout: false);
    _expect(rt.attached, 'passive taskbar keeps dockRuntime.attached true for anti-brick guard');

    receivedByDock = null;
    rt.apply(ShellPreset.mac.dock);
    rt.attach(dockApplier);
    rt.detach(passiveTaskbar);
    _expect(
      receivedByDock != null &&
          receivedByDock!['shape'] == 'floating' &&
          (receivedByDock!['trailing'] as List?)?.contains('dock.trash') == true,
      'switching taskbar -> macOS delivers mac.dock to DockContainer on mount',
    );

    stdout.writeln('All shell_persona_transaction_test cases passed.');
  } finally {
    ShellPreset.unregisterBuiltin('synth_taskbar');
    ShellPreset.unregisterBuiltin('synth_tiling');
  }
}
