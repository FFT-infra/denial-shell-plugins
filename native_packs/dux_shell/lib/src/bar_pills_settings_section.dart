import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:flutter/widgets.dart';

import 'dux_bar_surface.dart' show BarPillsConfig, barPillsRevision;

/// Generic GUI customization panel for any Desktop Pack whose `primaryBar`
/// uses the `bar.pills` capability atom. Reads pack defaults from
/// [manifestDefaults] (`manifest.json` `atomOptions`), writes user tweaks to
/// `kitStore['barPillsOverrides']`, and notifies [barPillsRevision] for instant
/// live preview.
class BarPillsSettingsSection extends StatefulWidget {
  const BarPillsSettingsSection({
    required this.manifestDefaults,
    super.key,
  });

  final Map<String, Object?> manifestDefaults;

  @override
  State<BarPillsSettingsSection> createState() =>
      _BarPillsSettingsSectionState();
}

class _BarPillsSettingsSectionState extends State<BarPillsSettingsSection> {
  static const List<({String id, String en, String zh})> _leftCatalog = [
    (id: 'launcher', en: 'Launcher', zh: '启动器'),
    (id: 'workspaces', en: 'Workspaces', zh: '工作区'),
    (id: 'focusedWindow', en: 'Focused App', zh: '聚焦窗口'),
    (id: 'runningApps', en: 'Running Apps', zh: '运行窗口'),
    (id: 'media', en: 'Media', zh: '媒体'),
  ];

  static const List<({String id, String en, String zh})> _centerCatalog = [
    (id: 'clock', en: 'Clock', zh: '时钟'),
    (id: 'notepad', en: 'Notepad', zh: '便签'),
    (id: 'weather', en: 'Weather', zh: '天气'),
    (id: 'media', en: 'Media', zh: '媒体'),
  ];

  static const List<({String id, String en, String zh})> _rightCatalog = [
    (id: 'tray', en: 'System Tray', zh: '系统托盘'),
    (id: 'clipboard', en: 'Clipboard', zh: '剪贴板'),
    (id: 'systemMonitor', en: 'CPU+RAM', zh: 'CPU+RAM合并'),
    (id: 'cpu', en: 'CPU Only', zh: '独立CPU'),
    (id: 'ram', en: 'RAM Only', zh: '独立RAM'),
    (id: 'cpuTemp', en: 'CPU Temp', zh: '温度'),
    (id: 'gpuTemp', en: 'GPU Temp', zh: 'GPU温度'),
    (id: 'networkMonitor', en: 'Net Speed', zh: '网速'),
    (id: 'diskUsage', en: 'Disk', zh: '磁盘'),
    (id: 'systemUpdate', en: 'Updates', zh: '系统更新'),
    (id: 'vpn', en: 'VPN', zh: 'VPN'),
    (id: 'colorPicker', en: 'Color Picker', zh: '取色器'),
    (id: 'keyboardLayout', en: 'Input Method', zh: '输入法'),
    (id: 'capsLock', en: 'Caps Lock', zh: '大写锁定'),
    (id: 'privacy', en: 'Privacy', zh: '隐私指示'),
    (id: 'idleInhibitor', en: 'Keep Awake', zh: '保持唤醒'),
    (id: 'notifications', en: 'Bell', zh: '通知铃铛'),
    (id: 'battery', en: 'Battery', zh: '电池'),
    (id: 'controlCenter', en: 'Control Center', zh: '控制中心'),
    (id: 'power', en: 'Power', zh: '电源'),
  ];

  Map<String, Object?> _currentOverrides() {
    final raw = kitStore.read()['barPillsOverrides'];
    if (raw is Map) {
      return <String, Object?>{
        for (final e in raw.entries) '${e.key}': e.value,
      };
    }
    return <String, Object?>{};
  }

  void _setOverride(String key, Object? value) {
    final next = _currentOverrides();
    if (value == null) {
      next.remove(key);
    } else {
      next[key] = value;
    }
    kitStore.put('barPillsOverrides', next);
    barPillsRevision.value++;
    setState(() {});
  }

  void _resetAll() {
    kitStore.put('barPillsOverrides', const <String, Object?>{});
    barPillsRevision.value++;
    setState(() {});
  }

  void _toggleZoneWidget(String zoneKey, List<String> current, String id) {
    final next = List<String>.of(current);
    if (next.contains(id)) {
      if (next.length > 1) next.remove(id);
    } else {
      next.add(id);
    }
    _setOverride(zoneKey, next);
  }

  void _moveZoneWidget(String zoneKey, List<String> current, int index, int dir) {
    final target = index + dir;
    if (target < 0 || target >= current.length) return;
    final next = List<String>.of(current);
    final item = next.removeAt(index);
    next.insert(target, item);
    _setOverride(zoneKey, next);
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final cfg = BarPillsConfig.fromOptions(widget.manifestDefaults);
    final hasOverrides = _currentOverrides().isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsSection(
          title: zh ? '胶囊顶栏外观' : 'Capsule Bar Appearance',
          note: zh
              ? '实时调整胶囊形态、尺寸与毛玻璃材质，所有配置均按桌面包规范持久化。'
              : 'Tune capsule geometry, frosted glass material, and border style live.',
          trailing: hasOverrides
              ? KitSettingsButton(
                  label: zh ? '恢复桌面包默认' : 'Reset Pack Defaults',
                  onTap: _resetAll,
                )
              : null,
          children: <Widget>[
            KitSettingsSegmentedRow<String>(
              label: zh ? '胶囊样式' : 'Bar Style',
              value: cfg.style,
              options: <KitSegmentOption<String>>[
                KitSegmentOption(value: 'pills', label: zh ? '独立胶囊' : 'Pills'),
                KitSegmentOption(value: 'segments', label: zh ? '分段圆角' : 'Segments'),
                KitSegmentOption(value: 'minimal', label: zh ? '极简无底' : 'Minimal'),
              ],
              onChanged: (v) => _setOverride('style', v),
            ),
            KitSettingsSlider(
              label: zh ? '胶囊高度' : 'Pill Height',
              value: cfg.pillHeight,
              min: 24,
              max: 38,
              step: 1,
              text: (v) => '${v.round()} px',
              onChanged: (v) => _setOverride('pillHeight', v.roundToDouble()),
            ),
            KitSettingsSlider(
              label: zh ? '顶部外边距' : 'Top Margin',
              value: cfg.topMargin,
              min: 0,
              max: 16,
              step: 1,
              text: (v) => '${v.round()} px',
              onChanged: (v) => _setOverride('topMargin', v.roundToDouble()),
            ),
            KitSettingsSlider(
              label: zh ? '胶囊间距' : 'Pill Gap',
              value: cfg.pillGap,
              min: 2,
              max: 16,
              step: 1,
              text: (v) => '${v.round()} px',
              onChanged: (v) => _setOverride('pillGap', v.roundToDouble()),
            ),
            KitSettingsSlider(
              label: zh ? '磨砂不透明度' : 'Frost Opacity',
              value: cfg.frostOpacity,
              min: 0.40,
              max: 0.96,
              step: 0.02,
              text: (v) => '${(v * 100).round()}%',
              onChanged: (v) => _setOverride(
                'frostOpacity',
                double.parse(v.toStringAsFixed(2)),
              ),
            ),
            KitSettingsSlider(
              label: zh ? '背景模糊强度' : 'Blur Sigma',
              value: cfg.blurSigma,
              min: 0,
              max: 24,
              step: 1,
              text: (v) => '${v.round()}',
              onChanged: (v) => _setOverride('blurSigma', v.roundToDouble()),
            ),
            KitSettingsSegmentedRow<String>(
              label: zh ? '排布方向' : 'Bar Orientation',
              value: cfg.orientation,
              options: <KitSegmentOption<String>>[
                KitSegmentOption(
                  value: 'horizontal',
                  label: zh ? '水平顶栏' : 'Horizontal',
                ),
                KitSegmentOption(
                  value: 'vertical',
                  label: zh ? '竖向侧栏' : 'Vertical',
                ),
              ],
              onChanged: (v) => _setOverride('orientation', v),
            ),
            KitSettingsToggle(
              label: zh ? '无描边纯粹磨砂' : 'Borderless Matte Pills',
              note: zh
                  ? '关闭胶囊外圈 1px 描边，更贴合壁纸融合效果。'
                  : 'Remove hard 1px borders around capsules for a seamless matte look.',
              value: cfg.borderless,
              onChanged: (v) => _setOverride('borderless', v),
            ),
          ],
        ),
        const SizedBox(height: 12),
        KitSettingsSection(
          title: zh ? '模块样式与细节' : 'Widget Styles',
          children: <Widget>[
            KitSettingsSegmentedRow<String>(
              label: zh ? '启动器图标' : 'Launcher Icon',
              value: cfg.launcherIcon,
              options: <KitSegmentOption<String>>[
                KitSegmentOption(value: 'distro', label: zh ? '雪花徽标' : 'Snowflake'),
                KitSegmentOption(value: 'denial', label: zh ? '应用网格' : 'Grid'),
                KitSegmentOption(value: 'search', label: zh ? '搜索图标' : 'Search'),
              ],
              onChanged: (v) => _setOverride('launcherIcon', v),
            ),
            KitSettingsSegmentedRow<String>(
              label: zh ? '工作区指示器' : 'Workspace Style',
              value: cfg.workspaceStyle,
              options: <KitSegmentOption<String>>[
                KitSegmentOption(value: 'pills', label: zh ? '药丸' : 'Pills'),
                KitSegmentOption(value: 'dots', label: zh ? '圆点' : 'Dots'),
                KitSegmentOption(value: 'lines', label: zh ? '线条' : 'Lines'),
                KitSegmentOption(value: 'numbers', label: zh ? '数字' : 'Numbers'),
                KitSegmentOption(value: 'cards', label: zh ? '卡片' : 'Cards'),
              ],
              onChanged: (v) => _setOverride('workspaceStyle', v),
            ),
            KitSettingsToggle(
              label: zh ? '聚焦窗口显示应用图标' : 'Show Focused App Icon',
              value: cfg.focusedShowIcon,
              onChanged: (v) => _setOverride('focusedShowIcon', v),
            ),
            KitSettingsToggle(
              label: zh ? '聚焦窗口显示下拉箭头' : 'Show Focused App Chevron',
              value: cfg.focusedShowChevron,
              onChanged: (v) => _setOverride('focusedShowChevron', v),
            ),
            KitSettingsToggle(
              label: zh ? '时钟显示秒数' : 'Clock Show Seconds',
              value: cfg.clockShowSeconds,
              onChanged: (v) => _setOverride('clockShowSeconds', v),
            ),
            KitSettingsToggle(
              label: zh ? '时钟显示日期与星期' : 'Clock Show Date & Weekday',
              value: cfg.clockShowDate,
              onChanged: (v) => _setOverride('clockShowDate', v),
            ),
          ],
        ),
        const SizedBox(height: 12),
        KitSettingsSection(
          title: zh ? '左 / 中 / 右模块编排' : 'Left / Center / Right Modules',
          note: zh
              ? '点击开关模块，已启用的模块支持左右调整顺序。'
              : 'Tap chips to toggle modules; use arrows on active pills to reorder.',
          children: <Widget>[
            _buildZoneEditor(
              context,
              title: zh ? '左区' : 'Left Zone',
              zoneKey: 'leftWidgets',
              active: cfg.leftWidgets,
              catalog: _leftCatalog,
              zh: zh,
            ),
            _buildZoneEditor(
              context,
              title: zh ? '中区' : 'Center Zone',
              zoneKey: 'centerWidgets',
              active: cfg.centerWidgets,
              catalog: _centerCatalog,
              zh: zh,
            ),
            _buildZoneEditor(
              context,
              title: zh ? '右区' : 'Right Zone',
              zoneKey: 'rightWidgets',
              active: cfg.rightWidgets,
              catalog: _rightCatalog,
              zh: zh,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildZoneEditor(
    BuildContext context, {
    required String title,
    required String zoneKey,
    required List<String> active,
    required List<({String id, String en, String zh})> catalog,
    required bool zh,
  }) {
    final labels = <String, String>{
      for (final item in catalog) item.id: zh ? item.zh : item.en,
    };
    final inactive = catalog.where((item) => !active.contains(item.id)).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (var i = 0; i < active.length; i++)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0x28A6E3A1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0x80A6E3A1)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (i > 0)
                        GestureDetector(
                          onTap: () => _moveZoneWidget(zoneKey, active, i, -1),
                          child: const Padding(
                            padding: EdgeInsets.only(right: 4),
                            child: Text(
                              '<',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ),
                      GestureDetector(
                        onTap: () => _toggleZoneWidget(zoneKey, active, active[i]),
                        child: Text(
                          labels[active[i]] ?? active[i],
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                      if (i < active.length - 1)
                        GestureDetector(
                          onTap: () => _moveZoneWidget(zoneKey, active, i, 1),
                          child: const Padding(
                            padding: EdgeInsets.only(left: 4),
                            child: Text(
                              '>',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              for (final item in inactive)
                GestureDetector(
                  onTap: () => _toggleZoneWidget(zoneKey, active, item.id),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x14808080),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0x30808080)),
                    ),
                    child: Text(
                      '+ ${zh ? item.zh : item.en}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        decoration: TextDecoration.none,
                      ),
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
