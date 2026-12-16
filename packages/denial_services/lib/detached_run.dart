import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// How a command run by [runDetached] ended. A program that is missing ends
/// with the shell's 127.
typedef DetachedResult = ({int exitCode, String stdout});

/// Resolves [program] to an existing executable path in `PATH` without spawning
/// a subprocess, or returns `null` when unavailable.
String? resolveCommandPath(String program) => _resolveExecutable(program);

/// Checks whether [program] resolves to an existing executable path without
/// spawning a subprocess.
String? _resolveExecutable(String program) {
  final trimmed = program.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.contains('/')) {
    try {
      final stat = FileStat.statSync(trimmed);
      if (stat.type == FileSystemEntityType.file &&
          (stat.mode & 0x49) != 0) {
        return trimmed;
      }
    } on FileSystemException {
      // Fall through.
    }
    return null;
  }
  final rawPath = Platform.environment['PATH'] ?? '';
  final dirs = <String>[
    for (final entry in rawPath.split(':'))
      if (entry.trim().isNotEmpty) entry.trim(),
    '/usr/bin',
    '/bin',
    '/usr/sbin',
    '/sbin',
  ];
  final seen = <String>{};
  for (final dir in dirs) {
    if (!seen.add(dir)) continue;
    final candidate = '$dir/$trimmed';
    try {
      final stat = FileStat.statSync(candidate);
      if (stat.type == FileSystemEntityType.file &&
          (stat.mode & 0x49) != 0) {
        return candidate;
      }
    } on FileSystemException {
      // Ignore unreadable PATH directory.
    }
  }
  return null;
}

/// The single long-lived `sh` helper that runs [runDetached] and
/// [spawnDetachedFireAndForget] commands and reaps its own children.
///
/// dart:io's detached modes double-fork: the intermediate child stays behind as
/// a zombie of `deniald` whose pid Dart never sees, while attached mode spawns
/// a global `wait(-1)` reaper thread that steals exit statuses from the host's
/// lock-screen helper.
///
/// Keeping one persistent runner holds `deniald`'s zombie count flat at O(1)
/// across multi-day desktop sessions. Commands go over a named pipe opened as a
/// plain write stream (no child stdio pipes, so short-lived test isolates exit
/// cleanly), completions wake immediately via an on-demand `Directory.watch`
/// (`inotify` on Linux) opened only while requests are in flight, output is read
/// asynchronously off the UI thread, and timeout/overflow kills run in a
/// background subshell so one stuck command never stalls the queue.
class _CommandRunner {
  _CommandRunner._(this._dir, this._sink, this._runnerPid);

  static _CommandRunner? _instance;
  static Future<_CommandRunner?>? _starting;
  static bool _sweptStaleDirs = false;

  final Directory _dir;
  final IOSink _sink;
  final int _runnerPid;
  final Map<String, _Request> _pending = <String, _Request>{};
  int _sequence = 0;
  bool _closed = false;

  StreamSubscription<FileSystemEvent>? _dirWatch;
  Timer? _watchdog;
  Timer? _limitTimer;
  bool _watchdogBusy = false;
  bool _limitBusy = false;

  static const String _script = r'''
exec >/dev/null 2>&1
dir=$1
printf '%s' "$$" > "$dir/pid"
mkfifo "$dir/in" || exit 1
exec 3<"$dir/in"
while IFS=' ' read -r op id <&3; do
  case "$op" in
    run)
      (
        sh "$dir/$id.cmd" < "$dir/$id.in" > "$dir/$id.out" 2>/dev/null &
        child=$!
        printf '%s' "$child" > "$dir/$id.pid"
        wait "$child"
        printf '%s' "$?" > "$dir/$id.rc"
        : > "$dir/$id.done"
        rm -f "$dir/$id.pid"
      ) &
      ;;
    spawn)
      (
        sh "$dir/$id.cmd" </dev/null >/dev/null 2>&1 &
      ) &
      ;;
    kill)
      (
        child=
        if [ -f "$dir/$id.pid" ]; then
          child=$(cat "$dir/$id.pid" 2>/dev/null)
        fi
        if [ -n "$child" ]; then
          kill -TERM "$child" 2>/dev/null
          sleep 0.4
          kill -KILL "$child" 2>/dev/null
        fi
      ) &
      ;;
  esac
done
rm -rf "$dir"
''';

  static Future<_CommandRunner?> acquire() async {
    final running = _instance;
    if (running != null) {
      if (!running._closed && await running._isAliveAsync()) return running;
      running._shutDown();
    }
    final starting = _starting;
    if (starting != null) return starting;
    final future = _start();
    _starting = future;
    try {
      return await future;
    } finally {
      if (identical(_starting, future)) _starting = null;
    }
  }

  static Future<void> _sweepStaleDirsOnce(String currentPath) async {
    if (_sweptStaleDirs) return;
    _sweptStaleDirs = true;
    final cutoff = DateTime.now().subtract(const Duration(seconds: 30));
    try {
      await for (final entity in Directory.systemTemp.list(
        followLinks: false,
      )) {
        if (entity is! Directory || entity.path == currentPath) continue;
        final name = entity.uri.pathSegments
            .where((s) => s.isNotEmpty)
            .lastOrNull;
        if (name == null || !name.startsWith('denial-commands-')) continue;
        try {
          final pidFile = File('${entity.path}/pid');
          if (await pidFile.exists()) {
            final raw = (await pidFile.readAsString()).trim();
            final pid = int.tryParse(raw);
            if (pid != null && await _pidAliveAsync(pid)) continue;
          } else {
            final stat = await entity.stat();
            if (stat.modified.isAfter(cutoff)) continue;
          }
          await entity.delete(recursive: true);
        } on FileSystemException {
          // Owned by another user or already removed.
        }
      }
    } on FileSystemException {
      // Ignore temp directory scan errors.
    }
  }

  static Future<bool> _pidAliveAsync(int pid) async {
    if (pid <= 0) return false;
    if (Platform.isLinux) {
      return Directory('/proc/$pid').exists();
    }
    try {
      return Process.killPid(pid, ProcessSignal.sigwinch);
    } on Object {
      return false;
    }
  }

  static Future<_CommandRunner?> _start() async {
    Directory dir;
    try {
      dir = await Directory.systemTemp.createTemp('denial-commands-');
    } on FileSystemException {
      return null;
    }
    unawaited(_sweepStaleDirsOnce(dir.path));

    Process process;
    try {
      process = await Process.start(
        'sh',
        <String>['-c', _script, 'sh', dir.path],
        mode: ProcessStartMode.detached,
      );
    } on ProcessException {
      await _deleteTree(dir);
      return null;
    }

    final pipe = File('${dir.path}/in');
    final pidFile = File('${dir.path}/pid');
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!await pipe.exists() || !await pidFile.exists()) {
      if (DateTime.now().isAfter(deadline)) {
        Process.killPid(process.pid, ProcessSignal.sigkill);
        await _deleteTree(dir);
        return null;
      }
      await Future<void>.delayed(const Duration(milliseconds: 4));
    }

    var runnerPid = process.pid;
    try {
      final raw = (await pidFile.readAsString()).trim();
      runnerPid = int.tryParse(raw) ?? process.pid;
    } on FileSystemException {
      // Fall back to reported pid.
    }

    final sink = pipe.openWrite();
    unawaited(sink.done.catchError((Object _) {}));
    final runner = _CommandRunner._(dir, sink, runnerPid);

    final warmUp = await runner.execute(
      script: 'printf ok\n',
      timeout: const Duration(seconds: 5),
    );
    if (warmUp.exitCode != 0 || warmUp.stdout != 'ok') {
      runner._shutDown();
      return null;
    }
    _instance = runner;
    return runner;
  }

  static Future<void> _deleteTree(Directory dir) async {
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      // Already gone.
    }
  }

  /// Launches a fire-and-forget command inside the runner without tracking
  /// stdout or leaving a zombie behind in `deniald`.
  Future<bool> spawn({required String script}) async {
    if (_closed) return false;
    final id = 's${++_sequence}';
    final commandFile = File('${_dir.path}/$id.cmd');
    try {
      await commandFile.writeAsString(
        'rm -f ${_quote(commandFile.path)}\n$script',
        flush: true,
      );
    } on FileSystemException {
      return false;
    }
    if (_closed) {
      unawaited(_deleteFile(commandFile));
      return false;
    }
    _send('spawn $id');
    return true;
  }

  /// Runs [script] and returns what the command wrote and how it ended.
  Future<DetachedResult> execute({
    required String script,
    String? input,
    Duration? timeout,
    int? maxOutputBytes,
  }) async {
    if (_closed) return (exitCode: 127, stdout: '');
    final id = 'r${++_sequence}';
    final path = _dir.path;
    final commandFile = File('$path/$id.cmd');
    final inputFile = File('$path/$id.in');
    try {
      await commandFile.writeAsString(script, flush: true);
      await inputFile.writeAsBytes(
        input == null ? const <int>[] : utf8.encode(input),
        flush: true,
      );
    } on FileSystemException {
      await _remove(id);
      return (exitCode: 127, stdout: '');
    }
    if (_closed) {
      await _remove(id);
      return (exitCode: 127, stdout: '');
    }

    final request = _Request(
      id: id,
      outputFile: File('$path/$id.out'),
      maxOutputBytes: maxOutputBytes,
    );
    if (timeout != null) {
      request.timeoutTimer = Timer(timeout, () {
        if (_pending.containsKey(id)) {
          _interrupt(request, exitCode: 124);
        }
      });
    }
    _pending[id] = request;
    _ensureWatchers();
    _send('run $id');
    return request.completer.future;
  }

  void _ensureWatchers() {
    if (_closed || _pending.isEmpty) return;
    if (_dirWatch == null) {
      try {
        _dirWatch = _dir
            .watch(events: FileSystemEvent.create | FileSystemEvent.move)
            .listen(
              _onFsEvent,
              onError: (_) {
                // Watchdog covers completion if inotify watch fails.
              },
            );
      } on FileSystemException {
        _dirWatch = null;
      }
    }
    _watchdog ??= Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => unawaited(_watchdogTick()),
    );
    final needsLimitCheck = _pending.values.any(
      (r) => r.maxOutputBytes != null,
    );
    if (needsLimitCheck) {
      _limitTimer ??= Timer.periodic(
        const Duration(milliseconds: 25),
        (_) => unawaited(_checkOutputLimits()),
      );
    }
  }

  void _releaseWatchersIfIdle() {
    if (_pending.isNotEmpty) {
      final needsLimitCheck = _pending.values.any(
        (r) => r.maxOutputBytes != null,
      );
      if (!needsLimitCheck) {
        _limitTimer?.cancel();
        _limitTimer = null;
      }
      return;
    }
    unawaited(_dirWatch?.cancel());
    _dirWatch = null;
    _watchdog?.cancel();
    _watchdog = null;
    _limitTimer?.cancel();
    _limitTimer = null;
  }

  void _onFsEvent(FileSystemEvent event) {
    if (_closed || _pending.isEmpty) return;
    final p = event.path;
    if (!p.endsWith('.done')) return;
    final slash = p.lastIndexOf('/');
    final fileName = slash >= 0 ? p.substring(slash + 1) : p;
    final id = fileName.substring(0, fileName.length - 5);
    final request = _pending.remove(id);
    if (request == null) return;
    request.timeoutTimer?.cancel();
    _releaseWatchersIfIdle();
    unawaited(_finishAsync(request));
  }

  Future<void> _watchdogTick() async {
    if (_closed || _pending.isEmpty || _watchdogBusy) return;
    _watchdogBusy = true;
    try {
      if (!await _isAliveAsync()) {
        _shutDown();
        return;
      }
      for (final request in _pending.values.toList()) {
        if (!_pending.containsKey(request.id)) continue;
        final done = File('${_dir.path}/${request.id}.done');
        if (await done.exists()) {
          final removed = _pending.remove(request.id);
          if (removed != null) {
            removed.timeoutTimer?.cancel();
            _releaseWatchersIfIdle();
            unawaited(_finishAsync(removed));
          }
        }
      }
    } finally {
      _watchdogBusy = false;
    }
  }

  Future<void> _checkOutputLimits() async {
    if (_closed || _pending.isEmpty || _limitBusy) return;
    _limitBusy = true;
    try {
      for (final request in _pending.values.toList()) {
        final limit = request.maxOutputBytes;
        if (limit == null || !_pending.containsKey(request.id)) continue;
        try {
          if (await request.outputFile.exists() &&
              await request.outputFile.length() > limit) {
            if (_pending.containsKey(request.id)) {
              _interrupt(request, exitCode: 0);
            }
          }
        } on FileSystemException {
          // File may already be cleaned up.
        }
      }
    } finally {
      _limitBusy = false;
    }
  }

  void _send(String line) {
    try {
      // No flush: dart:io marks the sink as bound while a flush is pending and
      // throws `StreamSink is bound to a stream` for concurrent writes.
      _sink.writeln(line);
    } catch (_) {
      // Runner is gone; watchdog notices and cleans up.
    }
  }

  void _interrupt(_Request request, {required int exitCode}) {
    _pending.remove(request.id);
    request.timeoutTimer?.cancel();
    _releaseWatchersIfIdle();
    _send('kill ${request.id}');
    unawaited(_finishAsync(request, forcedExitCode: exitCode, keepFiles: true));
  }

  Future<void> _finishAsync(
    _Request request, {
    int? forcedExitCode,
    bool keepFiles = false,
  }) async {
    final result = await _readResultAsync(
      request,
      forcedExitCode: forcedExitCode,
    );
    if (!request.completer.isCompleted) {
      request.completer.complete(result);
    }
    if (keepFiles) {
      unawaited(
        Future<void>.delayed(
          const Duration(seconds: 2),
          () => _remove(request.id),
        ),
      );
    } else {
      unawaited(_remove(request.id));
    }
  }

  Future<DetachedResult> _readResultAsync(
    _Request request, {
    int? forcedExitCode,
  }) async {
    final path = _dir.path;
    var exitCode = forcedExitCode ?? 1;
    if (forcedExitCode == null) {
      try {
        final raw = (await File('$path/${request.id}.rc').readAsString())
            .trim();
        exitCode = int.tryParse(raw) ?? 1;
      } on FileSystemException {
        exitCode = 127;
      }
    }
    var stdout = '';
    try {
      final bytes = await request.outputFile.readAsBytes();
      final limit = request.maxOutputBytes;
      stdout = utf8.decode(
        limit != null && bytes.length > limit ? bytes.sublist(0, limit) : bytes,
        allowMalformed: true,
      );
    } on FileSystemException {
      // No output.
    }
    return (exitCode: exitCode, stdout: stdout);
  }

  Future<void> _remove(String id) async {
    final path = _dir.path;
    for (final suffix in const <String>[
      'cmd',
      'in',
      'out',
      'rc',
      'pid',
      'done',
    ]) {
      await _deleteFile(File('$path/$id.$suffix'));
    }
  }

  static Future<void> _deleteFile(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // Already gone.
    }
  }

  Future<bool> _isAliveAsync() =>
      _closed ? Future<bool>.value(false) : _pidAliveAsync(_runnerPid);

  void _shutDown() {
    if (_closed) return;
    _closed = true;
    if (identical(_instance, this)) _instance = null;
    unawaited(_dirWatch?.cancel());
    _dirWatch = null;
    _watchdog?.cancel();
    _watchdog = null;
    _limitTimer?.cancel();
    _limitTimer = null;
    final pending = _pending.values.toList();
    _pending.clear();
    for (final request in pending) {
      request.timeoutTimer?.cancel();
      if (!request.completer.isCompleted) {
        request.completer.complete((exitCode: 127, stdout: ''));
      }
    }
    try {
      _sink.close().ignore();
    } catch (_) {
      // Already closed.
    }
    unawaited(_deleteTree(_dir));
  }
}

class _Request {
  _Request({
    required this.id,
    required this.outputFile,
    required this.maxOutputBytes,
  });

  final String id;
  final File outputFile;
  final int? maxOutputBytes;
  final Completer<DetachedResult> completer = Completer<DetachedResult>();
  Timer? timeoutTimer;
}

bool? _envDefaultSignalSupported;

/// Quotes [value] as a single POSIX shell word.
String _quote(String value) => "'${value.replaceAll("'", r"'\''")}'";

String _commandScript(
  String program,
  List<String> arguments, {
  Map<String, String>? environment,
  required bool useEnv,
}) {
  final envArguments = <String>[
    if (useEnv) '--default-signal=TERM',
    if (environment != null)
      for (final entry in environment.entries) '${entry.key}=${entry.value}',
  ];
  final buffer = StringBuffer('exec ');
  if (envArguments.isNotEmpty) {
    buffer.write('env');
    for (final argument in envArguments) {
      buffer
        ..write(' ')
        ..write(_quote(argument));
    }
    buffer.write(' ');
  }
  buffer.write(_quote(program));
  for (final argument in arguments) {
    buffer
      ..write(' ')
      ..write(_quote(argument));
  }
  buffer.write('\n');
  return buffer.toString();
}

Future<bool> _probeEnvDefaultSignal(_CommandRunner runner) async {
  final cached = _envDefaultSignalSupported;
  if (cached != null) return cached;
  final probe = await runner.execute(
    script: 'exec env --default-signal=TERM true\n',
    timeout: const Duration(seconds: 5),
  );
  final supported = probe.exitCode == 0;
  _envDefaultSignalSupported = supported;
  return supported;
}

/// Runs [program] to completion without an attached child and without leaking
/// zombies in the compositor process.
///
/// When [timeout] or [maxOutputBytes] is provided, the child is terminated if
/// it exceeds either bound, preventing runaway commands from stalling or
/// exhausting compositor memory.
Future<DetachedResult> runDetached(
  String program,
  List<String> arguments, {
  String? input,
  Map<String, String>? environment,
  Duration? timeout,
  int? maxOutputBytes,
}) async {
  final runner = await _CommandRunner.acquire();
  if (runner == null) return (exitCode: 127, stdout: '');
  final useEnv = await _probeEnvDefaultSignal(runner);
  return runner.execute(
    script: _commandScript(
      program,
      arguments,
      environment: environment,
      useEnv: useEnv,
    ),
    input: input,
    timeout: timeout,
    maxOutputBytes: maxOutputBytes,
  );
}

/// Launches [program] fire-and-forget with no stdio pipes attached, suitable
/// for GUI shortcuts so the compositor never waits on long-lived child apps
/// and never leaks a zombie per launch.
///
/// Unmasks `SIGTERM` via `env --default-signal=TERM` when supported so launched
/// applications do not inherit the compositor's blocked signal mask.
Future<bool> spawnDetachedFireAndForget(
  String program,
  List<String> arguments, {
  Map<String, String>? environment,
}) async {
  if (_resolveExecutable(program) == null) return false;
  final runner = await _CommandRunner.acquire();
  if (runner != null) {
    final useEnv = await _probeEnvDefaultSignal(runner);
    return runner.spawn(
      script: _commandScript(
        program,
        arguments,
        environment: environment,
        useEnv: useEnv,
      ),
    );
  }
  if (_envDefaultSignalSupported != false) {
    try {
      await Process.start(
        'env',
        <String>['--default-signal=TERM', program, ...arguments],
        environment: environment,
        mode: ProcessStartMode.detached,
      );
      return true;
    } on ProcessException {
      // Fall through to direct launch.
    }
  }
  try {
    await Process.start(
      program,
      arguments,
      environment: environment,
      mode: ProcessStartMode.detached,
    );
    return true;
  } on ProcessException {
    return false;
  }
}

/// Starts a long-running [command] that ends when this process does. A child
/// started directly outlives a shell restart; here a small `sh` wrapper holds
/// our end of a pipe and stops the command when the pipe closes.
///
/// The compositor starts its children with SIGTERM blocked, so the wrapper
/// uses SIGKILL. Started detached so dart:io never spawns a `wait()` reaper
/// thread that could steal exit statuses from the host's lock-screen helper.
Future<Process> startTethered(
  List<String> command, {
  String? exitCodePath,
}) {
  if (command.isEmpty) {
    return Future<Process>.error(
      const ProcessException('', <String>[], 'Empty command', 2),
    );
  }
  if (_resolveExecutable(command.first) == null) {
    return Future<Process>.error(
      ProcessException(
        command.first,
        command.sublist(1),
        'No such file or directory',
        2,
      ),
    );
  }
  return Process.start('sh', <String>[
    '-c',
    exitCodePath != null
        ? r'exec 3<&0; exit_file="$1"; shift; "$@" & pid=$!; '
              r'{ cat <&3 >/dev/null 2>&1; kill -KILL $pid 2>/dev/null; } >/dev/null 2>&1 & '
              r'wait $pid; rc=$?; printf "%s" "$rc" > "$exit_file" 2>/dev/null; exit "$rc"'
        : r'exec 3<&0; "$@" & pid=$!; '
              r'{ cat <&3 >/dev/null 2>&1; kill -KILL $pid 2>/dev/null; } >/dev/null 2>&1 & '
              r'wait $pid',
    'sh',
    if (exitCodePath != null) exitCodePath,
    ...command,
  ], mode: ProcessStartMode.detachedWithStdio);
}

/// Stops a process started by [startTethered].
void stopTethered(Process process) {
  process.stdin.close().ignore();
}
