/// Pure-Dart 5-slot orthogonal Desktop Pack composer.
///
/// Assembles a complete, self-contained directory Desktop Pack (`pack.json`,
/// `look.json`, `window_frame.json`, `manifest.json`) from independent,
/// decoupled slot choices (Top Bar, Dock/Taskbar, Control & Notification
/// Panels, Window Frame, and Visual Look). Every user-created desktop style
/// runs on the exact same engine path as built-in presets with zero fallback
/// coupling to `'mac'`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_look.dart';

import 'core_shell_manifests.dart';
import 'desktop_pack_loader.dart';
import 'shell_manifest_chrome.dart';
import 'shell_preset.dart';
import 'shell_preset_catalog.dart';
import 'shell_settings_blueprint.dart';
import 'shell_surface_manifest.dart';

/// Built-in Windows 7 Aero Glass window frame template selectable directly in
/// the orthogonal Slot Composer without requiring external files.
final KitWindowFrameSpec kComposerAeroWindowFrame =
    KitWindowFrameSpec.fromJson(const <String, Object?>{
      'id': 'aero',
      'base': 'windows',
      'titleBarHeight': 30,
      'maximizedTitleBarHeight': 26,
      'borders': <String, Object?>{'left': 5, 'right': 5, 'bottom': 5},
      'resizeReach': 8,
      'cornerRadiusTop': 8,
      'cornerRadiusBottom': 0,
      'material': 'aeroGlass',
      'aeroGlossOpacity': 0.34,
      'showAppIcon': true,
      'appIconSize': 16,
      'titleAlign': 'left',
      'titleFontSize': 12.5,
      'titleFontWeight': 500,
      'titleShadowBlur': 5,
      'titleShadowOffsetY': 1,
      'buttonSide': 'right',
      'buttonStyle': 'aero',
      'buttonOrder': <String>['minimize', 'maximize', 'close'],
      'buttonWidth': 28,
      'closeButtonWidth': 46,
      'buttonHeight': 20,
      'buttonRadius': 3,
      'buttonGap': 1,
      'buttonEdgePadding': 8,
      'buttonTopAnchored': true,
      'darkActive': <String, Object?>{
        'bar': '#CC2B669E',
        'barGradient': <String, Object?>{
          'colors': <String>['#E066B5F2', '#CC2E6FA8', '#DC19446E'],
          'stops': <double>[0.0, 0.52, 1.0],
          'angleDeg': 90,
        },
        'border': '#D858A8E8',
        'innerBorder': '#AAEBF7FF',
        'outerBorder': '#E808182A',
        'text': '#FFFFFF',
        'textShadow': '#D8061424',
        'textGlow': '#99D8F2FF',
        'buttonBg': '#44FFFFFF',
        'buttonBorder': '#99D8EEFF',
        'buttonHover': '#8880D4FF',
        'buttonPressed': '#AA2470B2',
        'closeBg': '#E8DF4234',
        'closeHoverBg': '#FFF55648',
        'closeHoverFg': '#FFFFFF',
        'closeGlow': '#AAFF6A5E',
      },
      'lightActive': <String, Object?>{
        'bar': '#CC3B82C4',
        'barGradient': <String, Object?>{
          'colors': <String>['#E67BC8FF', '#D03F86C8', '#DC245B92'],
          'stops': <double>[0.0, 0.52, 1.0],
          'angleDeg': 90,
        },
        'border': '#D86EBDF7',
        'innerBorder': '#C8FFFFFF',
        'outerBorder': '#D8102C4A',
        'text': '#FFFFFF',
        'textShadow': '#CC091D33',
        'textGlow': '#B8FFFFFF',
        'buttonBg': '#48FFFFFF',
        'buttonBorder': '#AAFFFFFF',
        'buttonHover': '#9096DEFF',
        'buttonPressed': '#AA2A7EC4',
        'closeBg': '#ECE04338',
        'closeHoverBg': '#FFF6584A',
        'closeHoverFg': '#FFFFFF',
        'closeGlow': '#AAFF7266',
      },
    })!;

/// Pure-data specification of the 5 orthogonal desktop slots edited by the
/// From-Scratch Desktop Composer UI and persisted in `pack.json -> "composer"`.
class DesktopPackSlotRecipe {
  const DesktopPackSlotRecipe({
    this.id,
    required this.name,
    this.zhName,
    this.barEdge = 'none',
    this.barShape = 'strip',
    this.includeIsland = false,
    this.workspaceStyle = 'dots',
    this.barStart = const <String>[],
    this.barCenter = const <String>[],
    this.barEnd = const <String>[],
    this.dockKind = 'none',
    this.dockEdge = 'bottom',
    this.dockLeading = const <String>[],
    this.dockTrailing = const <String>[],
    this.panelFamily = 'mac',
    this.windowFrameId = 'macos',
    this.lookId = 'mac',
    this.cornerStyle = 'rounded',
    this.accentHex,
    this.extraBarDefaults = const <String, Object?>{},
    this.extraDockDefaults = const <String, Object?>{},
  });

  final String? id;
  final String name;
  final String? zhName;

  // Slot 1: Bar
  final String barEdge; // none | top | bottom | left | right
  final String barShape; // strip | floating | islands
  final bool includeIsland;
  final String workspaceStyle; // numbers | dots | pills
  final List<String> barStart;
  final List<String> barCenter;
  final List<String> barEnd;

  // Slot 2: Dock / Taskbar
  final String dockKind; // none | dock | taskbar
  final String dockEdge; // bottom | left | right
  final List<String> dockLeading;
  final List<String> dockTrailing;

  // Slot 3: Control & Notification Panels
  final String panelFamily; // mac | taskbar | gnome | plasma | omarchy | capsule | material

  // Slot 4: Window Frame
  final String windowFrameId; // macos | windows | aero | omarchy | capsule | material

  // Slot 5: Visual Look & Geometry
  final String lookId;
  final String cornerStyle; // rounded | moderate | sharp
  final String? accentHex;

  // Optional pass-through layout overrides for exact preset reproduction.
  final Map<String, Object?> extraBarDefaults;
  final Map<String, Object?> extraDockDefaults;

  /// Builds a recipe reproducing any built-in [ShellPreset] across all 5 slots
  /// with zero hidden coupling.
  factory DesktopPackSlotRecipe.fromBuiltinPreset(
    ShellPreset preset, {
    String? id,
    String? name,
    String? zhName,
  }) {
    final barHidden = preset.barMode == 'hidden';
    final rawSide = preset.bar['barSide']?.toString() ?? 'top';
    final barEdge = barHidden
        ? 'none'
        : (const <String>{'top', 'bottom', 'left', 'right'}.contains(rawSide)
              ? rawSide
              : 'top');
    final rawShape = preset.bar['shape']?.toString() ?? 'strip';
    final barShape = switch (rawShape) {
      'floating' || 'islands' || 'pills' || 'segments' =>
        rawShape == 'floating' ? 'floating' : 'islands',
      _ => 'strip',
    };
    List<String> strList(Object? raw) => raw is List
        ? <String>[
            for (final item in raw)
              if (item is String && item.trim().isNotEmpty) item.trim(),
          ]
        : const <String>[];
    final start = strList(preset.bar['start']);
    final center = strList(preset.bar['center']);
    final end = strList(preset.bar['end']);
    final includeIsland = !barHidden && center.contains('island');
    final ws = preset.bar['workspaceStyle']?.toString() ?? 'dots';

    final dockVisible = preset.dockVisible ?? true;
    final dockShape = preset.dock['shape']?.toString() ?? 'floating';
    final dockKind = !dockVisible
        ? 'none'
        : (dockShape == 'bar' ? 'taskbar' : 'dock');
    final rawDockPos = preset.dock['position']?.toString() ?? 'bottom';
    final dockEdge =
        const <String>{'bottom', 'left', 'right'}.contains(rawDockPos)
        ? rawDockPos
        : 'bottom';
    final dockLeading = strList(preset.dock['leading']);
    final dockTrailing = strList(preset.dock['trailing']);

    final lookObj = KitLook.builtin(preset.look) ?? KitLook.mac;
    final wfId = switch (preset.id) {
      'mac' => 'macos',
      'taskbar' || 'plasma' => 'windows',
      'omarchy' => 'omarchy',
      'material' => 'material',
      'gnome' || 'cosmic' || 'capsule' => 'capsule',
      _ => KitWindowFrameSpec.forArchetype(lookObj.archetype).id,
    };
    final panelFamily = switch (preset.id) {
      'taskbar' || 'gnome' || 'plasma' || 'omarchy' || 'capsule' || 'material' =>
        preset.id,
      _ => 'mac',
    };
    final cr = (preset.bar['cornerRadius'] as num?)?.toDouble() ?? 14.0;
    final cornerStyle = cr <= 1.0
        ? 'sharp'
        : (cr <= 8.0 ? 'moderate' : 'rounded');

    return DesktopPackSlotRecipe(
      id: id,
      name: name ?? preset.label,
      zhName: zhName,
      barEdge: barEdge,
      barShape: barShape,
      includeIsland: includeIsland,
      workspaceStyle:
          const <String>{'numbers', 'dots', 'pills'}.contains(ws) ? ws : 'dots',
      barStart: start,
      barCenter: center,
      barEnd: end,
      dockKind: dockKind,
      dockEdge: dockEdge,
      dockLeading: dockLeading,
      dockTrailing: dockTrailing,
      panelFamily: panelFamily,
      windowFrameId: wfId,
      lookId: preset.look,
      cornerStyle: cornerStyle,
      extraBarDefaults: preset.bar,
      extraDockDefaults: preset.dock,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    if (id != null && id!.isNotEmpty) 'id': id,
    'name': name,
    if (zhName != null && zhName!.isNotEmpty) 'zhName': zhName,
    'barEdge': barEdge,
    'barShape': barShape,
    'includeIsland': includeIsland,
    'workspaceStyle': workspaceStyle,
    'barStart': barStart,
    'barCenter': barCenter,
    'barEnd': barEnd,
    'dockKind': dockKind,
    'dockEdge': dockEdge,
    'dockLeading': dockLeading,
    'dockTrailing': dockTrailing,
    'panelFamily': panelFamily,
    'windowFrameId': windowFrameId,
    'lookId': lookId,
    'cornerStyle': cornerStyle,
    if (accentHex != null && accentHex!.isNotEmpty) 'accentHex': accentHex,
  };

  static DesktopPackSlotRecipe? fromJson(Object? raw) {
    if (raw is! Map) return null;
    List<String> strList(Object? v) => v is List
        ? <String>[
            for (final item in v)
              if (item is String && item.trim().isNotEmpty) item.trim(),
          ]
        : const <String>[];
    String str(String key, String fallback) {
      final v = raw[key];
      return v is String && v.trim().isNotEmpty ? v.trim() : fallback;
    }

    return DesktopPackSlotRecipe(
      id: raw['id'] is String ? (raw['id'] as String).trim() : null,
      name: str('name', 'Custom Desktop'),
      zhName: raw['zhName'] is String ? (raw['zhName'] as String).trim() : null,
      barEdge: str('barEdge', 'none'),
      barShape: str('barShape', 'strip'),
      includeIsland: raw['includeIsland'] == true,
      workspaceStyle: str('workspaceStyle', 'dots'),
      barStart: strList(raw['barStart']),
      barCenter: strList(raw['barCenter']),
      barEnd: strList(raw['barEnd']),
      dockKind: str('dockKind', 'none'),
      dockEdge: str('dockEdge', 'bottom'),
      dockLeading: strList(raw['dockLeading']),
      dockTrailing: strList(raw['dockTrailing']),
      panelFamily: str('panelFamily', 'mac'),
      windowFrameId: str('windowFrameId', 'macos'),
      lookId: str('lookId', 'mac'),
      cornerStyle: str('cornerStyle', 'rounded'),
      accentHex: raw['accentHex'] is String && (raw['accentHex'] as String).trim().isNotEmpty
          ? (raw['accentHex'] as String).trim()
          : null,
    );
  }
}

/// Reads the persisted [DesktopPackSlotRecipe] stored inside [pack]'s
/// `pack.json -> "composer"` metadata (or embedded metadata for built-in
/// single-folder packs), if this pack carries a 5-slot Desktop Composer recipe.
DesktopPackSlotRecipe? readDesktopPackSlotRecipe(DesktopPackBundle pack) {
  if (pack.composerMetadata != null) {
    return DesktopPackSlotRecipe.fromJson(pack.composerMetadata);
  }
  if (pack.directoryPath.isEmpty) return null;
  final metaFile = File('${pack.directoryPath}/pack.json');
  if (!metaFile.existsSync()) return null;
  try {
    final decoded = jsonDecode(metaFile.readAsStringSync());
    if (decoded is Map && decoded['composer'] is Map) {
      return DesktopPackSlotRecipe.fromJson(decoded['composer']);
    }
  } on Object {
    return null;
  }
  return null;
}

ShellManifest _canonicalPanelSource(String family) => switch (family) {
  'taskbar' || 'windows' => taskbarShellManifest,
  'gnome' => gnomeShellManifest,
  'plasma' => plasmaShellManifest,
  'cosmic' => cosmicShellManifest,
  'omarchy' => omarchyShellManifest,
  'capsule' => capsuleShellManifest,
  'material' || 'dux' || 'dms' => materialShellManifest,
  _ => macShellManifest,
};

ShellSettingsBlueprint _composeSettingsBlueprint(
  DesktopPackSlotRecipe recipe,
  ShellManifest panelSource,
) {
  final base = panelSource.settingsBlueprint ?? kMacSettingsBlueprint;
  final showBar = recipe.barEdge != 'none';
  final showDock = recipe.dockKind != 'none';
  final isTaskbar = recipe.dockKind == 'taskbar';
  final hasIsland = showBar && recipe.includeIsland;

  final overrides = Map<String, ShellSettingsHubOverride>.of(base.hubOverrides);
  final baseBar = overrides['bar'];
  final barHiddenTabs = <String>[
    ...?baseBar?.hiddenTabs.where((t) => t != 'island'),
    if (!hasIsland) 'island',
  ];
  overrides['bar'] = ShellSettingsHubOverride(
    title: baseBar?.title,
    zhTitle: baseBar?.zhTitle,
    subtitle: baseBar?.subtitle,
    zhSubtitle: baseBar?.zhSubtitle,
    hidden: !showBar,
    hiddenTabs: barHiddenTabs,
    hiddenSections: baseBar?.hiddenSections ?? const <String>[],
    preferredTab: baseBar?.preferredTab,
  );

  final baseDock = overrides['dock'];
  overrides['dock'] = ShellSettingsHubOverride(
    title: isTaskbar ? 'Taskbar' : (baseDock?.title ?? 'Dock'),
    zhTitle: isTaskbar ? '任务栏' : (baseDock?.zhTitle ?? '程序坞'),
    subtitle: baseDock?.subtitle,
    zhSubtitle: baseDock?.zhSubtitle,
    hidden: !showDock,
    hiddenTabs: baseDock?.hiddenTabs ?? const <String>[],
    hiddenSections: baseDock?.hiddenSections ?? const <String>[],
    preferredTab: baseDock?.preferredTab,
  );

  return ShellSettingsBlueprint(
    hubOverrides: overrides,
    customSections: base.customSections,
  );
}

KitWindowFrameSpec _resolveWindowFrameRecipe(String id, KitLook baseLook) {
  if (id == 'aero' || id == 'win7_aero') return kComposerAeroWindowFrame;
  return KitWindowFrameSpec.byId(id) ??
      baseLook.windowFrame ??
      KitWindowFrameSpec.forArchetype(baseLook.archetype);
}

ShellSurfaceEdge _parseEdge(String raw, ShellSurfaceEdge fallback) =>
    switch (raw) {
      'top' => ShellSurfaceEdge.top,
      'bottom' => ShellSurfaceEdge.bottom,
      'left' => ShellSurfaceEdge.left,
      'right' => ShellSurfaceEdge.right,
      _ => fallback,
    };

/// Composes and writes a complete, self-contained directory Desktop Pack under
/// `<rootDirectory>/shells/<packId>/` from [recipe].
///
/// The resulting pack contains its own `pack.json`, `look.json`,
/// `window_frame.json`, and `manifest.json` (with full `surfaces` and
/// `defaults.bar` / `defaults.dock`), achieving 100% engine parity with
/// built-in presets including `macOS`.
DesktopPackBundle composeDesktopPackFromRecipe({
  required Directory rootDirectory,
  required DesktopPackSlotRecipe recipe,
  bool overwriteExisting = false,
}) {
  final shellsDir = Directory('${rootDirectory.path}/shells')
    ..createSync(recursive: true);

  final rawId = (recipe.id != null && recipe.id!.trim().isNotEmpty)
      ? recipe.id!.trim().toLowerCase()
      : 'custom_${recipe.name.trim().toLowerCase()}';
  final cleanBase = rawId
      .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^[_-]+|[_-]+$'), '');
  final baseId = cleanBase.isEmpty ? 'custom_desktop' : cleanBase;
  var packId = baseId;
  if (!overwriteExisting) {
    for (var n = 2; Directory('${shellsDir.path}/$packId').existsSync(); n++) {
      packId = '${baseId}_$n';
    }
  }

  final packDir = Directory('${shellsDir.path}/$packId')
    ..createSync(recursive: true);
  final displayName = recipe.name.trim().isEmpty ? packId : recipe.name.trim();
  final displayZhName =
      (recipe.zhName != null && recipe.zhName!.trim().isNotEmpty)
      ? recipe.zhName!.trim()
      : displayName;

  // 1. Visual Look + Window Frame
  final baseLook = KitLook.builtin(recipe.lookId) ?? KitLook.mac;
  final wf = _resolveWindowFrameRecipe(
    recipe.windowFrameId,
    baseLook,
  );
  final cornerScale = switch (recipe.cornerStyle) {
    'sharp' => 0.0,
    'moderate' => 0.65,
    _ => null,
  };
  final lookJson = <String, Object?>{
    ...baseLook.toJson(),
    'id': packId,
    'label': displayName,
    'base': baseLook.id,
    'windowFrame': wf.toJson(),
    if (recipe.accentHex != null && recipe.accentHex!.trim().isNotEmpty)
      'accent': recipe.accentHex!.trim(),
  };
  if (cornerScale != null) {
    final existingCorners = lookJson['corners'] is Map
        ? Map<String, Object?>.of(
            (lookJson['corners'] as Map).cast<String, Object?>(),
          )
        : <String, Object?>{};
    existingCorners['scale'] = cornerScale;
    lookJson['corners'] = existingCorners;
  }

  // 2. Bar & Dock Surfaces + Defaults
  final showBar = recipe.barEdge != 'none';
  final dockVisible = recipe.dockKind != 'none';
  final isTaskbar = recipe.dockKind == 'taskbar';
  final barEdge = _parseEdge(recipe.barEdge, ShellSurfaceEdge.top);
  final dockEdge = _parseEdge(recipe.dockEdge, ShellSurfaceEdge.bottom);
  final barMaterial = recipe.barShape == 'strip' && baseLook.id == 'mac'
      ? ShellSurfaceMaterial.wallpaperAdaptive
      : ShellSurfaceMaterial.blur;
  final barRadius = switch (recipe.cornerStyle) {
    'sharp' => 0.0,
    'moderate' => 6.0,
    _ => recipe.barShape == 'strip' ? 0.0 : 14.0,
  };

  final chromeSurfaces = standardChromeSurfaces(
    packId,
    barEnabled: showBar,
    barEdge: barEdge,
    barThickness: recipe.cornerStyle == 'sharp'
        ? 26
        : (baseLook.id == 'mac' && recipe.barShape == 'strip' ? 28 : 32),
    barMaterial: barMaterial,
    barRadius: barRadius,
    includeIsland: showBar && recipe.includeIsland,
    dockEnabled: dockVisible,
    dockEdge: dockEdge,
    dockThickness: isTaskbar ? 48 : 68,
    dockAtomId: isTaskbar ? 'taskbar.surface' : 'dock.surface',
    dockLengthMode: isTaskbar
        ? ShellSurfaceLengthMode.full
        : ShellSurfaceLengthMode.content,
    dockReserveWorkArea: isTaskbar,
    dockAutoHide: isTaskbar ? ShellAutoHideMode.never : ShellAutoHideMode.smart,
    dockMaterial: isTaskbar
        ? ShellSurfaceMaterial.blur
        : ShellSurfaceMaterial.liquidGlass,
    dockCornerRadius: isTaskbar
        ? 0
        : (recipe.cornerStyle == 'sharp' ? 0 : 22),
  );

  // 3. Orthogonal Control Center / Notification / Launcher Panels from panelFamily
  final panelSource = _canonicalPanelSource(recipe.panelFamily);
  const panelSlots = <String>{
    'primaryPanel',
    'notificationPanel',
    'launcherPanel',
  };
  final panelSurfaces = <ShellSurfaceSpec>[
    for (final s in panelSource.surfaces)
      if (panelSlots.contains(s.slot))
        s.copyWith(id: '$packId.${s.slot}'),
  ];

  // 4. Bar & Dock Layout Defaults (only applied by host when bar.strip / dock.surface are active)
  final barCenter = <String>[
    ...recipe.barCenter,
    if (recipe.includeIsland && !recipe.barCenter.contains('island')) 'island',
  ];
  final barDefaults = shellPresetBarWith(<String, Object?>{
    ...recipe.extraBarDefaults,
    if (showBar) 'barSide': recipe.barEdge,
    'shape': switch (recipe.barShape) {
      'floating' => 'floating',
      'islands' => 'islands',
      _ => 'strip',
    },
    'workspaceStyle': recipe.workspaceStyle,
    if (recipe.barStart.isNotEmpty) 'start': recipe.barStart,
    if (barCenter.isNotEmpty) 'center': barCenter,
    if (recipe.barEnd.isNotEmpty) 'end': recipe.barEnd,
    if (recipe.cornerStyle == 'sharp')
      'cornerRadius': 0.0
    else if (recipe.cornerStyle == 'moderate')
      'cornerRadius': 6.0,
  });

  final dockDefaults = <String, Object?>{
    ...(isTaskbar ? ShellPreset.taskbar.dock : kShellPresetDefaultDock),
    ...recipe.extraDockDefaults,
    'position': recipe.dockEdge,
    'shape': isTaskbar ? 'bar' : 'floating',
    if (isTaskbar) 'align': 'center' else 'align': 'packed',
    if (recipe.dockLeading.isNotEmpty) 'leading': recipe.dockLeading,
    if (recipe.dockTrailing.isNotEmpty) 'trailing': recipe.dockTrailing,
  };

  final settingsBlueprint = _composeSettingsBlueprint(recipe, panelSource);

  final manifest = ShellManifest(
    schemaVersion: kSupportedShellManifestSchemaVersion,
    minEngineVersion: '0.6.14',
    id: packId,
    name: displayName,
    zhName: displayZhName,
    look: packId,
    windowFrame: wf,
    settingsBlueprint: settingsBlueprint,
    defaults: <String, Object?>{
      'barMode': showBar ? 'shown' : 'hidden',
      'dockVisible': dockVisible,
      'bar': barDefaults,
      'dock': dockDefaults,
    },
    surfaces: <ShellSurfaceSpec>[...chromeSurfaces, ...panelSurfaces],
  );

  final persistedRecipe = DesktopPackSlotRecipe(
    id: packId,
    name: displayName,
    zhName: displayZhName,
    barEdge: recipe.barEdge,
    barShape: recipe.barShape,
    includeIsland: recipe.includeIsland,
    workspaceStyle: recipe.workspaceStyle,
    barStart: recipe.barStart,
    barCenter: barCenter,
    barEnd: recipe.barEnd,
    dockKind: recipe.dockKind,
    dockEdge: recipe.dockEdge,
    dockLeading: recipe.dockLeading,
    dockTrailing: recipe.dockTrailing,
    panelFamily: recipe.panelFamily,
    windowFrameId: recipe.windowFrameId,
    lookId: recipe.lookId,
    cornerStyle: recipe.cornerStyle,
    accentHex: recipe.accentHex,
  );

  final packMeta = <String, Object?>{
    'id': packId,
    'name': displayName,
    'zhName': displayZhName,
    'version': '1.0.0',
    'kind': 'shell',
    'slots': <String>[
      'windowFrame',
      for (final s in manifest.surfaces)
        if (s.enabled && s.slot.isNotEmpty) s.slot,
    ],
    'composer': persistedRecipe.toJson(),
  };

  const enc = JsonEncoder.withIndent('  ');
  File('${packDir.path}/pack.json')
      .writeAsStringSync('${enc.convert(packMeta)}\n');
  File('${packDir.path}/look.json')
      .writeAsStringSync('${enc.convert(lookJson)}\n');
  File('${packDir.path}/window_frame.json')
      .writeAsStringSync('${enc.convert(wf.toJson())}\n');
  File('${packDir.path}/manifest.json')
      .writeAsStringSync('${enc.convert(manifest.toJson())}\n');

  return loadDesktopPackDirectory(packDir)!;
}

/// Deletes a user directory desktop pack from disk, cleanly deactivating it
/// first if currently active, and rescans [desktopPackRuntime].
bool deleteDesktopPackDirectory(DesktopPackBundle pack) {
  final dir = Directory(pack.directoryPath);
  if (!dir.existsSync()) return false;
  if (desktopPackRuntime.activePackId == pack.id) {
    desktopPackRuntime.deactivate(persist: true, clearManifestOverride: true);
  }
  try {
    dir.deleteSync(recursive: true);
  } on Object {
    return false;
  }
  final root = desktopPackRuntime.rootDirectory;
  if (root != null && root.existsSync()) {
    desktopPackRuntime.scanAndRegister(root, restoreActive: false);
  }
  return true;
}

/// Losslessly migrates legacy `userPresets` ([ShellPreset]) into first-class
/// self-contained directory Desktop Packs under `<rootDirectory>/shells/<id>/`
/// so all user desktop styles live in one unified model.
///
/// Returns the list of migrated pack IDs.
List<String> migrateLegacyUserPresetsToDesktopPacks({
  required Directory rootDirectory,
  required List<ShellPreset> userPresets,
  void Function(String presetId)? onMigrated,
}) {
  if (userPresets.isEmpty) return const <String>[];
  final migratedIds = <String>[];
  for (final preset in List<ShellPreset>.of(userPresets)) {
    final recipe = DesktopPackSlotRecipe.fromBuiltinPreset(
      preset,
      id: preset.id,
      name: preset.label,
      zhName: preset.label,
    );
    final pack = composeDesktopPackFromRecipe(
      rootDirectory: rootDirectory,
      recipe: recipe,
      overwriteExisting: false,
    );
    migratedIds.add(pack.id);
    onMigrated?.call(preset.id);
  }
  return migratedIds;
}
