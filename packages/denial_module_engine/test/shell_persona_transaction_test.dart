import 'dart:io';

import 'package:denial_module_engine/core_shell_manifests.dart';
import 'package:denial_module_engine/shell_persona_transaction.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('shell_persona_transaction_test: $message');
  }
}

void main() {
  registerCoreShellManifests();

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

  // 1. 25-cycle rapid stress switch across all 5 flagship personas.
  for (var round = 0; round < 5; round++) {
    for (final preset in ShellPreset.all) {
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
  _expect(dismissCount == 25, 'overlay dismissal ran on every switch');
  _expect(afterCount == 25, 'afterApply ran on every switch');

  // 2. Mid-switch failure rolls back every field atomically to `before`.
  final beforeSnap = capture();
  final failed = executeShellPersonaTransaction(
    before: beforeSnap,
    target: ShellPreset.taskbar,
    targetState: stateOf(ShellPreset.taskbar),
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
    lookId: 'omarchy',
    barMode: 'hidden',
    dockVisible: false,
    barLayout: ShellPreset.omarchy.bar,
    dockLayout: ShellPreset.omarchy.dock,
  );
  final rescued = executeShellPersonaTransaction(
    before: capture(),
    target: ShellPreset.omarchy,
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
    target: ShellPreset.taskbar,
    targetState: stateOf(ShellPreset.taskbar),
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

  stdout.writeln('All shell_persona_transaction_test cases passed.');
}
