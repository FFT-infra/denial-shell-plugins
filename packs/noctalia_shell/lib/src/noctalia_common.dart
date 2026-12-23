import 'dart:async';

import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellActionEnvelope,
        ShellActionTarget,
        shellActions,
        shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/foundation.dart' show ValueNotifier;

/// Drawer tabs shared between the capsule bar and the attached drawer.
///
/// Upstream Noctalia ships a twelve tab control centre family; the attached
/// drawer condenses them into Control / Media / System while keeping the
/// drill-in subpages reachable from the Control tab.
enum NoctaliaDrawerTab { control, media, system }

/// Cross-surface request channel: the bar's clock, media ticker, and status
/// pods ask the attached drawer to open on a specific tab, and the drawer
/// listens so a tap on the bar never needs a second click.
final ValueNotifier<NoctaliaDrawerTab> noctaliaDrawerTabRequest =
    ValueNotifier<NoctaliaDrawerTab>(NoctaliaDrawerTab.control);

/// Fires a shell action envelope from any Noctalia surface.
void noctaliaDispatch(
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

/// Opens or toggles the active manifest surface registered for [slot]
/// (`primaryPanel`, `notificationPanel`, `launcherPanel`, `primaryOsd`).
///
/// Resolves the live surface id so manifest renames or per-output overrides
/// still target the right drawer.
void noctaliaToggleSlot(String slot, {int? monitorId}) {
  final sid = noctaliaSurfaceIdForSlot(slot);
  if (sid == null || sid.isEmpty) return;
  noctaliaDispatch(
    'surface.toggle',
    params: <String, Object?>{'surfaceId': sid},
    monitorId: monitorId,
  );
}

/// Resolves the surface id for [slot] from the active manifest.
String? noctaliaSurfaceIdForSlot(String slot) {
  final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
  return manifest?.surfaceBySlot(slot)?.id;
}

/// Compact byte count (`1.4 GiB`, `512 MiB`) used by telemetry pods.
String noctaliaBytes(num bytes) {
  if (bytes <= 0) return '0 B';
  const units = <String>['B', 'KiB', 'MiB', 'GiB', 'TiB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = value >= 100 || unit == 0 ? 0 : 1;
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}

/// Compact throughput (`12.4 MB/s`).
String noctaliaRate(num bytesPerSecond) => '${noctaliaBytes(bytesPerSecond)}/s';

/// Relative timestamp (`now`, `4m`, `2h`, `3d`) for notification cards.
String noctaliaRelativeTime(int timeMs, {DateTime? now}) {
  if (timeMs <= 0) return '';
  final stamp = DateTime.fromMillisecondsSinceEpoch(timeMs);
  final current = now ?? DateTime.now();
  final diff = current.difference(stamp);
  if (diff.inSeconds < 45) return 'now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays < 7) return '${diff.inDays}d';
  return '${diff.inDays ~/ 7}w';
}

/// Two digit clock (`HH:mm` or `HH:mm:ss`).
String noctaliaClock(DateTime now, {bool seconds = false}) {
  String two(int v) => v.toString().padLeft(2, '0');
  final base = '${two(now.hour)}:${two(now.minute)}';
  return seconds ? '$base:${two(now.second)}' : base;
}
