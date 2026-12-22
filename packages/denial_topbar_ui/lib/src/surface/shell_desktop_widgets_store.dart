import 'dart:convert';
import 'dart:math' as math;

import 'package:denial_design/desktop_snap_engine.dart';
import 'package:denial_design/kit_desktop_widgets.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart' show kitStyle;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

const String _kDesktopWidgetsStoreKey = 'desktopWidgets';
const String _kDesktopGeoStoreKey = 'desktopSurfaceGeo';
const String _kDesktopGridStoreKey = 'desktopEditGridEnabled';

int _desktopWidgetSeq = 1;

typedef DesktopSurfaceGeo = ({
  double? xNorm,
  double? yNorm,
  double? width,
  double? height,
  double? rotationDeg,
  int? zOrder,
});

typedef DesktopGroupDragPreview = ({
  String outputName,
  Set<String> ids,
  double dx,
  double dy,
});

/// Reactive list of user-added desktop layer widgets persisted in `kitStore`.
final ValueNotifier<List<KitDesktopWidgetItem>> userDesktopWidgets =
    ValueNotifier<List<KitDesktopWidgetItem>>(_readStoredDesktopWidgets());

/// Version counter bumped whenever any desktop surface's geometry changes
/// (drag, resize, reset, or undo/redo restore) so hosts stay synchronized.
final ValueNotifier<int> desktopSurfaceGeoVersion = ValueNotifier<int>(0);

/// Currently selected user desktop widget IDs during Desktop Edit Mode.
final ValueNotifier<Set<String>> selectedDesktopWidgetIds =
    ValueNotifier<Set<String>>(const <String>{});

/// Whether canvas grid snapping and visual alignment grid are enabled.
final ValueNotifier<bool> desktopEditGridEnabled = ValueNotifier<bool>(
  kitStore.read()[_kDesktopGridStoreKey] == true,
);

/// Active smart alignment guides emitted while dragging a desktop widget.
final ValueNotifier<List<DesktopSnapGuide>> activeDesktopSnapGuides =
    ValueNotifier<List<DesktopSnapGuide>>(const <DesktopSnapGuide>[]);

/// In-memory clipboard for `Cmd/Ctrl + C` / `Cmd/Ctrl + V` widget duplication.
final ValueNotifier<List<KitDesktopWidgetItem>> desktopWidgetClipboard =
    ValueNotifier<List<KitDesktopWidgetItem>>(const <KitDesktopWidgetItem>[]);

/// Live translation preview shared across multi-selected widgets during drag.
final ValueNotifier<DesktopGroupDragPreview?> activeDesktopGroupDrag =
    ValueNotifier<DesktopGroupDragPreview?>(null);

/// Active inline editor target widget ID (if any).
final ValueNotifier<String?> activeDesktopInlineEditorId =
    ValueNotifier<String?>(null);

final Map<String, ({double width, double height})> _outputSizes =
    <String, ({double width, double height})>{};
final Map<String, Map<String, DesktopRect>> _interactiveEditRects =
    <String, Map<String, DesktopRect>>{};
final Map<String, Map<String, DesktopRect>> _canvasWidgetBounds =
    <String, Map<String, DesktopRect>>{};

void setDesktopEditGridEnabled(bool enabled) {
  if (desktopEditGridEnabled.value == enabled) return;
  desktopEditGridEnabled.value = enabled;
  kitStore.put(_kDesktopGridStoreKey, enabled);
}

void setDesktopOutputSize(String outputName, double width, double height) {
  if (outputName.isEmpty || width <= 1 || height <= 1) return;
  _outputSizes[outputName] = (width: width, height: height);
}

({double width, double height})? desktopOutputSize(String outputName) =>
    _outputSizes[outputName] ??
    (_outputSizes.values.isNotEmpty ? _outputSizes.values.first : null);

void setDesktopWidgetEditBounds(
  String outputName,
  String widgetId, {
  required DesktopRect interactiveRect,
  required DesktopRect canvasRect,
}) {
  if (outputName.isEmpty || widgetId.isEmpty) return;
  _interactiveEditRects.putIfAbsent(outputName, () => <String, DesktopRect>{})[
    widgetId
  ] = interactiveRect;
  _canvasWidgetBounds.putIfAbsent(outputName, () => <String, DesktopRect>{})[
    widgetId
  ] = canvasRect;
}

void clearDesktopWidgetEditBounds(String outputName, String widgetId) {
  _interactiveEditRects[outputName]?.remove(widgetId);
  _canvasWidgetBounds[outputName]?.remove(widgetId);
}

List<DesktopRect> desktopWidgetInteractiveRectsForOutput(String outputName) {
  final map = _interactiveEditRects[outputName];
  if (map == null || map.isEmpty) return const <DesktopRect>[];
  return List<DesktopRect>.unmodifiable(map.values);
}

Map<String, DesktopRect> desktopWidgetCanvasBoundsForOutput(String outputName) {
  final map = _canvasWidgetBounds[outputName];
  if (map == null || map.isEmpty) return const <String, DesktopRect>{};
  return Map<String, DesktopRect>.unmodifiable(map);
}

String normalizeDesktopWidgetId(String idOrSurfaceId) =>
    idOrSurfaceId.startsWith('user.desktop.')
    ? idOrSurfaceId.substring('user.desktop.'.length)
    : idOrSurfaceId;

void selectDesktopWidget(
  String idOrSurfaceId, {
  bool additive = false,
  bool toggle = false,
}) {
  final id = normalizeDesktopWidgetId(idOrSurfaceId);
  if (id.isEmpty) return;
  final current = selectedDesktopWidgetIds.value;
  if (toggle) {
    final next = Set<String>.of(current);
    if (!next.add(id)) next.remove(id);
    selectedDesktopWidgetIds.value = Set<String>.unmodifiable(next);
    return;
  }
  if (additive) {
    if (current.contains(id)) return;
    selectedDesktopWidgetIds.value = Set<String>.unmodifiable(<String>{
      ...current,
      id,
    });
    return;
  }
  if (current.length == 1 && current.contains(id)) return;
  selectedDesktopWidgetIds.value = Set<String>.unmodifiable(<String>{id});
}

void setSelectedDesktopWidgets(Iterable<String> ids) {
  final next = <String>{
    for (final id in ids)
      if (normalizeDesktopWidgetId(id).isNotEmpty) normalizeDesktopWidgetId(id),
  };
  selectedDesktopWidgetIds.value = Set<String>.unmodifiable(next);
}

void clearDesktopWidgetSelection() {
  if (selectedDesktopWidgetIds.value.isNotEmpty) {
    selectedDesktopWidgetIds.value = const <String>{};
  }
  if (activeDesktopInlineEditorId.value != null) {
    activeDesktopInlineEditorId.value = null;
  }
}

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

/// Reads persisted normalized placement/size override for a `desktopLayer`
/// surface on [outputName], falling back to wildcard `'*'` when unset.
DesktopSurfaceGeo? readDesktopSurfaceGeo(String outputName, String surfaceId) {
  final root = kitStore.read()[_kDesktopGeoStoreKey];
  if (root is! Map) return null;
  Object? raw;
  final outBucket = root[outputName];
  if (outBucket is Map) {
    raw = outBucket[surfaceId];
  }
  if (raw == null) {
    final wildcard = root['*'];
    if (wildcard is Map) raw = wildcard[surfaceId];
  }
  final parsed = KitDesktopSurfaceGeo.fromJson(raw);
  if (parsed == null) return null;
  return (
    xNorm: parsed.xNorm,
    yNorm: parsed.yNorm,
    width: parsed.width,
    height: parsed.height,
    rotationDeg: parsed.rotationDeg,
    zOrder: parsed.zOrder,
  );
}

/// Persists normalized drag/resize/rotation/zOrder overrides for a
/// `desktopLayer` surface. Preserves `height: null` unless explicitly set.
void saveDesktopSurfaceGeo(
  String outputName,
  String surfaceId, {
  required double xNorm,
  required double yNorm,
  required double width,
  double? height,
  double? rotationDeg,
  int? zOrder,
  bool notify = true,
}) {
  final curRoot = kitStore.read()[_kDesktopGeoStoreKey];
  final nextRoot = <String, Object?>{
    if (curRoot is Map)
      for (final e in curRoot.entries) e.key.toString(): e.value,
  };
  final curOut = nextRoot[outputName];
  final nextOut = <String, Object?>{
    if (curOut is Map)
      for (final e in curOut.entries) e.key.toString(): e.value,
  };
  final existing = KitDesktopSurfaceGeo.fromJson(nextOut[surfaceId]);
  nextOut[surfaceId] = KitDesktopSurfaceGeo(
    xNorm: xNorm,
    yNorm: yNorm,
    width: width,
    height: height,
    rotationDeg: rotationDeg ?? existing?.rotationDeg,
    zOrder: zOrder ?? existing?.zOrder,
  ).toJson();
  nextRoot[outputName] = nextOut;
  kitStore.put(_kDesktopGeoStoreKey, nextRoot);
  if (notify) {
    desktopSurfaceGeoVersion.value++;
  }
}

/// Clears any persisted drag/resize geometry override for [surfaceId].
void clearDesktopSurfaceGeo(String outputName, String surfaceId) {
  final curRoot = kitStore.read()[_kDesktopGeoStoreKey];
  if (curRoot is! Map) return;
  final nextRoot = <String, Object?>{
    for (final e in curRoot.entries) e.key.toString(): e.value,
  };
  var mutated = false;
  for (final key in <String>{outputName, '*'}) {
    final curOut = nextRoot[key];
    if (curOut is Map && curOut.containsKey(surfaceId)) {
      final nextOut = <String, Object?>{
        for (final e in curOut.entries) e.key.toString(): e.value,
      }..remove(surfaceId);
      nextRoot[key] = nextOut;
      mutated = true;
    }
  }
  if (!mutated) return;
  kitStore.put(_kDesktopGeoStoreKey, nextRoot);
  desktopSurfaceGeoVersion.value++;
}

/// Returns JSON-serializable snapshot of all user desktop widgets for Undo/Redo.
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
  final validIds = <String>{for (final w in parsed) w.id};
  final nextSel = selectedDesktopWidgetIds.value.where(validIds.contains).toSet();
  if (nextSel.length != selectedDesktopWidgetIds.value.length) {
    selectedDesktopWidgetIds.value = Set<String>.unmodifiable(nextSel);
  }
  final editorId = activeDesktopInlineEditorId.value;
  if (editorId != null && !validIds.contains(editorId)) {
    activeDesktopInlineEditorId.value = null;
  }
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

({double width, double? height}) desktopWidgetDefaultDimensions(
  KitDesktopWidgetItem item,
) {
  if (kitStyle.value.chrome.macWidgetGrid) {
    final sizeKey = item.normalizedSizePreset;
    if (sizeKey == 'S') return (width: 164.0, height: 164.0);
    if (sizeKey == 'L') return (width: 344.0, height: 344.0);
    if (item.widgetId.isNotEmpty) {
      final spec = kitWidgetRegistry.byId(item.widgetId);
      final defSize = spec?.defaultSize ?? KitWidgetSize.medium;
      if (defSize.w == 1 && defSize.h == 1) {
        return (width: 164.0, height: 164.0);
      }
      if (defSize.w >= 2 && defSize.h >= 2) {
        return (width: 344.0, height: 344.0);
      }
    }
    return (width: 344.0, height: 164.0);
  }
  if (item.widgetId.isNotEmpty) {
    final spec = kitWidgetRegistry.byId(item.widgetId);
    final defSize = spec?.defaultSize ?? KitWidgetSize.medium;
    final baseW = defSize.w == 1 ? 184.0 : 332.0;
    final baseH = defSize.h == 1 ? 178.0 : 324.0;
    return DesktopSnapEngine.sizeForPreset(
      item.normalizedSizePreset,
      defaultWidth: baseW,
      defaultHeight: baseH,
    );
  }
  return DesktopSnapEngine.sizeForPreset(
    item.normalizedSizePreset,
    defaultWidth: item.kind.defaultWidth,
    defaultHeight: item.kind.defaultHeight,
  );
}

int _nextDesktopZOrder() {
  var maxZ = -1;
  for (final item in userDesktopWidgets.value) {
    if (item.zOrder > maxZ) maxZ = item.zOrder;
  }
  return maxZ + 1;
}

List<DesktopRect> _occupiedBoundsOnOutput({
  required String outputName,
  required double outputWidth,
  required double outputHeight,
  String? excludeWidgetId,
}) {
  final liveMap = _canvasWidgetBounds[outputName];
  if (liveMap != null && liveMap.isNotEmpty) {
    return <DesktopRect>[
      for (final e in liveMap.entries)
        if (e.key != excludeWidgetId) e.value,
    ];
  }
  final occupied = <DesktopRect>[];
  final items = userDesktopWidgets.value;
  for (var i = 0; i < items.length; i++) {
    final w = items[i];
    if (w.id == excludeWidgetId) continue;
    final matches =
        w.outputName == outputName ||
        (w.outputName.isEmpty && outputName.isEmpty) ||
        w.outputName.isEmpty;
    if (!matches) continue;
    final dims = desktopWidgetDefaultDimensions(w);
    final geo = readDesktopSurfaceGeo(outputName, w.surfaceId);
    final width = geo?.width ?? dims.width;
    final height = geo?.height ?? dims.height ?? 160.0;
    final xNorm = geo?.xNorm ?? (0.10 + (i % 3) * 0.26).clamp(0.05, 0.72);
    final yNorm = geo?.yNorm ?? (0.12 + (i ~/ 3) * 0.24).clamp(0.08, 0.72);
    occupied.add(
      DesktopRect(
        left: xNorm * outputWidth,
        top: yNorm * outputHeight,
        width: width,
        height: height,
      ),
    );
  }
  return occupied;
}

/// Adds a new user desktop widget of [kind], persists it to `kitStore` with
/// non-overlapping placement on [outputName], and returns the created item.
KitDesktopWidgetItem addUserDesktopWidget(
  KitDesktopWidgetKind kind, {
  String? noteText,
  String outputName = '',
  String widgetId = '',
  Map<String, Object?> options = const <String, Object?>{},
  String sizePreset = 'M',
  double rotationDeg = 0.0,
  double? outputWidth,
  double? outputHeight,
  double? xNorm,
  double? yNorm,
}) {
  final cleanWidgetId = widgetId.trim();
  final spec = cleanWidgetId.isNotEmpty
      ? kitWidgetRegistry.byId(cleanWidgetId)
      : null;
  final now = DateTime.now().millisecondsSinceEpoch;
  final idPrefix = cleanWidgetId.isNotEmpty ? cleanWidgetId : kind.id;
  final id = '${idPrefix}_${now}_${_desktopWidgetSeq++}';
  final effectiveOptions = <String, Object?>{
    if (spec != null) ...spec.defaultOptions,
    ...options,
    if (noteText != null && noteText.isNotEmpty) 'noteText': noteText,
  };
  final item = KitDesktopWidgetItem(
    id: id,
    kind: kind,
    title: spec?.title ?? kind.label,
    noteText: noteText ?? effectiveOptions['noteText']?.toString() ?? '',
    outputName: outputName.trim(),
    widgetId: cleanWidgetId,
    options: effectiveOptions,
    rotationDeg: rotationDeg,
    zOrder: _nextDesktopZOrder(),
    sizePreset: sizePreset,
  );

  final outSize =
      (outputWidth != null && outputHeight != null)
      ? (width: outputWidth, height: outputHeight)
      : (desktopOutputSize(item.outputName) ?? (width: 1440.0, height: 900.0));
  final dims = desktopWidgetDefaultDimensions(item);
  final placed = (xNorm != null && yNorm != null)
      ? (
          xNorm: xNorm.clamp(0.0, 1.0).toDouble(),
          yNorm: yNorm.clamp(0.0, 1.0).toDouble(),
        )
      : DesktopSnapEngine.findNonOverlappingPlacement(
          width: dims.width,
          height: dims.height ?? 160.0,
          outputWidth: outSize.width,
          outputHeight: outSize.height,
          occupied: _occupiedBoundsOnOutput(
            outputName: item.outputName,
            outputWidth: outSize.width,
            outputHeight: outSize.height,
          ),
        );

  final bucket = item.outputName.isNotEmpty ? item.outputName : '*';
  saveDesktopSurfaceGeo(
    bucket,
    item.surfaceId,
    xNorm: placed.xNorm,
    yNorm: placed.yNorm,
    width: dims.width,
    height: dims.height,
    rotationDeg: item.normalizedRotationDeg,
    zOrder: item.zOrder,
    notify: false,
  );
  _persistDesktopWidgets(<KitDesktopWidgetItem>[
    ...userDesktopWidgets.value,
    item,
  ]);
  selectDesktopWidget(item.id);
  desktopSurfaceGeoVersion.value++;
  return item;
}

/// Adds any widget from [kitWidgetRegistry] onto the desktop canvas.
KitDesktopWidgetItem addRegistryDesktopWidget(
  String widgetId, {
  String outputName = '',
  Map<String, Object?> options = const <String, Object?>{},
  String sizePreset = 'M',
  double rotationDeg = 0.0,
  double? outputWidth,
  double? outputHeight,
  double? xNorm,
  double? yNorm,
}) => addUserDesktopWidget(
  KitDesktopWidgetKind.inferForWidgetId(widgetId),
  outputName: outputName,
  widgetId: widgetId,
  options: options,
  sizePreset: sizePreset,
  rotationDeg: rotationDeg,
  outputWidth: outputWidth,
  outputHeight: outputHeight,
  xNorm: xNorm,
  yNorm: yNorm,
);

/// Updates an existing desktop widget item in place and persists changes.
KitDesktopWidgetItem? updateUserDesktopWidget(
  String idOrSurfaceId,
  KitDesktopWidgetItem Function(KitDesktopWidgetItem current) change,
) {
  final targetId = normalizeDesktopWidgetId(idOrSurfaceId);
  final cur = userDesktopWidgets.value;
  final idx = cur.indexWhere((w) => w.id == targetId);
  if (idx < 0) return null;
  final updated = change(cur[idx]);
  if (updated == cur[idx]) return updated;
  final next = List<KitDesktopWidgetItem>.of(cur);
  next[idx] = updated;
  _persistDesktopWidgets(next);
  return updated;
}

/// Brings [idOrSurfaceId] to the top of desktop widget z-order.
void bringDesktopWidgetToFront(String idOrSurfaceId) {
  final targetId = normalizeDesktopWidgetId(idOrSurfaceId);
  final cur = userDesktopWidgets.value;
  if (cur.length <= 1) return;
  var maxZ = cur.first.zOrder;
  for (final w in cur) {
    if (w.zOrder > maxZ) maxZ = w.zOrder;
  }
  updateUserDesktopWidget(targetId, (w) => w.copyWith(zOrder: maxZ + 1));
}

/// Sends [idOrSurfaceId] to the bottom of desktop widget z-order.
void sendDesktopWidgetToBack(String idOrSurfaceId) {
  final targetId = normalizeDesktopWidgetId(idOrSurfaceId);
  final cur = userDesktopWidgets.value;
  if (cur.length <= 1) return;
  var minZ = cur.first.zOrder;
  for (final w in cur) {
    if (w.zOrder < minZ) minZ = w.zOrder;
  }
  updateUserDesktopWidget(targetId, (w) => w.copyWith(zOrder: minZ - 1));
}

/// Duplicates all desktop widgets matching [ids] with clean non-overlapping
/// offsets and selects the newly created copies.
List<KitDesktopWidgetItem> duplicateDesktopWidgets(
  Iterable<String> ids, {
  String? targetOutputName,
  double? outputWidth,
  double? outputHeight,
}) {
  final idSet = <String>{for (final id in ids) normalizeDesktopWidgetId(id)};
  if (idSet.isEmpty) return const <KitDesktopWidgetItem>[];
  final created = <KitDesktopWidgetItem>[];
  final snapshot = List<KitDesktopWidgetItem>.of(userDesktopWidgets.value);
  for (final src in snapshot) {
    if (!idSet.contains(src.id)) continue;
    final outName = targetOutputName ?? src.outputName;
    final outSize =
        (outputWidth != null && outputHeight != null)
        ? (width: outputWidth, height: outputHeight)
        : (desktopOutputSize(outName) ?? (width: 1440.0, height: 900.0));
    final geo = readDesktopSurfaceGeo(
      outName.isNotEmpty ? outName : '*',
      src.surfaceId,
    );
    final dims = desktopWidgetDefaultDimensions(src);
    final width = geo?.width ?? dims.width;
    final xNorm = geo?.xNorm != null
        ? (geo!.xNorm! + 0.03).clamp(0.02, 0.86).toDouble()
        : null;
    final yNorm = geo?.yNorm != null
        ? (geo!.yNorm! + 0.03).clamp(0.02, 0.86).toDouble()
        : null;
    final copy = addUserDesktopWidget(
      src.kind,
      noteText: src.effectiveNoteText,
      outputName: outName,
      widgetId: src.widgetId,
      options: src.options,
      sizePreset: src.normalizedSizePreset,
      rotationDeg: src.normalizedRotationDeg,
      outputWidth: outSize.width,
      outputHeight: outSize.height,
      xNorm: xNorm,
      yNorm: yNorm,
    );
    final updatedCopy = updateUserDesktopWidget(
      copy.id,
      (c) => c.copyWith(title: src.title),
    );
    if (geo?.height != null || geo?.width != null) {
      saveDesktopSurfaceGeo(
        outName.isNotEmpty ? outName : '*',
        copy.surfaceId,
        xNorm: xNorm ?? 0.2,
        yNorm: yNorm ?? 0.2,
        width: width,
        height: geo?.height ?? dims.height,
        rotationDeg: src.normalizedRotationDeg,
        zOrder: copy.zOrder,
        notify: false,
      );
    }
    created.add(updatedCopy ?? copy);
  }
  if (created.isNotEmpty) {
    setSelectedDesktopWidgets(<String>[for (final w in created) w.id]);
    desktopSurfaceGeoVersion.value++;
  }
  return created;
}

/// Copies currently selected desktop widgets into [desktopWidgetClipboard].
void copySelectedDesktopWidgets() {
  final sel = selectedDesktopWidgetIds.value;
  if (sel.isEmpty) return;
  desktopWidgetClipboard.value = List<KitDesktopWidgetItem>.unmodifiable(<
    KitDesktopWidgetItem
  >[
    for (final w in userDesktopWidgets.value)
      if (sel.contains(w.id)) w,
  ]);
}

/// Pastes [desktopWidgetClipboard] items onto [targetOutputName].
List<KitDesktopWidgetItem> pasteDesktopWidgets({
  String targetOutputName = '',
  double? outputWidth,
  double? outputHeight,
}) {
  final clip = desktopWidgetClipboard.value;
  if (clip.isEmpty) return const <KitDesktopWidgetItem>[];
  final created = <KitDesktopWidgetItem>[];
  for (final src in clip) {
    final item = addUserDesktopWidget(
      src.kind,
      noteText: src.effectiveNoteText,
      outputName: targetOutputName.isNotEmpty
          ? targetOutputName
          : src.outputName,
      widgetId: src.widgetId,
      options: src.options,
      sizePreset: src.normalizedSizePreset,
      rotationDeg: src.normalizedRotationDeg,
      outputWidth: outputWidth,
      outputHeight: outputHeight,
    );
    final titled = updateUserDesktopWidget(
      item.id,
      (c) => c.copyWith(title: src.title),
    );
    created.add(titled ?? item);
  }
  setSelectedDesktopWidgets(<String>[for (final w in created) w.id]);
  return created;
}

/// Moves a desktop widget to [targetOutputName], migrating its geometry bucket.
bool moveDesktopWidgetToOutput(
  String idOrSurfaceId,
  String targetOutputName, {
  double? xNorm,
  double? yNorm,
}) {
  final targetId = normalizeDesktopWidgetId(idOrSurfaceId);
  final existing = userDesktopWidgets.value
      .where((w) => w.id == targetId)
      .firstOrNull;
  if (existing == null) return false;
  final prevOutput = existing.outputName;
  final prevGeo = readDesktopSurfaceGeo(
    prevOutput.isNotEmpty ? prevOutput : '*',
    existing.surfaceId,
  );
  final dims = desktopWidgetDefaultDimensions(existing);
  final outSize = desktopOutputSize(targetOutputName) ??
      (width: 1440.0, height: 900.0);
  final nextPlaced = (xNorm != null && yNorm != null)
      ? (
          xNorm: xNorm.clamp(0.0, 1.0).toDouble(),
          yNorm: yNorm.clamp(0.0, 1.0).toDouble(),
        )
      : DesktopSnapEngine.findNonOverlappingPlacement(
          width: prevGeo?.width ?? dims.width,
          height: prevGeo?.height ?? dims.height ?? 160.0,
          outputWidth: outSize.width,
          outputHeight: outSize.height,
          occupied: _occupiedBoundsOnOutput(
            outputName: targetOutputName,
            outputWidth: outSize.width,
            outputHeight: outSize.height,
            excludeWidgetId: existing.id,
          ),
        );
  if (prevOutput.isNotEmpty && prevOutput != targetOutputName) {
    clearDesktopSurfaceGeo(prevOutput, existing.surfaceId);
  }
  saveDesktopSurfaceGeo(
    targetOutputName.isNotEmpty ? targetOutputName : '*',
    existing.surfaceId,
    xNorm: nextPlaced.xNorm,
    yNorm: nextPlaced.yNorm,
    width: prevGeo?.width ?? dims.width,
    height: prevGeo?.height ?? dims.height,
    rotationDeg: existing.normalizedRotationDeg,
    zOrder: existing.zOrder,
    notify: false,
  );
  updateUserDesktopWidget(
    targetId,
    (cur) => cur.copyWith(outputName: targetOutputName.trim()),
  );
  desktopSurfaceGeoVersion.value++;
  return true;
}

/// Nudges all selected desktop widgets by ([dx], [dy]) logical pixels.
void nudgeSelectedDesktopWidgets(
  double dx,
  double dy, {
  String? outputName,
  double? outputWidth,
  double? outputHeight,
}) {
  final sel = selectedDesktopWidgetIds.value;
  if (sel.isEmpty || (dx == 0 && dy == 0)) return;
  var mutated = false;
  for (final item in userDesktopWidgets.value) {
    if (!sel.contains(item.id)) continue;
    final outName = outputName != null && item.outputName.isEmpty
        ? outputName
        : (item.outputName.isNotEmpty ? item.outputName : (outputName ?? '*'));
    final size = (outputWidth != null && outputHeight != null)
        ? (width: outputWidth, height: outputHeight)
        : (desktopOutputSize(outName) ?? (width: 1440.0, height: 900.0));
    final geo = readDesktopSurfaceGeo(outName, item.surfaceId);
    final dims = desktopWidgetDefaultDimensions(item);
    final w = geo?.width ?? dims.width;
    final h = geo?.height ?? dims.height ?? 160.0;
    final curX = (geo?.xNorm ?? 0.14) * size.width;
    final curY = (geo?.yNorm ?? 0.16) * size.height;
    final clamped = DesktopSnapEngine.clampRotatedCenterToOutput(
      cx: curX + w * 0.5 + dx,
      cy: curY + h * 0.5 + dy,
      width: w,
      height: h,
      rotationDeg: item.normalizedRotationDeg,
      outputWidth: size.width,
      outputHeight: size.height,
    );
    final nextLeft = clamped.cx - w * 0.5;
    final nextTop = clamped.cy - h * 0.5;
    saveDesktopSurfaceGeo(
      outName,
      item.surfaceId,
      xNorm: (nextLeft / math.max(1.0, size.width)).clamp(0.0, 1.0).toDouble(),
      yNorm: (nextTop / math.max(1.0, size.height)).clamp(0.0, 1.0).toDouble(),
      width: w,
      height: geo?.height ?? dims.height,
      rotationDeg: item.normalizedRotationDeg,
      zOrder: item.zOrder,
      notify: false,
    );
    mutated = true;
  }
  if (mutated) {
    desktopSurfaceGeoVersion.value++;
  }
}

/// Removes a batch of desktop widgets by ID or `surfaceId`.
int removeDesktopWidgets(Iterable<String> idsOrSurfaceIds) {
  final targets = <String>{
    for (final raw in idsOrSurfaceIds)
      if (normalizeDesktopWidgetId(raw).isNotEmpty)
        normalizeDesktopWidgetId(raw),
  };
  if (targets.isEmpty) return 0;
  final cur = userDesktopWidgets.value;
  final next = cur
      .where((w) => !targets.contains(w.id))
      .toList(growable: false);
  final removedCount = cur.length - next.length;
  if (removedCount <= 0) return 0;
  _persistDesktopWidgets(next);

  final nextSel = selectedDesktopWidgetIds.value
      .where((id) => !targets.contains(id))
      .toSet();
  selectedDesktopWidgetIds.value = Set<String>.unmodifiable(nextSel);
  if (activeDesktopInlineEditorId.value != null &&
      targets.contains(activeDesktopInlineEditorId.value)) {
    activeDesktopInlineEditorId.value = null;
  }

  final geoRoot = kitStore.read()[_kDesktopGeoStoreKey];
  if (geoRoot is Map) {
    var mutated = false;
    final nextRoot = <String, Object?>{};
    final surfaceIds = <String>{for (final id in targets) 'user.desktop.$id'};
    for (final entry in geoRoot.entries) {
      final key = entry.key.toString();
      if (entry.value is Map) {
        final outMap = Map<String, Object?>.from(
          (entry.value as Map).cast<String, Object?>(),
        );
        for (final sid in surfaceIds) {
          if (outMap.remove(sid) != null) mutated = true;
        }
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
  return removedCount;
}

/// Removes a single user desktop widget by [idOrSurfaceId].
bool removeUserDesktopWidget(String idOrSurfaceId) =>
    removeDesktopWidgets(<String>[idOrSurfaceId]) > 0;

/// Removes all user-added desktop widgets and their persisted geometry cleanly.
void clearAllUserDesktopWidgets() {
  final hadWidgets = userDesktopWidgets.value.isNotEmpty;
  if (hadWidgets) {
    _persistDesktopWidgets(const <KitDesktopWidgetItem>[]);
  }
  final curRoot = kitStore.read()[_kDesktopGeoStoreKey];
  if (curRoot is Map && curRoot.isNotEmpty) {
    final nextRoot = <String, Object?>{};
    var geoRemoved = false;
    for (final entry in curRoot.entries) {
      final outKey = entry.key.toString();
      if (entry.value is! Map) {
        nextRoot[outKey] = entry.value;
        continue;
      }
      final bucket = entry.value as Map;
      final kept = <String, Object?>{};
      for (final item in bucket.entries) {
        final sid = item.key.toString();
        if (sid.startsWith('user.desktop.')) {
          geoRemoved = true;
        } else {
          kept[sid] = item.value;
        }
      }
      if (kept.isNotEmpty) {
        nextRoot[outKey] = kept;
      }
    }
    if (geoRemoved) {
      kitStore.put(
        _kDesktopGeoStoreKey,
        nextRoot.isEmpty ? null : nextRoot,
      );
      desktopSurfaceGeoVersion.value++;
    }
  }
  clearDesktopWidgetSelection();
}

/// Returns widgets assigned to [outputName] (or primary when `outputName` is
/// empty), sorted in ascending [KitDesktopWidgetItem.zOrder].
List<KitDesktopWidgetItem> desktopWidgetsForOutput(
  String outputName, {
  required bool isMainOutput,
}) {
  final indexed = <({int index, KitDesktopWidgetItem item})>[];
  final items = userDesktopWidgets.value;
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    final matches =
        item.outputName == outputName ||
        (item.outputName.isEmpty && isMainOutput);
    if (matches) {
      indexed.add((index: i, item: item));
    }
  }
  indexed.sort((a, b) {
    final z = a.item.zOrder.compareTo(b.item.zOrder);
    return z != 0 ? z : a.index.compareTo(b.index);
  });
  return List<KitDesktopWidgetItem>.unmodifiable(<KitDesktopWidgetItem>[
    for (final entry in indexed) entry.item,
  ]);
}

/// Converts user-added [KitDesktopWidgetItem] entries into declarative
/// `desktopLayer` [ShellSurfaceSpec] definitions ready for [ShellLayerHost].
List<ShellSurfaceSpec> buildUserDesktopWidgetSurfaces([
  List<KitDesktopWidgetItem>? items,
]) {
  final rawList = items ?? userDesktopWidgets.value;
  final indexed = <({int index, KitDesktopWidgetItem item})>[
    for (var i = 0; i < rawList.length; i++) (index: i, item: rawList[i]),
  ]..sort((a, b) {
      final z = a.item.zOrder.compareTo(b.item.zOrder);
      return z != 0 ? z : a.index.compareTo(b.index);
    });

  final out = <ShellSurfaceSpec>[];
  for (var i = 0; i < indexed.length; i++) {
    final item = indexed[i].item;
    final dims = desktopWidgetDefaultDimensions(item);
    final xNorm = (0.14 + (i % 3) * 0.24).clamp(0.08, 0.72).toDouble();
    final yNorm = (0.16 + (i ~/ 3) * 0.22).clamp(0.10, 0.72).toDouble();
    final selector = item.outputName.isNotEmpty
        ? ShellOutputSelector(
            scope: ShellOutputScope.include,
            names: <String>[item.outputName],
          )
        : const ShellOutputSelector(scope: ShellOutputScope.primary);
    out.add(
      ShellSurfaceSpec(
        id: item.surfaceId,
        slot: '',
        role: ShellSurfaceRole.desktopLayer,
        layer: ShellSurfaceLayerSpec.desktop,
        outputs: selector,
        placement: ShellSurfacePlacementSpec.relative(
          xNorm: xNorm,
          yNorm: yNorm,
          pivotX: 0.0,
          pivotY: 0.0,
          width: dims.width,
          height: dims.height,
        ),
        chrome: ShellSurfaceChromeSpec(
          material: ShellSurfaceMaterial.blur,
          cornerRadius: kitStyle.value.chrome.macWidgetGrid ? 28 : 18,
          padding: 0,
        ),
        config: <String, Object?>{
          'desktopWidgetId': item.id,
          'rotationDeg': item.normalizedRotationDeg,
          'zOrder': item.zOrder,
          'sizePreset': item.normalizedSizePreset,
          'widgetId': item.widgetId,
        },
        root: _buildDesktopWidgetRoot(item),
      ),
    );
  }
  return List<ShellSurfaceSpec>.unmodifiable(out);
}

KitModNode _buildDesktopWidgetRoot(KitDesktopWidgetItem item) {
  final prefix = item.id;
  if (item.widgetId.isNotEmpty) {
    return KitModNode(
      id: '${prefix}_registry',
      kind: KitModNodeKind.atom,
      atomId: 'desktop.registry_widget',
      atomOptions: <String, Object?>{
        'itemId': item.id,
        'widgetId': item.widgetId,
        'sizePreset': item.normalizedSizePreset,
        'options': item.options,
      },
    );
  }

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
            atomOptions: item.options,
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
            atomOptions: item.options,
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
        id: '${prefix}_note',
        kind: KitModNodeKind.atom,
        atomId: 'desktop.note_card',
        atomOptions: <String, Object?>{
          'itemId': item.id,
          'title': item.title,
          'noteText': item.effectiveNoteText,
          ...item.options,
        },
      );
  }
}
