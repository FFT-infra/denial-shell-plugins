import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/notification_history_store.dart';
import 'package:denial_services/shell_action_envelope.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_menu.dart' show BarMenuEntry, BarMenuItem;
import '../bar_preferences.dart';
import '../panels/nc_card.dart';
import '../panels/nc_motion.dart';
import '../panels/nc_parts.dart';
import 'panel_context_menu.dart';
import 'shell_notification_rules_sheet.dart';

/// Standalone native notification stack atom (`notifications.stack`, D2
/// primitive) wrapping [NcCard] + [NcScope] + [NcMotion] with zero coupling to
/// `notification_center.dart` or `nativeNcFeedBuilder` closures.
///
/// Groups notifications by sender/app (same-app fan stack with up to
/// [NcMotion.stackDepth] peeking cards behind the head card), supports
/// tap-to-expand stacked groups, optional inline filter/header, swipe-to-clear,
/// and dispatches all mutations through [ShellActionEnvelope].
class ShellNotificationsStackAtom extends ConsumerStatefulWidget {
  const ShellNotificationsStackAtom({
    required this.services,
    required this.options,
    this.compact = false,
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;
  final bool compact;

  @override
  ConsumerState<ShellNotificationsStackAtom> createState() =>
      _ShellNotificationsStackAtomState();
}

class _ShellNotificationsStackAtomState
    extends ConsumerState<ShellNotificationsStackAtom>
    with TickerProviderStateMixin
    implements NcHost {
  final ValueNotifier<bool> _keys = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _glass = ValueNotifier<bool>(true);
  final Map<int, FocusNode> _focusNodes = <int, FocusNode>{};
  final Set<String> _expandedApps = <String>{};
  final Map<String, AnimationController> _unfoldControllers =
      <String, AnimationController>{};
  final TextEditingController _filterController = TextEditingController();
  final FocusNode _filterFocus = FocusNode();
  OverlayEntry? _menuEntry;
  NotificationCenterTab _activeTab = NotificationCenterTab.live;
  String _rulePrefillApp = '';
  String _rulePrefillKw = '';

  @override
  void initState() {
    super.initState();
    shellNotificationHistory.load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        _dispatchOrFallback(
          const ShellActionEnvelope(id: 'notifications.mark_all_read'),
          () => ref.read(desktopNotificationsProvider.notifier).markAllRead(),
        ),
      );
    });
  }

  @override
  ValueListenable<bool> get keys => _keys;

  @override
  ValueListenable<bool> get glass => _glass;

  @override
  double get outward => widget.options['outward'] == 'left' ? -1.0 : 1.0;

  @override
  bool get framed => widget.options['framed'] != false;

  @override
  void attach(int id, FocusNode node) => _focusNodes[id] = node;

  @override
  void detach(int id, FocusNode node) {
    if (_focusNodes[id] == node) _focusNodes.remove(id);
  }

  @override
  void leave(int id) {
    final ids = _focusNodes.keys.toList();
    final idx = ids.indexOf(id);
    if (idx < 0 || ids.length <= 1) return;
    final nextId = idx + 1 < ids.length ? ids[idx + 1] : ids[idx - 1];
    _focusNodes[nextId]?.requestFocus();
  }

  @override
  void showMenu(Rect anchor, List<NcMenuItem> items) {
    _dismissMenu();
    if (items.isEmpty) return;
    final menuHost = PanelContextMenuScope.maybeOf(context);
    if (menuHost != null) {
      menuHost.show(
        globalPosition: anchor.topLeft,
        entries: <BarMenuEntry>[
          for (final item in items)
            BarMenuItem(label: item.label, onSelected: item.onTap),
        ],
      );
      return;
    }
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    _menuEntry = OverlayEntry(
      builder: (_) => Stack(
        fit: StackFit.expand,
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _dismissMenu,
            child: const SizedBox.expand(),
          ),
          NcMenu(
            anchor: anchor,
            items: items,
            onClose: _dismissMenu,
            keyboard: _keys.value,
          ),
        ],
      ),
    );
    overlay.insert(_menuEntry!);
  }

  void _dismissMenu() {
    _menuEntry?.remove();
    _menuEntry = null;
  }

  AnimationController _controllerFor(String appKey) =>
      _unfoldControllers.putIfAbsent(
        appKey,
        () => AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 240),
          value: _expandedApps.contains(appKey) ? 1.0 : 0.0,
        ),
      );

  void _toggleGroup(String appKey) {
    final ctrl = _controllerFor(appKey);
    final expanding = !_expandedApps.contains(appKey);
    setState(() {
      if (expanding) {
        _expandedApps.add(appKey);
      } else {
        _expandedApps.remove(appKey);
      }
    });
    if (expanding) {
      ctrl.forward();
    } else {
      ctrl.reverse();
    }
  }

  Future<void> _dispatchOrFallback(
    ShellActionEnvelope envelope,
    VoidCallback fallback,
  ) async {
    if (shellActions.hasHandler(envelope.canonicalId)) {
      await shellActions.dispatch(envelope);
    } else {
      fallback();
    }
  }

  @override
  void dispose() {
    _dismissMenu();
    for (final ctrl in _unfoldControllers.values) {
      ctrl.dispose();
    }
    _unfoldControllers.clear();
    _filterController.dispose();
    _filterFocus.dispose();
    _keys.dispose();
    _glass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(desktopNotificationsProvider);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final showHeader = widget.options['showHeader'] != false;
    final showHistoryTabs =
        showHeader && !widget.compact && widget.options['showHistoryTabs'] != false;
    final showFilter =
        widget.options['showFilter'] == true ||
        (ref.watch(barSettingsProvider).value?.ncShowFilterBar ?? false);
    final groupByApp = widget.options['groupByApp'] != false;
    final rawMax = widget.options['maxItems'];
    final maxItems = rawMax is num && rawMax.isFinite
        ? rawMax.round().clamp(1, 50)
        : 20;

    final query = _filterController.text.trim().toLowerCase();
    final filtered = <DesktopNotification>[
      for (final rec in state.history)
        if (query.isEmpty ||
            ncAppName(rec.notification).toLowerCase().contains(query) ||
            rec.notification.summary.toLowerCase().contains(query) ||
            rec.notification.body.toLowerCase().contains(query))
          rec.notification,
    ].take(maxItems).toList();

    final groups = _groupNotifications(filtered, groupByApp: groupByApp);
    final notifier = ref.read(desktopNotificationsProvider.notifier);

    return NcScope(
      host: this,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (showHeader) _buildHeader(context, theme, style, state, notifier),
          if (showHistoryTabs) ...<Widget>[
            ShellNotificationTabsBar(
              activeTab: _activeTab,
              onSelect: (tab) => setState(() => _activeTab = tab),
              liveCount: state.history.length,
              unreadHistoryCount: shellNotificationHistory.unreadCount,
              rulesCount: shellNotificationHistory.rules.length,
            ),
            const SizedBox(height: 8),
          ],
          if ((showFilter && _activeTab == NotificationCenterTab.live) ||
              _activeTab == NotificationCenterTab.history)
            _buildFilterBar(context, theme, style),
          if (_activeTab == NotificationCenterTab.history)
            ShellNotificationHistoryPane(
              query: _filterController.text,
              onStoreChanged: () => setState(() {}),
              onCreateKeywordRule: (app, kw) {
                setState(() {
                  _rulePrefillApp = app;
                  _rulePrefillKw = kw;
                  _activeTab = NotificationCenterTab.rules;
                });
              },
            )
          else if (_activeTab == NotificationCenterTab.rules)
            ShellNotificationRulesPane(
              initialAppPattern: _rulePrefillApp,
              initialKeywordPattern: _rulePrefillKw,
              onStoreChanged: () => setState(() {}),
            )
          else if (groups.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: Text(
                  kitTr(context, 'No Notifications'),
                  style: KitTypography.caption.copyWith(
                    color: framed
                        ? theme.colors.textSecondary
                        : NcLook.onWallpaperDim,
                    shadows: framed ? null : NcLook.onWallpaperShadow,
                  ),
                ),
              ),
            )
          else
            for (final entry in groups.entries)
              _buildGroup(context, entry.key, entry.value, notifier),
        ],
      ),
    );
  }

  Map<String, List<DesktopNotification>> _groupNotifications(
    List<DesktopNotification> filtered, {
    required bool groupByApp,
  }) {
    final groups = <String, List<DesktopNotification>>{};
    if (groupByApp) {
      for (final n in filtered) {
        final key = ncAppName(n).trim().isEmpty
            ? 'notification_${n.id}'
            : ncAppName(n);
        groups.putIfAbsent(key, () => <DesktopNotification>[]).add(n);
      }
    } else {
      for (final n in filtered) {
        groups['n_${n.id}'] = <DesktopNotification>[n];
      }
    }
    return groups;
  }

  Widget _buildHeader(
    BuildContext context,
    ShellThemeData theme,
    KitStyle style,
    DesktopNotificationsState state,
    DesktopNotificationsController notifier,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: <Widget>[
          Text(
            kitTr(context, 'Notifications'),
            style: KitTypography.title.copyWith(
              fontSize: 13.5 * style.fontScale,
              color: theme.colors.textPrimary,
            ),
          ),
          if (state.history.isNotEmpty) ...<Widget>[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 1.5,
              ),
              decoration: BoxDecoration(
                color: theme.colors.textPrimary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '${state.history.length}',
                style: KitTypography.caption.copyWith(
                  fontSize: 11,
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
          ],
          const Spacer(),
          Pressable(
            onTap: () => unawaited(
              _dispatchOrFallback(
                const ShellActionEnvelope(id: 'notifications.toggle_dnd'),
                () => notifier.setDoNotDisturb(!state.doNotDisturb),
              ),
            ),
            shape: BorderRadius.circular(style.corner(8)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              child: Icon(
                state.doNotDisturb ? KitIcons.bellSlash : KitIcons.bell,
                size: 14,
                color: state.doNotDisturb
                    ? style.accent(theme)
                    : theme.colors.textSecondary,
              ),
            ),
          ),
          if (_activeTab == NotificationCenterTab.live &&
              state.history.isNotEmpty) ...<Widget>[
            const SizedBox(width: 4),
            Pressable(
              onTap: () => unawaited(
                _dispatchOrFallback(
                  const ShellActionEnvelope(id: 'notifications.clear_all'),
                  notifier.clearAll,
                ),
              ),
              shape: BorderRadius.circular(style.corner(8)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                child: Text(
                  kitTr(context, 'Clear All'),
                  style: KitTypography.caption.copyWith(
                    fontSize: 11.5,
                    color: theme.colors.textSecondary,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFilterBar(
    BuildContext context,
    ShellThemeData theme,
    KitStyle style,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colors.textPrimary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(style.corner(10)),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              KitIcons.search,
              size: 13,
              color: theme.colors.textSecondary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Stack(
                alignment: Alignment.centerLeft,
                children: <Widget>[
                  if (_filterController.text.isEmpty)
                    IgnorePointer(
                      child: Text(
                        kitTr(context, 'Filter notifications'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KitTypography.caption.copyWith(
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ),
                  EditableText(
                    controller: _filterController,
                    focusNode: _filterFocus,
                    style: KitTypography.caption.copyWith(
                      color: theme.colors.textPrimary,
                    ),
                    cursorColor: style.accent(theme),
                    backgroundCursorColor: style
                        .accent(theme)
                        .withValues(alpha: 0.25),
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGroup(
    BuildContext context,
    String appKey,
    List<DesktopNotification> items,
    DesktopNotificationsController notifier,
  ) {
    final expanded = _expandedApps.contains(appKey) || items.length <= 1;
    final ctrl = _controllerFor(appKey);
    final visibleCount = expanded ? items.length : 1;
    final peeks = expanded ? 0 : NcMotion.peeks(items.length);
    final more = expanded ? 0 : items.length - 1;

    final showExpandedHeader = expanded && items.length > 1;
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final headerInk = ncGroundInk(context, framed: framed);
    final headerDim = ncGroundInk(context, dim: true, framed: framed);
    final headerShadows = framed ? null : NcLook.onWallpaperShadow;
    final appTitle = ncAppName(items.first);

    return AnimatedSize(
      duration: KitMotion.duration(context, KitMotion.enter),
      curve: KitMotion.outCubic,
      alignment: Alignment.topCenter,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (showExpandedHeader)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 2, 4),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '$appTitle (${items.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.caption.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: headerInk,
                        shadows: headerShadows,
                      ),
                    ),
                  ),
                  Pressable(
                    onTap: () => _toggleGroup(appKey),
                    scale: 0.94,
                    shape: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: ShapeDecoration(
                        color: framed
                            ? ncChipFill(theme)
                            : ncFloatFill(theme),
                        shape: const StadiumBorder(),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          BarGlyph(
                            KitIcons.chevronDown,
                            size: 10,
                            color: framed ? theme.colors.textPrimary : headerDim,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            kitTr(context, 'Show Less'),
                            style: KitTypography.caption.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: theme.colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Pressable(
                    onTap: () {
                      _expandedApps.remove(appKey);
                      for (final n in items) {
                        unawaited(
                          _dispatchOrFallback(
                            ShellActionEnvelope(
                              id: 'notifications.dismiss',
                              params: <String, Object?>{'id': n.id},
                            ),
                            () => notifier.dismiss(n.id),
                          ),
                        );
                      }
                    },
                    scale: 0.9,
                    shape: BorderRadius.circular(999),
                    child: Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: framed
                            ? ncChipFill(theme)
                            : ncFloatFill(theme),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.colors.hairline,
                          width: 0.5,
                        ),
                      ),
                      child: BarGlyph(
                        KitIcons.xmark,
                        size: 10,
                        color: style.liquid
                            ? theme.colors.textPrimary
                            : theme.colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          for (var i = 0; i < visibleCount; i++)
            NcCard(
              key: ValueKey<int>(items[i].id),
              notification: items[i],
              services: widget.services,
              index: i,
              gap: i == 0 ? NcLook.cardGap * 0.6 : NcLook.cardGap * 0.5,
              clearable: true,
              unfold: items.length > 1 ? ctrl : null,
              more: i == 0 ? more : 0,
              peeks: i == 0 ? peeks : 0,
              stacked: i == 0 && !expanded && items.length > 1,
              onUnfold: items.length > 1 ? () => _toggleGroup(appKey) : null,
              onTap: () {
                if (i == 0 && !expanded && items.length > 1) {
                  _toggleGroup(appKey);
                  return;
                }
                final id = items[i].id;
                unawaited(
                  _dispatchOrFallback(
                    ShellActionEnvelope(
                      id: 'notifications.open_default',
                      params: <String, Object?>{'id': id},
                    ),
                    () => notifier.invokeDefaultAction(id),
                  ),
                );
                if (shellActions.hasHandler('surface.close')) {
                  unawaited(
                    shellActions.dispatch(
                      const ShellActionEnvelope(id: 'surface.close'),
                    ),
                  );
                }
              },
              onDismiss: (_) {
                if (i == 0 && !expanded && items.length > 1) {
                  for (final n in items) {
                    unawaited(
                      _dispatchOrFallback(
                        ShellActionEnvelope(
                          id: 'notifications.dismiss',
                          params: <String, Object?>{'id': n.id},
                        ),
                        () => notifier.dismissFromHistory(n.id),
                      ),
                    );
                  }
                } else {
                  final id = items[i].id;
                  unawaited(
                    _dispatchOrFallback(
                      ShellActionEnvelope(
                        id: 'notifications.dismiss',
                        params: <String, Object?>{'id': id},
                      ),
                      () => notifier.dismissFromHistory(id),
                    ),
                  );
                }
              },
              onAction: (actionKey) {
                final id = items[i].id;
                unawaited(
                  _dispatchOrFallback(
                    ShellActionEnvelope(
                      id: 'notifications.invoke_action',
                      params: <String, Object?>{
                        'id': id,
                        'actionKey': actionKey,
                      },
                    ),
                    () => notifier.invokeAction(id, actionKey),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
