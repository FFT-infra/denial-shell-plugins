/// Enum and capsule group specifications for per-`surfaceId` shell instances.
library;

import 'src/surface_instance_parse_helpers.dart';

/// Supported user-creatable and overridable shell chrome surface kinds.
enum ShellSurfaceInstanceKind {
  bar,
  dock,
  island;

  static ShellSurfaceInstanceKind parse(Object? raw) {
    if (raw is String) {
      for (final kind in values) {
        if (kind.name == raw) return kind;
      }
    }
    return ShellSurfaceInstanceKind.bar;
  }

  String label({required bool chinese}) => switch (this) {
    ShellSurfaceInstanceKind.bar => chinese ? '边栏' : 'Bar',
    ShellSurfaceInstanceKind.dock => chinese ? '程序坞' : 'Dock',
    ShellSurfaceInstanceKind.island => chinese ? '灵动岛' : 'Island',
  };
}

/// Grouped widget pill/accordion styling specification aligned with Noctalia
/// `BarCapsuleGroupStyle`.
class BarCapsuleGroupSpec {
  const BarCapsuleGroupSpec({
    required this.id,
    this.members = const <String>[],
    this.enabled = true,
    this.accordion = false,
    this.accordionDirection = 'end',
    this.accordionDelayMs = 180,
    this.accordionDurationMs = 220,
    this.radius,
    this.opacity,
    this.padding,
  });

  final String id;
  final List<String> members;
  final bool enabled;
  final bool accordion;
  final String accordionDirection;
  final int accordionDelayMs;
  final int accordionDurationMs;
  final double? radius;
  final double? opacity;
  final double? padding;

  static const Set<String> _validDirs = <String>{'start', 'end', 'center'};

  BarCapsuleGroupSpec normalized() {
    final dir = _validDirs.contains(accordionDirection.trim())
        ? accordionDirection.trim()
        : 'end';
    return BarCapsuleGroupSpec(
      id: id.trim(),
      members: cleanStrList(members),
      enabled: enabled,
      accordion: accordion,
      accordionDirection: dir,
      accordionDelayMs: clampOptInt(accordionDelayMs, 0, 5000) ?? 180,
      accordionDurationMs: clampOptInt(accordionDurationMs, 0, 5000) ?? 220,
      radius: clampOptDouble(radius, 0.0, 80.0),
      opacity: clampOptDouble(opacity, 0.0, 1.0),
      padding: clampOptDouble(padding, 0.0, 48.0),
    );
  }

  BarCapsuleGroupSpec copyWith({
    String? id,
    List<String>? members,
    bool? enabled,
    bool? accordion,
    String? accordionDirection,
    int? accordionDelayMs,
    int? accordionDurationMs,
    double? Function()? radius,
    double? Function()? opacity,
    double? Function()? padding,
  }) => BarCapsuleGroupSpec(
    id: id ?? this.id,
    members: members ?? this.members,
    enabled: enabled ?? this.enabled,
    accordion: accordion ?? this.accordion,
    accordionDirection: accordionDirection ?? this.accordionDirection,
    accordionDelayMs: accordionDelayMs ?? this.accordionDelayMs,
    accordionDurationMs: accordionDurationMs ?? this.accordionDurationMs,
    radius: radius != null ? radius() : this.radius,
    opacity: opacity != null ? opacity() : this.opacity,
    padding: padding != null ? padding() : this.padding,
  ).normalized();

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'members': List<String>.of(members),
    'enabled': enabled,
    'accordion': accordion,
    'accordionDirection': accordionDirection,
    'accordionDelayMs': accordionDelayMs,
    'accordionDurationMs': accordionDurationMs,
    if (radius != null) 'radius': radius,
    if (opacity != null) 'opacity': opacity,
    if (padding != null) 'padding': padding,
  };

  static BarCapsuleGroupSpec? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    if (id.isEmpty) return null;
    return BarCapsuleGroupSpec(
      id: id,
      members: readOptStrList(raw['members']) ?? const <String>[],
      enabled: raw['enabled'] != false,
      accordion: raw['accordion'] == true,
      accordionDirection: raw['accordionDirection']?.toString() ?? 'end',
      accordionDelayMs: (raw['accordionDelayMs'] as num?)?.round() ?? 180,
      accordionDurationMs: (raw['accordionDurationMs'] as num?)?.round() ?? 220,
      radius: readOptDouble(raw['radius']),
      opacity: readOptDouble(raw['opacity']),
      padding: readOptDouble(raw['padding']),
    ).normalized();
  }

  @override
  bool operator ==(Object other) =>
      other is BarCapsuleGroupSpec &&
      other.id == id &&
      eqOptList(other.members, members) &&
      other.enabled == enabled &&
      other.accordion == accordion &&
      other.accordionDirection == accordionDirection &&
      other.accordionDelayMs == accordionDelayMs &&
      other.accordionDurationMs == accordionDurationMs &&
      nearOptDouble(other.radius, radius) &&
      nearOptDouble(other.opacity, opacity) &&
      nearOptDouble(other.padding, padding);

  @override
  int get hashCode => Object.hash(
    id,
    hashOptList(members),
    enabled,
    accordion,
    accordionDirection,
    accordionDelayMs,
    accordionDurationMs,
    quantizeOpt(radius),
    quantizeOpt(opacity),
    quantizeOpt(padding),
  );
}
