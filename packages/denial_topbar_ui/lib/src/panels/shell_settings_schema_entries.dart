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
import 'package:denial_design/kit_settings_theme.dart';
import 'package:denial_design/kit_settings_undo.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/shell_action_envelope.dart';

bool _shellSchemaRegistered = false;

String _formatKelvinSemantic(double k) {
  final rounded = k.round();
  if (rounded <= 2700) return '${rounded}K 烛光';
  if (rounded <= 3700) return '${rounded}K 暖光';
  if (rounded <= 4800) return '${rounded}K 暖白';
  return '${rounded}K 日光';
}

String _formatSpeedSemantic(double speed) {
  if (speed <= 0.75) return '${speed.toStringAsFixed(1)}x 疾速';
  if (speed >= 1.35) return '${speed.toStringAsFixed(1)}x 舒缓';
  return '${speed.toStringAsFixed(1)}x 标准';
}

String _formatPercentSemantic(double ratio) {
  final pct = (ratio * 100).round();
  if (pct == 100) return '100% 标准';
  return '$pct%';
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
      id: 'appearance.settings_style',
      sectionId: 'appearance',
      group: 'Settings Window Appearance',
      zhGroup: '设置窗口外观',
      title: 'Settings Window Style',
      zhTitle: '设置窗口视觉风格',
      subtitle: 'Switch instantly between Tahoe two-layer glass, Linear precision, and Raycast obsidian.',
      zhSubtitle: '实时切换设置窗口自身外观：Tahoe 双层玻璃、Linear 精密极简或 Raycast 指令暗黑。',
      keywords: const <String>[
        'settings',
        'theme',
        'tahoe',
        'linear',
        'raycast',
        'skin',
        '设置外观',
        '设置皮肤',
        '极简',
        '暗黑',
      ],
      kind: KitSettingKind.choice,
      defaultValue: KitSettingsVisualStyle.tahoeGlass.key,
      renderInSection: false,
      getValue: () => kitSettingsVisualStyle.value.key,
      setValue: (v) {
        if (v is String) {
          kitSettingsVisualStyle.value = KitSettingsVisualStyle.parse(v);
        }
      },
      choices: const <KitSettingChoice>[
        KitSettingChoice(
          value: 'tahoeGlass',
          label: 'Tahoe Glass',
          zhLabel: 'Tahoe 双层',
        ),
        KitSettingChoice(
          value: 'linearCraft',
          label: 'Linear Craft',
          zhLabel: 'Linear 极简',
        ),
        KitSettingChoice(
          value: 'raycastDark',
          label: 'Raycast Dark',
          zhLabel: 'Raycast 暗黑',
        ),
      ],
      order: 5,
    ),
    KitSettingEntry(
      id: 'appearance.settings_density',
      sectionId: 'appearance',
      group: 'Settings Window Appearance',
      zhGroup: '设置窗口外观',
      title: 'Settings Spacing Density',
      zhTitle: '设置窗口信息密度',
      subtitle: 'Tune vertical spacing of settings rows and section cards.',
      zhSubtitle: '调节设置行与卡片的紧凑度（紧凑 / 标准 / 舒展）。',
      keywords: const <String>['density', 'compact', 'airy', 'spacing', '密度', '紧凑', '舒展'],
      kind: KitSettingKind.choice,
      defaultValue: KitSettingsDensity.standard.key,
      getValue: () => kitSettingsDensity.value.key,
      setValue: (v) {
        if (v is String) {
          kitSettingsDensity.value = KitSettingsDensity.parse(v);
        }
      },
      choices: const <KitSettingChoice>[
        KitSettingChoice(value: 'compact', label: 'Compact', zhLabel: '紧凑'),
        KitSettingChoice(value: 'standard', label: 'Standard', zhLabel: '标准'),
        KitSettingChoice(value: 'airy', label: 'Airy', zhLabel: '舒展'),
      ],
      order: 8,
    ),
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
        KitSettingChoice(value: 'auto', label: 'Auto', zhLabel: '自动'),
        KitSettingChoice(value: 'liquidGlass', label: 'Glass', zhLabel: '液态玻璃'),
        KitSettingChoice(value: 'glass', label: 'Frosted', zhLabel: '磨砂'),
        KitSettingChoice(value: 'solid', label: 'Solid', zhLabel: '实色'),
      ],
      order: 15,
    ),
    KitSettingEntry(
      id: 'appearance.glass_preset',
      sectionId: 'appearance',
      group: 'Desktop Glass & Material',
      zhGroup: '桌面液态玻璃与材质',
      title: 'Glass Style',
      zhTitle: '液态玻璃曲线',
      subtitle: 'Clear for airy translucency, Tinted for stronger contrast over busy wallpapers.',
      zhSubtitle: '通透更轻盈，染色在花哨壁纸上文字对比度更高。',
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
      visibleWhen: () => kitSurfaceMode.value != KitSurfaceMode.solid,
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
        KitSettingChoice(value: 'system', label: 'System', zhLabel: '跟随系统'),
        KitSettingChoice(value: 'clear', label: 'Clear', zhLabel: '通透'),
        KitSettingChoice(value: 'tinted', label: 'Tinted', zhLabel: '染色'),
        KitSettingChoice(value: 'custom', label: 'Custom', zhLabel: '自定义'),
      ],
      order: 20,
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
      valueFormatter: (v) {
        final pct = (v * 100).round();
        if (pct <= 25) return '$pct% 通透';
        if (pct >= 75) return '$pct% 浓雾';
        return '$pct% 均衡';
      },
      getValue: () => kitGlassFrost.value,
      setValue: (v) {
        if (v is num) kitGlassFrost.value = v.toDouble();
      },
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
      valueFormatter: _formatPercentSemantic,
      getValue: () => kitGlassBlur.value,
      setValue: (v) {
        if (v is num) kitGlassBlur.value = v.toDouble();
      },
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
      valueFormatter: _formatPercentSemantic,
      getValue: () => kitGlassRim.value,
      setValue: (v) {
        if (v is num) kitGlassRim.value = v.toDouble();
      },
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
      valueFormatter: _formatPercentSemantic,
      getValue: () => kitGlassRefraction.value,
      setValue: (v) {
        if (v is num) kitGlassRefraction.value = v.toDouble();
      },
      order: 60,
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
      valueFormatter: _formatSpeedSemantic,
      getValue: () => kitSpeed.value,
      setValue: (v) {
        if (v is num) kitSpeed.value = v.toDouble();
      },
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
      valueFormatter: _formatPercentSemantic,
      getValue: () => kitShellScale.value ?? 1.0,
      setValue: (v) {
        if (v is num) {
          final d = v.toDouble();
          kitShellScale.value = (d - 1.0).abs() < 0.01 ? null : d;
        }
      },
      order: 100,
    ),
    KitSettingEntry(
      id: 'appearance.glass_battery_saver',
      sectionId: 'appearance',
      group: 'Motion & Performance',
      zhGroup: '动效与性能',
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
      subtitle: 'Lower values feel warmer and gentler at night.',
      zhSubtitle: '数值越低越暖，推荐夜间使用 3200K 到 4000K。',
      keywords: const <String>['kelvin', 'temperature', 'warm', '色温', '暖色'],
      kind: KitSettingKind.slider,
      defaultValue: 4200,
      min: 1800,
      max: 6500,
      step: 100,
      valueFormatter: _formatKelvinSemantic,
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
      id: 'intent.settings_linear',
      title: 'Use Linear Precision Settings Skin',
      zhTitle: '设置窗口切为 Linear 精密极简风',
      subtitle: 'Matte 4-step luminance ladder with crisp 1px hairlines',
      zhSubtitle: '4 级明度阶梯 + 1px 细线无模糊，阅读效率最高',
      iconName: 'square.grid.2x2',
      featured: true,
      sectionId: 'appearance',
      phrases: const <String>[
        'linear',
        '极简',
        '细线',
        '设置皮肤',
        '设置外观',
        'settings theme',
        'minimal',
      ],
      onExecute: () => kitSettingSchema.setValueWithUndo(
        'appearance.settings_style',
        KitSettingsVisualStyle.linearCraft.key,
        showBanner: true,
      ),
    ),
    KitSettingsIntent(
      id: 'intent.settings_raycast',
      title: 'Use Raycast Command Dark Settings Skin',
      zhTitle: '设置窗口切为 Raycast 指令暗黑风',
      subtitle: 'Deep obsidian canvas with high-contrast cards and keycaps',
      zhSubtitle: '深黑高对比指令面板风，凸显键帽与焦点步进',
      iconName: 'command',
      sectionId: 'appearance',
      phrases: const <String>[
        'raycast',
        '指令暗黑',
        '深黑',
        '设置皮肤',
        '设置外观',
        'obsidian',
      ],
      onExecute: () => kitSettingSchema.setValueWithUndo(
        'appearance.settings_style',
        KitSettingsVisualStyle.raycastDark.key,
        showBanner: true,
      ),
    ),
    KitSettingsIntent(
      id: 'intent.settings_tahoe',
      title: 'Use Tahoe Two-Layer Glass Settings Skin',
      zhTitle: '设置窗口切为 Tahoe 双层液态玻璃风',
      subtitle: 'Frosted sidebar paired with crisp matte content cards',
      zhSubtitle: '侧栏克制磨砂玻璃 + 内容区高清晰哑光卡片（旗舰默认）',
      iconName: 'sparkles',
      sectionId: 'appearance',
      phrases: const <String>[
        'tahoe',
        '双层玻璃',
        '苹果',
        '默认皮肤',
        '设置皮肤',
        '设置外观',
        'glass',
      ],
      onExecute: () => kitSettingSchema.setValueWithUndo(
        'appearance.settings_style',
        KitSettingsVisualStyle.tahoeGlass.key,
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
  ]);
}
