/// Headless color grading, LUT, and gamma tuning service wrapping Denial's
/// compositor color pipeline with an explicit `NightLight` / `denialctl`
/// fallback when the unix control socket is unavailable.
library;

import 'detached_run.dart';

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
