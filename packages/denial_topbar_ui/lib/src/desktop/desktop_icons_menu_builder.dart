/// Shell-native top-layer Liquid Glass context menu builders for Desktop Icons.
///
/// Uses `showBarMenu` (`BarMenuItem` + real nested `submenu:` cascades) so
/// desktop context menus render in Denial's topmost `showKitLayer` overlay
/// (never occluded by desktop widgets or windows), inherit all 5 preset skins
/// and Liquid Glass optics, and participate in `kitPanelKey` mutual exclusion.
///
/// The item menu follows macOS Finder's grouping while only surfacing actions
/// that map onto real freedesktop facilities: `Open With` from `mimeapps.list`
/// plus `.desktop` `MimeType=`, archives via `zip`/`unzip`/`tar`, aliases as
/// symbolic links, `user.xdg.tags` labels, `.desktop` actions, file-manager
/// scripts and the share channels actually installed on this machine.
library;

import 'dart:async';

import 'package:denial_design/kit_settings.dart' show showKitSettings;
import 'package:denial_flutter_sdk/rendering.dart' show AppIconImage;
import 'package:denial_flutter_sdk/wallpaper.dart'
    show WallpaperCandidate, WallpaperResource, wallpaperControllerProvider;
import 'package:denial_module_engine/desktop_icons_spec.dart';
import 'package:denial_services/desktop_file_actions.dart';
import 'package:denial_services/desktop_files_service.dart';
import 'package:denial_services/desktop_open_with.dart';
import 'package:denial_services/mime_icon_resolver.dart';
import 'package:denial_services/outbound_drag_helpers.dart' show isDragImagePath;
import 'package:denial_services/removable_storage_service.dart'
    show shellRemovableStorage;
import 'package:material_ui/material_ui.dart' show Color, Icons;
import 'package:flutter/widgets.dart'
    show BuildContext, Offset, SizedBox, StatelessWidget, VoidCallback, Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show Notifier, NotifierProvider, WidgetRef;

import '../bar_menu.dart';
import '../surface/shell_toast_host.dart' show shellToastStore;
import 'desktop_icons_prefs.dart';
import 'desktop_info_dialog.dart';
import 'desktop_open_with_dialog.dart';
import 'desktop_tags_dialog.dart';

/// Bumped whenever an asynchronously resolved menu section becomes ready, so
/// the open menu rebuilds in place instead of blocking the click.
final NotifierProvider<_DesktopMenuExtrasRevision, int>
_desktopMenuExtrasRevision =
    NotifierProvider<_DesktopMenuExtrasRevision, int>(
      _DesktopMenuExtrasRevision.new,
    );

class _DesktopMenuExtrasRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

int _desktopMenuGeneration = 0;

/// Opens the native context menu for blank desktop space at [globalAnchor],
/// adapted to the active shell preset's geometry and terminology.
void showDesktopBlankContextMenu({
  required WidgetRef ref,
  required Offset globalAnchor,
  required String presetId,
  required String layoutKey,
  required bool zh,
  required VoidCallback onNewFolder,
  required VoidCallback onNewTextFile,
  required VoidCallback onNewMarkdownFile,
}) {
  showBarMenu(
    ref: ref,
    panelId: 'desktop-icons.blank-menu',
    at: globalAnchor,
    metrics: BarMenuMetrics.forDesktopPreset(presetId),
    anchorMode: BarMenuAnchor.pointerCorner,
    entries: (BuildContext _) => _buildBlankEntries(
      ref: ref,
      presetId: presetId,
      layoutKey: layoutKey,
      zh: zh,
      onNewFolder: onNewFolder,
      onNewTextFile: onNewTextFile,
      onNewMarkdownFile: onNewMarkdownFile,
    ),
  );
}

/// Opens the native context menu for a Desktop Stack card.
void showDesktopStackContextMenu({
  required WidgetRef ref,
  required Offset globalAnchor,
  String presetId = 'mac',
  required String stackTitle,
  required List<DesktopFileItem> items,
  required bool expanded,
  required bool zh,
  required VoidCallback onToggleExpand,
  required void Function(List<DesktopFileItem> items) onOpenAll,
  required VoidCallback onTrashAll,
}) {
  final groupBy = kitDesktopIconsStackGroupBy.value;
  final isMac = effectiveDesktopIconsPolicy(presetId).usesMacMenuStyle;
  showBarMenu(
    ref: ref,
    panelId: 'desktop-icons.stack-menu',
    at: globalAnchor,
    metrics: BarMenuMetrics.forDesktopPreset(presetId),
    anchorMode: BarMenuAnchor.pointerCorner,
    entries: (BuildContext _) => <BarMenuEntry>[
      BarMenuItem(
        label: expanded
            ? (zh ? '收起“$stackTitle”' : 'Collapse "$stackTitle"')
            : (zh ? '展开“$stackTitle”' : 'Expand "$stackTitle"'),
        icon: isMac
            ? null
            : (expanded
                  ? Icons.unfold_less_rounded
                  : Icons.unfold_more_rounded),
        onSelected: onToggleExpand,
      ),
      BarMenuItem(
        label: zh ? '打开全部 (${items.length} 项)' : 'Open All (${items.length})',
        icon: isMac ? null : Icons.folder_open_rounded,
        onSelected: () => onOpenAll(items),
      ),
      const BarMenuSeparator(),
      BarMenuItem(
        label: zh ? '将叠放分组方式' : 'Group Stacks By',
        icon: isMac ? null : Icons.layers_outlined,
        submenu: _buildStackGroupSubmenu(groupBy, zh),
      ),
      const BarMenuSeparator(),
      BarMenuItem(
        label: isMac
            ? (zh ? '将叠放移到废纸篓' : 'Move Stack to Trash')
            : (zh ? '删除叠放中的项目' : 'Delete Stack Items'),
        icon: Icons.delete_outline_rounded,
        onSelected: onTrashAll,
        alternate: BarMenuItem(
          label: zh ? '立即删除叠放...' : 'Delete Stack Immediately...',
          icon: Icons.delete_forever_rounded,
          tint: const Color(0xFFFF453A),
          onSelected: () => showDesktopDeleteImmediatelyDialog(
            ref: ref,
            targets: items,
            zh: zh,
          ),
        ),
      ),
    ],
  );
}

List<BarMenuEntry> _buildStackGroupSubmenu(
  DesktopStackGroupBy current,
  bool zh,
) => <BarMenuEntry>[
  BarMenuItem(
    label: zh ? '种类' : 'Kind',
    checked: current == DesktopStackGroupBy.kind,
    onSelected: () {
      setKitDesktopIconsUseStacks(true);
      setKitDesktopIconsStackGroupBy(DesktopStackGroupBy.kind);
    },
  ),
  BarMenuItem(
    label: zh ? '修改日期' : 'Date Modified',
    checked: current == DesktopStackGroupBy.modified,
    onSelected: () {
      setKitDesktopIconsUseStacks(true);
      setKitDesktopIconsStackGroupBy(DesktopStackGroupBy.modified);
    },
  ),
  BarMenuItem(
    label: zh ? '标签' : 'Tags',
    checked: current == DesktopStackGroupBy.tag,
    onSelected: () {
      setKitDesktopIconsUseStacks(true);
      setKitDesktopIconsStackGroupBy(DesktopStackGroupBy.tag);
    },
  ),
];

/// Opens the native Liquid Glass item context menu at [globalAnchor].
///
/// `Open With` and local share channels populate synchronously on frame 1 from
/// the pre-warmed index (preventing any mid-menu row shift under the pointer),
/// while slower environment probes (KDE Connect devices, `.desktop` actions,
/// file-manager scripts) append asynchronously if present.
void showDesktopItemContextMenu({
  required WidgetRef ref,
  required Offset globalAnchor,
  required DesktopFileItem item,
  required List<DesktopFileItem> targets,
  required DesktopIconsPresetPolicy policy,
  required bool zh,
  required void Function(List<DesktopFileItem> items) onOpen,
  required void Function(DesktopFileItem item) onQuickLook,
  required void Function(DesktopFileItem item) onRename,
  required VoidCallback onTrash,
  void Function(List<String> paths)? onNewFolderWithSelection,
  void Function(String createdPath)? onSelectCreatedPath,
}) {
  final gen = ++_desktopMenuGeneration;
  final realPaths = <String>[
    for (final t in targets)
      if (!t.isVirtual && t.path.startsWith('/')) t.path,
  ];
  final allowOpenWith = isDesktopMenuItemEnabled(DesktopMenuOption.openWith);
  final allowShare = isDesktopMenuItemEnabled(DesktopMenuOption.share);
  final iconedRows = !policy.usesMacMenuStyle;
  final state = _DesktopMenuExtraState(
    openWith: allowOpenWith
        ? _buildOpenWithEntriesSync(
            ref,
            item,
            targets,
            zh,
            showLeadingIcon: iconedRows,
          )
        : const <BarMenuEntry>[],
    share: (allowShare && realPaths.isNotEmpty)
        ? _buildShareEntries(
            realPaths,
            resolveLocalShareChannels(),
            zh,
          )
        : const <BarMenuEntry>[],
  );
  showBarMenu(
    ref: ref,
    panelId: 'desktop-icons.item-menu',
    at: globalAnchor,
    metrics: BarMenuMetrics.forDesktopPreset(policy.presetId),
    anchorMode: BarMenuAnchor.pointerCorner,
    watchEntries: (BuildContext _, WidgetRef menuRef) {
      // Reading the provider subscribes this menu to the resolve signal.
      menuRef.watch(_desktopMenuExtrasRevision);
      return _buildItemEntries(
        ref: ref,
        item: item,
        targets: targets,
        policy: policy,
        zh: zh,
        extra: state,
        onOpen: onOpen,
        onQuickLook: onQuickLook,
        onRename: onRename,
        onTrash: onTrash,
        onNewFolderWithSelection: onNewFolderWithSelection,
        onSelectCreatedPath: onSelectCreatedPath,
      );
    },
  );
  unawaited(
    _resolveMenuExtras(
      generation: gen,
      state: state,
      item: item,
      targets: targets,
      showLeadingIcon: iconedRows,
      zh: zh,
      ref: ref,
    ),
  );
}

/// Holds the menu sections resolved from the environment, each in its own slot
/// so the final order matches macOS Finder.
class _DesktopMenuExtraState {
  _DesktopMenuExtraState({
    this.openWith = const <BarMenuEntry>[],
    this.share = const <BarMenuEntry>[],
  });

  List<BarMenuEntry> openWith;
  List<BarMenuEntry> share;
  List<BarMenuEntry> actions = const <BarMenuEntry>[];
  List<BarMenuEntry> scripts = const <BarMenuEntry>[];
}

Future<void> _resolveMenuExtras({
  required int generation,
  required _DesktopMenuExtraState state,
  required DesktopFileItem item,
  required List<DesktopFileItem> targets,
  required bool showLeadingIcon,
  required bool zh,
  required WidgetRef ref,
}) async {
  final realPaths = <String>[
    for (final t in targets)
      if (!t.isVirtual && t.path.startsWith('/')) t.path,
  ];
  final single =
      targets.length == 1 && !targets.first.isVirtual ? targets.first : null;

  var dirty = false;
  if (isDesktopMenuItemEnabled(DesktopMenuOption.openWith) &&
      realPaths.isNotEmpty) {
    final cachedMime = item.kind == DesktopItemKind.directory
        ? 'inode/directory'
        : MimeIconResolver.mimeTypeForPathCached(item.path);
    if (!shellDesktopAppIndex.isLoaded || cachedMime == null) {
      final openWith = await _resolveOpenWith(
        ref,
        item,
        targets,
        zh,
        showLeadingIcon: showLeadingIcon,
      );
      if (openWith.isNotEmpty) {
        state.openWith = openWith;
        dirty = true;
      }
    }
  }
  if (single != null && single.kind == DesktopItemKind.desktopEntry) {
    final actions = await _resolveDesktopActions(single, zh);
    if (actions.isNotEmpty) {
      state.actions = actions;
      dirty = true;
    }
  }
  if (realPaths.isNotEmpty) {
    final scripts = await _resolveScripts(realPaths, zh);
    if (scripts.isNotEmpty) {
      state.scripts = scripts;
      dirty = true;
    }
    if (isDesktopMenuItemEnabled(DesktopMenuOption.share)) {
      final remoteShare = await resolveRemoteShareChannels();
      if (remoteShare.isNotEmpty) {
        state.share = _buildShareEntries(
          realPaths,
          <DesktopShareChannel>[
            ...resolveLocalShareChannels(),
            ...remoteShare,
          ],
          zh,
        );
        dirty = true;
      }
    }
  }
  if (dirty && generation == _desktopMenuGeneration) {
    ref.read(_desktopMenuExtrasRevision.notifier).bump();
  }
}

// ── Open With ─────────────────────────────────────────────────────────────────

List<BarMenuEntry> _buildOpenWithEntriesSync(
  WidgetRef ref,
  DesktopFileItem item,
  List<DesktopFileItem> targets,
  bool zh, {
  String? resolvedMime,
  bool showLeadingIcon = false,
}) {
  final real = <DesktopFileItem>[
    for (final t in targets)
      if (!t.isVirtual && t.path.startsWith('/')) t,
  ];
  if (real.isEmpty) return const <BarMenuEntry>[];
  // Application shortcuts (.desktop) behave like macOS .app bundles: they open
  // directly and do not offer "Open With -> text editor".
  if (real.length == 1 && item.kind == DesktopItemKind.desktopEntry) {
    return const <BarMenuEntry>[];
  }
  final paths = <String>[for (final t in real) t.path];

  final mime = resolvedMime ??
      (item.kind == DesktopItemKind.directory
          ? 'inode/directory'
          : MimeIconResolver.mimeTypeForPathCached(item.path));

  String defaultNormalized = '';
  List<DesktopAppEntry> apps = const <DesktopAppEntry>[];
  if (mime != null && mime.isNotEmpty && shellDesktopAppIndex.isLoaded) {
    final assoc = mimeappsAssociationsForMime(mime);
    final defaultId = assoc.defaultId ?? '';
    defaultNormalized = defaultId.isEmpty
        ? ''
        : (defaultId.endsWith('.desktop') ? defaultId : '$defaultId.desktop');
    apps = shellDesktopAppIndex.appsForMime(
      mime,
      defaultDesktopId: defaultId,
      addedDesktopIds: assoc.added,
      removedDesktopIds: assoc.removed,
    );
  }

  final shown = apps.take(12).toList(growable: false);
  final hasLeadingDefault =
      shown.length > 1 &&
      defaultNormalized.isNotEmpty &&
      shown.first.desktopId == defaultNormalized;

  final submenu = <BarMenuEntry>[
    for (var i = 0; i < shown.length; i++) ...<BarMenuEntry>[
      BarMenuItem(
        label: shown[i].displayName(zh: zh) +
            (shown[i].desktopId == defaultNormalized
                ? (zh ? '（默认）' : ' (default)')
                : ''),
        leading: _AppIcon(entry: shown[i]),
        onSelected: () =>
            unawaited(openPathsWithDesktopFile(shown[i].path, paths)),
      ),
      if (i == 0 && hasLeadingDefault) const BarMenuSeparator(),
    ],
    if (shown.isNotEmpty) const BarMenuSeparator(),
    BarMenuItem(
      label: shown.isEmpty
          ? (zh ? '选择应用程序...' : 'Choose Application...')
          : (zh ? '其他...' : 'Other...'),
      onSelected: () => showDesktopOpenWithPickerDialog(
        ref: ref,
        paths: paths,
        mime: mime,
        defaultDesktopId: defaultNormalized.isEmpty ? null : defaultNormalized,
        zh: zh,
      ),
    ),
  ];
  return <BarMenuEntry>[
    BarMenuItem(
      label: zh ? '打开方式' : 'Open With',
      icon: showLeadingIcon ? Icons.open_in_new_rounded : null,
      submenu: submenu,
    ),
  ];
}

Future<List<BarMenuEntry>> _resolveOpenWith(
  WidgetRef ref,
  DesktopFileItem item,
  List<DesktopFileItem> targets,
  bool zh, {
  bool showLeadingIcon = false,
}) async {
  if (!MimeIconResolver.isLoaded) {
    await MimeIconResolver.request(<String>[item.path]);
  }
  await shellDesktopAppIndex.ensureLoaded();
  final mime = item.kind == DesktopItemKind.directory
      ? 'inode/directory'
      : await detectMimeTypeForPath(
          item.path,
          cachedMime: MimeIconResolver.mimeTypeForPathCached(item.path),
        );
  return _buildOpenWithEntriesSync(
    ref,
    item,
    targets,
    zh,
    resolvedMime: mime,
    showLeadingIcon: showLeadingIcon,
  );
}

/// 16 pt application icon rendered from the active icon themes.
class _AppIcon extends StatelessWidget {
  const _AppIcon({required this.entry});

  final DesktopAppEntry entry;

  @override
  Widget build(BuildContext context) {
    final asset = MimeIconResolver.iconAssetByNameCached(entry.icon);
    if (asset == null) {
      return const SizedBox(width: 16, height: 16);
    }
    return SizedBox(
      width: 16,
      height: 16,
      child: AppIconImage(iconPath: asset),
    );
  }
}

// ── Desktop actions ───────────────────────────────────────────────────────────

Future<List<BarMenuEntry>> _resolveDesktopActions(
  DesktopFileItem item,
  bool zh,
) async {
  if (!item.path.startsWith('/')) return const <BarMenuEntry>[];
  final actions = await readDesktopActions(item.path);
  if (actions.isEmpty) return const <BarMenuEntry>[];
  return <BarMenuEntry>[
    for (final action in actions)
      BarMenuItem(
        label: action.displayName(zh: zh),
        icon: Icons.play_arrow_rounded,
        onSelected: () => unawaited(
          launchDesktopAction(
            desktopFilePath: item.path,
            exec: action.exec,
            icon: item.iconName,
            name: item.displayName,
          ),
        ),
      ),
  ];
}

// ── Scripts ───────────────────────────────────────────────────────────────────

Future<List<BarMenuEntry>> _resolveScripts(
  List<String> realPaths,
  bool zh,
) async {
  if (realPaths.isEmpty) return const <BarMenuEntry>[];
  final scripts = await listDesktopScripts();
  if (scripts.isEmpty) return const <BarMenuEntry>[];
  return <BarMenuEntry>[
    BarMenuItem(
      label: zh ? '脚本' : 'Scripts',
      icon: Icons.terminal_rounded,
      submenu: <BarMenuEntry>[
        for (final script in scripts.take(20))
          BarMenuItem(
            label: script.name,
            onSelected: () => unawaited(runDesktopScript(script, realPaths)),
          ),
      ],
    ),
  ];
}

// ── Share ─────────────────────────────────────────────────────────────────────

List<BarMenuEntry> _buildShareEntries(
  List<String> realPaths,
  List<DesktopShareChannel> channels,
  bool zh,
) {
  if (realPaths.isEmpty) return const <BarMenuEntry>[];
  return <BarMenuEntry>[
    BarMenuItem(
      label: zh ? '共享' : 'Share',
      icon: Icons.share_outlined,
      submenu: <BarMenuEntry>[
        for (final channel in channels)
          BarMenuItem(
            label: channel.label(zh: zh),
            onSelected: () => unawaited(
              _runShareChannelWithToast(channel, realPaths, zh: zh),
            ),
          ),
        if (channels.isNotEmpty) const BarMenuSeparator(),
        BarMenuItem(
          label: zh ? '复制为链接' : 'Copy as Link',
          icon: Icons.link_rounded,
          onSelected: () => unawaited(_copyLinks(realPaths, zh: zh)),
        ),
      ],
    ),
  ];
}

Future<void> _runShareChannelWithToast(
  DesktopShareChannel channel,
  List<String> paths, {
  required bool zh,
}) async {
  final ok = await channel.run(paths);
  if (!ok) {
    shellToastStore.show(
      title: zh
          ? '无法通过“${channel.label(zh: true)}”共享'
          : 'Share via ${channel.label(zh: false)} Failed',
      body: zh ? '请检查对应程序是否已配置' : 'Check that the target application is configured',
      icon: 'warning',
      tone: 'error',
    );
  }
}

Future<void> _copyLinks(List<String> paths, {required bool zh}) async {
  // `file://` URIs, not bare paths: that is what a link paste expects.
  final ok = await shellDesktopFilesService.copyTextToClipboard(
    <String>[for (final p in paths) Uri.file(p).toString()].join('\n'),
  );
  if (ok) {
    shellToastStore.show(
      title: zh ? '已复制链接' : 'Link Copied',
      body: paths.length == 1 ? Uri.file(paths.first).toString() : '',
      icon: 'clipboard',
    );
  }
}

// ── Blank desktop menu ────────────────────────────────────────────────────────

List<BarMenuEntry> _buildBlankEntries({
  required WidgetRef ref,
  required String presetId,
  required String layoutKey,
  required bool zh,
  required VoidCallback onNewFolder,
  required VoidCallback onNewTextFile,
  required VoidCallback onNewMarkdownFile,
}) {
  final canonical = effectiveDesktopIconsPolicy(presetId).presetId;
  final isMac = canonical == 'mac';
  final isTaskbar = canonical == 'taskbar';
  final isOmarchy = canonical == 'omarchy';
  final showRowIcons = !isMac;
  final curSize = effectiveDesktopIconsSize(presetId);
  final curSort = kitDesktopIconsSortBy.value;
  final sortAsc = kitDesktopIconsSortAsc.value;
  final autoArrange = effectiveDesktopIconsAutoArrange(presetId);
  final snapToGrid = effectiveDesktopIconsSnapToGrid(presetId);
  final useStacks = effectiveDesktopIconsUseStacks(presetId);
  final showHidden = kitDesktopIconsShowHidden.value;
  final labelRight =
      kitDesktopIconsLabelPosition.value == DesktopLabelPosition.right;
  final showItemInfo = kitDesktopIconsShowItemInfo.value;

  void selectSort(DesktopIconsSortBy by, {required bool defaultAsc}) {
    final nextAsc = curSort == by ? !sortAsc : defaultAsc;
    setKitDesktopIconsSort(by, ascending: nextAsc);
    clearDesktopIconPositionsForLayout(layoutKey);
  }

  String? sortArrow(DesktopIconsSortBy by) =>
      curSort == by ? (sortAsc ? '↑' : '↓') : null;

  final sortSubmenu = <BarMenuEntry>[
    BarMenuItem(
      label: zh ? '名称' : 'Name',
      checked: curSort == DesktopIconsSortBy.name,
      shortcut: sortArrow(DesktopIconsSortBy.name),
      onSelected: () => selectSort(DesktopIconsSortBy.name, defaultAsc: true),
    ),
    BarMenuItem(
      label: zh ? '类型' : 'Kind',
      checked: curSort == DesktopIconsSortBy.kind,
      shortcut: sortArrow(DesktopIconsSortBy.kind),
      onSelected: () => selectSort(DesktopIconsSortBy.kind, defaultAsc: true),
    ),
    BarMenuItem(
      label: zh ? '修改日期' : 'Date Modified',
      checked: curSort == DesktopIconsSortBy.modified,
      shortcut: sortArrow(DesktopIconsSortBy.modified),
      onSelected: () =>
          selectSort(DesktopIconsSortBy.modified, defaultAsc: false),
    ),
    BarMenuItem(
      label: zh ? '大小' : 'Size',
      checked: curSort == DesktopIconsSortBy.size,
      shortcut: sortArrow(DesktopIconsSortBy.size),
      onSelected: () => selectSort(DesktopIconsSortBy.size, defaultAsc: false),
    ),
  ];

  final viewSubmenu = <BarMenuEntry>[
    BarMenuItem(
      label: zh ? '小图标' : 'Small Icons',
      checked: curSize == DesktopIconsSizePreset.small,
      onSelected: () => setKitDesktopIconsSize(DesktopIconsSizePreset.small),
    ),
    BarMenuItem(
      label: zh ? '中图标' : 'Medium Icons',
      checked: curSize == DesktopIconsSizePreset.medium,
      onSelected: () => setKitDesktopIconsSize(DesktopIconsSizePreset.medium),
    ),
    BarMenuItem(
      label: zh ? '大图标' : 'Large Icons',
      checked: curSize == DesktopIconsSizePreset.large,
      onSelected: () => setKitDesktopIconsSize(DesktopIconsSizePreset.large),
    ),
    BarMenuItem(
      label: zh ? '超大图标' : 'Extra Large Icons',
      checked: curSize == DesktopIconsSizePreset.extraLarge,
      onSelected: () =>
          setKitDesktopIconsSize(DesktopIconsSizePreset.extraLarge),
    ),
    const BarMenuSeparator(),
    BarMenuItem(
      label: zh ? '对齐网格' : 'Snap to Grid',
      checked: snapToGrid,
      onSelected: () => setKitDesktopIconsSnapToGrid(!snapToGrid),
    ),
    BarMenuItem(
      label: zh ? '自动排列图标' : 'Auto Arrange Icons',
      checked: autoArrange,
      onSelected: () {
        setKitDesktopIconsAutoArrange(!autoArrange);
        if (!autoArrange) clearDesktopIconPositionsForLayout(layoutKey);
      },
    ),
    BarMenuItem(
      label: zh ? '显示隐藏文件' : 'Show Hidden Files',
      checked: showHidden,
      onSelected: () => setKitDesktopIconsShowHidden(!showHidden),
    ),
    const BarMenuSeparator(),
    BarMenuItem(
      label: zh ? '标签在右侧' : 'Label on Right',
      checked: labelRight,
      onSelected: () => setKitDesktopIconsLabelPosition(
        labelRight ? DesktopLabelPosition.bottom : DesktopLabelPosition.right,
      ),
    ),
    BarMenuItem(
      label: zh ? '显示项目简介' : 'Show Item Info',
      checked: showItemInfo,
      onSelected: () => setKitDesktopIconsShowItemInfo(!showItemInfo),
    ),
  ];

  final showNewFiles = isDesktopMenuItemEnabled(DesktopMenuOption.newFiles);
  final showTerminal = isDesktopMenuItemEnabled(
    DesktopMenuOption.openInTerminal,
  );
  final showFiles = isDesktopMenuItemEnabled(DesktopMenuOption.showInFiles);
  final showMacStacks = isMac || useStacks;

  return _cleanSeparators(<BarMenuEntry>[
    if (isTaskbar)
      BarMenuItem(
        label: zh ? '新建' : 'New',
        icon: Icons.add_circle_outline_rounded,
        submenu: <BarMenuEntry>[
          BarMenuItem(
            label: zh ? '文件夹' : 'Folder',
            icon: Icons.create_new_folder_outlined,
            onSelected: onNewFolder,
          ),
          if (showNewFiles) ...<BarMenuEntry>[
            BarMenuItem(
              label: zh ? '文本文档 (.txt)' : 'Text Document (.txt)',
              icon: Icons.note_add_outlined,
              onSelected: onNewTextFile,
            ),
            BarMenuItem(
              label: zh ? 'Markdown 笔记 (.md)' : 'Markdown Note (.md)',
              icon: Icons.edit_note_rounded,
              onSelected: onNewMarkdownFile,
            ),
          ],
        ],
      )
    else ...<BarMenuEntry>[
      BarMenuItem(
        label: zh ? '新建文件夹' : 'New Folder',
        icon: showRowIcons ? Icons.create_new_folder_outlined : null,
        onSelected: onNewFolder,
      ),
      if (showNewFiles)
        BarMenuItem(
          label: zh ? '新建文件' : 'New File',
          icon: showRowIcons ? Icons.note_add_outlined : null,
          submenu: <BarMenuEntry>[
            BarMenuItem(
              label: zh ? '文本文档 (.txt)' : 'Text Document (.txt)',
              icon: Icons.description_outlined,
              onSelected: onNewTextFile,
            ),
            BarMenuItem(
              label: zh ? 'Markdown 笔记 (.md)' : 'Markdown Note (.md)',
              icon: Icons.edit_note_rounded,
              onSelected: onNewMarkdownFile,
            ),
          ],
        ),
    ],
    BarMenuItem(
      label: zh ? '粘贴' : 'Paste',
      icon: showRowIcons ? Icons.content_paste_rounded : null,
      onSelected: () => unawaited(_pasteWithToast(zh: zh)),
    ),
    if (shellDesktopUndoStack.canUndo)
      BarMenuItem(
        label: shellDesktopUndoStack.peekLabel(zh: zh) ?? (zh ? '撤销' : 'Undo'),
        icon: showRowIcons ? Icons.undo_rounded : null,
        onSelected: () => unawaited(_undoWithToast(zh: zh)),
      ),
    const BarMenuSeparator(),
    if (showMacStacks && !isTaskbar && !isOmarchy) ...<BarMenuEntry>[
      BarMenuItem(
        label: zh ? '使用叠放' : 'Use Stacks',
        checked: useStacks,
        onSelected: () => setKitDesktopIconsUseStacks(!useStacks),
      ),
      if (useStacks)
        BarMenuItem(
          label: zh ? '将叠放分组方式' : 'Group Stacks By',
          submenu: _buildStackGroupSubmenu(
            kitDesktopIconsStackGroupBy.value,
            zh,
          ),
        ),
    ],
    BarMenuItem(
      label: zh ? '查看' : 'View',
      icon: showRowIcons ? Icons.grid_view_rounded : null,
      submenu: viewSubmenu,
    ),
    BarMenuItem(
      label: zh ? '排序方式' : 'Sort By',
      icon: showRowIcons ? Icons.sort_rounded : null,
      submenu: sortSubmenu,
    ),
    if (!isTaskbar && !isOmarchy)
      BarMenuItem(
        label: zh ? '整理图标' : 'Clean Up',
        icon: showRowIcons ? Icons.auto_awesome_mosaic_outlined : null,
        onSelected: () => clearDesktopIconPositionsForLayout(layoutKey),
        alternate: BarMenuItem(
          label: zh ? '按名称整理' : 'Clean Up by Name',
          icon: showRowIcons ? Icons.sort_by_alpha_rounded : null,
          onSelected: () {
            setKitDesktopIconsSort(DesktopIconsSortBy.name, ascending: true);
            clearDesktopIconPositionsForLayout(layoutKey);
          },
        ),
      ),
    const BarMenuSeparator(),
    if (showTerminal)
      BarMenuItem(
        label: zh ? '在终端中打开' : 'Open in Terminal',
        icon: Icons.terminal_rounded,
        onSelected: () => unawaited(shellDesktopFilesService.openInTerminal()),
      ),
    if (showFiles)
      BarMenuItem(
        label: zh ? '在文件管理器中打开桌面' : 'Open Desktop in Files',
        icon: Icons.folder_open_rounded,
        onSelected: () => unawaited(
          shellDesktopFilesService.showInFileManager(const <String>[]),
        ),
      ),
    BarMenuItem(
      label: zh ? '刷新' : 'Refresh',
      icon: Icons.refresh_rounded,
      onSelected: () => unawaited(shellDesktopFilesService.refresh()),
    ),
    const BarMenuSeparator(),
    BarMenuItem(
      label: isMac
          ? (zh ? '查看显示选项...' : 'Show View Options...')
          : (zh ? '桌面图标设置...' : 'Desktop Icons Settings...'),
      icon: Icons.tune_rounded,
      onSelected: () => showKitSettings(
        ref: ref,
        page: 'shell.displays_windows',
        tab: 'desktop_icons',
        focusId: 'desktop_icons.section',
      ),
    ),
  ]);
}

// ── Item menu ─────────────────────────────────────────────────────────────────

List<BarMenuEntry> _buildItemEntries({
  required WidgetRef ref,
  required DesktopFileItem item,
  required List<DesktopFileItem> targets,
  required DesktopIconsPresetPolicy policy,
  required bool zh,
  required _DesktopMenuExtraState extra,
  required void Function(List<DesktopFileItem> items) onOpen,
  required void Function(DesktopFileItem item) onQuickLook,
  required void Function(DesktopFileItem item) onRename,
  required VoidCallback onTrash,
  void Function(List<String> paths)? onNewFolderWithSelection,
  void Function(String createdPath)? onSelectCreatedPath,
}) {
  final realTargets = targets.where((t) => !t.isVirtual).toList();
  final realPaths = <String>[
    for (final t in realTargets)
      if (t.path.startsWith('/')) t.path,
  ];

  final isMac = policy.usesMacMenuStyle;
  final isTaskbar = policy.usesRecycleBinTerminology;
  final isOmarchy = policy.usesOmarchyMenuStyle;
  final showRowIcons = !isMac;

  if (item.kind == DesktopItemKind.virtualTrash && targets.length == 1) {
    return <BarMenuEntry>[
      BarMenuItem(
        label: zh ? '打开' : 'Open',
        icon: showRowIcons ? Icons.folder_open_rounded : null,
        onSelected: () => onOpen(<DesktopFileItem>[item]),
      ),
      const BarMenuSeparator(),
      BarMenuItem(
        label: isTaskbar
            ? (zh ? '清空回收站' : 'Empty Recycle Bin')
            : (zh ? '清空废纸篓' : 'Empty Trash'),
        icon: Icons.delete_forever_outlined,
        tint: const Color(0xFFFF453A),
        enabled: shellDesktopFilesService.trashCount > 0,
        onSelected: () => unawaited(_emptyTrashWithToast(zh: zh)),
      ),
    ];
  }

  if (item.kind == DesktopItemKind.virtualVolume && targets.length == 1) {
    final drive = shellRemovableStorage.drives
        .where((d) => d.devicePath == item.devicePath)
        .firstOrNull;
    return <BarMenuEntry>[
      BarMenuItem(
        label: zh ? '打开卷' : 'Open Volume',
        icon: Icons.folder_open_rounded,
        onSelected: () => onOpen(<DesktopFileItem>[item]),
      ),
      if (item.path.startsWith('/'))
        BarMenuItem(
          label: zh ? '在终端中打开' : 'Open in Terminal',
          icon: Icons.terminal_rounded,
          onSelected: () =>
              unawaited(shellDesktopFilesService.openInTerminal(item.path)),
        ),
      if (drive != null) ...<BarMenuEntry>[
        const BarMenuSeparator(),
        BarMenuItem(
          label: zh ? '安全弹出' : 'Eject Safely',
          icon: Icons.eject_rounded,
          onSelected: () => unawaited(() async {
            final res = await shellRemovableStorage.safeEject(drive);
            shellToastStore.show(
              title: res.ok
                  ? (zh ? '已安全弹出 ${drive.displayName}' : 'Ejected ${drive.displayName}')
                  : (zh ? '弹出失败' : 'Eject Failed'),
              body: res.ok ? '' : res.message,
              icon: res.ok ? 'eject' : 'warning',
              tone: res.ok ? 'neutral' : 'error',
            );
          }()),
        ),
      ],
    ];
  }

  final archiveExt = realTargets.length == 1 && item.kind == DesktopItemKind.file
      ? archiveExtensionOf(item.name)
      : null;
  final canCompress =
      realTargets.isNotEmpty &&
      isDesktopMenuItemEnabled(DesktopMenuOption.compress);
  final canDuplicate =
      realTargets.isNotEmpty &&
      isDesktopMenuItemEnabled(DesktopMenuOption.duplicate);
  final canAlias =
      realTargets.length == 1 &&
      !item.isVirtual &&
      isDesktopMenuItemEnabled(DesktopMenuOption.alias);
  final canQuickLook =
      realTargets.length == 1 &&
      !item.isVirtual &&
      !isTaskbar &&
      !isOmarchy &&
      isDesktopMenuItemEnabled(DesktopMenuOption.quickLook);
  final showCut = isDesktopMenuItemEnabled(DesktopMenuOption.cut);
  final showCopyPath = isDesktopMenuItemEnabled(DesktopMenuOption.copyPath);
  final showTerminal = isDesktopMenuItemEnabled(
    DesktopMenuOption.openInTerminal,
  );
  final showFiles = isDesktopMenuItemEnabled(DesktopMenuOption.showInFiles);
  final showShare = isDesktopMenuItemEnabled(DesktopMenuOption.share);
  final showTags =
      isDesktopMenuItemEnabled(DesktopMenuOption.tags) && !isTaskbar && !isOmarchy;
  final showInlineTagSwatches = showTags && isMac;
  final singleItem = realTargets.length == 1 ? item : null;

  final String aliasLabel = isMac
      ? (zh ? '制作替身' : 'Make Alias')
      : isTaskbar
      ? (zh ? '创建快捷方式' : 'Create Shortcut')
      : isOmarchy
      ? (zh ? '创建软链接' : 'Create Symlink')
      : (zh ? '创建链接' : 'Create Link');

  final String compressLabel = isTaskbar
      ? (zh ? '压缩为 ZIP 文件' : 'Compress to ZIP file')
      : isOmarchy
      ? (zh ? '归档为 ZIP' : 'Archive as ZIP')
      : (realTargets.length == 1
            ? (zh
                  ? '压缩“${item.displayName}”'
                  : 'Compress "${item.displayName}"')
            : (zh
                  ? '压缩 ${realTargets.length} 个项目'
                  : 'Compress ${realTargets.length} Items'));

  final String trashLabel = isMac
      ? (zh ? '移到废纸篓' : 'Move to Trash')
      : isTaskbar
      ? (zh ? '删除' : 'Delete')
      : (zh ? '移到回收站' : 'Move to Trash');

  final canSetWallpaper =
      singleItem != null &&
      !singleItem.isDirectory &&
      isDragImagePath(singleItem.path);

  return _cleanSeparators(<BarMenuEntry>[
    // 0. New Folder with Selection (macOS Finder signature multi-select action).
    if (realPaths.length >= 2 && onNewFolderWithSelection != null) ...<BarMenuEntry>[
      BarMenuItem(
        label: zh
            ? '用所选项目新建文件夹 (${realPaths.length} 个项目)'
            : 'New Folder with Selection (${realPaths.length} Items)',
        icon: showRowIcons ? Icons.create_new_folder_outlined : null,
        onSelected: () => onNewFolderWithSelection(realPaths),
      ),
      const BarMenuSeparator(),
    ],
    // 1. Run (executables/scripts) / Open / Open With
    if (singleItem != null &&
        shellDesktopFilesService.isRunnableScriptOrBinary(singleItem))
      BarMenuItem(
        label: zh ? '运行' : 'Run',
        icon: showRowIcons ? Icons.play_arrow_rounded : null,
        onSelected: () =>
            unawaited(shellDesktopFilesService.runExecutableItem(singleItem)),
      ),
    BarMenuItem(
      label: zh ? '打开' : 'Open',
      icon: showRowIcons ? Icons.folder_open_rounded : null,
      onSelected: () => onOpen(targets),
    ),
    ...extra.openWith,
    // 2. Trash, alone in its own group with neutral ink icon (Alt = Delete Immediately).
    if (realTargets.isNotEmpty) ...<BarMenuEntry>[
      const BarMenuSeparator(),
      BarMenuItem(
        label: trashLabel,
        icon: Icons.delete_outline_rounded,
        onSelected: onTrash,
        alternate: BarMenuItem(
          label: zh ? '立即删除...' : 'Delete Immediately...',
          icon: Icons.delete_forever_rounded,
          tint: const Color(0xFFFF453A),
          onSelected: () => showDesktopDeleteImmediatelyDialog(
            ref: ref,
            targets: realTargets,
            zh: zh,
          ),
        ),
      ),
    ],
    // 3. Core file actions: icon-free flush-left on macOS Finder; aligned icon
    //    gutter on Windows/Material/Capsule/Omarchy presets.
    if (realTargets.isNotEmpty) ...<BarMenuEntry>[
      const BarMenuSeparator(),
      BarMenuItem(
        label: isMac
            ? (zh ? '显示简介' : 'Get Info')
            : (zh ? '属性' : 'Properties'),
        icon: showRowIcons ? Icons.info_outline_rounded : null,
        onSelected: () {
          if (singleItem != null && !singleItem.isVirtual) {
            showDesktopGetInfoDialog(
              ref: ref,
              item: singleItem,
              zh: zh,
              onRename: singleItem.canRename ? () => onRename(singleItem) : null,
            );
          } else {
            showDesktopMultiGetInfoDialog(
              ref: ref,
              items: realTargets,
              zh: zh,
            );
          }
        },
      ),
      if (canSetWallpaper)
        BarMenuItem(
          label: zh ? '设为壁纸' : 'Set as Wallpaper',
          icon: showRowIcons ? Icons.wallpaper_rounded : null,
          onSelected: () => _setWallpaperFromDesktopFile(
            ref: ref,
            path: singleItem.path,
            zh: zh,
          ),
        ),
      if (singleItem != null && singleItem.canRename)
        BarMenuItem(
          label: isMac ? (zh ? '重新命名' : 'Rename') : (zh ? '重命名' : 'Rename'),
          icon: showRowIcons ? Icons.drive_file_rename_outline_rounded : null,
          onSelected: () => onRename(singleItem),
        ),
      if (canCompress)
        BarMenuItem(
          label: compressLabel,
          icon: showRowIcons ? Icons.folder_zip_outlined : null,
          onSelected: () => unawaited(
            _compressWithToast(
              realPaths,
              zh: zh,
              onCreated: onSelectCreatedPath,
            ),
          ),
        ),
      if (canCompress && archiveExt != null && singleItem != null)
        BarMenuItem(
          label: zh ? '解压到此处' : 'Extract Here',
          icon: showRowIcons ? Icons.unarchive_outlined : null,
          onSelected: () => unawaited(
            _extractWithToast(
              singleItem.path,
              zh: zh,
              onCreated: onSelectCreatedPath,
            ),
          ),
        ),
      if (canDuplicate)
        BarMenuItem(
          label: isMac ? (zh ? '制作副本' : 'Duplicate') : (zh ? '创建副本' : 'Duplicate'),
          icon: showRowIcons ? Icons.control_point_duplicate_rounded : null,
          onSelected: () => unawaited(
            shellDesktopFilesService.duplicateItems(realPaths),
          ),
        ),
      if (canAlias && singleItem != null)
        BarMenuItem(
          label: aliasLabel,
          icon: showRowIcons ? Icons.shortcut_rounded : null,
          onSelected: () => unawaited(
            _aliasWithToast(
              singleItem.path,
              zh: zh,
              onCreated: onSelectCreatedPath,
            ),
          ),
        ),
      if (canQuickLook && singleItem != null)
        BarMenuItem(
          label: zh ? '快速查看' : 'Quick Look',
          icon: showRowIcons ? Icons.visibility_outlined : null,
          onSelected: () => onQuickLook(singleItem),
        ),
      BarMenuItem(
        label: zh ? '复制' : 'Copy',
        icon: showRowIcons ? Icons.content_copy_rounded : null,
        onSelected: () => unawaited(
          shellDesktopFilesService.copyItemsToClipboard(realPaths, cut: false),
        ),
        alternate: BarMenuItem(
          label: zh ? '复制路径' : 'Copy Path',
          icon: showRowIcons ? Icons.link_rounded : null,
          onSelected: () => unawaited(_copyPathsWithToast(realPaths, zh: zh)),
        ),
      ),
      if (showCut)
        BarMenuItem(
          label: zh ? '剪切' : 'Cut',
          icon: showRowIcons ? Icons.content_cut_rounded : null,
          onSelected: () => unawaited(
            shellDesktopFilesService.copyItemsToClipboard(realPaths, cut: true),
          ),
        ),
    ],
    // 4. Optional Linux location & path actions.
    if (realTargets.isNotEmpty || item.kind == DesktopItemKind.virtualHome) ...<BarMenuEntry>[
      const BarMenuSeparator(),
      if (showTerminal &&
          ((singleItem != null &&
                  singleItem.isDirectory &&
                  singleItem.path.startsWith('/')) ||
              (item.kind == DesktopItemKind.virtualHome &&
                  item.path.startsWith('/'))))
        BarMenuItem(
          label: zh ? '在终端中打开' : 'Open in Terminal',
          icon: Icons.terminal_rounded,
          onSelected: () => unawaited(
            shellDesktopFilesService.openInTerminal(
              singleItem?.path ?? item.path,
            ),
          ),
        ),
      if (showFiles && realPaths.isNotEmpty)
        BarMenuItem(
          label: zh ? '在文件管理器中显示' : 'Show in File Manager',
          icon: Icons.folder_open_rounded,
          onSelected: () => unawaited(
            shellDesktopFilesService.showInFileManager(realPaths),
          ),
        ),
      if (showCopyPath && realPaths.isNotEmpty)
        BarMenuItem(
          label: zh ? '复制路径' : 'Copy Path',
          icon: Icons.link_rounded,
          onSelected: () => unawaited(_copyPathsWithToast(realPaths, zh: zh)),
        ),
    ],
    // 5. Share, then separator + tags (7-dot quick bar on macOS; clean row on others).
    if (realPaths.isNotEmpty && showShare && extra.share.isNotEmpty) ...<BarMenuEntry>[
      const BarMenuSeparator(),
      ...extra.share,
    ],
    if (realPaths.isNotEmpty && showTags) ...<BarMenuEntry>[
      const BarMenuSeparator(),
      if (showInlineTagSwatches) _buildInlineTagRow(realTargets, realPaths, zh),
      BarMenuItem(
        label: zh ? '标签...' : 'Tags...',
        icon: Icons.sell_outlined,
        onSelected: () => showDesktopTagsDialog(
          ref: ref,
          targets: realTargets,
          zh: zh,
        ),
      ),
    ],
    // 6. Desktop actions and file-manager scripts close the menu.
    if (extra.actions.isNotEmpty) ...<BarMenuEntry>[
      const BarMenuSeparator(),
      ...extra.actions,
    ],
    if (extra.scripts.isNotEmpty) ...<BarMenuEntry>[
      const BarMenuSeparator(),
      ...extra.scripts,
    ],
    // 7. Allow launching + paste into folder for the desktop-entry/folder case.
    if (singleItem != null &&
        singleItem.kind == DesktopItemKind.desktopEntry &&
        !singleItem.isExecutable &&
        singleItem.desktopUrl.isEmpty) ...<BarMenuEntry>[
      const BarMenuSeparator(),
      BarMenuItem(
        label: zh ? '允许启动' : 'Allow Launching',
        icon: Icons.verified_user_outlined,
        onSelected: () =>
            unawaited(shellDesktopFilesService.allowLaunching(singleItem)),
      ),
    ],
    if (singleItem != null &&
        singleItem.isDirectory &&
        shellDesktopFilesService.hasInternalClipboard) ...<BarMenuEntry>[
      BarMenuItem(
        label: zh ? '粘贴到文件夹' : 'Paste into Folder',
        icon: Icons.content_paste_go_rounded,
        onSelected: () => unawaited(
          _pasteWithToast(zh: zh, targetDirPath: singleItem.path),
        ),
      ),
    ],
  ]);
}

/// Drops leading, trailing, and consecutive duplicate separators so any
/// user-customized subset of menu items always renders cleanly.
List<BarMenuEntry> _cleanSeparators(List<BarMenuEntry> raw) {
  final out = <BarMenuEntry>[];
  for (final entry in raw) {
    if (entry is BarMenuSeparator) {
      if (out.isEmpty || out.last is BarMenuSeparator) continue;
    }
    out.add(entry);
  }
  while (out.isNotEmpty && out.last is BarMenuSeparator) {
    out.removeLast();
  }
  return out;
}

/// Inline horizontal 7-color tag swatch row matching macOS Finder's context menu.
BarMenuTagRow _buildInlineTagRow(
  List<DesktopFileItem> targets,
  List<String> paths,
  bool zh,
) {
  return BarMenuTagRow(
    swatches: <BarMenuTagSwatch>[
      for (final tag in kDesktopTags)
        () {
          final active =
              targets.isNotEmpty &&
              targets.every((t) => t.tags.contains(tag.id));
          final name = tag.label(zh: zh);
          return BarMenuTagSwatch(
            id: tag.id,
            color: Color(tag.colorArgb),
            active: active,
            hoverLabel: active
                ? (zh ? '移除 $name' : 'Remove $name')
                : name,
          );
        }(),
    ],
    onSelect: (id) {
      final tag = desktopTagById(id);
      if (tag != null) {
        unawaited(_toggleTagWithToast(paths, tag, zh: zh));
      }
    },
  );
}

// ── Toasts ────────────────────────────────────────────────────────────────────

Future<void> _undoWithToast({required bool zh}) async {
  final res = await shellDesktopUndoStack.undoLast();
  if (res.ok) {
    await shellDesktopFilesService.refresh();
    shellToastStore.show(
      title: res.entry?.label(zh: zh) ?? (zh ? '已撤销' : 'Undone'),
      body: '',
      icon: 'undo',
    );
    return;
  }
  shellToastStore.show(
    title: zh ? '无法撤销' : 'Nothing to Undo',
    body: res.error ?? '',
    icon: 'warning',
    tone: 'error',
  );
}

void _setWallpaperFromDesktopFile({
  required WidgetRef ref,
  required String path,
  required bool zh,
}) {
  final resource = WallpaperResource.file(path);
  final fileName =
      path.split('/').where((s) => s.isNotEmpty).lastOrNull ?? 'wallpaper';
  final candidate = WallpaperCandidate(
    id: resource.path,
    providerId: 'local',
    label: fileName,
    previewUri: Uri.file(resource.path),
    width: 0,
    height: 0,
    resource: resource,
  );
  ref.read(wallpaperControllerProvider.notifier).commitCandidate(
    candidate,
    resource,
    revealOriginFraction: const Offset(0.5, 0.5),
  );
  shellToastStore.show(
    title: zh ? '已设为桌面壁纸' : 'Wallpaper Updated',
    body: fileName,
    icon: 'photo',
  );
}

Future<void> _compressWithToast(
  List<String> paths, {
  required bool zh,
  void Function(String createdPath)? onCreated,
}) async {
  final res = await compressPathsToZip(paths, zh: zh);
  if (res.ok) {
    await shellDesktopFilesService.refresh();
    if (res.path != null) onCreated?.call(res.path!);
    shellToastStore.show(
      title: zh ? '已压缩' : 'Compressed',
      body: res.path?.split('/').last ?? '',
      icon: 'folder',
    );
    return;
  }
  shellToastStore.show(
    title: zh ? '压缩失败' : 'Compress Failed',
    body: res.error ?? '',
    icon: 'warning',
    tone: 'error',
  );
}

Future<void> _extractWithToast(
  String path, {
  required bool zh,
  void Function(String createdPath)? onCreated,
}) async {
  final res = await extractArchive(path);
  if (res.ok) {
    await shellDesktopFilesService.refresh();
    if (res.path != null) onCreated?.call(res.path!);
    shellToastStore.show(
      title: zh ? '已解压' : 'Extracted',
      body: res.path?.split('/').last ?? '',
      icon: 'folder',
    );
    return;
  }
  shellToastStore.show(
    title: zh ? '解压失败' : 'Extract Failed',
    body: res.error ?? '',
    icon: 'warning',
    tone: 'error',
  );
}

Future<void> _aliasWithToast(
  String path, {
  required bool zh,
  void Function(String createdPath)? onCreated,
}) async {
  final res = await makeAlias(path, zh: zh);
  if (res.ok) {
    await shellDesktopFilesService.refresh();
    if (res.path != null) onCreated?.call(res.path!);
    shellToastStore.show(
      title: zh ? '已制作替身' : 'Alias Created',
      body: res.path?.split('/').last ?? '',
      icon: 'bell',
    );
    return;
  }
  shellToastStore.show(
    title: zh ? '制作替身失败' : 'Alias Failed',
    body: res.error ?? '',
    icon: 'warning',
    tone: 'error',
  );
}

Future<void> _toggleTagWithToast(
  List<String> paths,
  DesktopTag tag, {
  required bool zh,
}) async {
  // Toggle: if every target already has the tag, remove it.
  var allHave = true;
  for (final p in paths) {
    final tags = await readDesktopTags(p);
    if (!tags.contains(tag.id)) {
      allHave = false;
      break;
    }
  }
  final res = await toggleDesktopTag(paths, tag.id, enabled: !allHave);
  if (!res.ok) {
    shellToastStore.show(
      title: zh ? '标签设置失败' : 'Tag Failed',
      body: res.error ?? '',
      icon: 'warning',
      tone: 'error',
    );
    return;
  }
  // Rescan so the corner dots update without waiting for the file watcher.
  await shellDesktopFilesService.refresh();
  shellToastStore.show(
    title: allHave
        ? (zh ? '已移除标签 ${tag.label(zh: zh)}' : 'Removed ${tag.label(zh: zh)}')
        : (zh ? '已添加标签 ${tag.label(zh: zh)}' : 'Tagged ${tag.label(zh: zh)}'),
    body: '',
    icon: 'bell',
  );
}

Future<void> _copyPathsWithToast(List<String> paths, {required bool zh}) async {
  final ok = await shellDesktopFilesService.copyPathsAsText(paths);
  if (ok) {
    shellToastStore.show(
      title: zh
          ? (paths.length == 1 ? '已复制文件路径' : '已复制 ${paths.length} 个文件路径')
          : (paths.length == 1 ? 'Path Copied' : 'Copied ${paths.length} Paths'),
      body: paths.length == 1 ? paths.first : '',
      icon: 'clipboard',
    );
  }
}

Future<void> _pasteWithToast({
  required bool zh,
  String? targetDirPath,
}) async {
  final res = await shellDesktopFilesService.pasteIntoDirectory(
    targetDirPath: targetDirPath,
  );
  if (!res.ok) {
    shellToastStore.show(
      title: zh ? '剪贴板中没有可粘贴的文件' : 'No files to paste',
      body: res.error ?? '',
      icon: 'clipboard',
    );
  }
}

Future<void> _emptyTrashWithToast({required bool zh}) async {
  final res = await shellDesktopFilesService.emptyTrash();
  shellToastStore.show(
    title: res.ok
        ? (zh ? '已清空废纸篓' : 'Trash Emptied')
        : (zh ? '清空废纸篓失败' : 'Failed to Empty Trash'),
    body: res.ok ? '' : (res.error ?? ''),
    icon: res.ok ? 'trash' : 'warning',
    tone: res.ok ? 'neutral' : 'error',
  );
}
