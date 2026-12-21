import 'dart:convert';
import 'dart:io';

import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_preset_catalog.dart'
    show shellPresetBarWith;
import 'package:denial_topbar_ui/src/bar_settings.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}

void main() {
  // A bar that was never touched is the Denial preset; macOS has its own
  // Tahoe layout (island on, numbered leading workspaces, inline tray fold,
  // and Show-When-Active Sound & Now Playing).
  const defaults = BarSettings.defaults;
  final mac = defaults.withLayout(ShellPreset.mac.bar);
  _expect(
    ShellPreset.mac.matches(look: 'mac', bar: mac.layoutJson()),
    'the macOS flagship preset matches under its own look and layout',
  );
  _expect(
    mac.showsIsland &&
        mac.workspacePlacement == BarWorkspacePlacement.leading &&
        mac.workspaceStyle == BarWorkspaceStyle.numbers &&
        mac.zones.start.join(',') == 'system,workspaces,app' &&
        mac.collapseItems &&
        !mac.trayShowDivider &&
        !mac.trayHighlightHidden &&
        mac.trayCollapseBuiltinStatus &&
        !mac.islandHoverPeek &&
        mac.volumeVisibility == BarStatusVisibility.whenActive &&
        mac.mediaVisibility == BarStatusVisibility.whenActive,
    'macOS preset enables island, leading numbered workspaces, tray fold, and dynamic volume/media',
  );
  _expect(
    !ShellPreset.mac.matches(look: 'denial', bar: mac.layoutJson()),
    'but not under another',
  );

  // The user's own settings, which no preset decides.
  final mine = defaults.copyWith(
    showWifi: false,
    showBatteryPercent: true,
    autoHide: true,
    clockWeekday: false,
    statusOrder: const <String>['battery', 'wifi'],
    islandEnabled: false,
    workspacePlacement: BarWorkspacePlacement.trailing,
  );
  _expect(
    !ShellPreset.mac.matches(look: 'mac', bar: mine.layoutJson()),
    'a moved switcher and a hidden island are a change',
  );

  for (final preset in ShellPreset.all) {
    final applied = mine.withLayout(preset.bar);
    _expect(
      preset.matches(look: preset.look, bar: applied.layoutJson()),
      '${preset.id} matches right after it is applied',
    );
    _expect(
      !applied.showWifi &&
          applied.showBatteryPercent &&
          applied.autoHide &&
          !applied.clockWeekday &&
          applied.statusOrder.first == 'battery',
      '${preset.id} keeps the settings it does not decide',
    );
    _expect(applied.explicitZones != null, '${preset.id} arranges the zones');
    // Stored and read back, it is still that preset.
    final json = <String, dynamic>{};
    applied.writeJson(json);
    final back = BarSettings.fromJson(
      jsonDecode(jsonEncode(json)) as Map<String, dynamic>,
    );
    _expect(
      preset.matches(look: preset.look, bar: back.layoutJson()),
      '${preset.id} survives a round trip',
    );
    // Going on to any other preset leaves nothing of this one behind.
    for (final other in ShellPreset.all) {
      _expect(
        other.matches(
          look: other.look,
          bar: applied.withLayout(other.bar).layoutJson(),
        ),
        '${preset.id} then ${other.id}',
      );
    }
  }

  // What each curated profile means for the bar.
  final macRestored = mine.withLayout(ShellPreset.mac.bar);
  _expect(
    macRestored.showsIsland &&
        macRestored.workspacePlacement == BarWorkspacePlacement.leading,
    'macOS flagship profile brings the island back with leading workspaces',
  );
  // Inline test presets representing floating capsule & pill-segmented layouts
  // (extracted desktop packs register dynamically via @Plugin() extensions).
  final capsulePreset = ShellPreset(
    id: 'capsule',
    label: 'Capsule',
    look: 'mac',
    bar: shellPresetBarWith(const <String, Object?>{
      'shape': 'floating',
      'ground': 'glass',
      'groundOpacity': 0.72,
      'groundTint': 'panel',
      'barHeight': 34,
      'edgeMargin': 6,
      'endInset': 24,
      'contentPadding': 10,
      'partGap': 6,
      'partPill': 'uniform',
      'concaveEdge': false,
      'cornerRadius': 16,
      'workspaceStyle': 'dots',
      'workspacePlacement': 'leading',
      'trayFold': 'hover',
      'systemMenuIcon': 'spark',
      'start': <String>['system', 'workspaces', 'app'],
      'center': <String>['clock'],
      'end': <String>['vitals', 'status'],
    }),
  );
  final materialPreset = ShellPreset(
    id: 'material',
    label: 'Material',
    look: 'mac',
    bar: shellPresetBarWith(const <String, Object?>{
      'shape': 'floating',
      'ground': 'plate',
      'groundOpacity': 0.82,
      'groundTint': 'panel',
      'barHeight': 34,
      'edgeMargin': 6,
      'endInset': 10,
      'contentPadding': 8,
      'partGap': 6,
      'partPill': 'uniform',
      'concaveEdge': false,
      'cornerRadius': 16,
      'workspaceStyle': 'dots',
      'workspacePlacement': 'leading',
      'trayFold': 'hover',
      'systemMenuIcon': 'grid',
      'start': <String>['system', 'workspaces'],
      'center': <String>[],
      'end': <String>['status', 'clock'],
    }),
  );

  final capsule = defaults.withLayout(capsulePreset.bar);
  _expect(
    capsule.shape == BarShape.floating &&
        capsule.ground == BarGround.glass &&
        capsule.barHeight == 34 &&
        capsule.workspaceStyle == BarWorkspaceStyle.dots &&
        !capsule.showsIsland &&
        capsule.zones.start.join(',') == 'system,workspaces,app' &&
        capsule.zones.center.join(',') == 'clock' &&
        capsule.zones.end.join(',') == 'vitals,status',
    'Capsule fixture applies frosted floating capsule bar with app title and vitals',
  );
  final material = defaults.withLayout(materialPreset.bar);
  _expect(
    material.shape == BarShape.floating &&
        material.cornerRadius == 16 &&
        material.partPill == BarPartPill.uniform &&
        material.zones.start.join(',') == 'system,workspaces',
    'Material fixture applies floating pill-segmented bar',
  );

  // Any change afterwards shows.
  bool modified(BarSettings settings) => !capsulePreset.matches(
    look: capsulePreset.look,
    bar: settings.layoutJson(),
  );
  _expect(!modified(capsule), 'fresh');
  _expect(!modified(capsule.copyWith(showWifi: false)), 'own settings do not');
  _expect(modified(capsule.copyWith(partGap: 9)), 'a measure does');
  _expect(modified(capsule.copyWith(cap: BarCap.square)), 'a cap does');
  _expect(
    modified(capsule.copyWith(zones: capsule.zones.inserted(2, 'clock'))),
    'a moved part does',
  );
  _expect(modified(capsule.withPart('island', true)), 'the island does');
  _expect(
    modified(capsule.withWorkspacePlacement(BarWorkspacePlacement.hidden)),
    'hiding the switcher does',
  );

  // trayFold participates in layoutJson() and applyLayoutJson() / withLayout().
  final drawer = defaults.applyLayoutJson(<String, Object?>{
    ...defaults.layoutJson(),
    'trayFold': 'labeledDrawer',
  });
  _expect(
    drawer.trayFold == BarTrayFold.labeledDrawer &&
        drawer.layoutJson()['trayFold'] == 'labeledDrawer',
    'trayFold round-trips through layoutJson and applyLayoutJson',
  );
  stdout.writeln('All bar preset tests passed.');
}
