/// Pure-Dart DataBus path indexing, JSON pretty-printing, and Action Sandbox
/// filtering helpers for Studio 2.0 (`studio_databus_inspector.dart`).
library;

import 'dart:convert';

import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/shell_action_envelope.dart';

/// Timestamped execution entry recorded by the Action Sandbox Console.
class StudioActionLogEntry {
  const StudioActionLogEntry({
    required this.timestamp,
    required this.actionId,
    required this.callerLabel,
    required this.status,
    required this.message,
    this.dataJson,
  });

  final String timestamp;
  final String actionId;
  final String callerLabel;
  final ShellActionStatus status;
  final String message;
  final String? dataJson;
}

/// Flattens leaf JSON values under [root] into copyable dotted paths
/// (e.g. `media.title`, `telemetry.cpu.percent`).
List<String> extractDataBusDottedPaths(
  Map<String, Object?> root,
  String query, {
  String prefix = '',
  int maxItems = 36,
  int maxDepth = 4,
}) {
  final out = <String>[];
  final q = query.trim().toLowerCase();

  void walk(Object? node, String path, int depth) {
    if (out.length >= maxItems || depth > maxDepth) return;
    if (node is Map) {
      for (final e in node.entries) {
        if (out.length >= maxItems) break;
        final key = e.key?.toString() ?? '';
        if (key.isEmpty) continue;
        final next = path.isEmpty ? key : '$path.$key';
        if (e.value is Map || e.value is List) {
          walk(e.value, next, depth + 1);
        } else if (q.isEmpty || next.toLowerCase().contains(q)) {
          out.add(next);
        }
      }
    } else if (node is List && node.isNotEmpty) {
      walk(node.first, path.isEmpty ? '0' : '$path.0', depth + 1);
    } else if (path.isNotEmpty && (q.isEmpty || path.toLowerCase().contains(q))) {
      out.add(path);
    }
  }

  walk(root, prefix, 0);
  return out;
}

/// Encodes [payload] as bounded pretty-printed JSON.
String formatDataBusJson(Object? payload, {int maxChars = 14000}) {
  const encoder = JsonEncoder.withIndent('  ');
  String text;
  try {
    text = encoder.convert(payload);
  } on Object {
    text = '$payload';
  }
  if (text.length > maxChars) {
    return '${text.substring(0, maxChars)}\n... (truncated)';
  }
  return text;
}

/// Parses optional JSON object params for the Action Sandbox Console.
({Map<String, Object?>? params, String? error}) parseSandboxParamsJson(
  String raw, {
  required bool chinese,
}) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return (params: const <String, Object?>{}, error: null);
  try {
    final decoded = jsonDecode(trimmed);
    if (decoded is! Map) {
      return (
        params: null,
        error: chinese
            ? 'Params 必须是 JSON 对象，例如 {"level": 50}'
            : 'Params must be a JSON object, e.g. {"level": 50}',
      );
    }
    return (
      params: <String, Object?>{
        for (final e in decoded.entries)
          if (e.key is String) e.key as String: e.value,
      },
      error: null,
    );
  } on Object catch (err) {
    return (params: null, error: 'Params JSON error: $err');
  }
}

/// Returns filtered `KitActionSpec` items plus unspec'd handler IDs.
({List<KitActionSpec> specs, List<String> extraIds}) filterSandboxActions({
  required List<KitActionSpec> allSpecs,
  required List<String> registeredIds,
  required KitActionCategory? category,
  required String query,
}) {
  final q = query.trim().toLowerCase();
  final specIds = <String>{for (final s in allSpecs) s.id};
  final specs = <KitActionSpec>[
    for (final s in allSpecs)
      if ((category == null || s.category == category) &&
          (q.isEmpty ||
              s.id.toLowerCase().contains(q) ||
              s.labelEn.toLowerCase().contains(q) ||
              s.labelZh.contains(q)))
        s,
  ];
  final extraIds = <String>[
    if (category == null)
      for (final id in registeredIds)
        if (!specIds.contains(id) &&
            (q.isEmpty || id.toLowerCase().contains(q)))
          id,
  ];
  return (specs: specs, extraIds: extraIds);
}
