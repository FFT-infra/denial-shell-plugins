import 'dart:async';

import 'package:denial_design/kit_controls.dart' show KitTextField;
import 'package:denial_design/kit_layer.dart' show closeKitDialog, showKitDialog;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_notification_routing.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/tile_pack.dart' show TileSize;
import 'package:denial_flutter_sdk/state.dart' show desktopNotificationsProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show syncKitDeclarativeModules;
import 'package:denial_module_engine/kit_module_schema.dart'
    show KitModBlueprints, KitModHost, KitModSpec, kitModules;
import 'package:denial_module_engine/kit_tiles.dart'
    show KitTileSize, KitTileSpec, kitTileRegistry;
import 'package:denial_module_engine/shell_native_ui_extensions.dart'
    show ShellNativeSettingsSections;
import 'package:denial_services/notification_history_store.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../l10n.dart';
import '../surface/cc_layout_store.dart';
import '../surface/shell_notification_banner_host.dart'
    show kitNotificationDeliveryMode, setKitNotificationDeliveryMode;
import '../surface/shell_notification_rules_sheet.dart';
import '../surface/shell_toast_host.dart';
import '../surface/shell_top_right_stack.dart' show shellSystemStatusPrefs;
import 'calendar_subscriptions_sheet.dart';
import 'control_gallery.dart';
import 'widgets.dart' show barIconForName;

/// Opens the custom tile editor above any surface. Shared by the Control
/// Center settings page and the Control Gallery dialog.
void showCustomCcTileSheet(WidgetRef ref, {String? editingId}) {
  final existing = editingId == null ? null : kitModules.byId(editingId);
  showKitDialog(
    ref: ref,
    width: 380,
    keyName: 'denial_topbar.custom_tile',
    debugLabel: 'Custom tile',
    builder: (context, close) => CustomTileSheet(
      initial: existing,
      onCancel: close,
      onSave: (draft) {
        close();
        saveCustomCcTile(ref, draft, editingId: editingId);
      },
    ),
  );
}

/// Creates or updates a declarative custom tile and puts it in Control Center.
void saveCustomCcTile(
  WidgetRef ref,
  CustomTileDraft draft, {
  String? editingId,
}) {
  final notifier = ref.read(barSettingsProvider.notifier);
  final cfg = resolveActiveCcLayoutConfig();
  final zh = kitIsChinese(ref.context);
  final name = draft.name.trim().isEmpty
      ? (zh ? '自定义磁贴' : 'Custom Tile')
      : draft.name.trim();

  final existing = editingId == null ? null : kitModules.byId(editingId);
  final id = existing?.id ?? kitModules.freshId(name);
  final base = existing ?? draft.blueprint;
  final spec = base.copyWith(
    id: id,
    name: name,
    hosts: <KitModHost>{...base.hosts, KitModHost.controlCenter},
    tileSize: draft.size,
  );
  kitModules.upsert(spec);
  syncKitDeclarativeModules();

  unawaited(
    notifier.save((s) {
      final cur = readCcControls(s, cfg);
      final ordered = cur.contains(id)
          ? s
          : writeCcControls(s, cfg, <String>[...cur, id]);
      return writeCcTileSize(
        ordered,
        cfg,
        id,
        TileSize(draft.size.w, draft.size.h),
      );
    }),
  );
}

/// Canonical section 4 (`control_center`): a flat, self-contained Control
/// Center surface with three sub-tabs:
///
/// 1. `tiles` — WYSIWYG tile schematic, live order/size management, the macOS
///    gallery, custom declarative tiles, and undoable layout reset.
/// 2. `notifications` — Do Not Disturb, recent history, and filter rules.
/// 3. `calendar` — ICS / CalDAV subscriptions and reminders.
class ShellNotificationsHubPage extends ConsumerStatefulWidget {
  const ShellNotificationsHubPage({super.key});

  @override
  ConsumerState<ShellNotificationsHubPage> createState() =>
      _ShellNotificationsHubPageState();
}

class _ShellNotificationsHubPageState
    extends ConsumerState<ShellNotificationsHubPage> {
  late String _tab = _initialTab();
  int _lastNonce = kitSettingsRoute.value?.nonce ?? -1;

  static String _initialTab() {
    final active = kitSettingsActiveTab('control_center');
    return switch (active) {
      'rules' || 'notifications' => 'notifications',
      'calendar' => 'calendar',
      'tiles' => 'tiles',
      _ => 'tiles',
    };
  }

  @override
  void initState() {
    super.initState();
    kitSettingsRoute.addListener(_onRouteChanged);
    kitTileRegistry.addListener(_changed);
    kitModules.addListener(_changed);
    kitNotificationDeliveryMode.addListener(_changed);
  }

  @override
  void dispose() {
    kitSettingsRoute.removeListener(_onRouteChanged);
    kitTileRegistry.removeListener(_changed);
    kitModules.removeListener(_changed);
    kitNotificationDeliveryMode.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _onRouteChanged() {
    final route = kitSettingsRoute.value;
    if (route == null ||
        route.pageId != 'control_center' ||
        route.nonce == _lastNonce) {
      return;
    }
    _lastNonce = route.nonce;
    if (!mounted) return;
    setState(() {
      _tab = switch (route.tabId) {
        'rules' || 'notifications' => 'notifications',
        'calendar' => 'calendar',
        _ => 'tiles',
      };
    });
  }

  void _clearHistory() {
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

  void _showControlGallery() {
    final notifier = ref.read(barSettingsProvider.notifier);
    showControlGalleryDialog(
      ref: ref,
      onAdd: (id) {
        final cfg = resolveActiveCcLayoutConfig();
        unawaited(
          notifier.save((s) {
            final cur = readCcControls(s, cfg);
            if (cur.contains(id)) return s;
            return writeCcControls(s, cfg, <String>[...cur, id]);
          }),
        );
      },
      onRemove: (id) {
        final cfg = resolveActiveCcLayoutConfig();
        unawaited(notifier.save((s) => removeCcTile(s, cfg, id)));
      },
      onResize: (id, size) {
        final cfg = resolveActiveCcLayoutConfig();
        unawaited(
          notifier.save(
            (s) => writeCcTileSize(s, cfg, id, TileSize(size.w, size.h)),
          ),
        );
      },
      onCreateCustom: () {
        closeKitDialog(controlGalleryDialogKey);
        _showCustomTileSheet();
      },
      onEditCustom: (id) {
        closeKitDialog(controlGalleryDialogKey);
        _showCustomTileSheet(editingId: id);
      },
      onDeleteCustom: (id) {
        kitModules.remove(id);
        syncKitDeclarativeModules();
        final cfg = resolveActiveCcLayoutConfig();
        unawaited(notifier.save((s) => removeCcTile(s, cfg, id)));
        setState(() {});
      },
    );
  }

  void _showCustomTileSheet({String? editingId}) {
    showCustomCcTileSheet(ref, editingId: editingId);
  }

  void _removeTile(String id) {
    final notifier = ref.read(barSettingsProvider.notifier);
    final cfg = resolveActiveCcLayoutConfig();
    unawaited(notifier.save((s) => removeCcTile(s, cfg, id)));
    setState(() {});
  }

  void _setTileSize(String id, KitTileSize size) {
    final notifier = ref.read(barSettingsProvider.notifier);
    final cfg = resolveActiveCcLayoutConfig();
    unawaited(
      notifier.save(
        (s) => writeCcTileSize(s, cfg, id, TileSize(size.w, size.h)),
      ),
    );
    setState(() {});
  }

  void _resetLayout() {
    final notifier = ref.read(barSettingsProvider.notifier);
    final cfg = resolveActiveCcLayoutConfig();
    unawaited(notifier.save((s) => resetActiveCcLayout(s, cfg)));
    setState(() {});
    shellToastStore.show(
      title: kitIsChinese(context) ? '已恢复默认磁贴布局' : 'Restored Default Tiles',
      body: kitIsChinese(context) ? '控制中心布局' : 'Control Center layout',
      icon: 'square.grid.2x2',
      actionLabel: kitTr(context, 'Undo'),
      onAction: () {
        unawaited(notifier.save((s) => undoActiveCcReset(s, cfg)));
        if (mounted) setState(() {});
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final historyCount = shellNotificationHistory.entries().length;
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final cfg = resolveActiveCcLayoutConfig();
    final tileIds = readCcControls(settings, cfg);
    final sizes = readCcTileSizes(settings, cfg);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsPageTabs(
          activeId: _tab,
          onSelected: (next) => setState(() => _tab = next),
          tabs: <KitSettingsPageTab>[
            KitSettingsPageTab(
              id: 'tiles',
              label: zh ? '控制中心磁贴' : 'Control Tiles',
              icon: Icons.dashboard_customize_outlined,
            ),
            KitSettingsPageTab(
              id: 'notifications',
              label: zh ? '通知与免打扰' : 'Notifications',
              icon: Icons.notifications_active_outlined,
            ),
            KitSettingsPageTab(
              id: 'calendar',
              label: zh ? '日历与提醒' : 'Calendar',
              icon: Icons.calendar_month_outlined,
            ),
          ],
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 160),
            layoutBuilder: (current, previous) => Stack(
              fit: StackFit.expand,
              children: <Widget>[...previous, ?current],
            ),
            child: switch (_tab) {
              'notifications' => _buildNotifications(context, dnd, historyCount),
              'calendar' => _buildCalendar(context),
              _ => _buildTiles(context, settings, cfg, tileIds, sizes),
            },
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Tiles
  // ---------------------------------------------------------------------------

  Widget _buildTiles(
    BuildContext context,
    BarSettings settings,
    ActiveCcLayoutConfig cfg,
    List<String> tileIds,
    Map<String, TileSize> sizes,
  ) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final activeSpecs = <KitTileSpec>[
      for (final id in tileIds)
        if (kitTileRegistry.byId(id) case final spec?) spec,
    ];
    final customCount = activeSpecs.where((s) => s.isCustom).length;

    return KitSettingsScrollView(
      key: const ValueKey<String>('cc-tiles'),
      children: <Widget>[
        const ShellNativeSettingsSections(hubId: 'control_center'),
        KitSettingsAnchor(
          anchorId: 'control_center.tiles',
          child: Padding(
            padding: EdgeInsets.only(bottom: p.sectionGap),
            child: _CcTileSchematic(
              specs: activeSpecs,
              sizes: sizes,
              onTapTile: _showControlGallery,
            ),
          ),
        ),
        KitSettingsSection(
          title: zh ? '控制中心磁贴' : 'Control Center Tiles',
          note: zh
              ? '按顺序从上到下排布；点击尺寸切换，右侧移除。macOS 控制中心外观保持不变。'
              : 'Laid out top to bottom. Tap a size to switch it, or remove on the right. The macOS Control Center appearance stays untouched.',
          trailing: KitSettingsButton(
            label: zh ? '磁贴库' : 'Gallery',
            icon: Icons.add_rounded,
            primary: true,
            onTap: _showControlGallery,
          ),
          children: <Widget>[
            if (activeSpecs.isEmpty)
              KitSettingsRow(
                label: zh ? '还没有任何磁贴' : 'No tiles yet',
                note: zh
                    ? '从磁贴库添加常用开关，或新建自定义磁贴。'
                    : 'Add common controls from the gallery, or create a custom tile.',
                trailing: KitSettingsButton(
                  label: zh ? '打开磁贴库' : 'Open Gallery',
                  onTap: _showControlGallery,
                ),
              )
            else
              for (final spec in activeSpecs)
                _TileRow(
                  spec: spec,
                  current: _currentSize(spec, sizes),
                  onPickSize: (size) => _setTileSize(spec.id, size),
                  onRemove: () => _removeTile(spec.id),
                  onEditCustom: spec.isCustom
                      ? () => _showCustomTileSheet(editingId: spec.id)
                      : null,
                ),
            KitSettingsRow(
              label: zh ? '新建自定义磁贴' : 'Create Custom Tile',
              note: zh
                  ? '选择模板（开关 / 计数器 / 音量滑块）并命名，立即出现在控制中心。'
                  : 'Pick a template (toggle, counter, or slider), name it, and it appears in Control Center.',
              trailing: KitSettingsButton(
                label: zh ? '新建' : 'Create',
                icon: Icons.add_circle_outline_rounded,
                onTap: _showCustomTileSheet,
              ),
            ),
            KitSettingsRow(
              label: zh ? '恢复默认布局' : 'Reset to Default Layout',
              note: canUndoCcReset(cfg.storageKey)
                  ? (zh ? '可随时撤销上一次重置。' : 'The last reset can still be undone.')
                  : (zh
                        ? '恢复内置磁贴顺序与尺寸，保留自定义磁贴定义。'
                        : 'Restore built-in tile order and sizes; custom tile definitions are kept.'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (canUndoCcReset(cfg.storageKey)) ...<Widget>[
                    KitSettingsButton(
                      label: kitTr(context, 'Undo'),
                      icon: Icons.undo_rounded,
                      onTap: () {
                        final notifier = ref.read(barSettingsProvider.notifier);
                        unawaited(
                          notifier.save((s) => undoActiveCcReset(s, cfg)),
                        );
                        setState(() {});
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                  KitSettingsButton(
                    label: zh ? '重置' : 'Reset',
                    icon: Icons.restart_alt_rounded,
                    onTap: _resetLayout,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (customCount > 0)
          KitSettingsSection(
            title: zh ? '自定义磁贴定义' : 'Custom Tile Definitions',
            note: zh
                ? '自定义磁贴由声明式模块描述；删除定义会同时从控制中心移除。'
                : 'Custom tiles are declarative modules. Deleting a definition also removes it from Control Center.',
            children: <Widget>[
              for (final spec in activeSpecs.where((s) => s.isCustom))
                KitSettingsRow(
                  label: spec.title,
                  note: spec.description,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      KitSettingsButton(
                        label: zh ? '编辑' : 'Edit',
                        icon: Icons.edit_outlined,
                        onTap: () => _showCustomTileSheet(editingId: spec.id),
                      ),
                      const SizedBox(width: 8),
                      KitSettingsButton(
                        label: zh ? '删除' : 'Delete',
                        icon: Icons.delete_outline_rounded,
                        danger: true,
                        onTap: () {
                          kitModules.remove(spec.id);
                          syncKitDeclarativeModules();
                          _removeTile(spec.id);
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }

  static KitTileSize _currentSize(
    KitTileSpec spec,
    Map<String, TileSize> sizes,
  ) {
    final saved = sizes['cc.${spec.id}'];
    if (saved != null) return spec.clampSize(saved.w, saved.h);
    return spec.defaultSize;
  }

  // ---------------------------------------------------------------------------
  // Notifications
  // ---------------------------------------------------------------------------

  Widget _buildNotifications(
    BuildContext context,
    bool dnd,
    int historyCount,
  ) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final recent = shellNotificationHistory.entries().take(5).toList();
    final unread = shellNotificationHistory.unreadCount;
    final deliveryMode = kitNotificationDeliveryMode.value;
    final deliveryOptions =
        <({KitNotificationDeliveryMode mode, String zh, String en})>[
          (
            mode: KitNotificationDeliveryMode.topRight,
            zh: '右上角（推荐）',
            en: 'Top-Right (macOS)',
          ),
          (
            mode: KitNotificationDeliveryMode.criticalInIsland,
            zh: '仅紧急进灵动岛',
            en: 'Critical in Island',
          ),
          (
            mode: KitNotificationDeliveryMode.island,
            zh: '全部进灵动岛',
            en: 'Dynamic Island',
          ),
        ];

    return KitSettingsScrollView(
      key: const ValueKey<String>('cc-notifications'),
      children: <Widget>[
        KitSettingsSection(
          title: zh ? '通知弹窗位置' : 'Notification Banner Delivery',
          note: zh
              ? '对齐 macOS 原生体验：普通应用通知默认在屏幕右上角以 Liquid Glass 横幅弹出，顶部灵动岛专注承接媒体、歌词、计时器等实时活动，绝不重复双弹。'
              : 'Aligned with macOS: desktop notifications appear at the top-right in Liquid Glass banners while the Dynamic Island focuses on Live Activities, never double-popping.',
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final opt in deliveryOptions)
                    KitSettingsChip(
                      label: zh ? opt.zh : opt.en,
                      selected: deliveryMode == opt.mode,
                      onTap: () => setKitNotificationDeliveryMode(opt.mode),
                    ),
                ],
              ),
            ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '系统状态提示' : 'System Status Alerts',
          note: zh
              ? '瞬时硬件与连接状态优先在灵动岛轻提示，灵动岛关闭或全屏时自动降级到右上角瞬时胶囊，绝不进入通知历史。'
              : 'Transient hardware and connectivity alerts appear in Dynamic Island when visible, fall back to the top-right capsule when hidden or fullscreen, and never clutter notification history.',
          children: <Widget>[
            ListenableBuilder(
              listenable: shellSystemStatusPrefs,
              builder: (context, _) {
                final sp = shellSystemStatusPrefs.value;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    KitSettingsToggle(
                      label: zh ? '蓝牙设备连接' : 'Bluetooth Connections',
                      value: sp.bluetoothAlerts,
                      onChanged: (v) => shellSystemStatusPrefs.update(
                        sp.copyWith(bluetoothAlerts: v),
                      ),
                    ),
                    KitSettingsToggle(
                      label: zh ? '电源与低电量提醒' : 'Power & Low Battery',
                      value: sp.powerAlerts,
                      onChanged: (v) => shellSystemStatusPrefs.update(
                        sp.copyWith(powerAlerts: v),
                      ),
                    ),
                    KitSettingsToggle(
                      label: zh ? 'Wi-Fi 网络切换' : 'Wi-Fi Switching',
                      value: sp.wifiAlerts,
                      onChanged: (v) => shellSystemStatusPrefs.update(
                        sp.copyWith(wifiAlerts: v),
                      ),
                    ),
                    KitSettingsToggle(
                      label: zh
                          ? '麦克风、勿扰与键盘状态'
                          : 'Microphone, Focus & Lock Keys',
                      value: sp.deviceAndFocusAlerts,
                      onChanged: (v) => shellSystemStatusPrefs.update(
                        sp.copyWith(deviceAndFocusAlerts: v),
                      ),
                    ),
                    KitSettingsToggle(
                      label: zh
                          ? '自动去重外部系统通知（blueman / NetworkManager）'
                          : 'Deduplicate External System Notices',
                      value: sp.externalStatusDedup,
                      onChanged: (v) => shellSystemStatusPrefs.update(
                        sp.copyWith(externalStatusDedup: v),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '免打扰' : 'Do Not Disturb',
          note: zh
              ? '开启后横幅静默进入历史，重要置顶规则仍然生效。'
              : 'While on, banners go quietly to history; pinned rules still surface.',
          children: <Widget>[
            KitSettingsToggle(
              label: kitTr(context, 'Do Not Disturb'),
              value: dnd,
              onChanged: (_) => ref
                  .read(desktopNotificationsProvider.notifier)
                  .toggleDoNotDisturb(),
            ),
            KitSettingsRow(
              label: zh ? '未读通知' : 'Unread Notifications',
              note: zh
                  ? '共 $historyCount 条历史，其中 $unread 条未读。'
                  : '$historyCount in history, $unread unread.',
              trailing: KitSettingsButton(
                label: zh ? '全部标为已读' : 'Mark All Read',
                onTap: unread == 0
                    ? null
                    : () {
                        shellNotificationHistory.markAllRead();
                        setState(() {});
                      },
              ),
            ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '通知历史' : 'Notification History',
          note: zh
              ? '清空后可立即撤销；置顶通知不会被普通清空删除。'
              : 'Clearing is immediately undoable; pinned entries survive a normal clear.',
          trailing: historyCount == 0
              ? null
              : KitSettingsButton(
                  label: kitTr(context, 'Clear All'),
                  onTap: _clearHistory,
                ),
          children: <Widget>[
            if (recent.isEmpty)
              KitSettingsRow(
                label: zh ? '暂无通知记录' : 'No notifications yet',
                note: zh
                    ? '桌面通知出现后会在这里留下可回看的历史。'
                    : 'Desktop notifications leave a reviewable history here.',
                trailing: const SizedBox.shrink(),
              )
            else
              for (final entry in recent)
                KitSettingsRow(
                  label: entry.summary.isEmpty ? entry.appName : entry.summary,
                  note: '${entry.appName} - ${_formatClock(entry.timestampMs)}',
                  leading: Icon(
                    barIconForName(entry.iconName),
                    size: 16,
                    color: p.textSecondary,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      KitSettingsIconButton(
                        icon: entry.pinned
                            ? Icons.push_pin_rounded
                            : Icons.push_pin_outlined,
                        tooltip: entry.pinned
                            ? (zh ? '取消置顶' : 'Unpin')
                            : (zh ? '置顶' : 'Pin'),
                        highlighted: entry.pinned,
                        onTap: () {
                          shellNotificationHistory.togglePin(entry.id);
                          setState(() {});
                        },
                      ),
                      KitSettingsIconButton(
                        icon: Icons.close_rounded,
                        tooltip: zh ? '删除' : 'Delete',
                        onTap: () {
                          shellNotificationHistory.remove(entry.id);
                          setState(() {});
                        },
                      ),
                    ],
                  ),
                ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '过滤规则' : 'Filter Rules',
          note: zh
              ? '按应用名或关键词静音、置顶或仅记录；规则立即生效。'
              : 'Mute, pin, or only record by app name or keyword; rules apply immediately.',
          children: <Widget>[
            ShellNotificationRulesPane(
              onStoreChanged: () {
                if (mounted) setState(() {});
              },
            ),
          ],
        ),
      ],
    );
  }

  static String _formatClock(int timestampMs) {
    final t = DateTime.fromMillisecondsSinceEpoch(timestampMs);
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  // ---------------------------------------------------------------------------
  // Calendar
  // ---------------------------------------------------------------------------

  Widget _buildCalendar(BuildContext context) {
    return KitSettingsScrollView(
      key: const ValueKey<String>('cc-calendar'),
      children: <Widget>[
        CalendarSubscriptionsPane(
          showBack: false,
          onClose: () => setState(() => _tab = 'tiles'),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Tile schematic + rows
// -----------------------------------------------------------------------------

class _CcTileSchematic extends StatelessWidget {
  const _CcTileSchematic({
    required this.specs,
    required this.sizes,
    required this.onTapTile,
  });

  final List<KitTileSpec> specs;
  final Map<String, TileSize> sizes;
  final VoidCallback onTapTile;

  /// Bin-packs tiles into a true 4-column Control Center grid matching the
  /// actual runtime Control Center proportions (2x1, 2x2, 1x1, 4x1).
  static ({
    List<({KitTileSpec spec, KitTileSize size, int col, int row, int w, int h})>
    placed,
    int totalRows,
  })
  _packFourColumns(
    List<KitTileSpec> specs,
    Map<String, TileSize> sizes,
  ) {
    const cols = 4;
    final occupied = <List<bool>>[];
    bool fits(int col, int row, int w, int h) {
      if (col + w > cols) return false;
      for (var r = row; r < row + h; r++) {
        if (r >= occupied.length) continue;
        for (var c = col; c < col + w; c++) {
          if (occupied[r][c]) return false;
        }
      }
      return true;
    }

    void mark(int col, int row, int w, int h) {
      while (occupied.length < row + h) {
        occupied.add(List<bool>.filled(cols, false));
      }
      for (var r = row; r < row + h; r++) {
        for (var c = col; c < col + w; c++) {
          occupied[r][c] = true;
        }
      }
    }

    final placed =
        <({KitTileSpec spec, KitTileSize size, int col, int row, int w, int h})>[];
    for (final spec in specs) {
      final sz = _currentSize(spec, sizes);
      final w = sz.w.clamp(1, cols);
      final h = sz.h.clamp(1, 2);
      var placedOne = false;
      for (var row = 0; !placedOne && row < 64; row++) {
        for (var col = 0; col <= cols - w; col++) {
          if (fits(col, row, w, h)) {
            mark(col, row, w, h);
            placed.add((spec: spec, size: sz, col: col, row: row, w: w, h: h));
            placedOne = true;
            break;
          }
        }
      }
    }
    return (placed: placed, totalRows: occupied.length);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final p = KitSettingsThemePalette.of(context);
    final zh = kitIsChinese(context);
    final layout = _packFourColumns(specs, sizes);
    const gap = 8.0;
    const cellH = 38.0;
    const maxPreviewW = 296.0;

    return Pressable(
      onTap: onTapTile,
      scale: 0.995,
      wash: true,
      shape: BorderRadius.circular(p.cardRadius),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: BoxDecoration(
          color: p.cardBg,
          borderRadius: BorderRadius.circular(p.cardRadius),
          border: Border.all(color: p.hairline, width: 0.9),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.dashboard_customize_outlined,
                  size: 14,
                  color: p.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    zh ? '控制中心实况示意（4 列网格）' : 'Live Control Center Preview (4-Column Grid)',
                    style: KitSettingsType.caption(
                      context,
                      color: p.textSecondary,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  zh ? '点击管理' : 'Tap to manage',
                  style: KitSettingsType.caption(
                    context,
                    color: p.textTertiary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: maxPreviewW,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: dark
                        ? const <Color>[Color(0xff1b202b), Color(0xff141820)]
                        : const <Color>[Color(0xffeceff5), Color(0xffe4e8f0)],
                  ),
                  borderRadius: BorderRadius.circular(style.corner(18)),
                  border: Border.all(color: p.hairline, width: 0.9),
                ),
                child: specs.isEmpty
                    ? SizedBox(
                        height: 44,
                        child: Center(
                          child: Text(
                            zh ? '还没有磁贴，点击这里从磁贴库添加' : 'No tiles yet. Tap to add some.',
                            style: KitSettingsType.caption(
                              context,
                              color: p.textTertiary,
                            ),
                          ),
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final cellW = (constraints.maxWidth - gap * 3) / 4;
                          final totalH =
                              layout.totalRows * cellH +
                              (layout.totalRows > 1
                                  ? (layout.totalRows - 1) * gap
                                  : 0.0);
                          return SizedBox(
                            height: totalH,
                            child: Stack(
                              children: <Widget>[
                                for (final item in layout.placed)
                                  Positioned(
                                    left: item.col * (cellW + gap),
                                    top: item.row * (cellH + gap),
                                    width: item.w * cellW + (item.w - 1) * gap,
                                    height: item.h * cellH + (item.h - 1) * gap,
                                    child: _SchematicTile(
                                      spec: item.spec,
                                      size: item.size,
                                      width:
                                          item.w * cellW + (item.w - 1) * gap,
                                      height:
                                          item.h * cellH + (item.h - 1) * gap,
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static KitTileSize _currentSize(
    KitTileSpec spec,
    Map<String, TileSize> sizes,
  ) {
    final saved = sizes['cc.${spec.id}'];
    if (saved != null) return spec.clampSize(saved.w, saved.h);
    return spec.defaultSize;
  }
}

class _SchematicTile extends StatelessWidget {
  const _SchematicTile({
    required this.spec,
    required this.size,
    required this.width,
    required this.height,
  });

  final KitTileSpec spec;
  final KitTileSize size;
  final double width;
  final double height;

  /// Tint per built-in tile, matching how macOS colours the equivalent
  /// Control Center modules.
  static const Map<String, Color> _tints = <String, Color>{
    'wifi': Color(0xff0a84ff),
    'bluetooth': Color(0xff0a84ff),
    'vpn': Color(0xff0a84ff),
    'media': Color(0xffff2d55),
    'focus': Color(0xff5e5ce6),
    'dark': Color(0xff5e5ce6),
    'caffeine': Color(0xffff9f0a),
    'night': Color(0xffff9f0a),
    'power': Color(0xffff9f0a),
    'session': Color(0xffff9f0a),
    'timer': Color(0xffff9f0a),
    'recording': Color(0xffff453a),
    'colorpicker': Color(0xffbf5af2),
    'wallpaper': Color(0xff63d0df),
    'clipboard': Color(0xff0a84ff),
    'screenshot': Color(0xff8e8e93),
    'rotateLock': Color(0xff8e8e93),
    'input': Color(0xff8e8e93),
    'lock': Color(0xff8e8e93),
    'search': Color(0xff8e8e93),
    'settings': Color(0xff8e8e93),
    'display': Color(0xff0a84ff),
    'desktop': Color(0xff0a84ff),
    'weather': Color(0xff0a84ff),
    'sound': Color(0xff30d158),
    'battery': Color(0xff30d158),
    'powermode': Color(0xff30d158),
    'vitals': Color(0xff30d158),
  };

  @override
  Widget build(BuildContext context) {
    final p = KitSettingsThemePalette.of(context);
    final dark = p.isDark;
    final tint = _tints[spec.id] ?? const Color(0xff30d158);
    final icon = barIconForName(
      spec.iconName,
      fallback: Icons.grid_view_rounded,
    );
    final isSlider = spec.id == 'display' || spec.id == 'sound' || spec.id == 'kbdBacklight';
    final isCompactCircle = size == KitTileSize.s1x1;
    final isTall = size == KitTileSize.s2x2 || size == KitTileSize.s4x2;
    final showLabel = size != KitTileSize.s1x1;
    final label = spec.isCustom ? spec.title : kitTr(context, spec.title);
    final cardColor = dark
        ? const Color(0xFF282D38)
        : const Color(0xF5FFFFFF);

    return Container(
      width: width,
      height: height,
      padding: EdgeInsets.symmetric(
        horizontal: isCompactCircle ? 0 : 9,
        vertical: isTall ? 8 : 5,
      ),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(isCompactCircle ? 19 : 12),
        border: Border.all(
          color: dark ? const Color(0x22FFFFFF) : const Color(0x16000000),
          width: 0.7,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Color(dark ? 0x33000000 : 0x10000000),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: isSlider
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(icon, size: 11, color: tint),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: p.textPrimary,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    height: 5,
                    color: dark
                        ? const Color(0x24FFFFFF)
                        : const Color(0x1A000000),
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: spec.id == 'display' ? 0.68 : 0.56,
                      child: Container(color: tint.withValues(alpha: 0.85)),
                    ),
                  ),
                ),
              ],
            )
          : isTall
          ? Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Icon(icon, size: 13, color: tint),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                    decoration: TextDecoration.none,
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: <Widget>[
                    Icon(Icons.fast_rewind_rounded, size: 11, color: p.textTertiary),
                    Icon(Icons.play_arrow_rounded, size: 13, color: p.textSecondary),
                    Icon(Icons.fast_forward_rounded, size: 11, color: p.textTertiary),
                  ],
                ),
              ],
            )
          : Row(
              mainAxisAlignment: isCompactCircle
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 12, color: tint),
                ),
                if (showLabel) ...<Widget>[
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _TileRow extends StatelessWidget {
  const _TileRow({
    required this.spec,
    required this.current,
    required this.onPickSize,
    required this.onRemove,
    this.onEditCustom,
  });

  final KitTileSpec spec;
  final KitTileSize current;
  final ValueChanged<KitTileSize> onPickSize;
  final VoidCallback onRemove;
  final VoidCallback? onEditCustom;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final label = spec.isCustom ? spec.title : kitTr(context, spec.title);
    return KitSettingsRow(
      label: label,
      note: spec.isCustom
          ? (zh ? '自定义磁贴' : 'Custom tile')
          : context.tr(spec.description),
      leading: Icon(
        barIconForName(
          spec.iconName,
          fallback: Icons.grid_view_rounded,
        ),
        size: 16,
        color: p.textSecondary,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final size in spec.supportedSizes)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: _SizeChip(
                label: size.gridLabel,
                selected: size == current,
                onTap: () => onPickSize(size),
              ),
            ),
          if (onEditCustom != null) ...<Widget>[
            const SizedBox(width: 6),
            KitSettingsIconButton(
              icon: Icons.edit_outlined,
              tooltip: zh ? '编辑磁贴' : 'Edit tile',
              onTap: onEditCustom!,
            ),
          ],
          const SizedBox(width: 4),
          KitSettingsIconButton(
            icon: Icons.close_rounded,
            tooltip: zh ? '从控制中心移除' : 'Remove from Control Center',
            onTap: onRemove,
          ),
        ],
      ),
    );
  }
}

class _SizeChip extends StatelessWidget {
  const _SizeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final p = KitSettingsThemePalette.of(context);
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: BorderRadius.circular(style.corner(6)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: selected ? p.accent : p.cardElevatedBg,
          borderRadius: BorderRadius.circular(style.corner(6)),
          border: Border.all(
            color: selected ? p.accent : p.hairline,
            width: 0.75,
          ),
        ),
        child: Text(
          label,
          style: KitSettingsType.caption(
            context,
            color: selected ? p.onAccent : theme.colors.textSecondary,
          ).copyWith(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Custom tile sheet
// -----------------------------------------------------------------------------

class CustomTileDraft {
  const CustomTileDraft({
    required this.name,
    required this.blueprint,
    required this.size,
  });

  final String name;
  final KitModSpec blueprint;
  final KitTileSize size;
}

class CustomTileSheet extends StatefulWidget {
  const CustomTileSheet({
    required this.initial,
    required this.onSave,
    required this.onCancel,
    super.key,
  });

  final KitModSpec? initial;
  final ValueChanged<CustomTileDraft> onSave;
  final VoidCallback onCancel;

  @override
  State<CustomTileSheet> createState() => _CustomTileSheetState();
}

class _CustomTileSheetState extends State<CustomTileSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial?.name ?? '',
  );
  late KitModSpec _blueprint = _blueprintFor(widget.initial) ?? _blueprints.first;
  late KitTileSize _size = widget.initial?.tileSize ?? _blueprint.tileSize;

  static final List<KitModSpec> _blueprints = <KitModSpec>[
    KitModBlueprints.ccToggle,
    KitModBlueprints.quickCounter,
    KitModBlueprints.ccSlider,
  ];

  static KitModSpec? _blueprintFor(KitModSpec? spec) {
    if (spec == null) return null;
    for (final b in _blueprints) {
      if (b.id == spec.id) return b;
    }
    // Match a previously created module back to the template it came from by
    // comparing the root tree's shape.
    for (final b in _blueprints) {
      if (b.root.kind == spec.root.kind &&
          b.root.children.length == spec.root.children.length &&
          b.tileSize == spec.tileSize) {
        return b;
      }
    }
    return null;
  }

  static String _blueprintLabel(KitModSpec spec, bool zh) {
    final isZh = zh;
    return switch (spec.id) {
      'blueprint.cc_toggle' => isZh ? '开关磁贴' : 'Toggle Tile',
      'blueprint.quick_counter' => isZh ? '计数器' : 'Counter',
      'blueprint.cc_slider' => isZh ? '音量滑块' : 'Slider',
      _ => spec.name,
    };
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final editing = widget.initial != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  editing
                      ? (zh ? '编辑自定义磁贴' : 'Edit Custom Tile')
                      : (zh ? '新建自定义磁贴' : 'New Custom Tile'),
                  style: KitSettingsType.pageTitle(context).copyWith(
                    fontSize: 15,
                  ),
                ),
              ),
              KitSettingsIconButton(
                icon: Icons.close_rounded,
                tooltip: zh ? '关闭' : 'Close',
                onTap: widget.onCancel,
              ),
            ],
          ),
          const SizedBox(height: 12),
          KitTextField(
            controller: _name,
            autofocus: true,
            hintText: zh ? '磁贴名称' : 'Tile name',
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 12),
          Text(
            zh ? '模板' : 'Template',
            style: KitSettingsType.caption(
              context,
              color: p.textSecondary,
            ).copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final blueprint in _blueprints)
                _SizeChip(
                  label: _blueprintLabel(blueprint, zh),
                  selected: blueprint.id == _blueprint.id,
                  onTap: editing
                      ? () {}
                      : () => setState(() {
                          _blueprint = blueprint;
                          _size = blueprint.tileSize;
                        }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            zh ? '默认尺寸' : 'Default Size',
            style: KitSettingsType.caption(
              context,
              color: p.textSecondary,
            ).copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final size in KitTileSize.values)
                _SizeChip(
                  label: size.gridLabel,
                  selected: size == _size,
                  onTap: () => setState(() => _size = size),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              KitSettingsButton(
                label: zh ? '取消' : 'Cancel',
                onTap: widget.onCancel,
              ),
              const SizedBox(width: 8),
              KitSettingsButton(
                label: editing ? (zh ? '保存' : 'Save') : (zh ? '创建' : 'Create'),
                primary: true,
                onTap: _save,
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _save() {
    widget.onSave(
      CustomTileDraft(
        name: _name.text,
        blueprint: _blueprint,
        size: _size,
      ),
    );
  }
}
