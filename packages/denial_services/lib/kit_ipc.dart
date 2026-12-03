import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Parsed single-line command sent to the Denial shell local IPC channel.
class KitIpcCommand {
  const KitIpcCommand({
    required this.verb,
    required this.args,
    required this.rawLine,
  });

  final String verb;
  final List<String> args;
  final String rawLine;

  List<String> get words => <String>[verb, ...args];

  /// Everything after [verb], trimmed (preserving spaces in shell commands).
  String get rest {
    final trimmed = rawLine.trim();
    final idx = trimmed.indexOf(RegExp(r'\s'));
    if (idx < 0) return '';
    return trimmed.substring(idx + 1).trim();
  }
}

/// Parses one line of IPC text into a [KitIpcCommand], returning `null` for
/// blank lines or `#` comments.
KitIpcCommand? parseKitIpcLine(String line) {
  final trimmed = line.trim();
  if (trimmed.isEmpty || trimmed.startsWith('#')) return null;
  final parts = trimmed.split(RegExp(r'\s+'));
  if (parts.isEmpty || parts.first.isEmpty) return null;
  return KitIpcCommand(
    verb: parts.first.toLowerCase(),
    args: parts.length > 1 ? parts.sublist(1) : const <String>[],
    rawLine: trimmed,
  );
}

/// Canonical Unix domain socket path for local Denial shell control.
String kitIpcSocketPath({Map<String, String>? env}) {
  final environment = env ?? Platform.environment;
  final runtime = environment['XDG_RUNTIME_DIR']?.trim();
  if (runtime != null && runtime.isNotEmpty) {
    return '$runtime/denial-shell.sock';
  }
  return '${Directory.systemTemp.path}/denial-shell.sock';
}

/// Canonical drop-in command file path for shell scripts without `nc`/`socat`.
String? kitIpcFilePath({Map<String, String>? env}) {
  final environment = env ?? Platform.environment;
  final home = environment['HOME']?.trim();
  if (home == null || home.isEmpty) return null;
  return '$home/.config/denial/plugins/denial_shell.ipc';
}

typedef KitIpcHandler = FutureOr<String> Function(KitIpcCommand command);

/// Standardized local IPC server for Denial shell plugins.
///
/// Exposes:
/// - A zero-polling Unix domain socket (`$XDG_RUNTIME_DIR/denial-shell.sock`)
///   returning synchronous line responses (`ok`, `err: ...`, or query output).
/// - An optional watched command file (`~/.config/denial/plugins/denial_shell.ipc`)
///   so plain shell redirection (`echo 'action panel.control_center' > ...`)
///   works with zero dependencies.
class KitIpcServer {
  KitIpcServer({this.socketPath, this.ipcFilePath});

  static final KitIpcServer instance = KitIpcServer();

  final String? socketPath;
  final String? ipcFilePath;

  ServerSocket? _server;
  StreamSubscription<Socket>? _acceptSub;
  StreamSubscription<FileSystemEvent>? _fileWatchSub;
  Timer? _fileSettle;
  KitIpcHandler? _handler;
  Object? _owner;
  String? _boundSocketPath;
  bool _running = false;
  Future<void>? _binding;

  bool get isRunning => _running;
  String get effectiveSocketPath => socketPath ?? kitIpcSocketPath();

  Future<void> start(KitIpcHandler handler, {Object? owner}) async {
    _handler = handler;
    if (owner != null) _owner = owner;
    if (_running) {
      await _binding;
      return;
    }
    _running = true;
    final work = _startInternal();
    _binding = work;
    await work;
  }

  Future<void> _startInternal() async {
    await _bindUnixSocket();
    _startFileWatcher();
  }

  Future<void> _bindUnixSocket() async {
    final path = effectiveSocketPath;
    try {
      final entityType = FileSystemEntity.typeSync(path, followLinks: false);
      if (entityType != FileSystemEntityType.notFound) {
        try {
          File(path).deleteSync();
        } on FileSystemException {
          try {
            Link(path).deleteSync();
          } on FileSystemException {
            // ignore
          }
        }
      }
      final parent = File(path).parent;
      if (!parent.existsSync()) {
        parent.createSync(recursive: true);
      }
      final address = InternetAddress(path, type: InternetAddressType.unix);
      final server = await ServerSocket.bind(address, 0);
      if (!_running) {
        await server.close();
        try {
          File(path).deleteSync();
        } on Object {
          // ignore
        }
        return;
      }
      _server = server;
      _boundSocketPath = path;
      _acceptSub = server.listen(
        _handleClient,
        onError: (Object _) {},
      );
    } on Object catch (err) {
      stderr.writeln('denial_shell_kit: KitIpcServer bind($path) failed: $err');
    }
  }

  void _handleClient(Socket client) {
    final buffer = StringBuffer();
    client.listen(
      (bytes) {
        buffer.write(utf8.decode(bytes, allowMalformed: true));
        final text = buffer.toString();
        if (!text.contains('\n')) return;
        final lines = text.split('\n');
        buffer
          ..clear()
          ..write(lines.removeLast());
        unawaited(_dispatchLines(lines, client));
      },
      onDone: () {
        final tail = buffer.toString().trim();
        if (tail.isNotEmpty) {
          unawaited(
            _dispatchLines(<String>[tail], client).whenComplete(() {
              try {
                client.destroy();
              } on Object {
                // ignore
              }
            }),
          );
        } else {
          try {
            client.destroy();
          } on Object {
            // ignore
          }
        }
      },
      onError: (Object _) {
        try {
          client.destroy();
        } on Object {
          // ignore
        }
      },
    );
  }

  Future<void> _dispatchLines(List<String> lines, Socket? replyTo) async {
    final handler = _handler;
    if (handler == null) return;
    for (final raw in lines) {
      final cmd = parseKitIpcLine(raw);
      if (cmd == null) continue;
      String reply;
      try {
        reply = await handler(cmd);
      } on Object catch (e) {
        reply = 'err: $e';
      }
      if (replyTo != null) {
        try {
          replyTo.write('$reply\n');
          await replyTo.flush();
        } on Object {
          return;
        }
      }
    }
  }

  void _startFileWatcher() {
    final path = ipcFilePath ?? kitIpcFilePath();
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      final dir = file.parent;
      if (!dir.existsSync()) return;
      _fileWatchSub = dir
          .watch()
          .where((event) => event.path == file.path)
          .listen((_) {
            _fileSettle?.cancel();
            _fileSettle = Timer(const Duration(milliseconds: 40), () {
              try {
                if (!file.existsSync()) return;
                final content = file.readAsStringSync();
                if (content.trim().isEmpty) return;
                // Truncate immediately after reading so repeated identical
                // commands always execute cleanly.
                file.writeAsStringSync('');
                unawaited(_dispatchLines(content.split('\n'), null));
              } on FileSystemException {
                return;
              }
            });
          }, onError: (Object _) {});
    } on Object {
      // Directory watch unavailable; Unix socket still works.
    }
  }

  Future<void> stop({Object? owner}) async {
    if (owner != null && _owner != null && !identical(_owner, owner)) {
      return;
    }
    _running = false;
    _owner = null;
    _handler = null;
    _binding = null;
    _fileSettle?.cancel();
    _fileSettle = null;
    await _fileWatchSub?.cancel();
    _fileWatchSub = null;
    await _acceptSub?.cancel();
    _acceptSub = null;
    try {
      await _server?.close();
    } on Object {
      // ignore
    }
    _server = null;
    final path = _boundSocketPath;
    _boundSocketPath = null;
    if (path != null) {
      try {
        final f = File(path);
        if (f.existsSync()) f.deleteSync();
      } on Object {
        // ignore
      }
    }
  }
}
