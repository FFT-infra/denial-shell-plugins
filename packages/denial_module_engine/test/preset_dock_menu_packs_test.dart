import 'dart:io';

import 'package:denial_design/kit_panel_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/preset_dock_menu_packs.dart';
import 'package:denial_services/kit_action_registry.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    stderr.writeln('FAIL: $message');
    exitCode = 1;
  }
}

void main() {
  kitModules.persistToStore = false;
  kitModules.loadJson(null, persist: false);

  // 1. Every archetype produces a valid built-in Dock App Menu pack.
  for (final arch in KitShellArchetype.values) {
    final pack = PresetDockMenuPacks.builtin(arch);
    _expect(
      pack.spec.id == 'panel.dock_app_menu.${arch.name}',
      'builtin id matches for ${arch.name}',
    );
    _expect(
      pack.width >= 220 && pack.width <= 260,
      'builtin width in valid range for ${arch.name}',
    );
    _expect(
      pack.spec.root.children.isNotEmpty,
      'builtin tree has children for ${arch.name}',
    );
    _expect(
      pack.spec.hosts.contains(KitModHost.dock),
      'builtin targets dock host for ${arch.name}',
    );
  }

  // 2. Golden macOS archetype checks: authentic structure, iconless rows,
  //    no unwanted top header, Alt/Option Force Quit swap, contiguous system block.
  final mac = PresetDockMenuPacks.builtin(KitShellArchetype.macos);
  final macAtoms = <String>[
    for (final c in mac.spec.root.children) c.atomId,
  ];
  _expect(
    !macAtoms.contains('dock.app.header'),
    'macOS Dock app menu omits unwanted top title header',
  );
  _expect(
    macAtoms.join(',') ==
        'dock.app.windows,dock.app.recent,dock.app.actions,dock.app.options,dock.app.actions,dock.app.window_ops,dock.app.quit,dock.app.custom_actions',
    'macOS Dock app menu places Options above Open when closed and separates Options above/below when running',
  );
  final macWin = mac.spec.root.findById('dock_windows')!;
  _expect(
    macWin.atomOptions['showIcons'] == false &&
        macWin.atomOptions['showInlineActions'] == false,
    'macOS window rows are iconless and free of inline -/x clutter',
  );
  final macOpts = mac.spec.root.findById('dock_options')!;
  _expect(
    macOpts.atomOptions['flat'] == false &&
        macOpts.atomOptions['showIcons'] == false &&
        macOpts.atomOptions['showAutostart'] == true &&
        macOpts.atomOptions['groupWithFollowing'] != true,
    'macOS Options is an iconless submenu with Open at Login and clean separators above & below',
  );
  final macClosedActions = mac.spec.root.findById('dock_actions_closed')!;
  _expect(
    macClosedActions.visibleWhen == 'app.running == false',
    'closed macOS app places Open directly below Options',
  );
  final macQuit = mac.spec.root.findById('dock_quit')!;
  _expect(
    macQuit.atomOptions['showIcons'] == false &&
        macQuit.atomOptions['forceQuitMode'] == 'altSwap',
    'macOS Quit uses live Alt/Option Force Quit swap',
  );

  // 3. Resolution precedence: per-preset > global > built-in.
  const globalSpec = KitModSpec(
    id: PresetDockMenuPacks.globalModuleId,
    name: 'Global Custom Dock Menu',
    hosts: <KitModHost>{KitModHost.dock},
    root: KitModNode(
      id: 'custom_global',
      kind: KitModNodeKind.column,
      children: <KitModNode>[
        KitModNode(
          id: 'only_quit',
          kind: KitModNodeKind.atom,
          atomId: 'dock.app.quit',
        ),
      ],
    ),
  );
  kitModules.upsert(globalSpec);
  _expect(
    PresetDockMenuPacks.hasUserOverride(KitShellArchetype.macos),
    'global override detected',
  );
  _expect(
    PresetDockMenuPacks.resolve(KitShellArchetype.macos).spec.id ==
        PresetDockMenuPacks.globalModuleId,
    'global override takes precedence over built-in',
  );

  final clonedMac = PresetDockMenuPacks.cloneToUser(KitShellArchetype.macos);
  _expect(
    clonedMac.id == PresetDockMenuPacks.moduleId(KitShellArchetype.macos),
    'cloneToUser creates per-preset spec',
  );
  _expect(
    PresetDockMenuPacks.resolve(KitShellArchetype.macos).spec.id ==
        clonedMac.id,
    'per-preset override takes precedence over global',
  );

  PresetDockMenuPacks.resetUserOverride(KitShellArchetype.macos);
  _expect(
    PresetDockMenuPacks.resolve(KitShellArchetype.macos).spec.id ==
        PresetDockMenuPacks.globalModuleId,
    'resetUserOverride falls back to global when present',
  );
  kitModules.remove(PresetDockMenuPacks.globalModuleId);
  _expect(
    !PresetDockMenuPacks.hasUserOverride(KitShellArchetype.macos),
    'removing both overrides restores built-in state',
  );

  // 4. Custom dock_app command parsing & placeholder expansion.
  final parsed = parseKitContextMenuCommand(
    'Copy App ID::wl-copy "{appId}" # {appName} ({launchId})',
    appId: 'org.denial.Terminal',
    appName: 'Terminal',
    launchId: 'foot.desktop',
  );
  _expect(parsed.label == 'Copy App ID', 'custom command extracts label');
  _expect(
    parsed.command == 'wl-copy "org.denial.Terminal" # Terminal (foot.desktop)',
    'custom command expands {appId}, {appName}, and {launchId}',
  );
  final plain = parseKitContextMenuCommand('foot');
  _expect(
    plain.label == 'foot' && plain.command == 'foot',
    'plain command uses raw string as both label and command',
  );

  // 5. PresetDockSystemMenuPacks covers every archetype with panel.dock_menu.<arch>
  for (final arch in KitShellArchetype.values) {
    final sys = PresetDockSystemMenuPacks.resolve(arch);
    final atoms = <String>[
      for (final n in sys.spec.root.children)
        if (n.atomId.isNotEmpty) n.atomId,
    ];
    if (arch == KitShellArchetype.windows) {
      final settingsNode = sys.spec.root.findById('dock_menu_settings');
      _expect(
        sys.spec.id == 'panel.dock_menu.windows' &&
            atoms.length == 2 &&
            atoms[0] == 'dock.menu.task_manager' &&
            atoms[1] == 'dock.menu.settings' &&
            settingsNode?.atomOptions['showEditLayout'] == false,
        'Windows 11 taskbar system menu uses authentic 2-item Task Manager + Taskbar settings pack',
      );
    } else {
      _expect(
        sys.spec.id == 'panel.dock_menu.${arch.name}' &&
            atoms.contains('dock.menu.autohide') &&
            atoms.contains('dock.menu.magnification') &&
            atoms.contains('dock.menu.position') &&
            atoms.contains('dock.menu.settings'),
        'Dock system menu for ${arch.name} contains core dock.menu.* atoms',
      );
    }
  }
  final clonedSys = PresetDockSystemMenuPacks.cloneToUser(
    KitShellArchetype.macos,
  );
  _expect(
    PresetDockSystemMenuPacks.hasUserOverride(KitShellArchetype.macos) &&
        PresetDockSystemMenuPacks.resolve(KitShellArchetype.macos).spec.id ==
            clonedSys.id,
    'PresetDockSystemMenuPacks cloneToUser registers user override',
  );
  PresetDockSystemMenuPacks.resetUserOverride(KitShellArchetype.macos);

  if (exitCode == 0) {
    stdout.writeln('PASS: preset_dock_menu_packs_test (all assertions passed)');
  }
}
