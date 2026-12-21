/// Shell-native Liquid Glass "Get Info" inspector and "Delete Immediately"
/// confirmation dialog for Desktop Icons, modeled after macOS Finder.
library;

import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_layer.dart'
    show closeKitDialog, isKitDialogOpen, showKitDialog;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/rendering.dart' show AppIconImage;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/desktop_file_actions.dart';
import 'package:denial_services/desktop_files_service.dart';
import 'package:denial_services/desktop_open_with.dart';
import 'package:denial_services/mime_icon_resolver.dart';
import 'package:material_ui/material_ui.dart'
    show Colors, Icons, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

import '../surface/shell_toast_host.dart' show shellToastStore;
import 'desktop_icons_prefs.dart'
    show desktopDialogRadiusForPreset, migrateDesktopIconPositionId;
import 'desktop_open_with_dialog.dart';
import 'desktop_tags_dialog.dart';

const String kDesktopGetInfoDialogKey = 'denial_shell.desktop_get_info';
const String kDesktopDeleteConfirmKey = 'denial_shell.desktop_delete_confirm';

/// Opens the native Liquid Glass "Get Info" inspector for [item].
void showDesktopGetInfoDialog({
  required WidgetRef ref,
  required DesktopFileItem item,
  required bool zh,
  VoidCallback? onRename,
}) {
  if (isKitDialogOpen(kDesktopGetInfoDialogKey)) {
    closeKitDialog(kDesktopGetInfoDialogKey);
  }
  showKitDialog(
    ref: ref,
    keyName: kDesktopGetInfoDialogKey,
    debugLabel: 'denial_shell.desktop.get_info',
    width: 390,
    radius: desktopDialogRadiusForPreset(kitPreset.value, base: 20),
    closeOpenPanel: true,
    builder: (context, close) => _DesktopGetInfoCard(
      ref: ref,
      item: item,
      zh: zh,
      onClose: close,
      onRename: onRename,
    ),
  );
}

/// Opens a multi-item summary inspector ("Get Info / Properties") for [items]
/// with combined size calculation, batch tag editing, and batch lock toggle.
void showDesktopMultiGetInfoDialog({
  required WidgetRef ref,
  required List<DesktopFileItem> items,
  required bool zh,
}) {
  final real = <DesktopFileItem>[
    for (final it in items)
      if (!it.isVirtual && it.path.startsWith('/')) it,
  ];
  if (real.isEmpty) return;
  if (real.length == 1) {
    showDesktopGetInfoDialog(ref: ref, item: real.first, zh: zh);
    return;
  }
  if (isKitDialogOpen(kDesktopGetInfoDialogKey)) {
    closeKitDialog(kDesktopGetInfoDialogKey);
  }
  showKitDialog(
    ref: ref,
    keyName: kDesktopGetInfoDialogKey,
    debugLabel: 'denial_shell.desktop.multi_get_info',
    width: 390,
    radius: desktopDialogRadiusForPreset(kitPreset.value, base: 20),
    closeOpenPanel: true,
    builder: (context, close) => _DesktopMultiGetInfoCard(
      ref: ref,
      items: real,
      zh: zh,
      onClose: close,
    ),
  );
}

/// Opens a compact confirmation dialog before permanently deleting [targets].
void showDesktopDeleteImmediatelyDialog({
  required WidgetRef ref,
  required List<DesktopFileItem> targets,
  required bool zh,
}) {
  final realPaths = <String>[
    for (final t in targets)
      if (!t.isVirtual && t.path.startsWith('/')) t.path,
  ];
  if (realPaths.isEmpty) return;
  if (isKitDialogOpen(kDesktopDeleteConfirmKey)) {
    closeKitDialog(kDesktopDeleteConfirmKey);
  }
  final label = targets.length == 1
      ? targets.first.displayName
      : (zh ? '${targets.length} 个项目' : '${targets.length} items');
  showKitDialog(
    ref: ref,
    keyName: kDesktopDeleteConfirmKey,
    debugLabel: 'denial_shell.desktop.delete_confirm',
    width: 340,
    radius: desktopDialogRadiusForPreset(kitPreset.value, base: 18),
    closeOpenPanel: true,
    builder: (context, close) => _DeleteConfirmCard(
      label: label,
      zh: zh,
      onCancel: close,
      onConfirm: () {
        close();
        unawaited(_performPermanentDelete(realPaths, zh: zh));
      },
    ),
  );
}

Future<void> _performPermanentDelete(
  List<String> paths, {
  required bool zh,
}) async {
  final res = await deletePathsPermanently(paths);
  if (res.ok) {
    await shellDesktopFilesService.refresh();
    shellToastStore.show(
      title: zh ? '已永久删除' : 'Deleted Permanently',
      body: paths.length == 1 ? paths.first.split('/').last : '',
      icon: 'trash',
    );
    return;
  }
  shellToastStore.show(
    title: zh ? '删除失败' : 'Delete Failed',
    body: res.error ?? '',
    icon: 'warning',
    tone: 'error',
  );
}

class _DesktopGetInfoCard extends StatefulWidget {
  const _DesktopGetInfoCard({
    required this.ref,
    required this.item,
    required this.zh,
    required this.onClose,
    this.onRename,
  });

  final WidgetRef ref;
  final DesktopFileItem item;
  final bool zh;
  final VoidCallback onClose;
  final VoidCallback? onRename;

  @override
  State<_DesktopGetInfoCard> createState() => _DesktopGetInfoCardState();
}

class _DesktopGetInfoCardState extends State<_DesktopGetInfoCard> {
  late DesktopFileItem _item;
  DesktopItemInspection? _inspection;
  String? _mime;
  DesktopAppEntry? _defaultApp;
  bool _executable = false;
  bool _readOnly = false;
  bool _editingName = false;
  TextEditingController? _nameCtrl;
  FocusNode? _nameFocus;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
    _executable = _item.isExecutable;
    unawaited(_loadDetails());
  }

  @override
  void dispose() {
    _nameCtrl?.dispose();
    _nameFocus?.dispose();
    super.dispose();
  }

  Future<void> _loadDetails() async {
    final item = _item;
    final details = item.path.startsWith('/')
        ? await inspectDesktopItemDetails(item.path)
        : null;
    String? mime;
    DesktopAppEntry? defaultApp;
    if (!item.isVirtual && item.kind != DesktopItemKind.desktopEntry) {
      mime = item.isDirectory
          ? 'inode/directory'
          : await detectMimeTypeForPath(
              item.path,
              cachedMime: MimeIconResolver.mimeTypeForPathCached(item.path),
            );
      if (mime != null && mime.isNotEmpty) {
        await shellDesktopAppIndex.ensureLoaded();
        final assoc = mimeappsAssociationsForMime(mime);
        if (assoc.defaultId != null) {
          defaultApp = shellDesktopAppIndex.byDesktopId(assoc.defaultId!);
        }
        defaultApp ??= shellDesktopAppIndex
            .appsForMime(
              mime,
              defaultDesktopId: assoc.defaultId,
              addedDesktopIds: assoc.added,
              removedDesktopIds: assoc.removed,
            )
            .firstOrNull;
      }
    }
    if (!mounted) return;
    setState(() {
      _inspection = details;
      _mime = mime;
      _defaultApp = defaultApp;
      if (details != null) {
        _executable = (details.mode & 0x49) != 0;
        _readOnly = (details.mode & 0x92) == 0;
      }
    });
  }

  void _startEditName() {
    if (!_item.canRename) return;
    _nameCtrl?.dispose();
    _nameFocus?.dispose();
    final ctrl = TextEditingController(text: _item.name);
    final dot = _item.isDirectory ? -1 : _item.name.lastIndexOf('.');
    ctrl.selection = TextSelection(
      baseOffset: 0,
      extentOffset: dot > 0 ? dot : _item.name.length,
    );
    final focus = FocusNode(debugLabel: 'get_info_rename');
    setState(() {
      _editingName = true;
      _nameCtrl = ctrl;
      _nameFocus = focus;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _nameFocus == focus) focus.requestFocus();
    });
  }

  void _cancelEditName() {
    if (!_editingName) return;
    setState(() => _editingName = false);
  }

  Future<void> _commitEditName(String raw) async {
    final trimmed = raw.trim();
    if (!_editingName) return;
    setState(() => _editingName = false);
    if (trimmed.isEmpty || trimmed == _item.name) return;
    final res = await shellDesktopFilesService.renameItem(_item, trimmed);
    if (!mounted) return;
    if (res.ok) {
      final newId = 'file:$trimmed';
      migrateDesktopIconPositionId(_item.id, newId);
      await shellDesktopFilesService.refresh();
      if (!mounted) return;
      final updated = shellDesktopFilesService.items
          .where((it) => it.id == newId || it.name == trimmed)
          .firstOrNull;
      if (updated != null) {
        setState(() => _item = updated);
        unawaited(_loadDetails());
      }
    } else {
      shellToastStore.show(
        title: widget.zh ? '重命名失败' : 'Rename Failed',
        body: res.error ?? '',
        icon: 'warning',
        tone: 'error',
      );
    }
  }

  Future<void> _toggleExecutable() async {
    final next = !_executable;
    final res = await setDesktopItemExecutable(
      _item.path,
      executable: next,
    );
    if (!mounted) return;
    if (res.ok) {
      setState(() => _executable = next);
      unawaited(shellDesktopFilesService.refresh());
      unawaited(_loadDetails());
    }
  }

  Future<void> _toggleReadOnly() async {
    final next = !_readOnly;
    final res = await setDesktopItemReadOnly(
      _item.path,
      readOnly: next,
    );
    if (!mounted) return;
    if (res.ok) {
      setState(() => _readOnly = next);
      unawaited(shellDesktopFilesService.refresh());
      unawaited(_loadDetails());
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final zh = widget.zh;
    final theme = ShellTheme.of(context);
    final accent = KitStyle.of(context).accent(theme);
    final isDark = theme.brightness == Brightness.dark;
    final fg = isDark ? Colors.white : const Color(0xFF141821);
    final muted = isDark ? const Color(0x99FFFFFF) : const Color(0x8C141821);
    final border = isDark ? const Color(0x22FFFFFF) : const Color(0x1E000000);

    return Focus(
      autofocus: true,
      onKeyEvent: (_, ev) {
        if (ev is KeyDownEvent &&
            ev.logicalKey == LogicalKeyboardKey.escape) {
          if (_editingName) {
            _cancelEditName();
          } else {
            widget.onClose();
          }
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _buildHeader(zh: zh, fg: fg, muted: muted),
              const SizedBox(height: 12),
              _divider(border),
              const SizedBox(height: 10),
              _buildGeneralSection(zh: zh, fg: fg, muted: muted),
              if (!item.isVirtual) ...<Widget>[
                const SizedBox(height: 10),
                _divider(border),
                const SizedBox(height: 10),
                _buildTagsSection(zh: zh, fg: fg, muted: muted, accent: accent, isDark: isDark),
              ],
              if (!item.isVirtual &&
                  item.kind != DesktopItemKind.desktopEntry) ...<Widget>[
                const SizedBox(height: 10),
                _divider(border),
                const SizedBox(height: 10),
                _buildOpenWithSection(
                  zh: zh,
                  fg: fg,
                  muted: muted,
                  accent: accent,
                  isDark: isDark,
                ),
              ],
              if (!item.isVirtual && _inspection != null) ...<Widget>[
                const SizedBox(height: 10),
                _divider(border),
                const SizedBox(height: 10),
                _buildPermissionsSection(
                  zh: zh,
                  fg: fg,
                  muted: muted,
                  accent: accent,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _divider(Color color) => SizedBox(height: 1, child: ColoredBox(color: color));

  Widget _buildHeader({
    required bool zh,
    required Color fg,
    required Color muted,
  }) {
    final item = _item;
    final style = KitStyle.of(context);
    final isDark = ShellTheme.of(context).brightness == Brightness.dark;
    final accent = style.accent(ShellTheme.of(context));
    final bytes = _inspection?.totalBytes ?? item.sizeBytes;
    final summary = item.isDirectory && _inspection != null
        ? (zh
              ? '${_formatBytes(bytes)} (${_inspection!.itemCount} 项)'
              : '${_formatBytes(bytes)} (${_inspection!.itemCount} items)')
        : _formatBytes(bytes);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        _InfoItemAvatar(item: item),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (_editingName && _nameCtrl != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0x28FFFFFF)
                        : const Color(0x12000000),
                    borderRadius: BorderRadius.circular(style.corner(7)),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.85),
                      width: 1.2,
                    ),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: TextField(
                      controller: _nameCtrl,
                      focusNode: _nameFocus,
                      style: TextStyle(
                        color: fg,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                      cursorColor: accent,
                      decoration: const InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                      ),
                      onSubmitted: (v) => unawaited(_commitEditName(v)),
                    ),
                  ),
                )
              else
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        item.displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: fg,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    if (item.canRename)
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: _startEditName,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Icon(
                              Icons.edit_outlined,
                              size: 14,
                              color: muted,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 3),
              Text(
                '${_kindLabel(item, zh)}  $summary',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: muted,
                  fontSize: 12,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: widget.onClose,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.close_rounded, size: 18, color: muted),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGeneralSection({
    required bool zh,
    required Color fg,
    required Color muted,
  }) {
    final item = _item;
    final parent = item.path.contains('/')
        ? item.path.substring(0, item.path.lastIndexOf('/'))
        : item.path;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _sectionTitle(zh ? '通用' : 'General', muted),
        const SizedBox(height: 6),
        _kvRow(zh ? '种类' : 'Kind', _kindLabel(item, zh), fg, muted),
        if (_mime != null && _mime!.isNotEmpty)
          _kvRow('MIME', _mime!, fg, muted),
        _kvRow(
          zh ? '位置' : 'Where',
          parent.isEmpty ? '/' : parent,
          fg,
          muted,
        ),
        if (_inspection?.symlinkTarget != null)
          _kvRow(
            zh ? '原身' : 'Original',
            _inspection!.symlinkTarget!,
            fg,
            muted,
          ),
        _kvRow(
          zh ? '修改时间' : 'Modified',
          _formatTime(item.modifiedMs),
          fg,
          muted,
        ),
      ],
    );
  }

  Widget _buildTagsSection({
    required bool zh,
    required Color fg,
    required Color muted,
    required Color accent,
    required bool isDark,
  }) {
    final tags = _item.tags;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(child: _sectionTitle(zh ? '标签' : 'Tags', muted)),
            _smallActionButton(
              label: zh ? '编辑标签...' : 'Edit Tags...',
              isDark: isDark,
              fg: fg,
              onTap: () {
                widget.onClose();
                showDesktopTagsDialog(
                  ref: widget.ref,
                  targets: <DesktopFileItem>[_item],
                  zh: zh,
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (tags.isEmpty)
          Text(
            zh ? '未分配标签' : 'No tags assigned',
            style: TextStyle(
              color: muted,
              fontSize: 12,
              decoration: TextDecoration.none,
            ),
          )
        else
          Wrap(
            spacing: 6,
            runSpacing: 5,
            children: <Widget>[
              for (final id in tags)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0x26FFFFFF)
                        : const Color(0x14000000),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: desktopTagById(id) != null
                              ? Color(desktopTagById(id)!.colorArgb)
                              : Colors.transparent,
                          border: desktopTagById(id) == null
                              ? Border.all(color: muted, width: 1.2)
                              : null,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        desktopTagById(id)?.label(zh: zh) ?? id,
                        style: TextStyle(
                          color: fg,
                          fontSize: 11.5,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildOpenWithSection({
    required bool zh,
    required Color fg,
    required Color muted,
    required Color accent,
    required bool isDark,
  }) => Row(
    children: <Widget>[
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _sectionTitle(zh ? '打开方式' : 'Open With', muted),
            const SizedBox(height: 4),
            Text(
              _defaultApp?.displayName(zh: zh) ??
                  (zh ? '系统默认' : 'System Default'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
      _smallActionButton(
        label: zh ? '更改...' : 'Change...',
        isDark: isDark,
        fg: fg,
        onTap: () {
          widget.onClose();
          showDesktopOpenWithPickerDialog(
            ref: widget.ref,
            paths: <String>[_item.path],
            mime: _mime,
            defaultDesktopId: _defaultApp?.desktopId,
            zh: zh,
          );
        },
      ),
    ],
  );

  Widget _permissionToggle({
    required bool checked,
    required String label,
    required Color fg,
    required Color muted,
    required Color accent,
    required VoidCallback onTap,
  }) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Row(
        children: <Widget>[
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: checked ? accent : Colors.transparent,
              borderRadius: BorderRadius.circular(
                KitStyle.of(context).corner(4),
              ),
              border: Border.all(
                color: checked ? accent : muted,
                width: 1.3,
              ),
            ),
            child: checked
                ? const Icon(
                    Icons.check_rounded,
                    size: 12,
                    color: Colors.white,
                  )
                : null,
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _buildPermissionsSection({
    required bool zh,
    required Color fg,
    required Color muted,
    required Color accent,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      _sectionTitle(zh ? '权限' : 'Permissions', muted),
      const SizedBox(height: 6),
      _kvRow(
        zh ? '访问模式' : 'Mode',
        formatUnixMode(_inspection!.mode),
        fg,
        muted,
      ),
      const SizedBox(height: 6),
      _permissionToggle(
        checked: _readOnly,
        label: zh ? '已锁定 (只读)' : 'Locked (Read-Only)',
        fg: fg,
        muted: muted,
        accent: accent,
        onTap: () => unawaited(_toggleReadOnly()),
      ),
      if (!_item.isDirectory) ...<Widget>[
        const SizedBox(height: 6),
        _permissionToggle(
          checked: _executable,
          label: zh ? '允许作为程序执行' : 'Allow executing file as program',
          fg: fg,
          muted: muted,
          accent: accent,
          onTap: () => unawaited(_toggleExecutable()),
        ),
      ],
    ],
  );

  Widget _sectionTitle(String text, Color muted) => Text(
    text,
    style: TextStyle(
      color: muted,
      fontSize: 11,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.none,
    ),
  );

  Widget _kvRow(String k, String v, Color fg, Color muted) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 72,
          child: Text(
            k,
            style: TextStyle(
              color: muted,
              fontSize: 12,
              decoration: TextDecoration.none,
            ),
          ),
        ),
        Expanded(
          child: Text(
            v,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _smallActionButton({
    required String label,
    required bool isDark,
    required Color fg,
    required VoidCallback onTap,
  }) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isDark ? const Color(0x28FFFFFF) : const Color(0x16000000),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: fg,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    ),
  );
}

class _InfoItemAvatar extends StatelessWidget {
  const _InfoItemAvatar({required this.item});

  final DesktopFileItem item;

  @override
  Widget build(BuildContext context) {
    final thumb = item.thumbnailPath;
    if (thumb != null && thumb.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(
          File(thumb),
          width: 48,
          height: 48,
          cacheWidth: 128,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const Icon(Icons.insert_drive_file_rounded, size: 42),
        ),
      );
    }
    final iconPath = item.iconName.isNotEmpty
        ? MimeIconResolver.iconAssetByNameCached(item.iconName)
        : (item.isDirectory
              ? MimeIconResolver.iconAssetByNameCached('folder')
              : MimeIconResolver.iconAssetPathCached(item.path));
    if (iconPath != null) {
      return SizedBox(
        width: 48,
        height: 48,
        child: AppIconImage(iconPath: iconPath),
      );
    }
    return Icon(
      item.isDirectory ? Icons.folder_rounded : Icons.insert_drive_file_rounded,
      size: 44,
      color: const Color(0xFF60A5FA),
    );
  }
}

class _DeleteConfirmCard extends StatelessWidget {
  const _DeleteConfirmCard({
    required this.label,
    required this.zh,
    required this.onCancel,
    required this.onConfirm,
  });

  final String label;
  final bool zh;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final fg = isDark ? Colors.white : const Color(0xFF141821);
    final muted = isDark ? const Color(0x99FFFFFF) : const Color(0x8C141821);
    return Focus(
      autofocus: true,
      onKeyEvent: (_, ev) {
        if (ev is KeyDownEvent &&
            ev.logicalKey == LogicalKeyboardKey.escape) {
          onCancel();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              zh ? '确定要立即删除“$label”吗？' : 'Delete "$label" immediately?',
              style: TextStyle(
                color: fg,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              zh
                  ? '此项目将被立即永久删除，无法撤销。'
                  : 'This item will be deleted permanently and cannot be undone.',
              style: TextStyle(
                color: muted,
                fontSize: 12.5,
                height: 1.35,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: onCancel,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0x28FFFFFF)
                            : const Color(0x16000000),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        zh ? '取消' : 'Cancel',
                        style: TextStyle(
                          color: fg,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: onConfirm,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF453A),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        zh ? '立即删除' : 'Delete',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DesktopMultiGetInfoCard extends StatefulWidget {
  const _DesktopMultiGetInfoCard({
    required this.ref,
    required this.items,
    required this.zh,
    required this.onClose,
  });

  final WidgetRef ref;
  final List<DesktopFileItem> items;
  final bool zh;
  final VoidCallback onClose;

  @override
  State<_DesktopMultiGetInfoCard> createState() =>
      _DesktopMultiGetInfoCardState();
}

class _DesktopMultiGetInfoCardState extends State<_DesktopMultiGetInfoCard> {
  int _totalBytes = 0;
  bool _calculating = true;
  bool _allReadOnly = false;

  @override
  void initState() {
    super.initState();
    _totalBytes = widget.items.fold<int>(0, (sum, it) => sum + it.sizeBytes);
    unawaited(_inspectAll());
  }

  Future<void> _inspectAll() async {
    var sum = 0;
    var readOnlyCount = 0;
    for (final it in widget.items) {
      final info = await inspectDesktopItemDetails(it.path);
      sum += info.totalBytes;
      if ((info.mode & 0x92) == 0) readOnlyCount++;
    }
    if (!mounted) return;
    setState(() {
      _totalBytes = sum;
      _allReadOnly = readOnlyCount == widget.items.length;
      _calculating = false;
    });
  }

  Future<void> _toggleReadOnlyAll() async {
    final next = !_allReadOnly;
    for (final it in widget.items) {
      await setDesktopItemReadOnly(it.path, readOnly: next);
    }
    if (!mounted) return;
    setState(() => _allReadOnly = next);
    unawaited(shellDesktopFilesService.refresh());
  }

  @override
  Widget build(BuildContext context) {
    final zh = widget.zh;
    final items = widget.items;
    final theme = ShellTheme.of(context);
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final isDark = theme.brightness == Brightness.dark;
    final fg = isDark ? Colors.white : const Color(0xFF141821);
    final muted = isDark ? const Color(0x99FFFFFF) : const Color(0x8C141821);
    final border = isDark ? const Color(0x22FFFFFF) : const Color(0x1E000000);

    final dirCount = items.where((i) => i.isDirectory).length;
    final fileCount = items.length - dirCount;
    final kindSummary = <String>[
      if (dirCount > 0) zh ? '$dirCount 个文件夹' : '$dirCount folders',
      if (fileCount > 0) zh ? '$fileCount 个文件' : '$fileCount files',
    ].join(', ');
    final unionTags = <String>{
      for (final it in items)
        for (final t in it.tags)
          if (t.trim().isNotEmpty) t.trim(),
    }.toList(growable: false);

    return Focus(
      autofocus: true,
      onKeyEvent: (_, ev) {
        if (ev is KeyDownEvent &&
            ev.logicalKey == LogicalKeyboardKey.escape) {
          widget.onClose();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(style.corner(12)),
                  ),
                  child: Icon(Icons.layers_rounded, size: 26, color: accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        zh
                            ? '已选定 ${items.length} 个项目'
                            : '${items.length} Items Selected',
                        style: TextStyle(
                          color: fg,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _calculating
                            ? (zh ? '正在计算总大小...' : 'Calculating size...')
                            : '${_formatBytes(_totalBytes)}  $kindSummary',
                        style: TextStyle(
                          color: muted,
                          fontSize: 12,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                ),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: widget.onClose,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(Icons.close_rounded, size: 18, color: muted),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(height: 1, child: ColoredBox(color: border)),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    zh ? '标签' : 'Tags',
                    style: TextStyle(
                      color: muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () {
                      widget.onClose();
                      showDesktopTagsDialog(
                        ref: widget.ref,
                        targets: items,
                        zh: zh,
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0x28FFFFFF)
                            : const Color(0x16000000),
                        borderRadius: BorderRadius.circular(style.corner(7)),
                      ),
                      child: Text(
                        zh ? '批量编辑标签...' : 'Edit Tags...',
                        style: TextStyle(
                          color: fg,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (unionTags.isEmpty)
              Text(
                zh ? '未分配标签' : 'No tags assigned',
                style: TextStyle(
                  color: muted,
                  fontSize: 12,
                  decoration: TextDecoration.none,
                ),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 5,
                children: <Widget>[
                  for (final id in unionTags)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0x26FFFFFF)
                            : const Color(0x14000000),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: desktopTagById(id) != null
                                  ? Color(desktopTagById(id)!.colorArgb)
                                  : Colors.transparent,
                              border: desktopTagById(id) == null
                                  ? Border.all(color: muted, width: 1.2)
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            desktopTagById(id)?.label(zh: zh) ?? id,
                            style: TextStyle(
                              color: fg,
                              fontSize: 11.5,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            SizedBox(height: 1, child: ColoredBox(color: border)),
            const SizedBox(height: 10),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => unawaited(_toggleReadOnlyAll()),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: _allReadOnly ? accent : Colors.transparent,
                        borderRadius: BorderRadius.circular(style.corner(4)),
                        border: Border.all(
                          color: _allReadOnly ? accent : muted,
                          width: 1.3,
                        ),
                      ),
                      child: _allReadOnly
                          ? const Icon(
                              Icons.check_rounded,
                              size: 12,
                              color: Colors.white,
                            )
                          : null,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      zh ? '全部锁定 (只读)' : 'Lock All (Read-Only)',
                      style: TextStyle(
                        color: fg,
                        fontSize: 12,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _kindLabel(DesktopFileItem item, bool zh) => switch (item.kind) {
  DesktopItemKind.directory => zh ? '文件夹' : 'Folder',
  DesktopItemKind.desktopEntry => zh ? '应用程序快捷方式' : 'Application Shortcut',
  DesktopItemKind.symlink => zh ? '替身 (符号链接)' : 'Alias (Symbolic Link)',
  DesktopItemKind.virtualHome => zh ? '主目录' : 'Home Folder',
  DesktopItemKind.virtualTrash => zh ? '废纸篓' : 'Trash',
  DesktopItemKind.virtualVolume => zh ? '外部卷' : 'External Volume',
  DesktopItemKind.file =>
    item.extension.isEmpty
        ? (zh ? '文稿' : 'Document')
        : (zh ? '${item.extension.toUpperCase()} 文件' : '${item.extension.toUpperCase()} Document'),
};

String _formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = <String>['B', 'KB', 'MB', 'GB', 'TB'];
  var v = bytes.toDouble();
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return i == 0 ? '$bytes B' : '${v.toStringAsFixed(1)} ${units[i]}';
}

String _formatTime(int ms) {
  if (ms <= 0) return '-';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}
