import 'package:flutter/widgets.dart';

import 'kit_tiles.dart';

/// Build inputs passed to a registered Flutter tile builder in
/// [kitTileBuilders].
@immutable
class KitTileBuildContext {
  const KitTileBuildContext({
    required this.id,
    required this.size,
    this.options = const <String, Object?>{},
    this.onClosePanel,
  });

  final String id;
  final KitTileSize size;
  final Map<String, Object?> options;
  final VoidCallback? onClosePanel;
}

/// Flutter builder callback for a registered [KitTileSpec].
typedef KitTileBuilder =
    Widget Function(BuildContext context, KitTileBuildContext tile);

/// Process-wide Flutter builder registry complementing the pure-Dart
/// [kitTileRegistry]. Modular and declarative Control Centre tiles register
/// their Flutter builders here so hosts do not special-case module lookups.
final KitTileBuilders kitTileBuilders = KitTileBuilders._();

class KitTileBuilders extends ChangeNotifier {
  KitTileBuilders._();

  final Map<String, KitTileBuilder> _builders = <String, KitTileBuilder>{};

  KitTileBuilder? operator [](String id) => _builders[id];

  Iterable<String> get ids => _builders.keys;

  bool contains(String id) => _builders.containsKey(id);

  void register(String id, KitTileBuilder builder) {
    if (identical(_builders[id], builder)) return;
    _builders[id] = builder;
    notifyListeners();
  }

  void unregister(String id) {
    if (_builders.remove(id) != null) {
      notifyListeners();
    }
  }

  Widget? build(
    BuildContext context,
    String id,
    KitTileBuildContext tile,
  ) => _builders[id]?.call(context, tile);
}
