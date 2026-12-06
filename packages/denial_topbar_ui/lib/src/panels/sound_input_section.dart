import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n.dart';

final RegExp _inputProfileSuffix = RegExp(
  r'\s*\((?:Digital|Analogue|Analog|Pro|Mono|Stereo)\)\s*$',
  caseSensitive: false,
);

/// Microphone input volume, mute toggle, and device selector section rendered
/// inside [SoundPopover] backed by [microphonesProvider].
class SoundInputSection extends ConsumerWidget {
  const SoundInputSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mic = ref.watch(microphonesProvider);
    final devices =
        mic?.devices.where((d) => d.available || d.active).toList() ??
        const [];
    if (mic == null && devices.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final controller = ref.read(microphonesProvider.notifier);
    final level = (mic?.level ?? 0.0).clamp(0.0, 1.0).toDouble();
    final muted = (mic?.muted ?? false) || level <= 0.001;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const MacDivider(),
        MacSection(
          context.tr('Input'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Pressable(
                onTap: () => controller.setMuted(!(mic?.muted ?? false)),
                scale: Pressable.small,
                wash: true,
                shape: style.disc(22),
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: Center(
                    child: Icon(
                      muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                      size: 13,
                      color: muted
                          ? theme.colors.textTertiary
                          : style.accent(theme),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: Text(
                  '${(level * 100).round()}%',
                  style: BarType.caption.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textSecondary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: MacSlider(
            value: muted ? 0.0 : level,
            enabled: mic != null,
            leading: muted ? Icons.mic_off_rounded : Icons.mic_rounded,
            trailing: BarIcons.speaker1Fill,
            onChanged: controller.setLevel,
            onChangeEnd: controller.setLevel,
          ),
        ),
        if (devices.isNotEmpty) ...<Widget>[
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 140),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final device in devices)
                    MacRow(
                      leading: MacDisc(
                        icon: Icons.mic_rounded,
                        on: device.active,
                      ),
                      title: device.description.isEmpty
                          ? device.name
                          : device.description
                              .replaceFirst(_inputProfileSuffix, '')
                              .trim(),
                      onTap: device.active
                          ? null
                          : () => controller.select(device),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
