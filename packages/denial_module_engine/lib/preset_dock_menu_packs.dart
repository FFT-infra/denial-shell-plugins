/// Pure-Dart declarative Dock Application Context Menu packs across every
/// [KitShellArchetype].
///
/// Every Dock app right-click menu is composed from first-class interactive
/// system atoms (`dock.app.header`, `dock.app.windows`, `dock.app.recent`,
/// `dock.app.actions`, `dock.app.options`, `dock.app.window_ops`,
/// `dock.app.custom_actions`, `dock.app.quit`) so users can clone, reorder,
/// prune, toggle icon/inline-button styles, or augment the per-app Dock menu
/// with custom nodes in Module Studio.
library;

import 'package:denial_design/kit_panel_style.dart';

import 'mod_registry.dart';
import 'mod_schema.dart';

/// Complete declarative specification for a preset's Dock application menu.
class PresetDockMenuPack {
  const PresetDockMenuPack({required this.spec, required this.width});

  final KitModSpec spec;
  final double width;
}

/// Pure-Dart catalog & override resolver for declarative Dock application
/// right-click menus across all [KitShellArchetype] presets.
abstract final class PresetDockMenuPacks {
  static String moduleId(KitShellArchetype arch) =>
      'panel.dock_app_menu.${arch.name}';

  static const String globalModuleId = 'panel.dock_app_menu';

  /// Resolves the active declarative Dock app menu pack for [arch].
  ///
  /// Precedence:
  /// 1. Per-preset user override (`panel.dock_app_menu.<arch>`)
  /// 2. Global user override (`panel.dock_app_menu`)
  /// 3. Built-in archetype pack
  static PresetDockMenuPack resolve(KitShellArchetype arch) {
    final base = builtin(arch);
    final perArch = kitModules.byId(moduleId(arch));
    if (perArch != null) {
      return PresetDockMenuPack(spec: perArch, width: base.width);
    }
    final global = kitModules.byId(globalModuleId);
    if (global != null) {
      return PresetDockMenuPack(spec: global, width: base.width);
    }
    return base;
  }

  /// Whether the user has saved either a per-preset or global override for
  /// [arch]'s Dock app menu.
  static bool hasUserOverride(KitShellArchetype arch) =>
      kitModules.byId(moduleId(arch)) != null ||
      kitModules.byId(globalModuleId) != null;

  /// Clones the built-in Dock app menu pack for [arch] into [kitModules] so
  /// the user can edit it live in Module Studio.
  static KitModSpec cloneToUser(KitShellArchetype arch) {
    final id = moduleId(arch);
    final existing = kitModules.byId(id);
    if (existing != null) return existing;
    final copy = builtin(arch).spec;
    kitModules.upsert(copy);
    return copy;
  }

  /// Removes any per-preset override for [arch], restoring the built-in pack
  /// (or global override if present).
  static void resetUserOverride(KitShellArchetype arch) {
    kitModules.remove(moduleId(arch));
  }

  /// Built-in declarative Dock app menu pack tailored for [arch].
  static PresetDockMenuPack builtin(KitShellArchetype arch) {
    final id = moduleId(arch);
    final width = switch (arch) {
      KitShellArchetype.windows => 252.0,
      KitShellArchetype.denial => 244.0,
      KitShellArchetype.plasma => 236.0,
      KitShellArchetype.gnome ||
      KitShellArchetype.hyprpanel ||
      KitShellArchetype.noctalia ||
      KitShellArchetype.caelestia ||
      KitShellArchetype.clavis ||
      KitShellArchetype.dms => 228.0,
      _ => 224.0,
    };
    return PresetDockMenuPack(
      width: width,
      spec: KitModSpec(
        id: id,
        name: '${arch.label} Dock App Menu',
        description:
            'Declarative right-click context menu for Dock applications in ${arch.label}.',
        icon: 'square.stack.3d.up',
        hosts: const <KitModHost>{KitModHost.dock},
        root: _treeFor(arch),
      ),
    );
  }

  static KitModNode _treeFor(KitShellArchetype arch) {
    switch (arch) {
      case KitShellArchetype.macos:
        return const KitModNode(
          id: 'dock_app_menu_root',
          kind: KitModNodeKind.column,
          gap: 0,
          align: 'stretch',
          children: <KitModNode>[
            KitModNode(
              id: 'dock_windows',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.windows',
              visibleWhen: 'app.running == true',
              atomOptions: <String, Object?>{
                'showIcons': false,
                'showInlineActions': false,
                'showHeader': false,
                'maxWindows': 8,
              },
            ),
            KitModNode(
              id: 'dock_recent',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.recent',
              atomOptions: <String, Object?>{
                'showIcons': false,
                'showHeader': false,
                'maxItems': 5,
              },
            ),
            KitModNode(
              id: 'dock_actions_running',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.actions',
              visibleWhen: 'app.running == true',
              atomOptions: <String, Object?>{
                'showIcons': false,
                'desktopActionsFirst': false,
                'showHeader': false,
              },
            ),
            KitModNode(
              id: 'dock_options',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.options',
              atomOptions: <String, Object?>{
                'flat': false,
                'showIcons': false,
                'showInFiles': true,
                'showAutostart': true,
              },
            ),
            KitModNode(
              id: 'dock_actions_closed',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.actions',
              visibleWhen: 'app.running == false',
              atomOptions: <String, Object?>{
                'showIcons': false,
                'desktopActionsFirst': false,
                'showHeader': false,
              },
            ),
            KitModNode(
              id: 'dock_window_ops',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.window_ops',
              visibleWhen: 'app.running == true',
              atomOptions: <String, Object?>{
                'showIcons': false,
                'showAllWindows': true,
                'showHide': true,
                'hideAsMinimize': false,
                'groupWithFollowing': true,
              },
            ),
            KitModNode(
              id: 'dock_quit',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.quit',
              visibleWhen: 'app.running == true',
              atomOptions: <String, Object?>{
                'showIcons': false,
                'forceQuitMode': 'altSwap',
              },
            ),
            KitModNode(
              id: 'dock_custom_actions',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.custom_actions',
              atomOptions: <String, Object?>{'showIcons': false},
            ),
          ],
        );

      case KitShellArchetype.windows:
        return const KitModNode(
          id: 'dock_app_menu_root',
          kind: KitModNodeKind.column,
          gap: 0,
          align: 'stretch',
          children: <KitModNode>[
            KitModNode(
              id: 'dock_windows',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.windows',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'showInlineActions': true,
                'showHeader': true,
                'maxWindows': 8,
              },
            ),
            KitModNode(
              id: 'dock_recent',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.recent',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'showHeader': true,
                'maxItems': 5,
              },
            ),
            KitModNode(
              id: 'dock_actions',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.actions',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'desktopActionsFirst': true,
                'showHeader': true,
                'windowsJumpList': true,
              },
            ),
            KitModNode(
              id: 'dock_options',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.options',
              atomOptions: <String, Object?>{
                'flat': true,
                'showIcons': true,
                'showInFiles': false,
                'groupWithFollowing': true,
              },
            ),
            KitModNode(
              id: 'dock_quit',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.quit',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'forceQuitMode': 'altSwap',
              },
            ),
            KitModNode(
              id: 'dock_custom_actions',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.custom_actions',
              atomOptions: <String, Object?>{'showIcons': true},
            ),
          ],
        );

      case KitShellArchetype.plasma:
        return const KitModNode(
          id: 'dock_app_menu_root',
          kind: KitModNodeKind.column,
          gap: 0,
          align: 'stretch',
          children: <KitModNode>[
            KitModNode(
              id: 'dock_windows',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.windows',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'showInlineActions': true,
                'showHeader': false,
                'maxWindows': 8,
              },
            ),
            KitModNode(
              id: 'dock_recent',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.recent',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'showHeader': true,
                'maxItems': 5,
              },
            ),
            KitModNode(
              id: 'dock_actions',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.actions',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'desktopActionsFirst': true,
                'showHeader': false,
              },
            ),
            KitModNode(
              id: 'dock_options',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.options',
              atomOptions: <String, Object?>{
                'flat': true,
                'showIcons': true,
                'showInFiles': false,
                'groupWithFollowing': true,
              },
            ),
            KitModNode(
              id: 'dock_window_ops',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.window_ops',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'showAllWindows': false,
                'showHide': true,
                'hideAsMinimize': true,
              },
            ),
            KitModNode(
              id: 'dock_custom_actions',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.custom_actions',
              atomOptions: <String, Object?>{'showIcons': true},
            ),
            KitModNode(
              id: 'dock_quit',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.quit',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'forceQuitMode': 'always',
              },
            ),
          ],
        );

      case KitShellArchetype.gnome:
      case KitShellArchetype.hyprpanel:
      case KitShellArchetype.noctalia:
      case KitShellArchetype.caelestia:
      case KitShellArchetype.axshell:
      case KitShellArchetype.omarchy:
      case KitShellArchetype.cosmic:
      case KitShellArchetype.material:
      case KitShellArchetype.clavis:
      case KitShellArchetype.dms:
        return const KitModNode(
          id: 'dock_app_menu_root',
          kind: KitModNodeKind.column,
          gap: 0,
          align: 'stretch',
          children: <KitModNode>[
            KitModNode(
              id: 'dock_windows',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.windows',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'showInlineActions': true,
                'showHeader': false,
                'maxWindows': 8,
              },
            ),
            KitModNode(
              id: 'dock_recent',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.recent',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'showHeader': true,
                'maxItems': 5,
              },
            ),
            KitModNode(
              id: 'dock_actions',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.actions',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'desktopActionsFirst': true,
                'showHeader': false,
              },
            ),
            KitModNode(
              id: 'dock_options',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.options',
              atomOptions: <String, Object?>{
                'flat': true,
                'showIcons': true,
                'showInFiles': false,
              },
            ),
            KitModNode(
              id: 'dock_custom_actions',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.custom_actions',
              atomOptions: <String, Object?>{'showIcons': true},
            ),
            KitModNode(
              id: 'dock_quit',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.quit',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'forceQuitMode': 'always',
              },
            ),
          ],
        );

      case KitShellArchetype.denial:
      case KitShellArchetype.cutefish:
        return const KitModNode(
          id: 'dock_app_menu_root',
          kind: KitModNodeKind.column,
          gap: 0,
          align: 'stretch',
          children: <KitModNode>[
            KitModNode(
              id: 'dock_header',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.header',
            ),
            KitModNode(
              id: 'dock_windows',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.windows',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'showInlineActions': true,
                'showHeader': false,
                'maxWindows': 8,
              },
            ),
            KitModNode(
              id: 'dock_recent',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.recent',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'showHeader': true,
                'maxItems': 5,
              },
            ),
            KitModNode(
              id: 'dock_actions',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.actions',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'desktopActionsFirst': false,
                'showHeader': false,
              },
            ),
            KitModNode(
              id: 'dock_options',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.options',
              atomOptions: <String, Object?>{
                'flat': false,
                'showIcons': true,
                'showInFiles': true,
                'groupWithFollowing': true,
              },
            ),
            KitModNode(
              id: 'dock_window_ops',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.window_ops',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'showAllWindows': true,
                'showHide': true,
                'hideAsMinimize': false,
              },
            ),
            KitModNode(
              id: 'dock_custom_actions',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.custom_actions',
              atomOptions: <String, Object?>{'showIcons': true},
            ),
            KitModNode(
              id: 'dock_quit',
              kind: KitModNodeKind.atom,
              atomId: 'dock.app.quit',
              atomOptions: <String, Object?>{
                'showIcons': true,
                'forceQuitMode': 'always',
              },
            ),
          ],
        );
    }
  }
}

/// Complete declarative specification for a preset's Dock divider/surface
/// system menu (`panel.dock_menu.<arch>`).
class PresetDockSystemMenuPack {
  const PresetDockSystemMenuPack({required this.spec, required this.width});

  final KitModSpec spec;
  final double width;
}

/// Pure-Dart catalog & override resolver for declarative Dock divider / surface
/// context menus across every [KitShellArchetype] preset.
abstract final class PresetDockSystemMenuPacks {
  static String moduleId(KitShellArchetype arch) =>
      'panel.dock_menu.${arch.name}';

  static const String globalModuleId = 'panel.dock_menu';

  static PresetDockSystemMenuPack resolve(KitShellArchetype arch) {
    final base = builtin(arch);
    final perArch = kitModules.byId(moduleId(arch));
    if (perArch != null) {
      return PresetDockSystemMenuPack(spec: perArch, width: base.width);
    }
    final global = kitModules.byId(globalModuleId);
    if (global != null) {
      return PresetDockSystemMenuPack(spec: global, width: base.width);
    }
    return base;
  }

  static bool hasUserOverride(KitShellArchetype arch) =>
      kitModules.byId(moduleId(arch)) != null ||
      kitModules.byId(globalModuleId) != null;

  static KitModSpec cloneToUser(KitShellArchetype arch) {
    final id = moduleId(arch);
    final existing = kitModules.byId(id);
    if (existing != null) return existing;
    final copy = builtin(arch).spec;
    kitModules.upsert(copy);
    return copy;
  }

  static void resetUserOverride(KitShellArchetype arch) {
    kitModules.remove(moduleId(arch));
  }

  static PresetDockSystemMenuPack builtin(KitShellArchetype arch) {
    final id = moduleId(arch);
    if (arch == KitShellArchetype.windows) {
      return PresetDockSystemMenuPack(
        width: 204.0,
        spec: KitModSpec(
          id: id,
          name: '${arch.label} Taskbar Context Menu',
          description:
              'Authentic 2-item Windows 11 taskbar context menu (Task Manager and Taskbar settings).',
          icon: 'dock.rectangle',
          hosts: const <KitModHost>{KitModHost.dock},
          root: const KitModNode(
            id: 'dock_menu_root',
            kind: KitModNodeKind.column,
            align: 'stretch',
            gap: 0,
            children: <KitModNode>[
              KitModNode(
                id: 'dock_menu_task_manager',
                kind: KitModNodeKind.atom,
                atomId: 'dock.menu.task_manager',
                atomOptions: <String, Object?>{'showIcons': true},
              ),
              KitModNode(
                id: 'dock_menu_settings',
                kind: KitModNodeKind.atom,
                atomId: 'dock.menu.settings',
                atomOptions: <String, Object?>{
                  'showIcons': true,
                  'showEditLayout': false,
                  'noLeadingDivider': true,
                },
              ),
            ],
          ),
        ),
      );
    }
    final showIcons = arch != KitShellArchetype.macos;
    final macRowsOnly = arch == KitShellArchetype.macos;
    final width = switch (arch) {
      KitShellArchetype.denial => 232.0,
      KitShellArchetype.macos => 210.0,
      _ => 224.0,
    };
    return PresetDockSystemMenuPack(
      width: width,
      spec: KitModSpec(
        id: id,
        name: '${arch.label} Dock Divider Menu',
        description:
            'Declarative Dock divider and surface context menu for ${arch.label}.',
        icon: 'dock.rectangle',
        hosts: const <KitModHost>{KitModHost.dock},
        root: KitModNode(
          id: 'dock_menu_root',
          kind: KitModNodeKind.column,
          align: 'stretch',
          gap: 0,
          children: <KitModNode>[
            KitModNode(
              id: 'dock_menu_launcher_system',
              kind: KitModNodeKind.atom,
              atomId: 'dock.menu.launcher_system',
              atomOptions: <String, Object?>{
                'showIcons': showIcons,
                'alwaysShow': false,
              },
            ),
            KitModNode(
              id: 'dock_menu_autohide',
              kind: KitModNodeKind.atom,
              atomId: 'dock.menu.autohide',
              atomOptions: <String, Object?>{'showIcons': showIcons},
            ),
            KitModNode(
              id: 'dock_menu_magnification',
              kind: KitModNodeKind.atom,
              atomId: 'dock.menu.magnification',
              atomOptions: <String, Object?>{'showIcons': showIcons},
            ),
            KitModNode(
              id: 'dock_menu_position',
              kind: KitModNodeKind.atom,
              atomId: 'dock.menu.position',
              atomOptions: <String, Object?>{
                'showIcons': showIcons,
                'inline': false,
              },
            ),
            KitModNode(
              id: 'dock_menu_arrange',
              kind: KitModNodeKind.atom,
              atomId: 'dock.menu.arrange',
              atomOptions: <String, Object?>{'showIcons': showIcons},
            ),
            if (!macRowsOnly)
              KitModNode(
                id: 'dock_menu_add_items',
                kind: KitModNodeKind.atom,
                atomId: 'dock.menu.add_items',
                atomOptions: <String, Object?>{'showIcons': showIcons},
              ),
            KitModNode(
              id: 'dock_menu_custom_actions',
              kind: KitModNodeKind.atom,
              atomId: 'dock.menu.custom_actions',
              atomOptions: <String, Object?>{'showIcons': showIcons},
            ),
            KitModNode(
              id: 'dock_menu_settings',
              kind: KitModNodeKind.atom,
              atomId: 'dock.menu.settings',
              atomOptions: <String, Object?>{
                'showIcons': showIcons,
                'showEditLayout': true,
              },
            ),
          ],
        ),
      ),
    );
  }
}
