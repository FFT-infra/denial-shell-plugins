import 'dart:io';

import 'package:denial_design/kit_panel_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/preset_popover_packs.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('Architecture guard failed: $message');
}

void _walkModNodes(KitModNode node, void Function(KitModNode n) visit) {
  visit(node);
  for (final child in node.children) {
    _walkModNodes(child, visit);
  }
}

/// Enforces `denial_topbar_ui` runtime, single-core, & widget invariants
/// (repo-wide layer DAG, raw `Process.*`, `ref.read` in `dispose()`, retired
/// paths, and version pins run in `tools/check_arch.dart`):
/// 1. No duplicate `useCustomShell` capability checks outside SSOT.
/// 2. Every [KitShellArchetype] has built-in `primaryPanel` (with all 13
///    subpages) & `notificationPanel` surfaces in [shellManifestRegistry].
/// 3. Legacy dual-track panel files stay deleted and [KitModPanelCallbacks]
///    carries zero Dart closures.
/// 4. Canonical `MacRow`, `Reveal`, `MacHeader`, and `CcCapsuleTile` invariants
///    remain intact (including universal `<` back button visibility).
/// 5. Every `atomId` referenced by all 15 built-in manifests (root + subpages)
///    is registered in `shell_atoms` / `shell_popover_atoms` /
///    `shell_media_popover_atoms`.
/// 6. Every statically dispatched [ShellActionEnvelope] ID and `CcPowerRow`
///    immediate power action has a bound handler, and every subpage drill-in
///    target exists in `standardShellSubpages`.
void main() {
  final libDir = Directory('lib');
  if (!libDir.existsSync()) {
    throw StateError('Run from packages/denial_topbar_ui');
  }

  final duplicateCustomCheck = RegExp(
    r'archetype\s*!=\s*KitShellArchetype\.macos\s*&&\s*archetype\s*!=\s*KitShellArchetype\.denial',
  );

  for (final entity in libDir.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final text = entity.readAsStringSync();
    _expect(
      !duplicateCustomCheck.hasMatch(text),
      '${entity.path} must use KitShellArchetype.usesCustomControlCenter',
    );
  }

  registerCoreShellManifests();
  const requiredSubpages = <String>[
    'wifi',
    'bluetooth',
    'sound',
    'display',
    'battery',
    'powermode',
    'media',
    'caffeine',
    'timer',
    'clipboard',
    'input',
    'shortcuts',
    'vitals',
  ];
  for (final arch in KitShellArchetype.values) {
    final cc = shellManifestRegistry.resolveSurfaceForSlot(
      arch.name,
      'primaryPanel',
      fallbackArchetype: arch.name,
    );
    final nc = shellManifestRegistry.resolveSurfaceForSlot(
      arch.name,
      'notificationPanel',
      fallbackArchetype: arch.name,
    );
    _expect(
      cc != null && (cc.root.children.isNotEmpty || cc.root.atomId.isNotEmpty),
      'shellManifestRegistry missing primaryPanel for ${arch.name}',
    );
    for (final subId in requiredSubpages) {
      _expect(
        cc!.subpages.containsKey(subId),
        'primaryPanel for ${arch.name} missing required subpage "$subId"',
      );
    }
    _expect(
      nc != null && (nc.root.children.isNotEmpty || nc.root.atomId.isNotEmpty),
      'shellManifestRegistry missing notificationPanel for ${arch.name}',
    );

    // Media detail popover matches pre-3B behavior: macos keeps compact body
    // without the redundant header bar, while all other archetypes include media.header.
    final mediaAtoms = <String>{};
    _walkModNodes(
      PresetPopoverPacks.builtin(KitPopoverKind.media, arch).spec.root,
      (n) {
        if (n.kind == KitModNodeKind.atom && n.atomId.isNotEmpty) {
          mediaAtoms.add(n.atomId);
        }
      },
    );
    final expectHeader = arch != KitShellArchetype.macos;
    _expect(
      mediaAtoms.contains('media.header') == expectHeader,
      'PresetPopoverPacks media popover for ${arch.name} header expectation mismatch ($expectHeader)',
    );
  }

  // Guard #5: Every atomId referenced across all built-in manifests must exist
  // in the registered topbar atom catalogs.
  final registeredAtoms = <String>{};
  final atomSpecRe = RegExp(r"KitModAtomSpec\(\s*id:\s*'([^']+)'");
  for (final atomFile in const <String>[
    'lib/src/shell_atoms.dart',
    'lib/src/panels/fluent_shell_atoms_registry.dart',
    'lib/src/shell_popover_atoms.dart',
    'lib/src/shell_media_popover_atoms.dart',
    'lib/src/surface/shell_bar_atoms.dart',
    '../denial_dock_ui/lib/src/dock_surface_atom.dart',
  ]) {
    final src = File(atomFile).readAsStringSync();
    for (final m in atomSpecRe.allMatches(src)) {
      registeredAtoms.add(m.group(1)!);
    }
  }
  _expect(registeredAtoms.length >= 45, 'Expected >= 45 registered atoms');

  for (final mid in shellManifestRegistry.registeredIds) {
    final manifest = shellManifestRegistry.resolve(mid)!;
    for (final surface in manifest.surfaces) {
      void checkTree(KitModNode root, String scope) {
        _walkModNodes(root, (n) {
          if (n.kind == KitModNodeKind.atom && n.atomId.isNotEmpty) {
            _expect(
              registeredAtoms.contains(n.atomId),
              'Manifest "${manifest.id}" ($scope) references unregistered atomId "${n.atomId}"',
            );
          }
        });
      }

      checkTree(surface.root, surface.id);
      for (final entry in surface.subpages.entries) {
        checkTree(entry.value.root, '${surface.id}#${entry.key}');
      }
    }
  }

  // Guard #6: Every statically dispatched ShellActionEnvelope ID and CcPowerRow
  // immediate action must be bound in shell_action_handlers*.dart.
  final boundActions = <String>{};
  final bindRe = RegExp(r"_?bind\(\s*'([^']+)'");
  for (final handlerFile in const <String>[
    'lib/src/surface/shell_action_handlers.dart',
    'lib/src/surface/shell_action_media_audio_handlers.dart',
    'lib/src/surface/shell_action_extra_handlers.dart',
  ]) {
    final src = File(handlerFile).readAsStringSync();
    for (final m in bindRe.allMatches(src)) {
      boundActions.add(m.group(1)!);
    }
  }
  final crossLayerDockFile = File(
    '../denial_dock_ui/lib/src/dock_live_edit_helper.dart',
  );
  if (crossLayerDockFile.existsSync()) {
    final regRe = RegExp(r"shellActions\.registerHandler\(\s*'([^']+)'");
    for (final m in regRe.allMatches(crossLayerDockFile.readAsStringSync())) {
      boundActions.add(m.group(1)!);
    }
  }
  final envRe = RegExp(r"ShellActionEnvelope\(\s*id:\s*'([^']+)'");
  final subTargetRe = RegExp(r"pushShellSubpageFromTile\([^,]+,\s*'([^']+)'");
  final canonicalSubpages = standardShellSubpages('guard').keys.toSet();
  for (final entity in libDir.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final src = entity.readAsStringSync();
    for (final m in envRe.allMatches(src)) {
      final actionId = m.group(1)!;
      if (actionId.contains(r'$')) continue;
      _expect(
        boundActions.contains(actionId),
        '${entity.path} dispatches unregistered ShellActionEnvelope "$actionId"',
      );
    }
    for (final m in subTargetRe.allMatches(src)) {
      final target = m.group(1)!;
      _expect(
        canonicalSubpages.contains(target),
        '${entity.path} drills into unknown subpage "$target"',
      );
    }
  }
  for (final powerAction in const <String>[
    'power.lock',
    'power.suspend',
    'power.reboot',
    'power.poweroff',
    'power.shutdown',
    'power.logout',
    'power.confirm_action',
  ]) {
    _expect(
      boundActions.contains(powerAction),
      'Missing handler for CcPowerRow action "$powerAction"',
    );
  }

  const deletedLegacyPaths = <String>[
    'lib/src/panels/control_center.dart',
    'lib/src/panels/cc_tile_shell.dart',
    'lib/src/panels/cc_tiles.dart',
    'lib/src/panels/notification_center.dart',
    '../denial_module_engine/lib/preset_panel_packs.dart',
  ];
  for (final path in deletedLegacyPaths) {
    _expect(
      !File(path).existsSync(),
      'Retired dual-track file must remain deleted: $path',
    );
  }

  final modAtoms = File(
    '../denial_module_engine/lib/mod_atoms.dart',
  ).readAsStringSync();
  final cbMatch = RegExp(
    r'class KitModPanelCallbacks\b[\s\S]*?\n\}',
  ).firstMatch(modAtoms);
  _expect(cbMatch != null, 'KitModPanelCallbacks class not found');
  final cbSource = cbMatch!.group(0)!;
  for (final forbidden in const <String>[
    'VoidCallback',
    'ValueChanged',
    'WidgetBuilder',
    'Function(',
    'nativeCcGridBuilder',
    'nativeNcFeedBuilder',
    'nativeNcWidgetsBuilder',
  ]) {
    _expect(
      !cbSource.contains(forbidden),
      'KitModPanelCallbacks must not carry closures/builders ($forbidden)',
    );
  }

  final macKit = File('../denial_design/lib/mac_kit.dart').readAsStringSync();
  final macHeaderMatch = RegExp(
    r'class MacHeader\b[\s\S]*?\n\}\n',
  ).firstMatch(macKit);
  _expect(macHeaderMatch != null, 'MacHeader class not found');
  final macHeaderSrc = macHeaderMatch!.group(0)!;
  _expect(
    macHeaderSrc.contains('final showBack = onBack != null;') &&
        !macHeaderSrc.contains('KitShellArchetype.macos'),
    'MacHeader must always render `<` back button when onBack != null without archetype hiding',
  );
  _expect(
    macKit.contains('shape: rowRadius') && macKit.contains('ringInside: true'),
    'MacRow must pass shape: rowRadius and ringInside: true to Pressable so focus rings never clip in Reveal/_Scroll',
  );
  _expect(
    macKit.contains('clipBehavior: _settledOpen ? Clip.none : Clip.hardEdge'),
    'Reveal must stop clipping once settled open so focus rings are not chopped off',
  );

  // Guard host panelBackStep + interceptBack unbind, tileMorph spring/prewarm
  // alignment, hideSubpageBackButton propagation, widget gallery size key, and NC lifecycle.
  final hostSrc = File(
    'lib/src/surface/declarative_panel_host.dart',
  ).readAsStringSync();
  _expect(
    hostSrc.contains('panelBackStep(') &&
        hostSrc.contains('_intercept?.call(null)') &&
        hostSrc.contains("config['popSubpageOnOutsideTap']") &&
        hostSrc.contains("config['hideSubpageBackButton']") &&
        hostSrc.contains('hideSubpageBackButton\n          ? GestureDetector('),
    'DeclarativePanelHost must use panelBackStep, unbind _intercept on dispose, honor popSubpageOnOutsideTap + hideSubpageBackButton, and pop back on non-interactive subpage taps when hideSubpageBackButton is true',
  );
  final motionSrc = File(
    'lib/src/surface/declarative_panel_motion.dart',
  ).readAsStringSync();
  _expect(
    motionSrc.contains('KitSpringTuning(400, 0.97)') &&
        motionSrc.contains('KitMorph.floatingHomeOpacity') &&
        motionSrc.contains('KitMorph.floatingDetailShellOpacity') &&
        motionSrc.contains('0.004'),
    'DeclarativeSubpageTransition must use calibrated near-critical tileMorph spring (400, 0.97) and 0.004 BackdropFilter pre-warm curves',
  );
  for (final atomFile in const <String>[
    'lib/src/shell_popover_atoms.dart',
    'lib/src/shell_media_popover_atoms.dart',
  ]) {
    final atomSrc = File(atomFile).readAsStringSync();
    _expect(
      atomSrc.contains('cb.hideSubpageBackButton'),
      '$atomFile must honor cb.hideSubpageBackButton',
    );
  }
  final popoverAtomsSrc = File('lib/src/shell_popover_atoms.dart').readAsStringSync();
  _expect(
    popoverAtomsSrc.contains('hideSubpageBackButton: outerCb.hideSubpageBackButton'),
    'DeclarativeDetailPopover must forward outerCb.hideSubpageBackButton',
  );
  final runtimeCtrlSrc = File(
    'lib/src/surface/shell_runtime_controller.dart',
  ).readAsStringSync();
  _expect(
    runtimeCtrlSrc.contains('..[widgetSizeKey(id)] = TileSize(size.w, size.h)') &&
        runtimeCtrlSrc.contains('ShellOverlaySurface.notifications'),
    'ShellRuntimeController must persist widget size under widgetSizeKey(id) and suppress compositor default notification banners even when a desktop pack claims notificationBanner',
  );
  final winFrameSrc = File(
    '../denial_window_frame_ui/lib/src/shell_window_frame.dart',
  ).readAsStringSync();
  _expect(
    !winFrameSrc.contains('WindowPlane.child('),
    'shell_window_frame.dart must not mount WindowPlane.child inside ShellWindowFrame (causes Stagecraft view -37 material filter fallback)',
  );

  // Guard #10 (Stage 3C retirement): deleted monoliths & global singletons
  // must stay retired from the workspace.
  for (final retiredPath in const <String>[
    'lib/src/bar_surface.dart',
    'lib/src/bar_actions.dart',
    'lib/src/bar_reserve.dart',
    '../denial_module_engine/lib/kit_host.dart',
    '../denial_module_engine/lib/kit_dock_link.dart',
  ]) {
    _expect(
      !File(retiredPath).existsSync(),
      'Retired Stage 3C file must remain deleted: $retiredPath',
    );
  }
  for (final scanDir in <Directory>[
    Directory('lib'),
    Directory('../denial_module_engine/lib'),
    Directory('../denial_dock_ui/lib'),
  ]) {
    for (final entity in scanDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final src = entity.readAsStringSync();
      if (entity.path.endsWith('shell_surface_runtime_buckets.dart')) continue;
      _expect(
        !src.contains('TrayFoldBus') &&
            !src.contains('enum KitReserver') &&
            !src.contains('kitModTelemetry'),
        'Retired singleton symbol referenced in ${entity.path}',
      );
    }
  }
  final ncStackSrc = File(
    'lib/src/surface/shell_notifications_stack_atom.dart',
  ).readAsStringSync();
  _expect(
    ncStackSrc.contains("'notifications.mark_all_read'") &&
        ncStackSrc.contains("'notifications.open_default'"),
    'ShellNotificationsStackAtom must markAllRead on open and dispatch notifications.open_default on tap',
  );

  final ccTiles = File(
    'lib/src/panels/cc_tile_primitives.dart',
  ).readAsStringSync();
  _expect(
    !ccTiles.contains('BorderRadius.horizontal('),
    'CcCapsuleTile must not split keyboard focus into a clipped half-pill Pressable inside CcTileSurface',
  );
  _expect(
    ccTiles.contains('focusable: false'),
    'Nested pointer-only Pressable sub-targets inside CcCapsuleTile and CcSliderTile must set focusable: false',
  );

  // Guard: Reveal Desktop must use native services.toggleDesktop() (never minimizeWindow).
  final revealSrc = File(
    'lib/src/surface/desktop_reveal_controller.dart',
  ).readAsStringSync();
  _expect(
    revealSrc.contains('services.toggleDesktop()') &&
        !revealSrc.contains('minimizeWindow'),
    'desktop_reveal_controller must use native services.toggleDesktop() instead of minimizeWindow',
  );

  // Guard: Settings window must be non-modal passthrough with dismissOnOutsideTap: false.
  final kitSettingsSrc = File(
    '../denial_design/lib/kit_settings.dart',
  ).readAsStringSync();
  _expect(
    kitSettingsSrc.contains('dismissOnOutsideTap: false') &&
        kitSettingsSrc.contains('passthrough: true'),
    'showKitSettings must stay non-modal and not dismiss on outside tap',
  );

  // Guard: Control gallery must be non-modal passthrough so Control Center stays interactive side-by-side.
  final gallerySrc = File(
    'lib/src/panels/control_gallery.dart',
  ).readAsStringSync();
  _expect(
    gallerySrc.contains('dismissOnOutsideTap: false') &&
        gallerySrc.contains('passthrough: true'),
    'showControlGalleryDialog must be non-modal passthrough side-by-side with Control Center',
  );

  // Guard: Canonical settings routes (no broken bar.clock alias; Desktop/Dock/CC entries hit matching hubs).
  final barLauncherSrc = File(
    'lib/src/surface/bar_popover_launcher.dart',
  ).readAsStringSync();
  _expect(
    barLauncherSrc.contains("onBarSettings: () => openBarSettings(pageId: 'desktop')"),
    'System menu Shell Settings entry must route to desktop hub',
  );
  final dockMenuSrc = File(
    '../denial_dock_ui/lib/src/dock_container_menu.dart',
  ).readAsStringSync();
  _expect(
    dockMenuSrc.contains("onOpenDesktopSettings: () => _openSettings(pageId: 'desktop')") &&
        dockMenuSrc.contains("onOpenDockSettings: () => _openSettings(pageId: 'dock')"),
    'Dock menu Desktop/Dock settings entries must route to desktop and dock hubs',
  );
  final panelHostSrc = File(
    'lib/src/surface/declarative_panel_host.dart',
  ).readAsStringSync();
  _expect(
    panelHostSrc.contains("showKitSettings(ref: ref, page: 'control_center')"),
    'Control Center context menu settings entry must route to control_center hub',
  );
  for (final clockFile in const <String>[
    'lib/src/surface/bar_strip_surface.dart',
    'lib/src/surface/bar_hosted_parts.dart',
    'lib/src/surface/shell_bar_atoms.dart',
  ]) {
    _expect(
      !File(clockFile).readAsStringSync().contains("pageId: 'bar.clock'"),
      '$clockFile must not route settings to retired bar.clock alias',
    );
  }

  // Guard: Dock folder stacks must be mutually exclusive and dismiss on panel open.
  final dockExtrasSrc = File(
    '../denial_dock_ui/lib/src/dock_extras_item.dart',
  ).readAsStringSync();
  _expect(
    dockExtrasSrc.contains('static _DockFolderItemState? _activeStack;') &&
        dockExtrasSrc.contains('kitOpenPanel.addListener(_onKitPanelOpened)') &&
        dockExtrasSrc.contains('closeKitPanel();'),
    'DockFolderItem stacks must enforce single-active stack and mutual exclusion with shell panels',
  );

  // Guard: Free-canvas Live Edit Mode (KDE Plasma style) invariants.
  final editOverlaySrc = File(
    'lib/src/panels/desktop_edit_overlay.dart',
  ).readAsStringSync();
  _expect(
    editOverlaySrc.contains('widget.services.toggleDesktop()') &&
        editOverlaySrc.contains('kitSnapEdgeFromPoint(') &&
        editOverlaySrc.contains('DesktopEditComponentDrawer(') &&
        editOverlaySrc.contains('DesktopEditSurfaceToolbar(') &&
        editOverlaySrc.contains('isKitDialogOpen(kitSettingsKey)'),
    'DesktopEditOverlay must auto-reveal desktop, wire live edge-snap dragging, mount draggable component drawer and contextual surface toolbars, and coexist with non-modal Settings',
  );

  // Guard: Dock removal matches modern macOS (no legacy smoke poof; action toasts opt-in, default off).
  _expect(
    !File('../denial_dock_ui/lib/src/dock_poof_overlay.dart').existsSync(),
    'dock_poof_overlay.dart must remain retired (modern macOS has no smoke poof animation)',
  );
  final dockDropSrc = File(
    '../denial_dock_ui/lib/src/dock_file_drop.dart',
  ).readAsStringSync();
  _expect(
    dockDropSrc.contains('ValueNotifier<bool>(false)') &&
        dockDropSrc.contains('if (!alwaysShow && !dockActionToastsEnabled.value) return;'),
    'Dock action feedback toasts must default to off and honor dockActionToastsEnabled',
  );
  final dockDragSrc = File(
    '../denial_dock_ui/lib/src/dock_container_drag_actions.dart',
  ).readAsStringSync();
  _expect(
    !dockDragSrc.contains('_triggerPoofAt') &&
        dockDragSrc.contains('if (dockActionToastsEnabled.value)'),
    'Dock drag removal must not trigger poof animation and must gate unpin toast behind dockActionToastsEnabled',
  );
}
