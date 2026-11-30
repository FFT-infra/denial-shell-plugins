import 'dart:math' as math;

/// Proportional Dock geometry scaled cleanly from a single [iconSize] knob,
/// keeping icon gaps, end padding, indicator spacing, and bounce clearance in
/// harmony without requiring manual pixel tuning.
class KitDockMetrics {
  const KitDockMetrics({
    this.iconSize = baseIconSize,
    this.iconGap = 16,
    this.lengthPadding = 16,
    this.outerPadding = 16,
    this.dotGap = 8,
    this.dotSize = 4,
    this.edgePadding = 4,
  });

  static const int baseIconSize = 54;
  static const int maxMagnifiedIconSize = 128;
  static const double endRoomSlots = 0.8;

  final int iconSize;
  final int iconGap;
  final int lengthPadding;
  final int outerPadding;
  final int dotGap;
  final int dotSize;
  final int edgePadding;

  factory KitDockMetrics.forIconSize(int iconSize) {
    final clamped = math.max(1, iconSize);
    final scale = clamped / baseIconSize;
    int scaled(int value) => math.max(1, (value * scale + 0.5).floor());
    return KitDockMetrics(
      iconSize: clamped,
      iconGap: scaled(16),
      lengthPadding: scaled(16),
      outerPadding: scaled(16),
      dotGap: scaled(8),
      dotSize: scaled(4),
      edgePadding: scaled(4),
    );
  }

  int get thickness =>
      edgePadding + dotSize + dotGap + iconSize + outerPadding;
  int get sectionExtent => (iconGap * 1.5 + 0.5).floor();
  int get pitch => iconSize + iconGap;
  int get dotAreaSize => edgePadding + dotSize + dotGap;
  int get bounceHeight => (iconSize * 0.35 + 0.5).floor();
  int get bounceRoom => math.max(0, bounceHeight - outerPadding);
  int get endRoom => (pitch * endRoomSlots).ceil();

  int lengthForCount(int itemCount) =>
      lengthPadding * 2 +
      itemCount * iconSize +
      math.max(0, itemCount - 1) * iconGap;

  @override
  bool operator ==(Object other) =>
      other is KitDockMetrics &&
      other.iconSize == iconSize &&
      other.iconGap == iconGap &&
      other.lengthPadding == lengthPadding &&
      other.outerPadding == outerPadding &&
      other.dotGap == dotGap &&
      other.dotSize == dotSize &&
      other.edgePadding == edgePadding;

  @override
  int get hashCode => Object.hash(
    iconSize,
    iconGap,
    lengthPadding,
    outerPadding,
    dotGap,
    dotSize,
    edgePadding,
  );
}

/// Smoothly interpolable floating-point Dock metrics for animated size changes.
class KitDrawnDockMetrics {
  const KitDrawnDockMetrics({
    required this.iconSize,
    required this.iconGap,
    required this.lengthPadding,
    required this.outerPadding,
    required this.dotGap,
    required this.dotSize,
    required this.edgePadding,
    required this.separatorExtent,
    required this.thickness,
  });

  factory KitDrawnDockMetrics.of(KitDockMetrics m) => KitDrawnDockMetrics(
    iconSize: m.iconSize.toDouble(),
    iconGap: m.iconGap.toDouble(),
    lengthPadding: m.lengthPadding.toDouble(),
    outerPadding: m.outerPadding.toDouble(),
    dotGap: m.dotGap.toDouble(),
    dotSize: m.dotSize.toDouble(),
    edgePadding: m.edgePadding.toDouble(),
    separatorExtent: m.sectionExtent.toDouble(),
    thickness: m.thickness.toDouble(),
  );

  final double iconSize;
  final double iconGap;
  final double lengthPadding;
  final double outerPadding;
  final double dotGap;
  final double dotSize;
  final double edgePadding;
  final double separatorExtent;
  final double thickness;

  static KitDrawnDockMetrics blend(
    KitDrawnDockMetrics from,
    KitDrawnDockMetrics to,
    double progress,
  ) {
    double mix(double a, double b) => a + (b - a) * progress;
    return KitDrawnDockMetrics(
      iconSize: mix(from.iconSize, to.iconSize),
      iconGap: mix(from.iconGap, to.iconGap),
      lengthPadding: mix(from.lengthPadding, to.lengthPadding),
      outerPadding: mix(from.outerPadding, to.outerPadding),
      dotGap: mix(from.dotGap, to.dotGap),
      dotSize: mix(from.dotSize, to.dotSize),
      edgePadding: mix(from.edgePadding, to.edgePadding),
      separatorExtent: mix(from.separatorExtent, to.separatorExtent),
      thickness: mix(from.thickness, to.thickness),
    );
  }
}

/// Integrated sinusoidal Dock magnification warp.
///
/// Mapping every slot edge `[left, right]` through [map] guarantees that
/// neighbouring icons expand smoothly without overlapping or jittering, and
/// that the centre slot hits the exact [peak] magnification factor.
class KitDockMagnification {
  KitDockMagnification({
    this.focus = 0,
    double amount = 0,
    double peak = 1,
    double slot = 0,
  }) : _radius = radiusSlots * slot,
       _height = _computeHeight(
         amount: amount,
         peak: peak,
         slot: slot,
         radius: radiusSlots * slot,
       );

  static const double radiusSlots = 3.5;

  final double focus;
  final double _radius;
  final double _height;

  static double _computeHeight({
    required double amount,
    required double peak,
    required double slot,
    required double radius,
  }) {
    if (amount <= 0 || peak <= 1 || slot <= 0 || radius <= 0) return 0;
    final half = math.pi * slot / (2 * radius);
    final average = (1 + math.sin(half) / half) / 2;
    return math.min(amount, 1.0) * (peak - 1) / average;
  }

  bool get isIdentity => _height == 0;

  /// Total extra length added across the magnified wave.
  double get expansion => _height * _radius;

  /// Maps a rest-state coordinate [position] along the Dock axis to its
  /// magnified coordinate.
  double map(double position) {
    if (isIdentity) return position;
    return position + _displacement(position - focus);
  }

  double _displacement(double offset) {
    if (offset >= _radius) return _height * _radius / 2;
    if (offset <= -_radius) return -_height * _radius / 2;
    return _height *
        (offset / 2 +
            _radius / (2 * math.pi) * math.sin(math.pi * offset / _radius));
  }
}

/// Frame-paced controller for Dock hover magnification with smooth ramp-in/out
/// (`140ms`), critically-damped focus tracking (`120ms`), menu-hold freezing,
/// and drag suppression.
class KitDockMagnifier {
  static const double amountRampMs = 140;
  static const double focusSettleMs = 120;
  static const double maxFrameIntervalMs = 1000.0 / 60.0;
  static const double _settledTimeConstants = 6.64;
  static const double _offsetSnap = 1e-2;

  bool _enabled = false;
  bool _tracking = false;
  bool _held = false;
  bool _suppressed = false;
  double _pointer = 0;
  double _offset = 0;
  double _offsetVelocity = 0;
  double _heldFocus = 0;
  double _progress = 0;
  double _target = 0;
  double _lastMs = -1;

  bool get isEnabled => _enabled;
  bool get isTracking => _tracking;
  bool get isHeld => _held;
  bool get isSuppressed => _suppressed;

  /// Smoothstepped magnification strength in `[0, 1]`.
  double get amount => _progress * _progress * (3 - 2 * _progress);

  /// Current wave focus position along the Dock axis.
  double get focus => _held ? _heldFocus : _pointer + _offset;

  bool get isMoving =>
      _progress != _target ||
      (!_held && (_offset != 0 || _offsetVelocity != 0));

  void setEnabled(bool enabled) {
    if (enabled == _enabled) return;
    _enabled = enabled;
    if (enabled) return;
    _tracking = false;
    _held = false;
    _suppressed = false;
    _offset = 0;
    _offsetVelocity = 0;
    _progress = 0;
    _target = 0;
    _lastMs = -1;
  }

  bool track(double along) {
    if (!_enabled || _held || _suppressed) return false;
    if (_tracking && along == _pointer) return false;
    if (!_tracking) {
      _offset = amount > 0 ? focus - along : 0;
      _offsetVelocity = 0;
      _tracking = true;
    }
    _pointer = along;
    _updateTarget();
    return true;
  }

  bool leave() {
    if (!_tracking || _held || _suppressed) return false;
    _tracking = false;
    _freezeFocus();
    _updateTarget();
    return true;
  }

  void setHeld(bool held) {
    if (held == _held || !_enabled) return;
    if (held) {
      _heldFocus = focus;
      _held = true;
      return;
    }
    _held = false;
    _tracking = false;
    _pointer = _heldFocus;
    _offset = 0;
    _offsetVelocity = 0;
    _updateTarget();
  }

  void setSuppressed(bool suppressed) {
    if (suppressed == _suppressed || !_enabled) return;
    _suppressed = suppressed;
    if (suppressed) {
      _tracking = false;
      _freezeFocus();
    }
    _updateTarget();
  }

  void stop() {
    _lastMs = -1;
  }

  void advance(double nowMs) {
    final elapsedMs = _lastMs < 0
        ? maxFrameIntervalMs
        : (nowMs - _lastMs).clamp(0.0, maxFrameIntervalMs);
    _lastMs = nowMs;
    final step = elapsedMs / amountRampMs;
    _progress = _target > _progress
        ? math.min(_target, _progress + step)
        : math.max(_target, _progress - step);
    if (!_held) {
      _stepCriticallyDampedSpring(elapsedMs / 1000.0);
    }
  }

  void _stepCriticallyDampedSpring(double seconds) {
    final rate = _settledTimeConstants / (focusSettleMs / 1000.0);
    final error = _offset;
    final drive = _offsetVelocity + rate * error;
    final decay = math.exp(-rate * seconds);
    _offset = (error + drive * seconds) * decay;
    _offsetVelocity = (_offsetVelocity - rate * drive * seconds) * decay;
    if (_offset.abs() < _offsetSnap &&
        _offsetVelocity.abs() < _offsetSnap * rate) {
      _offset = 0;
      _offsetVelocity = 0;
    }
  }

  void _freezeFocus() {
    _pointer = focus;
    _offset = 0;
    _offsetVelocity = 0;
  }

  void _updateTarget() {
    if (!_held) {
      _target = _enabled && _tracking && !_suppressed ? 1 : 0;
    }
  }
}
