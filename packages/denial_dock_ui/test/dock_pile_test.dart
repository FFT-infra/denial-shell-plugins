import 'package:denial_dock_ui/src/dock_pile.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('FAIL: $message');
  }
}

void main() {
  _expect(DockPile.count == 3, 'three cards');
  for (var i = 1; i < DockPile.count; i++) {
    final offset = DockPile.offset(i);
    _expect(
      offset.dx == 0,
      'macOS upright stack stays horizontally centred ($i)',
    );
    _expect(
      offset.dy < DockPile.offset(i - 1).dy,
      'deeper cards step upward ($i)',
    );
  }
  _expect(
    DockPile.offset(0).dx == 0 && DockPile.offset(0).dy == 0,
    'the front card sits at the origin',
  );
  _expect(
    DockPile.angle(0) == 0 && DockPile.angle(2) == 0,
    'cards stay upright',
  );
  _expect(DockPile.scale(0) == 1, 'the front card is full size');
  _expect(DockPile.scale(2) < DockPile.scale(1), 'cards shrink with depth');
  for (var i = 0; i < DockPile.count; i++) {
    _expect(
      DockPile.edge(i) > 0.75 && DockPile.edge(i) <= 1.08,
      'card $i fits macOS presence bounds (${DockPile.edge(i)})',
    );
  }
  _expect(DockPile.edge(2) < DockPile.edge(0), 'deeper cards sit smaller');
}
