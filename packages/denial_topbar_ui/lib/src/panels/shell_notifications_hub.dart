import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_flutter_sdk/state.dart' show desktopNotificationsProvider;
import 'package:denial_services/notification_history_store.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../surface/shell_notification_rules_sheet.dart';
import '../surface/shell_toast_host.dart';
import 'calendar_subscriptions_sheet.dart';

/// Canonical Hub 6 (`shell.notifications`): DMS-style drill-down hub for Do Not
/// Disturb, Notification Rules & History (with 5-second Undo Toast on clear),
/// Calendar Subscriptions & Reminders, and Control Center quick entry.
class ShellNotificationsHubPage extends ConsumerStatefulWidget {
  const ShellNotificationsHubPage({super.key});

  @override
  ConsumerState<ShellNotificationsHubPage> createState() =>
      _ShellNotificationsHubPageState();
}

class _ShellNotificationsHubPageState
    extends ConsumerState<ShellNotificationsHubPage> {
  static const List<String> _validTabs = <String>['rules', 'calendar', 'tiles'];

  late String? _activeSub = _initialTab();
  int _lastNonce = kitSettingsRoute.value?.nonce ?? -1;

  static String? _initialTab() {
    final active = kitSettingsActiveTab('shell.notifications');
    return active != null && _validTabs.contains(active) ? active : null;
  }

  @override
  void initState() {
    super.initState();
    kitSettingsRoute.addListener(_onRouteChanged);
  }

  @override
  void dispose() {
    kitSettingsRoute.removeListener(_onRouteChanged);
    super.dispose();
  }

  void _onRouteChanged() {
    final route = kitSettingsRoute.value;
    if (route == null ||
        route.pageId != 'shell.notifications' ||
        route.nonce == _lastNonce) {
      return;
    }
    _lastNonce = route.nonce;
    if (mounted) {
      setState(() {
        _activeSub =
            route.tabId != null && _validTabs.contains(route.tabId)
                ? route.tabId
                : null;
      });
    }
  }

  void _clearHistory(BuildContext context) {
    final backup = List<NotificationHistoryEntry>.of(
      shellNotificationHistory.entries(),
    );
    if (backup.isEmpty) return;
    shellNotificationHistory.clear();
    setState(() {});
    shellToastStore.show(
      title: kitTr(context, 'Clear All'),
      body: '${kitTr(context, 'Notifications')} (${backup.length})',
      icon: 'bell.slash',
      actionLabel: kitTr(context, 'Undo'),
      onAction: () {
        shellNotificationHistory.restoreEntries(backup);
        if (mounted) setState(() {});
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final historyCount = shellNotificationHistory.entries().length;
    final rulesCount = shellNotificationHistory.rules.length;

    return KitSettingsHubDrilldown(
      hubTitle: kitTr(context, 'Notifications & Control'),
      activeSubId: _activeSub,
      onOpenSub: (id) => setState(() => _activeSub = id),
      onBackToRoot: () => setState(() => _activeSub = null),
      hero: KitSettingsSection(
        title: kitTr(context, 'Do Not Disturb'),
        children: <Widget>[
          KitSettingsToggle(
            label: kitTr(context, 'Do Not Disturb'),
            value: dnd,
            onChanged: (_) => ref
                .read(desktopNotificationsProvider.notifier)
                .toggleDoNotDisturb(),
          ),
        ],
      ),
      entries: <KitSettingsHubEntry>[
        KitSettingsHubEntry(
          id: 'rules',
          icon: Icons.notifications_active_outlined,
          title: '${kitTr(context, 'Notifications')} / ${kitTr(context, 'Rules')}',
          summary:
              '${kitTr(context, 'History')}: $historyCount  /  ${kitTr(context, 'Rules')}: $rulesCount',
          builder: (context) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              KitSettingsSection(
                title:
                    '${kitTr(context, 'Do Not Disturb')} / ${kitTr(context, 'History')}',
                children: <Widget>[
                  KitSettingsToggle(
                    label: kitTr(context, 'Do Not Disturb'),
                    value: dnd,
                    onChanged: (_) => ref
                        .read(desktopNotificationsProvider.notifier)
                        .toggleDoNotDisturb(),
                  ),
                  KitSettingsRow(
                    label: kitTr(context, 'History'),
                    note: '${kitTr(context, 'Notifications')}: $historyCount',
                    trailing: KitSettingsButton(
                      label: kitTr(context, 'Clear All'),
                      onTap: historyCount == 0
                          ? null
                          : () => _clearHistory(context),
                    ),
                  ),
                ],
              ),
              ShellNotificationRulesPane(
                onStoreChanged: () {
                  if (mounted) setState(() {});
                },
              ),
            ],
          ),
        ),
        KitSettingsHubEntry(
          id: 'calendar',
          icon: Icons.calendar_month_outlined,
          title: '${kitTr(context, 'Calendar')} / ${kitTr(context, 'Reminders')}',
          summary: '${kitTr(context, 'Subscriptions')} (ICS / RRULE)',
          builder: (context) => CalendarSubscriptionsPane(
            onClose: () => setState(() => _activeSub = null),
          ),
        ),
        KitSettingsHubEntry(
          id: 'tiles',
          icon: Icons.dashboard_customize_outlined,
          title: kitTr(context, 'Control Center'),
          summary: '${kitTr(context, 'Quick Settings')} / ${kitTr(context, 'Tiles')}',
          builder: (context) => KitSettingsSection(
            title: kitTr(context, 'Control Center'),
            children: <Widget>[
              KitSettingsActionRow(
                label: kitTr(context, 'Customize Panel'),
                trailingText: kitTr(context, 'Open'),
                onTap: () => openKitSettingsPage(
                  'shell.extensions',
                  tab: 'panels',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
