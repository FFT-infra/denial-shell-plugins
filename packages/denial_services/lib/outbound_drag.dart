import 'dart:async';

import 'package:denial_flutter_sdk/models.dart' show ClipboardHistoryEntry;
import 'package:denial_flutter_sdk/system_services.dart'
    show ClipboardHistoryService;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import 'detached_run.dart';
import 'outbound_drag_helpers.dart';

export 'outbound_drag_helpers.dart';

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

  /// Stages [paths] as a `text/uri-list` Wayland clipboard offer (if not
  /// already the active entry) and hands control to the compositor drag engine
  /// so Wayland and XWayland apps receive a real file drop.
  static Future<bool> startForFiles(
    ClipboardHistoryService service,
    List<String> paths,
  ) async {
    final uriList = encodeUriList(paths);
    if (uriList.isEmpty) return false;
    final existingId = _findMatchingEntryId(
      service.lastSnapshot?.entries,
      expectedUri: uriList.split('\r\n').first,
    );
    if (existingId != null) {
      return startForClipboardId(service, existingId);
    }
    final beforeActive = service.lastSnapshot?.activeId;
    final staged = await _stageViaWlCopy(
      mimeType: 'text/uri-list',
      payload: uriList,
    );
    if (!staged) return false;
    final entryId = await _waitForNewEntryId(
      service,
      previousActiveId: beforeActive,
    );
    if (entryId == null) return false;
    return startForClipboardId(service, entryId);
  }

  /// Stages [text] (if not already the active entry) and initiates a native
  /// compositor drag so external apps can receive dropped text or URLs.
  static Future<bool> startForText(
    ClipboardHistoryService service,
    String text,
  ) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return false;
    final existingId = _findMatchingTextEntryId(
      service.lastSnapshot?.entries,
      cleaned,
    );
    if (existingId != null) {
      return startForClipboardId(service, existingId);
    }
    final beforeActive = service.lastSnapshot?.activeId;
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on Object {
      return false;
    }
    final entryId = await _waitForNewEntryId(
      service,
      previousActiveId: beforeActive,
    );
    if (entryId == null) return false;
    return startForClipboardId(service, entryId);
  }

  static int? _findMatchingEntryId(
    List<ClipboardHistoryEntry>? entries, {
    required String expectedUri,
  }) {
    if (entries == null || entries.isEmpty) return null;
    for (final entry in entries.take(6)) {
      if (!entry.mimeTypes.contains('text/uri-list')) continue;
      if (entry.preview.contains(expectedUri)) return entry.id;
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
      final result = await runDetached(
        'wl-copy',
        <String>['--type', mimeType],
        input: payload,
        timeout: const Duration(milliseconds: 600),
      );
      return result.exitCode == 0;
    } on Object {
      return false;
    }
  }

  static Future<int?> _waitForNewEntryId(
    ClipboardHistoryService service, {
    required int? previousActiveId,
  }) async {
    final completer = Completer<int?>();
    late final StreamSubscription<Object?> sub;
    sub = service.snapshots.listen((snap) {
      final active = snap.activeId;
      if (active != null && active != previousActiveId && !completer.isCompleted) {
        completer.complete(active);
      } else if (snap.entries.isNotEmpty &&
          snap.entries.first.id != previousActiveId &&
          !completer.isCompleted) {
        completer.complete(snap.entries.first.id);
      }
    }, onError: (Object _) {});
    try {
      final waited = await completer.future.timeout(
        const Duration(milliseconds: 240),
        onTimeout: () => null,
      );
      if (waited != null) return waited;
      final latest = await service.snapshot();
      return latest.activeId ?? latest.entries.firstOrNull?.id;
    } on Object {
      return null;
    } finally {
      await sub.cancel();
    }
  }
}
