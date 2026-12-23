import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_icons.dart' show BarGlyph, BarIcons, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_layer.dart' show closeKitPanel;
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show desktopNotificationsProvider, upowerProvider;
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions;
import 'package:denial_services/lyric_service.dart'
    show LyricSnapshot, shellLyricService;
import 'package:denial_services/media_art.dart' show mediaArtImageProvider;
import 'package:denial_services/system_telemetry.dart'
    show systemTelemetryProvider;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_services/shell_pack_helpers.dart'
    show WeatherSummary, cachedWeatherSummary, fetchWeatherSummary;
import 'dux_cc_primitives.dart';
import 'dux_dash_wellbeing.dart';
import 'dux_notifications.dart';
import 'dux_theme.dart';

/// 1:1 source translation of `refs/topbar-refs/dux-shell/quickshell/Modules/DDash/`
/// (`DDashPopout.qml`, `DashTabHost.qml`, `OverviewTab.qml`, `MediaPlayerTab.qml`,
/// `NotificationsTab.qml`, `WeatherTab.qml`, `WallpaperTab.qml`).
///
/// Triggered by clicking the centered Clock pill in `DuxBarSurface`.
class DuxDashPanel extends ConsumerStatefulWidget {
  const DuxDashPanel({
    required this.services,
    this.initialTab = 0,
    super.key,
  });

  final ShellServices services;
  final int initialTab;

  @override
  ConsumerState<DuxDashPanel> createState() => _DuxDashPanelState();
}

class _DuxDashPanelState extends ConsumerState<DuxDashPanel> {
  final FocusNode _focusNode = FocusNode();
  late int _tab = widget.initialTab;
  late int _prevTab = widget.initialTab;
  bool _editOverview = false;
  late Set<String> _hiddenCards = _readHiddenCards();
  late DateTime _now = DateTime.now();
  late DateTime _calendarMonth = DateTime(DateTime.now().year, DateTime.now().month);
  String? _selectedDayKey;
  final TextEditingController _eventInputCtrl = TextEditingController();
  final FocusNode _eventInputFocus = FocusNode();
  Timer? _clockTimer;
  WeatherSummary? _weather = cachedWeatherSummary;
  bool _weatherLoading = false;

  Set<String> _readHiddenCards() {
    final raw = kitStore.read()['duxDashHiddenCards'];
    if (raw is List) {
      return <String>{
        for (final item in raw)
          if (item is String) item,
      };
    }
    return <String>{};
  }

  void _toggleOverviewCard(String id) {
    setState(() {
      if (_hiddenCards.contains(id)) {
        _hiddenCards.remove(id);
      } else {
        _hiddenCards.add(id);
      }
      kitStore.put('duxDashHiddenCards', _hiddenCards.toList());
    });
  }

  void _selectTab(int next) {
    if (next == _tab) return;
    setState(() {
      _prevTab = _tab;
      _tab = next;
    });
  }

  Map<String, List<String>> _readCalendarEvents() {
    final raw = kitStore.read()['duxCalendarEvents'];
    final out = <String, List<String>>{};
    if (raw is Map) {
      for (final e in raw.entries) {
        if (e.key is String && e.value is List) {
          out[e.key as String] = <String>[
            for (final item in e.value as List)
              if (item is String && item.trim().isNotEmpty) item.trim(),
          ];
        }
      }
    }
    return out;
  }

  void _addCalendarEvent(String dayKey, String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final all = _readCalendarEvents();
    all.putIfAbsent(dayKey, () => <String>[]).add(trimmed);
    kitStore.put('duxCalendarEvents', all);
    _eventInputCtrl.clear();
    setState(() {});
  }

  void _removeCalendarEvent(String dayKey, int idx) {
    final all = _readCalendarEvents();
    final list = all[dayKey];
    if (list == null || idx < 0 || idx >= list.length) return;
    list.removeAt(idx);
    if (list.isEmpty) all.remove(dayKey);
    kitStore.put('duxCalendarEvents', all);
    setState(() {});
  }

  @override
  void didUpdateWidget(covariant DuxDashPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Requested tabs arrive as surface local state when the clock or the
    // weather pill opens DDash, so follow the new tab without a restart.
    if (widget.initialTab != oldWidget.initialTab &&
        widget.initialTab != _tab) {
      _prevTab = _tab;
      _tab = widget.initialTab;
    }
  }

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    if (_weather == null) {
      unawaited(_refreshWeather());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _eventInputCtrl.dispose();
    _eventInputFocus.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _refreshWeather({bool force = false}) async {
    if (_weatherLoading) return;
    setState(() => _weatherLoading = true);
    final res = await fetchWeatherSummary(force: force);
    if (mounted) {
      setState(() {
        if (res != null) _weather = res;
        _weatherLoading = false;
      });
    }
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      closeKitPanel();
      return KeyEventResult.handled;
    }
    const digits = <LogicalKeyboardKey>[
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
    ];
    final digit = digits.indexOf(key);
    if (digit >= 0) {
      _selectTab(digit);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab) {
      _selectTab((_tab + 1) % 6);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final tabDir = _tab >= _prevTab ? 1.0 : -1.0;
    final tabs = <(String, IconData)>[
      (zh ? '概览' : 'Overview', KitIcons.squareGrid),
      (zh ? '媒体' : 'Media', BarIcons.playFill),
      (zh ? '通知' : 'Notifications', BarIcons.bell),
      (zh ? '天气' : 'Weather', KitIcons.cloudSunFill),
      (zh ? '壁纸' : 'Wallpaper', KitIcons.paintbrushFill),
      (zh ? '时长' : 'Wellbeing', KitIcons.clock),
    ];

    return Focus(
      focusNode: _focusNode,
      onKeyEvent: _handleKey,
      child: DuxPopoutSurface(
        radius: 22,
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // DashTabHost pastel pill bar
            Row(
              children: <Widget>[
                for (var i = 0; i < tabs.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: _tab == i,
                      label: tabs[i].$1,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _selectTab(i),
                        child: AnimatedContainer(
                          duration: DuxBarMetrics.fastSpatial,
                          curve: DuxBarMetrics.fastSpatialCurve,
                          height: 34,
                          decoration: BoxDecoration(
                            color: _tab == i ? c.primary : c.popoutCardBg,
                            borderRadius: BorderRadius.circular(17),
                            border: Border.all(
                              color: _tab == i ? c.primary : c.popoutBorder,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              BarGlyph(
                                tabs[i].$2,
                                size: 13.5,
                                color: _tab == i ? c.onPrimary : c.textMuted,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                tabs[i].$1,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _tab == i ? c.onPrimary : c.text,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                if (_tab == 0) ...<Widget>[
                  const SizedBox(width: 6),
                  Semantics(
                    button: true,
                    selected: _editOverview,
                    label: zh ? '编辑卡片' : 'Edit Cards',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _editOverview = !_editOverview),
                      child: AnimatedContainer(
                        duration: DuxBarMetrics.fastSpatial,
                        height: 34,
                        width: 34,
                        decoration: BoxDecoration(
                          color: _editOverview ? c.primary : c.popoutCardBg,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _editOverview ? c.primary : c.popoutBorder,
                          ),
                        ),
                        child: Center(
                          child: BarGlyph(
                            KitIcons.sliderHorizontal3,
                            size: 13.5,
                            color: _editOverview ? c.onPrimary : c.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: DuxBarMetrics.defaultSpatialCurve,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: DuxBarMetrics.defaultSpatialCurve,
                switchOutCurve: Curves.easeOutCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: Offset(tabDir * 0.05, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(
                  key: ValueKey<int>(_tab),
                  child: switch (_tab) {
                    0 => _buildOverviewTab(context, c, zh),
                    1 => _DuxDashMediaTab(services: widget.services),
                    2 => const DuxNotificationCenterPanel(embedded: true),
                    3 => _DuxDashWeatherTab(
                      weather: _weather,
                      loading: _weatherLoading,
                      onRefresh: () => unawaited(_refreshWeather(force: true)),
                    ),
                    4 => const _DuxDashWallpaperTab(),
                    _ => const DuxWellbeingTab(),
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Tab 0: OverviewTab.qml (Bento Grid) ───────────────────────────────────

  Widget _buildOverviewTab(BuildContext context, DuxThemeColors c, bool zh) {
    final telemetry = ref.watch(systemTelemetryProvider);
    final cpuSeries = ref.watch(widget.services.cpu);
    final bat = ref.watch(widget.services.battery);
    final plugged = ref.watch(
      upowerProvider.select((s) => s.snapshot?.onBattery == false),
    );
    final playback = ref.watch(widget.services.media).value;
    final commands = ref.watch(widget.services.mediaCommands);
    final unread = ref.watch(
      desktopNotificationsProvider.select((s) => s.unreadCount),
    );

    final cpuRatio = telemetry.cpuUsage ?? cpuSeries.current ?? 0.0;
    final cpuPct = (cpuRatio * 100).round().clamp(0, 100);
    final ramPct = telemetry.memory.ramTotalBytes > 0
        ? (telemetry.memory.ramUsageRatio * 100).round().clamp(0, 100)
        : 0;
    final rootDisk = telemetry.disks.where((d) => d.mountPoint == '/').firstOrNull ??
        telemetry.disks.firstOrNull;
    final diskPct = rootDisk?.usedPercent ?? 0;
    final rxK = telemetry.totalRxBytesPerSec / 1024;
    final txK = telemetry.totalTxBytesPerSec / 1024;
    String fmtRate(double kb) => kb >= 1024
        ? '${(kb / 1024).toStringAsFixed(1)} MB/s'
        : '${kb.toStringAsFixed(0)} KB/s';
    final batPct = bat.capacity ?? 0;
    final showClock = !_hiddenCards.contains('clock');
    final showSysmon = !_hiddenCards.contains('sysmon');
    final showWeather = !_hiddenCards.contains('weather');
    final showNotes = !_hiddenCards.contains('notifications');
    final showCalendar = !_hiddenCards.contains('calendar');
    final showMedia = !_hiddenCards.contains('media');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DuxDashOverviewEditBar(
          visible: _editOverview,
          hiddenCards: _hiddenCards,
          onToggleCard: _toggleOverviewCard,
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Left column: ClockCard + SystemMonitorCard + WeatherOverviewCard
            if (showClock || showSysmon || showWeather || showNotes)
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (showClock) ...<Widget>[
                      _bentoCard(
                        c,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '${_now.hour.toString().padLeft(2, '0')}:'
                              '${_now.minute.toString().padLeft(2, '0')}:'
                              '${_now.second.toString().padLeft(2, '0')}',
                              style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w700,
                                color: c.text,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                                decoration: TextDecoration.none,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              zh
                                  ? '${_now.year}年${_now.month}月${_now.day}日'
                                  : '${_now.year}-${_now.month.toString().padLeft(2, '0')}-${_now.day.toString().padLeft(2, '0')}',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: c.primary,
                                fontWeight: FontWeight.w500,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (showSysmon || showWeather || showNotes)
                        const SizedBox(height: 10),
                    ],
                    if (showSysmon) ...<Widget>[
                      _bentoCard(
                        c,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Text(
                              zh ? '系统状态' : 'System Monitor',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: c.textMuted,
                                decoration: TextDecoration.none,
                              ),
                            ),
                            const SizedBox(height: 10),
                            _metricRow(c, 'CPU', cpuPct, cpuPct >= 80 ? c.danger : c.primary),
                            const SizedBox(height: 8),
                            _metricRow(c, 'RAM', ramPct, ramPct >= 80 ? c.warning : c.primary),
                            const SizedBox(height: 8),
                            _metricRow(
                              c,
                              zh ? '磁盘 (/)' : 'Disk (/)',
                              diskPct,
                              diskPct >= 90 ? c.danger : (diskPct >= 75 ? c.warning : c.primary),
                            ),
                            const SizedBox(height: 8),
                            _metricRow(
                              c,
                              zh ? (plugged ? '电池 (充电)' : '电池') : 'Battery',
                              batPct,
                              batPct <= 20 ? c.danger : c.success,
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: <Widget>[
                                Text(
                                  zh ? '网络' : 'Net',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: c.text,
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '↓ ${fmtRate(rxK)}   ↑ ${fmtRate(txK)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: c.textMuted,
                                    fontFeatures: const <FontFeature>[
                                      FontFeature.tabularFigures(),
                                    ],
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (showWeather || showNotes) const SizedBox(height: 10),
                    ],
                    if (showWeather || showNotes)
                      Row(
                        children: <Widget>[
                          if (showWeather)
                            Expanded(
                              child: GestureDetector(
                                onTap: () => _selectTab(3),
                                child: _bentoCard(
                                  c,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Row(
                                        children: <Widget>[
                                          BarGlyph(
                                            _weather?.icon ?? KitIcons.cloudSunFill,
                                            size: 16,
                                            color: c.primary,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            _weather != null
                                                ? '${_weather!.tempC}°C'
                                                : '--°C',
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                              color: c.text,
                                              decoration: TextDecoration.none,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        _weather?.condition ??
                                            (zh ? '点击查看天气' : 'Weather'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: c.textMuted,
                                          decoration: TextDecoration.none,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          if (showWeather && showNotes) const SizedBox(width: 8),
                          if (showNotes)
                            Expanded(
                              child: GestureDetector(
                                onTap: () => _selectTab(2),
                                child: _bentoCard(
                                  c,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Row(
                                        children: <Widget>[
                                          BarGlyph(BarIcons.bell, size: 15, color: c.primary),
                                          const SizedBox(width: 6),
                                          Text(
                                            '$unread',
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                              color: c.text,
                                              decoration: TextDecoration.none,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        zh ? '未读通知' : 'Unread',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: c.textMuted,
                                          decoration: TextDecoration.none,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            if ((showClock || showSysmon || showWeather || showNotes) &&
                (showCalendar || showMedia))
              const SizedBox(width: 10),
            // Right column: CalendarOverviewCard + MediaOverviewCard
            if (showCalendar || showMedia)
              Expanded(
                flex: 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (showCalendar) ...<Widget>[
                      _bentoCard(c, child: _buildCalendarCard(c, zh)),
                      if (showMedia) const SizedBox(height: 10),
                    ],
                    if (showMedia)
                      _bentoCard(
                        c,
                        child: Row(
                          children: <Widget>[
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: c.primary.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Center(
                                child: BarGlyph(
                                  playback?.playing == true
                                      ? BarIcons.pauseFill
                                      : BarIcons.playFill,
                                  size: 16,
                                  color: c.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    playback?.title.isNotEmpty == true
                                        ? playback!.title
                                        : (zh ? '暂无媒体播放' : 'Nothing playing'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: c.text,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                  if (playback?.artistLabel.isNotEmpty == true)
                                    Text(
                                      playback!.artistLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: c.textMuted,
                                        decoration: TextDecoration.none,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            GestureDetector(
                              onTap: commands.previous,
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: BarGlyph(
                                  BarIcons.backwardFill,
                                  size: 13,
                                  color: c.textMuted,
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: commands.playPause,
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: BarGlyph(
                                  playback?.playing == true
                                      ? BarIcons.pauseFill
                                      : BarIcons.playFill,
                                  size: 15,
                                  color: c.primary,
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: commands.next,
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: BarGlyph(
                                  BarIcons.forwardFill,
                                  size: 13,
                                  color: c.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildCalendarCard(DuxThemeColors c, bool zh) {
    final year = _calendarMonth.year;
    final month = _calendarMonth.month;
    final firstWeekday = DateTime(year, month, 1).weekday; // 1=Mon .. 7=Sun
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final leadingBlanks = firstWeekday - 1;
    final cells = <int?>[
      for (var i = 0; i < leadingBlanks; i++) null,
      for (var d = 1; d <= daysInMonth; d++) d,
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    final weekdays = zh
        ? const ['一', '二', '三', '四', '五', '六', '日']
        : const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              zh ? '$year年$month月' : '$year-${month.toString().padLeft(2, '0')}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: c.text,
                decoration: TextDecoration.none,
              ),
            ),
            const Spacer(),
            GestureDetector(
              onTap: () => setState(
                () => _calendarMonth = DateTime(_now.year, _now.month),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  zh ? '今天' : 'Today',
                  style: TextStyle(
                    fontSize: 11,
                    color: c.primary,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
            GestureDetector(
              onTap: () => setState(
                () => _calendarMonth = DateTime(year, month - 1),
              ),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: BarGlyph(KitIcons.chevronLeft, size: 11, color: c.text),
              ),
            ),
            GestureDetector(
              onTap: () => setState(
                () => _calendarMonth = DateTime(year, month + 1),
              ),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: BarGlyph(KitIcons.chevronRight, size: 11, color: c.text),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            for (final w in weekdays)
              Expanded(
                child: Center(
                  child: Text(
                    w,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: c.textMuted,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var r = 0; r < cells.length; r += 7)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              children: <Widget>[
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: () {
                      final day = cells[r + i];
                      if (day == null) return const SizedBox(height: 24);
                      final dayKey =
                          '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
                      final events = _readCalendarEvents();
                      final hasEvents = (events[dayKey] ?? const []).isNotEmpty;
                      final isToday =
                          year == _now.year &&
                          month == _now.month &&
                          day == _now.day;
                      final isSelected = _selectedDayKey == dayKey;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(
                          () => _selectedDayKey = isSelected ? null : dayKey,
                        ),
                        child: Container(
                          height: 24,
                          alignment: Alignment.center,
                          decoration: isToday
                              ? BoxDecoration(
                                  color: c.primary,
                                  shape: BoxShape.circle,
                                )
                              : isSelected
                              ? BoxDecoration(
                                  color: c.primary.withValues(alpha: 0.25),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: c.primary),
                                )
                              : null,
                          child: Stack(
                            alignment: Alignment.center,
                            children: <Widget>[
                              Text(
                                '$day',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: isToday || isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: isToday ? c.onPrimary : c.text,
                                  fontFeatures: const <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                  decoration: TextDecoration.none,
                                ),
                              ),
                              if (hasEvents && !isToday)
                                Positioned(
                                  bottom: 1,
                                  child: Container(
                                    width: 3.5,
                                    height: 3.5,
                                    decoration: BoxDecoration(
                                      color: c.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    }(),
                  ),
              ],
            ),
          ),
        if (_selectedDayKey != null) ...<Widget>[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: c.popoutBg.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.popoutBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  zh ? '$_selectedDayKey 日程' : 'Events $_selectedDayKey',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: c.primary,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 4),
                for (final entry
                    in (_readCalendarEvents()[_selectedDayKey!] ?? const <String>[])
                        .asMap()
                        .entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            entry.value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: c.text,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => _removeCalendarEvent(
                            _selectedDayKey!,
                            entry.key,
                          ),
                          child: BarGlyph(
                            KitIcons.xmark,
                            size: 10,
                            color: c.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Container(
                        height: 24,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: c.popoutCardBg,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: c.popoutBorder),
                        ),
                        alignment: Alignment.centerLeft,
                        child: EditableText(
                          controller: _eventInputCtrl,
                          focusNode: _eventInputFocus,
                          style: TextStyle(fontSize: 11, color: c.text),
                          cursorColor: c.primary,
                          backgroundCursorColor: c.textMuted,
                          onSubmitted: (v) =>
                              _addCalendarEvent(_selectedDayKey!, v),
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    GestureDetector(
                      onTap: () => _addCalendarEvent(
                        _selectedDayKey!,
                        _eventInputCtrl.text,
                      ),
                      child: Container(
                        height: 24,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.primary,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '+',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: c.onPrimary,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _bentoCard(DuxThemeColors c, {required Widget child}) =>
      _duxBentoCard(c, child: child);

  Widget _metricRow(DuxThemeColors c, String label, int pct, Color fill) {
    final clamped = pct.clamp(0, 100);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: c.text,
                decoration: TextDecoration.none,
              ),
            ),
            const Spacer(),
            Text(
              '$clamped%',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: c.text,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Container(
          height: 6,
          decoration: BoxDecoration(
            color: c.text.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(3),
          ),
          clipBehavior: Clip.antiAlias,
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: clamped / 100.0,
            child: Container(color: fill),
          ),
        ),
      ],
    );
  }
}

Widget _duxBentoCard(DuxThemeColors c, {required Widget child}) {
  return Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: c.popoutCardBg,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: c.popoutBorder),
    ),
    child: child,
  );
}

// ── Tab 1: MediaPlayerTab.qml ───────────────────────────────────────────────

class _DuxDashMediaTab extends ConsumerStatefulWidget {
  const _DuxDashMediaTab({required this.services});

  final ShellServices services;

  @override
  ConsumerState<_DuxDashMediaTab> createState() => _DuxDashMediaTabState();
}

class _DuxDashMediaTabState extends ConsumerState<_DuxDashMediaTab> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String _fmtDur(Duration d) {
    final totalSec = d.inSeconds < 0 ? 0 : d.inSeconds;
    final m = totalSec ~/ 60;
    final s = totalSec % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final playback = ref.watch(widget.services.media).value;
    final commands = ref.watch(widget.services.mediaCommands);
    final vol = ref.watch(widget.services.volume);
    final artProvider = (playback != null && playback.artUrl.isNotEmpty)
        ? mediaArtImageProvider(playback.artUrl)
        : null;
    final length = playback?.length ?? Duration.zero;
    final pos = playback?.positionAt(DateTime.now()) ?? Duration.zero;
    final ratio = length.inMilliseconds > 0
        ? (pos.inMilliseconds / length.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    Widget transportBtn(IconData icon, VoidCallback onTap, {bool primary = false}) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          width: primary ? 48 : 38,
          height: primary ? 48 : 38,
          decoration: BoxDecoration(
            color: primary ? c.primary : c.popoutBg,
            shape: BoxShape.circle,
            border: Border.all(color: primary ? c.primary : c.popoutBorder),
          ),
          child: Center(
            child: BarGlyph(
              icon,
              size: primary ? 19 : 15,
              color: primary ? c.onPrimary : c.text,
            ),
          ),
        ),
      );
    }

    return _duxBentoCard(
      c,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: c.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.primary.withValues(alpha: 0.35)),
                ),
                clipBehavior: Clip.antiAlias,
                child: artProvider != null
                    ? Image(image: artProvider, fit: BoxFit.cover)
                    : Center(
                        child: BarGlyph(
                          playback?.playing == true
                              ? BarIcons.pauseFill
                              : BarIcons.playFill,
                          size: 28,
                          color: c.primary,
                        ),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      playback?.title.isNotEmpty == true
                          ? playback!.title
                          : (zh ? '当前无正在播放的媒体' : 'No active media player'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: c.text,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      playback?.artistLabel.isNotEmpty == true
                          ? playback!.artistLabel
                          : (zh
                                ? '打开音乐或视频应用后可在此控制播放'
                                : 'Start playback in any MPRIS app'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: c.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Interactive MediaSeekbar
          LayoutBuilder(
            builder: (ctx, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: length.inMilliseconds <= 0
                  ? null
                  : (d) {
                      final frac = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
                      unawaited(
                        commands.seek(
                          Duration(
                            milliseconds: (length.inMilliseconds * frac).round(),
                          ),
                        ),
                      );
                    },
              onHorizontalDragUpdate: length.inMilliseconds <= 0
                  ? null
                  : (d) {
                      final frac = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
                      unawaited(
                        commands.seek(
                          Duration(
                            milliseconds: (length.inMilliseconds * frac).round(),
                          ),
                        ),
                      );
                    },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: c.text.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: ratio,
                    child: Container(color: c.primary),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: <Widget>[
              Text(
                _fmtDur(pos),
                style: TextStyle(
                  fontSize: 10.5,
                  color: c.textMuted,
                  fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                  decoration: TextDecoration.none,
                ),
              ),
              const Spacer(),
              Text(
                _fmtDur(length),
                style: TextStyle(
                  fontSize: 10.5,
                  color: c.textMuted,
                  fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              transportBtn(BarIcons.backwardFill, commands.previous),
              const SizedBox(width: 14),
              transportBtn(
                playback?.playing == true
                    ? BarIcons.pauseFill
                    : BarIcons.playFill,
                commands.playPause,
                primary: true,
              ),
              const SizedBox(width: 14),
              transportBtn(BarIcons.forwardFill, commands.next),
            ],
          ),
          const SizedBox(height: 14),
          _DuxDashLyricsStrip(),
          const SizedBox(height: 10),
          DuxCcSliderRow(
            icon: vol <= 0.001 ? BarIcons.speakerSlashFill : BarIcons.volumeUp,
            value: vol,
            muted: vol <= 0.001,
            label: zh ? '媒体音量' : 'Volume',
            onIconTap: () => unawaited(
              shellActions.dispatch(
                const ShellActionEnvelope(id: 'audio.toggle_mute'),
              ),
            ),
            onChanged: widget.services.setVolume,
            onCommit: widget.services.commitVolume,
          ),
        ],
      ),
    );
  }
}

// ── Tab 3: WeatherTab.qml ───────────────────────────────────────────────────

class _DuxDashWeatherTab extends StatelessWidget {
  const _DuxDashWeatherTab({
    required this.weather,
    required this.loading,
    required this.onRefresh,
  });

  final WeatherSummary? weather;
  final bool loading;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final w = weather;

    Widget stat(String label, String value) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: c.popoutBg.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.popoutBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: c.textMuted,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: c.text,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      );
    }

    final hour = DateTime.now().hour;
    final isNight = hour < 6 || hour >= 19;
    final skyColors = isNight
        ? const <Color>[Color(0xFF141B2D), Color(0xFF1F2B47)]
        : const <Color>[Color(0xFF1B3A4B), Color(0xFF2B5B6C)];

    return _duxBentoCard(
      c,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: skyColors,
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.popoutBorder),
            ),
            child: Row(
              children: <Widget>[
                BarGlyph(
                  w?.icon ?? KitIcons.cloudSunFill,
                  size: 32,
                  color: c.primary,
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      w != null ? '${w.tempC}°C' : '--°C',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFEBEEF0),
                        decoration: TextDecoration.none,
                      ),
                    ),
                    Text(
                      w != null
                          ? '${w.city} - ${w.condition}'
                          : (zh ? '点击右上角刷新获取天气' : 'Tap refresh to fetch weather'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFFB8C9D4),
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                GestureDetector(
                  onTap: onRefresh,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x33000000),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0x33FFFFFF)),
                    ),
                    child: Text(
                      loading
                          ? (zh ? '刷新中...' : 'Loading...')
                          : (zh ? '刷新' : 'Refresh'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: c.primary,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (w != null) ...<Widget>[
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: stat(
                    zh ? '最高 / 最低' : 'High / Low',
                    '${w.highC}° / ${w.lowC}°',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: stat(zh ? '湿度' : 'Humidity', '${w.humidity}%')),
                const SizedBox(width: 8),
                Expanded(
                  child: stat(zh ? '风速' : 'Wind', '${w.windKmh} km/h'),
                ),
              ],
            ),
            if (w.hourly.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                zh ? '逐小时气温趋势' : 'Hourly Temperature',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: c.textMuted,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 54,
                child: CustomPaint(
                  painter: _DuxHourlyChartPainter(
                    temps: <double>[for (final h in w.hourly.take(12)) h.tempC],
                    lineColor: c.primary,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  for (final h in w.hourly.take(6))
                    Expanded(
                      child: Column(
                        children: <Widget>[
                          Text(
                            '${DateTime.fromMillisecondsSinceEpoch(h.timeMs).hour.toString().padLeft(2, '0')}:00',
                            style: TextStyle(
                              fontSize: 10,
                              color: c.textMuted,
                              decoration: TextDecoration.none,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${h.tempCRounded}°',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: c.text,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            if (w.daily.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                zh ? '未来多日预报' : '7-Day Forecast',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: c.textMuted,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 6),
              for (final d in w.daily.take(5))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: <Widget>[
                      SizedBox(
                        width: 78,
                        child: Text(
                          d.date,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: c.text,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          d.condition,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: c.textMuted,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                      Text(
                        '${d.tempMinC.round()}° / ${d.tempMaxC.round()}°',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: c.primary,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}

class _DuxHourlyChartPainter extends CustomPainter {
  const _DuxHourlyChartPainter({
    required this.temps,
    required this.lineColor,
  });

  final List<double> temps;
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (temps.length < 2) return;
    var minT = temps.first;
    var maxT = temps.first;
    for (final t in temps) {
      if (t < minT) minT = t;
      if (t > maxT) maxT = t;
    }
    final span = (maxT - minT).abs() < 0.5 ? 1.0 : (maxT - minT);
    final path = Path();
    final fillPath = Path();
    for (var i = 0; i < temps.length; i++) {
      final x = (i / (temps.length - 1)) * size.width;
      final norm = (temps[i] - minT) / span;
      final y = size.height - 6 - norm * (size.height - 14);
      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, size.height);
        fillPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }
    fillPath.lineTo(size.width, size.height);
    fillPath.close();

    canvas.drawPath(
      fillPath,
      Paint()..color = lineColor.withValues(alpha: 0.16),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _DuxHourlyChartPainter old) =>
      old.lineColor != lineColor || old.temps.length != temps.length;
}

// ── Tab 4: WallpaperTab.qml (Async Horizontal Carousel) ─────────────────────

class _DuxDashLyricsStrip extends StatefulWidget {
  @override
  State<_DuxDashLyricsStrip> createState() => _DuxDashLyricsStripState();
}

class _DuxDashLyricsStripState extends State<_DuxDashLyricsStrip> {
  LyricSnapshot _snap = shellLyricService.snapshot;
  bool _expanded = false;

  void _onLyric(LyricSnapshot next) {
    if (mounted) setState(() => _snap = next);
  }

  @override
  void initState() {
    super.initState();
    shellLyricService.addListener(_onLyric);
  }

  @override
  void dispose() {
    shellLyricService.removeListener(_onLyric);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_snap.available && _snap.current.isEmpty) {
      return const SizedBox.shrink();
    }
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _expanded = !_expanded),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: c.popoutBg.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.popoutBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  zh ? '同步歌词' : 'Synced Lyrics',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: c.primary,
                    decoration: TextDecoration.none,
                  ),
                ),
                const Spacer(),
                BarGlyph(
                  _expanded ? KitIcons.chevronUp : KitIcons.chevronDown,
                  size: 10,
                  color: c.textMuted,
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (_expanded && _snap.prev.isNotEmpty)
              Text(
                _snap.prev,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: c.textMuted,
                  decoration: TextDecoration.none,
                ),
              ),
            Text(
              _snap.current.isNotEmpty ? _snap.current : '...',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: c.text,
                decoration: TextDecoration.none,
              ),
            ),
            if (_expanded && _snap.next.isNotEmpty)
              Text(
                _snap.next,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: c.textMuted,
                  decoration: TextDecoration.none,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DuxDashWallpaperTab extends StatefulWidget {
  const _DuxDashWallpaperTab();

  @override
  State<_DuxDashWallpaperTab> createState() => _DuxDashWallpaperTabState();
}

class _DuxDashWallpaperTabState extends State<_DuxDashWallpaperTab> {
  List<File> _wallpapers = const <File>[];
  String? _activePath;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_scanAsync());
  }

  Future<void> _scanAsync() async {
    final home = Platform.environment['HOME'] ?? '';
    final found = <File>[];
    for (final dirPath in <String>[
      if (home.isNotEmpty) '$home/Pictures/Wallpapers',
      if (home.isNotEmpty) '$home/Pictures',
      '/usr/share/backgrounds',
    ]) {
      final dir = Directory(dirPath);
      if (!await dir.exists()) continue;
      try {
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is File) {
            final lower = entity.path.toLowerCase();
            if (lower.endsWith('.png') ||
                lower.endsWith('.jpg') ||
                lower.endsWith('.jpeg') ||
                lower.endsWith('.webp')) {
              found.add(entity);
              if (found.length >= 60) break;
            }
          }
        }
      } catch (_) {}
      if (found.isNotEmpty) break;
    }
    if (mounted) {
      setState(() {
        _wallpapers = found;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);

    return _duxBentoCard(
      c,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                zh
                    ? '壁纸画廊 (${_wallpapers.length})'
                    : 'Wallpapers (${_wallpapers.length})',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => unawaited(
                  shellActions.dispatch(
                    const ShellActionEnvelope(id: 'wallpaper.next'),
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: c.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    zh ? '切换下一张壁纸' : 'Next Wallpaper',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: c.onPrimary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  zh ? '正在加载本地壁纸...' : 'Loading wallpapers...',
                  style: TextStyle(
                    fontSize: 12,
                    color: c.textMuted,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            )
          else if (_wallpapers.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  zh
                      ? '可点击右上角按钮快速轮换桌面壁纸'
                      : 'Use Next Wallpaper above to cycle desktop backgrounds',
                  style: TextStyle(
                    fontSize: 12,
                    color: c.textMuted,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            )
          else
            SizedBox(
              height: 132,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _wallpapers.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (ctx, i) {
                  final f = _wallpapers[i];
                  final selected = _activePath == f.path;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      setState(() => _activePath = f.path);
                      unawaited(
                        shellActions.dispatch(
                          ShellActionEnvelope(
                            id: 'wallpaper.set',
                            params: <String, Object?>{'path': f.path},
                          ),
                        ),
                      );
                    },
                    child: AnimatedContainer(
                      duration: DuxBarMetrics.fastSpatial,
                      width: 196,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected ? c.primary : c.popoutBorder,
                          width: selected ? 2.2 : 1.0,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.file(
                        f,
                        fit: BoxFit.cover,
                        cacheWidth: 320,
                        errorBuilder: (_, _, _) => ColoredBox(
                          color: c.popoutBg,
                          child: Center(
                            child: BarGlyph(
                              KitIcons.paintbrushFill,
                              size: 20,
                              color: c.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
