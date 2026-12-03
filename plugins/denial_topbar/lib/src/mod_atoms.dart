import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_shell_kit/kit_controls.dart';
import 'package:denial_shell_kit/kit_l10n.dart';
import 'package:denial_shell_kit/kit_module_runtime.dart';
import 'package:denial_shell_kit/kit_module_schema.dart';
import 'package:denial_shell_kit/kit_pressable.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:denial_shell_kit/kit_widgets.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_audio_spectrum.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_services/caffeine.dart';
import 'panels/calendar_widget.dart';

bool _topbarAtomsRegistered = false;

/// Registers native system capability atoms (`LocalWidgetLibrary` equivalent)
/// into [kitModAtoms] so declarative custom modules can compose real shell
/// controls without duplicating backend logic.
void registerTopbarModAtoms(ShellServices services) {
  if (_topbarAtomsRegistered) return;
  _topbarAtomsRegistered = true;
  kitModAtoms.registerAll(<KitModAtomSpec>[
    KitModAtomSpec(
      id: 'audio.slider',
      label: 'Volume Slider',
      zhLabel: '音量滑块',
      icon: 'speaker.wave.3.fill',
      description: 'Live system output volume slider with mute state',
      builder: (context, {required host, required options, required compact}) =>
          _AudioSliderAtom(services: services, compact: compact),
    ),
    KitModAtomSpec(
      id: 'display.slider',
      label: 'Brightness Slider',
      zhLabel: '亮度滑块',
      icon: 'sun.max.fill',
      description: 'Main display backlight brightness slider',
      builder: (context, {required host, required options, required compact}) =>
          _DisplaySliderAtom(compact: compact),
    ),
    KitModAtomSpec(
      id: 'wifi.toggle',
      label: 'Wi-Fi Switch',
      zhLabel: 'Wi-Fi 开关',
      icon: 'wifi',
      description: 'Toggle wireless radio and display connected SSID',
      builder: (context, {required host, required options, required compact}) =>
          _WifiToggleAtom(services: services, compact: compact),
    ),
    KitModAtomSpec(
      id: 'bluetooth.toggle',
      label: 'Bluetooth Switch',
      zhLabel: '蓝牙开关',
      icon: 'bluetooth',
      description: 'Toggle Bluetooth radio and show connected devices',
      builder: (context, {required host, required options, required compact}) =>
          _BluetoothToggleAtom(compact: compact),
    ),
    KitModAtomSpec(
      id: 'focus.toggle',
      label: 'Focus / DND',
      zhLabel: '专注模式开关',
      icon: 'moon.fill',
      description: 'Toggle Do Not Disturb notification silencing',
      builder: (context, {required host, required options, required compact}) =>
          _FocusToggleAtom(compact: compact),
    ),
    KitModAtomSpec(
      id: 'caffeine.toggle',
      label: 'Caffeine Switch',
      zhLabel: '防休眠开关',
      icon: 'flame.fill',
      description: 'Toggle display sleep inhibition lock',
      builder: (context, {required host, required options, required compact}) =>
          _CaffeineToggleAtom(compact: compact),
    ),
    KitModAtomSpec(
      id: 'media.player',
      label: 'Media Player',
      zhLabel: '媒体播放器',
      icon: 'play.fill',
      description: 'Now-playing track metadata and transport controls',
      builder: (context, {required host, required options, required compact}) =>
          _MediaPlayerAtom(services: services, compact: compact),
    ),
    KitModAtomSpec(
      id: 'audio.spectrum',
      label: 'Audio Spectrum',
      zhLabel: '实时音频频谱',
      icon: 'waveform',
      description: 'Zero-idle real-time PipeWire audio frequency visualizer',
      builder: (context, {required host, required options, required compact}) =>
          BarAudioSpectrumPill(
            services: services,
            ink: context.shellTheme.colors.textPrimary,
            bandCount: (options['bands'] as num?)?.round() ?? (compact ? 10 : 14),
            width: (options['width'] as num?)?.toDouble() ?? (compact ? 52 : 96),
            style: options['style'] as String? ?? 'bars',
            hideWhenIdle: options['hideWhenIdle'] is bool
                ? options['hideWhenIdle'] as bool
                : false,
            captureAllAudio: options['captureAllAudio'] is bool
                ? options['captureAllAudio'] as bool
                : false,
            useAccent: options['useAccent'] is bool
                ? options['useAccent'] as bool
                : true,
          ),
    ),
    KitModAtomSpec(
      id: 'calendar.month',
      label: 'Calendar Card',
      zhLabel: '日期月历组件',
      icon: 'calendar',
      description: 'Native today badge or month calendar card',
      builder: (context, {required host, required options, required compact}) =>
          _CalendarAtom(compact: compact, host: host, options: options),
    ),
    KitModAtomSpec(
      id: 'clock.analog',
      label: 'Analog Clock',
      zhLabel: '指针时钟表盘',
      icon: 'clock',
      description: 'Live smooth-sweeping analog clock face',
      builder: (context, {required host, required options, required compact}) =>
          _AnalogClockAtom(compact: compact),
    ),
    KitModAtomSpec(
      id: 'battery.ring',
      label: 'Battery Ring',
      zhLabel: '电池环形仪',
      icon: 'battery.full',
      description: 'Circular battery charge gauge with charging indicator',
      builder: (context, {required host, required options, required compact}) =>
          _BatteryRingAtom(services: services, compact: compact),
    ),
  ]);
}

class _AudioSliderAtom extends ConsumerWidget {
  const _AudioSliderAtom({required this.services, required this.compact});

  final ShellServices services;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final volume = ref.watch(services.volume);
    final available = ref.watch(services.volumeAvailable);
    final icon = volume <= 0.01 ? BarIcons.volumeMute : BarIcons.volumeUp;
    final pct = '${(volume * 100).round()}%';

    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 14, color: theme.colors.textPrimary),
          const SizedBox(width: 5),
          Text(
            pct,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: theme.colors.textPrimary,
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(icon, size: 14, color: theme.colors.textSecondary),
            const SizedBox(width: 6),
            Text(
              kitIsChinese(context) ? '音量' : 'Sound',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: theme.colors.textPrimary,
              ),
            ),
            const Spacer(),
            Text(
              pct,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: theme.colors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        KitSlider(
          value: volume.clamp(0.0, 1.0),
          enabled: available,
          inList: true,
          onChangeStart: services.beginVolumeInteraction,
          onChanged: services.setVolume,
          onChangeEnd: services.commitVolume,
        ),
      ],
    );
  }
}

class _DisplaySliderAtom extends ConsumerWidget {
  const _DisplaySliderAtom({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final output = ref.watch(displayLayoutProvider)?.mainOutput;
    final level = output == null
        ? null
        : ref.watch(
            displayBrightnessProvider.select((s) => s.levels[output.monitorId]),
          );
    final val = (level ?? 1.0).clamp(0.0, 1.0);
    final pct = '${(val * 100).round()}%';

    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(BarIcons.sunMax, size: 14, color: theme.colors.textPrimary),
          const SizedBox(width: 5),
          Text(
            pct,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: theme.colors.textPrimary,
            ),
          ),
        ],
      );
    }

    final brightness = ref.read(displayBrightnessProvider.notifier);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(BarIcons.sunMax, size: 14, color: theme.colors.textSecondary),
            const SizedBox(width: 6),
            Text(
              kitIsChinese(context) ? '亮度' : 'Display',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: theme.colors.textPrimary,
              ),
            ),
            const Spacer(),
            Text(
              pct,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: theme.colors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        KitSlider(
          value: val,
          enabled: output != null && level != null,
          inList: true,
          onChanged: (v) {
            if (output != null) brightness.setLevel(output, v);
          },
          onChangeEnd: (v) {
            if (output != null) brightness.commitLevel(output, v);
          },
        ),
      ],
    );
  }
}

class _AtomToggleTile extends StatelessWidget {
  const _AtomToggleTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.on,
    required this.compact,
    required this.onToggle,
    this.enabled = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool on;
  final bool compact;
  final bool enabled;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);

    if (compact) {
      return Pressable(
        onTap: enabled ? onToggle : null,
        scale: Pressable.small,
        shape: BorderRadius.circular(style.pill(22)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: 13.5,
                color: on ? accent : theme.colors.textSecondary,
              ),
              const SizedBox(width: 5),
              Text(
                subtitle.isNotEmpty ? subtitle : title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: theme.colors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      children: <Widget>[
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on
                ? accent
                : theme.colors.textPrimary.withValues(alpha: 0.12),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 14,
            color: on ? style.onAccent(theme) : theme.colors.textPrimary,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colors.textPrimary,
                ),
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.colors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        KitSwitch(
          value: on,
          onChanged: enabled ? (_) => onToggle() : null,
        ),
      ],
    );
  }
}

class _WifiToggleAtom extends ConsumerWidget {
  const _WifiToggleAtom({required this.services, required this.compact});

  final ShellServices services;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(
      networkConnectivityProvider.select((s) => s.snapshot.wirelessEnabled),
    );
    final ssid = ref.watch(services.connectedWifi)?.ssid ?? '';
    final zh = kitIsChinese(context);
    return _AtomToggleTile(
      icon: on ? BarIcons.wifi : BarIcons.wifiSlash,
      title: 'Wi-Fi',
      subtitle: on ? (ssid.isNotEmpty ? ssid : (zh ? '已开启' : 'On')) : (zh ? '已关闭' : 'Off'),
      on: on,
      compact: compact,
      onToggle: () {
        unawaited(
          ref.read(networkConnectivityProvider.notifier).setWirelessEnabled(!on),
        );
      },
    );
  }
}

class _BluetoothToggleAtom extends ConsumerWidget {
  const _BluetoothToggleAtom({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bt = ref.watch(bluetoothProvider);
    final zh = kitIsChinese(context);
    final connected = bt.devices.where((d) => d.connected).length;
    final sub = !bt.available
        ? (zh ? '不可用' : 'Unavailable')
        : !bt.powered
        ? (zh ? '已关闭' : 'Off')
        : connected > 0
        ? (zh ? '已连接 $connected 台' : '$connected connected')
        : (zh ? '已开启' : 'On');
    return _AtomToggleTile(
      icon: BarIcons.bluetooth,
      title: zh ? '蓝牙' : 'Bluetooth',
      subtitle: sub,
      on: bt.powered,
      enabled: bt.available,
      compact: compact,
      onToggle: () => ref.read(bluetoothProvider.notifier).togglePower(),
    );
  }
}

class _FocusToggleAtom extends ConsumerWidget {
  const _FocusToggleAtom({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final zh = kitIsChinese(context);
    return _AtomToggleTile(
      icon: BarIcons.bellSlash,
      title: zh ? '专注模式' : 'Focus',
      subtitle: dnd ? (zh ? '勿扰已开' : 'DND On') : (zh ? '未开启' : 'Off'),
      on: dnd,
      compact: compact,
      onToggle: () =>
          ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb(),
    );
  }
}

class _CaffeineToggleAtom extends ConsumerWidget {
  const _CaffeineToggleAtom({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(caffeineProvider.select((s) => s.active));
    final zh = kitIsChinese(context);
    return _AtomToggleTile(
      icon: BarIcons.bellFill,
      title: zh ? '防休眠' : 'Caffeine',
      subtitle: active ? (zh ? '保持唤醒' : 'Awake') : (zh ? '未启用' : 'Off'),
      on: active,
      compact: compact,
      onToggle: () => unawaited(ref.read(caffeineProvider.notifier).toggle()),
    );
  }
}

class _MediaPlayerAtom extends ConsumerWidget {
  const _MediaPlayerAtom({required this.services, required this.compact});

  final ShellServices services;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final playback = ref.watch(services.media).value;
    final commands = ref.watch(services.mediaCommands);
    final playing = playback?.playing ?? false;
    final title = playback?.title ?? '';
    final artist = playback?.artistLabel ?? '';
    final zh = kitIsChinese(context);
    final displayTitle = title.isNotEmpty
        ? title
        : (zh ? '未在播放' : 'Not Playing');

    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Pressable(
            onTap: commands.playPause,
            scale: Pressable.small,
            child: Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: 15,
              color: playing ? style.accent(theme) : theme.colors.textPrimary,
            ),
          ),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: Text(
              displayTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: theme.colors.textPrimary,
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          displayTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: theme.colors.textPrimary,
          ),
        ),
        if (artist.isNotEmpty) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: theme.colors.textSecondary,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Pressable(
              onTap: (playback?.canGoPrevious ?? true) ? commands.previous : null,
              scale: Pressable.small,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  Icons.skip_previous_rounded,
                  size: 18,
                  color: theme.colors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Pressable(
              onTap: commands.playPause,
              scale: Pressable.small,
              shape: const BorderRadius.all(Radius.circular(18)),
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: playing
                      ? style.accent(theme)
                      : theme.colors.textPrimary.withValues(alpha: 0.14),
                ),
                alignment: Alignment.center,
                child: Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 18,
                  color: playing
                      ? style.onAccent(theme)
                      : theme.colors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Pressable(
              onTap: (playback?.canGoNext ?? true) ? commands.next : null,
              scale: Pressable.small,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  Icons.skip_next_rounded,
                  size: 18,
                  color: theme.colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CalendarAtom extends ConsumerWidget {
  const _CalendarAtom({
    required this.compact,
    required this.host,
    required this.options,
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
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: context.shellTheme.colors.textPrimary,
        ),
      );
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

class _AnalogClockAtom extends ConsumerWidget {
  const _AnalogClockAtom({required this.compact});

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

class _BatteryRingAtom extends ConsumerWidget {
  const _BatteryRingAtom({required this.services, required this.compact});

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
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: theme.colors.textPrimary,
              ),
            )
          else if (battery.charging)
            Icon(BarIcons.boltFill, size: 10, color: ringColor)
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
