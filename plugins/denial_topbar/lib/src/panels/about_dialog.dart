import 'dart:io';

import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../about_system_info.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_type.dart';
import '../l10n.dart';
import 'dialogs.dart';

/// About This System: built-in hardware illustration or custom image, machine
/// title, configurable Fastfetch/native system fields, and More Info action.
class AboutSystemDialog extends ConsumerStatefulWidget {
  const AboutSystemDialog({
    required this.onClose,
    this.onMoreInfo,
    super.key,
  });

  static const double width = 300;

  final VoidCallback onClose;
  final VoidCallback? onMoreInfo;

  @override
  ConsumerState<AboutSystemDialog> createState() => _AboutSystemDialogState();
}

class _AboutSystemDialogState extends ConsumerState<AboutSystemDialog> {
  late AboutSystemData _data = readNativeAboutSystemData();

  @override
  void initState() {
    super.initState();
    loadAboutSystemData().then((loaded) {
      if (mounted) {
        setState(() => _data = loaded);
      }
    });
  }

  static String _fieldLabel(BuildContext context, String key) => switch (key) {
    'chip' => context.tr('Chip'),
    'gpu' => context.tr('Graphics'),
    'memory' => context.tr('Memory'),
    'disk' => context.tr('Disk'),
    'display' => context.tr('Display'),
    'os' => context.tr('OS'),
    'kernel' => context.tr('Kernel'),
    'host' => context.tr('Host'),
    'uptime' => context.tr('Uptime'),
    'shell' => context.tr('Shell'),
    _ => key,
  };

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final data = _data;
    final title = data.model.isEmpty ? data.host : data.model;

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _AboutArtwork(
            chassis: data.chassis,
            imagePath: settings.aboutImagePath,
            fit: settings.aboutImageFit == 'cover'
                ? BoxFit.cover
                : BoxFit.contain,
            height: settings.aboutImageHeight,
            radius: settings.aboutImageRadius,
          ),
          const SizedBox(height: 16),
          Text(
            title.isEmpty ? context.tr('This System') : title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: BarType.display.copyWith(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              height: 1.15,
              color: theme.colors.textPrimary,
            ),
          ),
          if (data.subtitle.isNotEmpty) ...<Widget>[
            const SizedBox(height: 3),
            Text(
              data.subtitle,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.caption.copyWith(
                fontSize: 12,
                color: theme.colors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 18),
          for (final key in settings.aboutFields)
            if (data.valueForField(key).isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2.5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      width: 84,
                      child: Text(
                        _fieldLabel(context, key),
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          fontSize: 12,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        data.valueForField(key),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          fontSize: 12,
                          color: theme.colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: 20),
          Center(
            child: IntrinsicWidth(
              child: DialogButton(
                label: context.tr('More Info…'),
                onTap: () {
                  widget.onClose();
                  widget.onMoreInfo?.call();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AboutArtwork extends StatelessWidget {
  const _AboutArtwork({
    required this.chassis,
    required this.imagePath,
    required this.fit,
    required this.height,
    required this.radius,
  });

  final AboutDeviceChassis chassis;
  final String imagePath;
  final BoxFit fit;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    if (imagePath.isNotEmpty) {
      final file = File(imagePath);
      if (file.existsSync()) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Image.file(
            file,
            height: height,
            width: double.infinity,
            fit: fit,
            errorBuilder: (_, _, _) =>
                _BuiltInChassisArt(chassis: chassis, height: height),
          ),
        );
      }
    }
    return _BuiltInChassisArt(chassis: chassis, height: height);
  }
}

class _BuiltInChassisArt extends StatelessWidget {
  const _BuiltInChassisArt({required this.chassis, required this.height});

  final AboutDeviceChassis chassis;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Center(
        child: CustomPaint(
          size: Size(height * 1.25, height),
          painter: _ChassisPainter(
            chassis: chassis,
            dark: theme.brightness == Brightness.dark,
            accent: KitStyle.of(context).accent(theme),
          ),
        ),
      ),
    );
  }
}

class _ChassisPainter extends CustomPainter {
  const _ChassisPainter({
    required this.chassis,
    required this.dark,
    required this.accent,
  });

  final AboutDeviceChassis chassis;
  final bool dark;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final shellTop = dark ? const Color(0xFFDADDE3) : const Color(0xFFF3F4F7);
    final shellMid = dark ? const Color(0xFFB5BAC4) : const Color(0xFFDCE0E7);
    final shellDark = dark ? const Color(0xFF7D838F) : const Color(0xFFADB3BF);
    final screenFill = dark
        ? const Color(0xFF171A21)
        : const Color(0xFF202530);
    final portFill = const Color(0xFF1E2026);
    final shadowPaint = Paint()
      ..color = const Color(0x28000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);

    switch (chassis) {
      case AboutDeviceChassis.tablet:
        final w = size.width * 0.78;
        final h = size.height * 0.78;
        final left = (size.width - w) / 2;
        final top = (size.height - h) / 2;
        final body = RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, w, h),
          const Radius.circular(11),
        );
        canvas.drawRRect(body.shift(const Offset(0, 6)), shadowPaint);
        canvas.drawRRect(
          body,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[shellTop, shellDark],
            ).createShader(body.outerRect),
        );
        final bezel = RRect.fromRectAndRadius(
          Rect.fromLTWH(left + 3, top + 3, w - 6, h - 6),
          const Radius.circular(8.5),
        );
        canvas.drawRRect(bezel, Paint()..color = screenFill);
        final display = RRect.fromRectAndRadius(
          Rect.fromLTWH(left + 7, top + 7, w - 14, h - 14),
          const Radius.circular(5),
        );
        canvas.drawRRect(
          display,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[
                accent.withValues(alpha: 0.72),
                const Color(0xFF3E6AE1).withValues(alpha: 0.55),
                const Color(0xFF1C2338),
              ],
            ).createShader(display.outerRect),
        );

      case AboutDeviceChassis.laptop:
        final screenW = size.width * 0.72;
        final screenH = size.height * 0.58;
        final left = (size.width - screenW) / 2;
        final top = size.height * 0.12;
        final baseRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            left - screenW * 0.08,
            top + screenH - 1,
            screenW * 1.16,
            size.height * 0.09,
          ),
          const Radius.circular(4),
        );
        canvas.drawRRect(baseRect.shift(const Offset(0, 6)), shadowPaint);
        final lid = RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, screenW, screenH),
          const Radius.circular(8),
        );
        canvas.drawRRect(
          lid,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[shellTop, shellMid],
            ).createShader(lid.outerRect),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(left + 4, top + 4, screenW - 8, screenH - 8),
            const Radius.circular(5),
          ),
          Paint()..color = screenFill,
        );
        final inner = RRect.fromRectAndRadius(
          Rect.fromLTWH(left + 7, top + 7, screenW - 14, screenH - 14),
          const Radius.circular(3.5),
        );
        canvas.drawRRect(
          inner,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[
                accent.withValues(alpha: 0.75),
                const Color(0xFF28344F),
              ],
            ).createShader(inner.outerRect),
        );
        canvas.drawRRect(
          baseRect,
          Paint()
            ..shader = LinearGradient(
              colors: <Color>[shellMid, shellTop, shellDark],
            ).createShader(baseRect.outerRect),
        );

      case AboutDeviceChassis.mini:
        final w = size.width * 0.66;
        final topH = size.height * 0.24;
        final frontH = size.height * 0.28;
        final left = (size.width - w) / 2;
        final top = size.height * 0.24;
        final full = RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, w, topH + frontH),
          const Radius.circular(14),
        );
        canvas.drawRRect(full.shift(const Offset(0, 8)), shadowPaint);
        canvas.drawRRect(
          full,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: <Color>[shellDark, shellTop, shellMid, shellDark],
            ).createShader(full.outerRect),
        );
        final topCap = RRect.fromRectAndRadius(
          Rect.fromLTWH(left + 1, top, w - 2, topH + 8),
          const Radius.circular(13),
        );
        canvas.drawRRect(
          topCap,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[shellTop, shellMid],
            ).createShader(topCap.outerRect),
        );
        final baseFoot = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            left + w * 0.08,
            top + topH + frontH - 3,
            w * 0.84,
            5,
          ),
          const Radius.circular(3),
        );
        canvas.drawRRect(baseFoot, Paint()..color = portFill);
        final portY = top + topH + frontH * 0.42;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(left + w * 0.22, portY, 3.2, 9),
            const Radius.circular(1.5),
          ),
          Paint()..color = portFill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(left + w * 0.30, portY, 3.2, 9),
            const Radius.circular(1.5),
          ),
          Paint()..color = portFill,
        );
        canvas.drawCircle(
          Offset(left + w * 0.72, portY + 5),
          1.4,
          Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.85),
        );
        canvas.drawCircle(
          Offset(left + w * 0.80, portY + 5),
          2.6,
          Paint()..color = portFill,
        );

      case AboutDeviceChassis.desktop:
        final w = size.width * 0.74;
        final h = size.height * 0.62;
        final left = (size.width - w) / 2;
        final top = size.height * 0.08;
        final footW = w * 0.34;
        final stand = Path()
          ..moveTo(left + (w - footW * 0.55) / 2, top + h - 2)
          ..lineTo(left + (w + footW * 0.55) / 2, top + h - 2)
          ..lineTo(left + (w + footW) / 2, top + h + size.height * 0.18)
          ..lineTo(left + (w - footW) / 2, top + h + size.height * 0.18)
          ..close();
        canvas.drawShadow(stand, const Color(0x33000000), 6, false);
        canvas.drawPath(
          stand,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[shellDark, shellTop],
            ).createShader(Rect.fromLTWH(left, top + h, w, size.height * 0.2)),
        );
        final frame = RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, w, h),
          const Radius.circular(8),
        );
        canvas.drawRRect(frame.shift(const Offset(0, 6)), shadowPaint);
        canvas.drawRRect(
          frame,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[shellTop, shellMid],
            ).createShader(frame.outerRect),
        );
        final bezel = RRect.fromRectAndRadius(
          Rect.fromLTWH(left + 4, top + 4, w - 8, h - 8),
          const Radius.circular(5),
        );
        canvas.drawRRect(bezel, Paint()..color = screenFill);
        final inner = RRect.fromRectAndRadius(
          Rect.fromLTWH(left + 7, top + 7, w - 14, h - 14),
          const Radius.circular(3.5),
        );
        canvas.drawRRect(
          inner,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[
                accent.withValues(alpha: 0.78),
                const Color(0xFF28344F),
              ],
            ).createShader(inner.outerRect),
        );
    }
  }

  @override
  bool shouldRepaint(covariant _ChassisPainter oldDelegate) =>
      oldDelegate.chassis != chassis ||
      oldDelegate.dark != dark ||
      oldDelegate.accent != accent;
}
