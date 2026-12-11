import 'dart:io';

import 'package:denial_topbar_ui/src/surface/window_switcher_hover_gate.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('window_switcher_hover_gate_test: $message');
  }
}

void main() {
  final gate = SwitcherHoverGate();
  _expect(!gate.isArmed, 'starts disarmed');
  _expect(!gate.allowSelect(100, 200), 'first resting observation is ignored');
  _expect(!gate.allowSelect(102, 201), 'sub-threshold jitter stays ignored');
  _expect(!gate.isArmed, 'still disarmed under 3px threshold');
  _expect(gate.allowSelect(104, 201), 'travel past 3px arms hover selection');
  _expect(gate.isArmed, 'armed after crossing threshold');
  _expect(gate.allowSelect(104, 201), 'stays armed once unlocked');

  gate.reset();
  _expect(!gate.isArmed, 'keyboard step or reopen resets hover gate');
  _expect(!gate.allowSelect(300, 400), 'resting cursor ignored after reset');
  _expect(gate.allowSelect(300, 404), 'vertical travel also arms selection');

  stdout.writeln('All window_switcher_hover_gate_test cases passed.');
}
