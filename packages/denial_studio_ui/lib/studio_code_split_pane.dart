import 'dart:async';

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/material.dart'
    show Icons, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/widgets.dart';

import 'studio_pack_browser.dart';
import 'studio_script_pack_bridge.dart';

/// Side-by-side `Code / JS` live hot-reload workbench tab inside `KitModStudioPage`.
class StudioCodeSplitPane extends StatefulWidget {
  const StudioCodeSplitPane({
    required this.draft,
    required this.previewHost,
    required this.mockData,
    required this.selectedNodeId,
    required this.onSelectNode,
    required this.onToggleMockData,
    required this.session,
    required this.selectedSurfaceId,
    required this.selectedSubpageId,
    required this.onSelectPackSurface,
    required this.onOpenPack,
    required this.onCreatePackFromDraft,
    required this.onLoadVisualFromPack,
    required this.onApplyVisualToPack,
    super.key,
  });

  final KitModSpec draft;
  final KitModHost previewHost;
  final bool mockData;
  final String selectedNodeId;
  final ValueChanged<String> onSelectNode;
  final VoidCallback onToggleMockData;
  final StudioScriptPackSession? session;
  final String? selectedSurfaceId;
  final String? selectedSubpageId;
  final ValueChanged<StudioPackSurfaceOption> onSelectPackSurface;
  final ValueChanged<ScriptPackMeta> onOpenPack;
  final Future<void> Function() onCreatePackFromDraft;
  final VoidCallback onLoadVisualFromPack;
  final VoidCallback onApplyVisualToPack;

  @override
  State<StudioCodeSplitPane> createState() => _StudioCodeSplitPaneState();
}

class _StudioCodeSplitPaneState extends State<StudioCodeSplitPane> {
  final TextEditingController _codeCtrl = TextEditingController();
  List<String> _files = const <String>[];
  String? _activeFile;
  bool _liveHotReload = true;
  bool _saving = false;
  Timer? _debounceTimer;
  String? _ioError;
  String? _saveNote;
  bool _programmaticSet = false;

  @override
  void initState() {
    super.initState();
    shellScriptManager.addListener(_onScriptManagerChanged);
    shellManifestRegistry.addListener(_onScriptManagerChanged);
    _syncSessionFiles(resetFile: true);
  }

  @override
  void didUpdateWidget(covariant StudioCodeSplitPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.session, widget.session) ||
        oldWidget.session?.meta.id != widget.session?.meta.id) {
      _debounceTimer?.cancel();
      _syncSessionFiles(resetFile: true);
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    shellScriptManager.removeListener(_onScriptManagerChanged);
    shellManifestRegistry.removeListener(_onScriptManagerChanged);
    _codeCtrl.dispose();
    super.dispose();
  }

  void _onScriptManagerChanged() {
    final s = widget.session;
    if (s != null) {
      s.syncCleanBuffersFromDisk();
      final active = _activeFile;
      if (active != null && !s.isFileDirty(active)) {
        try {
          final latest = s.readFile(active);
          if (latest != _codeCtrl.text) _setEditorText(latest);
        } on Object {
          // Ignore transient read errors during external file replace.
        }
      }
    }
    if (mounted) setState(() {});
  }

  void _setEditorText(String text) {
    _programmaticSet = true;
    _codeCtrl.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _programmaticSet = false;
  }

  void _syncSessionFiles({required bool resetFile}) {
    final s = widget.session;
    if (s == null) {
      _files = const <String>[];
      _activeFile = null;
      _setEditorText('');
      _ioError = null;
      return;
    }
    try {
      _files = s.listEditableFiles();
      final wanted = resetFile || !_files.contains(_activeFile)
          ? (_files.contains(s.meta.mainFile)
                ? s.meta.mainFile
                : (_files.isNotEmpty ? _files.first : null))
          : _activeFile;
      _activeFile = wanted;
      _setEditorText(wanted != null ? s.readFile(wanted) : '');
      _ioError = null;
    } on Object catch (err) {
      _ioError = '$err';
    }
  }

  void _selectFile(String relPath) {
    final s = widget.session;
    if (s == null) return;
    _debounceTimer?.cancel();
    try {
      final text = s.readFile(relPath);
      setState(() {
        _activeFile = relPath;
        _ioError = null;
        _saveNote = null;
      });
      _setEditorText(text);
    } on Object catch (err) {
      setState(() => _ioError = '$err');
    }
  }

  void _onCodeEdited(String next) {
    if (_programmaticSet) return;
    final s = widget.session;
    final file = _activeFile;
    if (s == null || file == null) return;
    try {
      s.updateDraft(file, next);
      setState(() {
        _saveNote = null;
        _ioError = null;
      });
    } on Object catch (err) {
      setState(() => _ioError = '$err');
      return;
    }
    if (_liveHotReload) {
      _debounceTimer?.cancel();
      _debounceTimer = Timer(const Duration(milliseconds: 650), () {
        if (mounted) unawaited(_saveAndReload());
      });
    }
  }

  Future<void> _saveAndReload() async {
    final s = widget.session;
    final file = _activeFile;
    if (s == null || file == null || _saving) return;
    final zh = kitIsChinese(context);
    _debounceTimer?.cancel();
    setState(() {
      _saving = true;
      _ioError = null;
    });
    try {
      await s.saveFile(file, content: _codeCtrl.text, reload: true);
      if (!mounted) return;
      setState(() {
        _saveNote = zh
            ? '已保存 $file 并触发 QuickJS 重载'
            : 'Saved $file & reloaded pack';
      });
    } on Object catch (err) {
      if (!mounted) return;
      setState(() => _ioError = '$err');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _insertSnippet(String snippet) {
    final sel = _codeCtrl.selection;
    final text = _codeCtrl.text;
    final start = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
    final end = sel.isValid ? sel.end.clamp(start, text.length) : text.length;
    final updated = text.replaceRange(start, end, snippet);
    _codeCtrl.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + snippet.length),
    );
    _onCodeEdited(updated);
  }

  KitModSpec _resolvePreviewSpec() {
    final s = widget.session;
    if (s == null) return widget.draft;
    return s.loadLiveSurfaceAsModSpec(
          surfaceId: widget.selectedSurfaceId,
          subpageId: widget.selectedSubpageId,
        ) ??
        widget.draft;
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 680;
        final left = _buildPreviewPane(context, zh);
        final right = _buildEditorPane(context, zh);
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(flex: 5, child: left),
              const SizedBox(width: 12),
              Expanded(flex: 7, child: right),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[left, const SizedBox(height: 12), right],
        );
      },
    );
  }

  BoxDecoration _paneDecoration(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return BoxDecoration(
      color: theme.colors.textPrimary.withValues(
        alpha: theme.brightness == Brightness.dark ? 0.055 : 0.035,
      ),
      borderRadius: BorderRadius.circular(style.corner(12)),
      border: Border.all(
        color: theme.colors.textPrimary.withValues(alpha: 0.10),
      ),
    );
  }

  Widget _buildPreviewPane(BuildContext context, bool zh) {
    final s = widget.session;
    final spec = _resolvePreviewSpec();
    final host = spec.hosts.contains(widget.previewHost)
        ? widget.previewHost
        : (spec.hosts.isNotEmpty ? spec.hosts.first : KitModHost.widget);
    final surfaceOpts = s?.surfaceOptions() ?? const <StudioPackSurfaceOption>[];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _paneDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  zh ? '实时交互预览画布' : 'Live Preview Canvas',
                  style: KitSettingsType.sectionTitle(context),
                ),
              ),
              KitSettingsChip(
                label: widget.mockData
                    ? (zh ? '示例数据' : 'Mock')
                    : (zh ? '实时总线' : 'Live Bus'),
                selected: !widget.mockData,
                icon: widget.mockData
                    ? Icons.science_rounded
                    : Icons.sensors_rounded,
                onTap: widget.onToggleMockData,
              ),
            ],
          ),
          if (surfaceOpts.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final opt in surfaceOpts)
                  KitSettingsChip(
                    label: opt.displayId,
                    selected:
                        opt.surfaceId == widget.selectedSurfaceId &&
                        opt.subpageId == widget.selectedSubpageId,
                    onTap: () => widget.onSelectPackSurface(opt),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 220, maxHeight: 420),
            child: SingleChildScrollView(
              child: Center(
                child: StudioPreviewSurfaceFrame(
                  host: host,
                  tileSize: spec.tileSize,
                  widgetSize: spec.widgetSize,
                  child: KitModRenderer(
                    spec: spec,
                    host: host,
                    useMockData: widget.mockData,
                    showDiagnostics: true,
                    selectedNodeId: widget.selectedNodeId,
                    onSelectNode: widget.onSelectNode,
                  ),
                ),
              ),
            ),
          ),
          if (s != null) ...<Widget>[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                KitSettingsButton(
                  label: zh ? '载入组件树到画布' : 'Load Tree',
                  icon: Icons.download_rounded,
                  onTap: widget.onLoadVisualFromPack,
                ),
                KitSettingsButton(
                  label: zh ? '同步画布到包' : 'Apply Visual Tree',
                  icon: Icons.upload_rounded,
                  onTap: widget.onApplyVisualToPack,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              zh
                  ? '状态: ${s.status} | 重载: ${s.lastReloadMs} ms | 内存: ${(s.memoryUsageBytes / 1024).round()} KiB'
                  : 'Status: ${s.status} | Reload: ${s.lastReloadMs} ms | Mem: ${(s.memoryUsageBytes / 1024).round()} KiB',
              style: KitSettingsType.note(context),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEditorPane(BuildContext context, bool zh) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final s = widget.session;

    if (s == null) return _buildNoPackPlaceholder(context, zh);

    final activeFile = _activeFile;
    final isJsonFile = (activeFile ?? '').toLowerCase().endsWith('.json');
    final err = s.lastError;
    final diags = s.diagnostics;
    final dirty = s.isDirty;
    final snippets = <(String, String)>[
      ('ui.card', "ui.card([ui.text('{{time.hhmm}}', { fontWeight: 'semibold' })], { padding: 12, radius: 16 })"),
      ('ui.row', "ui.row([ui.icon('cpu'), ui.text('CPU {{system.cpu}}%')], { gap: 8, align: 'center' })"),
      ('bus.read', "bus.get('media.title', 'Idle')"),
      ('actions.dispatch', "actions.dispatch({ id: 'media.play_pause' })"),
      (
        'contributes.panels',
        isJsonFile
            ? '"contributes": {\n  "modes": ["widget"],\n  "panels": ["main"]\n}'
            : "panels: { main: ui.surface({ id: 'main_panel', role: 'panel', root: ui.column([]) }) }",
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _paneDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              for (final file in _files)
                KitSettingsChip(
                  label: s.isFileDirty(file) ? '$file *' : file,
                  selected: activeFile == file,
                  onTap: () => _selectFile(file),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              KitSettingsChip(
                label: zh ? '实时热重载 (650ms)' : 'Live Hot Reload',
                icon: Icons.bolt_rounded,
                selected: _liveHotReload,
                onTap: () => setState(() => _liveHotReload = !_liveHotReload),
              ),
              KitSettingsButton(
                label: _saving ? (zh ? '保存中...' : 'Saving...') : (zh ? '保存并重载' : 'Save & Reload'),
                icon: Icons.save_rounded,
                primary: dirty,
                onTap: _saving ? null : () => unawaited(_saveAndReload()),
              ),
              if (activeFile != null && s.isFileDirty(activeFile))
                KitSettingsButton(
                  label: zh ? '还原' : 'Revert',
                  onTap: () {
                    _debounceTimer?.cancel();
                    _setEditorText(s.revertFile(activeFile));
                    setState(() => _saveNote = null);
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(zh ? '插入片段:' : 'Snippets:', style: KitSettingsType.note(context)),
              for (final snip in snippets)
                KitSettingsChip(
                  label: '+ ${snip.$1}',
                  selected: false,
                  onTap: () => _insertSnippet(snip.$2),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (err != null && err.isNotEmpty)
            _DiagnosticBanner(color: const Color(0xffff453a), icon: Icons.error_outline_rounded, text: err),
          if (_ioError != null)
            _DiagnosticBanner(color: const Color(0xffff453a), icon: Icons.warning_amber_rounded, text: _ioError!),
          if (diags.isNotEmpty)
            _DiagnosticBanner(color: const Color(0xffff9f0a), icon: Icons.info_outline_rounded, text: diags.last),
          if (_saveNote != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(_saveNote!, style: KitSettingsType.note(context, color: accent)),
            ),
          Container(
            height: 320,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colors.textPrimary.withValues(alpha: theme.brightness == Brightness.dark ? 0.09 : 0.055),
              borderRadius: BorderRadius.circular(style.corner(10)),
              border: Border.all(color: theme.colors.textPrimary.withValues(alpha: 0.14)),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: SingleChildScrollView(
                child: TextField(
                  controller: _codeCtrl,
                  maxLines: null,
                  minLines: 14,
                  onChanged: _onCodeEdited,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontFamilyFallback: const <String>['monospace'],
                    fontSize: 11.5,
                    height: 1.4,
                    color: theme.colors.textPrimary,
                  ),
                  cursorColor: accent,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: zh ? '在此编辑 JS 或 JSON 源码...' : 'Edit JS or JSON...',
                    hintStyle: TextStyle(color: theme.colors.textPrimary.withValues(alpha: 0.4), fontSize: 11.5),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoPackPlaceholder(BuildContext context, bool zh) {
    final packs = shellScriptManager.discoveredPacks();
    return KitSettingsSection(
      title: zh ? 'QuickJS 脚本包源码工坊' : 'QUICKJS SCRIPT PACK WORKBENCH',
      note: zh
          ? '当前编辑的是内存可视化模块。选择下方任意脚本包打开源码，或一键导出为 QuickJS 扩展包。'
          : 'Editing a visual module. Pick a QuickJS pack below or export this draft to a live QuickJS extension.',
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              KitSettingsButton(
                label: zh ? '一键创建 QuickJS 扩展包并开始编程' : 'Create QuickJS Extension from Draft & Edit',
                icon: Icons.add_box_rounded,
                primary: true,
                onTap: () => unawaited(widget.onCreatePackFromDraft()),
              ),
              if (packs.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Text(zh ? '或打开已有脚本包:' : 'Or open an existing script pack:', style: KitSettingsType.note(context)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final p in packs)
                      KitSettingsChip(
                        label: '${p.name} (${p.id})',
                        icon: Icons.code_rounded,
                        selected: false,
                        onTap: () => widget.onOpenPack(p),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _DiagnosticBanner extends StatelessWidget {
  const _DiagnosticBanner({required this.color, required this.icon, required this.text});

  final Color color;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: color, decoration: TextDecoration.none),
            ),
          ),
        ],
      ),
    ),
  );
}
