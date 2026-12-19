/// Extra desktop file actions that map onto real freedesktop facilities:
/// archive compress/extract, symbolic-link aliases, `user.xdg.tags` labels,
/// share channels and file-manager scripts.
///
/// Every subprocess call goes through `detached_run.dart`, and the pure parsing
/// helpers stay free of Flutter so they can be unit-tested under `dart`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'detached_run.dart';
import 'trash_watcher.dart' show resolveAllTrashRoots;
import 'wayland_display.dart' show WaylandDisplay;

/// Outcome of a desktop file action, mirroring `DesktopFileOpResult`.
typedef DesktopActionOutcome = ({bool ok, String? path, String? error});

const DesktopActionOutcome _okNoPath = (ok: true, path: null, error: null);

DesktopActionOutcome desktopActionFailure(String error) =>
    (ok: false, path: null, error: error);

// ── Archives ──────────────────────────────────────────────────────────────────

/// Lowercase extensions the desktop treats as archives that can be extracted.
const Set<String> kDesktopArchiveExtensions = <String>{
  'zip',
  'tar',
  'gz',
  'tgz',
  'xz',
  'bz2',
  'zst',
  '7z',
  'rar',
  'tar.gz',
  'tar.xz',
  'tar.bz2',
  'tar.zst',
};

/// Returns the archive extension of [name] (longest match first), or `null`.
String? archiveExtensionOf(String name) {
  final lower = name.toLowerCase();
  for (final ext in const <String>[
    'tar.gz',
    'tar.xz',
    'tar.bz2',
    'tar.zst',
    'tar.z',
    'tgz',
    'zip',
    'tar',
    'gz',
    'xz',
    'bz2',
    'zst',
    '7z',
    'rar',
  ]) {
    if (lower.endsWith('.$ext')) return ext;
  }
  return null;
}

/// Strips the archive extension from [name], keeping the stem.
String archiveStemOf(String name) {
  final ext = archiveExtensionOf(name);
  if (ext == null) return name;
  return name.substring(0, name.length - ext.length - 1);
}

/// Ensures archive tools (`zip`, `unzip`, `tar`, `7z`) always run under a UTF-8
/// locale so non-ASCII filenames never get mangled into `#Uxxxx` escapes when
/// `deniald` runs with a `POSIX` / unset locale.
Map<String, String> _utf8ArchiveEnv() {
  final lang = (Platform.environment['LC_ALL'] ??
          Platform.environment['LC_CTYPE'] ??
          Platform.environment['LANG'] ??
          '')
      .toUpperCase();
  if (lang.contains('UTF-8') || lang.contains('UTF8')) {
    return const <String, String>{};
  }
  return const <String, String>{'LC_ALL': 'C.UTF-8', 'LANG': 'C.UTF-8'};
}

/// Compresses [paths] into a `.zip` next to the first item, matching the
/// macOS `Compress "name"` menu item. Returns the created archive path.
///
/// Uses `zip -r` with `-y` (store symlinks as links) and runs from the shared
/// parent directory so the archive stores relative names, never absolute ones.
Future<DesktopActionOutcome> compressPathsToZip(
  List<String> paths, {
  String? archiveName,
  bool zh = false,
}) async {
  final clean = <String>[
    for (final p in paths)
      if (p.trim().startsWith('/')) _stripSlash(p.trim()),
  ];
  if (clean.isEmpty) return desktopActionFailure('No valid paths');
  if (resolveCommandPath('zip') == null) {
    return desktopActionFailure('zip is not installed');
  }
  final parent = _parentOf(clean.first);
  if (parent == null) return desktopActionFailure('No parent directory');
  final first = _baseOf(clean.first);
  final defaultSingle = first.toLowerCase().endsWith('.zip')
      ? first
      : '$first.zip';
  final desired = (archiveName == null || archiveName.trim().isEmpty)
      ? (clean.length == 1
            ? defaultSingle
            : (zh ? '归档.zip' : 'Archive.zip'))
      : archiveName.trim();
  final target = _nonColliding(parent, desired);

  // Prefix leading-dash relative names with `./` so `zip` cannot parse a
  // filename as an option flag.
  final relArgs = <String>[
    for (final p in clean)
      () {
        final rel = _relativeTo(parent, p);
        return rel.startsWith('-') ? './$rel' : rel;
      }(),
  ];

  // Run inside the parent directory so the archive holds relative paths.
  final res = await runDetached(
    'sh',
    <String>[
      '-c',
      r'cd "$1" && shift && exec zip -r -y -q "$@"',
      '_',
      parent,
      target,
      ...relArgs,
    ],
    environment: _utf8ArchiveEnv(),
    timeout: const Duration(minutes: 10),
  );
  if (res.exitCode != 0) {
    try {
      final partial = File(target);
      if (await partial.exists()) await partial.delete();
    } on FileSystemException {
      // Best-effort cleanup of incomplete archive.
    }
    return desktopActionFailure('zip exited with ${res.exitCode}');
  }
  return (ok: true, path: target, error: null);
}

/// Extracts an archive into a sibling folder (or sibling file for single-stream
/// `.gz`/`.xz`/`.bz2`/`.zst` files) named after its stem.
Future<DesktopActionOutcome> extractArchive(String archivePath) async {
  final clean = _stripSlash(archivePath.trim());
  if (!clean.startsWith('/')) return desktopActionFailure('Invalid path');
  final ext = archiveExtensionOf(clean);
  if (ext == null) return desktopActionFailure('Not an archive');
  final parent = _parentOf(clean);
  if (parent == null) return desktopActionFailure('No parent directory');
  final stem = archiveStemOf(_baseOf(clean));

  // Single-stream compressed files decompress to one file, never via `tar`.
  final singleStreamProgram = switch (ext) {
    'gz' => 'gzip',
    'xz' => 'xz',
    'bz2' => 'bzip2',
    'zst' => 'zstd',
    _ => null,
  };
  if (singleStreamProgram != null) {
    if (resolveCommandPath(singleStreamProgram) == null) {
      return desktopActionFailure('$singleStreamProgram is not installed');
    }
    final target = _nonColliding(parent, stem.isEmpty ? 'extracted' : stem);
    final res = await runDetached(
      'sh',
      <String>[
        '-c',
        r'exec "$1" -dc -- "$2" > "$3"',
        '_',
        singleStreamProgram,
        clean,
        target,
      ],
      timeout: const Duration(minutes: 10),
    );
    if (res.exitCode != 0) {
      try {
        final partial = File(target);
        if (await partial.exists()) await partial.delete();
      } on FileSystemException {
        // Best-effort cleanup.
      }
      return desktopActionFailure(
        '$singleStreamProgram exited with ${res.exitCode}',
      );
    }
    return (ok: true, path: target, error: null);
  }

  final program = switch (ext) {
    'zip' => 'unzip',
    '7z' => '7z',
    'rar' => resolveCommandPath('7z') != null ? '7z' : 'unrar',
    _ => 'tar',
  };
  if (resolveCommandPath(program) == null) {
    return desktopActionFailure('$program is not installed');
  }

  final target = _nonColliding(parent, stem.isEmpty ? 'extracted' : stem);
  try {
    await Directory(target).create(recursive: true);
  } on FileSystemException catch (e) {
    return desktopActionFailure(e.message);
  }

  final args = switch (program) {
    'unzip' => <String>['-q', '-o', clean, '-d', target],
    '7z' => <String>['x', '-y', '-o$target', clean],
    'unrar' => <String>['x', '-o+', clean, target],
    _ => <String>['-xf', clean, '-C', target],
  };
  final res = await runDetached(
    program,
    args,
    environment: _utf8ArchiveEnv(),
    timeout: const Duration(minutes: 10),
  );
  if (res.exitCode != 0) {
    // Never leave an empty folder behind on Desktop when extraction fails.
    try {
      final dir = Directory(target);
      if (await dir.exists() && await dir.list().isEmpty) {
        await dir.delete();
      }
    } on FileSystemException {
      // Best-effort cleanup.
    }
    return desktopActionFailure('$program exited with ${res.exitCode}');
  }
  return (ok: true, path: target, error: null);
}

/// Creates a symbolic link beside [sourcePath] named `<name> 的替身` (or
/// `<name> alias` in English).
///
/// Linux has no Finder alias concept; a symlink is the native equivalent and
/// is what every file manager shows as a link.
Future<DesktopActionOutcome> makeAlias(
  String sourcePath, {
  bool zh = false,
}) async {
  final clean = _stripSlash(sourcePath.trim());
  if (!clean.startsWith('/')) return desktopActionFailure('Invalid path');
  final parent = _parentOf(clean);
  if (parent == null) return desktopActionFailure('No parent directory');
  final name = _baseOf(clean);
  final suffix = zh ? ' 的替身' : ' alias';
  final target = _nonColliding(parent, '$name$suffix');
  try {
    await Link(target).create(clean);
  } on FileSystemException catch (e) {
    return desktopActionFailure(e.message);
  }
  return (ok: true, path: target, error: null);
}

/// Permanently deletes real files/folders on disk (backing `Option/Alt`
/// "Delete Immediately"). Refuses root or `$HOME` paths as a hard safety guard.
Future<DesktopActionOutcome> deletePathsPermanently(List<String> paths) async {
  final home = _stripSlash(Platform.environment['HOME']?.trim() ?? '');
  final clean = <String>[];
  for (final raw in paths) {
    final p = _stripSlash(raw.trim());
    if (!p.startsWith('/') || p == '/' || (home.isNotEmpty && p == home)) {
      continue;
    }
    clean.add(p);
  }
  if (clean.isEmpty) return desktopActionFailure('No valid paths');
  try {
    for (final p in clean) {
      final type = await FileSystemEntity.type(p, followLinks: false);
      switch (type) {
        case FileSystemEntityType.notFound:
          continue;
        case FileSystemEntityType.link:
          await Link(p).delete();
        case FileSystemEntityType.directory:
          await Directory(p).delete(recursive: true);
        case FileSystemEntityType.file:
        case FileSystemEntityType.pipe:
        case FileSystemEntityType.unixDomainSock:
          await File(p).delete();
      }
    }
  } on FileSystemException catch (e) {
    return desktopActionFailure(e.message);
  }
  return _okNoPath;
}

/// Detailed filesystem metadata used by native Get Info and directory Quick Look.
typedef DesktopItemInspection = ({
  int totalBytes,
  int itemCount,
  int mode,
  bool isSymlink,
  String? symlinkTarget,
  List<({String name, bool isDir})> previewEntries,
});

/// Inspects [path] asynchronously (bounding directory walks at 1500 entries so
/// massive folders never stall the isolate).
Future<DesktopItemInspection> inspectDesktopItemDetails(String path) async {
  final clean = _stripSlash(path.trim());
  if (!clean.startsWith('/')) {
    return (
      totalBytes: 0,
      itemCount: 0,
      mode: 0,
      isSymlink: false,
      symlinkTarget: null,
      previewEntries: const <({String name, bool isDir})>[],
    );
  }
  final linkType = await FileSystemEntity.type(clean, followLinks: false);
  final isSymlink = linkType == FileSystemEntityType.link;
  String? symlinkTarget;
  if (isSymlink) {
    try {
      symlinkTarget = await Link(clean).target();
    } on FileSystemException {
      symlinkTarget = null;
    }
  }
  FileStat? stat;
  try {
    stat = await FileStat.stat(clean);
  } on FileSystemException {
    stat = null;
  }
  final mode = stat?.mode ?? 0;
  final resolved = isSymlink
      ? await FileSystemEntity.type(clean, followLinks: true)
      : linkType;
  if (resolved != FileSystemEntityType.directory) {
    return (
      totalBytes: stat?.size ?? 0,
      itemCount: 1,
      mode: mode,
      isSymlink: isSymlink,
      symlinkTarget: symlinkTarget,
      previewEntries: const <({String name, bool isDir})>[],
    );
  }
  var totalBytes = 0;
  var count = 0;
  final preview = <({String name, bool isDir})>[];
  try {
    await for (final entity in Directory(clean).list(followLinks: false)) {
      final name = _baseOf(entity.path);
      final isDir = entity is Directory;
      if (preview.length < 16 && !name.startsWith('.')) {
        preview.add((name: name, isDir: isDir));
      }
      count++;
      if (!isDir) {
        try {
          totalBytes += (await entity.stat()).size;
        } on FileSystemException {
          // Ignore unreadable child.
        }
      }
      if (count >= 1500) break;
    }
  } on FileSystemException {
    // Ignore permission errors on restricted directories.
  }
  preview.sort((a, b) {
    if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return (
    totalBytes: totalBytes,
    itemCount: count,
    mode: mode,
    isSymlink: isSymlink,
    symlinkTarget: symlinkTarget,
    previewEntries: preview,
  );
}

/// Formats a POSIX permission bitmask into symbolic + octal text (`rwxr-xr-x (755)`).
String formatUnixMode(int mode) {
  final perm = mode & 0x1FF;
  String triplet(int shift) {
    final bits = (perm >> shift) & 0x7;
    return '${(bits & 4) != 0 ? 'r' : '-'}'
        '${(bits & 2) != 0 ? 'w' : '-'}'
        '${(bits & 1) != 0 ? 'x' : '-'}';
  }

  final octal = perm.toRadixString(8).padLeft(3, '0');
  return '${triplet(6)}${triplet(3)}${triplet(0)} ($octal)';
}

/// Toggles the executable bit on [path] via `chmod`.
Future<DesktopActionOutcome> setDesktopItemExecutable(
  String path, {
  required bool executable,
}) async {
  final clean = _stripSlash(path.trim());
  if (!clean.startsWith('/')) return desktopActionFailure('Invalid path');
  final res = await runDetached(
    'chmod',
    <String>[executable ? '+x' : '-x', '--', clean],
    timeout: const Duration(seconds: 4),
  );
  if (res.exitCode != 0) {
    return desktopActionFailure('chmod exited with ${res.exitCode}');
  }
  return _okNoPath;
}

/// Toggles write protection (`a-w` / `u+w`) for [path], matching macOS
/// Finder's "Locked" checkbox in Get Info.
Future<DesktopActionOutcome> setDesktopItemReadOnly(
  String path, {
  required bool readOnly,
}) async {
  final clean = _stripSlash(path.trim());
  if (!clean.startsWith('/')) return desktopActionFailure('Invalid path');
  final res = await runDetached(
    'chmod',
    <String>[readOnly ? 'a-w' : 'u+w', '--', clean],
    timeout: const Duration(seconds: 4),
  );
  if (res.exitCode != 0) {
    return desktopActionFailure('chmod exited with ${res.exitCode}');
  }
  return _okNoPath;
}

// ── Tags (`user.xdg.tags`) ────────────────────────────────────────────────────

/// One selectable macOS-style tag: a stable id, label and swatch color.
class DesktopTag {
  const DesktopTag(this.id, this.colorArgb);

  /// Stored verbatim inside `user.xdg.tags` (semicolon separated).
  final String id;

  /// Swatch color used by the menu and the icon corner dot.
  final int colorArgb;

  String label({required bool zh}) => switch (id) {
    'red' => zh ? '红色' : 'Red',
    'orange' => zh ? '橙色' : 'Orange',
    'yellow' => zh ? '黄色' : 'Yellow',
    'green' => zh ? '绿色' : 'Green',
    'blue' => zh ? '蓝色' : 'Blue',
    'purple' => zh ? '紫色' : 'Purple',
    'gray' => zh ? '灰色' : 'Gray',
    _ => id,
  };
}

/// The seven macOS-style tag colors, in menu order.
const List<DesktopTag> kDesktopTags = <DesktopTag>[
  DesktopTag('red', 0xFFFF5F57),
  DesktopTag('orange', 0xFFFF9F0A),
  DesktopTag('yellow', 0xFFFFD60A),
  DesktopTag('green', 0xFF28CD41),
  DesktopTag('blue', 0xFF0A84FF),
  DesktopTag('purple', 0xFFBF5AF2),
  DesktopTag('gray', 0xFF8E8E93),
];

/// Returns the swatch for a stored tag id, or `null` for unknown tags.
DesktopTag? desktopTagById(String id) {
  final key = id.trim().toLowerCase();
  for (final tag in kDesktopTags) {
    if (tag.id == key) return tag;
  }
  return null;
}

/// Parses a `user.xdg.tags` value into tag ids, preserving order and dropping
/// duplicates and blanks. Kept pure so tests do not need `getfattr`.
List<String> parseXdgTags(String raw) {
  final seen = <String>{};
  final out = <String>[];
  for (final part in raw.split(RegExp(r'[,;]'))) {
    final id = part.trim();
    if (id.isEmpty || !seen.add(id)) continue;
    out.add(id);
  }
  return out;
}

/// Serializes tag ids back into the `user.xdg.tags` format.
String encodeXdgTags(Iterable<String> tags) {
  final clean = <String>[
    for (final t in tags)
      if (t.trim().isNotEmpty) t.trim(),
  ];
  return clean.join(';');
}

/// Reads `user.xdg.tags` for [path]. Returns an empty list when unset or when
/// the filesystem has no extended attributes.
Future<List<String>> readDesktopTags(String path) async {
  if (resolveCommandPath('getfattr') == null) return const <String>[];
  final res = await runDetached(
    'getfattr',
    <String>['--only-values', '-n', 'user.xdg.tags', '--', path],
    timeout: const Duration(seconds: 4),
  );
  if (res.exitCode != 0) return const <String>[];
  return parseXdgTags(res.stdout);
}

/// Decodes `getfattr` C-style octal escapes (`\346\226\260`, `\\`, `\"`) back
/// into UTF-8 text so non-ASCII (e.g. CJK) filenames match on-disk paths.
String decodeGetfattrEscapes(String raw) {
  if (!raw.contains('\\')) return raw;
  final bytes = <int>[];
  for (var i = 0; i < raw.length; i++) {
    final unit = raw.codeUnitAt(i);
    if (unit == 0x5C /* \ */ && i + 1 < raw.length) {
      final next = raw.codeUnitAt(i + 1);
      if (i + 3 < raw.length &&
          _isOctalDigit(next) &&
          _isOctalDigit(raw.codeUnitAt(i + 2)) &&
          _isOctalDigit(raw.codeUnitAt(i + 3))) {
        final oct =
            ((next - 0x30) << 6) |
            ((raw.codeUnitAt(i + 2) - 0x30) << 3) |
            (raw.codeUnitAt(i + 3) - 0x30);
        bytes.add(oct & 0xFF);
        i += 3;
        continue;
      }
      if (next == 0x5C /* \ */ || next == 0x22 /* " */) {
        bytes.add(next);
        i++;
        continue;
      }
    }
    if (unit < 0x80) {
      bytes.add(unit);
    } else {
      bytes.addAll(utf8.encode(raw[i]));
    }
  }
  return utf8.decode(bytes, allowMalformed: true);
}

bool _isOctalDigit(int unit) => unit >= 0x30 && unit <= 0x37;

/// Decodes a `getfattr -d` attribute value in any of its three encodings:
/// quoted C-escaped text (`"..."`), base64 (`0s...`, emitted by default for
/// non-ASCII UTF-8 tag values like CJK), or hex (`0x...`).
String decodeGetfattrValue(String raw) {
  final value = raw.trim();
  if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
    return decodeGetfattrEscapes(value.substring(1, value.length - 1));
  }
  if (value.startsWith('0s')) {
    try {
      return utf8.decode(
        base64.decode(value.substring(2)),
        allowMalformed: true,
      );
    } on FormatException {
      return value;
    }
  }
  if (value.startsWith('0x') && value.length.isEven) {
    final bytes = <int>[];
    var valid = true;
    for (var i = 2; i < value.length; i += 2) {
      final b = int.tryParse(value.substring(i, i + 2), radix: 16);
      if (b == null) {
        valid = false;
        break;
      }
      bytes.add(b);
    }
    if (valid) return utf8.decode(bytes, allowMalformed: true);
  }
  return decodeGetfattrEscapes(value);
}

/// Parses `getfattr --dump` output into `path -> tag ids`.
///
/// The dump format is one `# file: <path>` header per file followed by
/// `user.xdg.tags="a;b"` (or `user.xdg.tags=0s...` for non-ASCII UTF-8 values).
/// Octal escapes on paths and text/base64/hex values are decoded back to UTF-8.
Map<String, List<String>> parseGetfattrDump(String output) {
  final out = <String, List<String>>{};
  String? current;
  for (final raw in output.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('# file:')) {
      final decoded = decodeGetfattrEscapes(
        line.substring('# file:'.length).trim(),
      );
      current = decoded.startsWith('/') ? decoded : '/$decoded';
      continue;
    }
    if (current == null) continue;
    final eq = line.indexOf('=');
    if (eq <= 0) continue;
    if (line.substring(0, eq).trim() != 'user.xdg.tags') continue;
    final value = decodeGetfattrValue(line.substring(eq + 1));
    final tags = parseXdgTags(value);
    if (tags.isNotEmpty) out[current] = tags;
  }
  return out;
}

/// Batch-reads `user.xdg.tags` for [paths] in one `getfattr` call.
///
/// Scanning the desktop reads tags for every icon at once instead of spawning
/// one process per file, which keeps a 200-item desktop at a single subprocess.
Future<Map<String, List<String>>> readDesktopTagsBatch(
  List<String> paths,
) async {
  if (paths.isEmpty) return const <String, List<String>>{};
  if (resolveCommandPath('getfattr') == null) return const <String, List<String>>{};
  const chunkSize = 120;
  final out = <String, List<String>>{};
  for (var start = 0; start < paths.length; start += chunkSize) {
    final chunk = paths.sublist(
      start,
      (start + chunkSize).clamp(0, paths.length),
    );
    final res = await runDetached(
      'getfattr',
      <String>['--absolute-names', '-d', '-n', 'user.xdg.tags', '--', ...chunk],
      timeout: const Duration(seconds: 6),
    );
    // getfattr exits non-zero when some files lack the attribute, but still
    // prints the ones that have it, so the body is parsed regardless.
    if (res.stdout.isEmpty) continue;
    out.addAll(parseGetfattrDump(res.stdout));
  }
  return out;
}

/// Toggles [tagId] on [paths] and writes the result back with `setfattr`.
Future<DesktopActionOutcome> toggleDesktopTag(
  List<String> paths,
  String tagId, {
  required bool enabled,
}) async {
  final tag = tagId.trim();
  if (tag.isEmpty) return desktopActionFailure('Empty tag');
  if (resolveCommandPath('setfattr') == null) {
    return desktopActionFailure('setfattr is not installed');
  }
  var changed = false;
  for (final raw in paths) {
    final path = _stripSlash(raw.trim());
    if (!path.startsWith('/')) continue;
    final current = await readDesktopTags(path);
    final next = <String>[
      for (final id in current)
        if (id != tag) id,
      if (enabled) tag,
    ];
    final value = encodeXdgTags(next);
    final res = await runDetached(
      'setfattr',
      value.isEmpty
          ? <String>['-x', 'user.xdg.tags', '--', path]
          : <String>['-n', 'user.xdg.tags', '-v', value, '--', path],
      timeout: const Duration(seconds: 4),
    );
    if (res.exitCode == 0) changed = true;
  }
  return changed
      ? _okNoPath
      : desktopActionFailure('setfattr failed');
}

// ── Share channels ────────────────────────────────────────────────────────────

/// A share target that exists on this machine right now.
class DesktopShareChannel {
  const DesktopShareChannel({
    required this.id,
    required this.labelEn,
    required this.labelZh,
    required this.run,
  });

  final String id;
  final String labelEn;
  final String labelZh;
  final Future<bool> Function(List<String> paths) run;

  String label({required bool zh}) => zh ? labelZh : labelEn;
}

/// Synchronously lists local share channels whose binaries exist in `PATH`,
/// without spawning any subprocess (used for zero-jitter first-frame menus).
List<DesktopShareChannel> resolveLocalShareChannels() {
  final channels = <DesktopShareChannel>[];
  if (resolveCommandPath('xdg-email') != null) {
    channels.add(
      DesktopShareChannel(
        id: 'email',
        labelEn: 'Email',
        labelZh: '邮件',
        run: (paths) async {
          final res = await runDetached(
            'xdg-email',
            <String>[
              for (final p in paths) ...<String>['--attach', p],
            ],
            environment: WaylandDisplay.openerEnvironment(),
            timeout: const Duration(seconds: 6),
          );
          return res.exitCode == 0;
        },
      ),
    );
  }
  if (resolveCommandPath('bluetooth-sendto') != null) {
    channels.add(
      DesktopShareChannel(
        id: 'bluetooth',
        labelEn: 'Bluetooth',
        labelZh: '蓝牙',
        run: (paths) async => spawnDetachedFireAndForget(
          'bluetooth-sendto',
          paths,
          environment: WaylandDisplay.openerEnvironment(),
        ),
      ),
    );
  }
  return channels;
}

/// Asynchronously probes paired KDE Connect devices (if `kdeconnect-cli` is
/// installed). Kept separate from [resolveLocalShareChannels] so the root
/// context menu never blocks or jumps while querying D-Bus devices.
Future<List<DesktopShareChannel>> resolveRemoteShareChannels() async {
  final kdeconnect = resolveCommandPath('kdeconnect-cli');
  if (kdeconnect == null) return const <DesktopShareChannel>[];
  final devices = await _pairedKdeConnectDevices(kdeconnect);
  return <DesktopShareChannel>[
    for (final device in devices)
      DesktopShareChannel(
        id: 'kdeconnect:${device.id}',
        labelEn: 'Send to ${device.name}',
        labelZh: '发送到 ${device.name}',
        run: (paths) async {
          var allOk = paths.isNotEmpty;
          for (final p in paths) {
            final ok = await spawnDetachedFireAndForget(
              kdeconnect,
              <String>['--device', device.id, '--share', p],
              environment: WaylandDisplay.openerEnvironment(),
            );
            if (!ok) allOk = false;
          }
          return allOk;
        },
      ),
  ];
}

/// Probes all available real share channels (local + paired KDE Connect).
Future<List<DesktopShareChannel>> resolveShareChannels() async =>
    <DesktopShareChannel>[
      ...resolveLocalShareChannels(),
      ...await resolveRemoteShareChannels(),
    ];

class _KdeConnectDevice {
  const _KdeConnectDevice(this.id, this.name);
  final String id;
  final String name;
}

/// Parses `kdeconnect-cli -l --id-name-only` output (`id name` per line).
List<({String id, String name})> parseKdeConnectDevices(String output) {
  final out = <({String id, String name})>[];
  for (final raw in output.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final space = line.indexOf(' ');
    if (space <= 0) continue;
    final id = line.substring(0, space).trim();
    final name = line.substring(space + 1).trim();
    if (id.isEmpty || name.isEmpty) continue;
    out.add((id: id, name: name));
  }
  return out;
}

Future<List<_KdeConnectDevice>> _pairedKdeConnectDevices(String cli) async {
  final res = await runDetached(
    cli,
    const <String>['--list-devices', '--id-name-only', '--paired-only'],
    timeout: const Duration(seconds: 4),
  );
  if (res.exitCode != 0) return const <_KdeConnectDevice>[];
  return <_KdeConnectDevice>[
    for (final d in parseKdeConnectDevices(res.stdout))
      _KdeConnectDevice(d.id, d.name),
  ];
}

// ── File manager scripts ──────────────────────────────────────────────────────

/// One executable in a file manager's scripts directory.
class DesktopScriptEntry {
  const DesktopScriptEntry({
    required this.path,
    required this.name,
    required this.directory,
  });

  final String path;
  final String name;
  final String directory;
}

/// Script directories that file managers expose in their own context menus.
///
/// Nautilus, Nemo and Caja all read `~/.local/share/<app>/scripts`, so listing
/// them gives desktop right-click the same entries those file managers show.
List<String> desktopScriptDirs({Map<String, String>? env}) {
  final e = env ?? Platform.environment;
  final home = e['HOME']?.trim() ?? '';
  if (!home.startsWith('/')) return const <String>[];
  final dataHome = e['XDG_DATA_HOME']?.trim();
  final base = (dataHome != null && dataHome.startsWith('/'))
      ? dataHome.replaceAll(RegExp(r'/+$'), '')
      : '${home.replaceAll(RegExp(r'/+$'), '')}/.local/share';
  return <String>[
    '$base/nautilus/scripts',
    '$base/nemo/scripts',
    '$base/caja/scripts',
  ];
}

/// Lists executable scripts from every existing script directory.
Future<List<DesktopScriptEntry>> listDesktopScripts({
  Map<String, String>? env,
}) async {
  final out = <DesktopScriptEntry>[];
  final seen = <String>{};
  for (final dir in desktopScriptDirs(env: env)) {
    final directory = Directory(dir);
    try {
      if (!await directory.exists()) continue;
      await for (final entity in directory.list(followLinks: true)) {
        if (entity is! File) continue;
        final name = entity.path.split('/').last;
        if (name.startsWith('.')) continue;
        final stat = await entity.stat();
        if ((stat.mode & 0x49) == 0) continue;
        if (!seen.add(name)) continue;
        out.add(
          DesktopScriptEntry(path: entity.path, name: name, directory: dir),
        );
      }
    } on FileSystemException {
      continue;
    }
  }
  out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return out;
}

/// Runs a file-manager script the way Nautilus does: selected paths go in
/// `NAUTILUS_SCRIPT_SELECTED_FILE_PATHS`, one per line.
Future<bool> runDesktopScript(
  DesktopScriptEntry script,
  List<String> paths,
) async {
  final env = <String, String>{
    ...WaylandDisplay.openerEnvironment(),
    'NAUTILUS_SCRIPT_SELECTED_FILE_PATHS': paths.join('\n'),
    'NAUTILUS_SCRIPT_SELECTED_URIS': <String>[
      for (final p in paths) Uri.file(p).toString(),
    ].join('\n'),
    'NAUTILUS_SCRIPT_CURRENT_URI': paths.isEmpty
        ? ''
        : Uri.file(_parentOf(paths.first) ?? paths.first).toString(),
  };
  return spawnDetachedFireAndForget(script.path, const <String>[], environment: env);
}

// ── Helpers ───────────────────────────────────────────────────────────────────

String _stripSlash(String path) =>
    path.length > 1 && path.endsWith('/')
        ? path.substring(0, path.length - 1)
        : path;

String _baseOf(String path) {
  final clean = _stripSlash(path);
  final slash = clean.lastIndexOf('/');
  return slash >= 0 ? clean.substring(slash + 1) : clean;
}

String? _parentOf(String path) {
  final clean = _stripSlash(path);
  final slash = clean.lastIndexOf('/');
  if (slash < 0) return null;
  if (slash == 0) return '/';
  return clean.substring(0, slash);
}

String _relativeTo(String parent, String path) {
  final cleanParent = _stripSlash(parent);
  final clean = _stripSlash(path);
  if (clean == cleanParent) return _baseOf(clean);
  if (clean.startsWith('$cleanParent/')) {
    return clean.substring(cleanParent.length + 1);
  }
  return clean;
}

String _nonColliding(String dir, String desiredName) {
  final base = _stripSlash(dir);
  final first = '$base/$desiredName';
  if (FileSystemEntity.typeSync(first, followLinks: false) ==
      FileSystemEntityType.notFound) {
    return first;
  }
  final dot = desiredName.lastIndexOf('.');
  final hasExt = dot > 0 && dot < desiredName.length - 1;
  final stem = hasExt ? desiredName.substring(0, dot) : desiredName;
  final ext = hasExt ? desiredName.substring(dot) : '';
  for (var i = 2; i < 1000; i++) {
    final candidate = '$base/$stem $i$ext';
    if (FileSystemEntity.typeSync(candidate, followLinks: false) ==
        FileSystemEntityType.notFound) {
      return candidate;
    }
  }
  return '$base/$stem ${DateTime.now().millisecondsSinceEpoch}$ext';
}

// ── Undo Stack (Rename / Move / New Folder With Selection / Trash Put Back) ──

/// Semantic kind of reversible desktop file action.
enum DesktopUndoKind { rename, move, trash }

/// Single reversible desktop file operation stored on [DesktopUndoStack].
class DesktopUndoEntry {
  const DesktopUndoEntry({
    required this.kind,
    this.moves = const <({String from, String to})>[],
    this.trashedPaths = const <String>[],
    this.createdDirPath,
  });

  final DesktopUndoKind kind;
  final List<({String from, String to})> moves;
  final List<String> trashedPaths;
  final String? createdDirPath;

  String label({required bool zh}) => switch (kind) {
    DesktopUndoKind.rename => zh ? '撤销重命名' : 'Undo Rename',
    DesktopUndoKind.move => zh ? '撤销移动' : 'Undo Move',
    DesktopUndoKind.trash => zh ? '放回原处' : 'Put Back from Trash',
  };
}

/// Bounded LIFO stack of reversible desktop file actions (`Cmd+Z` / `Ctrl+Z`).
class DesktopUndoStack {
  DesktopUndoStack({this.maxEntries = 20});

  final int maxEntries;
  final List<DesktopUndoEntry> _entries = <DesktopUndoEntry>[];

  bool get canUndo => _entries.isNotEmpty;

  String? peekLabel({required bool zh}) =>
      _entries.isEmpty ? null : _entries.last.label(zh: zh);

  void _push(DesktopUndoEntry entry) {
    _entries.add(entry);
    while (_entries.length > maxEntries) {
      _entries.removeAt(0);
    }
  }

  void recordRename({required String fromPath, required String toPath}) {
    if (fromPath.isEmpty || toPath.isEmpty || fromPath == toPath) return;
    _push(
      DesktopUndoEntry(
        kind: DesktopUndoKind.rename,
        moves: <({String from, String to})>[(from: fromPath, to: toPath)],
      ),
    );
  }

  void recordMove(
    List<({String from, String to})> moves, {
    String? createdDirPath,
  }) {
    if (moves.isEmpty) return;
    _push(
      DesktopUndoEntry(
        kind: DesktopUndoKind.move,
        moves: List<({String from, String to})>.unmodifiable(moves),
        createdDirPath: createdDirPath,
      ),
    );
  }

  void recordTrash(List<String> originalPaths) {
    final clean = <String>[
      for (final p in originalPaths)
        if (p.trim().startsWith('/')) _stripSlash(p.trim()),
    ];
    if (clean.isEmpty) return;
    _push(
      DesktopUndoEntry(
        kind: DesktopUndoKind.trash,
        trashedPaths: List<String>.unmodifiable(clean),
      ),
    );
  }

  /// Reverts the most recent recorded desktop file action.
  Future<({bool ok, DesktopUndoEntry? entry, String? error})> undoLast({
    Future<List<String>> Function()? trashRootsOverride,
  }) async {
    if (_entries.isEmpty) {
      return (ok: false, entry: null, error: 'Nothing to undo');
    }
    final entry = _entries.removeLast();
    switch (entry.kind) {
      case DesktopUndoKind.rename || DesktopUndoKind.move:
        var anyOk = false;
        for (final move in entry.moves.reversed) {
          final current = _stripSlash(move.to);
          final original = _stripSlash(move.from);
          if (await FileSystemEntity.type(current, followLinks: false) ==
              FileSystemEntityType.notFound) {
            continue;
          }
          final parent = _parentOf(original);
          if (parent == null) continue;
          final target =
              await FileSystemEntity.type(original, followLinks: false) ==
                  FileSystemEntityType.notFound
              ? original
              : _nonColliding(parent, _baseOf(original));
          if (await _renameOrMove(current, target)) {
            anyOk = true;
          }
        }
        final createdDir = entry.createdDirPath;
        if (createdDir != null && createdDir.startsWith('/')) {
          try {
            final dir = Directory(createdDir);
            if (await dir.exists() && await dir.list().isEmpty) {
              await dir.delete();
            }
          } on FileSystemException {
            // Keep folder if user already added other files inside.
          }
        }
        return (
          ok: anyOk,
          entry: entry,
          error: anyOk ? null : 'Could not restore original path',
        );
      case DesktopUndoKind.trash:
        final roots = trashRootsOverride != null
            ? await trashRootsOverride()
            : await resolveAllTrashRoots();
        final restored = await restoreTrashedPaths(
          entry.trashedPaths,
          trashRoots: roots,
        );
        return (
          ok: restored > 0,
          entry: entry,
          error: restored > 0 ? null : 'Could not locate item in Trash',
        );
    }
  }
}

/// Shared undo stack for Desktop File Icons operations.
final DesktopUndoStack shellDesktopUndoStack = DesktopUndoStack();

Future<bool> _renameOrMove(String from, String to) async {
  try {
    final type = await FileSystemEntity.type(from, followLinks: false);
    if (type == FileSystemEntityType.directory) {
      await Directory(from).rename(to);
    } else if (type == FileSystemEntityType.link) {
      await Link(from).rename(to);
    } else if (type == FileSystemEntityType.file) {
      await File(from).rename(to);
    } else {
      return false;
    }
    return true;
  } on FileSystemException {
    final res = await runDetached('mv', <String>['--', from, to]);
    return res.exitCode == 0;
  }
}

/// Parses the `Path=` field from a Freedesktop `.trashinfo` file, resolving
/// relative paths against the trash root's parent mount directory.
String? parseTrashInfoOriginalPath(String content, {required String trashRoot}) {
  for (final rawLine in const LineSplitter().convert(content)) {
    final line = rawLine.trim();
    if (!line.startsWith('Path=')) continue;
    final encoded = line.substring(5).trim();
    if (encoded.isEmpty) return null;
    final decoded = Uri.decodeComponent(encoded);
    if (decoded.startsWith('/')) return _stripSlash(decoded);
    final parent = _parentOf(trashRoot) ?? '/';
    return _stripSlash(parent == '/' ? '/$decoded' : '$parent/$decoded');
  }
  return null;
}

/// Restores [originalPaths] from Freedesktop Trash directories back to their
/// original locations, removing matching `.trashinfo` records.
Future<int> restoreTrashedPaths(
  List<String> originalPaths, {
  required List<String> trashRoots,
}) async {
  final wanted = <String>{
    for (final p in originalPaths)
      if (p.trim().startsWith('/')) _stripSlash(p.trim()),
  };
  if (wanted.isEmpty) return 0;

  var restored = 0;
  for (final root in trashRoots) {
    final infoDir = Directory('$root/info');
    final filesDir = '$root/files';
    if (!await infoDir.exists()) continue;

    final candidates = <({String infoPath, String filePath, String origPath, int mtime})>[];
    try {
      await for (final entity in infoDir.list(followLinks: false)) {
        if (entity is! File || !entity.path.endsWith('.trashinfo')) continue;
        final text = await entity.readAsString();
        final orig = parseTrashInfoOriginalPath(text, trashRoot: root);
        if (orig == null || !wanted.contains(orig)) continue;
        final base = _baseOf(entity.path);
        final itemName = base.substring(0, base.length - '.trashinfo'.length);
        final trashedFile = '$filesDir/$itemName';
        final stat = await entity.stat();
        candidates.add((
          infoPath: entity.path,
          filePath: trashedFile,
          origPath: orig,
          mtime: stat.modified.millisecondsSinceEpoch,
        ));
      }
    } on FileSystemException {
      continue;
    }

    // Prefer the most recently trashed copy when multiple exist.
    candidates.sort((a, b) => b.mtime.compareTo(a.mtime));
    for (final c in candidates) {
      if (!wanted.contains(c.origPath)) continue;
      if (await FileSystemEntity.type(c.filePath, followLinks: false) ==
          FileSystemEntityType.notFound) {
        continue;
      }
      final parent = _parentOf(c.origPath);
      if (parent == null) continue;
      await Directory(parent).create(recursive: true);
      final dest =
          await FileSystemEntity.type(c.origPath, followLinks: false) ==
              FileSystemEntityType.notFound
          ? c.origPath
          : _nonColliding(parent, _baseOf(c.origPath));
      if (await _renameOrMove(c.filePath, dest)) {
        wanted.remove(c.origPath);
        restored++;
        try {
          await File(c.infoPath).delete();
        } on FileSystemException {
          // Ignore stale info cleanup failure.
        }
      }
    }
    if (wanted.isEmpty) break;
  }
  return restored;
}

// ── Quick Look Archive & PDF Preview Helpers ─────────────────────────────────

/// Lists member paths inside a `.zip`, `.tar.*`, `.7z`, or `.rar` archive for
/// Quick Look preview without extracting anything to disk.
Future<List<String>> listArchivePreviewEntries(
  String archivePath, {
  int maxEntries = 80,
}) async {
  final ext = archiveExtensionOf(_baseOf(archivePath));
  if (ext == null) return const <String>[];
  final env = _utf8ArchiveEnv();

  DetachedResult? res;
  if (ext == 'zip') {
    if (resolveCommandPath('zipinfo') != null) {
      res = await runDetached(
        'zipinfo',
        <String>['-1', '--', archivePath],
        environment: env,
        timeout: const Duration(seconds: 5),
      );
    } else if (resolveCommandPath('unzip') != null) {
      res = await runDetached(
        'unzip',
        <String>['-Z1', '--', archivePath],
        environment: env,
        timeout: const Duration(seconds: 5),
      );
    }
  } else if (ext == 'tar' ||
      ext.startsWith('tar.') ||
      ext == 'tgz' ||
      ext == 'tbz2' ||
      ext == 'txz' ||
      ext == 'tzst') {
    if (resolveCommandPath('tar') != null) {
      res = await runDetached(
        'tar',
        <String>['-tf', archivePath],
        environment: env,
        timeout: const Duration(seconds: 5),
      );
    }
  } else if (ext == '7z' && resolveCommandPath('7z') != null) {
    res = await runDetached(
      '7z',
      <String>['l', '-ba', '-slt', '--', archivePath],
      environment: env,
      timeout: const Duration(seconds: 5),
    );
    if (res.exitCode == 0) {
      final out = <String>[];
      for (final line in const LineSplitter().convert(res.stdout)) {
        if (line.startsWith('Path = ')) {
          final p = line.substring(7).trim();
          if (p.isNotEmpty && p != archivePath) out.add(p);
          if (out.length >= maxEntries) break;
        }
      }
      return out;
    }
    return const <String>[];
  } else if (ext == 'rar' && resolveCommandPath('unrar') != null) {
    res = await runDetached(
      'unrar',
      <String>['lb', '--', archivePath],
      environment: env,
      timeout: const Duration(seconds: 5),
    );
  }
  if (res == null || res.exitCode != 0) return const <String>[];
  final out = <String>[];
  for (final raw in const LineSplitter().convert(res.stdout)) {
    final clean = raw.trim();
    if (clean.isEmpty) continue;
    out.add(clean);
    if (out.length >= maxEntries) break;
  }
  return out;
}

/// Renders page 1 of a PDF file to a cached PNG inside `/tmp` using `pdftoppm`
/// (from `poppler-utils`) for Quick Look preview. Returns `null` when
/// `pdftoppm` is absent or rendering fails.
Future<String?> renderPdfFirstPagePreview(
  String pdfPath, {
  int modifiedMs = 0,
}) async {
  if (!pdfPath.toLowerCase().endsWith('.pdf')) return null;
  if (resolveCommandPath('pdftoppm') == null) return null;
  final key = '${pdfPath.hashCode.toUnsigned(32)}_$modifiedMs';
  final cacheDir = Directory('${Directory.systemTemp.path}/denial_ql_pdf');
  final prefix = '${cacheDir.path}/p_$key';
  final expectedPng = '$prefix.png';
  if (await File(expectedPng).exists()) return expectedPng;
  try {
    await cacheDir.create(recursive: true);
  } on FileSystemException {
    return null;
  }
  final res = await runDetached(
    'pdftoppm',
    <String>['-png', '-f', '1', '-l', '1', '-scale-to', '960', '-singlefile', pdfPath, prefix],
    timeout: const Duration(seconds: 8),
  );
  if (res.exitCode != 0) return null;
  return await File(expectedPng).exists() ? expectedPng : null;
}

// ── Dropped Raw Content Saving (Browser Images / Text / URLs) ────────────────

/// Persists raw image bytes, web URLs, or plain text dropped from an external
/// application into [targetDir] as a clean Desktop file.
Future<DesktopActionOutcome> saveDroppedContentToDirectory({
  required String targetDir,
  required String mimeType,
  required Uint8List data,
  required bool zh,
}) async {
  if (data.isEmpty) return desktopActionFailure('Empty drop payload');
  final dir = _stripSlash(targetDir);
  await Directory(dir).create(recursive: true);
  final mime = mimeType.trim().toLowerCase();

  if (mime.startsWith('image/')) {
    final ext = switch (mime) {
      'image/jpeg' || 'image/jpg' => '.jpg',
      'image/webp' => '.webp',
      'image/gif' => '.gif',
      'image/bmp' => '.bmp',
      _ => '.png',
    };
    final dest = _nonColliding(
      dir,
      '${zh ? '拖放的图片' : 'Dropped Image'}$ext',
    );
    try {
      await File(dest).writeAsBytes(data, flush: true);
      return (ok: true, path: dest, error: null);
    } on FileSystemException catch (e) {
      return desktopActionFailure(e.message);
    }
  }

  final text = utf8.decode(data, allowMalformed: true).trim();
  if (text.isEmpty) return desktopActionFailure('Blank text payload');

  // Single HTTP(S) URL -> create a Freedesktop web link (.desktop Type=Link).
  final lines = const LineSplitter()
      .convert(text)
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList(growable: false);
  if (lines.length == 1) {
    final uri = Uri.tryParse(lines.first);
    if (uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty) {
      final host = uri.host.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final dest = _nonColliding(dir, '$host.desktop');
      final desktopContent =
          '[Desktop Entry]\nType=Link\nName=$host\nURL=${lines.first}\nIcon=text-html\n';
      try {
        await File(dest).writeAsString(desktopContent, flush: true);
        return (ok: true, path: dest, error: null);
      } on FileSystemException catch (e) {
        return desktopActionFailure(e.message);
      }
    }
  }

  final dest = _nonColliding(
    dir,
    zh ? '剪辑文本.txt' : 'Text Clipping.txt',
  );
  try {
    await File(dest).writeAsString('$text\n', flush: true);
    return (ok: true, path: dest, error: null);
  } on FileSystemException catch (e) {
    return desktopActionFailure(e.message);
  }
}

/// Returns whether [path] lives inside a transient app-staging or cache
/// directory (such as `/tmp`, `/var/tmp`, `/run`, `/dev/shm`, or `/.cache/`)
/// whose files should be copied rather than moved when dragged into a
/// persistent user folder like `~/Desktop`.
bool isTransientTempPath(String path) {
  final clean = _stripSlash(path.trim());
  if (clean.isEmpty) return false;
  return clean == '/tmp' ||
      clean.startsWith('/tmp/') ||
      clean == '/var/tmp' ||
      clean.startsWith('/var/tmp/') ||
      clean == '/run' ||
      clean.startsWith('/run/') ||
      clean == '/dev/shm' ||
      clean.startsWith('/dev/shm/') ||
      clean.contains('/.cache/');
}

/// Returns `true` when [sourcePath] should be copied instead of moved because
/// it comes from a transient staging folder into a persistent [targetDir].
bool shouldProtectTransientSource(String sourcePath, String targetDir) =>
    isTransientTempPath(sourcePath) && !isTransientTempPath(targetDir);

/// Attempts an instant atomic same-filesystem `rename(2)` from [src] to
/// [dest]. Returns `false` cleanly on cross-device (`EXDEV`), read-only
/// (`EACCES`/`EROFS`), missing source, or self/descendant cycles so callers can
/// safely fall back to `cp -a`.
Future<bool> tryAtomicSameFsMove(String src, String dest) async {
  final cleanSrc = _stripSlash(src);
  final cleanDest = _stripSlash(dest);
  if (cleanSrc.isEmpty ||
      cleanDest.isEmpty ||
      cleanSrc == cleanDest ||
      cleanDest.startsWith('$cleanSrc/')) {
    return false;
  }
  final type = await FileSystemEntity.type(cleanSrc, followLinks: false);
  if (type == FileSystemEntityType.notFound) return false;
  try {
    switch (type) {
      case FileSystemEntityType.directory:
        await Directory(cleanSrc).rename(cleanDest);
      case FileSystemEntityType.link:
        await Link(cleanSrc).rename(cleanDest);
      default:
        await File(cleanSrc).rename(cleanDest);
    }
    return true;
  } on FileSystemException {
    return false;
  }
}

