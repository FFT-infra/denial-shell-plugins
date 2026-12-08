import 'dart:convert';

import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_tiles.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('wave2_cc_and_blueprints_test failed: $msg');
}

void _walk(KitModNode node, void Function(KitModNode n) visit) {
  visit(node);
  for (final child in node.children) {
    _walk(child, visit);
  }
}

KitModNode? _findControlsTileGrid(KitModNode root) {
  KitModNode? found;
  _walk(root, (n) {
    if (found == null &&
        n.kind == KitModNodeKind.tileGrid &&
        n.atomOptions['binding'] == 'controls') {
      found = n;
    }
  });
  return found;
}

void main() {
  registerCoreShellManifests();

  const allIds = <String>[
    'mac',
    'denial',
    'dms',
    'noctalia',
    'caelestia',
    'windows',
    'gnome',
    'plasma',
    'cosmic',
    'cutefish',
    'hyprpanel',
    'omarchy',
    'axshell',
    'clavis',
    'material',
  ];

  // 1. All 15 manifests have editable tileGrid in primaryPanel + settingsBlueprint.
  final expectedSkins = <String, CcTileVisualSkin>{
    'mac': CcTileVisualSkin.liquidGlass,
    'denial': CcTileVisualSkin.liquidGlass,
    'dms': CcTileVisualSkin.bento,
    'noctalia': CcTileVisualSkin.noctalia,
    'caelestia': CcTileVisualSkin.material,
    'windows': CcTileVisualSkin.fluent,
    'gnome': CcTileVisualSkin.gnome,
    'plasma': CcTileVisualSkin.plasma,
    'cosmic': CcTileVisualSkin.cosmic,
    'cutefish': CcTileVisualSkin.flat,
    'hyprpanel': CcTileVisualSkin.terminal,
    'omarchy': CcTileVisualSkin.terminal,
    'axshell': CcTileVisualSkin.bento,
    'clavis': CcTileVisualSkin.plasma,
    'material': CcTileVisualSkin.material,
  };
  final expectedCols = <String, int>{'windows': 3, 'gnome': 2};

  for (final id in allIds) {
    final manifest = shellManifestRegistry.resolve(id);
    _expect(manifest != null, 'missing manifest "$id"');
    final cc = manifest!.surfaceBySlot('primaryPanel');
    _expect(cc != null, 'manifest "$id" missing primaryPanel');

    final grid = _findControlsTileGrid(cc!.root);
    _expect(grid != null, '"$id" primaryPanel must include editable controls tileGrid');
    _expect(
      grid!.atomOptions['editable'] != false,
      '"$id" tileGrid must keep editable enabled',
    );
    _expect(
      grid.columns == (expectedCols[id] ?? 4),
      '"$id" tileGrid column count mismatch (${grid.columns})',
    );
    final rawSkin = grid.atomOptions['tileSkin'];
    _expect(
      rawSkin is String && CcTileVisualSkin.parse(rawSkin) == expectedSkins[id],
      '"$id" tileSkin mismatch: $rawSkin',
    );

    if (id != 'mac' && id != 'denial') {
      final defControls = grid.atomOptions['defaultControls'];
      final defSizes = grid.atomOptions['defaultTileSizes'];
      _expect(
        defControls is List && defControls.isNotEmpty,
        '"$id" must define non-empty defaultControls',
      );
      _expect(
        defSizes is List && defSizes.isNotEmpty,
        '"$id" must define non-empty defaultTileSizes',
      );
      _expect(
        grid.atomOptions['layoutScope'] == id,
        '"$id" layoutScope must equal "$id"',
      );
    }

    // settingsBlueprint coverage + bilingual titles + round-trip.
    final bp = resolveEffectiveSettingsBlueprint(manifest: manifest);
    _expect(!bp.isEmpty, '"$id" settingsBlueprint must not be empty');
    final barOv = bp.overrideFor('shell.bar');
    final dockOv = bp.overrideFor('shell.dock');
    _expect(
      barOv != null &&
          (barOv.title?.isNotEmpty ?? false) &&
          (barOv.zhTitle?.isNotEmpty ?? false),
      '"$id" blueprint missing bilingual shell.bar override',
    );
    _expect(
      dockOv != null &&
          (dockOv.title?.isNotEmpty ?? false) &&
          (dockOv.zhTitle?.isNotEmpty ?? false),
      '"$id" blueprint missing bilingual shell.dock override',
    );

    final decoded = ShellManifest.fromJson(
      jsonDecode(manifest.toJsonString()) as Map<String, Object?>,
    );
    _expect(
      decoded != null &&
          decoded.settingsBlueprint?.overrideFor('shell.bar')?.zhTitle ==
              barOv!.zhTitle &&
          _findControlsTileGrid(decoded.surfaceBySlot('primaryPanel')!.root)
                  ?.atomOptions['tileSkin'] ==
              rawSkin,
      '"$id" manifest JSON round-trip preserves blueprint and tileSkin',
    );
  }

  // Spot-check mac untouched Liquid Glass and paginated CC grid defaults.
  final mac = shellManifestRegistry.resolve('mac')!;
  final macGrid = _findControlsTileGrid(mac.surfaceBySlot('primaryPanel')!.root)!;
  _expect(
    macGrid.atomOptions['showEditFooter'] == false &&
        macGrid.atomOptions['paginated'] == true &&
        macGrid.atomOptions['layoutScope'] == 'mac',
    'mac keeps legacy cc.edit_footer with paginated mac-scoped CC grid',
  );
  _expect(
    mac.settingsBlueprint!.isTabVisible('shell.bar', 'island') &&
        mac.settingsBlueprint!.overrideFor('shell.bar')?.zhTitle == '菜单栏与桌面' &&
        mac.settingsBlueprint!.overrideFor('shell.dock')?.zhTitle == '程序坞',
    'mac blueprint preserves island tab and macOS bilingual naming',
  );

  final denial = shellManifestRegistry.resolve('denial')!;
  _expect(
    denial.settingsBlueprint!.isTabVisible('shell.bar', 'island') &&
        denial.settingsBlueprint!.overrideFor('shell.bar')?.zhTitle == '顶部栏与灵动岛',
    'denial blueprint shows Dynamic Island tab',
  );

  for (final hiddenIslandId in const <String>[
    'windows',
    'dms',
    'noctalia',
    'plasma',
    'gnome',
    'cosmic',
    'cutefish',
    'hyprpanel',
    'omarchy',
    'clavis',
    'material',
  ]) {
    final bp = shellManifestRegistry.resolve(hiddenIslandId)!.settingsBlueprint!;
    _expect(
      !bp.isTabVisible('shell.bar', 'island'),
      '"$hiddenIslandId" blueprint hides island tab by default',
    );
  }
  _expect(
    shellManifestRegistry
        .resolve('axshell')!
        .settingsBlueprint!
        .isTabVisible('shell.bar', 'island'),
    'axshell preserves Dynamic Island tab',
  );

  // 2. CcTilePagePartition multi-page splitting & mutations.
  final baseOrder = <String>[
    'wifi',
    'bluetooth',
    'focus',
    'pageBreak',
    'night',
    'powermode',
    'vpn',
  ];
  final split = CcTilePagePartition.splitPages(baseOrder);
  _expect(
    split.length == 2 &&
        split[0].length == 3 &&
        split[1].length == 3 &&
        CcTilePagePartition.pageOfTile(baseOrder, 'vpn') == 1,
    'splitPages separates pageBreak segments cleanly',
  );

  final chunked = CcTilePagePartition.splitPages(
    const <String>['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'],
    maxItemsPerPage: 6,
  );
  _expect(
    chunked.length == 2 && chunked[0].length == 6 && chunked[1].length == 2,
    'splitPages chunks overflow tiles by maxItemsPerPage',
  );

  final moved = CcTilePagePartition.moveTileToPage(baseOrder, 'vpn', 0);
  _expect(
    CcTilePagePartition.pageOfTile(moved, 'vpn') == 0 &&
        CcTilePagePartition.pageOfTile(moved, 'night') == 1,
    'moveTileToPage relocates tile across pages',
  );

  final withBlank = CcTilePagePartition.insertPageBreak(baseOrder);
  _expect(
    CcTilePagePartition.pageCount(withBlank, keepEmptyExplicitPages: true) == 3,
    'insertPageBreak adds trailing page break marker without duplicate conflict',
  );
  _expect(
    withBlank.where(CcTilePagePartition.isPageBreakMarker).toSet().length == 2,
    'page break markers stay unique across >2 pages for Set/JSON safety',
  );

  final cleaned = CcTilePagePartition.removeEmptyPages(withBlank);
  _expect(
    CcTilePagePartition.pageCount(cleaned, keepEmptyExplicitPages: true) == 2,
    'removeEmptyPages strips dangling blank page markers',
  );

  final reordered = CcTilePagePartition.reorderWithinPage(
    baseOrder,
    0,
    const <String>['focus', 'wifi', 'bluetooth'],
  );
  final reorderedPages = CcTilePagePartition.splitPages(reordered);
  _expect(
    reorderedPages.length == 2 &&
        reorderedPages[0].first == 'focus' &&
        reorderedPages[1].length == 3,
    'reorderWithinPage preserves sibling pages and page breaks',
  );

  // 3. CcTileOptionSchemaCatalog schemas, aliases, localization & resolution.
  for (final tileId in const <String>[
    'wifi',
    'bluetooth',
    'volume',
    'sound',
    'brightness',
    'display',
    'media',
    'power',
    'powermode',
    'battery',
    'focus',
    'weather',
    'vitals',
    'vpn',
  ]) {
    final en = CcTileOptionSchemaCatalog.schemaFor(tileId);
    final zh = CcTileOptionSchemaCatalog.schemaFor(tileId, chinese: true);
    _expect(en.isNotEmpty && zh.length == en.length, 'schema missing for $tileId');
    _expect(
      CcTileOptionSchemaCatalog.resolve(tileId, null).isNotEmpty,
      'defaults missing for $tileId',
    );
  }
  _expect(
    CcTileOptionSchemaCatalog.resolve('sound', <String, Object?>{
          'scrollStep': 15,
        })['scrollStep'] ==
        15,
    'tile option override resolves cleanly',
  );
  _expect(
    KitTileSize.tryParse('4x2') == KitTileSize.s4x2 &&
        KitTileRegistry().byId('vpn') != null &&
        KitTileRegistry().byId('weather') != null &&
        KitTileRegistry().byId('vitals') != null,
    'KitTileSize 4x2 and builtin vpn/weather/vitals tiles registered',
  );
}
