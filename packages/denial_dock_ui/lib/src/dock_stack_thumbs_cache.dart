part of 'dock_stack_thumbs.dart';

const List<int> _kDockThumbMd5S = <int>[
  7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
  5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
  4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
  6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
];

const List<int> _kDockThumbMd5K = <int>[
  0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee,
  0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
  0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be,
  0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
  0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa,
  0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
  0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed,
  0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
  0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c,
  0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
  0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05,
  0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
  0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039,
  0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
  0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1,
  0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391,
];

String _dockThumbMd5Hex(List<int> input) {
  final len = input.length;
  final paddedLen = ((len + 8) ~/ 64 + 1) * 64;
  final msg = Uint8List(paddedLen)..setAll(0, input);
  msg[len] = 0x80;
  final bitLen = len * 8;
  final view = ByteData.sublistView(msg);
  view.setUint32(paddedLen - 8, bitLen & 0xffffffff, Endian.little);
  view.setUint32(paddedLen - 4, (bitLen >> 32) & 0xffffffff, Endian.little);

  var a0 = 0x67452301;
  var b0 = 0xefcdab89;
  var c0 = 0x98badcfe;
  var d0 = 0x10325476;

  for (var offset = 0; offset < paddedLen; offset += 64) {
    final m = List<int>.generate(
      16,
      (j) => view.getUint32(offset + j * 4, Endian.little),
      growable: false,
    );
    var a = a0;
    var b = b0;
    var c = c0;
    var d = d0;
    for (var i = 0; i < 64; i++) {
      int f;
      int g;
      if (i < 16) {
        f = (b & c) | ((~b) & d);
        g = i;
      } else if (i < 32) {
        f = (d & b) | ((~d) & c);
        g = (5 * i + 1) & 15;
      } else if (i < 48) {
        f = b ^ c ^ d;
        g = (3 * i + 5) & 15;
      } else {
        f = c ^ (b | (~d));
        g = (7 * i) & 15;
      }
      f &= 0xffffffff;
      final sum = (a + f + _kDockThumbMd5K[i] + m[g]) & 0xffffffff;
      a = d;
      d = c;
      c = b;
      final s = _kDockThumbMd5S[i];
      final rot = ((sum << s) | (sum >>> (32 - s))) & 0xffffffff;
      b = (b + rot) & 0xffffffff;
    }
    a0 = (a0 + a) & 0xffffffff;
    b0 = (b0 + b) & 0xffffffff;
    c0 = (c0 + c) & 0xffffffff;
    d0 = (d0 + d) & 0xffffffff;
  }

  String hexLe(int v) {
    final b = StringBuffer();
    for (var i = 0; i < 4; i++) {
      b.write(((v >> (i * 8)) & 0xff).toRadixString(16).padLeft(2, '0'));
    }
    return b.toString();
  }

  return '${hexLe(a0)}${hexLe(b0)}${hexLe(c0)}${hexLe(d0)}';
}

List<String> _dockThumbRoots() {
  final home = Platform.environment['HOME'];
  return <String>[
    if (Platform.environment['XDG_CACHE_HOME'] case final String cache)
      '$cache/thumbnails'
    else if (home != null)
      '$home/.cache/thumbnails',
  ];
}

Map<String, ({String path, DateTime? version})> _dockThumbScanShared(
  List<String> roots,
  List<String> sizes,
) {
  final entries = <String, ({String path, DateTime? version})>{};
  for (final root in roots) {
    for (final size in sizes) {
      final directory = Directory('$root/$size');
      final List<FileSystemEntity> files;
      try {
        files = directory.listSync(followLinks: false);
      } on FileSystemException {
        continue;
      }
      for (final entity in files) {
        if (entity is! File || !entity.path.endsWith('.png')) continue;
        final meta = _dockThumbReadPngMeta(entity.path);
        final uri = meta.uri;
        if (uri == null) continue;
        entries.putIfAbsent(
          uri,
          () => (path: entity.path, version: meta.version),
        );
      }
    }
  }
  return entries;
}

({String? uri, DateTime? version}) _dockThumbReadPngMeta(String path) {
  final meta = _dockThumbReadTextChunks(path);
  final mtime = int.tryParse(meta['Thumb::MTime'] ?? '');
  return (
    uri: meta['Thumb::URI'],
    version: mtime == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(mtime * 1000),
  );
}

Map<String, String> _dockThumbReadTextChunks(
  String path, {
  int maxPngTextBytes = 65536,
  int maxPngScanBytes = 262144,
}) {
  final out = <String, String>{};
  RandomAccessFile? file;
  try {
    file = File(path).openSync();
    final fileLen = file.lengthSync();
    if (fileLen < 24) return out;
    final signature = file.readSync(8);
    if (signature.length != 8 ||
        signature[0] != 0x89 ||
        signature[1] != 0x50 ||
        signature[2] != 0x4E ||
        signature[3] != 0x47) {
      return out;
    }
    var scannedChunks = 0;
    var textBytesRead = 0;
    while (file.positionSync() + 12 <= fileLen && scannedChunks < 64) {
      scannedChunks++;
      final header = file.readSync(8);
      if (header.length != 8) break;
      final length = ByteData.sublistView(header).getUint32(0);
      final type = String.fromCharCodes(header.sublist(4));
      final pos = file.positionSync();
      final remaining = fileLen - pos;
      if (length > remaining - 4) break;
      if (type == 'tEXt') {
        if (length > maxPngTextBytes ||
            textBytesRead + length > maxPngScanBytes) {
          file.setPositionSync(pos + length + 4);
          continue;
        }
        textBytesRead += length;
        final data = file.readSync(length);
        final zero = data.indexOf(0);
        if (zero > 0) {
          out[String.fromCharCodes(data.sublist(0, zero))] =
              String.fromCharCodes(data.sublist(zero + 1));
        }
        file.readSync(4);
        continue;
      }
      if (type == 'IEND') break;
      file.setPositionSync(pos + length + 4);
    }
  } on FileSystemException {
    return out;
  } on RangeError {
    return out;
  } finally {
    file?.closeSync();
  }
  return out;
}

void _dockThumbSweepCache(String directory, Duration maxAge) {
  final maxAgeMs = maxAge.inMilliseconds;
  unawaited(
    Isolate.run(() {
      final cutoff = DateTime.now().subtract(
        Duration(milliseconds: maxAgeMs),
      );
      final failCutoff = DateTime.now().subtract(const Duration(hours: 24));
      for (final (dirPath, limit) in <(String, DateTime)>[
        (directory, cutoff),
        ('$directory/fail', failCutoff),
      ]) {
        final List<FileSystemEntity> files;
        try {
          files = Directory(dirPath).listSync(followLinks: false);
        } on FileSystemException {
          continue;
        }
        for (final entity in files) {
          if (entity is! File) continue;
          try {
            if (entity.statSync().modified.isBefore(limit)) {
              entity.deleteSync();
            }
          } on FileSystemException {
            // Ignore in-use files.
          }
        }
      }
    }),
  );
}

String _dockThumbStableName(String path) {
  var h1 = 0x811c9dc5;
  var h2 = 0x9e3779b9;
  for (final unit in path.codeUnits) {
    h1 ^= unit;
    h1 = (h1 * 0x01000193) & 0xffffffff;
    h2 ^= (unit + 0x51);
    h2 = (h2 * 0x85ebca6b) & 0xffffffff;
  }
  return '${h1.toRadixString(16).padLeft(8, '0')}'
      '${h2.toRadixString(16).padLeft(8, '0')}';
}

String _dockThumbExtension(String path) {
  final name = path.split('/').last;
  final dot = name.lastIndexOf('.');
  return dot <= 0 || dot == name.length - 1
      ? ''
      : name.substring(dot + 1).toLowerCase();
}

FileStat? _dockThumbStat(String path) {
  try {
    return FileStat.statSync(path);
  } on FileSystemException {
    return null;
  }
}
