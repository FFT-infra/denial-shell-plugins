import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_services/notification_history_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Watches live [desktopNotificationsProvider] on the primary output, records
/// new notifications into [shellNotificationHistory], and enforces active
/// `mute` / `pinTop` filter rules.
class ShellNotificationHistoryObserver {
  ShellNotificationHistoryObserver({
    required this.ref,
    required this.isMounted,
  });

  final WidgetRef ref;
  final bool Function() isMounted;

  ProviderSubscription<DesktopNotificationsState>? _sub;
  final Set<int> _seenIds = <int>{};
  bool _started = false;
  bool _disposed = false;

  void start() {
    if (_started || _disposed) return;
    _started = true;
    shellNotificationHistory.load();
    final initial = ref.read(desktopNotificationsProvider);
    for (final rec in initial.history) {
      _seenIds.add(rec.notification.id);
    }
    _sub = ref.listenManual<DesktopNotificationsState>(
      desktopNotificationsProvider,
      (_, next) => _onChanged(next),
    );
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _sub?.close();
    _sub = null;
    _seenIds.clear();
  }

  void _onChanged(DesktopNotificationsState state) {
    if (_disposed || !isMounted()) return;
    final notifier = ref.read(desktopNotificationsProvider.notifier);
    for (final rec in state.history) {
      final n = rec.notification;
      if (!_seenIds.add(n.id)) continue;
      final appName = n.appName.trim().isNotEmpty
          ? n.appName.trim()
          : n.desktopEntry.trim();
      final action = shellNotificationHistory.evaluateAction(
        appName: appName,
        summary: n.summary,
        body: n.body,
      );
      if (action == NotificationRuleAction.mute) {
        if (n.clearable) {
          notifier.dismissFromHistory(n.id);
        } else {
          notifier.hideBanner(n.id);
        }
        continue;
      }
      shellNotificationHistory.record(
        id: 'live_${n.id}_${n.timeMs}',
        appName: appName,
        summary: n.summary,
        body: n.body,
        urgency: n.urgency.name,
        timestampMs: n.timeMs > 0 ? n.timeMs : null,
        pinned: action == NotificationRuleAction.pinTop,
        iconName: n.appIcon,
        actions: <String>[for (final a in n.actions) a.label],
      );
    }
  }
}
