import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'detached_run.dart';

/// Privacy-sensitive hardware device categories monitored by the top bar and
/// Control Centre.
enum KitDeviceUseKind { camera, microphone, systemAudio }

/// One active consumer of a camera, microphone, or desktop-audio capture stream.
class KitDeviceUse {
  const KitDeviceUse({
    required this.kind,
    required this.pid,
    required this.appId,
    required this.name,
  });

  final KitDeviceUseKind kind;
  final int pid;
  final String appId;
  final String name;

  @override
  bool operator ==(Object other) =>
      other is KitDeviceUse &&
      other.kind == kind &&
      other.pid == pid &&
      other.appId == appId &&
      other.name == name;

  @override
  int get hashCode => Object.hash(kind, pid, appId, name);
}

/// Detects which applications are currently capturing from a camera (`/dev/video*`)
/// or microphone / desktop audio (PipeWire / PulseAudio), mirroring Cutefish's
/// `DeviceUsage` model so the top bar and Control Centre can display live
/// privacy indicators.
abstract final class KitDeviceUsage {
  static List<KitDeviceUse> _lastKnown = const <KitDeviceUse>[];
  static DateTime? _lastProbedAt;

  /// Latest probed active device users so panels can initialize without a
  /// delayed layout jump on frame 1.
  static List<KitDeviceUse> get lastKnown => _lastKnown;

  /// Clears the short probe throttle window so the next [probe] reflects an
  /// event-driven change (such as a `pactl subscribe` `source-output` event)
  /// immediately.
  static void invalidateCache() => _lastProbedAt = null;

  /// Names of applications actively recording from a microphone, parsed from
  /// `pactl -f json list source-outputs`. Level meters, monitor loops, and
  /// audio plumbing daemons are filtered out.
  static List<String> parsePactlSourceOutputsJson(String rawJson) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      return const <String>[];
    }
    if (decoded is! List) return const <String>[];
    final names = <String>{};
    for (final entry in decoded) {
      if (entry is! Map) continue;
      final properties = entry['properties'];
      if (properties is! Map) continue;
      String text(String key) {
        final value = properties[key];
        return value is String ? value : '';
      }

      if (text('application.id') == 'org.PulseAudio.pavucontrol') continue;
      if (text('media.name').toLowerCase().contains('peak detect')) continue;
      if (text('stream.monitor') == 'true') continue;
      final appName = text('application.name').trim();
      final binary = text('application.process.binary').trim();
      final resolved = appName.isEmpty ? binary : appName;
      if (resolved.isEmpty ||
          isPlumbingDaemon(resolved) ||
          isPlumbingDaemon(binary)) {
        continue;
      }
      names.add(resolved);
    }
    return names.toList();
  }

  /// Returns true for system audio/video routing daemons (PipeWire,
  /// WirePlumber, portals) that hold `/dev/video*` continuously rather than
  /// representing user camera/mic capture.
  static bool isPlumbingDaemon(String value) {
    final trimmed = value.trim().toLowerCase();
    if (trimmed.isEmpty) return false;
    final slash = trimmed.lastIndexOf('/');
    final base = slash >= 0 ? trimmed.substring(slash + 1) : trimmed;
    return base == 'wireplumber' ||
        base == 'pipewire' ||
        base == 'pipewire-pulse' ||
        base == 'pipewire-media-session' ||
        base == 'v4l2-relayd' ||
        base == 'ccdec' ||
        base == 'cameraserver' ||
        base.contains('venus') ||
        base.startsWith('xdg-desktop-portal');
  }

  static bool _isHardwareCodecVideoNode(String devPath) {
    final name = devPath.split('/').last;
    if (!name.startsWith('video')) return false;
    try {
      final sysName = File('/sys/class/video4linux/$name/name')
          .readAsStringSync()
          .trim()
          .toLowerCase();
      return sysName.contains('decoder') ||
          sysName.contains('encoder') ||
          sysName.contains('codec') ||
          sysName.contains('venus');
    } on FileSystemException {
      return false;
    }
  }

  /// Scans active V4L2 camera holders and PipeWire/PulseAudio capture streams.
  static Future<List<KitDeviceUse>> probe({bool force = false}) async {
    final now = DateTime.now();
    if (!force &&
        _lastProbedAt != null &&
        now.difference(_lastProbedAt!) < const Duration(milliseconds: 2500)) {
      return _lastKnown;
    }
    final uses = <KitDeviceUse>[];
    final seen = <String>{};

    void addUnique(KitDeviceUse use) {
      final key = '${use.kind.name}:${use.pid}:${use.name.toLowerCase()}';
      if (seen.add(key)) uses.add(use);
    }

    final cams = await Isolate.run(scanVideoDevices);
    for (final cam in cams) {
      addUnique(cam);
    }

    final pw = await runDetached(
      'pw-dump',
      const <String>[],
      timeout: const Duration(seconds: 2),
      maxOutputBytes: 2 * 1024 * 1024,
    );
    if (pw.exitCode == 0 && pw.stdout.trim().isNotEmpty) {
      final raw = pw.stdout;
      final parsed = await Isolate.run(() => parsePipeWireDump(raw));
      for (final use in parsed) {
        addUnique(use);
      }
    } else {
      final pa = await runDetached(
        'pactl',
        const <String>['list', 'source-outputs'],
        timeout: const Duration(seconds: 2),
        maxOutputBytes: 512 * 1024,
      );
      if (pa.exitCode == 0 && pa.stdout.trim().isNotEmpty) {
        final raw = pa.stdout;
        final parsed = await Isolate.run(() => parsePactlSourceOutputs(raw));
        for (final use in parsed) {
          addUnique(use);
        }
      }
    }

    uses.sort((a, b) {
      final byKind = a.kind.index.compareTo(b.kind.index);
      if (byKind != 0) return byKind;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    _lastKnown = List<KitDeviceUse>.unmodifiable(uses);
    _lastProbedAt = DateTime.now();
    return uses;
  }

  /// Scans `/proc/<pid>/fd` for processes holding an open `/dev/video*` handle.
  static List<KitDeviceUse> scanVideoDevices({
    String procRoot = '/proc',
  }) {
    final procDir = Directory(procRoot);
    if (!procDir.existsSync()) return const <KitDeviceUse>[];
    final results = <KitDeviceUse>[];
    final selfPid = pid;
    try {
      for (final entity in procDir.listSync(followLinks: false)) {
        final base = entity.path.split('/').last;
        final procPid = int.tryParse(base);
        if (procPid == null || procPid == selfPid) continue;
        final fdDir = Directory('${entity.path}/fd');
        if (!fdDir.existsSync()) continue;
        var holdsVideo = false;
        try {
          for (final fd in fdDir.listSync(followLinks: false)) {
            if (fd is! Link) continue;
            try {
              final target = fd.targetSync();
              if (target.startsWith('/dev/video') &&
                  !_isHardwareCodecVideoNode(target)) {
                holdsVideo = true;
                break;
              }
            } on FileSystemException {
              continue;
            }
          }
        } on FileSystemException {
          continue;
        }
        if (!holdsVideo) continue;
        final comm = _readComm('${entity.path}/comm') ?? 'Camera App';
        if (isPlumbingDaemon(comm)) continue;
        results.add(
          KitDeviceUse(
            kind: KitDeviceUseKind.camera,
            pid: procPid,
            appId: comm,
            name: comm,
          ),
        );
      }
    } on FileSystemException {
      return results;
    }
    return results;
  }

  static String? _readComm(String path) {
    try {
      final text = File(path).readAsStringSync().trim();
      return text.isEmpty ? null : text;
    } on FileSystemException {
      return null;
    }
  }

  /// Parses `pw-dump` JSON output for active capture streams (`Stream/Input/Audio`
  /// and `Stream/Input/Video`).
  static List<KitDeviceUse> parsePipeWireDump(String rawJson) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      return const <KitDeviceUse>[];
    }
    if (decoded is! List) return const <KitDeviceUse>[];
    final out = <KitDeviceUse>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      if (item['type'] != 'PipeWire:Interface:Node') continue;
      final info = item['info'];
      if (info is! Map) continue;
      final state = (info['state'] ?? '').toString().toLowerCase();
      if (state != 'running') continue;
      final props = info['props'];
      if (props is! Map) continue;
      final mediaClass = (props['media.class'] ?? '').toString();
      final KitDeviceUseKind? kind;
      if (mediaClass == 'Stream/Input/Video') {
        kind = KitDeviceUseKind.camera;
      } else if (mediaClass == 'Stream/Input/Audio') {
        final monitor = props['stream.capture.sink'] == true ||
            props['stream.capture.sink']?.toString() == 'true';
        kind = monitor
            ? KitDeviceUseKind.systemAudio
            : KitDeviceUseKind.microphone;
      } else {
        continue;
      }
      final appName =
          (props['application.name'] ??
                  props['node.description'] ??
                  props['node.name'] ??
                  '')
              .toString()
              .trim();
      if (appName.isEmpty) continue;
      final appId =
          (props['application.process.binary'] ??
                  props['application.id'] ??
                  appName)
              .toString()
              .trim();
      if (isPlumbingDaemon(appName) || isPlumbingDaemon(appId)) continue;
      final procPid =
          int.tryParse('${props['application.process.id'] ?? 0}') ?? 0;
      out.add(
        KitDeviceUse(kind: kind, pid: procPid, appId: appId, name: appName),
      );
    }
    return out;
  }

  /// Parses `pactl list source-outputs` text output as a fallback when
  /// `pw-dump` is unavailable.
  static List<KitDeviceUse> parsePactlSourceOutputs(String text) {
    final out = <KitDeviceUse>[];
    final blocks = text.split(RegExp(r'(?=^Source Output #\d+)', multiLine: true));
    for (final block in blocks) {
      if (!block.trimLeft().startsWith('Source Output #')) continue;
      final corked = RegExp(r'Corked:\s*yes', caseSensitive: false)
          .hasMatch(block);
      if (corked) continue;
      final nameMatch = RegExp(r'application\.name\s*=\s*"([^"]+)"')
          .firstMatch(block);
      final binMatch = RegExp(r'application\.process\.binary\s*=\s*"([^"]+)"')
          .firstMatch(block);
      final pidMatch = RegExp(r'application\.process\.id\s*=\s*"(\d+)"')
          .firstMatch(block);
      final name = (nameMatch?.group(1) ?? binMatch?.group(1) ?? '').trim();
      if (name.isEmpty) continue;
      final appId = (binMatch?.group(1) ?? name).trim();
      if (isPlumbingDaemon(name) || isPlumbingDaemon(appId)) continue;
      final procPid = int.tryParse(pidMatch?.group(1) ?? '') ?? 0;
      out.add(
        KitDeviceUse(
          kind: KitDeviceUseKind.microphone,
          pid: procPid,
          appId: appId,
          name: name,
        ),
      );
    }
    return out;
  }
}
