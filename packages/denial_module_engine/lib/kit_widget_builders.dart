import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:flutter/widgets.dart';

import 'package:denial_design/kit_panel_style.dart';
import 'kit_widgets.dart';

/// Build inputs passed to a registered Flutter widget builder in
/// [kitWidgetBuilders].
@immutable
class KitWidgetBuildContext {
  const KitWidgetBuildContext({
    required this.id,
    required this.size,
    required this.cell,
    this.options = const <String, Object?>{},
    this.onOptionsChanged,
    this.onClosePanel,
    this.services,
    this.widgetStyle = KitWidgetStyle.glass,
  });

  final String id;
  final KitWidgetSize size;
  final double cell;
  final Map<String, Object?> options;
  final void Function(Map<String, Object?> next)? onOptionsChanged;
  final VoidCallback? onClosePanel;
  final ShellServices? services;
  final KitWidgetStyle widgetStyle;
}

/// Flutter builder callback for a registered [KitWidgetSpec].
typedef KitWidgetBuilder =
    Widget Function(BuildContext context, KitWidgetBuildContext widget);

/// Process-wide Flutter builder registry complementing the pure-Dart
/// [kitWidgetRegistry]. Third-party or modular widgets register their Flutter
/// builders here so hosts do not need closed `switch (id)` dispatch tables.
final KitWidgetBuilders kitWidgetBuilders = KitWidgetBuilders._();

class KitWidgetBuilders extends ChangeNotifier {
  KitWidgetBuilders._();

  final Map<String, KitWidgetBuilder> _builders = <String, KitWidgetBuilder>{};

  KitWidgetBuilder? operator [](String id) => _builders[id];

  Iterable<String> get ids => _builders.keys;

  bool contains(String id) => _builders.containsKey(id);

  /// Registers or replaces the Flutter builder for widget [id].
  void register(String id, KitWidgetBuilder builder) {
    if (identical(_builders[id], builder)) return;
    _builders[id] = builder;
    notifyListeners();
  }

  /// Registers a batch of builders in one notification.
  void registerAll(Map<String, KitWidgetBuilder> builders) {
    var changed = false;
    for (final entry in builders.entries) {
      if (identical(_builders[entry.key], entry.value)) continue;
      _builders[entry.key] = entry.value;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  /// Removes a previously registered widget builder.
  void unregister(String id) {
    if (_builders.remove(id) != null) {
      notifyListeners();
    }
  }

  /// Builds widget [id] using its registered builder, or returns `null` if none
  /// is registered.
  Widget? build(
    BuildContext context,
    String id,
    KitWidgetBuildContext widget,
  ) => _builders[id]?.call(context, widget);
}

/// Renders a widget registered in [kitWidgetBuilders], falling back to
/// [fallback] or an empty box when no builder is registered yet.
class KitWidgetView extends StatelessWidget {
  const KitWidgetView({
    required this.id,
    required this.widget,
    this.fallback,
    super.key,
  });

  final String id;
  final KitWidgetBuildContext widget;
  final WidgetBuilder? fallback;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: kitWidgetBuilders,
    builder: (context, _) =>
        kitWidgetBuilders.build(context, id, widget) ??
        fallback?.call(context) ??
        const SizedBox.shrink(),
  );
}
