import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';

import 'kit_event_hooks.dart';

/// Persisted event automation hooks (`eventHooks` in `denial_shell_kit.json`),
/// empty by default so idle systems incur zero work.
final KitEventHooksNotifier kitEventHooks = KitEventHooksNotifier._();

class KitEventHooksNotifier extends KitStoredValue<List<KitEventHookRule>> {
  KitEventHooksNotifier._()
    : super(
        storeKey: 'eventHooks',
        initial: _read(),
        normalize: _normalize,
        equals: _equal,
        encode: _encode,
        rebuildShell: false,
      );

  static List<KitEventHookRule> _read() {
    final raw = kitStore.read()['eventHooks'];
    if (raw is! List) return const <KitEventHookRule>[];
    final out = <KitEventHookRule>[];
    for (final item in raw) {
      final parsed = KitEventHookRule.fromJson(item);
      if (parsed != null) out.add(parsed);
    }
    return List<KitEventHookRule>.unmodifiable(out);
  }

  static List<KitEventHookRule> _normalize(List<KitEventHookRule> next) {
    final seen = <String>{};
    final out = <KitEventHookRule>[];
    for (final rule in next) {
      if (rule.binding.isNone || !seen.add(rule.id)) continue;
      out.add(rule);
    }
    return List<KitEventHookRule>.unmodifiable(out);
  }

  static bool _equal(List<KitEventHookRule> a, List<KitEventHookRule> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static List<Map<String, Object?>> _encode(List<KitEventHookRule> rules) =>
      <Map<String, Object?>>[for (final r in rules) r.toJson()];

  bool get hasEnabledRules => value.any((r) => r.enabled);

  void addRule(KitEventHookRule rule) {
    final next = List<KitEventHookRule>.of(value);
    final idx = next.indexWhere((r) => r.id == rule.id);
    if (idx >= 0) {
      next[idx] = rule;
    } else {
      next.add(rule);
    }
    value = next;
  }

  void setEnabled(String id, bool enabled) {
    final next = <KitEventHookRule>[
      for (final r in value) r.id == id ? r.copyWith(enabled: enabled) : r,
    ];
    value = next;
  }

  void removeById(String id) {
    final next = <KitEventHookRule>[
      for (final r in value)
        if (r.id != id) r,
    ];
    if (next.length != value.length) value = next;
  }

  void clearAll() {
    if (value.isNotEmpty) value = const <KitEventHookRule>[];
  }
}
