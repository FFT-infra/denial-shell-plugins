import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'detached_run.dart';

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
///
/// Prefers `$XDG_RUNTIME_DIR/denial-shell.sock`, then falls back to a
/// user-private config directory (`$XDG_CONFIG_HOME/denial/plugins` or
/// `$HOME/.config/denial/plugins`) instead of world-traversable `/tmp`.
String kitIpcSocketPath({Map<String, String>? env}) {
  final environment = env ?? Platform.environment;
  final runtime = environment['XDG_RUNTIME_DIR']?.trim();
  if (runtime != null && runtime.isNotEmpty) {
    return '$runtime/denial-shell.sock';
  }
  final xdgConfig = environment['XDG_CONFIG_HOME']?.trim();
  if (xdgConfig != null && xdgConfig.startsWith('/')) {
    return '$xdgConfig/denial/plugins/denial-shell.sock';
  }
  final home = environment['HOME']?.trim();
  if (home != null && home.startsWith('/')) {
    return '$home/.config/denial/plugins/denial-shell.sock';
  }
  return '${Directory.systemTemp.path}/denial-shell-$pid.sock';
}

/// Canonical drop-in command file path for shell scripts without `nc`/`socat`.
String? kitIpcFilePath({Map<String, String>? env}) {
  final environment = env ?? Platform.environment;
  final xdg = environment['XDG_CONFIG_HOME']?.trim();
  if (xdg != null && xdg.startsWith('/')) {
    return '$xdg/denial/plugins/denial_shell.ipc';
  }
  final home = environment['HOME']?.trim();
  if (home == null || home.isEmpty) return null;
  return '$home/.config/denial/plugins/denial_shell.ipc';
}

typedef KitIpcHandler = FutureOr<String> Function(KitIpcCommand command);

class _IpcSubscriber {
  _IpcSubscriber({
    required this.socket,
    required this.topics,
  });

  final Socket socket;
  final List<String> topics;
}

/// Standardized local IPC server for Denial shell plugins.
///
/// Exposes:
/// - A zero-polling Unix domain socket (`$XDG_RUNTIME_DIR/denial-shell.sock`)
///   returning synchronous line responses (`ok`, `err: ...`, or query output),
///   plus persistent JSON-line `subscribe [topics...]` event streaming.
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
  final Map<Socket, _IpcSubscriber> _subscribers = <Socket, _IpcSubscriber>{};
  final List<void Function(int count)> _subscriberListeners =
      <void Function(int count)>[];

  bool get isRunning => _running;
  int get subscriberCount => _subscribers.length;
  String get effectiveSocketPath => socketPath ?? kitIpcSocketPath();

  void addSubscriberListener(void Function(int count) listener) {
    if (!_subscriberListeners.contains(listener)) {
      _subscriberListeners.add(listener);
    }
  }

  void removeSubscriberListener(void Function(int count) listener) {
    _subscriberListeners.remove(listener);
  }

  void _notifySubscriberListeners() {
    final count = _subscribers.length;
    for (final fn in List<void Function(int count)>.of(_subscriberListeners)) {
      fn(count);
    }
  }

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

  static const int _maxLineBufferBytes = 1024 * 1024;
  static const int _maxPendingDispatchDepth = 64;
  static const int _maxCommandFileBytes = 256 * 1024;

  Future<void> _bindUnixSocket() async {
    final path = effectiveSocketPath;
    try {
      final entityType = FileSystemEntity.typeSync(path, followLinks: false);
      if (entityType == FileSystemEntityType.unixDomainSock) {
        try {
          File(path).deleteSync();
        } on FileSystemException {
          // ignore
        }
      } else if (entityType != FileSystemEntityType.notFound) {
        throw FileSystemException(
          'Refusing to remove non-socket path before IPC bind',
          path,
        );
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
      // Restrict socket permissions to the owning user.
      unawaited(
        runDetached(
          'chmod',
          <String>['0600', path],
          timeout: const Duration(seconds: 2),
        ),
      );
      _server = server;
      _boundSocketPath = path;
      _acceptSub = server.listen(
        _handleClient,
        onError: (Object _) {},
      );
    } on Object catch (err) {
      _running = false;
      stderr.writeln('denial_shell_kit: KitIpcServer bind($path) failed: $err');
    }
  }

  /// Broadcasts a JSON-line event (`{"event":"<topic>","ts":...,"data":...}\n`)
  /// to all connected `subscribe` Unix-socket clients whose topic filter matches.
  void publishEvent(String topic, Map<String, Object?> payload) {
    final cleanTopic = topic.trim();
    if (cleanTopic.isEmpty || _subscribers.isEmpty) return;
    final line =
        '${jsonEncode(<String, Object?>{
          'event': cleanTopic,
          'ts': DateTime.now().millisecondsSinceEpoch,
          'data': payload,
        })}\n';
    for (final sub in List<_IpcSubscriber>.of(_subscribers.values)) {
      if (!_matchesTopic(sub.topics, cleanTopic)) continue;
      try {
        sub.socket.write(line);
      } on Object {
        _removeSubscriber(sub.socket);
      }
    }
  }

  static List<String> _parseSubscribeTopics(List<String> args) {
    final out = <String>[];
    for (final raw in args) {
      for (final part in raw.split(',')) {
        final clean = part.trim();
        if (clean.isNotEmpty && !out.contains(clean)) {
          out.add(clean);
        }
      }
    }
    return out.isEmpty ? const <String>['*'] : List<String>.unmodifiable(out);
  }

  static bool _matchesTopic(List<String> filters, String topic) {
    if (filters.isEmpty) return true;
    for (final filter in filters) {
      if (filter == '*' || filter == 'all') return true;
      if (filter == topic) return true;
      if (filter.endsWith('.*')) {
        final prefix = filter.substring(0, filter.length - 1);
        if (topic.startsWith(prefix)) return true;
      } else if (topic.startsWith('$filter.')) {
        return true;
      }
    }
    return false;
  }

  void _registerSubscriber(Socket client, List<String> topics) {
    final firstRegister = !_subscribers.containsKey(client);
    _subscribers[client] = _IpcSubscriber(socket: client, topics: topics);
    if (firstRegister) {
      unawaited(
        client.done.then(
          (_) => _removeSubscriber(client),
          onError: (_) => _removeSubscriber(client),
        ),
      );
      _notifySubscriberListeners();
    }
  }

  void _removeSubscriber(Socket client) {
    if (_subscribers.remove(client) != null) {
      try {
        client.destroy();
      } on Object {
        // ignore
      }
      _notifySubscriberListeners();
    }
  }

  void _handleClient(Socket client) {
    final buffer = StringBuffer();
    var chain = Future<void>.value();
    var pendingDepth = 0;
    var closedByGuard = false;
    client.listen(
      (bytes) {
        if (closedByGuard) return;
        if (buffer.length + bytes.length > _maxLineBufferBytes) {
          closedByGuard = true;
          try {
            client.write('err: request exceeds maximum line size\n');
            client.destroy();
          } on Object {
            // ignore
          }
          _removeSubscriber(client);
          return;
        }
        buffer.write(utf8.decode(bytes, allowMalformed: true));
        final text = buffer.toString();
        if (!text.contains('\n')) return;
        final lines = text.split('\n');
        buffer
          ..clear()
          ..write(lines.removeLast());
        if (pendingDepth >= _maxPendingDispatchDepth) {
          closedByGuard = true;
          try {
            client.write('err: too many queued requests\n');
            client.destroy();
          } on Object {
            // ignore
          }
          _removeSubscriber(client);
          return;
        }
        pendingDepth++;
        chain = chain
            .then((_) => _dispatchLines(lines, client))
            .whenComplete(() {
              if (pendingDepth > 0) pendingDepth--;
            });
      },
      onDone: () {
        if (closedByGuard) return;
        final tail = buffer.toString().trim();
        chain
            .then((_) async {
              if (tail.isNotEmpty) {
                await _dispatchLines(<String>[tail], client);
              }
            })
            .whenComplete(() {
              if (!_subscribers.containsKey(client)) {
                try {
                  client.destroy();
                } on Object {
                  // ignore
                }
              }
            });
      },
      onError: (Object _) {
        _removeSubscriber(client);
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
      if (cmd.verb == 'subscribe') {
        if (replyTo == null) continue;
        final topics = _parseSubscribeTopics(cmd.args);
        final ack =
            '${jsonEncode(<String, Object?>{'event': 'subscribed', 'topics': topics})}\n';
        try {
          replyTo.write(ack);
        } on Object {
          _removeSubscriber(replyTo);
          return;
        }
        _registerSubscriber(replyTo, topics);
        continue;
      }
      String reply;
      try {
        reply = await handler(cmd);
      } on Object catch (e) {
        reply = 'err: $e';
      }
      if (replyTo != null) {
        try {
          replyTo.write('$reply\n');
          if (!_subscribers.containsKey(replyTo)) {
            await replyTo.flush();
          }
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
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      _fileWatchSub = dir
          .watch()
          .where((event) => event.path == file.path)
          .listen((_) {
            _fileSettle?.cancel();
            _fileSettle = Timer(const Duration(milliseconds: 40), () {
              try {
                // Reject symlinks, FIFOs, and oversized files before reading.
                if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
                    FileSystemEntityType.file) {
                  return;
                }
                final stat = file.statSync();
                if (stat.size <= 0 || stat.size > _maxCommandFileBytes) {
                  if (stat.size > _maxCommandFileBytes) {
                    file.writeAsStringSync('');
                  }
                  return;
                }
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
    for (final sub in List<_IpcSubscriber>.of(_subscribers.values)) {
      _removeSubscriber(sub.socket);
    }
    _subscribers.clear();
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
