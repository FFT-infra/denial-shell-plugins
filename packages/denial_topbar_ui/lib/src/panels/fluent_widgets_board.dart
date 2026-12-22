/// 1:1 Windows 11 24H2 Fluent 2 Widgets Board (`atomId: 'fluent.widgets_board'`,
/// slot `widgetsPanel`).
///
/// Left-edge slide-in board featuring:
/// - Centered live clock + localized date header with Settings gear shortcut
/// - 2-column Fluent 2 Acrylic card layout (8px radius, 1px hairline border)
/// - Live Weather card (temperature, localized condition, high/low, humidity)
/// - Live System Performance card (CPU %, RAM %, temperature bars)
/// - Live Battery & Power card (charge %, AC state, active power profile)
/// - Calendar & Quick Shortcuts card (month date badge, Focus, Screenshot, Settings)
library;

import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        desktopNotificationsProvider,
        desktopPowerModesProvider,
        upowerProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions;
import 'package:denial_services/screen_tools.dart' show ScreenTools;
import 'package:denial_services/system_telemetry.dart'
    show systemTelemetryProvider;
import 'package:denial_services/weather_summary.dart'
    show WeatherSummary, cachedWeatherSummary;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'fluent_subpage_chrome.dart'
    show fluentSubpageCardBorder, fluentSubpageCardFill;

/// Windows 11 24H2 left-edge Widgets Board surface atom.
class FluentWidgetsBoardAtom extends ConsumerStatefulWidget {
  const FluentWidgetsBoardAtom({required this.services, super.key});

  final ShellServices services;

  @override
  ConsumerState<FluentWidgetsBoardAtom> createState() =>
      _FluentWidgetsBoardAtomState();
}

class _FluentWidgetsBoardAtomState
    extends ConsumerState<FluentWidgetsBoardAtom> {
  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  void _dispatch(String id, [Map<String, Object?> params = const {}]) {
    unawaited(
      shellActions.dispatch(ShellActionEnvelope(id: id, params: params)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final zh = kitIsChinese(context);
    final accent = dark ? const Color(0xFF60CDFF) : const Color(0xFF0067C0);
    final textPrimary = dark
        ? const Color(0xFFF5F5F5)
        : const Color(0xFF1A1A1A);
    final textSecondary = dark
        ? const Color(0xFFB3B3B3)
        : const Color(0xFF5C5C5C);

    final telemetry = ref.watch(systemTelemetryProvider);
    final battery = ref.watch(widget.services.battery);
    final plugged = ref.watch(
      upowerProvider.select((s) => s.snapshot?.onBattery == false),
    );
    final powerProfile = ref.watch(
      desktopPowerModesProvider.select((s) => s.systemProfile),
    );
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final weather = cachedWeatherSummary;

    final hh = _now.hour.toString().padLeft(2, '0');
    final mm = _now.minute.toString().padLeft(2, '0');
    final dateStr = _formatDate(_now, zh);

    final cpuPct = ((telemetry.cpuUsage ?? 0.0) * 100).clamp(0, 100).round();
    final ramTotal = telemetry.memory.ramTotalBytes;
    final ramUsed = telemetry.memory.ramUsedBytes;
    final ramRatio = ramTotal > 0 ? (ramUsed / ramTotal).clamp(0.0, 1.0) : 0.0;
    final ramPct = (ramRatio * 100).round();
    final tempC = telemetry.temperatureC?.round();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Header: live time, date, and settings shortcut
        Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '$hh:$mm',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w600,
                      color: textPrimary,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateStr,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: textSecondary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),
            Pressable(
              onTap: () {
                _dispatch('surface.close');
                _dispatch('dialog.open', const <String, Object?>{
                  'kind': 'settings',
                  'page': 'dock',
                });
              },
              shape: BorderRadius.circular(4),
              wash: true,
              child: SizedBox(
                width: 34,
                height: 34,
                child: Center(
                  child: Icon(
                    KitIcons.gear,
                    size: 15,
                    color: textPrimary,
                    semanticLabel: zh ? '任务栏设置' : 'Taskbar settings',
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        // Weather hero card
        _FluentBoardCard(
          theme: theme,
          child: _WeatherCardBody(
            weather: weather,
            zh: zh,
            accent: accent,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        // 2-column mid row: Performance & Battery
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: _FluentBoardCard(
                theme: theme,
                child: _PerformanceCardBody(
                  zh: zh,
                  dark: dark,
                  accent: accent,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  cpuPct: cpuPct,
                  ramPct: ramPct,
                  ramRatio: ramRatio,
                  tempC: tempC,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _FluentBoardCard(
                theme: theme,
                child: _BatteryCardBody(
                  zh: zh,
                  accent: accent,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  capacity: battery.capacity ?? 0,
                  plugged: plugged,
                  profileLabel: _powerProfileLabel(powerProfile, zh),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Quick Actions & Focus card
        _FluentBoardCard(
          theme: theme,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                zh ? '快捷操作' : 'Quick actions',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: textPrimary,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _QuickChip(
                      icon: KitIcons.camera,
                      label: zh ? '区域截图' : 'Snip',
                      active: false,
                      accent: accent,
                      dark: dark,
                      textPrimary: textPrimary,
                      onTap: () {
                        _dispatch('surface.close');
                        unawaited(ScreenTools.captureRegion());
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _QuickChip(
                      icon: KitIcons.moonFill,
                      label: zh ? '专注勿扰' : 'Focus',
                      active: dnd,
                      accent: accent,
                      dark: dark,
                      textPrimary: textPrimary,
                      onTap: () => ref
                          .read(desktopNotificationsProvider.notifier)
                          .toggleDoNotDisturb(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _QuickChip(
                      icon: KitIcons.moon,
                      label: zh ? '深浅切换' : 'Theme',
                      active: false,
                      accent: accent,
                      dark: dark,
                      textPrimary: textPrimary,
                      onTap: () => _dispatch('theme.toggle'),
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

  static String _formatDate(DateTime now, bool zh) {
    if (zh) {
      const days = <String>['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
      return '${now.year}年${now.month}月${now.day}日 ${days[now.weekday - 1]}';
    }
    const days = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = <String>[
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${days[now.weekday - 1]}, ${months[now.month - 1]} ${now.day}';
  }

  static String _powerProfileLabel(String? profile, bool zh) => switch (profile) {
    'performance' => zh ? '最佳性能' : 'Best performance',
    'power-saver' => zh ? '最佳能效' : 'Best power efficiency',
    _ => zh ? '平衡模式' : 'Balanced',
  };
}

class _FluentBoardCard extends StatelessWidget {
  const _FluentBoardCard({required this.theme, required this.child});

  final ShellThemeData theme;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: fluentSubpageCardFill(theme),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: fluentSubpageCardBorder(theme), width: 1),
      ),
      child: child,
    );
  }
}

class _PerformanceCardBody extends StatelessWidget {
  const _PerformanceCardBody({
    required this.zh,
    required this.dark,
    required this.accent,
    required this.textPrimary,
    required this.textSecondary,
    required this.cpuPct,
    required this.ramPct,
    required this.ramRatio,
    required this.tempC,
  });

  final bool zh;
  final bool dark;
  final Color accent;
  final Color textPrimary;
  final Color textSecondary;
  final int cpuPct;
  final int ramPct;
  final double ramRatio;
  final int? tempC;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            BarGlyph(KitIcons.cpu, size: 13, color: accent),
            const SizedBox(width: 6),
            Text(
              zh ? '系统性能' : 'Performance',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textPrimary,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _MeterRow(
          label: 'CPU',
          valueText: '$cpuPct%',
          ratio: cpuPct / 100.0,
          accent: accent,
          dark: dark,
          textPrimary: textPrimary,
          textSecondary: textSecondary,
        ),
        const SizedBox(height: 8),
        _MeterRow(
          label: zh ? '内存' : 'RAM',
          valueText: '$ramPct%',
          ratio: ramRatio,
          accent: accent,
          dark: dark,
          textPrimary: textPrimary,
          textSecondary: textSecondary,
        ),
        if (tempC != null) ...<Widget>[
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Text(
                zh ? '温度' : 'Temp',
                style: TextStyle(
                  fontSize: 11,
                  color: textSecondary,
                  decoration: TextDecoration.none,
                ),
              ),
              const Spacer(),
              Text(
                '$tempC°C',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: textPrimary,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _BatteryCardBody extends StatelessWidget {
  const _BatteryCardBody({
    required this.zh,
    required this.accent,
    required this.textPrimary,
    required this.textSecondary,
    required this.capacity,
    required this.plugged,
    required this.profileLabel,
  });

  final bool zh;
  final Color accent;
  final Color textPrimary;
  final Color textSecondary;
  final int capacity;
  final bool plugged;
  final String profileLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            BarGlyph(
              plugged ? KitIcons.boltFill : KitIcons.batteryFull,
              size: 13,
              color: accent,
            ),
            const SizedBox(width: 6),
            Text(
              zh ? '电源与电池' : 'Battery',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textPrimary,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          '$capacity%',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            color: textPrimary,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          plugged
              ? (zh ? '已接通电源' : 'Plugged in')
              : (zh ? '使用电池供电' : 'On battery'),
          style: TextStyle(
            fontSize: 11,
            color: textSecondary,
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          profileLabel,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: accent,
            decoration: TextDecoration.none,
          ),
        ),
      ],
    );
  }
}

class _WeatherCardBody extends StatelessWidget {
  const _WeatherCardBody({
    required this.weather,
    required this.zh,
    required this.accent,
    required this.textPrimary,
    required this.textSecondary,
  });

  final WeatherSummary? weather;
  final bool zh;
  final Color accent;
  final Color textPrimary;
  final Color textSecondary;

  @override
  Widget build(BuildContext context) {
    final w = weather;
    if (w == null) {
      return Row(
        children: <Widget>[
          BarGlyph(KitIcons.cloudSunFill, size: 22, color: accent),
          const SizedBox(width: 10),
          Text(
            zh ? '天气信息加载中' : 'Weather unavailable',
            style: TextStyle(
              fontSize: 13,
              color: textSecondary,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      );
    }
    final cond = zh ? _zhCondition(w.condition) : w.condition;
    return Row(
      children: <Widget>[
        BarGlyph(w.icon, size: 28, color: accent),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                w.city,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: textPrimary,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$cond  ${w.lowC}° / ${w.highC}°',
                style: TextStyle(
                  fontSize: 11.5,
                  color: textSecondary,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
        Text(
          '${w.tempC}°',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w600,
            color: textPrimary,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            decoration: TextDecoration.none,
          ),
        ),
      ],
    );
  }

  static String _zhCondition(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('partly cloudy')) return '多云';
    if (lower.contains('mostly cloudy') || lower.contains('overcast')) {
      return '阴';
    }
    if (lower.contains('cloudy')) return '多云';
    if (lower.contains('thunder') || lower.contains('storm')) return '雷阵雨';
    if (lower.contains('snow')) return '雪';
    if (lower.contains('rain') || lower.contains('shower')) return '雨';
    if (lower.contains('fog') || lower.contains('mist') || lower.contains('haze')) {
      return '雾';
    }
    if (lower.contains('clear') || lower.contains('sunny')) return '晴';
    return raw;
  }
}

class _MeterRow extends StatelessWidget {
  const _MeterRow({
    required this.label,
    required this.valueText,
    required this.ratio,
    required this.accent,
    required this.dark,
    required this.textPrimary,
    required this.textSecondary,
  });

  final String label;
  final String valueText;
  final double ratio;
  final Color accent;
  final bool dark;
  final Color textPrimary;
  final Color textSecondary;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: textSecondary,
                decoration: TextDecoration.none,
              ),
            ),
            const Spacer(),
            Text(
              valueText,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: textPrimary,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 4,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                ColoredBox(
                  color: dark
                      ? const Color(0x28FFFFFF)
                      : const Color(0x1E000000),
                ),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: ratio.clamp(0.0, 1.0),
                  child: ColoredBox(color: accent),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.icon,
    required this.label,
    required this.active,
    required this.accent,
    required this.dark,
    required this.textPrimary,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final Color accent;
  final bool dark;
  final Color textPrimary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = active
        ? accent
        : (dark ? const Color(0x14FFFFFF) : const Color(0x0D000000));
    final fg = active
        ? (dark ? const Color(0xFF000000) : const Color(0xFFFFFFFF))
        : textPrimary;
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: Pressable(
        onTap: onTap,
        shape: BorderRadius.circular(4),
        wash: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              BarGlyph(icon, size: 14, color: fg),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: fg,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
