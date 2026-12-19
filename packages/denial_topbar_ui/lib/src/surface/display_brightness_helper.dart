import 'package:denial_flutter_sdk/models.dart' show DisplayOutput;
import 'package:denial_flutter_sdk/state.dart'
    show displayBrightnessProvider, displaySoftwareDimmingProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Unified display brightness handle backed by hardware backlight when
/// available, seamlessly falling back to Denial 0.7.5 compositor scanout
/// gamma software dimming (`displaySoftwareDimmingProvider`) for external
/// monitors without backlight or DDC/CI control.
typedef EffectiveDisplayBrightness = ({
  double? level,
  bool isSoftwareDimming,
  void Function(double value) setLevel,
  void Function(double value) commitLevel,
});

/// Watches effective brightness for [output], preferring hardware backlight
/// over compositor software dimming.
EffectiveDisplayBrightness watchEffectiveDisplayBrightness(
  WidgetRef ref,
  DisplayOutput? output,
) {
  if (output == null) {
    return (
      level: null,
      isSoftwareDimming: false,
      setLevel: _noopLevel,
      commitLevel: _noopLevel,
    );
  }
  final hwLevel = ref.watch(
    displayBrightnessProvider.select((s) => s.levels[output.monitorId]),
  );
  if (hwLevel != null) {
    final ctrl = ref.read(displayBrightnessProvider.notifier);
    return (
      level: hwLevel,
      isSoftwareDimming: false,
      setLevel: (v) => ctrl.setLevel(output, v),
      commitLevel: (v) => ctrl.commitLevel(output, v),
    );
  }
  final swLevel = ref.watch(
    displaySoftwareDimmingProvider.select((s) => s.levels[output.monitorId]),
  );
  if (swLevel != null) {
    final ctrl = ref.read(displaySoftwareDimmingProvider.notifier);
    return (
      level: swLevel,
      isSoftwareDimming: true,
      setLevel: (v) => ctrl.setLevel(output, v),
      commitLevel: (v) => ctrl.commitLevel(output, v),
    );
  }
  return (
    level: null,
    isSoftwareDimming: false,
    setLevel: _noopLevel,
    commitLevel: _noopLevel,
  );
}

/// Reads effective brightness synchronously for pointer-wheel / key step
/// handlers without subscribing.
EffectiveDisplayBrightness readEffectiveDisplayBrightness(
  WidgetRef ref,
  DisplayOutput? output,
) {
  if (output == null) {
    return (
      level: null,
      isSoftwareDimming: false,
      setLevel: _noopLevel,
      commitLevel: _noopLevel,
    );
  }
  final hwLevel = ref.read(displayBrightnessProvider).levels[output.monitorId];
  if (hwLevel != null) {
    final ctrl = ref.read(displayBrightnessProvider.notifier);
    return (
      level: hwLevel,
      isSoftwareDimming: false,
      setLevel: (v) => ctrl.setLevel(output, v),
      commitLevel: (v) => ctrl.commitLevel(output, v),
    );
  }
  final swLevel =
      ref.read(displaySoftwareDimmingProvider).levels[output.monitorId];
  if (swLevel != null) {
    final ctrl = ref.read(displaySoftwareDimmingProvider.notifier);
    return (
      level: swLevel,
      isSoftwareDimming: true,
      setLevel: (v) => ctrl.setLevel(output, v),
      commitLevel: (v) => ctrl.commitLevel(output, v),
    );
  }
  return (
    level: null,
    isSoftwareDimming: false,
    setLevel: _noopLevel,
    commitLevel: _noopLevel,
  );
}

void _noopLevel(double _) {}
