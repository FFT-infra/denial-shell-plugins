import 'dart:io';

import 'package:denial_services/detached_run.dart';

void expect(Object? actual, Object? matcher, String what) {
  if (actual != matcher) throw StateError('$what: $actual is not $matcher');
}

Future<void> main() async {
  final plain = await runDetached('sh', <String>['-c', 'printf hi; exit 3']);
  expect(plain.exitCode, 3, 'exit code');
  expect(plain.stdout, 'hi', 'stdout');

  final lines = await runDetached('printf', <String>[r'a\nb\n']);
  expect(lines.exitCode, 0, 'exit code of printf');
  expect(lines.stdout, 'a\nb\n', 'stdout keeps its own newlines');

  final echoed = await runDetached('cat', const <String>[], input: 'in');
  expect(echoed.stdout, 'in', 'stdin reaches the program');

  final envRes = await runDetached(
    'sh',
    <String>['-c', r'printf "%s" "$DENIAL_TEST_VAR"'],
    environment: const <String, String>{'DENIAL_TEST_VAR': 'hello_env'},
  );
  expect(envRes.exitCode, 0, 'env exit code');
  expect(envRes.stdout, 'hello_env', 'environment variable propagates');

  final missing = await runDetached('no-such-program-here', const <String>[]);
  expect(missing.exitCode, 127, 'a missing program');

  // Timeout returns 124 and its async kill must not stall concurrent commands.
  final timedOut = await runDetached(
    'sleep',
    const <String>['5'],
    timeout: const Duration(milliseconds: 120),
  );
  expect(timedOut.exitCode, 124, 'timeout exit code');

  final sw = Stopwatch()..start();
  final quick = await runDetached('printf', const <String>['fast']);
  sw.stop();
  expect(quick.exitCode, 0, 'fast command after timeout succeeds');
  expect(quick.stdout, 'fast', 'fast command stdout');
  if (sw.elapsedMilliseconds >= 350) {
    throw StateError(
      'async kill blocked subsequent command for ${sw.elapsedMilliseconds}ms',
    );
  }

  // Output cap truncates cleanly with exitCode 0.
  final capped = await runDetached(
    'sh',
    <String>['-c', 'yes 0123456789 | head -c 200000'],
    maxOutputBytes: 64,
    timeout: const Duration(seconds: 3),
  );
  expect(capped.exitCode, 0, 'capped exit code');
  if (capped.stdout.length > 64 || capped.stdout.isEmpty) {
    throw StateError('capped stdout length out of bounds: ${capped.stdout.length}');
  }

  // Concurrent fan-out delivers every result without dropping commands.
  final batch = await Future.wait<DetachedResult>(<Future<DetachedResult>>[
    for (var i = 0; i < 20; i++) runDetached('printf', <String>['item_$i']),
  ]);
  for (var i = 0; i < batch.length; i++) {
    expect(batch[i].exitCode, 0, 'batch[$i] exit');
    expect(batch[i].stdout, 'item_$i', 'batch[$i] stdout');
  }

  // Fire-and-forget returns false for missing binaries and true for real ones.
  final missingSpawn = await spawnDetachedFireAndForget(
    'no-such-program-here',
    const <String>[],
  );
  expect(missingSpawn, false, 'missing binary fire-and-forget');

  final markerDir = await Directory.systemTemp.createTemp('denial-spawn-test-');
  try {
    final marker = File('${markerDir.path}/ok');
    final okSpawn = await spawnDetachedFireAndForget(
      'sh',
      <String>['-c', 'printf spawned > "${marker.path}"'],
    );
    expect(okSpawn, true, 'real binary fire-and-forget');
    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (!await marker.exists() && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(await marker.exists(), true, 'fire-and-forget side effect ran');
  } finally {
    await markerDir.delete(recursive: true);
  }

  // startTethered fails fast with ProcessException when the binary is missing,
  // allowing callers (e.g. pw-cat -> parec fallback) to catch and fall back.
  var missingTetheredCaught = false;
  try {
    await startTethered(const <String>['no-such-program-here']);
  } on ProcessException {
    missingTetheredCaught = true;
  }
  expect(missingTetheredCaught, true, 'missing binary startTethered throws');
}
