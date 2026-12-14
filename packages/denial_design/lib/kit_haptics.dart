import 'package:denial_flutter_sdk/system_services.dart' show HapticKind;

/// Lightweight, layer-safe haptic dispatch bridge wired once by the shell host
/// to Denial 0.7.1's [hapticsServiceProvider].
abstract final class KitHaptics {
  static void Function(HapticKind kind)? _dispatcher;

  /// Registers the active shell haptic callback (pass null on teardown).
  static void register(void Function(HapticKind kind)? dispatcher) {
    _dispatcher = dispatcher;
  }

  static void play(HapticKind kind) {
    try {
      _dispatcher?.call(kind);
    } on Object {
      // Never let a missing actuator interrupt UI interaction.
    }
  }

  /// Light tick: detents, boundary crossing, key taps.
  static void tick() => play(HapticKind.tick);

  /// Crisp click: switch toggle, confirm, slot settle.
  static void click() => play(HapticKind.click);

  /// Firm feedback: touch long-press lift taking hold.
  static void heavyClick() => play(HapticKind.heavyClick);

  /// Faint feedback: scrubbing across items or sliders.
  static void textureTick() => play(HapticKind.textureTick);
}
