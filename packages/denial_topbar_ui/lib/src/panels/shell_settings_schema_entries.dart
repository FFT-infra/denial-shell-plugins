/// Registers canonical single-schema [KitSettingEntry] items across the 9 flat
/// Settings sections (`appearance`, `bar`, `dock`, `control_center`, `desktop`,
/// `launcher`, `system`, `profiles`, `advanced`).
///
/// Every entry declared here automatically powers:
/// - Unified `kit_material` + `kit_style` controls (`KitSchemaSectionView`)
/// - Full-text Settings search with jump-to-row highlighting
/// - Per-setting modified dot & single-click Reset to Default
/// - Single-file JSON profile export / import (`kitSettingSchema.exportProfileJson`)
library;

import 'dart:async';

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_setting_schema.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/shell_action_envelope.dart';

bool _shellSchemaRegistered = false;

/// Registers the flagship single-schema settings catalog into [kitSettingSchema].
/// Safe to call repeatedly (idempotent).
void registerShellSettingSchemaEntries() {
  if (_shellSchemaRegistered) return;
  _shellSchemaRegistered = true;

  kitSettingSchema.register(<KitSettingEntry>[
    // -------------------------------------------------------------------------
    // 1. Appearance & Wallpaper (`appearance`)
    // -------------------------------------------------------------------------
    KitSettingEntry(
      id: 'appearance.glass_preset',
      sectionId: 'appearance',
      group: 'Glass & Material',
      zhGroup: '液态玻璃与材质',
      title: 'Glass Style',
      zhTitle: '玻璃材质风格',
      subtitle: 'Choose Clear, Tinted, System, or Custom optical glass.',
      zhSubtitle: '选择通透、染色、跟随系统或自定义液态玻璃参数。',
      keywords: const <String>[
        'glass',
        'clear',
        'tinted',
        'liquid',
        'material',
        '玻璃',
        '液态',
        '通透',
        '染色',
      ],
      kind: KitSettingKind.choice,
      defaultValue: KitGlassPreset.system.name,
      getValue: () => kitGlassPreset.value.name,
      setValue: (v) {
        for (final preset in KitGlassPreset.values) {
          if (preset.name == v) {
            kitGlassPreset.value = preset;
            break;
          }
        }
      },
      choices: const <KitSettingChoice>[
        KitSettingChoice(value: 'system', label: 'System', zhLabel: '系统'),
        KitSettingChoice(value: 'clear', label: 'Clear', zhLabel: '通透'),
        KitSettingChoice(value: 'tinted', label: 'Tinted', zhLabel: '染色'),
        KitSettingChoice(value: 'custom', label: 'Custom', zhLabel: '自定义'),
      ],
      order: 10,
    ),
    KitSettingEntry(
      id: 'appearance.surface_mode',
      sectionId: 'appearance',
      group: 'Glass & Material',
      zhGroup: '液态玻璃与材质',
      title: 'Surface Mode',
      zhTitle: '表面渲染模式',
      subtitle: 'Liquid Glass, frosted blur, or opaque solid surfaces.',
      zhSubtitle: '切换液态玻璃、磨砂模糊或纯实色表面。',
      keywords: const <String>[
        'surface',
        'blur',
        'solid',
        'opaque',
        'frosted',
        '磨砂',
        '实色',
        '半透明',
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
        KitSettingChoice(value: 'auto', label: 'Auto', zhLabel: '自动'),
        KitSettingChoice(value: 'liquidGlass', label: 'Glass', zhLabel: '液态玻璃'),
        KitSettingChoice(value: 'glass', label: 'Frosted', zhLabel: '磨砂'),
        KitSettingChoice(value: 'solid', label: 'Solid', zhLabel: '实色'),
      ],
      order: 20,
    ),
    KitSettingEntry(
      id: 'appearance.glass_frost',
      sectionId: 'appearance',
      group: 'Glass & Material',
      zhGroup: '液态玻璃与材质',
      title: 'Frost Intensity',
      zhTitle: '磨砂雾度',
      subtitle: 'Adjust translucent milkiness on panels and cards.',
      zhSubtitle: '微调面板与卡片的半透明雾化程度。',
      keywords: const <String>['frost', 'opacity', 'fog', '雾度', '透明度'],
      kind: KitSettingKind.slider,
      defaultValue: KitGlassFrostNotifier.defaultValue,
      min: 0.0,
      max: 1.0,
      step: 0.05,
      valueFormatter: (v) => '${(v * 100).round()}%',
      getValue: () => kitGlassFrost.value,
      setValue: (v) {
        if (v is num) kitGlassFrost.value = v.toDouble();
      },
      order: 30,
    ),
    KitSettingEntry(
      id: 'appearance.glass_blur',
      sectionId: 'appearance',
      group: 'Glass & Material',
      zhGroup: '液态玻璃与材质',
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
      valueFormatter: (v) => '${(v * 100).round()}%',
      getValue: () => kitGlassBlur.value,
      setValue: (v) {
        if (v is num) kitGlassBlur.value = v.toDouble();
      },
      order: 40,
    ),
    KitSettingEntry(
      id: 'appearance.glass_rim',
      sectionId: 'appearance',
      group: 'Glass & Material',
      zhGroup: '液态玻璃与材质',
      title: 'Specular Edge Rim',
      zhTitle: '高光描边强度',
      subtitle: 'Control specular rim brightness around glass surfaces.',
      zhSubtitle: '调整液态玻璃边缘高光线的明亮度。',
      keywords: const <String>['rim', 'specular', 'border', '高光', '描边'],
      kind: KitSettingKind.slider,
      defaultValue: 1.0,
      min: 0.0,
      max: 1.8,
      step: 0.1,
      valueFormatter: (v) => '${(v * 100).round()}%',
      getValue: () => kitGlassRim.value,
      setValue: (v) {
        if (v is num) kitGlassRim.value = v.toDouble();
      },
      order: 50,
    ),
    KitSettingEntry(
      id: 'appearance.glass_refraction',
      sectionId: 'appearance',
      group: 'Glass & Material',
      zhGroup: '液态玻璃与材质',
      title: 'Liquid Refraction',
      zhTitle: '液态折射强度',
      subtitle: 'Adjust lens distortion on macOS Liquid Glass surfaces.',
      zhSubtitle: '调整液态玻璃边缘透镜折射效果。',
      keywords: const <String>['refraction', 'lens', 'liquid', '折射', '透镜'],
      kind: KitSettingKind.slider,
      defaultValue: 1.0,
      min: 0.0,
      max: 1.8,
      step: 0.1,
      valueFormatter: (v) => '${(v * 100).round()}%',
      getValue: () => kitGlassRefraction.value,
      setValue: (v) {
        if (v is num) kitGlassRefraction.value = v.toDouble();
      },
      order: 60,
    ),
    KitSettingEntry(
      id: 'appearance.glass_battery_saver',
      sectionId: 'appearance',
      group: 'Motion & Performance',
      zhGroup: '动效与性能',
      title: 'Glass Battery Saver',
      zhTitle: '低电量降级玻璃效果',
      subtitle: 'Reduce heavy refraction when battery drops below 25%.',
      zhSubtitle: '电量低于 25% 且未充电时自动降级高开销玻璃效果。',
      keywords: const <String>['battery', 'power', 'saver', '省电', '低电量'],
      kind: KitSettingKind.toggle,
      defaultValue: false,
      getValue: () => kitGlassBatterySaver.value,
      setValue: (v) {
        if (v is bool) kitGlassBatterySaver.value = v;
      },
      order: 70,
    ),
    KitSettingEntry(
      id: 'appearance.dynamic_wallpaper',
      sectionId: 'appearance',
      group: 'Wallpaper & Color',
      zhGroup: '壁纸与动态取色',
      title: 'Dynamic Wallpaper Color Sync',
      zhTitle: '壁纸动态取色联动',
      subtitle: 'Extract HCT accent palette automatically from active wallpaper.',
      zhSubtitle: '切换壁纸时自动提取 HCT 主题强调色。',
      keywords: const <String>['wallpaper', 'hct', 'palette', 'color', '壁纸', '取色'],
      kind: KitSettingKind.toggle,
      defaultValue: true,
      getValue: () => kitDynamicWallpaperEnabled.value,
      setValue: (v) {
        if (v is bool) kitDynamicWallpaperEnabled.value = v;
      },
      order: 80,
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
      order: 90,
    ),
    KitSettingEntry(
      id: 'appearance.motion_speed',
      sectionId: 'appearance',
      group: 'Motion & Performance',
      zhGroup: '动效与性能',
      title: 'Animation Pace',
      zhTitle: '动画节奏',
      subtitle: 'Adjust shell spring and transition speed.',
      zhSubtitle: '控制全局弹簧动效与面板过渡速度。',
      keywords: const <String>['motion', 'animation', 'speed', 'spring', '动画', '动效'],
      kind: KitSettingKind.slider,
      defaultValue: 1.0,
      min: 0.5,
      max: 2.0,
      step: 0.1,
      valueFormatter: (v) => '${v.toStringAsFixed(1)}x',
      getValue: () => kitSpeed.value,
      setValue: (v) {
        if (v is num) kitSpeed.value = v.toDouble();
      },
      order: 100,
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
      valueFormatter: (v) => '${(v * 100).round()}%',
      getValue: () => kitShellScale.value ?? 1.0,
      setValue: (v) {
        if (v is num) {
          final d = v.toDouble();
          kitShellScale.value = (d - 1.0).abs() < 0.01 ? null : d;
        }
      },
      order: 110,
    ),

    // -------------------------------------------------------------------------
    // 2. Top Bar & Dynamic Island (`bar`)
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
      order: 700,
    ),
    KitSettingEntry(
      id: 'system.night_light_kelvin',
      sectionId: 'system',
      group: 'Display & Night Light',
      zhGroup: '显示与护眼夜览',
      title: 'Color Temperature',
      zhTitle: '夜览色温',
      subtitle: 'Adjust warmness from 1800K candle glow to 6500K daylight.',
      zhSubtitle: '调节屏幕暖色调（数值越低越暖）。',
      keywords: const <String>['kelvin', 'temperature', 'warm', '色温', '暖色'],
      kind: KitSettingKind.slider,
      defaultValue: 4200,
      min: 1800,
      max: 6500,
      step: 100,
      unit: 'K',
      getValue: () => NightLight.kelvin.value.round(),
      setValue: (v) {
        if (v is num) {
          unawaited(NightLight.setConfig(nextKelvin: v.toDouble()));
        }
      },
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
        if (v is String) kitLocaleOverride.value = v;
      },
      choices: const <KitSettingChoice>[
        KitSettingChoice(value: '', label: 'System', zhLabel: '跟随系统'),
        KitSettingChoice(value: 'zh', label: '中文', zhLabel: '简体中文'),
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
}
