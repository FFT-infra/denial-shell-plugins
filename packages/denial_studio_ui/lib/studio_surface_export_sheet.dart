import 'dart:async';

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'studio_surface_exporter.dart';

/// Inline collapsible `ShellSurfaceSpec` Multi-Page & Edge-Dock Exporter drawer
/// inside `KitModStudioPage`.
class StudioSurfaceExportPanel extends StatefulWidget {
  const StudioSurfaceExportPanel({
    required this.draft,
    required this.previewHost,
    required this.onClose,
    required this.onExportedPack,
    super.key,
  });

  final KitModSpec draft;
  final KitModHost previewHost;
  final VoidCallback onClose;
  final ValueChanged<ScriptPackMeta> onExportedPack;

  @override
  State<StudioSurfaceExportPanel> createState() =>
      _StudioSurfaceExportPanelState();
}

class _StudioSurfaceExportPanelState extends State<StudioSurfaceExportPanel> {
  late final TextEditingController _surfaceIdCtrl = TextEditingController(
    text: widget.draft.id,
  );
  late final TextEditingController _slotCtrl = TextEditingController();
  late final TextEditingController _packIdCtrl = TextEditingController(
    text: widget.draft.id.replaceAll(RegExp(r'[^a-z0-9_-]+'), '_'),
  );
  final TextEditingController _subIdCtrl = TextEditingController();
  final TextEditingController _subTitleCtrl = TextEditingController();

  late ShellSurfaceRole _role = _initialRole(widget.previewHost);
  late ShellSurfaceLayerSpec _layer = _role.defaultLayer;
  ShellSurfaceEdge _edge = ShellSurfaceEdge.top;
  ShellSurfaceMaterial _material = ShellSurfaceMaterial.liquidGlass;
  double _sizeDim = 340;
  double _thickness = 36;
  double _cornerRadius = 18;
  bool _asFullManifest = false;
  bool _busy = false;
  String? _statusMsg;
  bool _statusIsError = false;
  final Map<String, ShellPanelSubpageSpec> _subpages =
      <String, ShellPanelSubpageSpec>{};

  static ShellSurfaceRole _initialRole(KitModHost host) => switch (host) {
    KitModHost.bar => ShellSurfaceRole.bar,
    KitModHost.dock => ShellSurfaceRole.dock,
    KitModHost.drawer => ShellSurfaceRole.drawer,
    KitModHost.island => ShellSurfaceRole.island,
    KitModHost.widget => ShellSurfaceRole.desktopLayer,
    KitModHost.controlCenter => ShellSurfaceRole.panel,
  };

  @override
  void dispose() {
    _surfaceIdCtrl.dispose();
    _slotCtrl.dispose();
    _packIdCtrl.dispose();
    _subIdCtrl.dispose();
    _subTitleCtrl.dispose();
    super.dispose();
  }

  ShellSurfaceSpec _buildSpec() => buildExportableShellSurfaceSpec(
    mod: widget.draft,
    surfaceId: _surfaceIdCtrl.text.trim(),
    slot: _slotCtrl.text.trim(),
    role: _role,
    layer: _layer,
    edge: _edge,
    width: (_role == ShellSurfaceRole.bar || _role == ShellSurfaceRole.dock)
        ? null
        : _sizeDim,
    thickness: _thickness,
    material: _material,
    cornerRadius: _cornerRadius,
    subpages: _subpages,
    hostOverride: widget.previewHost,
  );

  void _addSubpage(bool zh) {
    final id = _subIdCtrl.text.trim();
    if (id.isEmpty) {
      setState(() {
        _statusIsError = true;
        _statusMsg = zh ? '请先输入子页面 ID' : 'Enter a subpage ID first';
      });
      return;
    }
    final title = _subTitleCtrl.text.trim().isEmpty
        ? id
        : _subTitleCtrl.text.trim();
    setState(() {
      _subpages[id] = ShellPanelSubpageSpec(
        id: id,
        title: title,
        zhTitle: title,
        root: widget.draft.rootFor(widget.previewHost),
      );
      _subIdCtrl.clear();
      _subTitleCtrl.clear();
      _statusIsError = false;
      _statusMsg = zh ? '已添加子页面 "$id"' : 'Added subpage "$id"';
    });
  }

  Future<void> _exportPack(bool zh) async {
    if (_busy) return;
    final root = shellScriptManager.rootDirectory;
    if (root == null) {
      setState(() {
        _statusIsError = true;
        _statusMsg = zh
            ? '脚本根目录未初始化，无法导出磁盘扩展包'
            : 'Script root directory unavailable';
      });
      return;
    }
    final rawPackId = _packIdCtrl.text.trim().isEmpty
        ? widget.draft.id
        : _packIdCtrl.text.trim();
    setState(() {
      _busy = true;
      _statusMsg = null;
      _statusIsError = false;
    });
    try {
      final res = exportSurfaceExtensionPackToDisk(
        rootDirectory: root,
        surface: _buildSpec(),
        packId: rawPackId,
        name: widget.draft.name,
        zhName: widget.draft.name,
      );
      await shellScriptManager.reloadAll();
      if (!mounted) return;
      final meta = shellScriptManager
          .discoveredPacks()
          .where((p) => p.id == res.packId)
          .firstOrNull;
      setState(() {
        _statusIsError = false;
        _statusMsg = zh
            ? '已导出 extensions/${res.packId}/ 并完成 QuickJS 热重载'
            : 'Exported extensions/${res.packId}/ and reloaded QuickJS';
      });
      if (meta != null) widget.onExportedPack(meta);
    } on Object catch (err) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMsg = zh ? '导出失败: $err' : 'Export failed: $err';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final jsonText = exportSurfaceBundleJson(
      _buildSpec(),
      asFullManifest: _asFullManifest,
      manifestId: _packIdCtrl.text.trim(),
      manifestName: widget.draft.name,
    );
    final isEdgeStrip =
        _role == ShellSurfaceRole.bar || _role == ShellSurfaceRole.dock;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: KitSettingsSection(
        title: zh
            ? '导出完整表面 / QuickJS 扩展包'
            : 'SURFACE & MULTI-PAGE EXPORTER',
        trailing: KitSettingsButton(
          label: zh ? '收起' : 'Close',
          icon: Icons.close_rounded,
          onTap: widget.onClose,
        ),
        children: <Widget>[
          _buildIdentityAndChips(context, zh),
          if (isEdgeStrip)
            KitSettingsSlider(
              label: zh ? '边缘厚度 (Thickness)' : 'Edge Thickness',
              value: _thickness,
              min: 24,
              max: 120,
              step: 2,
              text: (v) => '${v.round()} px',
              onChanged: (v) => setState(() => _thickness = v),
            )
          else
            KitSettingsSlider(
              label: zh ? '表面宽度 (Width)' : 'Surface Width',
              value: _sizeDim,
              min: 180,
              max: 600,
              step: 10,
              text: (v) => '${v.round()} px',
              onChanged: (v) => setState(() => _sizeDim = v),
            ),
          KitSettingsSlider(
            label: zh ? '圆角半径 (Corner Radius)' : 'Corner Radius',
            value: _cornerRadius,
            min: 0,
            max: 40,
            step: 2,
            text: (v) => '${v.round()} px',
            onChanged: (v) => setState(() => _cornerRadius = v),
          ),
          _buildSubpagesAndOutput(context, zh, jsonText),
        ],
      ),
    );
  }

  Widget _buildIdentityAndChips(BuildContext context, bool zh) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            SizedBox(
              width: 190,
              child: KitSettingsTextField(
                controller: _surfaceIdCtrl,
                autofocus: false,
                maxLength: 64,
                hint: 'surface.id',
                onSubmitted: () => setState(() {}),
              ),
            ),
            SizedBox(
              width: 150,
              child: KitSettingsTextField(
                controller: _slotCtrl,
                autofocus: false,
                maxLength: 48,
                hint: 'slot (e.g. mainPanel)',
                onSubmitted: () => setState(() {}),
              ),
            ),
            SizedBox(
              width: 160,
              child: KitSettingsTextField(
                controller: _packIdCtrl,
                autofocus: false,
                maxLength: 48,
                hint: 'extension packId',
                onSubmitted: () => setState(() {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _chipGroup<ShellSurfaceRole>(
          label: zh ? '表面角色 (Role):' : 'Role:',
          values: const <ShellSurfaceRole>[
            ShellSurfaceRole.panel,
            ShellSurfaceRole.bar,
            ShellSurfaceRole.dock,
            ShellSurfaceRole.drawer,
            ShellSurfaceRole.desktopLayer,
            ShellSurfaceRole.osd,
          ],
          selected: _role,
          labelOf: (r) => r.name,
          onSelect: (r) => setState(() {
            _role = r;
            _layer = r.defaultLayer;
          }),
        ),
        const SizedBox(height: 6),
        _chipGroup<ShellSurfaceLayerSpec>(
          label: zh ? '合成层级 (Layer):' : 'Layer:',
          values: ShellSurfaceLayerSpec.values,
          selected: _layer,
          labelOf: (l) => l.name,
          onSelect: (l) => setState(() => _layer = l),
        ),
        const SizedBox(height: 6),
        _chipGroup<ShellSurfaceEdge>(
          label: zh ? '停靠边缘 (Edge):' : 'Edge:',
          values: ShellSurfaceEdge.values,
          selected: _edge,
          labelOf: (e) => e.name,
          onSelect: (e) => setState(() => _edge = e),
        ),
        const SizedBox(height: 6),
        _chipGroup<ShellSurfaceMaterial>(
          label: zh ? '材质 (Material):' : 'Material:',
          values: const <ShellSurfaceMaterial>[
            ShellSurfaceMaterial.liquidGlass,
            ShellSurfaceMaterial.blur,
            ShellSurfaceMaterial.translucent,
            ShellSurfaceMaterial.solid,
            ShellSurfaceMaterial.frameless,
          ],
          selected: _material,
          labelOf: (m) => m.name,
          onSelect: (m) => setState(() => _material = m),
        ),
      ],
    ),
  );

  Widget _buildSubpagesAndOutput(
    BuildContext context,
    bool zh,
    String jsonText,
  ) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            zh
                ? '多子页面映射 (subpages: ${_subpages.length})'
                : 'Multi-page subpages (${_subpages.length})',
            style: KitSettingsType.note(context),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              SizedBox(
                width: 130,
                child: KitSettingsTextField(
                  controller: _subIdCtrl,
                  autofocus: false,
                  maxLength: 32,
                  hint: 'subpage id',
                  onSubmitted: () => _addSubpage(zh),
                ),
              ),
              SizedBox(
                width: 150,
                child: KitSettingsTextField(
                  controller: _subTitleCtrl,
                  autofocus: false,
                  maxLength: 40,
                  hint: zh ? '子页面标题' : 'Subpage title',
                  onSubmitted: () => _addSubpage(zh),
                ),
              ),
              KitSettingsButton(
                label: zh ? '+ 加入当前画布为子页面' : '+ Add Draft as Subpage',
                onTap: () => _addSubpage(zh),
              ),
              for (final id in _subpages.keys.toList())
                KitSettingsChip(
                  label: '$id ×',
                  selected: true,
                  onTap: () => setState(() => _subpages.remove(id)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              KitSettingsChip(
                label: _asFullManifest
                    ? (zh ? '完整 ShellManifest JSON' : 'Full Manifest JSON')
                    : (zh ? '单表面 ShellSurfaceSpec JSON' : 'Surface Spec JSON'),
                selected: _asFullManifest,
                onTap: () =>
                    setState(() => _asFullManifest = !_asFullManifest),
              ),
              KitSettingsButton(
                label: zh ? '复制 JSON' : 'Copy JSON',
                icon: Icons.copy_rounded,
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: jsonText));
                  if (mounted) {
                    setState(() {
                      _statusIsError = false;
                      _statusMsg = zh ? '已复制导出 JSON' : 'Copied exported JSON';
                    });
                  }
                },
              ),
              KitSettingsButton(
                label: _busy
                    ? (zh ? '导出中...' : 'Exporting...')
                    : (zh
                          ? '导出为 QuickJS 扩展包并重载'
                          : 'Export to extensions/ & Reload'),
                icon: Icons.publish_rounded,
                primary: true,
                onTap: _busy ? null : () => unawaited(_exportPack(zh)),
              ),
            ],
          ),
          if (_statusMsg != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              _statusMsg!,
              style: KitSettingsType.note(
                context,
                color: _statusIsError ? const Color(0xffff453a) : accent,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Container(
            constraints: const BoxConstraints(maxHeight: 150),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: theme.colors.textPrimary.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(style.corner(8)),
              border: Border.all(
                color: theme.colors.textPrimary.withValues(alpha: 0.10),
              ),
            ),
            child: SingleChildScrollView(
              child: Text(
                jsonText,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10.5,
                  color: theme.colors.textSecondary,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chipGroup<T>({
    required String label,
    required List<T> values,
    required T selected,
    required String Function(T) labelOf,
    required ValueChanged<T> onSelect,
  }) => Wrap(
    spacing: 6,
    runSpacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: <Widget>[
      Text(label, style: KitSettingsType.note(context)),
      for (final v in values)
        KitSettingsChip(
          label: labelOf(v),
          selected: v == selected,
          onTap: () => onSelect(v),
        ),
    ],
  );
}
