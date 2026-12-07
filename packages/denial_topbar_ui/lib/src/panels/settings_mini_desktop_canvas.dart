import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show KitBarMode, shellSurfaceRuntime;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_wallpaper_strip.dart';
import '../surface/shell_desktop_widgets_store.dart';

/// Interactive miniature live preview of the user's real desktop embedded at
/// the top of `shell.home` and `shell.bar`.
///
/// Clicking any hotspot (Wallpaper, Dynamic Island / Bar, Tray Chevron,
/// Control Center, Clock, Desktop Widgets, or Dock / Taskbar) jumps straight
/// to the corresponding hub, sub-tab, and pulse-highlighted row anchor.
class SettingsMiniDesktopCanvas extends ConsumerStatefulWidget {
  const SettingsMiniDesktopCanvas({super.key});

  @override
  ConsumerState<SettingsMiniDesktopCanvas> createState() =>
      _SettingsMiniDesktopCanvasState();
}

class _SettingsMiniDesktopCanvasState
    extends ConsumerState<SettingsMiniDesktopCanvas> {
  String? _hovered;

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    kitPreset.addListener(_changed);
    kitStyle.addListener(_changed);
    kitDockEnabled.addListener(_changed);
    shellSurfaceRuntime.barModeState.addListener(_changed);
    userDesktopWidgets.addListener(_changed);
  }

  @override
  void dispose() {
    kitPreset.removeListener(_changed);
    kitStyle.removeListener(_changed);
    kitDockEnabled.removeListener(_changed);
    shellSurfaceRuntime.barModeState.removeListener(_changed);
    userDesktopWidgets.removeListener(_changed);
    super.dispose();
  }

  void _jump(String pageId, {String? tab, String? focusId}) {
    openKitSettingsPage(pageId, tab: tab, focusId: focusId);
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;

    final hct = dark
        ? BarWallpaperStripCache.latestHctDark
        : BarWallpaperStripCache.latestHctLight;
    final bgA = hct != null
        ? Color(hct.surfaceContainerHigh)
        : (dark ? const Color(0xff141b29) : const Color(0xffd7e6ff));
    final bgB = hct != null
        ? Color.lerp(Color(hct.primaryContainer), Color(hct.tertiaryContainer), 0.45)!
        : Color.lerp(bgA, accent, dark ? 0.42 : 0.34)!;
    final bgC = hct != null
        ? Color(hct.surface)
        : (dark ? const Color(0xff0d121c) : const Color(0xffeef4ff));

    final barMode = shellSurfaceRuntime.barMode;
    final barVisible = barMode != KitBarMode.hidden;
    final hasIsland =
        barVisible &&
        (barMode == KitBarMode.islandOnly || settings.hasPart(BarPart.island));
    final dockVisible = kitDockEnabled.value;
    final dockLayout = shellSurfaceRuntime.dockRuntime().layout;
    final dockIsBar = dockLayout?['shape'] == 'bar';
    final desktopWidgets = userDesktopWidgets.value;

    final now = DateTime.now();
    final clockText =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    final effectiveChevron = resolveEffectiveTrayChevronStyle(
      presetId: kitPreset.value,
      popupMode: settings.trayFold != BarTrayFold.inline,
      userOverride: settings.trayChevronStyle,
    );
    final trayGlyph = switch (effectiveChevron) {
      BarTrayChevronStyle.doubleChevron => '«',
      BarTrayChevronStyle.dots => '•••',
      BarTrayChevronStyle.autoHide => '⌄',
      BarTrayChevronStyle.autoEdge => dockIsBar ? '⌃' : '⌄',
    };

    final chromeBg = dark
        ? const Color(0xc4121620)
        : const Color(0xdbf7f9fc);
    final chromeFg = dark
        ? const Color(0xe6ffffff)
        : const Color(0xd9111827);

    final hoveredTip = switch (_hovered) {
      'wallpaper' => zh ? '点击设置壁纸与配色' : 'Edit Wallpaper & Colors',
      'island' => zh ? '点击配置灵动岛与工作区' : 'Configure Dynamic Island',
      'tray' => zh ? '点击打开可视化托盘收纳工坊' : 'Open Visual Tray Studio',
      'cc' => zh ? '点击定制控制中心与弹层' : 'Customize Control Center',
      'clock' => zh ? '点击调整时钟与通知中心' : 'Configure Clock & Notifications',
      'widgets' => zh ? '点击管理桌面小组件' : 'Manage Desktop Widgets',
      'dock' => dockIsBar
          ? (zh ? '点击调整任务栏与开始菜单' : 'Configure Taskbar & Start Menu')
          : (zh ? '点击调整程序坞与图标' : 'Configure Dock & Icons'),
      _ => zh
          ? '实时桌面画布 - 点击任意元素直达对应设置'
          : 'Live desktop canvas - click any element to jump to its setting',
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(style.corner(14)),
            child: Container(
              height: 166,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(style.corner(14)),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[bgA, bgB, bgC],
                  stops: const <double>[0.0, 0.56, 1.0],
                ),
                border: Border.all(
                  color: theme.colors.textPrimary.withValues(
                    alpha: dark ? 0.14 : 0.13,
                  ),
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  // Background wallpaper click hotspot
                  Positioned.fill(
                    child: MouseRegion(
                      onEnter: (_) => setState(() => _hovered = 'wallpaper'),
                      onExit: (_) => setState(() => _hovered = null),
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () => _jump(
                          'shell.appearance',
                          tab: 'wallpaper',
                          focusId: 'appearance.wallpaper',
                        ),
                      ),
                    ),
                  ),
                  // Subtle ambient glow
                  Positioned(
                    right: -28,
                    top: -28,
                    child: IgnorePointer(
                      child: Container(
                        width: 140,
                        height: 140,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: <Color>[
                              accent.withValues(alpha: dark ? 0.28 : 0.22),
                              accent.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Top status bar strip
                  if (barVisible)
                    Positioned(
                      left: settings.shape == BarShape.strip ? 0 : 8,
                      right: settings.shape == BarShape.strip ? 0 : 8,
                      top: settings.shape == BarShape.strip ? 0 : 6,
                      height: 24,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: barMode == KitBarMode.islandOnly
                              ? const Color(0x00000000)
                              : chromeBg,
                          borderRadius: settings.shape == BarShape.strip
                              ? BorderRadius.zero
                              : BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: <Widget>[
                            if (barMode != KitBarMode.islandOnly) ...<Widget>[
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              for (var w = 1; w <= 3; w++)
                                Container(
                                  width: w == 1 ? 14 : 6,
                                  height: 5,
                                  margin: const EdgeInsets.only(right: 3),
                                  decoration: BoxDecoration(
                                    color: w == 1
                                        ? chromeFg
                                        : chromeFg.withValues(alpha: 0.34),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                            ],
                            const Spacer(),
                            if (hasIsland)
                              _CanvasHotspot(
                                id: 'island',
                                hoveredId: _hovered,
                                accent: accent,
                                radius: 99,
                                onHover: (v) => setState(() => _hovered = v),
                                onTap: () => _jump(
                                  'shell.bar',
                                  tab: 'island',
                                  focusId: 'bar.island',
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xe80b0d12),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Container(
                                        width: 5,
                                        height: 5,
                                        decoration: BoxDecoration(
                                          color: accent,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        zh ? '灵动岛' : 'Island',
                                        style: const TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xffffffff),
                                          decoration: TextDecoration.none,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            const Spacer(),
                            if (barMode != KitBarMode.islandOnly) ...<Widget>[
                              _CanvasHotspot(
                                id: 'tray',
                                hoveredId: _hovered,
                                accent: accent,
                                radius: 6,
                                onHover: (v) => setState(() => _hovered = v),
                                onTap: () => _jump(
                                  'shell.bar',
                                  tab: 'items',
                                  focusId: 'bar.tray_studio',
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    trayGlyph,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: chromeFg,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              _CanvasHotspot(
                                id: 'cc',
                                hoveredId: _hovered,
                                accent: accent,
                                radius: 6,
                                onHover: (v) => setState(() => _hovered = v),
                                onTap: () => _jump(
                                  'shell.extensions',
                                  tab: 'panels',
                                  focusId: 'panels.control_center',
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 2,
                                  ),
                                  child: Icon(
                                    Icons.tune_rounded,
                                    size: 11,
                                    color: chromeFg,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              _CanvasHotspot(
                                id: 'clock',
                                hoveredId: _hovered,
                                accent: accent,
                                radius: 6,
                                onHover: (v) => setState(() => _hovered = v),
                                onTap: () => _jump(
                                  'shell.bar',
                                  tab: 'items',
                                  focusId: 'bar.clock',
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    clockText,
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w600,
                                      color: chromeFg,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  // Desktop widgets area (top-right inside canvas)
                  Positioned(
                    right: 16,
                    top: barVisible ? 38 : 18,
                    child: _CanvasHotspot(
                      id: 'widgets',
                      hoveredId: _hovered,
                      accent: accent,
                      radius: 10,
                      onHover: (v) => setState(() => _hovered = v),
                      onTap: () => _jump(
                        'shell.bar',
                        tab: 'surfaces',
                        focusId: 'bar.desktop_widgets',
                      ),
                      child: Container(
                        width: 112,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: chromeBg.withValues(alpha: dark ? 0.68 : 0.78),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: chromeFg.withValues(alpha: 0.14),
                            width: 0.7,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Icon(
                                  Icons.widgets_outlined,
                                  size: 11,
                                  color: accent,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    desktopWidgets.isEmpty
                                        ? (zh ? '桌面小组件' : 'Widgets')
                                        : (zh
                                              ? '${desktopWidgets.length} 个小组件'
                                              : '${desktopWidgets.length} Widgets'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w600,
                                      color: chromeFg,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              clockText,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: chromeFg.withValues(alpha: 0.92),
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Bottom Dock or Windows 11 Taskbar
                  if (dockVisible)
                    Positioned(
                      left: dockIsBar ? 0 : 0,
                      right: dockIsBar ? 0 : 0,
                      bottom: dockIsBar ? 0 : 10,
                      child: Center(
                        child: _CanvasHotspot(
                          id: 'dock',
                          hoveredId: _hovered,
                          accent: accent,
                          radius: dockIsBar ? 0 : 12,
                          onHover: (v) => setState(() => _hovered = v),
                          onTap: () => _jump(
                            'shell.dock',
                            tab: 'style',
                            focusId: 'dock.style',
                          ),
                          child: Container(
                            width: dockIsBar ? double.infinity : 196,
                            height: dockIsBar ? 26 : 28,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: chromeBg,
                              borderRadius: dockIsBar
                                  ? BorderRadius.zero
                                  : BorderRadius.circular(11),
                              border: dockIsBar
                                  ? Border(
                                      top: BorderSide(
                                        color: chromeFg.withValues(alpha: 0.14),
                                        width: 0.7,
                                      ),
                                    )
                                  : Border.all(
                                      color: chromeFg.withValues(alpha: 0.16),
                                      width: 0.7,
                                    ),
                            ),
                            child: Row(
                              mainAxisAlignment: dockIsBar
                                  ? MainAxisAlignment.spaceBetween
                                  : MainAxisAlignment.center,
                              children: <Widget>[
                                if (dockIsBar)
                                  Container(
                                    width: 14,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.5),
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    for (final c in <Color>[
                                      accent,
                                      const Color(0xff30d158),
                                      const Color(0xffff9f0a),
                                      const Color(0xffbf5af2),
                                      const Color(0xff64d2ff),
                                    ])
                                      Container(
                                        width: 13,
                                        height: 13,
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: c,
                                          borderRadius: BorderRadius.circular(
                                            dockIsBar ? 3 : 4.5,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                if (dockIsBar)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Text(
                                        '⌃',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: chromeFg,
                                          decoration: TextDecoration.none,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        clockText,
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w600,
                                          color: chromeFg,
                                          decoration: TextDecoration.none,
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Icon(Icons.touch_app_outlined, size: 13, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  hoveredTip,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitSettingsType.note(
                    context,
                    color: _hovered != null
                        ? accent
                        : theme.colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CanvasHotspot extends StatelessWidget {
  const _CanvasHotspot({
    required this.id,
    required this.hoveredId,
    required this.accent,
    required this.radius,
    required this.onHover,
    required this.onTap,
    required this.child,
  });

  final String id;
  final String? hoveredId;
  final Color accent;
  final double radius;
  final ValueChanged<String?> onHover;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final active = hoveredId == id;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onHover(id),
      onExit: (_) => onHover(null),
      child: Pressable(
        onTap: onTap,
        scale: 0.97,
        shape: BorderRadius.circular(radius),
        child: AnimatedContainer(
          duration: KitMotion.duration(context, KitMotion.fade),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: active ? accent : const Color(0x00000000),
              width: 1.5,
            ),
            boxShadow: active
                ? <BoxShadow>[
                    BoxShadow(
                      color: accent.withValues(alpha: 0.38),
                      blurRadius: 10,
                    ),
                  ]
                : const <BoxShadow>[],
          ),
          child: child,
        ),
      ),
    );
  }
}
