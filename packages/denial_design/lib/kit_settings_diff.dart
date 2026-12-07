/// Pure-Dart preset diff calculator computing human-readable differences
/// between a base preset and the user's current live shell configuration.
library;

import 'kit_look.dart' show kitJsonSame;

/// Logical category for a single modified setting entry.
enum ShellPresetDiffGroup {
  appearance,
  bar,
  dock,
}

/// One modified key relative to the active preset defaults.
class ShellPresetDiffItem {
  const ShellPresetDiffItem({
    required this.group,
    required this.key,
    required this.label,
    required this.zhLabel,
    required this.expected,
    required this.actual,
  });

  final ShellPresetDiffGroup group;
  final String key;
  final String label;
  final String zhLabel;
  final Object? expected;
  final Object? actual;

  String displayLabel({required bool chinese}) =>
      chinese && zhLabel.isNotEmpty ? zhLabel : label;
}

/// Aggregated diff summary between a preset's defaults and live state.
class ShellPresetDiffSummary {
  const ShellPresetDiffSummary(this.items);

  static const ShellPresetDiffSummary clean = ShellPresetDiffSummary(
    <ShellPresetDiffItem>[],
  );

  final List<ShellPresetDiffItem> items;

  int get count => items.length;
  bool get isModified => items.isNotEmpty;

  List<ShellPresetDiffItem> byGroup(ShellPresetDiffGroup group) =>
      <ShellPresetDiffItem>[
        for (final item in items)
          if (item.group == group) item,
      ];

  bool hasGroup(ShellPresetDiffGroup group) =>
      items.any((item) => item.group == group);
}

const Map<String, (String en, String zh)> _kBarKeyLabels =
    <String, (String, String)>{
      'shape': ('Bar shape', '状态栏形状'),
      'barSide': ('Bar edge', '状态栏停靠边'),
      'cap': ('End cap style', '两端圆角风格'),
      'ground': ('Bar background', '状态栏底色样式'),
      'groundOpacity': ('Bar opacity', '状态栏不透明度'),
      'groundTint': ('Bar tint source', '状态栏着色来源'),
      'borderWidth': ('Bar border width', '边框宽度'),
      'borderColour': ('Bar border color', '边框颜色'),
      'textScale': ('Bar text scale', '文字缩放'),
      'partGap': ('Item spacing', '部件间距'),
      'edgeMargin': ('Edge margin', '离屏边距'),
      'endInset': ('End inset', '两端内边距'),
      'contentPadding': ('Content padding', '内容留白'),
      'cornerRadius': ('Bar corner radius', '状态栏圆角'),
      'partPill': ('Part pill style', '部件胶囊底板'),
      'barHeight': ('Bar height', '状态栏高度'),
      'concaveEdge': ('Concave screen edge', '屏幕内凹过渡'),
      'islandNotch': ('Dynamic Island notch', '灵动岛刘海融合'),
      'workspaceStyle': ('Workspace style', '工作区样式'),
      'workspacePlacement': ('Workspace placement', '工作区位置'),
      'collapseItems': ('Tray icon folding', '托盘图标收纳'),
      'trayFold': ('Tray fold style', '托盘收纳形态'),
      'trayChevronStyle': ('Tray trigger style', '托盘触发图标'),
      'trayPopoutOnAttention': ('Urgent tray popout', '紧急托盘自动冒出'),
      'trayShowDivider': ('Tray divider', '托盘分隔线'),
      'trayHighlightHidden': ('Highlight hidden tray', '高亮折叠区'),
      'trayCollapseBuiltinStatus': ('Fold built-in status', '收纳内置状态项'),
      'volumeVisibility': ('Volume visibility', '音量图标显示策略'),
      'mediaVisibility': ('Now Playing visibility', '媒体图标显示策略'),
      'start': ('Leading bar items', '左侧部件'),
      'center': ('Center bar items', '居中部件'),
      'end': ('Trailing bar items', '右侧部件'),
    };

const Map<String, (String en, String zh)> _kDockKeyLabels =
    <String, (String, String)>{
      'leading': ('Dock leading items', '前部区域部件'),
      'trailing': ('Dock trailing items', '后部区域部件'),
      'shape': ('Dock shape', '底板形状'),
      'align': ('Dock alignment', '对齐方式'),
      'visibility': ('Dock auto-hide', '显示与自动隐藏'),
      'showMinimizedWindows': ('Minimized windows', '显示最小化窗口'),
    };

/// Computes structured per-group differences between a preset's shipped
/// defaults and the user's current live state.
ShellPresetDiffSummary computeShellPresetDiff({
  required String presetLook,
  required String activeLook,
  required String presetBarMode,
  required String activeBarMode,
  bool? presetDockVisible,
  required bool activeDockVisible,
  required Map<String, Object?> presetBar,
  required Map<String, Object?> activeBar,
  required Map<String, Object?> presetDock,
  Map<String, Object?>? activeDock,
  bool hasSurfaceOrGlassOverrides = false,
}) {
  final items = <ShellPresetDiffItem>[];

  if (presetLook != activeLook) {
    items.add(
      ShellPresetDiffItem(
        group: ShellPresetDiffGroup.appearance,
        key: 'look',
        label: 'Visual look',
        zhLabel: '视觉外观',
        expected: presetLook,
        actual: activeLook,
      ),
    );
  }
  if (hasSurfaceOrGlassOverrides) {
    items.add(
      const ShellPresetDiffItem(
        group: ShellPresetDiffGroup.appearance,
        key: 'glassOverrides',
        label: 'Material & glass tuning',
        zhLabel: '材质与玻璃微调',
        expected: 'default',
        actual: 'custom',
      ),
    );
  }

  if (presetBarMode != activeBarMode) {
    items.add(
      ShellPresetDiffItem(
        group: ShellPresetDiffGroup.bar,
        key: 'barMode',
        label: 'Status bar visibility',
        zhLabel: '状态栏显示模式',
        expected: presetBarMode,
        actual: activeBarMode,
      ),
    );
  }
  for (final entry in presetBar.entries) {
    if (!activeBar.containsKey(entry.key)) continue;
    final actual = activeBar[entry.key];
    if (!kitJsonSame(entry.value, actual)) {
      final names = _kBarKeyLabels[entry.key];
      items.add(
        ShellPresetDiffItem(
          group: ShellPresetDiffGroup.bar,
          key: entry.key,
          label: names?.$1 ?? entry.key,
          zhLabel: names?.$2 ?? entry.key,
          expected: entry.value,
          actual: actual,
        ),
      );
    }
  }

  if (presetDockVisible != null && presetDockVisible != activeDockVisible) {
    items.add(
      ShellPresetDiffItem(
        group: ShellPresetDiffGroup.dock,
        key: 'dockVisible',
        label: 'Dock visibility',
        zhLabel: '程序坞开关',
        expected: presetDockVisible,
        actual: activeDockVisible,
      ),
    );
  }
  if (activeDock != null) {
    for (final entry in presetDock.entries) {
      if (!activeDock.containsKey(entry.key)) continue;
      final actual = activeDock[entry.key];
      if (!kitJsonSame(entry.value, actual)) {
        final names = _kDockKeyLabels[entry.key];
        items.add(
          ShellPresetDiffItem(
            group: ShellPresetDiffGroup.dock,
            key: entry.key,
            label: names?.$1 ?? entry.key,
            zhLabel: names?.$2 ?? entry.key,
            expected: entry.value,
            actual: actual,
          ),
        );
      }
    }
  }

  return ShellPresetDiffSummary(List<ShellPresetDiffItem>.unmodifiable(items));
}
