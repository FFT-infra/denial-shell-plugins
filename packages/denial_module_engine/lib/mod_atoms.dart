import 'package:denial_flutter_sdk/models.dart';
import 'package:flutter/widgets.dart';

import 'mod_schema.dart';

export 'mod_schema.dart'
    show KitModAtomChoice, KitModAtomOption, KitModAtomOptionType;

/// Pure-data host context propagated through [KitModRenderer] so native atoms
/// know which surface instance, display output, and material mode they occupy.
///
/// Strictly free of Dart callbacks and widget builders: every user interaction
/// dispatches a serializable [ShellActionEnvelope] via `shellActions`.
class KitModPanelCallbacks {
  const KitModPanelCallbacks({
    this.surfaceId,
    this.output,
    this.maxClipboardItems,
    this.floatingGlass = false,
    this.hideSubpageBackButton = false,
  });

  final String? surfaceId;
  final DisplayOutput? output;
  final int? maxClipboardItems;

  /// True when the hosting surface is frameless floating glass (so individual
  /// tiles render their own convex liquid glass shell instead of flat ink).
  final bool floatingGlass;

  /// True when drill-in subpages suppress the inner `<` back button (using
  /// stepped outside-tap / Escape / blank-area tap instead).
  final bool hideSubpageBackButton;
}

/// Inherited scope supplying [KitModPanelCallbacks] to atoms inside a panel.
class KitModPanelScope extends InheritedWidget {
  const KitModPanelScope({
    required this.callbacks,
    required super.child,
    super.key,
  });

  final KitModPanelCallbacks callbacks;

  static KitModPanelCallbacks of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<KitModPanelScope>()
          ?.callbacks ??
      const KitModPanelCallbacks();

  @override
  bool updateShouldNotify(KitModPanelScope oldWidget) =>
      callbacks != oldWidget.callbacks;
}

/// Optional inherited scope carrying rendered child widgets and their source
/// [KitModNode] metadata into container atoms (such as `bar.zone_layout`).
class KitModAtomChildrenScope extends InheritedWidget {
  const KitModAtomChildrenScope({
    required this.nodes,
    required this.children,
    required super.child,
    super.key,
  });

  final List<KitModNode> nodes;
  final List<Widget> children;

  static KitModAtomChildrenScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitModAtomChildrenScope>();

  @override
  bool updateShouldNotify(KitModAtomChildrenScope oldWidget) =>
      nodes != oldWidget.nodes || children != oldWidget.children;
}

/// Signature for a natively compiled capability component (`LocalWidgetLibrary`
/// analog from Flutter RFW) that declarative modules can compose by ID.
typedef KitModAtomBuilder =
    Widget Function(
      BuildContext context, {
      required KitModHost host,
      required Map<String, Object?> options,
      required bool compact,
    });

/// Descriptor for a registered native system capability atom usable inside
/// declarative modules via [KitModNodeKind.atom].
class KitModAtomSpec {
  const KitModAtomSpec({
    required this.id,
    required this.label,
    required this.zhLabel,
    required this.icon,
    required this.builder,
    this.description = '',
    this.options = const <KitModAtomOption>[],
  });

  final String id;
  final String label;
  final String zhLabel;
  final String icon;
  final String description;
  final List<KitModAtomOption> options;
  final KitModAtomBuilder builder;
}

/// Process-wide registry of native capability atoms populated by host plugins.
class KitModAtomRegistry extends ChangeNotifier {
  KitModAtomRegistry._();

  final Map<String, KitModAtomSpec> _atoms = <String, KitModAtomSpec>{};

  List<KitModAtomSpec> get all =>
      List<KitModAtomSpec>.unmodifiable(_atoms.values);

  KitModAtomSpec? byId(String id) => _atoms[id];

  void registerAll(Iterable<KitModAtomSpec> specs) {
    var changed = false;
    for (final s in specs) {
      if (identical(_atoms[s.id], s)) continue;
      _atoms[s.id] = s;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  Widget? build(
    BuildContext context,
    String id, {
    required KitModHost host,
    Map<String, Object?> options = const <String, Object?>{},
    bool compact = false,
  }) => _atoms[id]?.builder(context, host: host, options: options, compact: compact);
}

final KitModAtomRegistry kitModAtoms = KitModAtomRegistry._();

