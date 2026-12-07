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
      'shell.bar': ShellSettingsHubOverride(
        title: 'Taskbar & Desktop',
        zhTitle: '任务栏与桌面',
        subtitle: 'Taskbar controls',
        zhSubtitle: '任务栏与托盘控制',
        hiddenTabs: <String>['island'],
        hiddenSections: <String>['notch'],
        preferredTab: 'surfaces',
        order: 115,
      ),
      'shell.dock': ShellSettingsHubOverride(
        title: 'Taskbar & Start Menu',
        zhTitle: '任务栏与开始菜单',
        hiddenSections: <String>['waveMagnification'],
      ),
      'shell.extensions': ShellSettingsHubOverride(hidden: true),
    },
    customPages: <ShellSettingsPageSpec>[
      ShellSettingsPageSpec(
        id: 'pack.custom',
        title: 'My Pack',
        zhTitle: '我的风格包',
        order: 140,
        sections: <ShellSettingsSectionSpec>[
          ShellSettingsSectionSpec(
            id: 'sec_a',
            hubId: 'pack.custom',
            title: 'Accent',
            zhTitle: '强调色',
            optionKeys: <String>['accent', 'glow'],
            visibleWhen: ShellSettingsVisibleWhen(
              key: 'mode',
              op: ShellSettingsVisibilityOp.eq,
              value: 'neon',
            ),
          ),
        ],
      ),
    ],
    customSections: <ShellSettingsSectionSpec>[
      ShellSettingsSectionSpec(
        id: 'bar_extra',
        hubId: 'shell.bar',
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
      'shell.home',
      'shell.bar',
      'shell.dock',
      'shell.appearance',
      'shell.extensions',
      'shell.system',
    ],
  );

  final encoded = jsonEncode(original.toJson());
  final decoded = ShellSettingsBlueprint.fromJson(jsonDecode(encoded));
  _expect(decoded != null, 'blueprint JSON decodes');
  final bp = decoded!;
  _expect(
    bp.overrideFor('shell.bar')?.displayTitle(
          chinese: true,
          fallback: 'Status Bar & Desktop',
        ) ==
        '任务栏与桌面',
    'zh hubOverride title round-trips',
  );
  _expect(
    bp.overrideFor('shell.bar')?.displayTitle(
          chinese: false,
          fallback: 'Status Bar & Desktop',
        ) ==
        'Taskbar & Desktop',
    'en hubOverride title round-trips',
  );
  _expect(bp.customPages.length == 1, 'customPages round-trip');
  _expect(bp.customSections.length == 1, 'customSections round-trip');
  _expect(bp.hubOrder.length == 6, 'hubOrder round-trip');

  // 2. Hidden hubs, tabs, sections & showAllUnderlying bypass
  _expect(
    !bp.isTabVisible('shell.bar', 'island', showAllUnderlying: false),
    'island tab hidden by blueprint',
  );
  _expect(
    bp.isTabVisible('shell.bar', 'island', showAllUnderlying: true),
    'showAllUnderlying reveals hidden island tab',
  );
  _expect(
    !bp.isSectionVisible(
      'shell.dock',
      'waveMagnification',
      showAllUnderlying: false,
    ),
    'waveMagnification hidden by blueprint',
  );
  _expect(
    bp.isSectionVisible(
      'shell.dock',
      'waveMagnification',
      showAllUnderlying: true,
    ),
    'showAllUnderlying reveals waveMagnification',
  );
  _expect(
    !bp.isHubVisible('shell.extensions', showAllUnderlying: false),
    'hidden hub respected when showAllUnderlying is false',
  );
  _expect(
    bp.isHubVisible('shell.extensions', showAllUnderlying: true),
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
      'shell.bar',
      tabId: 'layout',
      values: const <String, Object?>{'shape': 'strip'},
    ).isEmpty,
    'conditional section hidden when visibleWhen is false',
  );
  _expect(
    bp
            .sectionsFor(
              'shell.bar',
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
              'shell.bar',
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

  // 5. All 30+ legacy kitSettingsPageAliases & tab aliases preserved
  _expect(
    kitSettingsPageAliases.length >= 30 &&
        kitSettingsPageTabAliases.length >= 30,
    'all 30+ legacy aliases preserved (${kitSettingsPageAliases.length})',
  );
  for (final entry in kitSettingsPageAliases.entries) {
    final resolved = kitResolveSettingsTarget(entry.key);
    _expect(
      resolved != null &&
          kitCanonicalSettingsHubIds.contains(resolved.pageId) &&
          resolved.pageId == entry.value &&
          resolved.tabId == kitSettingsPageTabAliases[entry.key],
      'alias ${entry.key} -> ${entry.value}#${kitSettingsPageTabAliases[entry.key]}',
    );
  }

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
