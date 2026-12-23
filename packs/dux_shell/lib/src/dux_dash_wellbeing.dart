import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:flutter/widgets.dart';

import 'dux_theme.dart';

/// Persistent per-app screen-time & daily limits tracker matching upstream
/// `Modules/DDash/Wellbeing/{Wellbeing.js,WeeklyChart.qml,AppUsageList.qml,AppLimitSheet.qml}`.
abstract final class DuxWellbeingStore {
  static String _dayKey(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  static Map<String, Map<String, int>> readDailyUsage() {
    final raw = kitStore.read()['duxWellbeingDaily'];
    final out = <String, Map<String, int>>{};
    if (raw is Map) {
      for (final dayEntry in raw.entries) {
        if (dayEntry.key is! String || dayEntry.value is! Map) continue;
        final apps = <String, int>{};
        for (final appEntry in (dayEntry.value as Map).entries) {
          if (appEntry.key is String && appEntry.value is num) {
            apps[appEntry.key as String] = (appEntry.value as num).round();
          }
        }
        out[dayEntry.key as String] = apps;
      }
    }
    return out;
  }

  static Map<String, int> readLimitsMinutes() {
    final raw = kitStore.read()['duxWellbeingLimits'];
    final out = <String, int>{};
    if (raw is Map) {
      for (final e in raw.entries) {
        if (e.key is String && e.value is num) {
          out[e.key as String] = (e.value as num).round();
        }
      }
    }
    return out;
  }

  static void recordSeconds(String appId, int seconds) {
    final key = appId.trim();
    if (key.isEmpty || seconds <= 0) return;
    final today = _dayKey(DateTime.now());
    final daily = readDailyUsage();
    final bucket = Map<String, int>.of(daily[today] ?? const <String, int>{});
    bucket[key] = (bucket[key] ?? 0) + seconds;
    daily[today] = bucket;
    // Retain last 14 days
    final sortedDays = daily.keys.toList()..sort();
    while (sortedDays.length > 14) {
      daily.remove(sortedDays.removeAt(0));
    }
    kitStore.put('duxWellbeingDaily', daily);
  }

  static void setAppLimitMinutes(String appId, int? minutes) {
    final limits = readLimitsMinutes();
    if (minutes == null || minutes <= 0) {
      limits.remove(appId);
    } else {
      limits[appId] = minutes;
    }
    kitStore.put('duxWellbeingLimits', limits);
  }
}

/// Digital Wellbeing tab (`Modules/DDash/WellbeingTab.qml`).
class DuxWellbeingTab extends StatefulWidget {
  const DuxWellbeingTab({super.key});

  @override
  State<DuxWellbeingTab> createState() => _DuxWellbeingTabState();
}

class _DuxWellbeingTabState extends State<DuxWellbeingTab> {
  String _fmtMinutes(int totalSeconds, bool zh) {
    final mins = totalSeconds ~/ 60;
    if (mins < 60) return zh ? '$mins 分钟' : '${mins}m';
    final h = mins ~/ 60;
    final m = mins % 60;
    return zh ? '$h小时${m > 0 ? ' $m分' : ''}' : '${h}h ${m}m';
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final daily = DuxWellbeingStore.readDailyUsage();
    final limits = DuxWellbeingStore.readLimitsMinutes();
    final now = DateTime.now();

    final last7Days = <({String label, String key, int seconds})>[];
    const zhWd = <String>['一', '二', '三', '四', '五', '六', '日'];
    const enWd = <String>['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    for (var offset = 6; offset >= 0; offset--) {
      final d = now.subtract(Duration(days: offset));
      final k =
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final secs = (daily[k] ?? const <String, int>{}).values.fold<int>(
        0,
        (a, b) => a + b,
      );
      last7Days.add((
        label: zh ? zhWd[d.weekday - 1] : enWd[d.weekday - 1],
        key: k,
        seconds: secs,
      ));
    }

    final maxSec = math.max(
      3600,
      last7Days.fold<int>(0, (m, d) => math.max(m, d.seconds)),
    );
    final todayKey = last7Days.last.key;
    final todayApps = (daily[todayKey] ?? const <String, int>{}).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final todayTotal = last7Days.last.seconds;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // WeeklyChart.qml
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: c.popoutCardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: c.popoutBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  BarGlyph(KitIcons.clock, size: 15, color: c.primary),
                  const SizedBox(width: 8),
                  Text(
                    zh ? '今日屏幕使用时间' : 'Screen Time Today',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: c.textMuted,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _fmtMinutes(todayTotal, zh),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: c.primary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 84,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    for (var i = 0; i < last7Days.length; i++)
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: <Widget>[
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: FractionallySizedBox(
                                  heightFactor: math.max(
                                    0.08,
                                    (last7Days[i].seconds / maxSec)
                                        .clamp(0.0, 1.0),
                                  ),
                                  child: Container(
                                    width: 18,
                                    decoration: BoxDecoration(
                                      color: i == last7Days.length - 1
                                          ? c.primary
                                          : c.primary.withValues(alpha: 0.35),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              last7Days[i].label,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: i == last7Days.length - 1
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: i == last7Days.length - 1
                                    ? c.primary
                                    : c.textMuted,
                                decoration: TextDecoration.none,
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
        ),
        const SizedBox(height: 10),
        // AppUsageList.qml + inline limit toggle
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: c.popoutCardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: c.popoutBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                zh ? '应用耗时与每日限额' : 'App Usage & Daily Limits',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: c.textMuted,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 8),
              if (todayApps.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Center(
                    child: Text(
                      zh
                          ? '正在后台统计前台应用使用时长...'
                          : 'Tracking foreground application screen time...',
                      style: TextStyle(
                        fontSize: 12,
                        color: c.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                )
              else
                for (final entry in todayApps.take(6)) ...<Widget>[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            entry.key,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: c.text,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                        Text(
                          _fmtMinutes(entry.value, zh),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: limits[entry.key] != null &&
                                    entry.value >= limits[entry.key]! * 60
                                ? c.danger
                                : c.textMuted,
                            decoration: TextDecoration.none,
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () {
                            final cur = limits[entry.key];
                            final next = cur == null
                                ? 60
                                : (cur == 60 ? 120 : null);
                            DuxWellbeingStore.setAppLimitMinutes(
                              entry.key,
                              next,
                            );
                            setState(() {});
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: limits[entry.key] != null
                                  ? c.primary.withValues(alpha: 0.20)
                                  : c.popoutBg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: c.popoutBorder),
                            ),
                            child: Text(
                              limits[entry.key] != null
                                  ? '${limits[entry.key]}m'
                                  : (zh ? '设限' : 'Limit'),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: limits[entry.key] != null
                                    ? c.primary
                                    : c.textMuted,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Inline card visibility toggle chrome for `DuxDashPanel` Overview edit mode
/// (`Modules/DDash/DashEditChrome.qml`).
class DuxDashOverviewEditBar extends StatelessWidget {
  const DuxDashOverviewEditBar({
    required this.visible,
    required this.hiddenCards,
    required this.onToggleCard,
    super.key,
  });

  final bool visible;
  final Set<String> hiddenCards;
  final ValueChanged<String> onToggleCard;

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final cardDefs = <(String, String)>[
      ('clock', zh ? '时钟' : 'Clock'),
      ('sysmon', zh ? '系统状态' : 'Monitor'),
      ('weather', zh ? '天气' : 'Weather'),
      ('notifications', zh ? '通知' : 'Alerts'),
      ('calendar', zh ? '日历' : 'Calendar'),
      ('media', zh ? '媒体' : 'Media'),
    ];

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: DuxBarMetrics.defaultSpatialCurve,
      alignment: Alignment.topCenter,
      child: visible
          ? Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: c.popoutCardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.primary.withValues(alpha: 0.4)),
                ),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      zh ? '显示卡片:' : 'Cards:',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: c.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    for (final def in cardDefs)
                      GestureDetector(
                        onTap: () => onToggleCard(def.$1),
                        child: AnimatedContainer(
                          duration: DuxBarMetrics.fastSpatial,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: hiddenCards.contains(def.$1)
                                ? c.text.withValues(alpha: 0.06)
                                : c.primary.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: hiddenCards.contains(def.$1)
                                  ? c.popoutBorder
                                  : c.primary,
                            ),
                          ),
                          child: Text(
                            def.$2,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: hiddenCards.contains(def.$1)
                                  ? c.textMuted
                                  : c.primary,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

/// Responsive DashTabHost pastel pill bar (`DuxDashPanel`).
///
/// Switches to a horizontally scrollable pill strip below `560dp` so all 6
/// tabs remain readable without overflowing on narrow/portrait screens.
class DuxDashTabBar extends StatelessWidget {
  const DuxDashTabBar({
    required this.tabs,
    required this.activeTab,
    required this.editOverview,
    required this.zh,
    required this.colors,
    required this.onSelectTab,
    required this.onToggleEditOverview,
    super.key,
  });

  final List<(String, IconData)> tabs;
  final int activeTab;
  final bool editOverview;
  final bool zh;
  final DuxThemeColors colors;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onToggleEditOverview;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 560.0;
        Widget buildTabPill(int i) => Semantics(
          button: true,
          selected: activeTab == i,
          label: tabs[i].$1,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelectTab(i),
            child: AnimatedContainer(
              duration: DuxBarMetrics.fastSpatial,
              curve: DuxBarMetrics.fastSpatialCurve,
              height: 34,
              padding: narrow
                  ? const EdgeInsets.symmetric(horizontal: 11)
                  : EdgeInsets.zero,
              decoration: BoxDecoration(
                color: activeTab == i ? c.primary : c.popoutCardBg,
                borderRadius: BorderRadius.circular(17),
                border: Border.all(
                  color: activeTab == i ? c.primary : c.popoutBorder,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  BarGlyph(
                    tabs[i].$2,
                    size: 13.5,
                    color: activeTab == i ? c.onPrimary : c.textMuted,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    tabs[i].$1,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: activeTab == i ? c.onPrimary : c.text,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        final editBtn = activeTab == 0
            ? Semantics(
                button: true,
                selected: editOverview,
                label: zh ? '编辑卡片' : 'Edit Cards',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onToggleEditOverview,
                  child: AnimatedContainer(
                    duration: DuxBarMetrics.fastSpatial,
                    height: 34,
                    width: 34,
                    decoration: BoxDecoration(
                      color: editOverview ? c.primary : c.popoutCardBg,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: editOverview ? c.primary : c.popoutBorder,
                      ),
                    ),
                    child: Center(
                      child: BarGlyph(
                        KitIcons.sliderHorizontal3,
                        size: 13.5,
                        color: editOverview ? c.onPrimary : c.textMuted,
                      ),
                    ),
                  ),
                ),
              )
            : null;
        if (narrow) {
          return Row(
            children: <Widget>[
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (var i = 0; i < tabs.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(width: 6),
                        buildTabPill(i),
                      ],
                    ],
                  ),
                ),
              ),
              if (editBtn != null) ...<Widget>[
                const SizedBox(width: 6),
                editBtn,
              ],
            ],
          );
        }
        return Row(
          children: <Widget>[
            for (var i = 0; i < tabs.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 6),
              Expanded(child: buildTabPill(i)),
            ],
            if (editBtn != null) ...<Widget>[
              const SizedBox(width: 6),
              editBtn,
            ],
          ],
        );
      },
    );
  }
}
