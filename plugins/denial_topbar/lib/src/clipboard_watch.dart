import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_shell_kit/detached_run.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'clipboard_history.dart';

export 'package:denial_flutter_sdk/models.dart'
    show
        ClipboardHistoryContentKind,
        ClipboardHistoryData,
        ClipboardHistoryEntry,
        ClipboardHistoryException,
        ClipboardHistoryOrigin,
        ClipboardHistorySnapshot;
export 'package:denial_flutter_sdk/state.dart'
    show
        ClipboardHistoryController,
        ClipboardHistoryViewState,
        clipboardHistoryProvider;
export 'package:denial_flutter_sdk/system_services.dart'
    show ClipboardHistoryService, clipboardHistoryServiceProvider;

/// Normalized state exposed by [barClipboardProvider], bridging Denial SDK's
/// [clipboardHistoryProvider] with bar-friendly selectors.
@immutable
class BarClipboardState {
  const BarClipboardState({
    required this.sdkState,
    this.available = true,
  });

  final ClipboardHistoryViewState sdkState;
  final bool available;

  List<ClipboardHistoryEntry> get entries => sdkState.entries;
  ClipboardHistorySnapshot? get snapshot => sdkState.snapshot;
  String get query => sdkState.query;
  bool get loading => sdkState.loading;
  bool get clearing => sdkState.clearing;
  Object? get error => sdkState.error;
  Set<int> get busyItemIds => sdkState.busyItemIds;

  bool get paused => sdkState.snapshot?.paused ?? false;
  bool get locked => sdkState.snapshot?.locked ?? false;
  int get totalBytes => sdkState.snapshot?.totalBytes ?? 0;
  int? get activeId => sdkState.snapshot?.activeId;

  List<ClipboardHistoryEntry> get pinnedEntries => entries
      .where((entry) => entry.pinned)
      .toList(growable: false);

  List<ClipboardHistoryEntry> get unpinnedEntries => entries
      .where((entry) => !entry.pinned)
      .toList(growable: false);

  /// Returns entries capped at [limit] while always preserving pinned items
  /// first (pinned + newest unpinned up to [limit]).
  List<ClipboardHistoryEntry> limitedEntries(int limit) {
    if (limit <= 0 || entries.length <= limit) return entries;
    final pinned = pinnedEntries;
    final unpinned = unpinnedEntries;
    final remaining = limit - pinned.length;
    if (remaining <= 0) return pinned.take(limit).toList(growable: false);
    return <ClipboardHistoryEntry>[
      ...pinned,
      ...unpinned.take(remaining),
    ];
  }

  bool isBusy(int itemId) => busyItemIds.contains(itemId);
}

/// Bridges Denial SDK's native [clipboardHistoryProvider] and
/// [clipboardHistoryServiceProvider] for the top bar and keeps legacy
/// [clipboardWatch] synchronized.
final barClipboardProvider =
    NotifierProvider<BarClipboardController, BarClipboardState>(
      BarClipboardController.new,
    );

/// Convenience read-only provider exposing the active clipboard entries list.
final clipboardEntriesProvider = Provider<List<ClipboardHistoryEntry>>(
  (ref) => ref.watch(barClipboardProvider.select((state) => state.entries)),
);

/// Convenience alias exposing [BarClipboardController] via Riverpod.
final barClipboardController = Provider<BarClipboardController>(
  (ref) => ref.watch(barClipboardProvider.notifier),
);

/// Loads raw MIME payload bytes (e.g. image thumbnails or rich text) for a
/// specific clipboard entry and MIME type via [ClipboardHistoryService.readData].
final clipboardEntryDataProvider =
    FutureProvider.family<ClipboardHistoryData?, ({int itemId, String mimeType})>(
      (ref, args) async {
        final service = ref.watch(clipboardHistoryServiceProvider);
        try {
          return await service.readData(args.itemId, args.mimeType);
        } on Object {
          return null;
        }
      },
      isAutoDispose: true,
    );

class BarClipboardController extends Notifier<BarClipboardState> {
  int _generation = 0;

  @override
  BarClipboardState build() {
    final generation = ++_generation;
    final sdkState = ref.watch(clipboardHistoryProvider);
    final available = !_isUnavailableError(sdkState.error);

    scheduleMicrotask(() {
      if (!ref.mounted || generation != _generation) return;
      clipboardWatch._attachSdkBridge(
        entries: sdkState.entries,
        available: available,
        onActivateId: activate,
        onDeleteId: delete,
        onClear: clear,
        onCopyText: copyText,
      );
    });

    ref.onDispose(() {
      _generation++;
      clipboardWatch._detachSdkBridge();
    });

    return BarClipboardState(sdkState: sdkState, available: available);
  }

  static bool _isUnavailableError(Object? error) {
    if (error is ClipboardHistoryException) {
      return error.message.contains('unavailable');
    }
    return false;
  }

  void setQuery(String query) {
    ref.read(clipboardHistoryProvider.notifier).setQuery(query);
  }

  Future<void> refresh() =>
      ref.read(clipboardHistoryProvider.notifier).refresh();

  Future<bool> activate(int itemId) =>
      ref.read(clipboardHistoryProvider.notifier).activate(itemId);

  Future<bool> setPinned(int itemId, {required bool pinned}) => ref
      .read(clipboardHistoryProvider.notifier)
      .setPinned(itemId, pinned: pinned);

  Future<bool> togglePinned(ClipboardHistoryEntry entry) =>
      setPinned(entry.id, pinned: !entry.pinned);

  Future<bool> delete(int itemId) =>
      ref.read(clipboardHistoryProvider.notifier).delete(itemId);

  Future<bool> clear() =>
      ref.read(clipboardHistoryProvider.notifier).clear();

  Future<void> setPaused({required bool paused}) =>
      ref.read(clipboardHistoryProvider.notifier).setPaused(paused: paused);

  Future<void> togglePaused() => setPaused(paused: !state.paused);

  Future<bool> startDrag(int itemId) =>
      ref.read(clipboardHistoryProvider.notifier).startDrag(itemId);

  /// Reads raw bytes for [itemId] in [mimeType] via Denial SDK's native
  /// clipboard service, returning `null` if unavailable or expired.
  Future<ClipboardHistoryData?> readData(int itemId, String mimeType) async {
    try {
      return await ref
          .read(clipboardHistoryServiceProvider)
          .readData(itemId, mimeType);
    } on Object {
      return null;
    }
  }

  /// Reads the preferred image representation for [entry], if any.
  Future<Uint8List?> readImageBytes(ClipboardHistoryEntry entry) async {
    final mime = preferredClipboardImageMime(entry.mimeTypes);
    if (mime == null) return null;
    final data = await readData(entry.id, mime);
    return data?.bytes;
  }

  /// Reads the full UTF-8 text payload for [entry], falling back to
  /// `entry.preview` if native MIME data is unavailable.
  Future<String?> readFullText(ClipboardHistoryEntry entry) async {
    final mime = preferredClipboardTextMime(entry.mimeTypes);
    if (mime == null) return entry.preview;
    final data = await readData(entry.id, mime);
    if (data == null) return entry.preview;
    return utf8.decode(data.bytes, allowMalformed: true);
  }

  /// Copies plain [text] to the clipboard through the Denial SDK service,
  /// falling back to `wl-copy` if needed.
  Future<void> copyText(String text) async {
    try {
      await ref.read(clipboardHistoryServiceProvider).setText(text);
    } on Object {
      await runDetached('wl-copy', const <String>[], input: text);
    }
  }
}

/// Backward-compatible clipboard history notifier used by legacy bar/popover
/// callers. When [barClipboardProvider] is mounted, mirrors native SDK text
/// entries and delegates actions without spawning `wl-paste`; otherwise falls
/// back to `wl-paste --watch` via `detached_run.dart`.
class ClipboardWatch extends ValueNotifier<List<String>> {
  ClipboardWatch() : super(const <String>[]);

  static const String _script =
      'wl-paste -l 2>/dev/null | grep -q x-kde-passwordManagerHint && exit 0; '
      'wl-paste -l 2>/dev/null | grep -q "^text/" || exit 0; '
      'wl-paste -n -t text 2>/dev/null | head -c 20000 | base64 -w0; echo';

  final ClipboardHistory _history = ClipboardHistory();
  final Map<String, int> _sdkIdsByText = <String, int>{};
  Process? _process;
  bool _wanted = false;
  bool get wanted => _wanted;

  bool _sdkBridged = false;
  Future<bool> Function(int itemId)? _onActivateId;
  Future<bool> Function(int itemId)? _onDeleteId;
  Future<bool> Function()? _onClear;
  Future<void> Function(String text)? _onCopyText;

  /// False once `wl-paste` turned out to be missing (or native service is
  /// unavailable).
  bool available = true;

  void _attachSdkBridge({
    required List<ClipboardHistoryEntry> entries,
    required bool available,
    required Future<bool> Function(int itemId) onActivateId,
    required Future<bool> Function(int itemId) onDeleteId,
    required Future<bool> Function() onClear,
    required Future<void> Function(String text) onCopyText,
  }) {
    _sdkBridged = true;
    _onActivateId = onActivateId;
    _onDeleteId = onDeleteId;
    _onClear = onClear;
    _onCopyText = onCopyText;
    this.available = available;

    // Stop any legacy wl-paste watcher once native SDK bridge is driving state.
    final process = _process;
    if (process != null) {
      stopTethered(process);
      _process = null;
    }

    _sdkIdsByText.clear();
    final texts = <String>[];
    for (final entry in entries) {
      if (entry.isImage) continue;
      final text = entry.preview;
      if (text.trim().isEmpty) continue;
      _sdkIdsByText.putIfAbsent(text, () => entry.id);
      texts.add(text);
    }
    if (!listEquals(value, texts)) {
      value = List<String>.unmodifiable(texts);
    } else {
      notifyListeners();
    }
  }

  void _detachSdkBridge() {
    _sdkBridged = false;
    _onActivateId = null;
    _onDeleteId = null;
    _onClear = null;
    _onCopyText = null;
    _sdkIdsByText.clear();
  }

  Future<void> setRunning(bool on) async {
    if (on == _wanted) return;
    _wanted = on;
    if (!on) {
      final process = _process;
      if (process != null) stopTethered(process);
      _process = null;
      if (!_sdkBridged) {
        _history.clear();
        value = const <String>[];
      }
      return;
    }
    if (_sdkBridged) {
      // Native compositor clipboard service is already active.
      return;
    }
    try {
      final process = await startTethered(const <String>[
        'wl-paste',
        '--watch',
        'sh',
        '-c',
        _script,
      ]);
      if (!_wanted || _sdkBridged) {
        stopTethered(process);
        return;
      }
      _process = process;
      unawaited(process.stderr.drain<void>());
      process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(_onLine);
    } on ProcessException {
      available = false;
      notifyListeners();
    }
  }

  void _onLine(String line) {
    if (_sdkBridged || line.isEmpty) return;
    try {
      final text = utf8.decode(base64.decode(line), allowMalformed: true);
      if (_history.add(text)) value = _history.items;
    } on FormatException {
      return;
    }
  }

  /// Puts [text] back on the clipboard.
  Future<void> copy(String text) async {
    if (_sdkBridged) {
      final id = _sdkIdsByText[text];
      if (id != null && _onActivateId != null) {
        await _onActivateId!(id);
        return;
      }
      if (_onCopyText != null) {
        await _onCopyText!(text);
        return;
      }
    }
    await runDetached('wl-copy', const <String>[], input: text);
  }

  void remove(String text) {
    if (_sdkBridged) {
      final id = _sdkIdsByText[text];
      if (id != null && _onDeleteId != null) {
        unawaited(_onDeleteId!(id));
      }
      return;
    }
    if (_history.remove(text)) value = _history.items;
  }

  void clear() {
    if (_sdkBridged && _onClear != null) {
      unawaited(_onClear!());
      return;
    }
    _history.clear();
    value = const <String>[];
  }
}

final ClipboardWatch clipboardWatch = ClipboardWatch();
