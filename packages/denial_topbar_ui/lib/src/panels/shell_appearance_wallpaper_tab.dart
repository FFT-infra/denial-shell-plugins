import 'dart:async';

import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_palette.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart' show DisplayOutput;
import 'package:denial_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:denial_flutter_sdk/state.dart' show displayLayoutProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:denial_services/wallpaper_hct.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_wallpaper_strip.dart';
import '../shell_wallpaper_gallery_atom.dart';
import 'wallpaper_rotation_controller.dart';

/// Tab 1 (`wallpaper`) of canonical Hub 2 (`shell.appearance`):
/// - Inline Wallpaper Picker/Gallery
/// - Live 26-role CAM16/HCT Palette Swatch Inspector with WCAG contrast readout
/// - Dark/Light mode + Accent color + Font family controls
class ShellAppearanceWallpaperTab extends ConsumerStatefulWidget {
  const ShellAppearanceWallpaperTab({super.key});

  @override
  ConsumerState<ShellAppearanceWallpaperTab> createState() =>
      _ShellAppearanceWallpaperTabState();
}

class _ShellAppearanceWallpaperTabState
    extends ConsumerState<ShellAppearanceWallpaperTab> {
  static const List<int> _accentSwatches = <int>[
    0x0a84ff,
    0x30a46c,
    0xf5a524,
    0xff6b35,
    0xff453a,
    0xff4f9a,
    0xbf5af2,
    0x5e5ce6,
    0x63d0df,
    0x8e8e93,
  ];

  bool _rotating = false;

  @override
  void initState() {
    super.initState();
    kitStyle.addListener(_changed);
    kitWallpaperPalette.addListener(_changed);
    kitWallpaperRotateEnabled.addListener(_changed);
    kitDynamicWallpaperEnabled.addListener(_changed);
    kitWallpaperRotateMinutes.addListener(_changed);
    kitWallpaperShuffle.addListener(_changed);
    kitWallpaperTargetOutput.addListener(_changed);
  }

  @override
  void dispose() {
    kitStyle.removeListener(_changed);
    kitWallpaperPalette.removeListener(_changed);
    kitWallpaperRotateEnabled.removeListener(_changed);
    kitDynamicWallpaperEnabled.removeListener(_changed);
    kitWallpaperRotateMinutes.removeListener(_changed);
    kitWallpaperShuffle.removeListener(_changed);
    kitWallpaperTargetOutput.removeListener(_changed);
    super.dispose();
  }

  void _selectTargetOutput(String outputName, List<DisplayOutput> outputs) {
    final trimmed = outputName.trim();
    kitWallpaperTargetOutput.value = trimmed;
    final target = trimmed.isEmpty
        ? const WallpaperTarget.all()
        : WallpaperTarget.output(trimmed);
    Size targetSize = const Size(1920, 1080);
    if (trimmed.isNotEmpty) {
      for (final out in outputs) {
        if (out.name == trimmed) {
          targetSize = out.pixelSize;
          break;
        }
      }
    } else if (outputs.isNotEmpty) {
      targetSize = outputs.first.pixelSize;
    }
    ref
        .read(wallpaperControllerProvider.notifier)
        .selectTarget(target: target, targetPixelSize: targetSize);
  }

  Future<void> _rotateNow() async {
    if (_rotating) return;
    setState(() => _rotating = true);
    try {
      await WallpaperRotationController.rotateOnce(ref);
    } finally {
      if (mounted) setState(() => _rotating = false);
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _saveLookChange(Map<String, Object?> changes) {
    final current = KitStyle.byId(kitStyle.chosen).look;
    final next = current.change(changes);
    if (current.base != null) {
      final saved = kitLooks.save(next);
      if (saved != null) kitStyle.choose(saved);
    } else {
      final customId = 'custom-${current.id}';
      final existing = kitLooks.value.where((s) => s.id == customId).firstOrNull;
      final base = existing?.look ?? current;
      final saved = kitLooks.save(
        base.change(<String, Object?>{
          ...changes,
          'id': customId,
          'label': existing?.label ?? '${current.label} (Custom)',
          'base': current.id,
        }),
      );
      if (saved != null) kitStyle.choose(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final activeStyle = KitStyle.of(context);
    final shellSettings = ref.watch(shellSettingsProvider);
    final systemDark = kitSystemIsDark(shellSettings);

    final liveHct = dark
        ? BarWallpaperStripCache.latestHctDark
        : BarWallpaperStripCache.latestHctLight;
    final seedArgb = activeStyle.accent(theme).toARGB32();
    final scheme = liveHct ?? WallpaperHctScheme.fromSeed(seedArgb, dark: dark);
    final roles = scheme.roles;
    final contrast = wcagContrastRatio(scheme.onPrimary, scheme.primary);
    final surfaceContrast = wcagContrastRatio(scheme.onSurface, scheme.surface);

    final currentLook = activeStyle.look;
    final fontFamily = currentLook.fontFamily ?? '';
    final layout = ref.watch(displayLayoutProvider);
    final outputs = (layout?.outputs ?? const <DisplayOutput>[])
        .where((o) => !o.inputOnly)
        .toList(growable: false);
    final selectedOutput = kitWallpaperTargetOutput.value.trim();

    return KitSettingsScrollView(
      children: <Widget>[
        KitSettingsAnchor(
          anchorId: 'appearance.wallpaper',
          child: KitSettingsSection(
            title: zh ? '壁纸选择与动态取色' : 'Wallpaper Picker & Dynamic Seed',
            note: zh
                ? '点选任意本地壁纸立即切换桌面壁纸，并自动提取 CAM16 / HCT 26 语义色阶供外壳与 24 应用模板使用。'
                : 'Tap any local wallpaper to switch live and extract a 26-role CAM16/HCT color scheme for the shell and 24 app templates.',
            children: <Widget>[
              if (outputs.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        zh ? '目标显示器' : 'Target Display',
                        style: KitSettingsType.caption(context),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          KitSettingsChip(
                            label: zh ? '全部显示器' : 'All Displays',
                            icon: Icons.desktop_windows_rounded,
                            selected: selectedOutput.isEmpty,
                            onTap: () => _selectTargetOutput('', outputs),
                          ),
                          for (final out in outputs)
                            KitSettingsChip(
                              label: out.name,
                              icon: Icons.monitor_rounded,
                              selected: selectedOutput == out.name,
                              onTap: () =>
                                  _selectTargetOutput(out.name, outputs),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              const Padding(
                padding: EdgeInsets.all(12),
                child: ShellWallpaperGalleryAtom(
                  options: <String, Object?>{
                    'columns': 4,
                    'maxItems': 12,
                    'aspectRatio': 1.6,
                    'gap': 8.0,
                  },
                ),
              ),
            ],
          ),
        ),
        KitSettingsSection(
          title: zh ? '壁纸定时轮换' : 'Timed Wallpaper Rotation',
          note: zh
              ? '关闭时不占用任何后台定时器，开启后按设定间隔自动切换目标显示器壁纸。'
              : 'Holds zero background timers when disabled; automatically cycles wallpapers on the selected target display.',
          children: <Widget>[
            KitSettingsToggle(
              label: zh ? '启用定时自动换壁纸' : 'Enable Timed Wallpaper Rotation',
              value: kitWallpaperRotateEnabled.value,
              onReset: kitWallpaperRotateEnabled.value
                  ? () => kitWallpaperRotateEnabled.value = false
                  : null,
              onChanged: (v) => kitWallpaperRotateEnabled.value = v,
            ),
            KitSettingsAnchor(
              anchorId: 'appearance.dynamic_wallpaper',
              child: KitSettingsToggle(
                label: zh
                    ? '启用外部动态壁纸握手协议'
                    : 'Enable External Dynamic Wallpaper Handshake',
                note: zh
                    ? '关闭时零后台进程、零文件 I/O；开启后通过 XDG 运行时信号对接动态壁纸后端。'
                    : 'Zero processes and zero I/O while off; emits start/stop/apply/media handshake signals when enabled.',
                value: kitDynamicWallpaperEnabled.value,
                onReset: kitDynamicWallpaperEnabled.value
                    ? () => kitDynamicWallpaperEnabled.value = false
                    : null,
                onChanged: (v) => kitDynamicWallpaperEnabled.value = v,
              ),
            ),
            KitSettingsSegmentedRow<int>(
              label: zh ? '轮换间隔' : 'Rotation Interval',
              enabled: kitWallpaperRotateEnabled.value,
              value: const <int>[5, 15, 30, 60]
                      .contains(kitWallpaperRotateMinutes.value)
                  ? kitWallpaperRotateMinutes.value
                  : 30,
              onReset: kitWallpaperRotateMinutes.value != 30
                  ? () => kitWallpaperRotateMinutes.value = 30
                  : null,
              options: <KitSegmentOption<int>>[
                KitSegmentOption<int>(
                  value: 5,
                  label: zh ? '5 分钟' : '5m',
                ),
                KitSegmentOption<int>(
                  value: 15,
                  label: zh ? '15 分钟' : '15m',
                ),
                KitSegmentOption<int>(
                  value: 30,
                  label: zh ? '30 分钟' : '30m',
                ),
                KitSegmentOption<int>(
                  value: 60,
                  label: zh ? '60 分钟' : '60m',
                ),
              ],
              onChanged: (mins) => kitWallpaperRotateMinutes.value = mins,
            ),
            KitSettingsToggle(
              label: zh ? '随机顺序轮换' : 'Shuffle Order',
              note: zh
                  ? '关闭时按列表顺序切换下一张壁纸。'
                  : 'Steps sequentially through available wallpapers when disabled.',
              value: kitWallpaperShuffle.value,
              onReset: !kitWallpaperShuffle.value
                  ? () => kitWallpaperShuffle.value = true
                  : null,
              onChanged: (v) => kitWallpaperShuffle.value = v,
            ),
            KitSettingsActionRow(
              label: zh ? '立即轮换一张' : 'Rotate Now',
              icon: Icons.autorenew_rounded,
              trailingText: _rotating
                  ? (zh ? '切换中...' : 'Rotating...')
                  : (selectedOutput.isEmpty
                      ? (zh ? '全部显示器' : 'All Displays')
                      : selectedOutput),
              onTap: () => unawaited(_rotateNow()),
            ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '明暗模式、强调色与字体' : 'Brightness, Accent & Typography',
          children: <Widget>[
            KitSettingsSegmentedRow<bool>(
              label: zh ? '系统外观模式' : 'Appearance Mode',
              value: systemDark,
              options: <KitSegmentOption<bool>>[
                KitSegmentOption<bool>(
                  value: false,
                  label: zh ? '浅色' : 'Light',
                ),
                KitSegmentOption<bool>(
                  value: true,
                  label: zh ? '深色' : 'Dark',
                ),
              ],
              onChanged: (isDark) => setKitSystemDarkMode(ref, isDark),
            ),
            KitSettingsSegmentedRow<KitAccentSource>(
              label: zh ? '强调色来源' : 'Accent Source',
              value:
                  currentLook.palette == null &&
                      currentLook.accentSource == KitAccentSource.palette
                  ? KitAccentSource.wallpaper
                  : currentLook.accentSource,
              options: <KitSegmentOption<KitAccentSource>>[
                KitSegmentOption<KitAccentSource>(
                  value: KitAccentSource.wallpaper,
                  label: zh ? '壁纸 HCT' : 'Wallpaper HCT',
                ),
                if (currentLook.palette != null)
                  KitSegmentOption<KitAccentSource>(
                    value: KitAccentSource.palette,
                    label: zh ? '主题色板' : 'Palette',
                  ),
                KitSegmentOption<KitAccentSource>(
                  value: KitAccentSource.fixed,
                  label: zh ? '固定色' : 'Fixed',
                ),
              ],
              onChanged: (src) => _saveLookChange(<String, Object?>{
                'accent': src == KitAccentSource.fixed
                    ? kitRgbText(currentLook.accentRgb)
                    : src.name,
              }),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    zh ? '快捷强调色' : 'Quick Accent Swatches',
                    style: KitSettingsType.caption(context),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final rgb in _accentSwatches)
                        KitSettingsSwatch(
                          color: Color(0xff000000 | rgb),
                          selected:
                              currentLook.accentSource ==
                                  KitAccentSource.fixed &&
                              currentLook.accentRgb == rgb,
                          onTap: () => _saveLookChange(<String, Object?>{
                            'accent': kitRgbText(rgb),
                          }),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            KitSettingsSegmentedRow<String>(
              label: zh ? '界面字体' : 'Interface Font',
              value: (fontFamily == 'Inter' || fontFamily == 'JetBrainsMono')
                  ? fontFamily
                  : '',
              options: <KitSegmentOption<String>>[
                KitSegmentOption<String>(
                  value: '',
                  label: zh ? '系统默认' : 'System',
                ),
                const KitSegmentOption<String>(value: 'Inter', label: 'Inter'),
                const KitSegmentOption<String>(
                  value: 'JetBrainsMono',
                  label: 'JetBrains Mono',
                ),
              ],
              onChanged: (family) => _saveLookChange(<String, Object?>{
                'font': <String, Object?>{
                  'family': family.isEmpty ? null : family,
                  'package': switch (family) {
                    'Inter' => 'denial_design',
                    'JetBrainsMono' => 'denial_flutter_sdk',
                    _ => null,
                  },
                },
              }),
            ),
          ],
        ),
        KitSettingsSection(
          title: zh
              ? '实时 26 色阶 CAM16 / HCT 色卡检查器'
              : 'Live 26-Role CAM16 / HCT Palette Inspector',
          note: zh
              ? '色相 ${scheme.hue.round()}° | 色度 ${scheme.chroma.round()} | 主色对比度 ${contrast.toStringAsFixed(1)}:1 | 表面对比度 ${surfaceContrast.toStringAsFixed(1)}:1'
              : 'Hue ${scheme.hue.round()}° | Chroma ${scheme.chroma.round()} | Primary contrast ${contrast.toStringAsFixed(1)}:1 | Surface contrast ${surfaceContrast.toStringAsFixed(1)}:1',
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final entry in roles.entries)
                    _HctSwatchChip(role: entry.key, argb: entry.value),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _HctSwatchChip extends StatelessWidget {
  const _HctSwatchChip({required this.role, required this.argb});

  final String role;
  final int argb;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final color = Color(0xff000000 | (argb & 0x00ffffff));
    final hex = '#${(argb & 0x00ffffff).toRadixString(16).padLeft(6, '0')}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: theme.colors.textPrimary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(style.corner(8)),
        border: Border.all(
          color: theme.colors.textPrimary.withValues(alpha: 0.09),
          width: 0.75,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: theme.colors.textPrimary.withValues(alpha: 0.25),
                width: 0.6,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                role,
                style: KitSettingsType.note(
                  context,
                  color: theme.colors.textPrimary,
                ).copyWith(fontSize: 10.5, fontWeight: FontWeight.w500),
              ),
              Text(
                hex.toUpperCase(),
                style: KitSettingsType.note(context).copyWith(fontSize: 9.5),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
