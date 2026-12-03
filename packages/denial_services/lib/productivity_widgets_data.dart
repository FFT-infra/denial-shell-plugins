/// Pure-Dart models and parsers for productivity & power widgets (`todo`,
/// `countdown`, `tally`, `vpn`). Kept Flutter-free so unit tests run directly
/// under `dart`.
library;

import 'dart:convert';

class TodoItem {
  const TodoItem({
    required this.id,
    required this.text,
    this.done = false,
    this.priority = 0,
  });

  final String id;
  final String text;
  final bool done;
  final int priority;

  TodoItem copyWith({String? text, bool? done, int? priority}) => TodoItem(
    id: id,
    text: text ?? this.text,
    done: done ?? this.done,
    priority: priority ?? this.priority,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'text': text,
    'done': done,
    'priority': priority,
  };

  static TodoItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final text = raw['text'] is String ? (raw['text'] as String).trim() : '';
    if (text.isEmpty) return null;
    final id = raw['id'] is String && (raw['id'] as String).trim().isNotEmpty
        ? (raw['id'] as String).trim()
        : text.hashCode.toRadixString(16);
    final prio = raw['priority'] is int ? raw['priority'] as int : 0;
    return TodoItem(
      id: id,
      text: text,
      done: raw['done'] == true,
      priority: prio.clamp(0, 2),
    );
  }

  static List<TodoItem> listFromJson(Object? raw) {
    if (raw is! List) return const <TodoItem>[];
    final out = <TodoItem>[];
    for (final entry in raw) {
      final item = fromJson(entry);
      if (item != null) out.add(item);
    }
    return List<TodoItem>.unmodifiable(out);
  }

  static List<Map<String, Object?>> listToJson(Iterable<TodoItem> items) =>
      <Map<String, Object?>>[for (final item in items) item.toJson()];
}

class CountdownItem {
  const CountdownItem({
    required this.id,
    required this.title,
    required this.targetEpochMs,
  });

  final String id;
  final String title;
  final int targetEpochMs;

  DateTime get target => DateTime.fromMillisecondsSinceEpoch(targetEpochMs);

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'targetEpochMs': targetEpochMs,
  };

  static CountdownItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final title = raw['title'] is String ? (raw['title'] as String).trim() : '';
    final epoch = raw['targetEpochMs'];
    if (title.isEmpty || epoch is! int) return null;
    final id = raw['id'] is String && (raw['id'] as String).trim().isNotEmpty
        ? (raw['id'] as String).trim()
        : '$epoch';
    return CountdownItem(id: id, title: title, targetEpochMs: epoch);
  }

  static List<CountdownItem> listFromJson(Object? raw) {
    if (raw is! List) return const <CountdownItem>[];
    final out = <CountdownItem>[];
    for (final entry in raw) {
      final item = fromJson(entry);
      if (item != null) out.add(item);
    }
    return List<CountdownItem>.unmodifiable(out);
  }

  static List<Map<String, Object?>> listToJson(Iterable<CountdownItem> items) =>
      <Map<String, Object?>>[for (final item in items) item.toJson()];
}

/// Formats remaining time between [now] and [target] cleanly (e.g. `3d 4h`,
/// `45m`, or `Today` / `Passed`).
String formatCountdownRemaining(
  DateTime now,
  DateTime target, {
  bool showHours = true,
}) {
  final diff = target.difference(now);
  if (diff.inMinutes <= 0) return 'Done';
  final days = diff.inDays;
  final hours = diff.inHours % 24;
  final mins = diff.inMinutes % 60;
  if (days > 0) {
    return showHours && hours > 0 ? '${days}d ${hours}h' : '${days}d';
  }
  if (diff.inHours > 0) {
    return '${diff.inHours}h ${mins}m';
  }
  return '${diff.inMinutes}m';
}

class TallyCounter {
  const TallyCounter({
    required this.id,
    required this.label,
    this.count = 0,
    this.goal = 8,
  });

  final String id;
  final String label;
  final int count;
  final int goal;

  TallyCounter copyWith({String? label, int? count, int? goal}) => TallyCounter(
    id: id,
    label: label ?? this.label,
    count: (count ?? this.count).clamp(0, 999999),
    goal: (goal ?? this.goal).clamp(1, 9999),
  );

  double get progress => (count / goal).clamp(0.0, 1.0);

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'label': label,
    'count': count,
    'goal': goal,
  };

  static TallyCounter? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final label = raw['label'] is String ? (raw['label'] as String).trim() : '';
    if (label.isEmpty) return null;
    final id = raw['id'] is String && (raw['id'] as String).trim().isNotEmpty
        ? (raw['id'] as String).trim()
        : label.hashCode.toRadixString(16);
    final count = raw['count'] is int ? raw['count'] as int : 0;
    final goal = raw['goal'] is int ? raw['goal'] as int : 8;
    return TallyCounter(
      id: id,
      label: label,
      count: count.clamp(0, 999999),
      goal: goal.clamp(1, 9999),
    );
  }

  static List<TallyCounter> listFromJson(Object? raw) {
    if (raw is! List) return const <TallyCounter>[];
    final out = <TallyCounter>[];
    for (final entry in raw) {
      final item = fromJson(entry);
      if (item != null) out.add(item);
    }
    return List<TallyCounter>.unmodifiable(out);
  }

  static List<Map<String, Object?>> listToJson(Iterable<TallyCounter> items) =>
      <Map<String, Object?>>[for (final item in items) item.toJson()];
}

enum VpnKind { tailscale, wireguard, openvpn, proxy, other }

class VpnTunnelInfo {
  const VpnTunnelInfo({
    required this.name,
    required this.kind,
    required this.active,
    this.ip,
    this.exitNode,
  });

  final String name;
  final VpnKind kind;
  final bool active;
  final String? ip;
  final String? exitNode;
}

/// Classifies VPN / tunnel interfaces discovered in `/proc/net/dev`.
List<VpnTunnelInfo> classifyVpnInterfaces(Iterable<String> ifaces) {
  final out = <VpnTunnelInfo>[];
  for (final raw in ifaces) {
    final name = raw.trim();
    if (name.isEmpty) continue;
    final lower = name.toLowerCase();
    final VpnKind? kind;
    if (lower.startsWith('tailscale')) {
      kind = VpnKind.tailscale;
    } else if (lower.startsWith('wg') || lower.contains('wireguard')) {
      kind = VpnKind.wireguard;
    } else if (lower.startsWith('tun') || lower.startsWith('tap')) {
      kind = VpnKind.openvpn;
    } else if (lower.contains('mihomo') ||
        lower.contains('clash') ||
        lower.contains('singbox')) {
      kind = VpnKind.proxy;
    } else if (lower.startsWith('ppp') || lower.startsWith('vpn')) {
      kind = VpnKind.other;
    } else {
      kind = null;
    }
    if (kind != null) {
      out.add(VpnTunnelInfo(name: name, kind: kind, active: true));
    }
  }
  return List<VpnTunnelInfo>.unmodifiable(out);
}

/// Parses `tailscale status --json` output into a [VpnTunnelInfo], or `null`
/// if malformed or not running.
VpnTunnelInfo? parseTailscaleStatusJson(String rawJson) {
  try {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) return null;
    final backend = decoded['BackendState'] as String?;
    final self = decoded['Self'];
    String? ip;
    String? hostName;
    if (self is Map) {
      final ips = self['TailscaleIPs'];
      if (ips is List && ips.isNotEmpty && ips.first is String) {
        ip = ips.first as String;
      }
      if (self['HostName'] is String) {
        hostName = self['HostName'] as String;
      }
    }
    String? exitNode;
    final exitStatus = decoded['ExitNodeStatus'];
    if (exitStatus is Map && exitStatus['Online'] == true) {
      final ips = exitStatus['TailscaleIPs'];
      if (ips is List && ips.isNotEmpty && ips.first is String) {
        exitNode = ips.first as String;
      }
    }
    final active = backend == 'Running';
    return VpnTunnelInfo(
      name: hostName == null || hostName.isEmpty
          ? 'Tailscale'
          : 'Tailscale ($hostName)',
      kind: VpnKind.tailscale,
      active: active,
      ip: ip,
      exitNode: exitNode,
    );
  } on Object {
    return null;
  }
}
