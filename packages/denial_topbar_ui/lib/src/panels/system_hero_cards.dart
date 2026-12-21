import 'dart:math' as math;

import 'package:denial_design/kit_controls.dart' show KitSwitch;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/keyboard_ime_probe.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/vpn_service.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

/// Signature Hero Card 1 (`shell.system#display`):
/// Interactive warm-to-cool color-temperature spectrum strip reacting live to
/// the Kelvin value + 24-hour sunset/sunrise activation curve with live Now line.
class NightLightSpectrumHeroCard extends StatelessWidget {
  const NightLightSpectrumHeroCard({
    required this.enabled,
    required this.kelvin,
    required this.schedule,
    required this.onToggle,
    required this.onKelvinChanged,
    this.diagnostic,
    this.checking = false,
    this.onRecheck,
    super.key,
  });

  final bool enabled;
  final double kelvin;
  final NightLightSchedule schedule;
  final ValueChanged<bool> onToggle;
  final ValueChanged<double> onKelvinChanged;
  final NightLightDiagnostic? diagnostic;
  final bool checking;
  final VoidCallback? onRecheck;

  static Color _colorForKelvin(double k) {
    final t = ((k - 1500.0) / 5000.0).clamp(0.0, 1.0);
    if (t < 0.35) {
      return Color.lerp(
        const Color(0xffff7a1a),
        const Color(0xffffb35c),
        t / 0.35,
      )!;
    }
    if (t < 0.72) {
      return Color.lerp(
        const Color(0xffffb35c),
        const Color(0xffffefd6),
        (t - 0.35) / 0.37,
      )!;
    }
    return Color.lerp(
      const Color(0xffffefd6),
      const Color(0xffd7ecff),
      (t - 0.72) / 0.28,
    )!;
  }

  String _hhmm(int h, int m) =>
      '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final tempColor = _colorForKelvin(kelvin);
    final norm = ((kelvin - 1500.0) / 5000.0).clamp(0.0, 1.0);
    final now = DateTime.now();
    final nowHours = now.hour + now.minute / 60.0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(style.corner(14)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              tempColor.withValues(alpha: enabled ? (dark ? 0.20 : 0.22) : 0.08),
              ink.withValues(alpha: dark ? 0.045 : 0.032),
            ],
          ),
          border: Border.all(
            color: enabled
                ? tempColor.withValues(alpha: 0.45)
                : ink.withValues(alpha: dark ? 0.10 : 0.10),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: tempColor.withValues(alpha: dark ? 0.24 : 0.34),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: tempColor.withValues(alpha: 0.6)),
                  ),
                  child: Icon(
                    enabled ? Icons.wb_twilight_rounded : Icons.wb_sunny_outlined,
                    size: 19,
                    color: dark ? tempColor : const Color(0xffb45309),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Text(
                            '${kelvin.round()} K',
                            style: KitSettingsType.pageTitle(context),
                          ),
                          const SizedBox(width: 8),
                          KitSettingsStatusPill(
                            label: enabled
                                ? (zh ? '护眼已开启' : 'Active')
                                : (zh ? '已关闭' : 'Off'),
                            dotColor: enabled
                                ? const Color(0xffff9f0a)
                                : theme.colors.textTertiary,
                            highlighted: enabled,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        schedule.enabled
                            ? (zh
                                  ? '定时护眼 ${_hhmm(schedule.startHour, schedule.startMinute)} - ${_hhmm(schedule.endHour, schedule.endMinute)}'
                                  : 'Scheduled ${_hhmm(schedule.startHour, schedule.startMinute)} - ${_hhmm(schedule.endHour, schedule.endMinute)}')
                            : (zh
                                  ? '拖动下方光谱条或点选预设快速调节色温'
                                  : 'Drag the spectrum strip or pick a preset below'),
                        style: KitSettingsType.note(context),
                      ),
                    ],
                  ),
                ),
                KitSwitch(value: enabled, onChanged: onToggle),
              ],
            ),
            const SizedBox(height: 14),
            // Interactive color-temperature spectrum strip
            LayoutBuilder(
              builder: (context, constraints) {
                final w = math.max(120.0, constraints.maxWidth);
                void updateFromDx(double dx) {
                  final ratio = (dx / w).clamp(0.0, 1.0);
                  final raw = 1500.0 + ratio * 5000.0;
                  final snapped = (raw / 50.0).round() * 50.0;
                  onKelvinChanged(snapped.clamp(1500.0, 6500.0));
                }

                return GestureDetector(
                  onTapDown: (d) => updateFromDx(d.localPosition.dx),
                  onHorizontalDragUpdate: (d) =>
                      updateFromDx(d.localPosition.dx),
                  child: SizedBox(
                    height: 30,
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: <Widget>[
                        Container(
                          height: 14,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(99),
                            gradient: const LinearGradient(
                              colors: <Color>[
                                Color(0xffff7014),
                                Color(0xffffa94d),
                                Color(0xffffe5b8),
                                Color(0xfffff8eb),
                                Color(0xffcfe8ff),
                              ],
                            ),
                            border: Border.all(
                              color: ink.withValues(alpha: 0.16),
                              width: 0.7,
                            ),
                          ),
                        ),
                        Positioned(
                          left: (norm * (w - 22)).clamp(0.0, w - 22),
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: tempColor,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xffffffff),
                                width: 2.5,
                              ),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: const Color(0x55000000),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text('1500K', style: KitSettingsType.note(context)),
                Wrap(
                  spacing: 6,
                  children: <Widget>[
                    for (final preset in <(double, String, String)>[
                      (2700, 'Candle', '暖烛 2700K'),
                      (3800, 'Gentle', '柔和 3800K'),
                      (5000, 'Neutral', '自然 5000K'),
                    ])
                      KitSettingsChip(
                        label: zh ? preset.$3 : '${preset.$2} ${preset.$1.round()}K',
                        selected: (kelvin - preset.$1).abs() <= 75,
                        onTap: () => onKelvinChanged(preset.$1),
                      ),
                  ],
                ),
                Text('6500K', style: KitSettingsType.note(context)),
              ],
            ),
            const SizedBox(height: 14),
            // 24-hour schedule curve
            SizedBox(
              height: 66,
              child: CustomPaint(
                painter: _NightLight24hPainter(
                  schedule: schedule,
                  nowHours: nowHours,
                  warmColor: tempColor,
                  ink: ink,
                  enabled: enabled,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                for (final t in const <String>[
                  '00:00',
                  '06:00',
                  '12:00',
                  '18:00',
                  '24:00',
                ])
                  Text(t, style: KitSettingsType.note(context)),
              ],
            ),
            if (diagnostic != null &&
                diagnostic!.checked &&
                !diagnostic!.available) ...<Widget>[
              const SizedBox(height: 12),
              KitSettingsBanner(
                icon: Icons.warning_amber_rounded,
                bottomGap: 0,
                message: () {
                  final raw = zh
                      ? diagnostic!.zhReason
                      : diagnostic!.reason;
                  final msg = raw.trim().isEmpty
                      ? (zh
                            ? '当前合成器不支持夜览 LUT 或 denialctl 不可用。'
                            : 'Night Light LUT backend is unavailable on this compositor.')
                      : raw.trim();
                  final code = diagnostic!.lastExitCode;
                  return code == null ? msg : '$msg (exit $code)';
                }(),
                actionLabel: onRecheck == null
                    ? null
                    : (checking
                          ? (zh ? '检测中...' : 'Checking...')
                          : (zh ? '重新检测' : 'Re-check')),
                onAction: checking ? null : onRecheck,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NightLight24hPainter extends CustomPainter {
  const _NightLight24hPainter({
    required this.schedule,
    required this.nowHours,
    required this.warmColor,
    required this.ink,
    required this.enabled,
  });

  final NightLightSchedule schedule;
  final double nowHours;
  final Color warmColor;
  final Color ink;
  final bool enabled;

  bool _isWarmAt(double hour) {
    final start = schedule.startHour + schedule.startMinute / 60.0;
    final end = schedule.endHour + schedule.endMinute / 60.0;
    if (start == end) return false;
    if (start > end) {
      return hour >= start || hour <= end;
    }
    return hour >= start && hour <= end;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final baseY = size.height - 8;
    final topY = 10.0;

    // Baseline grid
    final gridPaint = Paint()
      ..color = ink.withValues(alpha: 0.12)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, baseY), Offset(size.width, baseY), gridPaint);
    for (var i = 1; i <= 3; i++) {
      final x = size.width * (i / 4.0);
      canvas.drawLine(Offset(x, topY), Offset(x, baseY), gridPaint);
    }

    // 24h smooth warmth curve (always visualizes sunset-to-sunrise schedule window
    // smoothly, brightening when Night Light or Schedule is active).
    final curve = Path();
    final fill = Path()..moveTo(0, baseY);
    const steps = 96;
    for (var i = 0; i <= steps; i++) {
      final frac = i / steps;
      final hour = frac * 24.0;
      final x = frac * size.width;
      final inWindow = _isWarmAt(hour);
      final solarWave = 0.5 + 0.5 * math.cos(frac * math.pi * 2.0);
      final level = inWindow
          ? (0.62 + solarWave * 0.30)
          : (enabled && !schedule.enabled ? 0.56 : 0.14 + solarWave * 0.12);
      final y = baseY - (baseY - topY) * level.clamp(0.10, 0.94);
      if (i == 0) {
        curve.moveTo(x, y);
      } else {
        curve.lineTo(x, y);
      }
      fill.lineTo(x, y);
    }
    fill
      ..lineTo(size.width, baseY)
      ..close();

    final emphasized = schedule.enabled || enabled;
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          warmColor.withValues(alpha: emphasized ? 0.48 : 0.28),
          warmColor.withValues(alpha: 0.03),
        ],
      ).createShader(Rect.fromLTWH(0, topY, size.width, baseY - topY));
    canvas.drawPath(fill, fillPaint);

    final strokePaint = Paint()
      ..color = warmColor.withValues(alpha: emphasized ? 0.96 : 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(curve, strokePaint);

    // Current time marker
    final nowX = (nowHours / 24.0).clamp(0.0, 1.0) * size.width;
    final nowPaint = Paint()
      ..color = ink.withValues(alpha: 0.72)
      ..strokeWidth = 1.4;
    canvas.drawLine(Offset(nowX, topY - 2), Offset(nowX, baseY + 2), nowPaint);
    canvas.drawCircle(
      Offset(nowX, topY - 2),
      3.5,
      Paint()..color = warmColor,
    );
  }

  @override
  bool shouldRepaint(_NightLight24hPainter old) =>
      old.schedule != schedule ||
      old.warmColor != warmColor ||
      old.enabled != enabled ||
      (old.nowHours - nowHours).abs() > 0.05;
}

/// Signature Hero Card 3 (`shell.system#network`):
/// Live VPN/Tunnel status capsule paired with live Input Method & Caps/Num LEDs.
class VpnImeLiveHeroCapsule extends StatelessWidget {
  const VpnImeLiveHeroCapsule({
    required this.vpn,
    required this.ime,
    required this.loadingVpn,
    required this.togglingIme,
    required this.onRefreshVpn,
    required this.onToggleIme,
    super.key,
  });

  final VpnSnapshot vpn;
  final KeyboardImeStatus ime;
  final bool loadingVpn;
  final bool togglingIme;
  final VoidCallback onRefreshVpn;
  final VoidCallback onToggleIme;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;

    final activeVpn = vpn.connections.where((c) => c.active).firstOrNull;
    final vpnOnline = activeVpn != null;
    final vpnDot = vpnOnline
        ? const Color(0xff30d158)
        : theme.colors.textTertiary;

    final imeBackend = switch (ime.imeBackend) {
      'fcitx5' => 'Fcitx5',
      'ibus' => 'IBus',
      _ => zh ? '未检测到' : 'None',
    };
    final imeBadge = !ime.imeAvailable
        ? '--'
        : (ime.imActive ? (zh ? '中' : 'IME') : 'EN');

    Widget cardBox({required Widget child, Color? tint}) => Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tint != null
            ? tint.withValues(alpha: dark ? 0.14 : 0.09)
            : ink.withValues(alpha: dark ? 0.048 : 0.036),
        borderRadius: BorderRadius.circular(style.corner(13)),
        border: Border.all(
          color: tint != null
              ? tint.withValues(alpha: 0.36)
              : ink.withValues(alpha: dark ? 0.09 : 0.10),
        ),
      ),
      child: child,
    );

    Widget ledPill(String label, bool on) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: on
            ? const Color(0xff30d158).withValues(alpha: 0.22)
            : ink.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: on
              ? const Color(0xff30d158).withValues(alpha: 0.55)
              : ink.withValues(alpha: 0.10),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 5.5,
            height: 5.5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? const Color(0xff30d158) : theme.colors.textTertiary,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: KitSettingsType.note(
              context,
              color: on ? const Color(0xff30d158) : theme.colors.textSecondary,
            ).copyWith(fontWeight: FontWeight.w700, fontSize: 10.5),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: cardBox(
              tint: vpnOnline ? const Color(0xff30d158) : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: vpnDot,
                          boxShadow: vpnOnline
                              ? <BoxShadow>[
                                  BoxShadow(
                                    color: vpnDot.withValues(alpha: 0.6),
                                    blurRadius: 8,
                                  ),
                                ]
                              : const <BoxShadow>[],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          vpnOnline
                              ? activeVpn.name
                              : (zh ? 'VPN 未连接' : 'VPN Disconnected'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KitSettingsType.rowLabel(context).copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      KitSettingsButton(
                        label: loadingVpn ? '…' : (zh ? '刷新' : 'Sync'),
                        onTap: loadingVpn ? null : onRefreshVpn,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    vpnOnline
                        ? (activeVpn.detail.isNotEmpty
                              ? '${activeVpn.kind.toUpperCase()} - ${activeVpn.detail}'
                              : activeVpn.kind.toUpperCase())
                        : (zh
                              ? '已发现 ${vpn.connections.length} 个隧道配置'
                              : '${vpn.connections.length} profiles available'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitSettingsType.note(context),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: cardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          imeBadge,
                          style: KitSettingsType.caption(
                            context,
                            color: accent,
                          ).copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          ime.imName.isNotEmpty ? ime.imName : imeBackend,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KitSettingsType.rowLabel(context).copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      KitSettingsButton(
                        label: togglingIme ? '…' : (zh ? '切换' : 'Switch'),
                        onTap: (!ime.imeAvailable || togglingIme)
                            ? null
                            : onToggleIme,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: <Widget>[
                      ledPill('CAPS', ime.capsLock),
                      ledPill('NUM', ime.numLock),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
