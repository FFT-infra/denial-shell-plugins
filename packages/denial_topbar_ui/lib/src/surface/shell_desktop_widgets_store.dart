import 'dart:convert';

import 'package:denial_design/kit_desktop_widgets.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

const String _kDesktopWidgetsStoreKey = 'desktopWidgets';
const String _kDesktopGeoStoreKey = 'desktopSurfaceGeo';

int _desktopWidgetSeq = 1;

/// Reactive list of user-added desktop layer widgets persisted in `kitStore`.
final ValueNotifier<List<KitDesktopWidgetItem>> userDesktopWidgets =
    ValueNotifier<List<KitDesktopWidgetItem>>(_readStoredDesktopWidgets());

/// Version counter bumped whenever any desktop surface's geometry changes
/// (drag, resize, reset, or undo/redo restore) so [ShellLayerHost] and
/// [DesktopEditOverlay] stay synchronized.
final ValueNotifier<int> desktopSurfaceGeoVersion = ValueNotifier<int>(0);

List<KitDesktopWidgetItem> _readStoredDesktopWidgets() {
  final raw = kitStore.read()[_kDesktopWidgetsStoreKey];
  if (raw is! List) return const <KitDesktopWidgetItem>[];
  final out = <KitDesktopWidgetItem>[];
  for (final item in raw) {
    final parsed = KitDesktopWidgetItem.fromJson(item);
    if (parsed != null) out.add(parsed);
  }
  return List<KitDesktopWidgetItem>.unmodifiable(out);
}

void _persistDesktopWidgets(List<KitDesktopWidgetItem> items) {
  kitStore.put(
    _kDesktopWidgetsStoreKey,
    <Map<String, Object?>>[for (final w in items) w.toJson()],
  );
  userDesktopWidgets.value = List<KitDesktopWidgetItem>.unmodifiable(items);
}

/// Returns JSON-serializable snapshot of all user desktop widgets for Edit Mode
/// Undo/Redo history.
List<Map<String, Object?>> snapshotUserDesktopWidgetsJson() =>
    <Map<String, Object?>>[for (final w in userDesktopWidgets.value) w.toJson()];

/// Restores the user desktop widget list from an Undo/Redo history snapshot.
void restoreUserDesktopWidgetsJson(List<Map<String, Object?>> rawList) {
  final parsed = <KitDesktopWidgetItem>[];
  for (final item in rawList) {
    final w = KitDesktopWidgetItem.fromJson(item);
    if (w != null) parsed.add(w);
  }
  _persistDesktopWidgets(parsed);
}

/// Deep-copies the current `desktopSurfaceGeo` map from `kitStore` for Undo/Redo.
Map<String, Object?> snapshotAllDesktopSurfaceGeo() {
  final raw = kitStore.read()[_kDesktopGeoStoreKey];
  if (raw is! Map) return const <String, Object?>{};
  final cloned = jsonDecode(jsonEncode(raw));
  return cloned is Map
      ? cloned.cast<String, Object?>()
      : const <String, Object?>{};
}

/// Restores `desktopSurfaceGeo` from an Undo/Redo snapshot and notifies hosts.
void restoreAllDesktopSurfaceGeo(Map<String, Object?> snap) {
  final cloned = jsonDecode(jsonEncode(snap));
  kitStore.put(
    _kDesktopGeoStoreKey,
    cloned is Map ? cloned : <String, Object?>{},
  );
  desktopSurfaceGeoVersion.value++;
}

/// Bumps [desktopSurfaceGeoVersion] after a drag, resize, or geometry reset.
void notifyDesktopSurfaceGeoChanged() {
  desktopSurfaceGeoVersion.value++;
}

/// Adds a new user desktop widget of [kind], persists it to `kitStore`, and
/// returns the created item.
KitDesktopWidgetItem addUserDesktopWidget(
  KitDesktopWidgetKind kind, {
  String? noteText,
}) {
  final now = DateTime.now().millisecondsSinceEpoch;
  final id = '${kind.id}_${now}_${_desktopWidgetSeq++}';
  final item = KitDesktopWidgetItem(
    id: id,
    kind: kind,
    title: kind.label,
    noteText: noteText ?? '',
  );
  _persistDesktopWidgets(<KitDesktopWidgetItem>[
    ...userDesktopWidgets.value,
    item,
  ]);
  return item;
}

/// Removes a user desktop widget by [id] (or [surfaceId]) and clears any
/// persisted geometry override for it.
bool removeUserDesktopWidget(String idOrSurfaceId) {
  final targetId = idOrSurfaceId.startsWith('user.desktop.')
      ? idOrSurfaceId.substring('user.desktop.'.length)
      : idOrSurfaceId;
  final cur = userDesktopWidgets.value;
  final next = cur.where((w) => w.id != targetId).toList(growable: false);
  if (next.length == cur.length) return false;
  _persistDesktopWidgets(next);

  final surfaceId = 'user.desktop.$targetId';
  final geoRoot = kitStore.read()[_kDesktopGeoStoreKey];
  if (geoRoot is Map) {
    var mutated = false;
    final nextRoot = <String, Object?>{};
    for (final entry in geoRoot.entries) {
      final key = entry.key.toString();
      if (entry.value is Map) {
        final outMap = Map<String, Object?>.from(
          (entry.value as Map).cast<String, Object?>(),
        );
        if (outMap.remove(surfaceId) != null) mutated = true;
        nextRoot[key] = outMap;
      } else {
        nextRoot[key] = entry.value;
      }
    }
    if (mutated) {
      kitStore.put(_kDesktopGeoStoreKey, nextRoot);
      desktopSurfaceGeoVersion.value++;
    }
  }
  return true;
}

/// Removes all user-added desktop widgets cleanly.
void clearAllUserDesktopWidgets() {
  if (userDesktopWidgets.value.isEmpty) return;
  _persistDesktopWidgets(const <KitDesktopWidgetItem>[]);
}

/// Converts user-added [KitDesktopWidgetItem] entries into declarative
/// `desktopLayer` [ShellSurfaceSpec] definitions ready for [ShellLayerHost].
List<ShellSurfaceSpec> buildUserDesktopWidgetSurfaces([
  List<KitDesktopWidgetItem>? items,
]) {
  final list = items ?? userDesktopWidgets.value;
  final out = <ShellSurfaceSpec>[];
  for (var i = 0; i < list.length; i++) {
    final item = list[i];
    final xNorm = (0.14 + (i % 3) * 0.24).clamp(0.08, 0.72).toDouble();
    final yNorm = (0.16 + (i ~/ 3) * 0.22).clamp(0.10, 0.72).toDouble();
    out.add(
      ShellSurfaceSpec(
        id: item.surfaceId,
        slot: '',
        role: ShellSurfaceRole.desktopLayer,
        layer: ShellSurfaceLayerSpec.desktop,
        placement: ShellSurfacePlacementSpec.relative(
          xNorm: xNorm,
          yNorm: yNorm,
          pivotX: 0.0,
          pivotY: 0.0,
          width: item.kind.defaultWidth,
          height: item.kind.defaultHeight,
        ),
        chrome: const ShellSurfaceChromeSpec(
          material: ShellSurfaceMaterial.blur,
          cornerRadius: 18,
          padding: 0,
        ),
        root: _buildDesktopWidgetRoot(item),
      ),
    );
  }
  return List<ShellSurfaceSpec>.unmodifiable(out);
}

KitModNode _buildDesktopWidgetRoot(KitDesktopWidgetItem item) {
  final prefix = item.id;
  switch (item.kind) {
    case KitDesktopWidgetKind.clock:
      return KitModNode(
        id: '${prefix}_root',
        kind: KitModNodeKind.column,
        padding: 14,
        gap: 6,
        children: <KitModNode>[
          KitModNode(
            id: '${prefix}_clock',
            kind: KitModNodeKind.atom,
            atomId: 'clock.digital',
          ),
          KitModNode(
            id: '${prefix}_date',
            kind: KitModNodeKind.text,
            text: '{{time.dateLong}}',
            fontSize: 12,
            colorRole: 'secondary',
          ),
        ],
      );
    case KitDesktopWidgetKind.weather:
      return KitModNode(
        id: '${prefix}_root',
        kind: KitModNodeKind.column,
        padding: 10,
        gap: 6,
        children: <KitModNode>[
          KitModNode(
            id: '${prefix}_weather',
            kind: KitModNodeKind.atom,
            atomId: 'weather.summary',
          ),
        ],
      );
    case KitDesktopWidgetKind.media:
      return KitModNode(
        id: '${prefix}_root',
        kind: KitModNodeKind.column,
        padding: 12,
        gap: 8,
        children: <KitModNode>[
          KitModNode(
            id: '${prefix}_player',
            kind: KitModNodeKind.atom,
            atomId: 'media.player',
          ),
          KitModNode(
            id: '${prefix}_spectrum',
            kind: KitModNodeKind.atom,
            atomId: 'media.spectrum_bars',
          ),
        ],
      );
    case KitDesktopWidgetKind.system:
      return KitModNode(
        id: '${prefix}_root',
        kind: KitModNodeKind.column,
        padding: 10,
        gap: 6,
        children: <KitModNode>[
          KitModNode(
            id: '${prefix}_vitals',
            kind: KitModNodeKind.atom,
            atomId: 'vitals.monitor',
          ),
        ],
      );
    case KitDesktopWidgetKind.note:
      return KitModNode(
        id: '${prefix}_root',
        kind: KitModNodeKind.column,
        padding: 14,
        gap: 8,
        children: <KitModNode>[
          KitModNode(
            id: '${prefix}_hdr',
            kind: KitModNodeKind.row,
            gap: 6,
            children: <KitModNode>[
              KitModNode(
                id: '${prefix}_icon',
                kind: KitModNodeKind.icon,
                icon: 'clipboard',
                fontSize: 14,
                colorRole: 'accent',
              ),
              KitModNode(
                id: '${prefix}_title',
                kind: KitModNodeKind.text,
                text: 'Quick Note',
                zhText: '便签',
                fontSize: 13,
                fontWeight: 'semibold',
              ),
            ],
          ),
          KitModNode(
            id: '${prefix}_body',
            kind: KitModNodeKind.text,
            text: item.noteText.isNotEmpty
                ? item.noteText
                : 'Desktop Edit Mode ready.\nDrag anywhere or resize from the corner handle.',
            zhText: item.noteText.isNotEmpty
                ? item.noteText
                : '桌面编辑模式已就绪。\n可任意拖动位置，或拖拽右下角调整尺寸。',
            fontSize: 12.5,
            colorRole: 'secondary',
            maxLines: 8,
          ),
        ],
      );
  }
}
