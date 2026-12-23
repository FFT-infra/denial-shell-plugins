import 'dart:async';

import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellActionEnvelope,
        ShellActionTarget,
        shellActions,
        shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;

/// Fires a shell action from any Omarchy surface.
void omarchyDispatch(
  String id, {
  Map<String, Object?> params = const <String, Object?>{},
  int? monitorId,
}) {
  unawaited(
    shellActions.dispatch(
      ShellActionEnvelope(
        id: id,
        params: params,
        target: monitorId == null
            ? null
            : ShellActionTarget(monitorId: monitorId),
      ),
    ),
  );
}

/// Resolves the live surface id registered for [slot] in the active manifest,
/// so per-output overrides and manifest renames still target the right panel.
String? omarchySurfaceIdForSlot(String slot) {
  final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
  return manifest?.surfaceBySlot(slot)?.id;
}

/// Toggles the surface bound to [slot] (`primaryPanel`, `notificationPanel`,
/// `launcherPanel`, `primaryOsd`).
void omarchyToggleSlot(String slot, {int? monitorId}) {
  final id = omarchySurfaceIdForSlot(slot);
  if (id == null || id.isEmpty) return;
  omarchyDispatch(
    'surface.toggle',
    params: <String, Object?>{'surfaceId': id},
    monitorId: monitorId,
  );
}

/// Opens the surface bound to [slot] without toggling it closed.
void omarchyOpenSlot(String slot, {int? monitorId}) {
  final id = omarchySurfaceIdForSlot(slot);
  if (id == null || id.isEmpty) return;
  omarchyDispatch(
    'surface.open',
    params: <String, Object?>{'surfaceId': id},
    monitorId: monitorId,
  );
}

/// Closes the surface bound to [slot].
void omarchyCloseSlot(String slot, {int? monitorId}) {
  final id = omarchySurfaceIdForSlot(slot);
  if (id == null || id.isEmpty) return;
  omarchyDispatch(
    'surface.close',
    params: <String, Object?>{'surfaceId': id},
    monitorId: monitorId,
  );
}

/// Short window label for the focused window: title, then app id's last
/// segment, then empty.
String omarchyWindowLabel(String? title, String? appId) {
  final t = (title ?? '').trim();
  if (t.isNotEmpty) return t;
  final id = (appId ?? '').trim();
  if (id.isNotEmpty) {
    final parts = id.split('.');
    final last = parts.isEmpty ? '' : parts.last;
    return last.isNotEmpty ? last : id;
  }
  return '';
}
