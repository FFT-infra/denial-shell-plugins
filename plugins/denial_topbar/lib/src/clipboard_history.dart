/// The texts copied while the history is on, newest first. Kept in memory
/// only: nothing is written to disk and the list is gone when the shell
/// restarts.
///
/// Pure Dart (no Flutter import) so unit tests run directly under `dart`.
class ClipboardHistory {
  ClipboardHistory({this.limit = 30, this.maxLength = 20000});

  final int limit;
  final int maxLength;
  final List<String> _items = <String>[];

  List<String> get items => List<String>.unmodifiable(_items);

  /// Returns whether the list changed.
  bool add(String text) {
    if (text.trim().isEmpty || text.length > maxLength) return false;
    if (_items.isNotEmpty && _items.first == text) return false;
    _items.remove(text);
    _items.insert(0, text);
    if (_items.length > limit) _items.removeRange(limit, _items.length);
    return true;
  }

  bool remove(String text) => _items.remove(text);

  void clear() => _items.clear();
}

/// One line that stands for [text] in a list.
String clipboardPreview(String text, {int length = 120}) {
  final line = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  return line.length <= length ? line : '${line.substring(0, length)}…';
}

/// Compact human-readable byte size for clipboard payloads.
String clipboardByteSizeLabel(int bytes) {
  final v = bytes < 0 ? 0 : bytes;
  if (v < 1024) return '$v B';
  if (v < 1024 * 1024) return '${(v / 1024).toStringAsFixed(1)} KB';
  return '${(v / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// Picks the most useful image MIME type from [mimeTypes] for preview loading.
String? preferredClipboardImageMime(List<String> mimeTypes) {
  const preferred = <String>[
    'image/png',
    'image/jpeg',
    'image/webp',
    'image/gif',
    'image/bmp',
  ];
  for (final candidate in preferred) {
    if (mimeTypes.contains(candidate)) return candidate;
  }
  for (final mime in mimeTypes) {
    if (mime.startsWith('image/')) return mime;
  }
  return null;
}

/// Picks the most useful text MIME type from [mimeTypes].
String? preferredClipboardTextMime(List<String> mimeTypes) {
  const preferred = <String>[
    'text/plain;charset=utf-8',
    'text/plain',
    'UTF8_STRING',
    'STRING',
    'TEXT',
  ];
  for (final candidate in preferred) {
    if (mimeTypes.contains(candidate)) return candidate;
  }
  for (final mime in mimeTypes) {
    if (mime.startsWith('text/')) return mime;
  }
  return null;
}

/// Compact MIME/dimension badge label for a clipboard entry.
String clipboardMimeLabel(
  List<String> mimeTypes, {
  bool isImage = false,
  int width = 0,
  int height = 0,
}) {
  if (isImage) {
    final imageMime = preferredClipboardImageMime(mimeTypes);
    final codec = imageMime == null
        ? 'Image'
        : imageMime.substring('image/'.length).toUpperCase();
    return width > 0 && height > 0 ? '$codec · $width×$height' : codec;
  }
  if (mimeTypes.contains('text/uri-list')) return 'Files';
  if (mimeTypes.contains('text/html')) return 'HTML';
  final primary = mimeTypes.isEmpty ? '' : mimeTypes.first;
  if (primary.isEmpty || primary.startsWith('text/plain')) return 'Text';
  return primary;
}

/// Case-insensitive substring check across preview, source app/title, and MIME.
bool clipboardMatchesQuery({
  required String preview,
  String sourceAppId = '',
  String sourceTitle = '',
  List<String> mimeTypes = const <String>[],
  required String query,
}) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return true;
  if (preview.toLowerCase().contains(needle)) return true;
  if (sourceAppId.toLowerCase().contains(needle)) return true;
  if (sourceTitle.toLowerCase().contains(needle)) return true;
  for (final mime in mimeTypes) {
    if (mime.toLowerCase().contains(needle)) return true;
  }
  return false;
}
