import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_flutter_sdk/state.dart' show desktopNotificationsProvider;
import 'package:denial_services/notification_history_store.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../surface/shell_notification_rules_sheet.dart';
import '../surface/shell_toast_host.dart';
import 'calendar_subscriptions_sheet.dart';

/// Canonical Hub 6 (`shell.notifications`): Do Not Disturb, Notification Rules
/// & History (with 5-second Undo Toast on clear), Calendar Subscriptions &
/// Reminders, and Control Center quick entry.
class ShellNotificationsHubPage extends ConsumerStatefulWidget {
  const ShellNotificationsHubPage({super.key});

  @override
  ConsumerState<ShellNotificationsHubPage> createState() =>
      _ShellNotificationsHubPageState();
}

class _ShellNotificationsHubPageState
    extends ConsumerState<ShellNotificationsHubPage> {
  static const List<String> _validTabs = <String>['rules', 'calendar', 'tiles'];

  late String _tab = _initialTab();
  int _lastNonce = kitSettingsRoute.value?.nonce ?? -1;

  static String _initialTab() {
    final active = kitSettingsActiveTab('shell.notifications');
    return active != null && _validTabs.contains(active) ? active : 'rules';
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
    if (route.tabId != null && _validTabs.contains(route.tabId) && mounted) {
      setState(() => _tab = route.tabId!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final historyCount = shellNotificationHistory.entries().length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
          child: KitSettingsSubTabs<String>(
            active: _tab,
            onChanged: (next) => setState(() => _tab = next),
            tabs: <KitSettingsSubTab<String>>[
              KitSettingsSubTab<String>(
                id: 'rules',
                label: zh ? '通知与免打扰' : 'Notifications',
              ),
              KitSettingsSubTab<String>(
                id: 'calendar',
                label: zh ? '日历与提醒' : 'Calendar',
              ),
              KitSettingsSubTab<String>(
                id: 'tiles',
                label: zh ? '控制中心' : 'Control Center',
              ),
            ],
          ),
        ),
        Expanded(
          child: KitSettingsScrollView(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 28),
            children: <Widget>[
              if (_tab == 'rules') ...<Widget>[
                KitSettingsSection(
                  title: zh ? '免打扰与历史记录' : 'Do Not Disturb & History',
                  children: <Widget>[
                    KitSettingsToggle(
                      label: zh ? '开启免打扰' : 'Do Not Disturb',
                      note: zh
                          ? '静音弹窗横幅，重要应用仍可在下方规则中放行。'
                          : 'Silence notification banners; allowlisted apps can still break through below.',
                      value: dnd,
                      onChanged: (_) => ref
                          .read(desktopNotificationsProvider.notifier)
                          .toggleDoNotDisturb(),
                    ),
                    KitSettingsRow(
                      label: zh ? '通知历史记录' : 'Notification History',
                      note: zh
                          ? '当前已保存 $historyCount 条历史通知'
                          : '$historyCount archived notifications stored',
                      trailing: KitSettingsButton(
                        label: zh ? '清空历史' : 'Clear',
                        onTap: historyCount == 0
                            ? null
                            : () {
                                shellNotificationHistory.clear();
                                setState(() {});
                                shellToastStore.show(
                                  title: zh
                                      ? '已清空通知历史'
                                      : 'Notification history cleared',
                                  icon: 'bell.slash',
                                );
                              },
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
              if (_tab == 'calendar')
                CalendarSubscriptionsPane(
                  onClose: () => setState(() => _tab = 'rules'),
                ),
              if (_tab == 'tiles')
                KitSettingsSection(
                  title: zh ? '控制中心磁贴与面板' : 'Control Center Tiles & Panels',
                  note: zh
                      ? '可直接在桌面编辑模式或自定义面板里增删与重排快捷开关。'
                      : 'Add, remove, and reorder quick toggles directly on the desktop or in panel customization.',
                  children: <Widget>[
                    KitSettingsActionRow(
                      label: zh ? '定制控制中心与弹层布局' : 'Customize Control Center Layout',
                      trailingText: zh ? '前往面板定制' : 'Open',
                      onTap: () => openKitSettingsPage(
                        'shell.extensions',
                        tab: 'panels',
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}
