import 'dart:convert';
import 'dart:io';

/// Canonical XDG JSON file store with atomic temp-file rename writes.
///
/// Shared by `denial_shell_kit`, `denial_topbar`, and `denial_dock` so config
/// directory resolution, malformed-JSON recovery, and atomic writes live in
/// one place.
class KitJsonFileStore {
  KitJsonFileStore(this.file);

  /// Null when neither `XDG_CONFIG_HOME` nor `HOME` is an absolute path.
  final File? file;

  static int _tempCounter = 0;

  /// Resolves `$XDG_CONFIG_HOME/denial/plugins/<fileName>` (falling back to
  /// `$HOME/.config/denial/plugins/<fileName>`).
  static File? pluginFile(String fileName, {Map<String, String>? environment}) {
    final env = environment ?? Platform.environment;
    final configured = env['XDG_CONFIG_HOME'];
    final home = env['HOME'];
    final root = configured != null && configured.startsWith('/')
        ? configured
        : home != null && home.startsWith('/')
        ? '$home/.config'
        : null;
    return root == null ? null : File('$root/denial/plugins/$fileName');
  }

  /// Reads a JSON object synchronously, returning an empty map when the file
  /// does not exist or cannot be decoded.
  Map<String, dynamic> readSync() {
    final target = file;
    if (target == null) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(target.readAsStringSync());
      return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } on Object {
      return <String, dynamic>{};
    }
  }

  /// Reads a JSON object asynchronously. Returns `{}` when the file is
  /// missing (`ENOENT`). When [strict] is true, malformed JSON or non-object
  /// roots throw [FormatException] so callers can surface corrupt preferences
  /// rather than silently overwriting them.
  Future<Map<String, dynamic>> readAsync({bool strict = false}) async {
    final target = file;
    if (target == null) return <String, dynamic>{};
    try {
      final text = await target.readAsString();
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) return decoded;
      if (strict) throw const FormatException('Expected a JSON object');
      return <String, dynamic>{};
    } on FileSystemException catch (error) {
      if (error.osError?.errorCode == 2) return <String, dynamic>{};
      rethrow;
    } on FormatException {
      if (strict) rethrow;
      return <String, dynamic>{};
    }
  }

  /// Atomically writes [json] synchronously using a unique sibling `.tmp` file.
  bool writeSync(Map<String, dynamic> json, {bool pretty = false}) {
    final target = file;
    if (target == null) return false;
    try {
      target.parent.createSync(recursive: true);
      final encoded = pretty
          ? const JsonEncoder.withIndent('  ').convert(json)
          : jsonEncode(json);
      final temp = File('${target.path}.$pid.${_tempCounter++}.tmp')
        ..writeAsStringSync('$encoded\n');
      temp.renameSync(target.path);
      return true;
    } on FileSystemException {
      return false;
    }
  }

  /// Atomically writes [json] asynchronously using a unique sibling `.tmp` file.
  Future<void> writeAsync(
    Map<String, dynamic> json, {
    bool pretty = true,
  }) async {
    final target = file;
    if (target == null) return;
    await target.parent.create(recursive: true);
    final encoded = pretty
        ? const JsonEncoder.withIndent('  ').convert(json)
        : jsonEncode(json);
    final temp = File('${target.path}.$pid.${_tempCounter++}.tmp');
    try {
      await temp.writeAsString('$encoded\n', flush: true);
      await temp.rename(target.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }
}

/// `denial_shell_kit.json`: the settings the dock and the top bar share,
/// kept beside the plugins' own preferences.
///
/// A file without a version was written when the store held only the look,
/// which is what version 1 held. Version 3 added the looks and the presets
/// the user made, under `looks` and `userPresets`; it changed no older key,
/// so an older file is read as it is and gains the version at its next
/// write. A file with a newer version is read but
/// never written, so a build cannot drop settings it does not know; for the
/// same reason every write keeps the keys it was not asked to change.
class KitStore {
  KitStore(this.file) : _io = KitJsonFileStore(file);

  /// The version this build writes.
  static const int version = 3;

  /// Null when the program has no configuration directory; nothing is kept
  /// then.
  final File? file;
  final KitJsonFileStore _io;

  Map<String, dynamic>? _cache;

  static File? defaultFile() =>
      KitJsonFileStore.pluginFile('denial_shell_kit.json');

  /// Where presets written out as files are kept: `presets` beside the
  /// store's own file. Null when there is no configuration directory.
  Directory? get presetsDirectory {
    final file = this.file;
    return file == null ? null : Directory('${file.parent.path}/presets');
  }

  /// Drops the in-memory cache so the next [read] re-parses from disk.
  void clearCache() => _cache = null;

  Map<String, dynamic> read() {
    final cached = _cache;
    if (cached != null) return Map<String, dynamic>.of(cached);
    final map = _io.readSync();
    _cache = map;
    return Map<String, dynamic>.of(map);
  }

  /// Whether this build may write the file, decided once from its version.
  late final bool mayWrite = (() {
    final found = read()['version'];
    return found is! int || found <= version;
  })();

  /// Sets [key] and stamps the version, leaving every other key as it was.
  void put(String key, Object? value) {
    if (file == null || !mayWrite) return;
    final json = read()
      ..['version'] = version
      ..[key] = value;
    _cache = Map<String, dynamic>.of(json);
    _io.writeSync(json);
  }

  /// The dock shows unless the file says otherwise.
  static bool dockOf(Map<String, dynamic> json) => json['dock'] != false;

  static String? textOf(Map<String, dynamic> json, String key) {
    final value = json[key];
    return value is String ? value : null;
  }
}

/// Resolves effective shell UI scale against [hostScale] and optional [override].
double resolveKitScale(double hostScale, double? override) {
  final base = hostScale.isFinite && hostScale > 0 ? hostScale : 1.0;
  if (override == null || !override.isFinite) return base;
  return override.clamp(0.75, 1.50).toDouble();
}

/// The store every notifier of the kit reads and writes.
final KitStore kitStore = KitStore(KitStore.defaultFile());
