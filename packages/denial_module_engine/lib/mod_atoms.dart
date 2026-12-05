import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart' show WifiNetwork;
import 'package:flutter/widgets.dart';

import 'mod_eval.dart';
import 'mod_schema.dart';

export 'mod_schema.dart'
    show KitModAtomChoice, KitModAtomOption, KitModAtomOptionType;

/// Live panel callbacks propagated through [KitModRenderer] so first-class
/// native atoms rendered inside Control Centre or Notification Centre can
/// open detail subpages, settings, power confirmation, or Module Studio
/// without coupling to concrete panel widget classes.
class KitModPanelCallbacks {
  const KitModPanelCallbacks({
    this.onOpenPage,
    this.onBack,
    this.onSettings,
    this.onSettingsPage,
    this.onConfirmPower,
    this.onJoinNetwork,
    this.onClose,
    this.onEditPanel,
    this.output,
    this.maxClipboardItems,
    this.nativeCcGridBuilder,
    this.nativeNcFeedBuilder,
    this.nativeNcWidgetsBuilder,
  });

  final ValueChanged<String>? onOpenPage;
  final VoidCallback? onBack;
  final VoidCallback? onSettings;
  final ValueChanged<String?>? onSettingsPage;
  final ValueChanged<SessionPowerAction>? onConfirmPower;
  final ValueChanged<WifiNetwork>? onJoinNetwork;
  final VoidCallback? onClose;
  final VoidCallback? onEditPanel;
  final DisplayOutput? output;
  final int? maxClipboardItems;
  final WidgetBuilder? nativeCcGridBuilder;
  final WidgetBuilder? nativeNcFeedBuilder;
  final WidgetBuilder? nativeNcWidgetsBuilder;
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

/// Process-wide live telemetry snapshot shared across declarative modules in
/// Top Bar, Dock, Control Centre, Widgets, and Module Studio preview.
class KitModTelemetryStore extends ChangeNotifier {
  final Map<String, Map<String, Object?>> _groups =
      <String, Map<String, Object?>>{
        for (final entry in kitModSampleContext.entries)
          if (entry.key != 'state' && entry.key != 'source')
            entry.key: Map<String, Object?>.of(
              entry.value as Map<String, Object?>,
            ),
      };

  static const List<String> _weekdays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const List<String> _months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  void updateGroup(
    String group,
    Map<String, Object?> values, {
    bool notify = true,
  }) {
    final prev = _groups[group];
    if (prev != null && _shallowMapEqual(prev, values)) return;
    _groups[group] = Map<String, Object?>.unmodifiable(values);
    if (notify) notifyListeners();
  }

  void updateAll(Map<String, Map<String, Object?>> data) {
    var changed = false;
    for (final entry in data.entries) {
      final prev = _groups[entry.key];
      if (prev == null || !_shallowMapEqual(prev, entry.value)) {
        _groups[entry.key] = Map<String, Object?>.unmodifiable(entry.value);
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  final Set<void Function(bool hasSubscribers)> _subscriberListeners =
      <void Function(bool hasSubscribers)>{};

  bool get hasSubscribers => hasListeners;

  void addSubscriberListener(void Function(bool hasSubscribers) listener) =>
      _subscriberListeners.add(listener);

  void removeSubscriberListener(void Function(bool hasSubscribers) listener) =>
      _subscriberListeners.remove(listener);

  void _notifySubscribersChanged() {
    final active = hasListeners;
    for (final listener
        in List<void Function(bool hasSubscribers)>.of(_subscriberListeners)) {
      listener(active);
    }
  }

  @override
  void addListener(VoidCallback listener) {
    final had = hasListeners;
    super.addListener(listener);
    if (!had && hasListeners) {
      _notifySubscribersChanged();
    }
  }

  @override
  void removeListener(VoidCallback listener) {
    final had = hasListeners;
    super.removeListener(listener);
    if (had && !hasListeners) {
      _notifySubscribersChanged();
    }
  }

  Map<String, Object?> snapshot() {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    return <String, Object?>{
      ..._groups,
      'time': <String, Object?>{
        'hhmm': '$hh:$mm',
        'weekday': _weekdays[(now.weekday - 1).clamp(0, 6)],
        'day': '${now.day}',
        'monthYear': '${_months[(now.month - 1).clamp(0, 11)]} ${now.year}',
      },
    };
  }

  static bool _shallowMapEqual(
    Map<String, Object?> a,
    Map<String, Object?> b,
  ) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key)) return false;
      final bv = b[entry.key];
      if (entry.value is List && bv is List) {
        final al = entry.value as List;
        if (al.length != bv.length) return false;
        for (var i = 0; i < al.length; i++) {
          if (al[i] != bv[i]) return false;
        }
      } else if (entry.value != bv) {
        return false;
      }
    }
    return true;
  }
}

final KitModTelemetryStore kitModTelemetry = KitModTelemetryStore();

