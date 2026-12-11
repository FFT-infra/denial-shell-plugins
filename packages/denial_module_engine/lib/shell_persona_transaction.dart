/// Pure-Dart atomic Persona switching transaction with manifest validation,
/// overlay dismissal, empty-shell anti-brick guard, and full snapshot rollback
/// on failure.
///
/// Kept strictly free of Flutter imports so unit tests execute under `dart`.
library;

import 'shell_preset.dart';
import 'shell_surface_manifest.dart';

/// Immutable capture of live shell state before a Persona switch begins.
class ShellPersonaSnapshot {
  const ShellPersonaSnapshot({
    required this.presetId,
    required this.lookId,
    required this.barMode,
    required this.dockVisible,
    required this.barLayout,
    required this.dockLayout,
  });

  final String presetId;
  final String lookId;
  final String barMode;
  final bool dockVisible;
  final Map<String, Object?>? barLayout;
  final Map<String, Object?>? dockLayout;
}

/// Outcome returned by [executeShellPersonaTransaction].
class ShellPersonaTransactionResult {
  const ShellPersonaTransactionResult({
    required this.committed,
    required this.rolledBack,
    required this.rescuedBarMode,
    required this.resolvedPresetId,
    required this.resolvedManifestId,
    this.error,
  });

  final bool committed;
  final bool rolledBack;
  final bool rescuedBarMode;
  final String resolvedPresetId;
  final String resolvedManifestId;
  final Object? error;
}

/// Resolved target layout fields for a Persona switch (e.g. from
/// `ShellPreset.recall(...)`).
class ShellPersonaTargetState {
  const ShellPersonaTargetState({
    required this.lookId,
    required this.barMode,
    required this.dockVisible,
    required this.barLayout,
    required this.dockLayout,
  });

  final String lookId;
  final String barMode;
  final bool? dockVisible;
  final Map<String, Object?> barLayout;
  final Map<String, Object?> dockLayout;
}

/// Executes an atomic Persona switch from [before] to [target] (resolved as
/// [targetState]).
///
/// Guarantees:
/// 1. Validates that [registry] resolves a manifest with at least one enabled
///    surface before mutating live state.
/// 2. Enforces the anti-brick invariant so `barMode == 'hidden'` and
///    `dockVisible == false` can never leave the desktop without chrome.
/// 3. Dismisses stale overlays from the outgoing Persona before mounting the
///    incoming Persona.
/// 4. Rolls back all applied state to [before] if any step throws.
ShellPersonaTransactionResult executeShellPersonaTransaction({
  required ShellPersonaSnapshot before,
  required ShellPreset target,
  required ShellPersonaTargetState targetState,
  required ShellManifestRegistry registry,
  required void Function() dismissOverlays,
  required void Function(String lookId) applyLook,
  required void Function(String presetId) applyPresetId,
  required void Function(bool dockVisible) applyDockVisible,
  required void Function(String barMode) applyBarMode,
  required void Function(Map<String, Object?> dockLayout) applyDockLayout,
  required void Function(Map<String, Object?> barLayout) applyBarLayout,
  void Function()? afterApply,
}) {
  final manifest = registry.resolveActive(target.id) ?? registry.resolve('mac');
  if (manifest == null || !manifest.surfaces.any((s) => s.enabled)) {
    return ShellPersonaTransactionResult(
      committed: false,
      rolledBack: false,
      rescuedBarMode: false,
      resolvedPresetId: before.presetId,
      resolvedManifestId: registry.resolveActive(before.presetId)?.id ?? 'mac',
      error: StateError(
        'No valid manifest with enabled surfaces for persona "${target.id}"',
      ),
    );
  }

  final nextDockVisible = targetState.dockVisible ?? before.dockVisible;
  var nextBarMode = targetState.barMode;
  var rescued = false;
  if (nextBarMode == 'hidden' && !nextDockVisible) {
    nextBarMode = 'shown';
    rescued = true;
  }

  try {
    dismissOverlays();
    applyLook(targetState.lookId);
    applyPresetId(target.id);
    applyDockVisible(nextDockVisible);
    applyBarMode(nextBarMode);
    applyDockLayout(targetState.dockLayout);
    applyBarLayout(targetState.barLayout);
    afterApply?.call();
    return ShellPersonaTransactionResult(
      committed: true,
      rolledBack: false,
      rescuedBarMode: rescued,
      resolvedPresetId: target.id,
      resolvedManifestId: manifest.id,
    );
  } on Object catch (error) {
    // Atomic rollback to previous snapshot.
    try {
      applyLook(before.lookId);
      applyPresetId(before.presetId);
      applyDockVisible(before.dockVisible);
      applyBarMode(before.barMode);
      if (before.dockLayout != null) {
        applyDockLayout(before.dockLayout!);
      }
      if (before.barLayout != null) {
        applyBarLayout(before.barLayout!);
      }
      afterApply?.call();
    } on Object {
      // Best-effort rollback completed.
    }
    return ShellPersonaTransactionResult(
      committed: false,
      rolledBack: true,
      rescuedBarMode: false,
      resolvedPresetId: before.presetId,
      resolvedManifestId: registry.resolveActive(before.presetId)?.id ?? 'mac',
      error: error,
    );
  }
}
