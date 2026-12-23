import 'package:denial_services/evdev_modifier_probe.dart';

void _expect(bool ok, String msg) {
  if (!ok) throw StateError('evdev_modifier_probe_test FAIL: $msg');
}

void main() {
  final empty = List<int>.filled(kEvdevKeyBitsLength, 0);
  _expect(!evdevHasAltOrSuperBit(empty), 'empty bitmask has no modifiers');

  for (final code in const <int>[
    kEvdevKeyLeftAlt,
    kEvdevKeyRightAlt,
    kEvdevKeyLeftMeta,
    kEvdevKeyRightMeta,
  ]) {
    final bits = List<int>.filled(kEvdevKeyBitsLength, 0);
    bits[code >> 3] |= 1 << (code & 7);
    _expect(evdevKeyBitIsSet(bits, code), 'bit $code is detected');
    _expect(evdevHasAltOrSuperBit(bits), 'modifier $code triggers Alt/Super');
  }

  // Non-modifier keys (e.g. Tab = 15, Q = 16) do not trigger Alt/Super.
  final tabBits = List<int>.filled(kEvdevKeyBitsLength, 0);
  tabBits[15 >> 3] |= 1 << (15 & 7);
  tabBits[16 >> 3] |= 1 << (16 & 7);
  _expect(
    evdevKeyBitIsSet(tabBits, 15) && !evdevHasAltOrSuperBit(tabBits),
    'Tab and Q do not trigger Alt/Super',
  );

  // Out-of-bounds indices return false cleanly without throwing.
  _expect(!evdevKeyBitIsSet(empty, -1), 'negative keycode returns false');
  _expect(!evdevKeyBitIsSet(empty, 9999), 'out-of-range keycode returns false');

  // Probe open/query/close lifecycle never throws even on non-Linux or
  // restricted environments.
  final probe = EvdevModifierProbe();
  probe.open();
  final held = probe.isAltOrSuperHeld();
  _expect(held == null || held == true || held == false, 'probe query safe');
  probe.close();
  probe.close(); // idempotent

  print('evdev_modifier_probe_test: PASS');
}
