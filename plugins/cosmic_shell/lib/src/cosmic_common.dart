import 'dart:async';

import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellActionEnvelope,
        ShellActionTarget,
        shellActions,
        shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/foundation.dart' show ValueNotifier;

/// Quick panel applet categories, matching the `cosmic-applets` family the
/// right side of the system panel opens.
enum CosmicPanelTab { quick, audio, network, bluetooth, power }

/// Cross-surface request channel: a tap on a system panel applet asks the
/// applet panel to open on the matching category, so one click is enough.
final ValueNotifier<CosmicPanelTab> cosmicPanelTabRequest =
    ValueNotifier<CosmicPanelTab>(CosmicPanelTab.quick);

/// Fires a shell action envelope from any COSMIC surface.
void cosmicDispatch(
  String id, {
  Map<String, Object?> params = const <String, Object?>{},
  int? monitorId,
}) {
  unawaited(
    shellActions.dispatch(
      ShellActionEnvelope(
        id: id,
        params: params,
        target: monitorId == null
            ? null
            : ShellActionTarget(monitorId: monitorId),
      ),
    ),
  );
}

/// Resolves the surface id for [slot] from the active manifest.
String? cosmicSurfaceIdForSlot(String slot) {
  final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
  return manifest?.surfaceBySlot(slot)?.id;
}

/// Opens or toggles the surface registered for [slot].
void cosmicToggleSlot(String slot, {int? monitorId}) {
  final sid = cosmicSurfaceIdForSlot(slot);
  if (sid == null || sid.isEmpty) return;
  cosmicDispatch(
    'surface.toggle',
    params: <String, Object?>{'surfaceId': sid},
    monitorId: monitorId,
  );
}

/// Opens the applet panel on [tab] and remembers the category so a tap on a
/// system panel applet lands on the matching tab with a single click.
void cosmicOpenPanel(
  CosmicPanelTab tab, {
  int? monitorId,
}) {
  cosmicPanelTabRequest.value = tab;
  cosmicToggleSlot('primaryPanel', monitorId: monitorId);
}

/// Two digit clock (`HH:mm`).
String cosmicClock(DateTime now) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(now.hour)}:${two(now.minute)}';
}

const List<String> _kMonthsShort = <String>[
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

/// System panel clock label: `MMM d  HH:mm` in English, `M月d日 HH:mm` in
/// Chinese, matching `cosmic-applet-time`.
String cosmicClockLabel(DateTime now, {required bool chinese}) {
  final clock = cosmicClock(now);
  if (chinese) return '${now.month}月${now.day}日 $clock';
  return '${_kMonthsShort[now.month - 1]} ${now.day}  $clock';
}

/// Long date header for the calendar popover (`Thursday, December 18`).
String cosmicLongDate(DateTime now, {required bool chinese}) {
  const weekdays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  const months = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  if (chinese) {
    return '${now.year}年${now.month}月${now.day}日 星期${'一二三四五六日'[now.weekday - 1]}';
  }
  return '${weekdays[now.weekday - 1]}, ${months[now.month - 1]} ${now.day}';
}

/// `Now`, `5m`, `3h`, `2d` relative notification stamp.
String cosmicRelativeTime(int timeMs, {DateTime? now}) {
  if (timeMs <= 0) return '';
  final stamp = DateTime.fromMillisecondsSinceEpoch(timeMs);
  final diff = (now ?? DateTime.now()).difference(stamp);
  if (diff.inSeconds < 45) return 'Now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  return '${diff.inDays}d';
}

/// Percentage with a `%` sign, or `--` when unavailable.
String cosmicPercent(double? value) =>
    value == null ? '--' : '${(value.clamp(0.0, 1.0) * 100).round()}%';
