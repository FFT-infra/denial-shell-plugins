/// Pure-Dart Quick Look parsing, formatting, directory sorting, image header
/// dimension detection, PDF/media metadata parsing, and lightweight code,
/// diff, and Markdown tokenization.
///
/// Kept free of Flutter imports so unit tests execute directly under `dart`.
library;

import 'dart:convert';
import 'dart:math' as math;

/// Semantic token category for Quick Look code, diff, and Markdown previews.
enum OmniQuickLookTokenKind {
  plain,
  comment,
  keyword,
  string,
  number,
  typeOrKey,
  diffAdd,
  diffRemove,
  diffHunk,
  mdHeading,
  mdCode,
  mdBullet,
}

/// One styled run inside a Quick Look text/code line.
class OmniQuickLookSpan {
  const OmniQuickLookSpan(this.text, this.kind);

  final String text;
  final OmniQuickLookTokenKind kind;
}

/// One tokenized line for the Quick Look code/text viewer.
class OmniQuickLookLine {
  const OmniQuickLookLine({
    required this.number,
    required this.spans,
    this.lineKind = OmniQuickLookTokenKind.plain,
  });

  final int number;
  final List<OmniQuickLookSpan> spans;
  final OmniQuickLookTokenKind lineKind;
}

/// One child entry inside a Quick Look directory preview.
class OmniDirectoryPreviewChild {
  const OmniDirectoryPreviewChild({
    required this.name,
    required this.path,
    required this.isDir,
    this.sizeBytes = 0,
    this.modified,
  });

  final String name;
  final String path;
  final bool isDir;
  final int sizeBytes;
  final DateTime? modified;
}

/// Parsed media probe metadata from `ffprobe` JSON output.
class OmniMediaProbeSummary {
  const OmniMediaProbeSummary({
    this.durationSeconds,
    this.width,
    this.height,
    this.bitrateKbps,
    this.artist = '',
    this.album = '',
    this.title = '',
  });

  final double? durationSeconds;
  final int? width;
  final int? height;
  final int? bitrateKbps;
  final String artist;
  final String album;
  final String title;
}

/// Sorts directory children for Quick Look: folders first, then newest
/// modified timestamp descending, falling back to case-insensitive name.
List<OmniDirectoryPreviewChild> sortDirectoryPreviewChildren(
  Iterable<OmniDirectoryPreviewChild> items,
) {
  final list = items.toList(growable: true);
  list.sort((a, b) {
    if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
    final ma = a.modified;
    final mb = b.modified;
    if (ma != null && mb != null && ma != mb) {
      return mb.compareTo(ma);
    }
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return list;
}

/// Formats byte sizes cleanly (`742 B`, `12.4 KB`, `2.4 MB`, `1.2 GB`).
String formatQuickLookBytes(int bytes) {
  if (bytes < 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

/// Formats media durations (`0:42`, `1:24`, `1:02:05`).
String formatMediaDuration(double seconds) {
  if (!seconds.isFinite || seconds < 0) return '';
  final total = seconds.round();
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  String pad2(int v) => v.toString().padLeft(2, '0');
  if (h > 0) return '$h:${pad2(m)}:${pad2(s)}';
  return '$m:${pad2(s)}';
}

/// Formats a compact parent folder path relative to [homeDir], hiding noisy
/// `/home/<user>` prefixes so Quick Look subtitles read like native macOS.
String formatQuickLookParentPath(String fullPath, {String? homeDir}) {
  final normalized = fullPath.trim();
  if (normalized.isEmpty) return '';
  final slash = normalized.lastIndexOf('/');
  final parent = slash > 0 ? normalized.substring(0, slash) : '/';
  final home = (homeDir ?? '').trim();
  String rel = parent;
  if (home.isNotEmpty && parent == home) {
    rel = '~';
  } else if (home.isNotEmpty && parent.startsWith('$home/')) {
    rel = parent.substring(home.length + 1);
  }
  final parts = rel.split('/').where((p) => p.isNotEmpty).toList();
  if (parts.length <= 2) return rel;
  return '${parts[parts.length - 2]} / ${parts.last}';
}

/// Formats a concise human timestamp (`今天 14:20`, `昨天 19:05`, `12月23日`).
String formatQuickLookTimestamp(
  DateTime dt, {
  required bool zh,
  DateTime? now,
}) {
  final local = dt.toLocal();
  final ref = (now ?? DateTime.now()).toLocal();
  final todayStart = DateTime(ref.year, ref.month, ref.day);
  final yesterdayStart = todayStart.subtract(const Duration(days: 1));
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  if (!local.isBefore(todayStart)) {
    return zh ? '今天 $hh:$mm' : 'Today $hh:$mm';
  }
  if (!local.isBefore(yesterdayStart)) {
    return zh ? '昨天 $hh:$mm' : 'Yesterday $hh:$mm';
  }
  if (local.year == ref.year) {
    return zh
        ? '${local.month}月${local.day}日'
        : '${_kShortMonths[local.month - 1]} ${local.day}';
  }
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
}

const List<String> _kShortMonths = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Builds a compact Apple-style single-line Quick Look subtitle using natural
/// punctuation (no middle dots).
String formatQuickLookSubtitle({
  required String path,
  required bool isDirectory,
  required int sizeBytes,
  required bool zh,
  int? imageWidth,
  int? imageHeight,
  int? pdfPageCount,
  double? mediaDurationSeconds,
  int? videoWidth,
  int? videoHeight,
  int? audioBitrateKbps,
  int directoryTotalCount = 0,
  DateTime? modified,
  String? homeDir,
  DateTime? now,
}) {
  final parts = <String>[];
  final parent = formatQuickLookParentPath(path, homeDir: homeDir);
  if (parent.isNotEmpty) parts.add(parent);
  if (isDirectory) {
    final suffix = directoryTotalCount >= 200 ? '+' : '';
    parts.add(
      zh
          ? '$directoryTotalCount$suffix 项'
          : '$directoryTotalCount$suffix items',
    );
  } else {
    if (imageWidth != null &&
        imageHeight != null &&
        imageWidth > 0 &&
        imageHeight > 0) {
      parts.add('$imageWidth × $imageHeight');
    } else if (pdfPageCount != null && pdfPageCount > 0) {
      parts.add(zh ? '$pdfPageCount 页' : '$pdfPageCount pages');
    } else if (videoWidth != null &&
        videoHeight != null &&
        videoWidth > 0 &&
        videoHeight > 0) {
      final dur = mediaDurationSeconds != null
          ? formatMediaDuration(mediaDurationSeconds)
          : '';
      parts.add(
        dur.isNotEmpty
            ? '${videoHeight}p, $dur'
            : '${videoWidth}×$videoHeight',
      );
    } else if (mediaDurationSeconds != null && mediaDurationSeconds > 0) {
      final dur = formatMediaDuration(mediaDurationSeconds);
      if (audioBitrateKbps != null && audioBitrateKbps > 0) {
        parts.add('$dur, $audioBitrateKbps kbps');
      } else if (dur.isNotEmpty) {
        parts.add(dur);
      }
    }
    if (sizeBytes > 0) parts.add(formatQuickLookBytes(sizeBytes));
  }
  if (modified != null) {
    parts.add(formatQuickLookTimestamp(modified, zh: zh, now: now));
  }
  return parts.join(zh ? '，' : ', ');
}

/// Parses `Pages: 12` from `pdfinfo` stdout.
int? parsePdfPageCount(String stdout) {
  for (final rawLine in stdout.split('\n')) {
    final line = rawLine.trim();
    if (!line.startsWith('Pages:')) continue;
    final val = int.tryParse(line.substring('Pages:'.length).trim());
    if (val != null && val > 0) return val;
  }
  return null;
}

/// Parses `ffprobe -v quiet -print_format json -show_format -show_streams` output.
OmniMediaProbeSummary parseFfprobeSummary(String stdout) {
  if (stdout.trim().isEmpty) return const OmniMediaProbeSummary();
  try {
    final decoded = jsonDecode(stdout);
    if (decoded is! Map) return const OmniMediaProbeSummary();
    double? duration;
    int? bitrateKbps;
    var artist = '';
    var album = '';
    var title = '';
    final fmt = decoded['format'];
    if (fmt is Map) {
      duration = double.tryParse(fmt['duration']?.toString() ?? '');
      final rawBr = int.tryParse(fmt['bit_rate']?.toString() ?? '');
      if (rawBr != null && rawBr > 0) bitrateKbps = (rawBr / 1000).round();
      final tags = fmt['tags'];
      if (tags is Map) {
        for (final entry in tags.entries) {
          final k = entry.key.toString().toLowerCase();
          final v = entry.value?.toString().trim() ?? '';
          if (v.isEmpty) continue;
          if (k == 'artist' || k == 'album_artist') {
            if (artist.isEmpty) artist = v;
          } else if (k == 'album') {
            if (album.isEmpty) album = v;
          } else if (k == 'title') {
            if (title.isEmpty) title = v;
          }
        }
      }
    }
    int? width;
    int? height;
    final streams = decoded['streams'];
    if (streams is List) {
      for (final s in streams) {
        if (s is! Map) continue;
        if (s['codec_type'] == 'video') {
          final w = s['width'];
          final h = s['height'];
          if (w is int && h is int && w > 0 && h > 0) {
            width = w;
            height = h;
            break;
          }
        }
      }
    }
    return OmniMediaProbeSummary(
      durationSeconds: duration,
      width: width,
      height: height,
      bitrateKbps: bitrateKbps,
      artist: artist,
      album: album,
      title: title,
    );
  } on Object {
    return const OmniMediaProbeSummary();
  }
}

/// Fast zero-subprocess image header dimension parser for PNG, JPEG, GIF,
/// WebP, and BMP files.
({int width, int height})? parseImageDimensionsFromBytes(List<int> bytes) {
  final n = bytes.length;
  if (n < 10) return null;

  // PNG: 89 50 4E 47 0D 0A 1A 0A, IHDR width/height at offset 16..23 (big-endian)
  if (n >= 24 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    final w = _be32(bytes, 16);
    final h = _be32(bytes, 20);
    if (w > 0 && h > 0 && w < 65536 && h < 65536) {
      return (width: w, height: h);
    }
  }

  // GIF87a / GIF89a: little-endian 16-bit width/height at 6..9
  if (n >= 10 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x38) {
    final w = _le16(bytes, 6);
    final h = _le16(bytes, 8);
    if (w > 0 && h > 0) return (width: w, height: h);
  }

  // BMP: 'BM', little-endian 32-bit width/height at 18..25
  if (n >= 26 && bytes[0] == 0x42 && bytes[1] == 0x4D) {
    final w = _le32(bytes, 18);
    final h = _le32(bytes, 22).abs();
    if (w > 0 && h > 0 && w < 65536 && h < 65536) {
      return (width: w, height: h);
    }
  }

  // WebP: RIFF....WEBP
  if (n >= 30 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    final chunk = String.fromCharCodes(bytes.sublist(12, 16));
    if (chunk == 'VP8X' && n >= 30) {
      final w = 1 + (bytes[24] | (bytes[25] << 8) | (bytes[26] << 16));
      final h = 1 + (bytes[27] | (bytes[28] << 8) | (bytes[29] << 16));
      if (w > 0 && h > 0) return (width: w, height: h);
    } else if (chunk == 'VP8 ' && n >= 30) {
      final w = _le16(bytes, 26) & 0x3FFF;
      final h = _le16(bytes, 28) & 0x3FFF;
      if (w > 0 && h > 0) return (width: w, height: h);
    } else if (chunk == 'VP8L' && n >= 25) {
      final bits = _le32(bytes, 21);
      final w = 1 + (bits & 0x3FFF);
      final h = 1 + ((bits >> 14) & 0x3FFF);
      if (w > 0 && h > 0) return (width: w, height: h);
    }
  }

  // JPEG: FF D8 ... scan SOF0..SOF3 / SOF5..SOF7 / SOF9..SOF11 / SOF13..SOF15
  if (bytes[0] == 0xFF && bytes[1] == 0xD8) {
    var i = 2;
    while (i + 9 < n) {
      if (bytes[i] != 0xFF) {
        i++;
        continue;
      }
      while (i < n && bytes[i] == 0xFF) {
        i++;
      }
      if (i >= n) break;
      final marker = bytes[i++];
      if (marker == 0xD9 || marker == 0xDA) break;
      if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) continue;
      if (i + 2 > n) break;
      final segLen = _be16(bytes, i);
      if (segLen < 2) break;
      final isSof =
          (marker >= 0xC0 && marker <= 0xC3) ||
          (marker >= 0xC5 && marker <= 0xC7) ||
          (marker >= 0xC9 && marker <= 0xCB) ||
          (marker >= 0xCD && marker <= 0xCF);
      if (isSof && i + 7 <= n) {
        final h = _be16(bytes, i + 3);
        final w = _be16(bytes, i + 5);
        if (w > 0 && h > 0) return (width: w, height: h);
        break;
      }
      i += segLen;
    }
  }

  return null;
}

int _be16(List<int> b, int o) => (b[o] << 8) | b[o + 1];
int _be32(List<int> b, int o) =>
    (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];
int _le16(List<int> b, int o) => b[o] | (b[o + 1] << 8);
int _le32(List<int> b, int o) =>
    b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

/// Whether [extension] represents a file that benefits from monospace code,
/// diff, or Markdown rendering in Quick Look.
bool isQuickLookCodeExtension(String extension) =>
    _kCodeExts.contains(extension.toLowerCase()) ||
    _kDiffExts.contains(extension.toLowerCase()) ||
    _kMarkdownExts.contains(extension.toLowerCase());

const Set<String> _kDiffExts = <String>{'.patch', '.diff'};
const Set<String> _kMarkdownExts = <String>{'.md', '.markdown', '.mdx'};
const Set<String> _kCodeExts = <String>{
  '.dart',
  '.rs',
  '.ts',
  '.tsx',
  '.js',
  '.jsx',
  '.mjs',
  '.py',
  '.go',
  '.c',
  '.h',
  '.cc',
  '.cpp',
  '.hpp',
  '.java',
  '.kt',
  '.swift',
  '.sh',
  '.zsh',
  '.bash',
  '.fish',
  '.json',
  '.yaml',
  '.yml',
  '.toml',
  '.xml',
  '.html',
  '.css',
  '.scss',
  '.sql',
  '.conf',
  '.ini',
  '.nix',
  '.lua',
  '.frag',
  '.vert',
  '.glsl',
};

const Set<String> _kKeywords = <String>{
  'abstract',
  'as',
  'async',
  'await',
  'bool',
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'crate',
  'def',
  'default',
  'do',
  'double',
  'elif',
  'else',
  'enum',
  'export',
  'extends',
  'false',
  'final',
  'finally',
  'fn',
  'for',
  'from',
  'func',
  'function',
  'if',
  'impl',
  'implements',
  'import',
  'in',
  'int',
  'interface',
  'is',
  'late',
  'let',
  'library',
  'match',
  'mixin',
  'mod',
  'mut',
  'new',
  'nil',
  'None',
  'null',
  'on',
  'override',
  'package',
  'part',
  'private',
  'pub',
  'public',
  'required',
  'return',
  'self',
  'Self',
  'show',
  'static',
  'String',
  'struct',
  'super',
  'switch',
  'this',
  'throw',
  'trait',
  'true',
  'True',
  'False',
  'try',
  'type',
  'typedef',
  'use',
  'var',
  'void',
  'where',
  'while',
  'with',
  'yield',
};

final RegExp _kTokenPattern = RegExp(
  r'''(//[^\n]*|#[^\n]*|--\s[^\n]*|"[^"\\]*(?:\\.[^"\\]*)*"|'[^'\\]*(?:\\.[^'\\]*)*'|`[^`]*`|\b0x[0-9a-fA-F]+\b|\b\d+(?:\.\d+)?\b|\b[A-Za-z_][A-Za-z0-9_]*\b)''',
);

/// Tokenizes [text] into syntax-highlighted Quick Look lines (capped cleanly at
/// [maxLines] so rendering stays sub-millisecond).
List<OmniQuickLookLine> tokenizeQuickLookText(
  String text, {
  required String extension,
  int maxLines = 220,
}) {
  final ext = extension.toLowerCase();
  final rawLines = text.replaceAll('\r\n', '\n').split('\n');
  final count = math.min(rawLines.length, maxLines);
  final out = <OmniQuickLookLine>[];

  if (_kDiffExts.contains(ext)) {
    for (var i = 0; i < count; i++) {
      final line = rawLines[i];
      final kind = line.startsWith('@@')
          ? OmniQuickLookTokenKind.diffHunk
          : (line.startsWith('+++') || line.startsWith('---'))
          ? OmniQuickLookTokenKind.typeOrKey
          : line.startsWith('+')
          ? OmniQuickLookTokenKind.diffAdd
          : line.startsWith('-')
          ? OmniQuickLookTokenKind.diffRemove
          : OmniQuickLookTokenKind.plain;
      out.add(
        OmniQuickLookLine(
          number: i + 1,
          lineKind: kind,
          spans: <OmniQuickLookSpan>[OmniQuickLookSpan(line, kind)],
        ),
      );
    }
    return out;
  }

  if (_kMarkdownExts.contains(ext)) {
    var inFence = false;
    for (var i = 0; i < count; i++) {
      final line = rawLines[i];
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('```')) {
        inFence = !inFence;
        out.add(
          OmniQuickLookLine(
            number: i + 1,
            lineKind: OmniQuickLookTokenKind.mdCode,
            spans: <OmniQuickLookSpan>[
              OmniQuickLookSpan(line, OmniQuickLookTokenKind.comment),
            ],
          ),
        );
        continue;
      }
      if (inFence) {
        out.add(
          OmniQuickLookLine(
            number: i + 1,
            lineKind: OmniQuickLookTokenKind.mdCode,
            spans: _tokenizeCodeLine(line, allowHashComment: false),
          ),
        );
        continue;
      }
      if (trimmed.startsWith('#')) {
        out.add(
          OmniQuickLookLine(
            number: i + 1,
            lineKind: OmniQuickLookTokenKind.mdHeading,
            spans: <OmniQuickLookSpan>[
              OmniQuickLookSpan(line, OmniQuickLookTokenKind.mdHeading),
            ],
          ),
        );
        continue;
      }
      if (trimmed.startsWith('- ') ||
          trimmed.startsWith('* ') ||
          trimmed.startsWith('> ')) {
        out.add(
          OmniQuickLookLine(
            number: i + 1,
            lineKind: OmniQuickLookTokenKind.mdBullet,
            spans: _tokenizeMarkdownInline(line),
          ),
        );
        continue;
      }
      out.add(
        OmniQuickLookLine(
          number: i + 1,
          spans: _tokenizeMarkdownInline(line),
        ),
      );
    }
    return out;
  }

  final isCode = _kCodeExts.contains(ext);
  final allowHashComment =
      ext == '.py' ||
      ext == '.sh' ||
      ext == '.zsh' ||
      ext == '.bash' ||
      ext == '.yaml' ||
      ext == '.yml' ||
      ext == '.toml' ||
      ext == '.conf' ||
      ext == '.ini' ||
      ext == '.nix';
  for (var i = 0; i < count; i++) {
    final line = rawLines[i];
    out.add(
      OmniQuickLookLine(
        number: i + 1,
        spans: isCode
            ? _tokenizeCodeLine(
                line,
                allowHashComment: allowHashComment,
                isConfigKeyValue:
                    ext == '.json' ||
                    ext == '.yaml' ||
                    ext == '.yml' ||
                    ext == '.toml',
              )
            : <OmniQuickLookSpan>[
                OmniQuickLookSpan(line, OmniQuickLookTokenKind.plain),
              ],
      ),
    );
  }
  return out;
}

List<OmniQuickLookSpan> _tokenizeMarkdownInline(String line) {
  if (!line.contains('`')) {
    return <OmniQuickLookSpan>[
      OmniQuickLookSpan(line, OmniQuickLookTokenKind.plain),
    ];
  }
  final spans = <OmniQuickLookSpan>[];
  final parts = line.split('`');
  for (var i = 0; i < parts.length; i++) {
    if (parts[i].isEmpty) continue;
    spans.add(
      OmniQuickLookSpan(
        parts[i],
        i.isOdd ? OmniQuickLookTokenKind.mdCode : OmniQuickLookTokenKind.plain,
      ),
    );
  }
  return spans;
}

List<OmniQuickLookSpan> _tokenizeCodeLine(
  String line, {
  required bool allowHashComment,
  bool isConfigKeyValue = false,
}) {
  if (line.isEmpty) {
    return const <OmniQuickLookSpan>[
      OmniQuickLookSpan('', OmniQuickLookTokenKind.plain),
    ];
  }
  final spans = <OmniQuickLookSpan>[];
  var cursor = 0;
  for (final m in _kTokenPattern.allMatches(line)) {
    if (m.start > cursor) {
      spans.add(
        OmniQuickLookSpan(
          line.substring(cursor, m.start),
          OmniQuickLookTokenKind.plain,
        ),
      );
    }
    final tok = m.group(0)!;
    final OmniQuickLookTokenKind kind;
    if (tok.startsWith('//') ||
        tok.startsWith('-- ') ||
        (allowHashComment && tok.startsWith('#'))) {
      kind = OmniQuickLookTokenKind.comment;
    } else if (tok.startsWith('"') ||
        tok.startsWith("'") ||
        tok.startsWith('`')) {
      final after = line.substring(m.end).trimLeft();
      kind = isConfigKeyValue && after.startsWith(':')
          ? OmniQuickLookTokenKind.typeOrKey
          : OmniQuickLookTokenKind.string;
    } else if (tok.codeUnitAt(0) >= 48 && tok.codeUnitAt(0) <= 57) {
      kind = OmniQuickLookTokenKind.number;
    } else if (_kKeywords.contains(tok)) {
      kind = OmniQuickLookTokenKind.keyword;
    } else if (isConfigKeyValue &&
        line.substring(m.end).trimLeft().startsWith(':')) {
      kind = OmniQuickLookTokenKind.typeOrKey;
    } else if (tok.length >= 2 &&
        tok.codeUnitAt(0) >= 65 &&
        tok.codeUnitAt(0) <= 90 &&
        tok.codeUnitAt(1) >= 97 &&
        tok.codeUnitAt(1) <= 122) {
      kind = OmniQuickLookTokenKind.typeOrKey;
    } else {
      kind = OmniQuickLookTokenKind.plain;
    }
    spans.add(OmniQuickLookSpan(tok, kind));
    cursor = m.end;
  }
  if (cursor < line.length) {
    spans.add(
      OmniQuickLookSpan(line.substring(cursor), OmniQuickLookTokenKind.plain),
    );
  }
  return spans;
}

/// Returns `true` when a text edit consists solely of inserting a single ASCII
/// space character (`' '`) at [newCaretOffset] - 1, allowing Spotlight Quick
/// Look to cleanly intercept `Space` on Wayland IME text-input paths without
/// leaking a stray space into the search box.
bool isSingleSpaceInsertion(
  String oldText,
  String newText,
  int newCaretOffset,
) {
  if (newText.length != oldText.length + 1) return false;
  final insertedAt = newCaretOffset - 1;
  if (insertedAt < 0 || insertedAt >= newText.length) return false;
  if (newText.codeUnitAt(insertedAt) != 0x20) return false;
  final stripped =
      newText.substring(0, insertedAt) + newText.substring(insertedAt + 1);
  return stripped == oldText;
}
