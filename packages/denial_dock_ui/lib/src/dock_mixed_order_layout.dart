import 'package:denial_flutter_sdk/services.dart' show ApplicationWindow;
import 'package:denial_module_engine/kit_module_schema.dart';

import 'dock_settings.dart';

/// Slot types produced when converting a unified DMS `dockOrder` sequence.
enum DockMixedSlotKind {
  app,
  appGroup,
  launcher,
  folder,
  file,
  shortcut,
  minimized,
  trash,
  divider,
  spacer,
  part,
}

/// Rendered slot entry mapped from [DockOrderItem] for [DockContainer].
class DockMixedSlot {
  const DockMixedSlot({
    required this.kind,
    this.entryIndex,
    this.appGroup,
    this.folder,
    this.file,
    this.shortcut,
    this.minimizedWindow,
    this.dividerKey,
    this.partId,
  });

  final DockMixedSlotKind kind;
  final int? entryIndex;
  final DockAppGroup? appGroup;
  final DockFolder? folder;
  final DockFile? file;
  final DockCustomShortcut? shortcut;
  final ApplicationWindow? minimizedWindow;
  final String? dividerKey;
  final String? partId;
}

/// Expands a non-null unified [dockOrder] list into ordered [DockMixedSlot]s
/// while strictly preserving interleaved apps, widgets, groups, folders,
/// minimized thumbnails, dividers, spacers, launcher, and trash.
List<DockMixedSlot> buildMixedDockSlots({
  required List<DockOrderItem> dockOrder,
  required int entryCount,
  required String Function(int index) entryAppId,
  required bool Function(int index) isPinned,
  required DockSettings settings,
  List<ApplicationWindow> minimized = const <ApplicationWindow>[],
}) {
  final pinnedByKey = <String, int>{};
  final runningIndices = <int>[];
  for (var i = 0; i < entryCount; i++) {
    if (isPinned(i)) {
      final rawId = entryAppId(i);
      pinnedByKey[normalizeAppId(rawId)] = i;
      pinnedByKey[appIdentity(rawId)] = i;
    } else {
      runningIndices.add(i);
    }
  }

  final groupsById = <String, DockAppGroup>{
    for (final g in settings.appGroups) g.id: g,
  };
  final folderByKey = <String, DockFolder>{
    for (final f in settings.folders) DockAccessoryKey.folderKey(f.path): f,
  };
  final fileByKey = <String, DockFile>{
    for (final f in settings.files) DockAccessoryKey.fileKey(f.path): f,
  };
  final shortcutByKey = <String, DockCustomShortcut>{
    for (final s in settings.customShortcuts)
      DockAccessoryKey.shortcutKey(s.id): s,
  };

  final emittedEntries = <int>{};
  final slots = <DockMixedSlot>[];

  void emitStacks() {
    if (settings.accessoryOrder.isEmpty) {
      for (final f in settings.folders) {
        slots.add(DockMixedSlot(kind: DockMixedSlotKind.folder, folder: f));
      }
      for (final f in settings.files) {
        slots.add(DockMixedSlot(kind: DockMixedSlotKind.file, file: f));
      }
      for (final s in settings.customShortcuts) {
        slots.add(
          DockMixedSlot(kind: DockMixedSlotKind.shortcut, shortcut: s),
        );
      }
      return;
    }
    final seenAcc = <String>{};
    for (final key in settings.accessoryOrder) {
      if (!seenAcc.add(key)) continue;
      if (folderByKey[key] case final folder?) {
        slots.add(
          DockMixedSlot(kind: DockMixedSlotKind.folder, folder: folder),
        );
      } else if (fileByKey[key] case final file?) {
        slots.add(DockMixedSlot(kind: DockMixedSlotKind.file, file: file));
      } else if (shortcutByKey[key] case final shortcut?) {
        slots.add(
          DockMixedSlot(kind: DockMixedSlotKind.shortcut, shortcut: shortcut),
        );
      }
    }
    for (final f in settings.folders) {
      if (seenAcc.add(DockAccessoryKey.folderKey(f.path))) {
        slots.add(DockMixedSlot(kind: DockMixedSlotKind.folder, folder: f));
      }
    }
    for (final f in settings.files) {
      if (seenAcc.add(DockAccessoryKey.fileKey(f.path))) {
        slots.add(DockMixedSlot(kind: DockMixedSlotKind.file, file: f));
      }
    }
    for (final s in settings.customShortcuts) {
      if (seenAcc.add(DockAccessoryKey.shortcutKey(s.id))) {
        slots.add(
          DockMixedSlot(kind: DockMixedSlotKind.shortcut, shortcut: s),
        );
      }
    }
  }

  for (final item in dockOrder) {
    switch (item.kind) {
      case DockOrderItemKind.app:
        final idx =
            pinnedByKey[appIdentity(item.refId)] ??
            pinnedByKey[normalizeAppId(item.refId)];
        if (idx != null && emittedEntries.add(idx)) {
          slots.add(DockMixedSlot(kind: DockMixedSlotKind.app, entryIndex: idx));
        }
      case DockOrderItemKind.appGroup:
        final group = groupsById[item.refId];
        if (group != null) {
          slots.add(
            DockMixedSlot(kind: DockMixedSlotKind.appGroup, appGroup: group),
          );
        }
      case DockOrderItemKind.widget:
        if (item.refId.trim().isNotEmpty) {
          slots.add(
            DockMixedSlot(kind: DockMixedSlotKind.part, partId: item.refId),
          );
        }
      case DockOrderItemKind.launcher:
        slots.add(const DockMixedSlot(kind: DockMixedSlotKind.launcher));
      case DockOrderItemKind.runningApps:
        for (final idx in runningIndices) {
          if (emittedEntries.add(idx)) {
            slots.add(
              DockMixedSlot(kind: DockMixedSlotKind.app, entryIndex: idx),
            );
          }
        }
      case DockOrderItemKind.stacks:
        emitStacks();
      case DockOrderItemKind.minimized:
        if (settings.showMinimizedWindows && minimized.isNotEmpty) {
          for (final win in minimized.take(6)) {
            slots.add(
              DockMixedSlot(
                kind: DockMixedSlotKind.minimized,
                minimizedWindow: win,
              ),
            );
          }
        }
      case DockOrderItemKind.trash:
        if (settings.showTrash) {
          slots.add(const DockMixedSlot(kind: DockMixedSlotKind.trash));
        }
      case DockOrderItemKind.divider:
        slots.add(
          DockMixedSlot(kind: DockMixedSlotKind.divider, dividerKey: item.id),
        );
      case DockOrderItemKind.spacer:
        slots.add(
          DockMixedSlot(kind: DockMixedSlotKind.spacer, dividerKey: item.id),
        );
    }
  }

  // Ensure any newly dragged/pinned app not yet synced into dockOrder appears
  // right after the last app item rather than vanishing mid-drag.
  var fallbackInsertAt = slots.lastIndexWhere(
    (s) => s.kind == DockMixedSlotKind.app || s.kind == DockMixedSlotKind.launcher,
  );
  fallbackInsertAt = fallbackInsertAt >= 0 ? fallbackInsertAt + 1 : 0;
  for (var i = 0; i < entryCount; i++) {
    if (isPinned(i) && !emittedEntries.contains(i)) {
      slots.insert(
        fallbackInsertAt++,
        DockMixedSlot(kind: DockMixedSlotKind.app, entryIndex: i),
      );
      emittedEntries.add(i);
    }
  }

  return slots;
}
