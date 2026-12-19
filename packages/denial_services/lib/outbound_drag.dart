import 'dart:async';

import 'package:denial_flutter_sdk/models.dart'
    show ClipboardHistoryEntry, ClipboardHistorySnapshot;
import 'package:denial_flutter_sdk/system_services.dart'
    show ClipboardHistoryService;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import 'detached_run.dart';
import 'outbound_drag_helpers.dart';
import 'wayland_display.dart';

export 'outbound_drag_helpers.dart';

/// Detailed outcome of a compositor-backed outbound Wayland drag launch so the
/// caller can restore the user's prior clipboard entry and remove any temporary
/// staged entry once the drag finishes.
class ShellOutboundDragResult {
  const ShellOutboundDragResult({
    required this.ok,
    this.stagedEntryId,
    this.previousActiveId,
  });

  static const ShellOutboundDragResult failed = ShellOutboundDragResult(
    ok: false,
  );

  final bool ok;
  final int? stagedEntryId;
  final int? previousActiveId;

  bool get createdTemporaryEntry =>
      ok && stagedEntryId != null && stagedEntryId != previousActiveId;
}

/// Pure-Dart helpers and native Wayland/XWayland outbound drag launcher backed
/// by Denial's compositor-owned `ClipboardHistoryService.startDrag`.
abstract final class ShellOutboundDrag {
  /// Returns whether [path] has a common raster image extension suitable for
  /// live thumbnail previews and wallpaper drops.
  static bool isImagePath(String path) => isDragImagePath(path);

  /// Infers MIME type for a local image file, or `null` for non-images.
  static String? imageMimeForPath(String path) => dragImageMimeForPath(path);

  /// Encodes local absolute file paths as an RFC 2483 `text/uri-list` payload.
  static String encodeUriList(Iterable<String> paths) =>
      encodeDragUriList(paths);

  /// Starts a native compositor-owned drag directly for an existing clipboard
  /// history entry [itemId].
  static Future<bool> startForClipboardId(
    ClipboardHistoryService service,
    int itemId,
  ) async {
    try {
      await service.startDrag(itemId);
      return true;
    } on Object {
      return false;
    }
  }

  /// Restores [previousActiveId] (if present) and deletes the temporary
  /// [stagedEntryId] created solely to bridge an outbound drag so the user's
  /// clipboard and clipboard history remain clean.
  static Future<void> cleanupTemporaryEntry(
    ClipboardHistoryService service, {
    required int? stagedEntryId,
    required int? previousActiveId,
  }) async {
    if (stagedEntryId == null || stagedEntryId == previousActiveId) return;
    try {
      if (previousActiveId != null) {
        await service.activate(previousActiveId);
      }
      await service.delete(stagedEntryId);
    } on Object {
      // Best-effort cleanup; ignore if the user already modified clipboard.
    }
  }

  /// Stages [paths] as a `text/uri-list` Wayland clipboard offer (if not
  /// already the active entry) and hands control to the compositor drag engine
  /// so Wayland and XWayland apps receive a real file drop.
  static Future<bool> startForFiles(
    ClipboardHistoryService service,
    List<String> paths,
  ) async => (await startForFilesDetailed(service, paths)).ok;

  /// Variant of [startForFiles] returning temporary clipboard entry metadata
  /// for post-drop cleanup via [cleanupTemporaryEntry].
  static Future<ShellOutboundDragResult> startForFilesDetailed(
    ClipboardHistoryService service,
    List<String> paths,
  ) async {
    final uriList = encodeUriList(paths);
    if (uriList.isEmpty) return ShellOutboundDragResult.failed;
    final uris = uriList
        .split('\r\n')
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
    // Only reuse an existing clipboard entry for single-file drags whose
    // exact URI matches; multi-file drags always stage the full URI list so
    // files 2..N are never silently dropped.
    final existingId = uris.length == 1
        ? _findMatchingEntryId(
            service.lastSnapshot?.entries,
            expectedUri: uris.first,
          )
        : null;
    if (existingId != null) {
      final ok = await startForClipboardId(service, existingId);
      return ShellOutboundDragResult(ok: ok);
    }
    final beforeActive = service.lastSnapshot?.activeId;
    final staged = await _stageViaWlCopy(
      mimeType: 'text/uri-list',
      payload: uriList,
    );
    if (!staged) return ShellOutboundDragResult.failed;
    final entryId = await _waitForNewEntryId(
      service,
      previousActiveId: beforeActive,
      expectedMime: 'text/uri-list',
    );
    if (entryId == null) return ShellOutboundDragResult.failed;
    final ok = await startForClipboardId(service, entryId);
    return ShellOutboundDragResult(
      ok: ok,
      stagedEntryId: entryId,
      previousActiveId: beforeActive,
    );
  }

  /// Stages [text] (if not already the active entry) and initiates a native
  /// compositor drag so external apps can receive dropped text or URLs.
  static Future<bool> startForText(
    ClipboardHistoryService service,
    String text,
  ) async => (await startForTextDetailed(service, text)).ok;

  /// Variant of [startForText] returning temporary clipboard entry metadata
  /// for post-drop cleanup via [cleanupTemporaryEntry].
  static Future<ShellOutboundDragResult> startForTextDetailed(
    ClipboardHistoryService service,
    String text,
  ) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return ShellOutboundDragResult.failed;
    final existingId = _findMatchingTextEntryId(
      service.lastSnapshot?.entries,
      cleaned,
    );
    if (existingId != null) {
      final ok = await startForClipboardId(service, existingId);
      return ShellOutboundDragResult(ok: ok);
    }
    final beforeActive = service.lastSnapshot?.activeId;
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on Object {
      return ShellOutboundDragResult.failed;
    }
    final entryId = await _waitForNewEntryId(
      service,
      previousActiveId: beforeActive,
    );
    if (entryId == null) return ShellOutboundDragResult.failed;
    final ok = await startForClipboardId(service, entryId);
    return ShellOutboundDragResult(
      ok: ok,
      stagedEntryId: entryId,
      previousActiveId: beforeActive,
    );
  }

  static int? _findMatchingEntryId(
    List<ClipboardHistoryEntry>? entries, {
    required String expectedUri,
  }) {
    if (entries == null || entries.isEmpty) return null;
    for (final entry in entries.take(6)) {
      if (!entry.mimeTypes.contains('text/uri-list')) continue;
      if (entry.preview.trim() == expectedUri) return entry.id;
    }
    return null;
  }

  static int? _findMatchingTextEntryId(
    List<ClipboardHistoryEntry>? entries,
    String expected,
  ) {
    if (entries == null || entries.isEmpty) return null;
    final first = entries.first;
    if (first.preview.trim() == expected) return first.id;
    return null;
  }

  static Future<bool> _stageViaWlCopy({
    required String mimeType,
    required String payload,
  }) async {
    if (resolveCommandPath('wl-copy') == null) return false;
    try {
      // Inject `WAYLAND_DISPLAY` (deniald's own environment omits it) and
      // redirect stdio to `/dev/null` so `wl-copy`'s background clipboard
      // daemon exits the wrapper immediately instead of holding stdout open
      // until timeout.
      final result = await runDetached(
        'sh',
        <String>['-c', 'wl-copy --type "\$1" >/dev/null 2>&1', '_', mimeType],
        input: payload,
        environment: WaylandDisplay.openerEnvironment(),
        timeout: const Duration(milliseconds: 1200),
      );
      return result.exitCode == 0;
    } on Object {
      return false;
    }
  }

  static int? _pickEntryFromSnapshot(
    ClipboardHistorySnapshot snap, {
    String? expectedMime,
  }) {
    if (expectedMime != null) {
      for (final entry in snap.entries.take(4)) {
        if (entry.mimeTypes.contains(expectedMime)) return entry.id;
      }
    }
    return snap.activeId ?? snap.entries.firstOrNull?.id;
  }

  static Future<int?> _waitForNewEntryId(
    ClipboardHistoryService service, {
    required int? previousActiveId,
    String? expectedMime,
  }) async {
    final completer = Completer<int?>();
    late final StreamSubscription<ClipboardHistorySnapshot> sub;
    sub = service.snapshots.listen((snap) {
      if (completer.isCompleted) return;
      final active = snap.activeId;
      if (active != null && active != previousActiveId) {
        completer.complete(active);
      } else if (snap.entries.isNotEmpty &&
          snap.entries.first.id != previousActiveId) {
        completer.complete(snap.entries.first.id);
      } else if (expectedMime != null &&
          snap.entries.isNotEmpty &&
          snap.entries.first.mimeTypes.contains(expectedMime)) {
        completer.complete(snap.entries.first.id);
      }
    }, onError: (Object _) {});
    try {
      final waited = await completer.future.timeout(
        const Duration(milliseconds: 160),
        onTimeout: () => null,
      );
      if (waited != null) return waited;
      final firstSnap = await service.snapshot();
      final picked = _pickEntryFromSnapshot(
        firstSnap,
        expectedMime: expectedMime,
      );
      if (picked != null &&
          (picked != previousActiveId ||
              (expectedMime != null &&
                  firstSnap.entries.any(
                    (e) => e.id == picked && e.mimeTypes.contains(expectedMime),
                  )))) {
        return picked;
      }
      await Future<void>.delayed(const Duration(milliseconds: 80));
      final secondSnap = await service.snapshot();
      return _pickEntryFromSnapshot(secondSnap, expectedMime: expectedMime);
    } on Object {
      return null;
    } finally {
      await sub.cancel();
    }
  }
}
