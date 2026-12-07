part of 'shell_info_atoms.dart';

class ShellCalendarAtom extends ConsumerWidget {
  const ShellCalendarAtom({
    required this.compact,
    required this.host,
    required this.options,
    super.key,
  });

  final bool compact;
  final KitModHost host;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    if (compact || host == KitModHost.bar) {
      return Text(
        calendarDayLabel(context, now),
        style: KitTypography.menuRow.copyWith(
          fontSize: 12,
          color: context.shellTheme.colors.textPrimary,
        ),
      );
    }
    if (host == KitModHost.controlCenter || host == KitModHost.drawer) {
      return const CompactMonthCalendar();
    }
    final sizeName = options['size']?.toString();
    final size = switch (sizeName) {
      'medium' => KitWidgetSize.medium,
      'large' => KitWidgetSize.large,
      _ => KitWidgetSize.small,
    };
    return CalendarWidget(size: size, options: options);
  }
}

class ShellAnalogClockAtom extends ConsumerWidget {
  const ShellAnalogClockAtom({required this.compact, super.key});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dim = compact ? 20.0 : 72.0;

    return SizedBox(
      width: dim,
      height: dim,
      child: CustomPaint(
        painter: _AnalogClockPainter(
          now: now,
          dialColor: theme.colors.textPrimary.withValues(alpha: 0.12),
          tickColor: theme.colors.textSecondary.withValues(alpha: 0.45),
          handColor: theme.colors.textPrimary,
          secondColor: style.accent(theme),
        ),
      ),
    );
  }
}

class _AnalogClockPainter extends CustomPainter {
  const _AnalogClockPainter({
    required this.now,
    required this.dialColor,
    required this.tickColor,
    required this.handColor,
    required this.secondColor,
  });

  final DateTime now;
  final Color dialColor;
  final Color tickColor;
  final Color handColor;
  final Color secondColor;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) / 2;
    canvas.drawCircle(c, r, Paint()..color = dialColor);

    if (r >= 24) {
      final tickPaint = Paint()
        ..color = tickColor
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 12; i++) {
        final a = (i * 30 - 90) * math.pi / 180;
        final p1 = c + Offset(math.cos(a) * (r - 5), math.sin(a) * (r - 5));
        final p2 = c + Offset(math.cos(a) * (r - 2), math.sin(a) * (r - 2));
        canvas.drawLine(p1, p2, tickPaint);
      }
    }

    final hourAngle = ((now.hour % 12) + now.minute / 60.0) * 30 - 90;
    final minAngle = (now.minute + now.second / 60.0) * 6 - 90;
    final secAngle = now.second * 6.0 - 90;

    void hand(double deg, double lenRatio, double stroke, Color color) {
      final a = deg * math.pi / 180;
      canvas.drawLine(
        c,
        c + Offset(math.cos(a) * r * lenRatio, math.sin(a) * r * lenRatio),
        Paint()
          ..color = color
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }

    hand(hourAngle, 0.50, r >= 24 ? 2.4 : 1.5, handColor);
    hand(minAngle, 0.72, r >= 24 ? 1.8 : 1.1, handColor);
    if (r >= 24) {
      hand(secAngle, 0.78, 1.0, secondColor);
    }
    canvas.drawCircle(c, r >= 24 ? 2.4 : 1.4, Paint()..color = secondColor);
  }

  @override
  bool shouldRepaint(_AnalogClockPainter old) =>
      old.now.second != now.second ||
      old.now.minute != now.minute ||
      old.dialColor != dialColor ||
      old.tickColor != tickColor ||
      old.handColor != handColor ||
      old.secondColor != secondColor;
}

class ShellBatteryRingAtom extends ConsumerWidget {
  const ShellBatteryRingAtom({
    required this.services,
    required this.compact,
    super.key,
  });

  final ShellServices services;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final battery = ref.watch(services.battery);
    final pct = (battery.capacity ?? 100).clamp(0, 100);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ringColor = pct <= 20
        ? const Color(0xffff453a)
        : (battery.charging ? const Color(0xff30d158) : style.accent(theme));
    final dim = compact ? 22.0 : 54.0;

    return SizedBox(
      width: dim,
      height: dim,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          CustomPaint(
            size: Size.square(dim),
            painter: _BatteryRingPainter(
              fraction: pct / 100.0,
              trackColor: theme.colors.textPrimary.withValues(alpha: 0.14),
              activeColor: ringColor,
              strokeWidth: compact ? 2.6 : 4.6,
            ),
          ),
          if (!compact)
            Text(
              '$pct%',
              style: KitTypography.caption.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: theme.colors.textPrimary,
              ),
            )
          else if (battery.charging)
            Icon(KitIcons.boltFill, size: 10, color: ringColor)
          else
            const SizedBox.shrink(),
        ],
      ),
    );
  }
}

class _BatteryRingPainter extends CustomPainter {
  const _BatteryRingPainter({
    required this.fraction,
    required this.trackColor,
    required this.activeColor,
    required this.strokeWidth,
  });

  final double fraction;
  final Color trackColor;
  final Color activeColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final inset = rect.deflate(strokeWidth / 2);
    final track = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final arc = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawOval(inset, track);
    final sweep = 2 * math.pi * fraction.clamp(0.0, 1.0);
    if (sweep > 0.01) {
      canvas.drawArc(inset, -math.pi / 2, sweep, false, arc);
    }
  }

  @override
  bool shouldRepaint(_BatteryRingPainter old) =>
      old.fraction != fraction ||
      old.trackColor != trackColor ||
      old.activeColor != activeColor ||
      old.strokeWidth != strokeWidth;
}
