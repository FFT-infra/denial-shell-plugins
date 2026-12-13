/// Headless color grading, LUT, and gamma tuning service wrapping Denial's
/// compositor color pipeline with an explicit `NightLight` / `denialctl`
/// fallback when the unix control socket is unavailable.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'detached_run.dart';

/// Per-output color-grading execution path reported by Denial 0.7.1+
/// `color.outputs.get` over the compositor control socket.
class ColorOutputPipelineStatus {
  const ColorOutputPipelineStatus({
    required this.output,
    this.display = '',
    this.matrix = 'unavailable',
    this.curves = 'unavailable',
    this.table = 'unavailable',
    this.now = 'none',
    this.reason = '',
  });

  final String output;
  final String display;

  /// Where white balance, exposure, and saturation run: `display`, `gpu`, or `unavailable`.
  final String matrix;

  /// Where contrast, lift, gamma, and gain run: `display`, `gpu`, or `unavailable`.
  final String curves;

  /// Where a 3D base LUT and vibrance run: `display`, `gpu`, or `unavailable`.
  final String table;

  /// Active path for the current desktop look: `display`, `gpu`, or `none`.
  final String now;

  /// Why `table` is not `display` (e.g. `no_color_pipeline`, `hdr`, `gpu_transfer`).
  final String reason;

  bool get isHardwareCrtc => now == 'display';
  bool get usesGpuCopy => now == 'gpu';
  bool get supportsCrtcMatrix => matrix == 'display';
  bool get supportsCrtcCurves => curves == 'display';

  static ColorOutputPipelineStatus? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final output = raw['output']?.toString().trim() ?? '';
    if (output.isEmpty) return null;
    String str(String k, String fallback) {
      final v = raw[k]?.toString().trim() ?? '';
      return v.isEmpty ? fallback : v;
    }

    return ColorOutputPipelineStatus(
      output: output,
      display: raw['display']?.toString().trim() ?? '',
      matrix: str('matrix', 'unavailable'),
      curves: str('curves', 'unavailable'),
      table: str('table', 'unavailable'),
      now: str('now', 'none'),
      reason: raw['reason']?.toString().trim() ?? '',
    );
  }

  static List<ColorOutputPipelineStatus> parseOutputsResponse(Object? raw) {
    final list = raw is Map ? raw['outputs'] : raw;
    if (list is! List) return const <ColorOutputPipelineStatus>[];
    return <ColorOutputPipelineStatus>[
      for (final item in list)
        if (fromJson(item) case final parsed?) parsed,
    ];
  }
}

/// Direct UNIX-socket query client for Denial 0.7.1+ control-v1 methods not yet
/// wrapped on `DenialBridge` (such as `color.outputs.get`).
abstract final class ColorControlSocketClient {
  static const int _maxBytes = 128 * 1024;
  static const Duration _timeout = Duration(seconds: 2);
  static int _seq = 9000;

  static String? defaultSocketPath([Map<String, String>? env]) {
    final runtime = (env ?? Platform.environment)['XDG_RUNTIME_DIR']?.trim();
    if (runtime == null || runtime.isEmpty) return null;
    final clean = runtime.replaceFirst(RegExp(r'/+$'), '');
    return '$clean/denial/control.sock';
  }

  /// Queries `color.outputs.get` on Denial's control socket. Returns an empty
  /// list cleanly if the socket or method is unavailable (e.g. Denial < 0.7.1).
  static Future<List<ColorOutputPipelineStatus>> readColorOutputs({
    String? socketPath,
  }) async {
    final path = socketPath ?? defaultSocketPath();
    if (path == null || path.isEmpty) {
      return const <ColorOutputPipelineStatus>[];
    }
    try {
      final type = await FileSystemEntity.type(path, followLinks: false);
      if (type != FileSystemEntityType.unixDomainSock) {
        return const <ColorOutputPipelineStatus>[];
      }
    } on FileSystemException {
      return const <ColorOutputPipelineStatus>[];
    }
    Socket? socket;
    try {
      final id = ++_seq;
      socket = await Socket.connect(
        InternetAddress(path, type: InternetAddressType.unix),
        0,
        timeout: _timeout,
      );
      final req = jsonEncode(<String, Object>{
        'version': 1,
        'id': id,
        'method': 'color.outputs.get',
      });
      socket.add(utf8.encode('$req\n'));
      await socket.flush();
      final chunks = <int>[];
      await for (final data in socket.timeout(_timeout)) {
        if (chunks.length + data.length > _maxBytes) break;
        chunks.addAll(data);
      }
      final rawText = utf8.decode(chunks, allowMalformed: true).trim();
      if (rawText.isEmpty) return const <ColorOutputPipelineStatus>[];
      final decoded = jsonDecode(rawText);
      if (decoded is! Map || decoded['ok'] != true) {
        return const <ColorOutputPipelineStatus>[];
      }
      return ColorOutputPipelineStatus.parseOutputsResponse(decoded['result']);
    } on Object {
      return const <ColorOutputPipelineStatus>[];
    } finally {
      try {
        socket?.destroy();
      } on Object {
        // Ignore close errors.
      }
    }
  }
}

/// Normalized color-grade snapshot persisted or sent to the compositor.
class ColorGradeSnapshot {
  const ColorGradeSnapshot({
    this.temperature = 0.0,
    this.tint = 0.0,
    this.gamma = 1.0,
    this.saturation = 1.0,
    this.contrast = 1.0,
    this.lutPath = '',
    this.usingFallback = false,
    this.statusNote = '',
  });

  /// -1.0 (cool) .. 1.0 (warm)
  final double temperature;

  /// -1.0 (green) .. 1.0 (magenta)
  final double tint;

  /// 0.5 .. 1.8 (1.0 neutral)
  final double gamma;

  /// 0.0 .. 1.8 (1.0 neutral)
  final double saturation;

  /// 0.5 .. 1.5 (1.0 neutral)
  final double contrast;

  /// Optional `.cube` LUT file path.
  final String lutPath;

  /// True when the compositor control socket was unavailable and commands fall
  /// back to `denialctl color`.
  final bool usingFallback;
  final String statusNote;

  bool get isNeutral =>
      temperature.abs() < 0.01 &&
      tint.abs() < 0.01 &&
      (gamma - 1.0).abs() < 0.01 &&
      (saturation - 1.0).abs() < 0.01 &&
      (contrast - 1.0).abs() < 0.01 &&
      lutPath.trim().isEmpty;

  ColorGradeSnapshot copyWith({
    double? temperature,
    double? tint,
    double? gamma,
    double? saturation,
    double? contrast,
    String? lutPath,
    bool? usingFallback,
    String? statusNote,
  }) => ColorGradeSnapshot(
    temperature: (temperature ?? this.temperature).clamp(-1.0, 1.0),
    tint: (tint ?? this.tint).clamp(-1.0, 1.0),
    gamma: (gamma ?? this.gamma).clamp(0.5, 1.8),
    saturation: (saturation ?? this.saturation).clamp(0.0, 1.8),
    contrast: (contrast ?? this.contrast).clamp(0.5, 1.5),
    lutPath: lutPath ?? this.lutPath,
    usingFallback: usingFallback ?? this.usingFallback,
    statusNote: statusNote ?? this.statusNote,
  );

  Map<String, Object> toGradeMap() => <String, Object>{
    'temperature': temperature,
    'tint': tint,
    'gamma': gamma,
    'saturation': saturation,
    'contrast': contrast,
  };

  static ColorGradeSnapshot fromGradeMap(
    Map<String, Object?> raw, {
    String lutPath = '',
    bool usingFallback = false,
    String statusNote = '',
  }) {
    double readNum(String k, double def) {
      final v = raw[k];
      return v is num && v.isFinite ? v.toDouble() : def;
    }

    return ColorGradeSnapshot(
      temperature: readNum('temperature', 0.0).clamp(-1.0, 1.0),
      tint: readNum('tint', 0.0).clamp(-1.0, 1.0),
      gamma: readNum('gamma', 1.0).clamp(0.5, 1.8),
      saturation: readNum('saturation', 1.0).clamp(0.0, 1.8),
      contrast: readNum('contrast', 1.0).clamp(0.5, 1.5),
      lutPath: lutPath,
      usingFallback: usingFallback,
      statusNote: statusNote,
    );
  }
}

/// CLI fallback helper used when `DenialBridge` color calls throw
/// `DenialOutputControlException('unavailable')`.
abstract final class ColorGradeCliFallback {
  static Future<bool> applyLut(String? path) async {
    final clean = path?.trim() ?? '';
    final args = clean.isEmpty
        ? const <String>['color', 'lut', 'clear']
        : <String>['color', 'lut', 'load', clean];
    final res = await runDetached('denialctl', args);
    return res.exitCode == 0;
  }

  static Future<bool> resetGrade() async {
    final res = await runDetached(
      'denialctl',
      const <String>['color', 'grade', 'reset'],
    );
    return res.exitCode == 0;
  }
}
