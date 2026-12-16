/// Pure-Dart file classification and RFC 2483 `text/uri-list` encoding helpers
/// shared by outbound Wayland drag, drop shelf thumbnails, and desktop widget
/// drop targets.
///
/// Kept free of Flutter and `dart:ui` imports so standalone `dart` tests run
/// directly across every architecture.
library;

const Set<String> _kDragImageExts = <String>{
  '.png',
  '.jpg',
  '.jpeg',
  '.webp',
  '.gif',
  '.bmp',
  '.avif',
};

/// Returns whether [path] has a common raster image extension suitable for
/// live thumbnail previews and wallpaper drops.
bool isDragImagePath(String path) {
  final lower = path.trim().toLowerCase();
  for (final ext in _kDragImageExts) {
    if (lower.endsWith(ext)) return true;
  }
  return false;
}

/// Infers MIME type for a local image file, or `null` for non-images.
String? dragImageMimeForPath(String path) {
  final lower = path.trim().toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.gif')) return 'image/gif';
  if (lower.endsWith('.bmp')) return 'image/bmp';
  if (lower.endsWith('.avif')) return 'image/avif';
  return null;
}

/// Encodes local absolute file paths as an RFC 2483 `text/uri-list` payload.
String encodeDragUriList(Iterable<String> paths) {
  final lines = <String>[];
  final seen = <String>{};
  for (final raw in paths) {
    final clean = raw.trim();
    if (clean.isEmpty) continue;
    final uri = clean.startsWith('file://')
        ? clean
        : Uri.file(clean).toString();
    if (seen.add(uri)) lines.add(uri);
  }
  if (lines.isEmpty) return '';
  return '${lines.join('\r\n')}\r\n';
}

/// Appends dropped text or file paths cleanly onto an existing scratchpad note.
String mergeDroppedNoteText(
  String existing, {
  Iterable<String> filePaths = const <String>[],
  String? text,
}) {
  final additions = <String>[];
  for (final raw in filePaths) {
    final clean = raw.trim();
    if (clean.isNotEmpty) additions.add(clean);
  }
  final trimmedText = text?.trim() ?? '';
  if (additions.isEmpty && trimmedText.isNotEmpty) {
    additions.add(trimmedText);
  }
  if (additions.isEmpty) return existing;
  final block = additions.join('\n');
  final base = existing.trimRight();
  if (base.isEmpty) return block;
  return '$base\n$block';
}

/// Splits dropped plain text into individual trimmed todo titles, stripping
/// common markdown bullets (`- `, `* `, `- [ ] `, `1. `).
List<String> parseDroppedTodoTitles(String raw) {
  final out = <String>[];
  for (final line in raw.split(RegExp(r'\r?\n'))) {
    var cleaned = line.trim();
    if (cleaned.isEmpty) continue;
    cleaned = cleaned.replaceFirst(RegExp(r'^[-*•]\s+(\[[ xX]\]\s+)?'), '');
    cleaned = cleaned.replaceFirst(RegExp(r'^\d+\.\s+'), '');
    cleaned = cleaned.trim();
    if (cleaned.isNotEmpty) out.add(cleaned);
  }
  return out;
}

/// Extracts the first local raster image path from dropped URIs or file paths.
String? extractDroppedImagePath({
  Iterable<Uri> uris = const <Uri>[],
  Iterable<String> filePaths = const <String>[],
}) {
  for (final p in filePaths) {
    final clean = p.trim();
    if (clean.isNotEmpty && isDragImagePath(clean)) {
      return clean;
    }
  }
  for (final uri in uris) {
    if (uri.scheme != 'file') continue;
    try {
      final path = uri.toFilePath();
      if (path.isNotEmpty && isDragImagePath(path)) {
        return path;
      }
    } on Object {
      continue;
    }
  }
  return null;
}

/// Velocity- and edge-gated heuristic deciding when a single continuous shell
/// drag should seamlessly hand off to Denial's native Wayland/XWayland
/// compositor drag engine for an external application window.
///
/// Protects fast transit across maximized windows toward the top Dynamic
/// Island / Menu Bar or bottom Dock while engaging seamlessly (~150ms) when
/// aiming at a target inside an application window.
bool shouldArmExternalDragHandoff({
  required double pointerX,
  required double pointerY,
  required double originX,
  required double originY,
  required double screenTop,
  required double screenBottom,
  required double speedPxPerSec,
  required bool hasShellHover,
  required bool overExternalWindow,
  double minTravelPx = 36.0,
  double topSafeMarginPx = 56.0,
  double bottomSafeMarginPx = 104.0,
  double maxAimSpeedPxPerSec = 440.0,
}) {
  if (hasShellHover || !overExternalWindow) return false;
  if (pointerY <= screenTop + topSafeMarginPx) return false;
  if (pointerY >= screenBottom - bottomSafeMarginPx) return false;
  final dx = pointerX - originX;
  final dy = pointerY - originY;
  if (dx * dx + dy * dy < minTravelPx * minTravelPx) return false;
  return speedPxPerSec <= maxAimSpeedPxPerSec;
}
