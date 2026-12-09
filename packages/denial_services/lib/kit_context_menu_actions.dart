import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';

import 'kit_action_registry.dart';
export 'kit_action_registry.dart'
    show buildKitContextMenuShellCommand, parseKitContextMenuCommand;

/// Customizable modular context-menu action bindings (`'bar'`, `'dock'`, and
/// `'dock_app'`) persisted under `contextMenuActions` in `denial_shell_kit.json`.
final KitContextMenuActionsNotifier kitContextMenuActions =
    KitContextMenuActionsNotifier._();

class KitContextMenuActionsNotifier
    extends KitStoredValue<Map<String, List<KitActionBinding>>> {
  KitContextMenuActionsNotifier._()
    : super(
        storeKey: 'contextMenuActions',
        initial: _read(),
        normalize: _normalize,
        equals: _equal,
        encode: _encode,
      );

  static Map<String, List<KitActionBinding>> _read() {
    final raw = kitStore.read()['contextMenuActions'];
    if (raw is! Map) return const <String, List<KitActionBinding>>{};
    final out = <String, List<KitActionBinding>>{};
    for (final entry in raw.entries) {
      if (entry.key is! String || entry.value is! List) continue;
      final list = <KitActionBinding>[
        for (final item in entry.value as List)
          if (!KitActionBinding.fromJson(item).isNone)
            KitActionBinding.fromJson(item),
      ];
      if (list.isNotEmpty) {
        out[entry.key as String] = List<KitActionBinding>.unmodifiable(list);
      }
    }
    return Map<String, List<KitActionBinding>>.unmodifiable(out);
  }

  static Map<String, List<KitActionBinding>> _normalize(
    Map<String, List<KitActionBinding>> next,
  ) {
    final out = <String, List<KitActionBinding>>{};
    for (final entry in next.entries) {
      final clean = <KitActionBinding>[
        for (final b in entry.value)
          if (!b.isNone) b,
      ];
      if (clean.isNotEmpty) {
        out[entry.key] = List<KitActionBinding>.unmodifiable(clean);
      }
    }
    return Map<String, List<KitActionBinding>>.unmodifiable(out);
  }

  static bool _equal(
    Map<String, List<KitActionBinding>> a,
    Map<String, List<KitActionBinding>> b,
  ) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      final other = b[entry.key];
      if (other == null || other.length != entry.value.length) return false;
      for (var i = 0; i < other.length; i++) {
        if (other[i] != entry.value[i]) return false;
      }
    }
    return true;
  }

  static Map<String, List<Map<String, Object?>>> _encode(
    Map<String, List<KitActionBinding>> map,
  ) => <String, List<Map<String, Object?>>>{
    for (final entry in map.entries)
      if (entry.value.isNotEmpty)
        entry.key: <Map<String, Object?>>[
          for (final b in entry.value) b.toJson(),
        ],
  };

  List<KitActionBinding> forSurface(String surface) =>
      value[surface] ?? const <KitActionBinding>[];

  void addAction(String surface, KitActionBinding binding) {
    if (binding.isNone) return;
    final list = List<KitActionBinding>.of(forSurface(surface));
    if (list.contains(binding)) return;
    list.add(binding);
    value = <String, List<KitActionBinding>>{...value, surface: list};
  }

  void removeAt(String surface, int index) {
    final list = List<KitActionBinding>.of(forSurface(surface));
    if (index < 0 || index >= list.length) return;
    list.removeAt(index);
    final next = Map<String, List<KitActionBinding>>.of(value);
    if (list.isEmpty) {
      next.remove(surface);
    } else {
      next[surface] = list;
    }
    value = next;
  }

  void move(String surface, int from, int to) {
    final list = List<KitActionBinding>.of(forSurface(surface));
    if (from < 0 ||
        from >= list.length ||
        to < 0 ||
        to >= list.length ||
        from == to) {
      return;
    }
    final item = list.removeAt(from);
    list.insert(to, item);
    value = <String, List<KitActionBinding>>{...value, surface: list};
  }

  void clearSurface(String surface) {
    if (!value.containsKey(surface)) return;
    final next = Map<String, List<KitActionBinding>>.of(value)..remove(surface);
    value = next;
  }
}
