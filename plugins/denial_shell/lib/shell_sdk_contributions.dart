@Plugin()
library;

import 'dart:async';

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/actions.dart';
import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/lock_screen.dart';
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/window_frames.dart';
import 'package:denial_flutter_sdk/window_rules.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, ShellNativeExtension, shellActions;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/shell_preset.dart' show ShellPreset;
import 'package:denial_sdk/composition.dart';
import 'package:denial_services/caffeine.dart';
import 'package:denial_services/shell_window_rules_store.dart';
import 'package:denial_services/system_telemetry.dart';
import 'package:denial_topbar_ui/denial_topbar_ui.dart'
    show ShellPersonaFrameReach, ShellPersonaWindowFrame;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/native_extension_bootstrap.dart' show bootstrapNativeExtensionsData;

/// Non-interactive lock screen status pill providing live system vitals and
/// active profile context on desktop outputs.
@Provides(ShellLockWidget)
final class DenialLockStatusWidget implements ShellLockWidget {
  const DenialLockStatusWidget();

  @override
  String get id => 'denial_shell.lock_status';

  @override
  Alignment? alignment({required bool phone}) =>
      phone ? null : Alignment.bottomCenter;

  @override
  Widget build(BuildContext context) => const _LockStatusPill();
}

class _LockStatusPill extends ConsumerWidget {
  const _LockStatusPill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final caffeine = ref.watch(caffeineProvider);
    final telemetry = ref.watch(systemTelemetryProvider);
    final cpuPct = ((telemetry.cpuUsage ?? 0.0) * 100).round().clamp(0, 100);
    final memPct = (telemetry.memory.ramUsageRatio * 100).round().clamp(0, 100);
    final preset = kitPreset.value;
    final parts = <String>[
      'CPU $cpuPct%',
      'RAM $memPct%',
      if (caffeine.active) (zh ? '常亮已开启' : 'Keep Awake'),
      preset,
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colors.panelBackground.withValues(
            alpha: dark ? 0.56 : 0.72,
          ),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: ink.withValues(alpha: dark ? 0.14 : 0.10),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                caffeine.active
                    ? Icons.coffee_rounded
                    : Icons.monitor_heart_outlined,
                size: 14,
                color: ink.withValues(alpha: 0.84),
              ),
              const SizedBox(width: 8),
              Text(
                parts.join('  /  '),
                style: KitTypography.caption.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: ink.withValues(alpha: 0.88),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Native dashboard card showing live CPU/RAM utilization and active shell
/// preset. Built lazily by Denial only while the dashboard is open.
@Provides(ShellDashboardCard)
final class DenialSystemOverviewCard implements ShellDashboardCard {
  const DenialSystemOverviewCard();

  @override
  String get id => 'denial_shell.system_overview';

  @override
  Widget build(BuildContext context) => const _DashboardVitalsCard();
}

class _DashboardVitalsCard extends ConsumerWidget {
  const _DashboardVitalsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final ink = theme.colors.textPrimary;
    final muted = theme.colors.textSecondary;
    final telemetry = ref.watch(systemTelemetryProvider);
    final caffeine = ref.watch(caffeineProvider);
    final cpuPct = ((telemetry.cpuUsage ?? 0.0) * 100).round().clamp(0, 100);
    final memPct = (telemetry.memory.ramUsageRatio * 100).round().clamp(0, 100);
    final memUsedGiB = telemetry.memory.ramUsedGiB.toStringAsFixed(1);
    final memTotalGiB = telemetry.memory.ramTotalGiB.toStringAsFixed(1);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.dashboard_customize_rounded,
                size: 15,
                color: ink.withValues(alpha: 0.84),
              ),
              const SizedBox(width: 6),
              Text(
                zh ? 'Denial Shell 概览' : 'Denial Shell Overview',
                style: KitTypography.bare(13, FontWeight.w600).copyWith(
                  color: ink,
                ),
              ),
              const Spacer(),
              Text(
                kitPreset.value,
                style: KitTypography.caption.copyWith(
                  fontSize: 11,
                  color: muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: _MetricTile(
                  label: 'CPU',
                  value: '$cpuPct%',
                  ink: ink,
                  muted: muted,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  label: zh ? '内存' : 'Memory',
                  value: '$memPct% ($memUsedGiB/$memTotalGiB G)',
                  ink: ink,
                  muted: muted,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  label: zh ? '防休眠' : 'Keep Awake',
                  value: caffeine.active
                      ? (zh ? '已开启' : 'On')
                      : (zh ? '关闭' : 'Off'),
                  ink: ink,
                  muted: muted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.ink,
    required this.muted,
  });

  final String label;
  final String value;
  final Color ink;
  final Color muted;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: KitTypography.caption.copyWith(fontSize: 11, color: muted),
      ),
      const SizedBox(height: 2),
      Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: KitTypography.bare(12, FontWeight.w600).copyWith(
          color: ink,
        ),
      ),
    ],
  );
}

/// Quick settings tile toggling Keep Awake (`caffeineProvider`).
@Provides(ShellQuickTile)
final class DenialCaffeineQuickTile implements ShellQuickTile {
  const DenialCaffeineQuickTile();

  @override
  String get id => 'denial_shell.caffeine';

  @override
  QuickTileState? watch(BuildContext context, WidgetRef ref) {
    final zh = kitIsChinese(context);
    final st = ref.watch(caffeineProvider);
    return QuickTileState(
      icon: st.active ? Icons.coffee_rounded : Icons.coffee_outlined,
      title: zh ? '防休眠' : 'Keep Awake',
      subtitle: st.active
          ? (zh ? '保持亮屏' : 'Active')
          : (zh ? '已关闭' : 'Off'),
      active: st.active,
    );
  }

  @override
  void activate(WidgetRef ref) {
    unawaited(ref.read(caffeineProvider.notifier).toggle());
  }
}

final _windowRulesRevisionProvider = NotifierProvider<_WindowRulesRevNotifier, int>(
  _WindowRulesRevNotifier.new,
);

class _WindowRulesRevNotifier extends Notifier<int> {
  @override
  int build() {
    void onChanged() => state = state + 1;
    shellWindowRulesStore.addListener(onChanged);
    ref.onDispose(() => shellWindowRulesStore.removeListener(onChanged));
    return 0;
  }
}

/// User-configured window placement rules backed by `denial_window_rules.json`.
@Provides(ShellWindowRules)
final class DenialShellWindowRules implements ShellWindowRules {
  const DenialShellWindowRules();

  @override
  List<WindowRule> watch(WidgetRef ref) {
    ref.watch(_windowRulesRevisionProvider);
    final entries = shellWindowRulesStore.rules;
    if (entries.isEmpty) return const <WindowRule>[];
    return <WindowRule>[
      for (final e in entries)
        WindowRule(
          appId: e.appId,
          title: e.title,
          output: e.output,
          workspace: e.workspace,
          follow: e.follow,
          floating: e.floating,
          size: e.width != null && e.height != null
              ? Size(e.width!, e.height!)
              : null,
          position: e.alignX != null && e.alignY != null
              ? Alignment(e.alignX!, e.alignY!)
              : null,
        ),
    ];
  }
}

/// Global Alt-Tab window switcher action stepping forward through open windows.
@Provides(ShellAction)
final class WindowSwitcherNext implements ShellAction {
  const WindowSwitcherNext();

  @override
  String get id => 'denial_shell.window_switcher_next';

  @override
  String get provider => 'Denial Shell';

  @override
  String label(BuildContext context) =>
      kitIsChinese(context) ? '切换下一个窗口' : 'Switch to Next Window';

  @override
  String description(BuildContext context) => kitIsChinese(context)
      ? '打开自定义玻璃窗口切换器（独立于系统自带切换器，建议绑定单独热键避免冲突）'
      : 'Opens the optional custom glass window switcher (separate from Denial built-in switcher; bind a distinct key to avoid conflict)';

  @override
  void invoke(ShellActionContext context) {
    unawaited(
      shellActions.dispatch(
        const ShellActionEnvelope(id: 'window.switcher_next'),
      ),
    );
  }
}

/// Global Alt-Shift-Tab window switcher action stepping backward.
@Provides(ShellAction)
final class WindowSwitcherPrev implements ShellAction {
  const WindowSwitcherPrev();

  @override
  String get id => 'denial_shell.window_switcher_prev';

  @override
  String get provider => 'Denial Shell';

  @override
  String label(BuildContext context) =>
      kitIsChinese(context) ? '切换上一个窗口' : 'Switch to Previous Window';

  @override
  String description(BuildContext context) => kitIsChinese(context)
      ? '打开自定义玻璃窗口切换器并选择上一个窗口（独立于系统自带切换器）'
      : 'Opens the optional custom glass window switcher and steps backward (separate from Denial built-in switcher)';

  @override
  void invoke(ShellActionContext context) {
    unawaited(
      shellActions.dispatch(
        const ShellActionEnvelope(id: 'window.switcher_prev'),
      ),
    );
  }
}

/// Persona-adaptive decorated window frame: macOS traffic lights, Windows 11
/// Fluent caption bar, or Omarchy sharp monochrome tiling chrome, switching
/// live alongside the active shell persona.
@Provides(ShellWindowFrame)
final class DenialShellWindowFrame implements ShellWindowFrame {
  const DenialShellWindowFrame({
    this.nativeExtensions = const <ShellNativeExtension>[],
  });

  final List<ShellNativeExtension> nativeExtensions;

  static const double titleBarHeight = 36.0;
  static const double border = 1.0;
  static const double resizeReach = 12.0;

  @override
  DenialWindowFrameMargins get margins => const DenialWindowFrameMargins(
    left: border,
    top: titleBarHeight,
    right: border,
    bottom: border,
  );

  @override
  DenialWindowFrameMargins get maximizedMargins =>
      const DenialWindowFrameMargins(top: titleBarHeight);

  @override
  DenialWindowFrameMargins get reach => const DenialWindowFrameMargins(
    left: resizeReach,
    top: resizeReach,
    right: resizeReach,
    bottom: resizeReach,
  );

  @override
  Widget build(BuildContext context, {required ShellWindowFrameContext frame}) {
    bootstrapNativeExtensionsData(nativeExtensions);
    return ShellPersonaWindowFrame(frame: frame);
  }

  @override
  Widget buildReach(
    BuildContext context, {
    required ShellWindowFrameContext frame,
  }) => ShellPersonaFrameReach(frame: frame);
}

/// Native Denial 0.6.14+ host-managed options for quick access inside Denial's
/// system Settings app.
const ChoiceOption kDenialShellPersonaOption = ChoiceOption(
  'denial_shell.persona',
  initial: 'mac',
);

const SwitchOption kDenialShellOmniLauncherOption = SwitchOption(
  'denial_shell.use_builtin_omni_launcher',
  initial: true,
);

const ChoiceOption kDenialShellLauncherSkinOption = ChoiceOption(
  'denial_shell.omni_launcher_skin',
  initial: 'auto',
);

/// Surfaces core Denial Shell choices inside Denial's native Settings window.
@Provides(ShellSettingsPage)
final class DenialShellHostSettingsPage implements ShellSettingsPage {
  const DenialShellHostSettingsPage({
    this.nativeExtensions = const <ShellNativeExtension>[],
  });

  final List<ShellNativeExtension> nativeExtensions;

  @override
  String get id => 'denial_shell.host_settings';

  @override
  String title(BuildContext context) =>
      kitIsChinese(context) ? 'Denial Shell 桌面外壳' : 'Denial Shell';

  @override
  List<SettingsRow> rows(BuildContext context) {
    bootstrapNativeExtensionsData(nativeExtensions);
    final zh = kitIsChinese(context);
    final personaChoices = <String, String>{
      'mac': zh ? 'macOS 液态玻璃' : 'macOS Liquid Glass',
      'taskbar': zh ? 'Windows 11 任务栏' : 'Windows 11 Taskbar',
      'gnome': zh ? 'GNOME Adwaita 桌面' : 'GNOME Adwaita',
      'plasma': zh ? 'KDE Plasma Breeze' : 'KDE Plasma Breeze',
      'cosmic': zh ? 'COSMIC 桌面' : 'COSMIC Desktop',
      'omarchy': zh ? 'Omarchy 极简平铺' : 'Omarchy Tiling',
      'capsule': zh ? '极简悬浮胶囊' : 'Floating Capsule',
      'material': zh ? '壁纸动态配色' : 'Dynamic Material',
      for (final preset in ShellPreset.registeredBuiltins)
        preset.id: preset.label,
    };
    return <SettingsRow>[
      SettingsRow(
        kDenialShellPersonaOption,
        label: zh ? '桌面人格预设' : 'Desktop Persona',
        description: zh
            ? '切换顶栏、程序坞/任务栏、窗口标题栏、控制中心与启动器的整体风格'
            : 'Switches top bar, dock/taskbar, window frames, control center, and launcher style together',
        choices: personaChoices,
      ),
      SettingsRow(
        kDenialShellOmniLauncherOption,
        label: zh ? '启用内置全能启动器' : 'Built-in Omni Launcher',
        description: zh
            ? '支持中文拼音搜索、应用与窗口切换、文件排名、算式与单位换算'
            : 'Unified search with Chinese pinyin, apps, windows, ranked files, and inline math',
      ),
      SettingsRow(
        kDenialShellLauncherSkinOption,
        label: zh ? '启动器视觉皮肤' : 'Launcher Visual Skin',
        description: zh
            ? '默认跟随当前桌面人格自动切换（macOS Spotlight / Windows Fluent / Omarchy 终端风）'
            : 'Follows active desktop persona automatically by default',
        choices: <String, String>{
          'auto': zh ? '自动跟随桌面人格' : 'Auto (Follow Persona)',
          'spotlight': 'Spotlight',
          'fluent': 'Windows Fluent',
          'terminal': zh ? 'Omarchy 极简终端' : 'Omarchy Terminal',
          'bento': zh ? 'Bento 分栏预览' : 'Bento Split Preview',
          'grid': zh ? '应用网格' : 'App Grid',
        },
      ),
    ];
  }
}

