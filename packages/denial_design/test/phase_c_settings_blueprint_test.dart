import 'dart:convert';

import 'package:denial_design/kit_settings_blueprint.dart';
import 'package:denial_design/kit_settings_commands.dart';
import 'package:denial_design/kit_settings_diff.dart';
import 'package:denial_design/kit_settings_order.dart';

void _expect(bool ok, String what) {
  if (!ok) throw StateError('FAILED: $what');
}

void main() {
  // 1. ShellSettingsBlueprint JSON round-trip
  const original = ShellSettingsBlueprint(
    hubOverrides: <String, ShellSettingsHubOverride>{
      'bar': ShellSettingsHubOverride(
        title: 'Taskbar & Desktop',
        zhTitle: '任务栏与桌面',
        subtitle: 'Taskbar controls',
        zhSubtitle: '任务栏与托盘控制',
        hiddenTabs: <String>['island'],
        hiddenSections: <String>['notch'],
        preferredTab: 'surfaces',
        order: 115,
      ),
      'dock': ShellSettingsHubOverride(
        title: 'Taskbar & Start Menu',
        zhTitle: '任务栏与开始菜单',
        hiddenSections: <String>['waveMagnification'],
      ),
      'advanced': ShellSettingsHubOverride(hidden: true),
    },
    customSections: <ShellSettingsSectionSpec>[
      ShellSettingsSectionSpec(
        id: 'bar_extra',
        hubId: 'bar',
        tabId: 'layout',
        title: 'Floating Extras',
        zhTitle: '悬浮扩展',
        optionKeys: <String>['cornerRadius'],
        visibleWhen: ShellSettingsVisibleWhen(
          key: 'shape',
          op: ShellSettingsVisibilityOp.eq,
          value: 'floating',
        ),
      ),
    ],
    hubOrder: <String>[
      'appearance',
      'bar',
      'dock',
      'control_center',
      'desktop',
      'profiles',
    ],
  );

  final encoded = jsonEncode(original.toJson());
  final decoded = ShellSettingsBlueprint.fromJson(jsonDecode(encoded));
  _expect(decoded != null, 'blueprint JSON decodes');
  final bp = decoded!;
  _expect(
    bp.overrideFor('bar')?.displayTitle(
          chinese: true,
          fallback: 'Top Bar & Island',
        ) ==
        '任务栏与桌面',
    'zh hubOverride title round-trips',
  );
  _expect(
    bp.overrideFor('bar')?.displayTitle(
          chinese: false,
          fallback: 'Top Bar & Island',
        ) ==
        'Taskbar & Desktop',
    'en hubOverride title round-trips',
  );
  _expect(bp.customSections.length == 1, 'customSections round-trip');
  _expect(bp.hubOrder.length == 6, 'hubOrder round-trip');

  // 2. Hidden hubs, tabs, sections & showAllUnderlying bypass
  _expect(
    !bp.isTabVisible('bar', 'island', showAllUnderlying: false),
    'island tab hidden by blueprint',
  );
  _expect(
    bp.isTabVisible('bar', 'island', showAllUnderlying: true),
    'showAllUnderlying reveals hidden island tab',
  );
  _expect(
    !bp.isSectionVisible(
      'dock',
      'waveMagnification',
      showAllUnderlying: false,
    ),
    'waveMagnification hidden by blueprint',
  );
  _expect(
    bp.isSectionVisible(
      'dock',
      'waveMagnification',
      showAllUnderlying: true,
    ),
    'showAllUnderlying reveals waveMagnification',
  );
  _expect(
    !bp.isHubVisible('advanced', showAllUnderlying: false),
    'hidden hub respected when showAllUnderlying is false',
  );
  _expect(
    bp.isHubVisible('advanced', showAllUnderlying: true),
    'showAllUnderlying reveals hidden hub',
  );

  // 3. visibleWhen predicates (eq, neq, truthy, falsy, strings & maps)
  _expect(
    ShellSettingsBlueprint.evaluateVisibleWhen("shape == 'floating'", {
      'shape': 'floating',
    }),
    'string eq matches',
  );
  _expect(
    !ShellSettingsBlueprint.evaluateVisibleWhen("shape == 'floating'", {
      'shape': 'strip',
    }),
    'string eq rejects mismatch',
  );
  _expect(
    ShellSettingsBlueprint.evaluateVisibleWhen("shape != 'strip'", {
      'shape': 'floating',
    }),
    'string neq matches',
  );
  _expect(
    ShellSettingsBlueprint.evaluateVisibleWhen('collapseItems', {
      'collapseItems': true,
    }),
    'truthy matches true',
  );
  _expect(
    !ShellSettingsBlueprint.evaluateVisibleWhen('collapseItems', {
      'collapseItems': false,
    }),
    'truthy rejects false',
  );
  _expect(
    ShellSettingsBlueprint.evaluateVisibleWhen('!collapseItems', {
      'collapseItems': false,
    }),
    'falsy matches false',
  );
  _expect(
    ShellSettingsBlueprint.evaluateVisibleWhen(
      <String, Object?>{'key': 'count', 'op': 'eq', 'value': 3},
      <String, Object?>{'count': 3.0},
    ),
    'structured numeric eq matches int/double',
  );
  _expect(
    bp.sectionsFor(
      'bar',
      tabId: 'layout',
      values: const <String, Object?>{'shape': 'strip'},
    ).isEmpty,
    'conditional section hidden when visibleWhen is false',
  );
  _expect(
    bp
            .sectionsFor(
              'bar',
              tabId: 'layout',
              values: const <String, Object?>{'shape': 'floating'},
            )
            .length ==
        1,
    'conditional section shown when visibleWhen matches',
  );
  _expect(
    bp
            .sectionsFor(
              'bar',
              tabId: 'layout',
              values: const <String, Object?>{'shape': 'strip'},
              showAllUnderlying: true,
            )
            .length ==
        1,
    'showAllUnderlying reveals conditional sections',
  );

  // 4. Live preset diff counting across appearance, bar, dock
  final cleanDiff = computeShellPresetDiff(
    presetLook: 'mac',
    activeLook: 'mac',
    presetBarMode: 'shown',
    activeBarMode: 'shown',
    presetDockVisible: true,
    activeDockVisible: true,
    presetBar: const <String, Object?>{'shape': 'strip', 'trayFold': 'inline'},
    activeBar: const <String, Object?>{'shape': 'strip', 'trayFold': 'inline'},
    presetDock: const <String, Object?>{'shape': 'floating'},
    activeDock: const <String, Object?>{'shape': 'floating'},
  );
  _expect(!cleanDiff.isModified && cleanDiff.count == 0, 'clean diff is 0');

  final modifiedDiff = computeShellPresetDiff(
    presetLook: 'mac',
    activeLook: 'windows',
    presetBarMode: 'shown',
    activeBarMode: 'hidden',
    presetDockVisible: true,
    activeDockVisible: true,
    presetBar: const <String, Object?>{'shape': 'strip', 'trayFold': 'inline'},
    activeBar: const <String, Object?>{'shape': 'floating', 'trayFold': 'popover'},
    presetDock: const <String, Object?>{'shape': 'floating'},
    activeDock: const <String, Object?>{'shape': 'bar'},
    hasSurfaceOrGlassOverrides: true,
  );
  _expect(
    modifiedDiff.count == 6 &&
        modifiedDiff.byGroup(ShellPresetDiffGroup.appearance).length == 2 &&
        modifiedDiff.byGroup(ShellPresetDiffGroup.bar).length == 3 &&
        modifiedDiff.byGroup(ShellPresetDiffGroup.dock).length == 1,
    'preset diff counts appearance(2) + bar(3) + dock(1) = 6',
  );

  // 5. Legacy page/tab alias debt retired in favor of flat 9-section canonical IDs
  _expect(
    kitCanonicalSettingsHubIds.length == 9 &&
        kitSettingsPageAliases.isEmpty &&
        kitSettingsPageTabAliases.isEmpty,
    'flat 9-section canonical IDs with zero legacy alias debt',
  );

  // 6. Ctrl+K command matching & focusId anchor target resolution
  const cmds = <KitSettingsQuickCommand>[
    KitSettingsQuickCommand(
      id: 'quick.theme_toggle',
      label: 'Toggle Dark / Light Mode',
      zhLabel: '切换深色 / 浅色模式',
      keywords: <String>['dark', 'light', '深色'],
    ),
    KitSettingsQuickCommand(
      id: 'quick.night_light',
      label: 'Toggle Night Light',
      zhLabel: '开关护眼夜览',
      keywords: <String>['kelvin', '夜览', '护眼'],
    ),
    KitSettingsQuickCommand(
      id: 'quick.preset_windows',
      label: 'Switch to Windows 11 Style',
      zhLabel: '切换为 Windows 11 风格',
      keywords: <String>['windows', 'win11', '任务栏'],
    ),
  ];

  final zhNight = kitMatchSettingsCommands(cmds, '夜览');
  _expect(
    zhNight.length == 1 && zhNight.first.command.id == 'quick.night_light',
    'Ctrl+K Chinese query matches Night Light command',
  );
  final winHit = kitMatchSettingsCommands(cmds, 'win11');
  _expect(
    winHit.length == 1 && winHit.first.command.id == 'quick.preset_windows',
    'Ctrl+K keyword matches Windows 11 command',
  );
  final featured = kitMatchSettingsCommands(
    cmds,
    '',
    includeFeaturedWhenEmpty: true,
  );
  _expect(featured.length == 3, 'Ctrl+K empty query returns featured commands');

  final anchorRoute = kitResolveSettingsTarget(
    'shell.bar#items',
    focusId: 'bar.tray_studio',
    nonce: 7,
  );
  _expect(
    anchorRoute != null &&
        anchorRoute.pageId == 'shell.bar' &&
        anchorRoute.tabId == 'items' &&
        anchorRoute.focusId == 'bar.tray_studio' &&
        anchorRoute.nonce == 7,
    'anchor deep-link resolves page, tab, focusId, and nonce cleanly',
  );
}
