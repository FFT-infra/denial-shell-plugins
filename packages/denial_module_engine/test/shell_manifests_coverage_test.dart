import 'package:denial_design/kit_panel_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/preset_popover_packs.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('Assertion failed: $msg');
}

void _walkNodes(KitModNode node, void Function(KitModNode n) visit) {
  visit(node);
  for (final c in node.children) {
    _walkNodes(c, visit);
  }
}

void main() {
  registerCoreShellManifests();

  const allManifestIds = <String>[
    'mac',
    'denial',
    'windows',
    'gnome',
    'plasma',
    'cosmic',
    'cutefish',
    'dms',
    'noctalia',
    'caelestia',
    'hyprpanel',
    'omarchy',
    'axshell',
    'clavis',
    'material',
  ];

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

  for (final id in allManifestIds) {
    final manifest = shellManifestRegistry.resolve(id);
    _expect(manifest != null, 'Missing built-in manifest for "$id"');
    final cc = manifest!.surfaceBySlot('primaryPanel');
    final nc = manifest.surfaceBySlot('notificationPanel');
    _expect(cc != null, 'Manifest "$id" missing primaryPanel');
    _expect(nc != null, 'Manifest "$id" missing notificationPanel');
    _expect(
      cc!.root.children.isNotEmpty,
      'Manifest "$id" primaryPanel has empty root',
    );
    _expect(
      nc!.root.children.isNotEmpty,
      'Manifest "$id" notificationPanel has empty root',
    );
    for (final sub in requiredSubpages) {
      _expect(
        cc.subpages.containsKey(sub),
        'Manifest "$id" primaryPanel missing subpage "$sub"',
      );
    }
  }

  // Preset alias mapping.
  for (final alias in const <String>[
    'macos',
    'segments',
    'compact',
    'unified',
    'tablet',
    'blank',
  ]) {
    _expect(
      shellManifestRegistry.resolve(alias)?.id == 'mac',
      'Alias "$alias" must resolve to "mac"',
    );
  }
  _expect(
    shellManifestRegistry.resolve('taskbar')?.id == 'windows',
    'Alias "taskbar" must resolve to "windows"',
  );

  // macOS Tahoe single-core Control Centre + Notification Centre contract.
  final mac = shellManifestRegistry.resolve('mac')!;
  final macCc = mac.surfaceById('mac.control_center')!;
  _expect(
    macCc.material == ShellSurfaceMaterial.frameless,
    'mac.control_center must be frameless floating glass',
  );
  _expect(
    macCc.config['subpageTransition'] == 'tileMorph',
    'mac.control_center must use tileMorph subpage transition',
  );
  _expect(
    macCc.config['subpageMaterial'] == 'convexGlass',
    'mac.control_center subpages must use convexGlass shell',
  );
  _expect(
    macCc.config['highContrastDarkGlass'] == true,
    'mac.control_center must enable highContrastDarkGlass',
  );
  _expect(
    macCc.config['popSubpageOnOutsideTap'] == true &&
        macCc.config['hideSubpageBackButton'] == true,
    'mac.control_center must enable popSubpageOnOutsideTap and hideSubpageBackButton',
  );
  _expect(
    macCc.root.children.any(
      (n) =>
          n.kind == KitModNodeKind.tileGrid &&
          n.atomOptions['binding'] == 'controls',
    ),
    'mac.control_center must bind tileGrid to controls',
  );

  final macNc = mac.surfaceById('mac.notification_center')!;
  _expect(
    macNc.role == ShellSurfaceRole.drawer,
    'mac.notification_center must be drawer role',
  );
  _expect(
    macNc.chrome.motion == 'edgeSlide',
    'mac.notification_center must use edgeSlide motion',
  );
  _expect(
    macNc.config['edgeScrim'] == true &&
        macNc.config['deferHeavyChildren'] == true,
    'mac.notification_center must enable edgeScrim and deferHeavyChildren',
  );

  // JSON round-trip fidelity for macShellManifest.
  final decoded = ShellManifest.fromJson(mac.toJson());
  _expect(decoded != null, 'JSON round-trip returned null');
  _expect(decoded!.id == 'mac', 'JSON round-trip id mismatch');
  _expect(
    decoded.surfaceById('mac.control_center')?.subpages.length ==
        macCc.subpages.length,
    'JSON round-trip subpage count mismatch',
  );
  _expect(
    decoded.surfaceById('mac.notification_center')?.chrome.motion ==
        'edgeSlide',
    'JSON round-trip edgeSlide mismatch',
  );

  // User surface override clone + lookup round-trip.
  final overrideId = ShellManifestRegistry.userModuleIdForSlot(
    'mac',
    'primaryPanel',
  );
  kitModules.remove(overrideId);
  _expect(
    !shellManifestRegistry.hasUserSurfaceOverride('mac', 'primaryPanel'),
    'Override should initially be absent',
  );
  final cloned = shellManifestRegistry.cloneSurfaceToUser(
    'mac',
    'primaryPanel',
  );
  _expect(cloned != null && cloned.id == overrideId, 'Clone id mismatch');
  _expect(
    shellManifestRegistry.hasUserSurfaceOverride('mac', 'primaryPanel'),
    'Override must be detected after clone',
  );
  final resolved = shellManifestRegistry.resolveSurfaceForSlot(
    'mac',
    'primaryPanel',
  );
  _expect(resolved != null, 'resolveSurfaceForSlot failed with user override');
  kitModules.remove(overrideId);

  // Subpage anchor runtime round-trip.
  shellSurfaceRuntime.setSubpageAnchor(
    'DP-1',
    'mac.control_center',
    left: 100,
    top: 40,
    width: 148,
    height: 64,
    radius: 32,
  );
  final anchor = shellSurfaceRuntime.subpageAnchor('DP-1', 'mac.control_center');
  _expect(
    anchor != null &&
        anchor.left == 100 &&
        anchor.width == 148 &&
        anchor.radius == 32,
    'subpageAnchor round-trip failed',
  );
  shellSurfaceRuntime.clearOutput('DP-1');
  _expect(
    shellSurfaceRuntime.subpageAnchor('DP-1', 'mac.control_center') == null,
    'clearOutput must remove subpageAnchor',
  );

  // Verify retired invalid toggle IDs (`dnd.toggle` / `power.mode`) are gone
  // from all 15 manifests, and Windows 11 Quick Settings renders compact tiles.
  for (final mid in shellManifestRegistry.registeredIds) {
    final manifest = shellManifestRegistry.resolve(mid)!;
    for (final surface in manifest.surfaces) {
      _walkNodes(surface.root, (n) {
        _expect(
          n.atomId != 'dnd.toggle' && n.atomId != 'power.mode',
          'Manifest "${manifest.id}" (${surface.id}) must not use invalid atomId "${n.atomId}"',
        );
      });
    }
  }
  final winCc = shellManifestRegistry
      .resolve('windows')!
      .surfaceById('windows.quick_settings')!;
  final winAtoms = <KitModNode>[];
  _walkNodes(winCc.root, (n) {
    if (n.kind == KitModNodeKind.atom) winAtoms.add(n);
  });
  _expect(
    winAtoms.any((n) => n.atomId == 'focus.toggle' && n.atomOptions['style'] == 'tile') &&
        winAtoms.any((n) => n.atomId == 'powermode.toggle' && n.atomOptions['style'] == 'tile'),
    'windows.quick_settings must use focus.toggle + powermode.toggle with style: tile',
  );

  // Verify PresetPopoverPacks across all 13 kinds x all 15 archetypes (195 cases).
  for (final kind in KitPopoverKind.values) {
    for (final arch in KitShellArchetype.values) {
      final pack = PresetPopoverPacks.resolve(kind, arch);
      final ids = <String>[];
      _walkNodes(pack.spec.root, (n) {
        if (n.kind == KitModNodeKind.atom && n.atomId.isNotEmpty) {
          ids.add(n.atomId);
        }
      });
      _expect(
        ids.isNotEmpty,
        'PresetPopoverPacks(${kind.name}, ${arch.name}) produced zero atoms',
      );
      if (kind == KitPopoverKind.media) {
        final expectHeader = arch != KitShellArchetype.macos;
        _expect(
          ids.contains('media.header') == expectHeader,
          'PresetPopoverPacks(media, ${arch.name}) header mismatch ($expectHeader)',
        );
      }
    }
  }

  // Verify stepped-back / outside-tap subpage stack + editing + multi-output isolation.
  shellSurfaceRuntime.clearOutput('DP-1');
  shellSurfaceRuntime.clearOutput('HDMI-1');
  shellSurfaceRuntime.pushSubpage('mac.control_center', 'wifi', outputName: 'DP-1');
  shellSurfaceRuntime.pushSubpage('mac.control_center', 'sound', outputName: 'DP-1');
  shellSurfaceRuntime.setEditing('DP-1', 'mac.control_center', true);
  _expect(
    shellSurfaceRuntime.activeSubpage('mac.control_center', outputName: 'DP-1') ==
        'sound',
    'Expected top subpage "sound" on DP-1',
  );
  _expect(
    shellSurfaceRuntime.activeSubpage('mac.control_center', outputName: 'HDMI-1') ==
        null,
    'Subpage stack must stay isolated per output',
  );
  _expect(
    shellSurfaceRuntime.popSubpage('mac.control_center', outputName: 'DP-1'),
    'First popSubpage must pop "sound"',
  );
  _expect(
    shellSurfaceRuntime.activeSubpage('mac.control_center', outputName: 'DP-1') ==
        'wifi',
    'Expected "wifi" after first pop',
  );
  _expect(
    shellSurfaceRuntime.popSubpage('mac.control_center', outputName: 'DP-1'),
    'Second popSubpage must pop "wifi" back to root',
  );
  _expect(
    shellSurfaceRuntime.activeSubpage('mac.control_center', outputName: 'DP-1') ==
        null,
    'Expected root after second pop',
  );
  _expect(
    !shellSurfaceRuntime.popSubpage('mac.control_center', outputName: 'DP-1'),
    'Third popSubpage at root must return false',
  );
  _expect(
    shellSurfaceRuntime.isEditing('DP-1', 'mac.control_center'),
    'Editing mode remains active until stepped exit',
  );
  shellSurfaceRuntime.setEditing('DP-1', 'mac.control_center', false);
  _expect(
    !shellSurfaceRuntime.isEditing('DP-1', 'mac.control_center'),
    'Editing mode must exit cleanly',
  );
  shellSurfaceRuntime.clearOutput('DP-1');
}
