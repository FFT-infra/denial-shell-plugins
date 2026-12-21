/// Shell-native Liquid Glass "Assign Tags" dialog matching macOS Finder's
/// `Tags...` popover, backed by real Freedesktop `user.xdg.tags` xattrs.
///
/// Supports toggling multiple built-in color tags in one session as well as
/// creating and assigning arbitrary custom text tags (e.g. `工作`, `Project`).
library;

import 'dart:async';

import 'package:denial_design/kit_layer.dart'
    show closeKitDialog, isKitDialogOpen, showKitDialog;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/desktop_file_actions.dart';
import 'package:denial_services/desktop_files_service.dart';
import 'package:material_ui/material_ui.dart'
    show Colors, Icons, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

import '../surface/shell_toast_host.dart' show shellToastStore;
import 'desktop_icons_prefs.dart' show desktopDialogRadiusForPreset;

const String kDesktopTagsDialogKey = 'denial_shell.desktop_tags';

/// Opens the native Liquid Glass tag-assignment dialog for [targets].
void showDesktopTagsDialog({
  required WidgetRef ref,
  required List<DesktopFileItem> targets,
  required bool zh,
}) {
  final real = <DesktopFileItem>[
    for (final t in targets)
      if (!t.isVirtual && t.path.startsWith('/')) t,
  ];
  if (real.isEmpty) return;
  if (isKitDialogOpen(kDesktopTagsDialogKey)) {
    closeKitDialog(kDesktopTagsDialogKey);
  }
  showKitDialog(
    ref: ref,
    keyName: kDesktopTagsDialogKey,
    debugLabel: 'denial_shell.desktop.tags',
    width: 310,
    radius: desktopDialogRadiusForPreset(kitPreset.value, base: 18),
    closeOpenPanel: true,
    builder: (context, close) => _DesktopTagsDialogCard(
      targets: real,
      zh: zh,
      onClose: close,
    ),
  );
}

class _DesktopTagsDialogCard extends StatefulWidget {
  const _DesktopTagsDialogCard({
    required this.targets,
    required this.zh,
    required this.onClose,
  });

  final List<DesktopFileItem> targets;
  final bool zh;
  final VoidCallback onClose;

  @override
  State<_DesktopTagsDialogCard> createState() => _DesktopTagsDialogCardState();
}

class _DesktopTagsDialogCardState extends State<_DesktopTagsDialogCard> {
  final TextEditingController _inputCtrl = TextEditingController();
  final FocusNode _inputFocus = FocusNode(debugLabel: 'desktop_tags_input');

  /// Per-target tag sets, kept live as the user toggles tags in this dialog.
  late final Map<String, Set<String>> _tagsByPath;
  final List<String> _knownCustomTags = <String>[];
  String _query = '';
  bool _busy = false;

  List<String> get _paths => <String>[for (final t in widget.targets) t.path];

  @override
  void initState() {
    super.initState();
    _tagsByPath = <String, Set<String>>{
      for (final t in widget.targets) t.path: Set<String>.of(t.tags),
    };
    _inputFocus.addListener(_onFocusChange);
    _seedKnownCustomTags();
    unawaited(_syncFromDisk());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _inputFocus.requestFocus();
    });
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _inputFocus.removeListener(_onFocusChange);
    _inputCtrl.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _seedKnownCustomTags() {
    final seen = <String>{
      for (final t in kDesktopTags) t.id,
      ..._knownCustomTags,
    };
    void collect(Iterable<String> tags) {
      for (final raw in tags) {
        final clean = raw.trim();
        if (clean.isEmpty || desktopTagById(clean) != null) continue;
        if (seen.add(clean)) _knownCustomTags.add(clean);
      }
    }

    for (final t in widget.targets) {
      collect(t.tags);
    }
    for (final it in shellDesktopFilesService.items) {
      collect(it.tags);
    }
  }

  Future<void> _syncFromDisk() async {
    final disk = await readDesktopTagsBatch(_paths);
    if (!mounted) return;
    setState(() {
      for (final p in _paths) {
        _tagsByPath[p] = Set<String>.of(disk[p] ?? const <String>[]);
      }
      for (final tags in disk.values) {
        for (final raw in tags) {
          final clean = raw.trim();
          if (clean.isNotEmpty &&
              desktopTagById(clean) == null &&
              !_knownCustomTags.contains(clean)) {
            _knownCustomTags.add(clean);
          }
        }
      }
    });
  }

  bool _allHave(String tagId) =>
      _paths.isNotEmpty &&
      _paths.every((p) => _tagsByPath[p]?.contains(tagId) ?? false);

  bool _someHave(String tagId) =>
      _paths.any((p) => _tagsByPath[p]?.contains(tagId) ?? false);

  List<String> get _assignedTags {
    final out = <String>[];
    final seen = <String>{};
    for (final p in _paths) {
      for (final id in _tagsByPath[p] ?? const <String>{}) {
        if (seen.add(id)) out.add(id);
      }
    }
    return out;
  }

  String _displayTag(String id) =>
      desktopTagById(id)?.label(zh: widget.zh) ?? id;

  String? _resolveInputToTagId(String raw) {
    final clean = raw.replaceAll(RegExp(r'[,;]'), '').trim();
    if (clean.isEmpty) return null;
    final lower = clean.toLowerCase();
    for (final tag in kDesktopTags) {
      if (tag.id == lower ||
          tag.label(zh: true).toLowerCase() == lower ||
          tag.label(zh: false).toLowerCase() == lower) {
        return tag.id;
      }
    }
    return clean;
  }

  Future<void> _setTag(String tagId, {required bool enabled}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final res = await toggleDesktopTag(_paths, tagId, enabled: enabled);
    if (!mounted) return;
    if (!res.ok) {
      setState(() => _busy = false);
      shellToastStore.show(
        title: widget.zh ? '标签设置失败' : 'Tag Failed',
        body: res.error ?? '',
        icon: 'warning',
        tone: 'error',
      );
      return;
    }
    setState(() {
      for (final p in _paths) {
        final set = _tagsByPath[p] ??= <String>{};
        if (enabled) {
          set.add(tagId);
        } else {
          set.remove(tagId);
        }
      }
      if (enabled &&
          desktopTagById(tagId) == null &&
          !_knownCustomTags.contains(tagId)) {
        _knownCustomTags.add(tagId);
      }
      _busy = false;
    });
    unawaited(shellDesktopFilesService.refresh());
  }

  Future<void> _submitInput() async {
    final id = _resolveInputToTagId(_inputCtrl.text);
    if (id == null) return;
    _inputCtrl.clear();
    setState(() => _query = '');
    await _setTag(id, enabled: !_allHave(id));
  }

  @override
  Widget build(BuildContext context) {
    final zh = widget.zh;
    final theme = ShellTheme.of(context);
    final accent = KitStyle.of(context).accent(theme);
    final isDark = theme.brightness == Brightness.dark;
    final fg = isDark ? Colors.white : const Color(0xFF141821);
    final muted = isDark ? const Color(0x99FFFFFF) : const Color(0x8A141821);
    final border = isDark ? const Color(0x22FFFFFF) : const Color(0x1E000000);

    final targetName = widget.targets.length == 1
        ? widget.targets.first.displayName
        : (zh ? '${widget.targets.length} 个项目' : '${widget.targets.length} items');

    return Focus(
      onKeyEvent: (_, ev) {
        if (ev is KeyDownEvent &&
            ev.logicalKey == LogicalKeyboardKey.escape) {
          widget.onClose();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 460),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _buildHeader(zh: zh, targetName: targetName, fg: fg, muted: muted),
              const SizedBox(height: 10),
              _buildInputField(
                zh: zh,
                isDark: isDark,
                accent: accent,
                fg: fg,
                muted: muted,
                border: border,
              ),
              if (_assignedTags.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                _buildAssignedChips(isDark: isDark, fg: fg, muted: muted),
              ],
              const SizedBox(height: 8),
              Flexible(
                child: _buildTagList(
                  zh: zh,
                  accent: accent,
                  fg: fg,
                  muted: muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader({
    required bool zh,
    required String targetName,
    required Color fg,
    required Color muted,
  }) => Row(
    children: <Widget>[
      const SizedBox(width: 24),
      Expanded(
        child: Text(
          zh ? '将标签分配给“$targetName”' : 'Assign Tags to "$targetName"',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: fg,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.none,
          ),
        ),
      ),
      MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onClose,
          child: SizedBox(
            width: 24,
            height: 24,
            child: Icon(Icons.close_rounded, size: 16, color: muted),
          ),
        ),
      ),
    ],
  );

  Widget _buildInputField({
    required bool zh,
    required bool isDark,
    required Color accent,
    required Color fg,
    required Color muted,
    required Color border,
  }) => Container(
    height: 32,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(
      color: isDark ? const Color(0xCC1B1F28) : const Color(0xFAFFFFFF),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(
        color: _inputFocus.hasFocus ? accent : border,
        width: 1.0,
      ),
      boxShadow: _inputFocus.hasFocus
          ? <BoxShadow>[
              BoxShadow(
                color: accent.withValues(alpha: 0.28),
                blurRadius: 1.5,
                spreadRadius: 1.8,
              ),
            ]
          : null,
    ),
    child: Center(
      child: Material(
        type: MaterialType.transparency,
        child: TextField(
          controller: _inputCtrl,
          focusNode: _inputFocus,
          onChanged: (v) => setState(() => _query = v),
          onSubmitted: (_) => unawaited(_submitInput()),
          style: TextStyle(
            color: fg,
            fontSize: 12.5,
            decoration: TextDecoration.none,
          ),
          cursorColor: accent,
          cursorWidth: 1.5,
          decoration: InputDecoration(
            isDense: true,
            border: InputBorder.none,
            contentPadding: EdgeInsets.zero,
            hintText: zh ? '添加标签...' : 'Add Tags...',
            hintStyle: TextStyle(color: muted, fontSize: 12.5),
          ),
        ),
      ),
    ),
  );

  Widget _buildAssignedChips({
    required bool isDark,
    required Color fg,
    required Color muted,
  }) => Wrap(
    spacing: 6,
    runSpacing: 5,
    children: <Widget>[
      for (final id in _assignedTags)
        _AssignedTagChip(
          label: _displayTag(id),
          swatchColor: desktopTagById(id) != null
              ? Color(desktopTagById(id)!.colorArgb)
              : null,
          isDark: isDark,
          fg: fg,
          muted: muted,
          onRemove: () => unawaited(_setTag(id, enabled: false)),
        ),
    ],
  );

  Widget _buildTagList({
    required bool zh,
    required Color accent,
    required Color fg,
    required Color muted,
  }) {
    final q = _query.trim().toLowerCase();
    final filteredBuiltIns = <DesktopTag>[
      for (final tag in kDesktopTags)
        if (q.isEmpty ||
            tag.id.contains(q) ||
            tag.label(zh: true).toLowerCase().contains(q) ||
            tag.label(zh: false).toLowerCase().contains(q))
          tag,
    ];
    final filteredCustom = <String>[
      for (final custom in _knownCustomTags)
        if (q.isEmpty || custom.toLowerCase().contains(q)) custom,
    ];
    final newTagCandidate = _resolveInputToTagId(_query);
    final showCreateRow =
        newTagCandidate != null &&
        desktopTagById(newTagCandidate) == null &&
        !_knownCustomTags.contains(newTagCandidate);

    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      children: <Widget>[
        if (showCreateRow)
          _TagChoiceRow(
            label: zh ? '新建标签“$newTagCandidate”' : 'Create "$newTagCandidate"',
            color: null,
            isCreateAction: true,
            checked: false,
            partial: false,
            accent: accent,
            fg: fg,
            muted: muted,
            onTap: () => unawaited(_submitInput()),
          ),
        for (final tag in filteredBuiltIns)
          _TagChoiceRow(
            label: tag.label(zh: zh),
            color: Color(tag.colorArgb),
            isCreateAction: false,
            checked: _allHave(tag.id),
            partial: !_allHave(tag.id) && _someHave(tag.id),
            accent: accent,
            fg: fg,
            muted: muted,
            onTap: () => unawaited(_setTag(tag.id, enabled: !_allHave(tag.id))),
          ),
        for (final custom in filteredCustom)
          _TagChoiceRow(
            label: custom,
            color: null,
            isCreateAction: false,
            checked: _allHave(custom),
            partial: !_allHave(custom) && _someHave(custom),
            accent: accent,
            fg: fg,
            muted: muted,
            onTap: () => unawaited(_setTag(custom, enabled: !_allHave(custom))),
          ),
      ],
    );
  }
}

class _AssignedTagChip extends StatelessWidget {
  const _AssignedTagChip({
    required this.label,
    required this.swatchColor,
    required this.isDark,
    required this.fg,
    required this.muted,
    required this.onRemove,
  });

  final String label;
  final Color? swatchColor;
  final bool isDark;
  final Color fg;
  final Color muted;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(7, 3, 5, 3),
    decoration: BoxDecoration(
      color: isDark ? const Color(0x28FFFFFF) : const Color(0x16000000),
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
            color: swatchColor ?? Colors.transparent,
            border: swatchColor == null
                ? Border.all(color: muted, width: 1.2)
                : null,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            color: fg,
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(width: 3),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onRemove,
            child: Icon(Icons.close_rounded, size: 12, color: muted),
          ),
        ),
      ],
    ),
  );
}

class _TagChoiceRow extends StatefulWidget {
  const _TagChoiceRow({
    required this.label,
    required this.color,
    required this.isCreateAction,
    required this.checked,
    required this.partial,
    required this.accent,
    required this.fg,
    required this.muted,
    required this.onTap,
  });

  final String label;
  final Color? color;
  final bool isCreateAction;
  final bool checked;
  final bool partial;
  final Color accent;
  final Color fg;
  final Color muted;
  final VoidCallback onTap;

  @override
  State<_TagChoiceRow> createState() => _TagChoiceRowState();
}

class _TagChoiceRowState extends State<_TagChoiceRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final textColor = _hovered ? Colors.white : widget.fg;
    final subColor = _hovered ? const Color(0xD8FFFFFF) : widget.muted;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          height: 29,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: _hovered ? widget.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Row(
            children: <Widget>[
              if (widget.isCreateAction)
                Icon(Icons.add_circle_outline_rounded, size: 14, color: subColor)
              else
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.color ?? Colors.transparent,
                    border: Border.all(
                      color: widget.color != null
                          ? (_hovered
                                ? const Color(0xAAFFFFFF)
                                : const Color(0x2E000000))
                          : subColor,
                      width: widget.color != null ? 0.8 : 1.3,
                    ),
                  ),
                ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              if (widget.checked)
                Icon(Icons.check_rounded, size: 14, color: textColor)
              else if (widget.partial)
                Icon(Icons.remove_rounded, size: 14, color: subColor),
            ],
          ),
        ),
      ),
    );
  }
}
