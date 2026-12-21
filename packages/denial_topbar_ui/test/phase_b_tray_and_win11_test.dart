import 'dart:io';

import 'package:denial_design/kit_panel_style.dart';
import 'package:denial_module_engine/mod_node.dart';
import 'package:denial_module_engine/preset_dock_menu_packs.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';
import 'package:denial_topbar_ui/src/bar_settings.dart';
import 'package:denial_topbar_ui/src/panels/fluent_winx_menu_spec.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    stderr.writeln('FAIL: $message');
    exitCode = 1;
  }
}

void main() {
  // 1. 4-edge chevron direction resolution (proving bottom edge = ^ up).
  final bottomClosed = resolveTrayChevronGlyph(
    edge: TrayHostEdge.bottom,
    chevronStyle: BarTrayChevronStyle.autoEdge,
    expanded: false,
  );
  final bottomOpen = resolveTrayChevronGlyph(
    edge: TrayHostEdge.bottom,
    chevronStyle: BarTrayChevronStyle.autoEdge,
    expanded: true,
  );
  _expect(
    bottomClosed.baseGlyph == TrayChevronGlyphKind.chevronUp &&
        bottomClosed.effectiveGlyph == TrayChevronGlyphKind.chevronUp &&
        bottomClosed.openTurns == 0.5,
    'bottom edge collapsed chevron points UP (^)',
  );
  _expect(
    bottomOpen.effectiveGlyph == TrayChevronGlyphKind.chevronDown,
    'bottom edge expanded chevron flips DOWN (v)',
  );

  final topClosed = resolveTrayChevronGlyph(
    edge: TrayHostEdge.top,
    chevronStyle: BarTrayChevronStyle.autoEdge,
    expanded: false,
  );
  final topOpen = resolveTrayChevronGlyph(
    edge: TrayHostEdge.top,
    chevronStyle: BarTrayChevronStyle.autoEdge,
    expanded: true,
  );
  _expect(
    topClosed.effectiveGlyph == TrayChevronGlyphKind.chevronDown &&
        topOpen.effectiveGlyph == TrayChevronGlyphKind.chevronUp,
    'top edge flips down -> up',
  );

  final leftClosed = resolveTrayChevronGlyph(
    edge: TrayHostEdge.left,
    chevronStyle: BarTrayChevronStyle.autoEdge,
    expanded: false,
  );
  final leftOpen = resolveTrayChevronGlyph(
    edge: TrayHostEdge.left,
    chevronStyle: BarTrayChevronStyle.autoEdge,
    expanded: true,
  );
  _expect(
    leftClosed.effectiveGlyph == TrayChevronGlyphKind.chevronRight &&
        leftOpen.effectiveGlyph == TrayChevronGlyphKind.chevronLeft,
    'left edge flips right -> left',
  );

  final rightClosed = resolveTrayChevronGlyph(
    edge: TrayHostEdge.right,
    chevronStyle: BarTrayChevronStyle.autoEdge,
    expanded: false,
  );
  final rightOpen = resolveTrayChevronGlyph(
    edge: TrayHostEdge.right,
    chevronStyle: BarTrayChevronStyle.autoEdge,
    expanded: true,
  );
  _expect(
    rightClosed.effectiveGlyph == TrayChevronGlyphKind.chevronLeft &&
        rightOpen.effectiveGlyph == TrayChevronGlyphKind.chevronRight,
    'right edge flips left -> right',
  );

  final macBartender = resolveTrayChevronGlyph(
    edge: TrayHostEdge.top,
    chevronStyle: BarTrayChevronStyle.doubleChevron,
    expanded: false,
  );
  final macBartenderOpen = resolveTrayChevronGlyph(
    edge: TrayHostEdge.top,
    chevronStyle: BarTrayChevronStyle.doubleChevron,
    expanded: true,
  );
  _expect(
    macBartender.effectiveGlyph == TrayChevronGlyphKind.doubleChevronLeft &&
        macBartenderOpen.effectiveGlyph ==
            TrayChevronGlyphKind.doubleChevronRight,
    'doubleChevron preserves macOS Bartender << / >> behavior',
  );

  final dots = resolveTrayChevronGlyph(
    edge: TrayHostEdge.bottom,
    chevronStyle: BarTrayChevronStyle.dots,
    expanded: false,
  );
  final autoHide = resolveTrayChevronGlyph(
    edge: TrayHostEdge.bottom,
    chevronStyle: BarTrayChevronStyle.autoHide,
    expanded: false,
  );
  _expect(
    dots.effectiveGlyph == TrayChevronGlyphKind.dots && dots.openTurns == 0.0,
    'dots chevron renders ellipsis without rotation',
  );
  _expect(
    autoHide.effectiveGlyph == TrayChevronGlyphKind.chevronUp &&
        autoHide.autoHideWhenIdle,
    'autoHide preserves edge chevron direction while hiding when idle',
  );

  // 2. BarTrayChevronStyle + BarTrayFold JSON round-trip & preset defaults.
  _expect(
    BarTrayFold.parse('gridPopover') == BarTrayFold.popover &&
        BarTrayFold.parse('popover') == BarTrayFold.popover &&
        BarTrayFold.parse('labeledDrawer') == BarTrayFold.labeledDrawer &&
        BarTrayFold.parse('controlCenter') == BarTrayFold.controlCenter &&
        BarTrayFold.parse('inline') == BarTrayFold.inline,
    'all 4 tray fold styles and gridPopover alias parse cleanly',
  );

  final winDefaults = trayFoldDefaultsForPreset('windows');
  final macDefaults = trayFoldDefaultsForPreset('mac');
  final cosmicDefaults = trayFoldDefaultsForPreset('cosmic');
  final noctaliaDefaults = trayFoldDefaultsForPreset('noctalia');
  _expect(
    winDefaults.foldKey == 'popover' &&
        winDefaults.chevronStyle == BarTrayChevronStyle.autoEdge &&
        winDefaults.popoutOnAttention,
    'windows preset defaults to popover + autoEdge + popoutOnAttention',
  );
  _expect(
    macDefaults.foldKey == 'inline' &&
        macDefaults.chevronStyle == BarTrayChevronStyle.doubleChevron,
    'mac preset defaults to inline + doubleChevron',
  );
  _expect(
    cosmicDefaults.foldKey == 'labeledDrawer' &&
        noctaliaDefaults.foldKey == 'labeledDrawer',
    'cosmic and noctalia default to labeledDrawer',
  );

  final overrideStyle = resolveEffectiveTrayChevronStyle(
    presetId: 'windows',
    popupMode: true,
    userOverride: BarTrayChevronStyle.dots,
  );
  _expect(
    overrideStyle == BarTrayChevronStyle.dots,
    'user chevron style override takes precedence over preset default',
  );

  final settings = BarSettings.defaults.copyWith(
    trayFold: BarTrayFold.popover,
    trayChevronStyle: BarTrayChevronStyle.autoEdge,
    trayPopoutOnAttention: true,
  );
  final encoded = <String, dynamic>{};
  settings.writeJson(encoded);
  final decoded = BarSettings.fromJson(encoded);
  _expect(
    decoded.trayFold == BarTrayFold.popover &&
        decoded.trayChevronStyle == BarTrayChevronStyle.autoEdge &&
        decoded.trayPopoutOnAttention == true,
    'BarSettings JSON round-trips trayFold, trayChevronStyle, and trayPopoutOnAttention',
  );

  final taskbarFixture = ShellPreset(
    id: 'taskbar',
    label: 'Taskbar Fixture',
    look: 'mac',
    bar: <String, Object?>{
      'trayFold': 'popover',
      'trayChevronStyle': 'autoEdge',
      'trayPopoutOnAttention': true,
    },
  );
  final winApplied = BarSettings.defaults.withLayout(taskbarFixture.bar);
  _expect(
    winApplied.trayFold == BarTrayFold.popover &&
        winApplied.trayChevronStyle == BarTrayChevronStyle.autoEdge &&
        winApplied.trayPopoutOnAttention == true,
    'Taskbar fixture layout configures popover + autoEdge + attention popout',
  );
  final macRestored = winApplied.withLayout(ShellPreset.mac.bar);
  _expect(
    macRestored.trayFold == BarTrayFold.inline &&
        macRestored.trayChevronStyle == null &&
        macRestored.trayPopoutOnAttention == false,
    'Switching back to ShellPreset.mac restores clean inline default',
  );

  // 3. Attention popout filtering.
  final urgentPopouts = resolveAttentionPopoutKeys(
    foldedKeys: const <String>['telegram', 'fcitx', 'clash'],
    attentionKeys: const <String>{'telegram', 'discord'},
    popoutEnabled: true,
  );
  _expect(
    urgentPopouts.length == 1 && urgentPopouts.contains('telegram'),
    'resolveAttentionPopoutKeys surfaces only folded items needing attention',
  );
  _expect(
    resolveAttentionPopoutKeys(
      foldedKeys: const <String>['telegram'],
      attentionKeys: const <String>{'telegram'},
      popoutEnabled: false,
    ).isEmpty,
    'resolveAttentionPopoutKeys returns empty when disabled',
  );

  // 4. Bidirectional drag tier mutation (promote out of grid & fold into grid).
  final promoted = promoteTrayItemToBar(
    key: 'telegram',
    order: const <String>['telegram', 'fcitx', 'clash'],
    shown: const <String>{'fcitx'},
    hidden: const <String>{'telegram', 'clash'},
    alwaysHidden: const <String>{},
    never: const <String>{},
  );
  _expect(
    promoted.shown.contains('telegram') && !promoted.hidden.contains('telegram'),
    'promoteTrayItemToBar moves icon from overflow grid to Always Visible',
  );

  final folded = foldTrayItemToOverflow(
    key: 'fcitx',
    order: promoted.order,
    shown: promoted.shown,
    hidden: promoted.hidden,
    alwaysHidden: promoted.alwaysHidden,
    never: promoted.never,
  );
  _expect(
    folded.hidden.contains('fcitx') && !folded.shown.contains('fcitx'),
    'foldTrayItemToOverflow moves visible icon into overflow grid',
  );

  final protectedAttempt = foldTrayItemToOverflow(
    key: 'status.tray',
    order: const <String>['status.tray'],
    shown: const <String>{'status.tray'},
    hidden: const <String>{},
    alwaysHidden: const <String>{},
    never: const <String>{},
  );
  _expect(
    protectedAttempt.shown.contains('status.tray') &&
        !protectedAttempt.hidden.contains('status.tray'),
    'protected tray keys cannot be folded away',
  );

  final metrics4 = TrayOverflowGridMetrics.compute(itemCount: 4);
  final metrics8 = TrayOverflowGridMetrics.compute(itemCount: 8);
  _expect(
    metrics4.columns == 4 &&
        metrics8.columns == 4 &&
        metrics4.cellSize == 36.0 &&
        metrics4.popupWidth > 140,
    'Windows 11 overflow grid computes 4-column 36x36 square-tile layout',
  );

  // 5. Windows 11 2-item taskbar background right-click menu pack spec.
  final winSysMenu = PresetDockSystemMenuPacks.builtin(
    KitShellArchetype.windows,
  );
  final winMenuAtoms = <String>[
    for (final child in winSysMenu.spec.root.children) child.atomId,
  ];
  _expect(
    winMenuAtoms.length == 2 &&
        winMenuAtoms[0] == 'dock.menu.task_manager' &&
        winMenuAtoms[1] == 'dock.menu.settings' &&
        winSysMenu.spec.root.children[1].atomOptions['showEditLayout'] == false,
    'Windows 11 taskbar background right-click has exact 2 items (Task Manager + Taskbar settings)',
  );

  // 6. Win+X Power User menu groups, items, and manifest slot registration.
  _expect(
    kFluentWinXMenuGroups.length == 3,
    'Win+X menu has 3 grouped sections',
  );
  final topItems = flattenWinXTopLevelItems();
  final topIds = topItems.map((e) => e.id).toSet();
  _expect(
    topIds.containsAll(const <WinXActionId>{
      WinXActionId.installedApps,
      WinXActionId.terminal,
      WinXActionId.fileExplorer,
      WinXActionId.taskManager,
      WinXActionId.settings,
      WinXActionId.search,
      WinXActionId.run,
      WinXActionId.powerSubmenu,
      WinXActionId.desktop,
    }),
    'Win+X menu contains all 9 required power-user actions',
  );
  final powerItem = topItems.firstWhere(
    (e) => e.id == WinXActionId.powerSubmenu,
  );
  _expect(
    powerItem.children.length == 4 &&
        powerItem.children.map((e) => e.id).toSet().containsAll(
          const <WinXActionId>{
            WinXActionId.powerLock,
            WinXActionId.powerSleep,
            WinXActionId.powerRestart,
            WinXActionId.powerShutdown,
          },
        ),
    'Win+X power submenu contains Lock, Sleep, Restart, and Shut down',
  );
  final winxManifestFixture = ShellManifest(
    id: 'taskbar',
    name: 'Taskbar Fixture',
    surfaces: const <ShellSurfaceSpec>[
      ShellSurfaceSpec(
        id: 'windows.winx_menu',
        slot: 'launcherContextMenu',
        role: ShellSurfaceRole.panel,
        root: KitModNode(
          id: 'winx_root',
          kind: KitModNodeKind.atom,
          atomId: 'start.winx_menu',
        ),
      ),
    ],
  );
  final winxSurface = winxManifestFixture.surfaceBySlot('launcherContextMenu');
  _expect(
    winxSurface != null &&
        winxSurface.id == 'windows.winx_menu' &&
        winxSurface.root.atomId == 'start.winx_menu',
    'taskbar manifest fixture registers windows.winx_menu on launcherContextMenu slot',
  );

  if (exitCode == 0) {
    stdout.writeln('PASS: phase_b_tray_and_win11_test (all assertions passed)');
  }
}
