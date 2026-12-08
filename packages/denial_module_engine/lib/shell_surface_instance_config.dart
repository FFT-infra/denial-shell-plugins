/// Pure-Dart per-`surfaceId` configuration model for Bars, Docks, and
/// Standalone Dynamic Islands (`bar.strip`, `dock.surface`, `island.host`).
library;

import 'dock_mixed_order.dart';
import 'mod_schema.dart';
import 'shell_surface_instance_types.dart';
import 'shell_surface_manifest.dart';
import 'src/surface_instance_parse_helpers.dart';

/// Unified per-`surfaceId` configuration covering built-in surface overrides
/// and user-created Bar / Dock / Standalone Island instances.
class ShellSurfaceInstanceConfig {
  const ShellSurfaceInstanceConfig({
    required this.surfaceId,
    required this.kind,
    this.name = '',
    this.enabled = true,
    this.userCreated = false,
    this.edge = ShellSurfaceEdge.top,
    this.thickness = 32.0,
    this.shape = '',
    this.autoHide = ShellAutoHideMode.never,
    this.reserveWorkArea = true,
    this.outputs = const ShellOutputSelector(),
    this.backgroundOpacity,
    this.radiusTopLeft,
    this.radiusTopRight,
    this.radiusBottomLeft,
    this.radiusBottomRight,
    this.lengthPercent,
    this.align,
    this.leftItems,
    this.centerItems,
    this.rightItems,
    this.partPill,
    this.textScale,
    this.capsuleGroups = const <BarCapsuleGroupSpec>[],
    this.pinnedApps,
    this.iconSize,
    this.embeddedWidgets,
    this.showRunningApps,
    this.showTrash,
    this.magnification,
    this.islandMode,
    this.xNorm,
    this.yNorm,
    this.cardModules,
    this.showLyrics,
    this.showSpectrum,
    this.material,
    this.outline,
    this.partOptions = const <String, Map<String, Object?>>{},
    this.partGestures = const <String, Map<String, Object?>>{},
    this.dockOrder,
    this.monitorOverrides = const <String, Map<String, Object?>>{},
  });

  /// Seeds a [ShellSurfaceInstanceConfig] from an existing [ShellSurfaceSpec]
  /// so editing a manifest surface starts from its real geometry and lifecycle.
  factory ShellSurfaceInstanceConfig.fromManifestSurface(
    ShellSurfaceSpec spec,
  ) {
    final kind = switch (spec.role) {
      ShellSurfaceRole.dock => ShellSurfaceInstanceKind.dock,
      ShellSurfaceRole.island => ShellSurfaceInstanceKind.island,
      _ => ShellSurfaceInstanceKind.bar,
    };
    final cfg = spec.config;
    final rawMode = readOptStr(cfg['islandMode']) ?? readOptStr(cfg['placement']);
    return ShellSurfaceInstanceConfig(
      surfaceId: spec.id,
      kind: kind,
      name: readOptStr(cfg['name']) ?? spec.id,
      enabled: spec.enabled,
      userCreated: false,
      edge: spec.placement.edge,
      thickness: spec.placement.thickness,
      shape: cfg['shape']?.toString() ?? '',
      autoHide: spec.lifecycle.autoHide,
      reserveWorkArea: spec.lifecycle.reserveWorkArea,
      outputs: spec.outputs,
      backgroundOpacity: readOptDouble(cfg['backgroundOpacity']),
      radiusTopLeft: readOptDouble(cfg['radiusTopLeft']),
      radiusTopRight: readOptDouble(cfg['radiusTopRight']),
      radiusBottomLeft: readOptDouble(cfg['radiusBottomLeft']),
      radiusBottomRight: readOptDouble(cfg['radiusBottomRight']),
      lengthPercent: spec.placement.lengthMode == ShellSurfaceLengthMode.percent
          ? spec.placement.lengthPercent
          : null,
      align: spec.placement.align,
      leftItems: readOptStrList(cfg['leftItems']),
      centerItems: readOptStrList(cfg['centerItems']),
      rightItems: readOptStrList(cfg['rightItems']),
      partPill: readOptBool(cfg['partPill']),
      textScale: readOptDouble(cfg['textScale']),
      capsuleGroups: parseCapsuleGroupsList(cfg['capsuleGroups']),
      pinnedApps: readOptStrList(cfg['pinnedApps']),
      iconSize: readOptDouble(cfg['iconSize']),
      embeddedWidgets: readOptStrList(cfg['embeddedWidgets']),
      showRunningApps: readOptBool(cfg['showRunningApps']),
      showTrash: readOptBool(cfg['showTrash']),
      magnification: readOptBool(cfg['magnification']),
      islandMode: rawMode == 'barEmbedded' ? 'bar' : rawMode,
      xNorm: spec.placement.mode == ShellPlacementMode.relative
          ? spec.placement.xNorm
          : null,
      yNorm: spec.placement.mode == ShellPlacementMode.relative
          ? spec.placement.yNorm
          : null,
      cardModules: readOptStrList(cfg['cardModules']),
      showLyrics: readOptBool(cfg['showLyrics']),
      showSpectrum: readOptBool(cfg['showSpectrum']),
      material: cfg['material'] != null
          ? ShellSurfaceMaterial.parse(cfg['material'])
          : spec.chrome.material,
      outline: readOptStr(cfg['outline']),
      partOptions: readNestedOptMap(cfg['partOptions']),
      partGestures: readNestedOptMap(cfg['partGestures']),
      dockOrder: parseDockOrderList(cfg['dockOrder']),
      monitorOverrides: readNestedOptMap(spec.perOutputOverrides),
    ).normalized();
  }

  final String surfaceId;
  final ShellSurfaceInstanceKind kind;
  final String name;
  final bool enabled;
  final bool userCreated;
  final ShellSurfaceEdge edge;
  final double thickness;
  final String shape;
  final ShellAutoHideMode autoHide;
  final bool reserveWorkArea;
  final ShellOutputSelector outputs;
  final double? backgroundOpacity;
  final double? radiusTopLeft;
  final double? radiusTopRight;
  final double? radiusBottomLeft;
  final double? radiusBottomRight;
  final double? lengthPercent;
  final String? align;

  final List<String>? leftItems;
  final List<String>? centerItems;
  final List<String>? rightItems;
  final bool? partPill;
  final double? textScale;
  final List<BarCapsuleGroupSpec> capsuleGroups;

  final List<String>? pinnedApps;
  final double? iconSize;
  final List<String>? embeddedWidgets;
  final bool? showRunningApps;
  final bool? showTrash;
  final bool? magnification;

  final String? islandMode;
  final double? xNorm;
  final double? yNorm;
  final List<String>? cardModules;
  final bool? showLyrics;
  final bool? showSpectrum;
  final ShellSurfaceMaterial? material;
  final String? outline;
  final Map<String, Map<String, Object?>> partOptions;
  final Map<String, Map<String, Object?>> partGestures;
  final List<DockOrderItem>? dockOrder;
  final Map<String, Map<String, Object?>> monitorOverrides;

  static const Set<String> validShapes = <String>{
    '',
    'strip',
    'floating',
    'islands',
    'pill',
    'docked',
  };

  static const Set<String> validIslandModes = <String>{
    'edgeNotch',
    'topFloating',
    'bottomFloating',
    'cornerHud',
    'bar',
  };

  static const Set<String> validAligns = <String>{'start', 'center', 'end'};

  bool get hasCustomCorners =>
      radiusTopLeft != null ||
      radiusTopRight != null ||
      radiusBottomLeft != null ||
      radiusBottomRight != null;

  ShellSurfaceInstanceConfig normalized() {
    final cleanId = surfaceId.trim();
    final cleanName = name.trim();
    final sh = shape.trim();
    final al = align?.trim();
    final modeRaw = islandMode?.trim();
    final minThick = kind == ShellSurfaceInstanceKind.bar ? 20.0 : 24.0;
    final maxThick = kind == ShellSurfaceInstanceKind.dock ? 140.0 : 96.0;
    return ShellSurfaceInstanceConfig(
      surfaceId: cleanId,
      kind: kind,
      name: cleanName.isEmpty ? cleanId : cleanName,
      enabled: enabled,
      userCreated: userCreated,
      edge: edge,
      thickness: thickness.isFinite
          ? thickness.clamp(minThick, maxThick).toDouble()
          : 32.0,
      shape: validShapes.contains(sh) ? sh : '',
      autoHide: autoHide,
      reserveWorkArea: reserveWorkArea,
      outputs: outputs,
      backgroundOpacity: clampOptDouble(backgroundOpacity, 0.0, 1.0),
      radiusTopLeft: clampOptDouble(radiusTopLeft, 0.0, 48.0),
      radiusTopRight: clampOptDouble(radiusTopRight, 0.0, 48.0),
      radiusBottomLeft: clampOptDouble(radiusBottomLeft, 0.0, 48.0),
      radiusBottomRight: clampOptDouble(radiusBottomRight, 0.0, 48.0),
      lengthPercent: clampOptDouble(lengthPercent, 10.0, 100.0),
      align: al != null && validAligns.contains(al) ? al : null,
      leftItems: leftItems == null ? null : cleanStrList(leftItems!),
      centerItems: centerItems == null ? null : cleanStrList(centerItems!),
      rightItems: rightItems == null ? null : cleanStrList(rightItems!),
      partPill: partPill,
      textScale: clampOptDouble(textScale, 0.75, 1.50),
      capsuleGroups: List<BarCapsuleGroupSpec>.unmodifiable(<BarCapsuleGroupSpec>[
        for (final g in capsuleGroups)
          if (g.id.trim().isNotEmpty) g.normalized(),
      ]),
      pinnedApps: pinnedApps == null ? null : cleanStrList(pinnedApps!),
      iconSize: clampOptDouble(iconSize, 24.0, 88.0),
      embeddedWidgets:
          embeddedWidgets == null ? null : cleanStrList(embeddedWidgets!),
      showRunningApps: showRunningApps,
      showTrash: showTrash,
      magnification: magnification,
      islandMode:
          modeRaw != null && validIslandModes.contains(modeRaw) ? modeRaw : null,
      xNorm: clampOptDouble(xNorm, 0.0, 1.0),
      yNorm: clampOptDouble(yNorm, 0.0, 1.0),
      cardModules: cardModules == null ? null : cleanStrList(cardModules!),
      showLyrics: showLyrics,
      showSpectrum: showSpectrum,
      material: material,
      outline: outline?.trim().isEmpty == true ? null : outline?.trim(),
      partOptions: normalizeNestedOptMap(partOptions),
      partGestures: normalizeNestedOptMap(partGestures),
      dockOrder: dockOrder == null ? null : sanitizeDockOrder(dockOrder!),
      monitorOverrides: normalizeNestedOptMap(monitorOverrides),
    );
  }

  ShellSurfaceInstanceConfig copyWith({
    String? surfaceId,
    ShellSurfaceInstanceKind? kind,
    String? name,
    bool? enabled,
    bool? userCreated,
    ShellSurfaceEdge? edge,
    double? thickness,
    String? shape,
    ShellAutoHideMode? autoHide,
    bool? reserveWorkArea,
    ShellOutputSelector? outputs,
    double? Function()? backgroundOpacity,
    double? Function()? radiusTopLeft,
    double? Function()? radiusTopRight,
    double? Function()? radiusBottomLeft,
    double? Function()? radiusBottomRight,
    double? Function()? lengthPercent,
    String? Function()? align,
    List<String>? Function()? leftItems,
    List<String>? Function()? centerItems,
    List<String>? Function()? rightItems,
    bool? Function()? partPill,
    double? Function()? textScale,
    List<BarCapsuleGroupSpec>? capsuleGroups,
    List<String>? Function()? pinnedApps,
    double? Function()? iconSize,
    List<String>? Function()? embeddedWidgets,
    bool? Function()? showRunningApps,
    bool? Function()? showTrash,
    bool? Function()? magnification,
    String? Function()? islandMode,
    double? Function()? xNorm,
    double? Function()? yNorm,
    List<String>? Function()? cardModules,
    bool? Function()? showLyrics,
    bool? Function()? showSpectrum,
    ShellSurfaceMaterial? Function()? material,
    String? Function()? outline,
    Map<String, Map<String, Object?>>? partOptions,
    Map<String, Map<String, Object?>>? partGestures,
    List<DockOrderItem>? Function()? dockOrder,
    Map<String, Map<String, Object?>>? monitorOverrides,
  }) => ShellSurfaceInstanceConfig(
    surfaceId: surfaceId ?? this.surfaceId,
    kind: kind ?? this.kind,
    name: name ?? this.name,
    enabled: enabled ?? this.enabled,
    userCreated: userCreated ?? this.userCreated,
    edge: edge ?? this.edge,
    thickness: thickness ?? this.thickness,
    shape: shape ?? this.shape,
    autoHide: autoHide ?? this.autoHide,
    reserveWorkArea: reserveWorkArea ?? this.reserveWorkArea,
    outputs: outputs ?? this.outputs,
    backgroundOpacity: backgroundOpacity != null
        ? backgroundOpacity()
        : this.backgroundOpacity,
    radiusTopLeft:
        radiusTopLeft != null ? radiusTopLeft() : this.radiusTopLeft,
    radiusTopRight:
        radiusTopRight != null ? radiusTopRight() : this.radiusTopRight,
    radiusBottomLeft:
        radiusBottomLeft != null ? radiusBottomLeft() : this.radiusBottomLeft,
    radiusBottomRight: radiusBottomRight != null
        ? radiusBottomRight()
        : this.radiusBottomRight,
    lengthPercent:
        lengthPercent != null ? lengthPercent() : this.lengthPercent,
    align: align != null ? align() : this.align,
    leftItems: leftItems != null ? leftItems() : this.leftItems,
    centerItems: centerItems != null ? centerItems() : this.centerItems,
    rightItems: rightItems != null ? rightItems() : this.rightItems,
    partPill: partPill != null ? partPill() : this.partPill,
    textScale: textScale != null ? textScale() : this.textScale,
    capsuleGroups: capsuleGroups ?? this.capsuleGroups,
    pinnedApps: pinnedApps != null ? pinnedApps() : this.pinnedApps,
    iconSize: iconSize != null ? iconSize() : this.iconSize,
    embeddedWidgets:
        embeddedWidgets != null ? embeddedWidgets() : this.embeddedWidgets,
    showRunningApps:
        showRunningApps != null ? showRunningApps() : this.showRunningApps,
    showTrash: showTrash != null ? showTrash() : this.showTrash,
    magnification:
        magnification != null ? magnification() : this.magnification,
    islandMode: islandMode != null ? islandMode() : this.islandMode,
    xNorm: xNorm != null ? xNorm() : this.xNorm,
    yNorm: yNorm != null ? yNorm() : this.yNorm,
    cardModules: cardModules != null ? cardModules() : this.cardModules,
    showLyrics: showLyrics != null ? showLyrics() : this.showLyrics,
    showSpectrum: showSpectrum != null ? showSpectrum() : this.showSpectrum,
    material: material != null ? material() : this.material,
    outline: outline != null ? outline() : this.outline,
    partOptions: partOptions ?? this.partOptions,
    partGestures: partGestures ?? this.partGestures,
    dockOrder: dockOrder != null ? dockOrder() : this.dockOrder,
    monitorOverrides: monitorOverrides ?? this.monitorOverrides,
  ).normalized();

  Map<String, Object?> _buildConfigMap([Map<String, Object?>? baseConfig]) =>
      Map<String, Object?>.unmodifiable(<String, Object?>{
        if (baseConfig != null) ...baseConfig,
        'instanceId': surfaceId,
        if (name.isNotEmpty) 'name': name,
        if (shape.isNotEmpty) 'shape': shape,
        if (backgroundOpacity != null) 'backgroundOpacity': backgroundOpacity,
        if (radiusTopLeft != null) 'radiusTopLeft': radiusTopLeft,
        if (radiusTopRight != null) 'radiusTopRight': radiusTopRight,
        if (radiusBottomLeft != null) 'radiusBottomLeft': radiusBottomLeft,
        if (radiusBottomRight != null) 'radiusBottomRight': radiusBottomRight,
        if (leftItems != null) 'leftItems': List<String>.of(leftItems!),
        if (centerItems != null) 'centerItems': List<String>.of(centerItems!),
        if (rightItems != null) 'rightItems': List<String>.of(rightItems!),
        if (partPill != null) 'partPill': partPill,
        if (textScale != null) 'textScale': textScale,
        if (capsuleGroups.isNotEmpty)
          'capsuleGroups': <Map<String, Object?>>[
            for (final g in capsuleGroups) g.toJson(),
          ],
        if (pinnedApps != null) 'pinnedApps': List<String>.of(pinnedApps!),
        if (iconSize != null) 'iconSize': iconSize,
        if (embeddedWidgets != null)
          'embeddedWidgets': List<String>.of(embeddedWidgets!),
        if (showRunningApps != null) 'showRunningApps': showRunningApps,
        if (showTrash != null) 'showTrash': showTrash,
        if (magnification != null) 'magnification': magnification,
        if (islandMode != null) ...<String, Object?>{
          'islandMode': islandMode,
          'placement': islandMode == 'bar' ? 'barEmbedded' : islandMode,
        },
        if (cardModules != null) 'cardModules': List<String>.of(cardModules!),
        if (showLyrics != null) 'showLyrics': showLyrics,
        if (showSpectrum != null) 'showSpectrum': showSpectrum,
        if (material != null) 'material': material!.name,
        if (outline != null && outline!.isNotEmpty) 'outline': outline,
        if (partOptions.isNotEmpty)
          'partOptions': encodeNestedOptMap(partOptions),
        if (partGestures.isNotEmpty)
          'partGestures': encodeNestedOptMap(partGestures),
        if (dockOrder != null)
          'dockOrder': <Map<String, Object?>>[
            for (final item in dockOrder!) item.toJson(),
          ],
      });

  /// Builds a standalone declarative [ShellSurfaceSpec] for this instance.
  ShellSurfaceSpec toShellSurfaceSpec() {
    final lifecycle = ShellSurfaceLifecycleSpec(
      reserveWorkArea: kind == ShellSurfaceInstanceKind.island
          ? false
          : reserveWorkArea,
      autoHide: autoHide,
      hideOnFullscreen: true,
      showInOverview: true,
      showOnDesktop: true,
    );
    if (kind == ShellSurfaceInstanceKind.island) {
      final mode = islandMode ?? 'edgeNotch';
      return ShellSurfaceSpec(
        id: surfaceId,
        role: ShellSurfaceRole.island,
        layer: ShellSurfaceLayerSpec.aboveWindows,
        enabled: enabled,
        outputs: outputs,
        placement: islandPlacementForMode(
          mode: mode,
          xNorm: xNorm,
          yNorm: yNorm,
          height: thickness,
        ),
        lifecycle: lifecycle,
        chrome: ShellSurfaceChromeSpec(
          material: material ?? ShellSurfaceMaterial.frameless,
          cornerRadius: radiusTopLeft ?? 20.0,
          padding: 0,
          motion: 'springPop',
        ),
        config: _buildConfigMap(<String, Object?>{
          'placement': mode == 'bar' ? 'barEmbedded' : mode,
          'islandMode': mode,
        }),
        root: KitModNode(
          id: '${surfaceId}_root',
          kind: KitModNodeKind.atom,
          atomId: 'island.host',
        ),
      );
    }
    final isDock = kind == ShellSurfaceInstanceKind.dock;
    final hasPctLen = lengthPercent != null && lengthPercent! < 99.9;
    return ShellSurfaceSpec(
      id: surfaceId,
      role: isDock ? ShellSurfaceRole.dock : ShellSurfaceRole.bar,
      layer: ShellSurfaceLayerSpec.aboveWindows,
      enabled: enabled,
      outputs: outputs,
      placement: ShellSurfacePlacementSpec.edge(
        edge: edge,
        order: userCreated ? 1 : 0,
        thickness: thickness,
        lengthMode: hasPctLen
            ? ShellSurfaceLengthMode.percent
            : (isDock
                  ? ShellSurfaceLengthMode.content
                  : ShellSurfaceLengthMode.full),
        lengthPercent: lengthPercent ?? 100.0,
        align: align ?? 'center',
      ),
      lifecycle: lifecycle,
      chrome: isDock
          ? ShellSurfaceChromeSpec(
              material: material ?? ShellSurfaceMaterial.liquidGlass,
              cornerRadius: radiusTopLeft ?? 22.0,
              padding: 4,
              motion: 'springPop',
            )
          : ShellSurfaceChromeSpec(
              material: material ?? ShellSurfaceMaterial.wallpaperAdaptive,
              cornerRadius: radiusTopLeft ?? 0.0,
              padding: 0,
              edgeAttachment: edgeAttachmentForSurfaceEdge(edge),
              motion: 'subtle',
            ),
      config: _buildConfigMap(),
      root: KitModNode(
        id: '${surfaceId}_root',
        kind: KitModNodeKind.atom,
        atomId: isDock ? 'dock.surface' : 'bar.strip',
      ),
    );
  }

  /// Applies this instance's overrides onto an existing preset [base] surface
  /// while keeping [base.id], [base.slot], and [base.root] intact.
  ShellSurfaceSpec applyToManifestSurface(ShellSurfaceSpec base) {
    final p = base.placement;
    final nextPlacement = p.mode == ShellPlacementMode.relative
        ? ShellSurfacePlacementSpec(
            mode: ShellPlacementMode.relative,
            xNorm: xNorm ?? p.xNorm,
            yNorm: yNorm ?? p.yNorm,
            pivotX: p.pivotX,
            pivotY: p.pivotY,
            offsetX: p.offsetX,
            offsetY: p.offsetY,
            coordSpace: p.coordSpace,
            clampToBounds: p.clampToBounds,
            width: p.width,
            height: kind == ShellSurfaceInstanceKind.island
                ? thickness
                : p.height,
            maxWidth: p.maxWidth,
            maxHeight: p.maxHeight,
            insets: p.insets,
          )
        : ShellSurfacePlacementSpec(
            mode: p.mode,
            edge: edge,
            order: p.order,
            thickness: thickness,
            lengthMode: lengthPercent != null && lengthPercent! < 99.9
                ? ShellSurfaceLengthMode.percent
                : p.lengthMode,
            lengthPercent: lengthPercent ?? p.lengthPercent,
            align: align ?? p.align,
            anchor: p.anchor,
            anchorToTrigger: p.anchorToTrigger,
            xNorm: p.xNorm,
            yNorm: p.yNorm,
            pivotX: p.pivotX,
            pivotY: p.pivotY,
            offsetX: p.offsetX,
            offsetY: p.offsetY,
            coordSpace: p.coordSpace,
            clampToBounds: p.clampToBounds,
            width: p.width,
            height: p.height,
            maxWidth: p.maxWidth,
            maxHeight: p.maxHeight,
            insets: p.insets,
          );

    return base.copyWith(
      enabled: enabled,
      outputs: outputs,
      placement: nextPlacement,
      lifecycle: ShellSurfaceLifecycleSpec(
        reserveWorkArea: reserveWorkArea,
        workAreaStackMode: base.lifecycle.workAreaStackMode,
        autoHide: autoHide,
        hideOnFullscreen: base.lifecycle.hideOnFullscreen,
        showInOverview: base.lifecycle.showInOverview,
        showOnDesktop: base.lifecycle.showOnDesktop,
        occupiesDesktop: base.lifecycle.occupiesDesktop,
        clickThrough: base.lifecycle.clickThrough,
        dismissOnOutsideTap: base.lifecycle.dismissOnOutsideTap,
      ),
      chrome: material == null
          ? base.chrome
          : ShellSurfaceChromeSpec(
              material: material!,
              cornerRadius: base.chrome.cornerRadius,
              padding: base.chrome.padding,
              edgeAttachment: base.chrome.edgeAttachment,
              motion: base.chrome.motion,
            ),
      config: _buildConfigMap(base.config),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'surfaceId': surfaceId,
    'kind': kind.name,
    'name': name,
    'enabled': enabled,
    'userCreated': userCreated,
    'edge': edge.name,
    'thickness': thickness,
    if (shape.isNotEmpty) 'shape': shape,
    'autoHide': autoHide.name,
    'reserveWorkArea': reserveWorkArea,
    'outputs': outputs.toJson(),
    if (backgroundOpacity != null) 'backgroundOpacity': backgroundOpacity,
    if (radiusTopLeft != null) 'radiusTopLeft': radiusTopLeft,
    if (radiusTopRight != null) 'radiusTopRight': radiusTopRight,
    if (radiusBottomLeft != null) 'radiusBottomLeft': radiusBottomLeft,
    if (radiusBottomRight != null) 'radiusBottomRight': radiusBottomRight,
    if (lengthPercent != null) 'lengthPercent': lengthPercent,
    if (align != null) 'align': align,
    if (leftItems != null) 'leftItems': List<String>.of(leftItems!),
    if (centerItems != null) 'centerItems': List<String>.of(centerItems!),
    if (rightItems != null) 'rightItems': List<String>.of(rightItems!),
    if (partPill != null) 'partPill': partPill,
    if (textScale != null) 'textScale': textScale,
    if (capsuleGroups.isNotEmpty)
      'capsuleGroups': <Map<String, Object?>>[
        for (final g in capsuleGroups) g.toJson(),
      ],
    if (pinnedApps != null) 'pinnedApps': List<String>.of(pinnedApps!),
    if (iconSize != null) 'iconSize': iconSize,
    if (embeddedWidgets != null)
      'embeddedWidgets': List<String>.of(embeddedWidgets!),
    if (showRunningApps != null) 'showRunningApps': showRunningApps,
    if (showTrash != null) 'showTrash': showTrash,
    if (magnification != null) 'magnification': magnification,
    if (islandMode != null) 'islandMode': islandMode,
    if (xNorm != null) 'xNorm': xNorm,
    if (yNorm != null) 'yNorm': yNorm,
    if (cardModules != null) 'cardModules': List<String>.of(cardModules!),
    if (showLyrics != null) 'showLyrics': showLyrics,
    if (showSpectrum != null) 'showSpectrum': showSpectrum,
    if (material != null) 'material': material!.name,
    if (outline != null && outline!.isNotEmpty) 'outline': outline,
    if (partOptions.isNotEmpty) 'partOptions': encodeNestedOptMap(partOptions),
    if (partGestures.isNotEmpty)
      'partGestures': encodeNestedOptMap(partGestures),
    if (dockOrder != null)
      'dockOrder': <Map<String, Object?>>[
        for (final item in dockOrder!) item.toJson(),
      ],
    if (monitorOverrides.isNotEmpty)
      'monitorOverrides': encodeNestedOptMap(monitorOverrides),
  };

  static ShellSurfaceInstanceConfig? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['surfaceId']?.toString().trim() ?? '';
    if (id.isEmpty) return null;
    return ShellSurfaceInstanceConfig(
      surfaceId: id,
      kind: ShellSurfaceInstanceKind.parse(raw['kind']),
      name: raw['name']?.toString() ?? id,
      enabled: raw['enabled'] != false,
      userCreated: raw['userCreated'] == true,
      edge: ShellSurfaceEdge.parse(raw['edge']),
      thickness: readOptDouble(raw['thickness']) ?? 32.0,
      shape: raw['shape']?.toString() ?? '',
      autoHide: ShellAutoHideMode.parse(raw['autoHide']),
      reserveWorkArea: raw['reserveWorkArea'] != false,
      outputs: ShellOutputSelector.fromJson(raw['outputs']),
      backgroundOpacity: readOptDouble(raw['backgroundOpacity']),
      radiusTopLeft: readOptDouble(raw['radiusTopLeft']),
      radiusTopRight: readOptDouble(raw['radiusTopRight']),
      radiusBottomLeft: readOptDouble(raw['radiusBottomLeft']),
      radiusBottomRight: readOptDouble(raw['radiusBottomRight']),
      lengthPercent: readOptDouble(raw['lengthPercent']),
      align: readOptStr(raw['align']),
      leftItems: readOptStrList(raw['leftItems']),
      centerItems: readOptStrList(raw['centerItems']),
      rightItems: readOptStrList(raw['rightItems']),
      partPill: readOptBool(raw['partPill']),
      textScale: readOptDouble(raw['textScale']),
      capsuleGroups: parseCapsuleGroupsList(raw['capsuleGroups']),
      pinnedApps: readOptStrList(raw['pinnedApps']),
      iconSize: readOptDouble(raw['iconSize']),
      embeddedWidgets: readOptStrList(raw['embeddedWidgets']),
      showRunningApps: readOptBool(raw['showRunningApps']),
      showTrash: readOptBool(raw['showTrash']),
      magnification: readOptBool(raw['magnification']),
      islandMode: readOptStr(raw['islandMode']),
      xNorm: readOptDouble(raw['xNorm']),
      yNorm: readOptDouble(raw['yNorm']),
      cardModules: readOptStrList(raw['cardModules']),
      showLyrics: readOptBool(raw['showLyrics']),
      showSpectrum: readOptBool(raw['showSpectrum']),
      material: raw['material'] != null
          ? ShellSurfaceMaterial.parse(raw['material'])
          : null,
      outline: readOptStr(raw['outline']),
      partOptions: readNestedOptMap(raw['partOptions']),
      partGestures: readNestedOptMap(raw['partGestures']),
      dockOrder: parseDockOrderList(raw['dockOrder']),
      monitorOverrides: readNestedOptMap(raw['monitorOverrides']),
    ).normalized();
  }

  @override
  bool operator ==(Object other) =>
      other is ShellSurfaceInstanceConfig &&
      other.surfaceId == surfaceId &&
      other.kind == kind &&
      other.name == name &&
      other.enabled == enabled &&
      other.userCreated == userCreated &&
      other.edge == edge &&
      nearOptDouble(other.thickness, thickness) &&
      other.shape == shape &&
      other.autoHide == autoHide &&
      other.reserveWorkArea == reserveWorkArea &&
      other.outputs.scope == outputs.scope &&
      eqOptList(other.outputs.names, outputs.names) &&
      nearOptDouble(other.backgroundOpacity, backgroundOpacity) &&
      nearOptDouble(other.radiusTopLeft, radiusTopLeft) &&
      nearOptDouble(other.radiusTopRight, radiusTopRight) &&
      nearOptDouble(other.radiusBottomLeft, radiusBottomLeft) &&
      nearOptDouble(other.radiusBottomRight, radiusBottomRight) &&
      nearOptDouble(other.lengthPercent, lengthPercent) &&
      other.align == align &&
      eqOptList(other.leftItems, leftItems) &&
      eqOptList(other.centerItems, centerItems) &&
      eqOptList(other.rightItems, rightItems) &&
      other.partPill == partPill &&
      nearOptDouble(other.textScale, textScale) &&
      eqOptList(other.capsuleGroups, capsuleGroups) &&
      eqOptList(other.pinnedApps, pinnedApps) &&
      nearOptDouble(other.iconSize, iconSize) &&
      eqOptList(other.embeddedWidgets, embeddedWidgets) &&
      other.showRunningApps == showRunningApps &&
      other.showTrash == showTrash &&
      other.magnification == magnification &&
      other.islandMode == islandMode &&
      nearOptDouble(other.xNorm, xNorm) &&
      nearOptDouble(other.yNorm, yNorm) &&
      eqOptList(other.cardModules, cardModules) &&
      other.showLyrics == showLyrics &&
      other.showSpectrum == showSpectrum &&
      other.material == material &&
      other.outline == outline &&
      eqNestedOptMap(other.partOptions, partOptions) &&
      eqNestedOptMap(other.partGestures, partGestures) &&
      eqOptList(other.dockOrder, dockOrder) &&
      eqNestedOptMap(other.monitorOverrides, monitorOverrides);

  @override
  int get hashCode => Object.hashAll(<Object?>[
    surfaceId,
    kind,
    name,
    enabled,
    userCreated,
    edge,
    quantizeOpt(thickness),
    shape,
    autoHide,
    reserveWorkArea,
    outputs.scope,
    hashOptList(outputs.names),
    quantizeOpt(backgroundOpacity),
    quantizeOpt(radiusTopLeft),
    quantizeOpt(radiusTopRight),
    quantizeOpt(radiusBottomLeft),
    quantizeOpt(radiusBottomRight),
    quantizeOpt(lengthPercent),
    align,
    hashOptList(leftItems),
    hashOptList(centerItems),
    hashOptList(rightItems),
    partPill,
    quantizeOpt(textScale),
    hashOptList(capsuleGroups),
    hashOptList(pinnedApps),
    quantizeOpt(iconSize),
    hashOptList(embeddedWidgets),
    showRunningApps,
    showTrash,
    magnification,
    islandMode,
    quantizeOpt(xNorm),
    quantizeOpt(yNorm),
    hashOptList(cardModules),
    showLyrics,
    showSpectrum,
    material,
    outline,
    hashNestedOptMap(partOptions),
    hashNestedOptMap(partGestures),
    hashOptList(dockOrder),
    hashNestedOptMap(monitorOverrides),
  ]);
}
