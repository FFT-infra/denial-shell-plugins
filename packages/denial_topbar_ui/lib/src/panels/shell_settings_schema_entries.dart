/// Registers canonical single-schema [KitSettingEntry] items across the 9 flat
/// Settings sections AND natural-language [KitSettingsIntent] actions for the
/// centered `Ctrl+K` Intent Command Palette.
///
/// Enforces `DESIGN.md` principles:
/// - Self-explanatory semantic value readouts (e.g. `4200K 暖白`, `1.0x 标准`)
/// - Context-aware `visibleWhen` filtering (`hasBattery`, `isMultiMonitor`, `surfaceMode`)
/// - Customizable Settings Window skins (`tahoeGlass`, `linearCraft`, `raycastDark`)
/// - Intent-driven 1-click goals backed by `kitSettingsUndo` (`Ctrl+Z`)
library;

import 'dart:async';

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_setting_schema.dart';
import 'package:denial_design/kit_settings.dart'
    show closeKitSettings, openKitSettingsPage;
import 'package:denial_design/kit_settings_undo.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/night_light.dart';
import 'package:denial_services/shell_action_envelope.dart';

import '../desktop/desktop_icons_prefs.dart';

bool _shellSchemaRegistered = false;

String _formatKelvinSemanticEn(double k) {
  final rounded = k.round();
  if (rounded <= 2700) return '${rounded}K Candle';
  if (rounded <= 3700) return '${rounded}K Warm';
  if (rounded <= 4800) return '${rounded}K Neutral';
  return '${rounded}K Daylight';
}

String _formatKelvinSemanticZh(double k) {
  final rounded = k.round();
  if (rounded <= 2700) return '${rounded}K 烛光';
  if (rounded <= 3700) return '${rounded}K 暖光';
  if (rounded <= 4800) return '${rounded}K 暖白';
  return '${rounded}K 日光';
}

String _formatSpeedSemanticEn(double speed) {
  if (speed <= 0.75) return '${speed.toStringAsFixed(1)}x Snappy';
  if (speed >= 1.35) return '${speed.toStringAsFixed(1)}x Gentle';
  return '${speed.toStringAsFixed(1)}x Default';
}

String _formatSpeedSemanticZh(double speed) {
  if (speed <= 0.75) return '${speed.toStringAsFixed(1)}x 疾速';
  if (speed >= 1.35) return '${speed.toStringAsFixed(1)}x 舒缓';
  return '${speed.toStringAsFixed(1)}x 标准';
}

String _formatPercentSemanticEn(double ratio) {
  final pct = (ratio * 100).round();
  if (pct == 100) return '100% Default';
  return '$pct%';
}

String _formatPercentSemanticZh(double ratio) {
  final pct = (ratio * 100).round();
  if (pct == 100) return '100% 标准';
  return '$pct%';
}

String _formatFrostSemanticEn(double v) {
  final pct = (v * 100).round();
  if (pct <= 25) return '$pct% Clear';
  if (pct >= 75) return '$pct% Dense';
  return '$pct% Balanced';
}

String _formatFrostSemanticZh(double v) {
  final pct = (v * 100).round();
  if (pct <= 25) return '$pct% 通透';
  if (pct >= 75) return '$pct% 浓雾';
  return '$pct% 均衡';
}

/// Registers the flagship single-schema settings catalog and natural-language
/// intent registry. Safe to call repeatedly (idempotent).
void registerShellSettingSchemaEntries() {
  if (_shellSchemaRegistered) return;
  _shellSchemaRegistered = true;

  kitSettingSchema.register(<KitSettingEntry>[
    // -------------------------------------------------------------------------
    // 1. Appearance & Wallpaper (`appearance`)
    // -------------------------------------------------------------------------
    KitSettingEntry(
      id: 'appearance.surface_mode',
      sectionId: 'appearance',
      group: 'Desktop Glass & Material',
      zhGroup: '桌面液态玻璃与材质',
      title: 'Surface Mode',
      zhTitle: '桌面表面渲染模式',
      subtitle: 'Choose Liquid Glass, frosted blur, or high-legibility solid surfaces.',
      zhSubtitle: '在液态玻璃、磨砂模糊与高清晰纯实色之间切换。',
      keywords: const <String>[
        'surface',
        'blur',
        'solid',
        'opaque',
        'frosted',
        'legible',
        '磨砂',
        '实色',
        '半透明',
        '清晰',
      ],
      kind: KitSettingKind.choice,
      defaultValue: 'auto',
      getValue: () => kitSurfaceMode.value?.name ?? 'auto',
      setValue: (v) {
        if (v == null || v == 'auto') {
          kitSurfaceMode.value = null;
        } else {
          for (final mode in KitSurfaceMode.values) {
            if (mode.name == v) {
              kitSurfaceMode.value = mode;
              break;
            }
          }
        }
      },
      choices: const <KitSettingChoice>[
        KitSettingChoice(value: 'auto', label: 'Follow Look', zhLabel: '跟随外观'),
        KitSettingChoice(
          value: 'system',
          label: 'Follow System',
          zhLabel: '跟随系统',
        ),
        KitSettingChoice(
          value: 'liquidGlass',
          label: 'Liquid Glass',
          zhLabel: '液态玻璃',
        ),
        KitSettingChoice(value: 'glass', label: 'Frosted', zhLabel: '磨砂'),
        KitSettingChoice(value: 'blur', label: 'Blur', zhLabel: '模糊'),
        KitSettingChoice(value: 'solid', label: 'Solid', zhLabel: '实色'),
      ],
      // The Material drawer renders a richer surface picker with live
      // transparency context, so this entry stays searchable only.
      renderInSection: false,
      order: 15,
    ),
    KitSettingEntry(
      id: 'appearance.glass_frost',
      sectionId: 'appearance',
      group: 'Desktop Glass & Material',
      zhGroup: '桌面液态玻璃与材质',
      title: 'Frost Intensity',
      zhTitle: '磨砂雾度',
      subtitle: 'Higher values increase milkiness and text readability.',
      zhSubtitle: '数值越高背景越柔和，浅色/彩色壁纸下文字更清晰。',
      keywords: const <String>['frost', 'opacity', 'fog', '雾度', '透明度'],
      kind: KitSettingKind.slider,
      defaultValue: KitGlassFrostNotifier.defaultValue,
      min: 0.0,
      max: 1.0,
      step: 0.05,
      visibleWhen: () => kitSurfaceMode.value != KitSurfaceMode.solid,
      valueFormatter: _formatFrostSemanticEn,
      zhValueFormatter: _formatFrostSemanticZh,
      getValue: () => kitGlassFrost.value,
      setValue: (v) {
        if (v is num) kitGlassFrost.value = v.toDouble();
      },
      // The Material drawer owns this slider so it can preview live glass while
      // dragging; the entry stays searchable and profile-exportable.
      renderInSection: false,
      order: 30,
    ),
    KitSettingEntry(
      id: 'appearance.glass_blur',
      sectionId: 'appearance',
      group: 'Desktop Glass & Material',
      zhGroup: '桌面液态玻璃与材质',
      title: 'Backdrop Blur Strength',
      zhTitle: '背景模糊强度',
      subtitle: 'Scale backdrop Gaussian blur across shell glass surfaces.',
      zhSubtitle: '调整顶栏、程序坞与浮层卡片的背景模糊倍率。',
      keywords: const <String>['blur', 'backdrop', 'sigma', '模糊'],
      kind: KitSettingKind.slider,
      defaultValue: 1.0,
      min: 0.3,
      max: 1.6,
      step: 0.05,
      visibleWhen: () => kitSurfaceMode.value != KitSurfaceMode.solid,
      valueFormatter: _formatPercentSemanticEn,
      zhValueFormatter: _formatPercentSemanticZh,
      getValue: () => kitGlassBlur.value,
      setValue: (v) {
        if (v is num) kitGlassBlur.value = v.toDouble();
      },
      renderInSection: false,
      order: 40,
    ),
    KitSettingEntry(
      id: 'appearance.glass_rim',
      sectionId: 'appearance',
      group: 'Desktop Glass & Material',
      zhGroup: '桌面液态玻璃与材质',
      title: 'Specular Edge Rim',
      zhTitle: '高光描边强度',
      subtitle: 'Control specular rim brightness around glass edges.',
      zhSubtitle: '微调液态玻璃边缘高光线的明亮度。',
      keywords: const <String>['rim', 'specular', 'border', '高光', '描边'],
      kind: KitSettingKind.slider,
      defaultValue: 1.0,
      min: 0.0,
      max: 1.8,
      step: 0.1,
      visibleWhen: () => kitSurfaceMode.value != KitSurfaceMode.solid,
      valueFormatter: _formatPercentSemanticEn,
      zhValueFormatter: _formatPercentSemanticZh,
      getValue: () => kitGlassRim.value,
      setValue: (v) {
        if (v is num) kitGlassRim.value = v.toDouble();
      },
      renderInSection: false,
      order: 50,
    ),
    KitSettingEntry(
      id: 'appearance.glass_refraction',
      sectionId: 'appearance',
      group: 'Desktop Glass & Material',
      zhGroup: '桌面液态玻璃与材质',
      title: 'Liquid Refraction',
      zhTitle: '液态折射强度',
      subtitle: 'Adjust lens distortion on Liquid Glass edges.',
      zhSubtitle: '调整液态玻璃边缘透镜折射效果。',
      keywords: const <String>['refraction', 'lens', 'liquid', '折射', '透镜'],
      kind: KitSettingKind.slider,
      defaultValue: 1.0,
      min: 0.0,
      max: 1.8,
      step: 0.1,
      visibleWhen: () => kitSurfaceMode.value != KitSurfaceMode.solid,
      valueFormatter: _formatPercentSemanticEn,
      zhValueFormatter: _formatPercentSemanticZh,
      getValue: () => kitGlassRefraction.value,
      setValue: (v) {
        if (v is num) kitGlassRefraction.value = v.toDouble();
      },
      renderInSection: false,
      order: 60,
    ),
    KitSettingEntry(
      id: 'appearance.glass_dispersion',
      sectionId: 'appearance',
      group: 'Desktop Glass & Material',
      zhGroup: '桌面液态玻璃与材质',
      title: 'Edge Dispersion',
      zhTitle: '边缘色散强度',
      subtitle: 'Add subtle chromatic prism dispersion along Liquid Glass edges.',
      zhSubtitle: '为液态玻璃边缘增加细腻的棱镜色散光感。',
      keywords: const <String>['dispersion', 'prism', 'chromatic', '色散', '棱镜'],
      kind: KitSettingKind.slider,
      defaultValue: 0.0,
      min: 0.0,
      max: 1.0,
      step: 0.05,
      visibleWhen: () => kitSurfaceMode.value != KitSurfaceMode.solid,
      valueFormatter: _formatPercentSemanticEn,
      zhValueFormatter: _formatPercentSemanticZh,
      getValue: () => kitGlassDispersion.value,
      setValue: (v) {
        if (v is num) kitGlassDispersion.value = v.toDouble();
      },
      renderInSection: false,
      order: 62,
    ),
    KitSettingEntry(
      id: 'appearance.glass_saturation',
      sectionId: 'appearance',
      group: 'Desktop Glass & Material',
      zhGroup: '桌面液态玻璃与材质',
      title: 'Backdrop Saturation Strength',
      zhTitle: '背后色彩饱和度',
      subtitle: 'Scale colour vibrancy seen through Liquid Glass surfaces.',
      zhSubtitle: '调节透过液态玻璃呈现的背景色彩鲜艳度。',
      keywords: const <String>['saturation', 'vibrancy', 'color', '饱和度', '色彩'],
      kind: KitSettingKind.slider,
      defaultValue: 1.0,
      min: 0.6,
      max: 2.0,
      step: 0.05,
      visibleWhen: () => kitSurfaceMode.value != KitSurfaceMode.solid,
      valueFormatter: _formatPercentSemanticEn,
      zhValueFormatter: _formatPercentSemanticZh,
      getValue: () => kitGlassSaturation.value,
      setValue: (v) {
        if (v is num) kitGlassSaturation.value = v.toDouble();
      },
      renderInSection: false,
      order: 64,
    ),
    KitSettingEntry(
      id: 'appearance.glass_convexity',
      sectionId: 'appearance',
      group: 'Desktop Glass & Material',
      zhGroup: '桌面液态玻璃与材质',
      title: 'Lens Convexity',
      zhTitle: '凸面透镜厚度',
      subtitle: 'Adjust 3D pillow convexity on sculptural Liquid Glass modules.',
      zhSubtitle: '调节液态玻璃模块的 3D 凸面水滴透镜感。',
      keywords: const <String>['convexity', 'pillow', 'lens', '凸面', '透镜'],
      kind: KitSettingKind.slider,
      defaultValue: 1.0,
      min: 0.0,
      max: 1.5,
      step: 0.05,
      visibleWhen: () => kitSurfaceMode.value != KitSurfaceMode.solid,
      valueFormatter: _formatPercentSemanticEn,
      zhValueFormatter: _formatPercentSemanticZh,
      getValue: () => kitGlassConvexity.value,
      setValue: (v) {
        if (v is num) kitGlassConvexity.value = v.toDouble();
      },
      renderInSection: false,
      order: 66,
    ),
    KitSettingEntry(
      id: 'appearance.dynamic_wallpaper',
      sectionId: 'appearance',
      group: 'Wallpaper & Color',
      zhGroup: '壁纸与动态取色',
      title: 'Dynamic Wallpaper Handshake',
      zhTitle: '外部动态壁纸握手',
      subtitle:
          'Lets video and dynamic wallpaper backends follow wallpaper changes over the XDG runtime signal.',
      zhSubtitle: '通过 XDG 运行时信号让视频与动态壁纸后端跟随壁纸切换。',
      keywords: const <String>[
        'wallpaper',
        'dynamic',
        'video',
        'handshake',
        '壁纸',
        '动态壁纸',
        '视频',
      ],
      kind: KitSettingKind.toggle,
      defaultValue: false,
      getValue: () => kitDynamicWallpaperEnabled.value,
      setValue: (v) {
        if (v is bool) kitDynamicWallpaperEnabled.value = v;
      },
      renderInSection: false,
      order: 70,
    ),
    KitSettingEntry(
      id: 'appearance.palette_export',
      sectionId: 'appearance',
      group: 'Wallpaper & Color',
      zhGroup: '壁纸与动态取色',
      title: 'Sync Palette to External Apps',
      zhTitle: '应用联动换肤导出',
      subtitle: 'Export active palette tokens for GTK, Kitty, Alacritty, and editors.',
      zhSubtitle: '自动导出当前配色令牌供终端、GTK 与编辑器联动换肤。',
      keywords: const <String>['export', 'gtk', 'kitty', 'theme', '换肤', '导出'],
      kind: KitSettingKind.toggle,
      defaultValue: false,
      getValue: () => kitPaletteExportEnabled.value,
      setValue: (v) {
        if (v is bool) kitPaletteExportEnabled.value = v;
      },
      renderInSection: false,
      order: 80,
    ),
    KitSettingEntry(
      id: 'appearance.motion_speed',
      sectionId: 'appearance',
      group: 'Motion & Performance',
      zhGroup: '动效与性能',
      title: 'Animation Pace',
      zhTitle: '动画节奏倍率',
      subtitle: 'Lower values feel snappier; higher values feel softer.',
      zhSubtitle: '数值越小响应越干脆，数值越大过渡越柔和。',
      keywords: const <String>['motion', 'animation', 'speed', 'spring', '动画', '动效'],
      kind: KitSettingKind.slider,
      defaultValue: 1.0,
      min: 0.5,
      max: 2.0,
      step: 0.1,
      valueFormatter: _formatSpeedSemanticEn,
      zhValueFormatter: _formatSpeedSemanticZh,
      getValue: () => kitSpeed.value,
      setValue: (v) {
        if (v is num) kitSpeed.value = v.toDouble();
      },
      renderInSection: false,
      order: 90,
    ),
    KitSettingEntry(
      id: 'appearance.shell_scale',
      sectionId: 'appearance',
      group: 'Motion & Performance',
      zhGroup: '动效与性能',
      title: 'Shell UI Scale',
      zhTitle: '桌面界面缩放',
      subtitle: 'Independent scale multiplier for bars, dock, and panels.',
      zhSubtitle: '独立调整顶栏、程序坞与弹出面板的缩放倍率。',
      keywords: const <String>['scale', 'dpi', 'zoom', 'size', '缩放', '比例'],
      kind: KitSettingKind.slider,
      defaultValue: 1.0,
      min: 0.75,
      max: 1.5,
      step: 0.05,
      valueFormatter: _formatPercentSemanticEn,
      zhValueFormatter: _formatPercentSemanticZh,
      getValue: () => kitShellScale.value ?? 1.0,
      setValue: (v) {
        if (v is num) {
          final d = v.toDouble();
          kitShellScale.value = (d - 1.0).abs() < 0.01 ? null : d;
        }
      },
      renderInSection: false,
      order: 100,
    ),
    KitSettingEntry(
      id: 'appearance.glass_battery_saver',
      sectionId: 'appearance',
      group: 'Desktop Glass & Material',
      zhGroup: '桌面液态玻璃与材质',
      title: 'Glass Battery Saver',
      zhTitle: '低电量降级玻璃效果',
      subtitle: 'Automatically reduce heavy refraction when battery drops below 25%.',
      zhSubtitle: '电量低于 25% 且未充电时自动降级高开销玻璃效果（无电池台式机自动隐藏）。',
      keywords: const <String>['battery', 'power', 'saver', '省电', '低电量'],
      kind: KitSettingKind.toggle,
      defaultValue: false,
      visibleWhen: () => kitSettingsContext.hasBattery,
      getValue: () => kitGlassBatterySaver.value,
      setValue: (v) {
        if (v is bool) kitGlassBatterySaver.value = v;
      },
      renderInSection: false,
      order: 110,
    ),

    // -------------------------------------------------------------------------
    // 2. Top Bar & Dynamic Island (`bar`) - Multi-monitor options context-aware!
    // -------------------------------------------------------------------------
    KitSettingEntry(
      id: 'bar.monitor_sync',
      sectionId: 'bar',
      group: 'Multi-Display Behavior',
      zhGroup: '多屏同步行为',
      title: 'Sync Bar Across Displays',
      zhTitle: '多屏同步顶栏配置',
      subtitle: 'Share one layout across monitors unless explicitly overridden.',
      zhSubtitle: '在所有显示器上保持一致的顶栏样式，单屏覆盖仍优先。',
      keywords: const <String>['monitor', 'display', 'sync', 'bar', '多屏', '同步'],
      kind: KitSettingKind.toggle,
      defaultValue: true,
      visibleWhen: () => kitSettingsContext.isMultiMonitor,
      getValue: () => kitMonitorSyncEnabled.value,
      setValue: (v) {
        if (v is bool) kitMonitorSyncEnabled.value = v;
      },
      order: 200,
    ),
    KitSettingEntry(
      id: 'bar.monitor_scope',
      sectionId: 'bar',
      group: 'Multi-Display Behavior',
      zhGroup: '多屏同步行为',
      title: 'Bar Display Scope',
      zhTitle: '顶栏显示范围',
      subtitle: 'Choose whether the top bar renders on all monitors, primary, or active.',
      zhSubtitle: '选择顶栏在全部显示器、仅主屏或仅当前焦点屏显示。',
      keywords: const <String>['scope', 'primary', 'active', 'monitor', '主屏', '副屏'],
      kind: KitSettingKind.choice,
      defaultValue: KitMonitorScope.all.name,
      visibleWhen: () => kitSettingsContext.isMultiMonitor,
      getValue: () => kitBarMonitorScope.value.name,
      setValue: (v) {
        if (v is String) {
          kitBarMonitorScope.value = KitMonitorScope.parse(v);
        }
      },
      choices: const <KitSettingChoice>[
        KitSettingChoice(value: 'all', label: 'All', zhLabel: '全部'),
        KitSettingChoice(value: 'primaryOnly', label: 'Primary', zhLabel: '仅主屏'),
        KitSettingChoice(value: 'activeMonitorOnly', label: 'Active', zhLabel: '跟随焦点'),
      ],
      order: 210,
    ),

    // -------------------------------------------------------------------------
    // 3. Dock (`dock`)
    // -------------------------------------------------------------------------
    KitSettingEntry(
      id: 'dock.enabled',
      sectionId: 'dock',
      group: 'Visibility',
      zhGroup: '显示与开关',
      title: 'Show Dock',
      zhTitle: '显示程序坞',
      subtitle: 'Enable or hide the desktop Dock across outputs.',
      zhSubtitle: '控制桌面程序坞的全局启用状态。',
      keywords: const <String>['dock', 'show', 'hide', 'taskbar', '程序坞', '显示'],
      kind: KitSettingKind.toggle,
      defaultValue: true,
      getValue: () => kitDockEnabled.value,
      setValue: (v) {
        if (v is bool) kitDockEnabled.value = v;
      },
      order: 300,
    ),

    // -------------------------------------------------------------------------
    // 6. Launcher (`launcher`)
    // -------------------------------------------------------------------------
    KitSettingEntry(
      id: 'launcher.use_builtin',
      sectionId: 'launcher',
      group: 'Omni Launcher',
      zhGroup: '全能启动器',
      title: 'Built-in Omni Launcher',
      zhTitle: '内置全能启动器',
      subtitle:
          'Search apps, files, clipboard history, math, wallpapers, settings, and actions in one place.',
      zhSubtitle: '在一个启动器里搜索应用、文件、剪贴板、数学换算、壁纸、设置与动作。',
      keywords: const <String>[
        'launcher',
        'omni',
        'search',
        'spotlight',
        'clipboard',
        '启动器',
        '搜索',
        '剪贴板',
      ],
      kind: KitSettingKind.toggle,
      defaultValue: true,
      getValue: () => kitUseBuiltinOmniLauncher.value,
      setValue: (v) {
        if (v is bool) kitUseBuiltinOmniLauncher.value = v;
      },
      // Rendered by the launcher page's live controls, kept searchable here.
      renderInSection: false,
      order: 600,
    ),
    KitSettingEntry(
      id: 'launcher.skin',
      sectionId: 'launcher',
      group: 'Omni Launcher',
      zhGroup: '全能启动器',
      title: 'Launcher Skin',
      zhTitle: '启动器皮肤',
      subtitle:
          'Auto follows the active preset; Spotlight, Bento, and Grid pin a layout.',
      zhSubtitle: '自动随预设切换，也可固定为聚焦搜索、便当卡片或网格图标。',
      keywords: const <String>[
        'launcher',
        'skin',
        'spotlight',
        'bento',
        'grid',
        '启动器',
        '皮肤',
        '布局',
      ],
      kind: KitSettingKind.choice,
      defaultValue: 'auto',
      getValue: () => kitOmniLauncherSkin.value,
      setValue: (v) {
        if (v is String) kitOmniLauncherSkin.value = v;
      },
      choices: const <KitSettingChoice>[
        KitSettingChoice(value: 'auto', label: 'Auto', zhLabel: '自动'),
        KitSettingChoice(value: 'spotlight', label: 'Spotlight', zhLabel: '聚焦搜索'),
        KitSettingChoice(value: 'bento', label: 'Bento', zhLabel: '便当卡片'),
        KitSettingChoice(value: 'grid', label: 'Grid', zhLabel: '网格图标'),
      ],
      // Rendered by the launcher page's live controls, kept searchable here.
      renderInSection: false,
      order: 610,
    ),

    // -------------------------------------------------------------------------
    // 7. Display & System (`system`)
    // -------------------------------------------------------------------------
    KitSettingEntry(
      id: 'system.night_light_enabled',
      sectionId: 'system',
      group: 'Display & Night Light',
      zhGroup: '显示与护眼夜览',
      title: 'Night Light',
      zhTitle: '护眼夜览',
      subtitle: 'Shift display color temperature warmer to reduce eye strain.',
      zhSubtitle: '开启暖色温护眼滤镜，减轻夜间蓝光刺激。',
      keywords: const <String>['night light', 'warm', 'blue light', '夜览', '护眼', '色温'],
      kind: KitSettingKind.toggle,
      defaultValue: false,
      getValue: () => NightLight.enabled.value,
      setValue: (v) {
        if (v is bool) unawaited(NightLight.setConfig(isEnabled: v));
      },
      // Rendered by the Night Light hero card, kept searchable only.
      renderInSection: false,
      order: 700,
    ),
    KitSettingEntry(
      id: 'system.night_light_kelvin',
      sectionId: 'system',
      group: 'Display & Night Light',
      zhGroup: '显示与护眼夜览',
      title: 'Color Temperature',
      zhTitle: '夜览色温',
      subtitle: 'Lower values feel warmer and gentler at night.',
      zhSubtitle: '数值越低越暖，推荐夜间使用 3200K 到 4000K。',
      keywords: const <String>['kelvin', 'temperature', 'warm', '色温', '暖色'],
      kind: KitSettingKind.slider,
      defaultValue: 4200,
      min: 1800,
      max: 6500,
      step: 100,
      valueFormatter: _formatKelvinSemanticEn,
      zhValueFormatter: _formatKelvinSemanticZh,
      getValue: () => NightLight.kelvin.value.round(),
      setValue: (v) {
        if (v is num) {
          unawaited(NightLight.setConfig(nextKelvin: v.toDouble()));
        }
      },
      // Rendered by the Night Light hero card, kept searchable only.
      renderInSection: false,
      order: 710,
    ),
    KitSettingEntry(
      id: 'system.language',
      sectionId: 'system',
      group: 'Region & Language',
      zhGroup: '语言与地区',
      title: 'Interface Language',
      zhTitle: '界面语言',
      subtitle: 'Follow system locale or force Simplified Chinese / English.',
      zhSubtitle: '跟随系统语言，或固定使用简体中文 / English。',
      keywords: const <String>['language', 'locale', 'chinese', 'english', '语言', '中文', '英文'],
      kind: KitSettingKind.choice,
      defaultValue: '',
      getValue: () => kitLocaleOverride.value,
      setValue: (v) {
        if (v is String) setKitLocaleOverride(v);
      },
      choices: const <KitSettingChoice>[
        KitSettingChoice(value: '', label: 'System', zhLabel: '跟随系统'),
        KitSettingChoice(value: 'zh', label: '简体中文', zhLabel: '简体中文'),
        KitSettingChoice(value: 'en', label: 'English', zhLabel: 'English'),
      ],
      order: 720,
    ),
    KitSettingEntry(
      id: 'system.caffeine_toggle',
      sectionId: 'system',
      group: 'Power & Screen',
      zhGroup: '电源与防休眠',
      title: 'Toggle Caffeine (Keep Awake)',
      zhTitle: '切换防休眠（咖啡因）',
      subtitle: 'Temporarily prevent screen dim and idle sleep.',
      zhSubtitle: '临时阻止屏幕熄灭或系统进入休眠。',
      keywords: const <String>['caffeine', 'sleep', 'awake', 'power', '防休眠', '咖啡因', '电源'],
      kind: KitSettingKind.action,
      defaultValue: null,
      actionLabel: 'Toggle',
      zhActionLabel: '切换',
      getValue: () => null,
      setValue: (_) => unawaited(
        shellActions.dispatch(
          const ShellActionEnvelope(id: 'power.caffeine_toggle'),
        ),
      ),
      order: 730,
    ),
  ]);

  // ---------------------------------------------------------------------------
  // Natural-Language Intent Catalog (`Ctrl+K` Intent-Driven Actions)
  // ---------------------------------------------------------------------------
  kitSettingsIntents.register(<KitSettingsIntent>[
    KitSettingsIntent(
      id: 'intent.eye_care',
      title: 'Warm Eye-Care Mode (3400K)',
      zhTitle: '开启护眼暖光模式（3400K）',
      subtitle: 'Enable Night Light with gentle warm color temperature immediately',
      zhSubtitle: '立即开启护眼夜览并将色温调至舒适的 3400K 暖光（可 Ctrl+Z 撤销）',
      iconName: 'sun.max.fill',
      featured: true,
      sectionId: 'system',
      phrases: const <String>[
        '太亮了',
        '刺眼',
        '护眼',
        '眼睛累',
        '夜览',
        '暖色',
        '晚上',
        'too bright',
        'eye strain',
        'night light',
        'warm',
      ],
      onExecute: () {
        final prevOn = NightLight.enabled.value;
        final prevK = NightLight.kelvin.value;
        unawaited(NightLight.setConfig(isEnabled: true, nextKelvin: 3400.0));
        kitSettingSchema.notifyValuesChanged();
        kitSettingsUndo.push(
          KitSettingsUndoAction(
            id: 'intent.eye_care',
            label: 'Enabled warm eye-care mode (3400K)',
            zhLabel: '已开启护眼暖光（3400K）',
            undo: () {
              unawaited(
                NightLight.setConfig(isEnabled: prevOn, nextKelvin: prevK),
              );
              kitSettingSchema.notifyValuesChanged();
            },
            redo: () {
              unawaited(
                NightLight.setConfig(isEnabled: true, nextKelvin: 3400.0),
              );
              kitSettingSchema.notifyValuesChanged();
            },
          ),
        );
      },
    ),
    KitSettingsIntent(
      id: 'intent.battery_perf',
      title: 'Optimize for Battery & Smoothness',
      zhTitle: '省电与流畅优先优化',
      subtitle: 'Enable Glass Battery Saver and snappier 0.8x animations',
      zhSubtitle: '开启低电量降级玻璃并将动画调至干脆的 0.8x（可 Ctrl+Z 撤销）',
      iconName: 'bolt.fill',
      featured: true,
      sectionId: 'appearance',
      phrases: const <String>[
        '省电',
        '续航',
        '掉电',
        '卡顿',
        '流畅',
        '性能',
        'battery',
        'lag',
        'smooth',
        'fast',
        'power',
      ],
      onExecute: () {
        final prevSaver = kitGlassBatterySaver.value;
        final prevSpeed = kitSpeed.value;
        kitGlassBatterySaver.value = true;
        kitSpeed.value = 0.8;
        kitSettingSchema.notifyValuesChanged();
        kitSettingsUndo.push(
          KitSettingsUndoAction(
            id: 'intent.battery_perf',
            label: 'Applied battery & smoothness boost',
            zhLabel: '已应用省电与流畅优化',
            undo: () {
              kitGlassBatterySaver.value = prevSaver;
              kitSpeed.value = prevSpeed;
              kitSettingSchema.notifyValuesChanged();
            },
            redo: () {
              kitGlassBatterySaver.value = true;
              kitSpeed.value = 0.8;
              kitSettingSchema.notifyValuesChanged();
            },
          ),
        );
      },
    ),
    KitSettingsIntent(
      id: 'intent.high_legibility',
      title: 'Switch to High-Contrast Solid Surfaces',
      zhTitle: '切换高清晰纯实色表面',
      subtitle: 'Remove translucency behind bars and cards for crisp readability',
      zhSubtitle: '关闭背景透明干扰，在复杂壁纸上获得最高文字清晰度',
      iconName: 'eye.fill',
      featured: true,
      sectionId: 'appearance',
      phrases: const <String>[
        '看不清',
        '太透明',
        '文字不清',
        '实色',
        '高对比',
        '清晰',
        'legible',
        'solid',
        'readable',
        'contrast',
      ],
      onExecute: () => kitSettingSchema.setValueWithUndo(
        'appearance.surface_mode',
        'solid',
        showBanner: true,
      ),
    ),
    KitSettingsIntent(
      id: 'intent.backup_profile',
      title: 'Export or Share Single-File Profile',
      zhTitle: '导出或分享单文件配置档',
      subtitle: 'Jump to Profiles & Backup to copy or save dotfiles JSON',
      zhSubtitle: '前往「配置与备份」一键导出完整 JSON 配置档',
      iconName: 'square.and.arrow.up',
      featured: true,
      sectionId: 'profiles',
      phrases: const <String>[
        '备份',
        '导出',
        '分享',
        '换电脑',
        '配置档',
        'dotfiles',
        'backup',
        'export',
        'share',
        'profile',
      ],
      onExecute: () => openKitSettingsPage('profiles'),
    ),
    KitSettingsIntent(
      id: 'intent.persona_mac',
      title: 'Switch Desktop Persona to macOS Liquid Glass',
      zhTitle: '切换为 macOS 液态玻璃桌面人格',
      subtitle: 'Top menu bar, Dynamic Island, floating Dock, and traffic-light frames',
      zhSubtitle: '顶栏、灵动岛、波浪程序坞与左上交通灯窗口框',
      iconName: 'laptopcomputer',
      featured: true,
      sectionId: 'appearance',
      phrases: const <String>[
        'macos',
        'mac',
        '苹果',
        '液态玻璃',
        '灵动岛',
        '程序坞',
        'persona',
      ],
      onExecute: () => unawaited(
        shellActions.dispatch(
          const ShellActionEnvelope(
            id: 'shell.apply_manifest',
            params: <String, Object?>{'manifestId': 'mac'},
          ),
        ),
      ),
    ),
    if (shellManifestRegistry.resolve('taskbar') != null)
      KitSettingsIntent(
        id: 'intent.persona_windows',
        title: 'Switch Desktop Persona to Windows 11 Taskbar',
        zhTitle: '切换为 Windows 11 任务栏桌面人格',
        subtitle: 'Bottom 48px taskbar, Start menu, Win+X, and Fluent caption frames',
        zhSubtitle: '底部 48px 任务栏、开始菜单、Win+X 与 Fluent 标题栏',
        iconName: 'rectangle.dock',
        featured: true,
        sectionId: 'appearance',
        phrases: const <String>[
          'windows',
          'win11',
          'taskbar',
          '任务栏',
          '开始菜单',
          'fluent',
        ],
        onExecute: () => unawaited(
          shellActions.dispatch(
            const ShellActionEnvelope(
              id: 'shell.apply_manifest',
              params: <String, Object?>{'manifestId': 'taskbar'},
            ),
          ),
        ),
      ),
    if (shellManifestRegistry.resolve('omarchy') != null)
      KitSettingsIntent(
        id: 'intent.persona_omarchy',
        title: 'Switch Desktop Persona to Omarchy Tiling',
        zhTitle: '切换为 Omarchy 极简平铺桌面人格',
        subtitle: 'Sharp 26px monochrome bar, terminal launcher, and accent tiling frame',
        zhSubtitle: '26px 高对比极简顶栏、终端风启动器与高亮平铺窗口框',
        iconName: 'terminal',
        featured: true,
        sectionId: 'appearance',
        phrases: const <String>[
          'omarchy',
          'tiling',
          'waybar',
          '极简',
          '平铺',
          '键盘',
          '终端',
        ],
        onExecute: () => unawaited(
          shellActions.dispatch(
            const ShellActionEnvelope(
              id: 'shell.apply_manifest',
              params: <String, Object?>{'manifestId': 'omarchy'},
            ),
          ),
        ),
      ),
    KitSettingsIntent(
      id: 'intent.reset_all',
      title: 'Reset All Customized Settings (Undoable)',
      zhTitle: '一键恢复全部默认设置（可撤销）',
      subtitle: 'Restore every schema setting immediately without a confirmation popup',
      zhSubtitle: '免弹窗立即重置所有自定义项，8 秒内可随时 Ctrl+Z 撤回',
      iconName: 'arrow.counterclockwise',
      sectionId: 'profiles',
      phrases: const <String>[
        '调乱了',
        '恢复默认',
        '还原',
        '重置',
        '出厂',
        'reset',
        'restore',
        'default',
      ],
      onExecute: () => kitSettingSchema.resetAll(),
    ),
    KitSettingsIntent(
      id: 'intent.edit_desktop',
      title: 'Edit Desktop Layout Live',
      zhTitle: '实时拖拽编辑桌面布局',
      subtitle: 'Arrange bars, dock, and desktop widgets directly on screen',
      zhSubtitle: '关闭设置窗并进入实景拖拽排布模式',
      iconName: 'paintbrush.fill',
      phrases: const <String>[
        '排版',
        '拖动',
        '小组件',
        '编辑桌面',
        'edit desktop',
        'layout',
        'widgets',
      ],
      onExecute: () {
        closeKitSettings();
        kitDesktopEditMode.value = true;
      },
    ),
    KitSettingsIntent(
      id: 'intent.toggle_dark_light',
      title: 'Toggle Dark / Light Appearance',
      zhTitle: '切换深色 / 浅色外观',
      subtitle: 'Switch between dark and light desktop color schemes immediately',
      zhSubtitle: '立即在深色和浅色模式之间切换',
      iconName: 'moon.fill',
      featured: true,
      sectionId: 'appearance',
      phrases: const <String>[
        '深色',
        '暗色',
        '暗黑',
        '浅色',
        '亮色',
        '夜间模式',
        '白昼',
        'dark',
        'light',
        'theme',
      ],
      onExecute: () => unawaited(
        shellActions.dispatch(const ShellActionEnvelope(id: 'theme.toggle')),
      ),
    ),
    KitSettingsIntent(
      id: 'intent.switch_language',
      title: 'Switch Interface Language (Chinese / English)',
      zhTitle: '切换界面语言 (简体中文 / English)',
      subtitle: 'Toggle shell and system interface language immediately',
      zhSubtitle: '立即在中英文之间切换插件与系统语言',
      iconName: 'globe',
      sectionId: 'system',
      phrases: const <String>[
        '语言',
        '中文',
        '英文',
        '英语',
        '汉化',
        '翻译',
        'language',
        'english',
        'chinese',
        'locale',
      ],
      onExecute: () {
        final next = kitIsChineseNoContext() ? 'en' : 'zh';
        kitLocaleOverride.value = next;
        kitSettingSchema.notifyValuesChanged();
      },
    ),
    KitSettingsIntent(
      id: 'intent.desktop_icons_toggle',
      title: 'Show or Hide Desktop File Icons',
      zhTitle: '显示 / 隐藏桌面文件图标',
      subtitle: 'Toggle desktop files, folders, and stacks visibility',
      zhSubtitle: '一键开关桌面文件与文件夹图标（可 Ctrl+Z 撤销）',
      iconName: 'folder.fill',
      sectionId: 'desktop',
      phrases: const <String>[
        '桌面图标',
        '桌面文件',
        '隐藏桌面',
        '显示桌面',
        'desktop icons',
        'desktop files',
      ],
      onExecute: () {
        final prev = kitDesktopIconsEnabled.value;
        final current = effectiveDesktopIconsEnabled(kitPreset.value);
        final next = !current;
        setKitDesktopIconsEnabled(next);
        kitSettingsUndo.push(
          KitSettingsUndoAction(
            id: 'intent.desktop_icons_toggle',
            label: next ? 'Enabled desktop icons' : 'Hidden desktop icons',
            zhLabel: next ? '已显示桌面图标' : '已隐藏桌面图标',
            undo: () => setKitDesktopIconsEnabled(prev),
            redo: () => setKitDesktopIconsEnabled(next),
          ),
        );
      },
    ),
    KitSettingsIntent(
      id: 'intent.desktop_trash_toggle',
      title: 'Show or Hide Desktop Trash Icon',
      zhTitle: '显示 / 隐藏桌面废纸篓图标',
      subtitle: 'Toggle the frosted glass Trash icon on the desktop',
      zhSubtitle: '一键开关桌面上的废纸篓 / 回收站图标',
      iconName: 'trash.fill',
      sectionId: 'desktop',
      phrases: const <String>[
        '废纸篓',
        '回收站',
        '垃圾桶',
        '废纸框',
        'trash',
        'recycle bin',
      ],
      onExecute: () {
        final prev = kitDesktopIconsShowTrash.value;
        final current = effectiveDesktopIconsShowTrash(kitPreset.value);
        final next = !current;
        setKitDesktopIconsShowTrash(next);
        kitSettingsUndo.push(
          KitSettingsUndoAction(
            id: 'intent.desktop_trash_toggle',
            label: next ? 'Shown desktop Trash' : 'Hidden desktop Trash',
            zhLabel: next ? '已显示桌面废纸篓' : '已隐藏桌面废纸篓',
            undo: () => setKitDesktopIconsShowTrash(prev),
            redo: () => setKitDesktopIconsShowTrash(next),
          ),
        );
      },
    ),
    KitSettingsIntent(
      id: 'intent.dock_autohide',
      title: 'Toggle Dock Auto-Hide',
      zhTitle: '切换程序坞自动隐藏',
      subtitle: 'Open Dock behavior settings or toggle auto-hide',
      zhSubtitle: '立即开关程序坞自动隐藏',
      iconName: 'dock.rectangle',
      sectionId: 'dock',
      phrases: const <String>[
        '程序坞',
        '自动隐藏',
        '隐藏底栏',
        'dock',
        'autohide',
        'auto hide',
      ],
      onExecute: () => unawaited(
        shellActions.dispatch(
          const ShellActionEnvelope(id: 'dock.toggle_autohide'),
        ),
      ),
    ),
    KitSettingsIntent(
      id: 'intent.shortcuts',
      title: 'Configure Plugin Keyboard Shortcuts',
      zhTitle: '配置插件全局快捷键',
      subtitle: 'Jump to live compositor shortcut bindings and conflict checker',
      zhSubtitle: '前往高级设置录制与管理 Denial 全局快捷键',
      iconName: 'keyboard',
      sectionId: 'advanced',
      phrases: const <String>[
        '快捷键',
        '热键',
        '键位',
        '按键',
        'shortcut',
        'shortcuts',
        'keybind',
        'hotkey',
      ],
      onExecute: () => openKitSettingsPage('advanced'),
    ),
  ]);
}
