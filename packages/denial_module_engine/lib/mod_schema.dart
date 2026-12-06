/// Pure-Dart module specification ([KitModSpec]) and barrel re-export for
/// [mod_types.dart] and [mod_node.dart].
///
/// Kept free of Flutter imports so serialization, tree editing, template
/// evaluation, and persistence can be tested directly under `dart`.
library;

import 'dart:convert';

import 'kit_tiles.dart' show KitTileSize;
import 'kit_widgets.dart' show KitWidgetSize;
import 'mod_node.dart';
import 'mod_types.dart';

export 'mod_asset_resolver.dart';
export 'mod_canvas_schema.dart';
export 'mod_node.dart';
export 'mod_types.dart';

/// Complete declarative module specification reusable across Top Bar, Dock,
/// Control Centre, Drawers, Dynamic Islands, and Widgets.
class KitModSpec {
  const KitModSpec({
    required this.id,
    required this.name,
    this.description = '',
    this.icon = 'square.grid.2x2',
    this.category = 'Custom',
    this.hosts = const <KitModHost>{KitModHost.widget},
    this.tileSize = KitTileSize.s2x1,
    this.widgetSize = KitWidgetSize.medium,
    this.dataSources = const <KitModDataSource>[],
    this.initialState = const <String, Object?>{},
    required this.root,
    this.variants = const <KitModHost, KitModNode>{},
  });

  final String id;
  final String name;
  final String description;
  final String icon;
  final String category;
  final Set<KitModHost> hosts;
  final KitTileSize tileSize;
  final KitWidgetSize widgetSize;
  final List<KitModDataSource> dataSources;
  final Map<String, Object?> initialState;
  final KitModNode root;
  final Map<KitModHost, KitModNode> variants;

  /// Resolves the UI tree for [host], falling back to [root] when no
  /// host-specific variant is defined (adaptive surface widgets).
  KitModNode rootFor(KitModHost host) => variants[host] ?? root;

  /// Returns a copy with an independent layout tree for [host], or restores
  /// sharing [root] when [node] is `null`.
  KitModSpec withVariant(KitModHost host, KitModNode? node) {
    final next = Map<KitModHost, KitModNode>.of(variants);
    if (node == null) {
      next.remove(host);
    } else {
      next[host] = node;
    }
    return copyWith(variants: Map<KitModHost, KitModNode>.unmodifiable(next));
  }

  KitModSpec copyWith({
    String? id,
    String? name,
    String? description,
    String? icon,
    String? category,
    Set<KitModHost>? hosts,
    KitTileSize? tileSize,
    KitWidgetSize? widgetSize,
    List<KitModDataSource>? dataSources,
    Map<String, Object?>? initialState,
    KitModNode? root,
    Map<KitModHost, KitModNode>? variants,
  }) => KitModSpec(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    icon: icon ?? this.icon,
    category: category ?? this.category,
    hosts: hosts ?? this.hosts,
    tileSize: tileSize ?? this.tileSize,
    widgetSize: widgetSize ?? this.widgetSize,
    dataSources: dataSources ?? this.dataSources,
    initialState: initialState ?? this.initialState,
    root: root ?? this.root,
    variants: variants ?? this.variants,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'schema': 1,
    'id': id,
    'name': name,
    if (description.isNotEmpty) 'description': description,
    if (icon != 'square.grid.2x2') 'icon': icon,
    if (category != 'Custom') 'category': category,
    'hosts': <String>[for (final h in hosts) h.name],
    'tileSize': tileSize.code,
    'widgetSize': widgetSize.code,
    if (dataSources.isNotEmpty)
      'dataSources': <Map<String, Object?>>[
        for (final s in dataSources) s.toJson(),
      ],
    if (initialState.isNotEmpty) 'initialState': initialState,
    'root': root.toJson(),
    if (variants.isNotEmpty)
      'variants': <String, Object?>{
        for (final entry in variants.entries)
          entry.key.name: entry.value.toJson(),
      },
  };

  String exportJsonString() =>
      const JsonEncoder.withIndent('  ').convert(toJson());

  static KitModSpec? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawId = raw['id'];
    final rawName = raw['name'];
    if (rawId is! String || rawId.trim().isEmpty) return null;
    if (rawName is! String || rawName.trim().isEmpty) return null;
    final hostsRaw = raw['hosts'];
    final hosts = <KitModHost>{};
    if (hostsRaw is List) {
      for (final h in hostsRaw) {
        final parsed = KitModHost.tryParse(h);
        if (parsed != null) hosts.add(parsed);
      }
    }
    if (hosts.isEmpty) hosts.add(KitModHost.widget);

    final dsRaw = raw['dataSources'];
    final sources = <KitModDataSource>[
      if (dsRaw is List)
        for (final entry in dsRaw) ?KitModDataSource.fromJson(entry),
    ];

    final initRaw = raw['initialState'];
    final initState = initRaw is Map
        ? <String, Object?>{
            for (final e in initRaw.entries)
              if (e.key is String) e.key as String: e.value,
          }
        : const <String, Object?>{};

    final varsRaw = raw['variants'];
    final variants = <KitModHost, KitModNode>{};
    if (varsRaw is Map) {
      for (final e in varsRaw.entries) {
        final host = KitModHost.tryParse(e.key);
        if (host != null && e.value is Map) {
          variants[host] = KitModNode.fromJson(e.value);
        }
      }
    }

    return KitModSpec(
      id: rawId.trim(),
      name: rawName.trim(),
      description:
          raw['description'] is String ? raw['description'] as String : '',
      icon: raw['icon'] is String && (raw['icon'] as String).isNotEmpty
          ? raw['icon'] as String
          : 'square.grid.2x2',
      category:
          raw['category'] is String && (raw['category'] as String).isNotEmpty
          ? raw['category'] as String
          : 'Custom',
      hosts: Set<KitModHost>.unmodifiable(hosts),
      tileSize: KitTileSize.tryParse(raw['tileSize']) ?? KitTileSize.s2x1,
      widgetSize:
          KitWidgetSize.tryParse(raw['widgetSize']) ?? KitWidgetSize.medium,
      dataSources: List<KitModDataSource>.unmodifiable(sources),
      initialState: Map<String, Object?>.unmodifiable(initState),
      root: KitModNode.fromJson(raw['root']),
      variants: Map<KitModHost, KitModNode>.unmodifiable(variants),
    );
  }

  static ({KitModSpec? spec, String? error}) importJsonString(String text) {
    try {
      final decoded = jsonDecode(text);
      final parsed = fromJson(decoded);
      if (parsed == null) {
        return (spec: null, error: 'Missing required "id" or "name" field.');
      }
      return (spec: parsed, error: null);
    } on FormatException catch (e) {
      return (spec: null, error: 'Invalid JSON: ${e.message}');
    }
  }
}
