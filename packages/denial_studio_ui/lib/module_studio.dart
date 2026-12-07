import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart'
    show
        Icons,
        InputBorder,
        InputDecoration,
        Material,
        MaterialType,
        TextField;
import 'package:flutter/services.dart';
import 'package:denial_module_engine/preset_dock_menu_packs.dart';
import 'package:denial_module_engine/preset_popover_packs.dart';
import 'package:flutter/widgets.dart';
import 'shell_extensions_page.dart';
import 'shell_system_page.dart';

import 'package:denial_design/glass_card.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_tiles.dart' show KitTileSize;
import 'package:denial_module_engine/kit_widgets.dart' show KitWidgetSize;

part 'module_studio_inspector.dart';
part 'module_studio_widgets.dart';
part 'module_studio_gallery.dart';
part 'module_studio_inspector_tabs.dart';

/// Registers canonical Shell Studio hubs (`shell.extensions` and `shell.system`).
void registerShellStudioPages() {
  registerShellExtensionsPage();
  registerShellSystemPage();
}

/// Progressive WYSIWYG Module Studio embedded inside `shell.extensions#studio`.
class KitModStudioPage extends StatefulWidget {
  const KitModStudioPage({
    this.editModuleId,
    this.showBuiltInPanelCloner = true,
    super.key,
  });

  /// Optional module id to open directly inside the visual editor.
  final String? editModuleId;

  /// Whether to render the built-in panel/popover cloner below the gallery.
  final bool showBuiltInPanelCloner;

  @override
  State<KitModStudioPage> createState() => _KitModStudioPageState();
}

enum _EditorTab { quick, structure, json }

class _KitModStudioPageState extends State<KitModStudioPage> {
  KitModSpec? _draft;
  String _selectedNodeId = 'root';
  KitModHost _previewHost = KitModHost.widget;
  bool _mockData = true;
  _EditorTab _tab = _EditorTab.quick;
  KitModHost? _galleryFilter;
  KitShellArchetype _cloneArchetype = kitStyle.value.archetype;

  final List<KitModSpec> _undo = <KitModSpec>[];
  final List<KitModSpec> _redo = <KitModSpec>[];

  bool _showImport = false;
  final TextEditingController _importCtrl = TextEditingController();
  String? _importError;
  String? _statusMessage;

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _descCtrl = TextEditingController();
  final TextEditingController _textCtrl = TextEditingController();
  final TextEditingController _valueExprCtrl = TextEditingController();
  final TextEditingController _seriesExprCtrl = TextEditingController();
  final TextEditingController _imageUrlCtrl = TextEditingController();
  final TextEditingController _visibleWhenCtrl = TextEditingController();
  final TextEditingController _actionTargetCtrl = TextEditingController();
  final TextEditingController _actionKeyCtrl = TextEditingController();
  final TextEditingController _jsonCtrl = TextEditingController();
  String? _jsonError;
  int _nodeSeq = 1;

  String? _lastAppliedEditId;

  @override
  void initState() {
    super.initState();
    kitModules.addListener(_onRegistryChanged);
    syncKitDeclarativeModules();
    _tryOpenRequestedModule(widget.editModuleId, notifySetState: false);
  }

  @override
  void didUpdateWidget(covariant KitModStudioPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.editModuleId != oldWidget.editModuleId) {
      _tryOpenRequestedModule(widget.editModuleId, notifySetState: true);
    }
  }

  void _tryOpenRequestedModule(String? id, {required bool notifySetState}) {
    if (id == null || id.isEmpty || id == _lastAppliedEditId) return;
    final found = kitModules.byId(id);
    if (found == null) return;
    _lastAppliedEditId = id;
    if (notifySetState) {
      _openEditor(found);
    } else {
      _draft = found;
      _previewHost = found.hosts.isNotEmpty
          ? found.hosts.first
          : KitModHost.widget;
      _selectedNodeId = _activeRoot(found).id;
      _syncControllersFromDraft();
    }
  }

  @override
  void dispose() {
    kitModules.removeListener(_onRegistryChanged);
    _importCtrl.dispose();
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _textCtrl.dispose();
    _valueExprCtrl.dispose();
    _seriesExprCtrl.dispose();
    _imageUrlCtrl.dispose();
    _visibleWhenCtrl.dispose();
    _actionTargetCtrl.dispose();
    _actionKeyCtrl.dispose();
    _jsonCtrl.dispose();
    super.dispose();
  }

  void _onRegistryChanged() {
    if (mounted) setState(() {});
  }

  KitModNode _activeRoot(KitModSpec d) => d.rootFor(_previewHost);

  KitModSpec _replaceActiveRoot(
    KitModSpec d,
    KitModNode Function(KitModNode root) transform,
  ) {
    final next = transform(_activeRoot(d));
    if (d.variants.containsKey(_previewHost)) {
      return d.withVariant(_previewHost, next);
    }
    return d.copyWith(root: next);
  }

  void _openEditor(KitModSpec spec, {bool clearHistory = true}) {
    setState(() {
      _draft = spec;
      _previewHost = spec.hosts.isNotEmpty
          ? spec.hosts.first
          : KitModHost.widget;
      _selectedNodeId = spec.rootFor(_previewHost).id;
      _statusMessage = null;
      _jsonError = null;
      if (clearHistory) {
        _undo.clear();
        _redo.clear();
      }
      _syncControllersFromDraft();
    });
  }

  void _syncControllersFromDraft() {
    final d = _draft;
    if (d == null) return;
    _nameCtrl.text = d.name;
    _descCtrl.text = d.description;
    _jsonCtrl.text = d.exportJsonString();
    final activeRoot = _activeRoot(d);
    _syncNodeControllers(activeRoot.findById(_selectedNodeId) ?? activeRoot);
  }

  void _syncNodeControllers(KitModNode node) {
    _textCtrl.text = node.text;
    _valueExprCtrl.text = node.valueExpr;
    _seriesExprCtrl.text = node.seriesExpr;
    _imageUrlCtrl.text = node.imageUrl;
    _visibleWhenCtrl.text = node.visibleWhen;
    _actionTargetCtrl.text = node.onTap?.target ?? '';
    _actionKeyCtrl.text = node.onTap?.key ?? 'active';
  }

  void _mutateDraft(KitModSpec next, {bool recordUndo = true, bool syncText = true}) {
    final prev = _draft;
    if (prev == null) return;
    setState(() {
      if (recordUndo) {
        _undo.add(prev);
        if (_undo.length > 40) _undo.removeAt(0);
        _redo.clear();
      }
      _draft = next;
      _statusMessage = null;
      if (!next.hosts.contains(_previewHost) && next.hosts.isNotEmpty) {
        _previewHost = next.hosts.first;
      }
      final activeRoot = next.rootFor(_previewHost);
      if (activeRoot.findById(_selectedNodeId) == null) {
        _selectedNodeId = activeRoot.id;
      }
      if (syncText) {
        _jsonCtrl.text = next.exportJsonString();
      }
    });
  }

  void _mutateSelectedNode(
    KitModNode Function(KitModNode current) transform, {
    bool syncText = false,
  }) {
    final d = _draft;
    if (d == null) return;
    final nextDraft = _replaceActiveRoot(
      d,
      (root) => root.replaceById(_selectedNodeId, transform),
    );
    _mutateDraft(nextDraft, syncText: true);
    if (syncText) {
      final n = _activeRoot(nextDraft).findById(_selectedNodeId);
      if (n != null) _syncNodeControllers(n);
    }
  }

  void _selectNode(String id) {
    final d = _draft;
    if (d == null) return;
    final node = _activeRoot(d).findById(id);
    if (node == null) return;
    setState(() {
      _selectedNodeId = id;
      _syncNodeControllers(node);
    });
  }

  void _doUndo() {
    if (_undo.isEmpty || _draft == null) return;
    setState(() {
      _redo.add(_draft!);
      _draft = _undo.removeLast();
      _syncControllersFromDraft();
    });
  }

  void _doRedo() {
    if (_redo.isEmpty || _draft == null) return;
    setState(() {
      _undo.add(_draft!);
      _draft = _redo.removeLast();
      _syncControllersFromDraft();
    });
  }

  void _cloneFromAtom(KitModAtomSpec atom) {
    final zh = kitIsChinese(context);
    final label = zh ? atom.zhLabel : atom.label;
    final id = kitModules.freshId(atom.id.replaceAll('.', '_'));
    _openEditor(
      KitModSpec(
        id: id,
        name: label,
        description: atom.description.isNotEmpty
            ? atom.description
            : (zh ? '克隆自内置组件 ${atom.zhLabel}' : 'Cloned from ${atom.label}'),
        icon: atom.icon,
        category: 'System',
        hosts: const <KitModHost>{
          KitModHost.controlCenter,
          KitModHost.widget,
          KitModHost.bar,
        },
        tileSize: KitTileSize.s2x1,
        widgetSize: KitWidgetSize.small,
        root: KitModNode(
          id: 'root',
          kind: KitModNodeKind.card,
          bgRole: 'surface',
          padding: 10,
          radius: 18,
          gap: 6,
          children: <KitModNode>[
            KitModNode(
              id: 'atom_1',
              kind: KitModNodeKind.atom,
              atomId: atom.id,
              icon: atom.icon,
            ),
          ],
        ),
      ),
    );
  }

  void _createBlank() {
    final zh = kitIsChinese(context);
    final id = kitModules.freshId('custom');
    _openEditor(
      KitModSpec(
        id: id,
        name: zh ? '我的新模块' : 'My Custom Module',
        description: zh ? '可视化组合的自定义模块' : 'Custom visual module',
        icon: 'sparkles',
        hosts: const <KitModHost>{KitModHost.bar, KitModHost.widget},
        tileSize: KitTileSize.s2x1,
        widgetSize: KitWidgetSize.medium,
        root: const KitModNode(
          id: 'root',
          kind: KitModNodeKind.row,
          bgRole: 'pill',
          padding: 8,
          gap: 6,
          align: 'center',
          children: <KitModNode>[
            KitModNode(
              id: 'icon_1',
              kind: KitModNodeKind.icon,
              icon: 'sparkles',
              colorRole: 'accent',
            ),
            KitModNode(
              id: 'text_1',
              kind: KitModNodeKind.text,
              text: '{{time.hhmm}} - CPU {{system.cpu}}%',
              fontWeight: 'semibold',
            ),
          ],
        ),
      ),
    );
  }

  void _cloneFromBlueprint(KitModSpec bp) {
    final fresh = bp.copyWith(
      id: kitModules.freshId(bp.name),
      name: '${bp.name} (Copy)',
    );
    _openEditor(fresh);
  }

  void _rebuild(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  void _saveDraft() {
    final d = _draft;
    if (d == null) return;
    kitModules.upsert(d);
    syncKitDeclarativeModules();
    setState(() {
      _statusMessage = kitIsChinese(context)
          ? '已保存并同步到目标位置 (${d.id})'
          : 'Saved and synced (${d.id})';
    });
  }

  String _freshNodeId(KitModNodeKind kind) => '${kind.name}_${_nodeSeq++}';

  @override
  Widget build(BuildContext context) {
    if (_draft != null) {
      return _buildEditor(context);
    }
    return _buildGallery(context);
  }

  Widget _buildEditor(BuildContext context) {
    final zh = kitIsChinese(context);
    final d = _draft!;
    final activeRoot = _activeRoot(d);
    final selected = activeRoot.findById(_selectedNodeId) ?? activeRoot;
    final breadcrumb = _pathToNode(activeRoot, selected.id);
    final hasCustomVariant = d.variants.containsKey(_previewHost);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);

    return KitSettingsScrollView(
      children: <Widget>[
        // Top editor action bar
        Row(
          children: <Widget>[
            KitSettingsButton(
              label: zh ? '返回列表' : 'Gallery',
              icon: Icons.arrow_back_rounded,
              onTap: () => setState(() {
                _draft = null;
                _lastAppliedEditId = null;
              }),
            ),
            const SizedBox(width: 8),
            KitSettingsButton(
              label: zh ? '撤销' : 'Undo',
              icon: Icons.undo_rounded,
              onTap: _undo.isNotEmpty ? _doUndo : null,
            ),
            const SizedBox(width: 6),
            KitSettingsButton(
              label: zh ? '重做' : 'Redo',
              icon: Icons.redo_rounded,
              onTap: _redo.isNotEmpty ? _doRedo : null,
            ),
            const Spacer(),
            KitSettingsChip(
              label: _mockData
                  ? (zh ? '示例数据' : 'Mock Data')
                  : (zh ? '实时数据' : 'Live Data'),
              selected: _mockData,
              icon: _mockData ? Icons.science_rounded : Icons.sensors_rounded,
              onTap: () => setState(() => _mockData = !_mockData),
            ),
            const SizedBox(width: 8),
            KitSettingsButton(
              label: zh ? '保存并应用' : 'Save & Apply',
              icon: Icons.check_rounded,
              primary: true,
              onTap: _saveDraft,
            ),
          ],
        ),
        if (_statusMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _statusMessage!,
              style: KitSettingsType.caption(
                context,
                color: style.accent(theme),
              ),
            ),
          ),
        const SizedBox(height: 12),

        // WYSIWYG Live Preview Canvas
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: theme.colors.textPrimary.withValues(
              alpha: theme.brightness == Brightness.dark ? 0.06 : 0.04,
            ),
            borderRadius: BorderRadius.circular(style.corner(14)),
            border: Border.all(
              color: theme.colors.textPrimary.withValues(alpha: 0.10),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text(
                    zh
                        ? '所见即所得画布（点击组件即可选中编辑）'
                        : 'WYSIWYG Canvas (click any element to inspect)',
                    style: KitSettingsType.caption(context),
                  ),
                  for (final h in d.hosts)
                    KitSettingsChip(
                      label: zh ? h.zhLabel : h.label,
                      selected: _previewHost == h,
                      onTap: () {
                        setState(() {
                          _previewHost = h;
                          final r = d.rootFor(h);
                          if (r.findById(_selectedNodeId) == null) {
                            _selectedNodeId = r.id;
                          }
                          _syncNodeControllers(
                            r.findById(_selectedNodeId) ?? r,
                          );
                        });
                      },
                    ),
                  KitSettingsChip(
                    label: zh
                        ? (hasCustomVariant ? '独立变体' : '共用主布局')
                        : (hasCustomVariant ? 'Variant' : 'Shared'),
                    selected: hasCustomVariant,
                    icon: hasCustomVariant
                        ? Icons.tune_rounded
                        : Icons.layers_rounded,
                    onTap: () => _mutateDraft(
                      d.withVariant(
                        _previewHost,
                        hasCustomVariant ? null : activeRoot,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Center(
                child: _PreviewSurfaceFrame(
                  host: _previewHost,
                  tileSize: d.tileSize,
                  widgetSize: d.widgetSize,
                  child: KitModRenderer(
                    spec: d,
                    host: _previewHost,
                    useMockData: _mockData,
                    showDiagnostics: true,
                    selectedNodeId: _selectedNodeId,
                    onSelectNode: _selectNode,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Breadcrumb path
              Wrap(
                spacing: 4,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  for (var i = 0; i < breadcrumb.length; i++) ...<Widget>[
                    if (i > 0)
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 14,
                        color: theme.colors.textTertiary,
                      ),
                    Pressable(
                      onTap: () => _selectNode(breadcrumb[i].id),
                      scale: 0.96,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: breadcrumb[i].id == _selectedNodeId
                              ? style.accent(theme).withValues(alpha: 0.18)
                              : theme.colors.textPrimary.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${zh ? breadcrumb[i].kind.zhLabel : breadcrumb[i].kind.label} (${breadcrumb[i].id})',
                          style: KitSettingsType.note(
                            context,
                            color: breadcrumb[i].id == _selectedNodeId
                                ? style.accent(theme)
                                : theme.colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Mode tabs: Quick / Structure / JSON
        Center(
          child: KitSegmentedControl<_EditorTab>(
            value: _tab,
            options: <KitSegmentOption<_EditorTab>>[
              KitSegmentOption(
                value: _EditorTab.quick,
                label: zh ? '快捷设置' : 'Quick',
              ),
              KitSegmentOption(
                value: _EditorTab.structure,
                label: zh ? '组件树结构' : 'Structure',
              ),
              KitSegmentOption(
                value: _EditorTab.json,
                label: zh ? 'JSON 源码' : 'JSON',
              ),
            ],
            onChanged: (next) {
              setState(() {
                _tab = next;
                if (next == _EditorTab.json) {
                  _jsonCtrl.text = d.exportJsonString();
                  _jsonError = null;
                }
              });
            },
          ),
        ),
        const SizedBox(height: 14),

        if (_tab == _EditorTab.quick) ..._buildQuickTab(context, d, selected),
        if (_tab == _EditorTab.structure) ..._buildStructureTab(context, d),
        if (_tab == _EditorTab.json) ..._buildJsonTab(context, d),
      ],
    );
  }

  Widget _buildActionPickerSection({
    required BuildContext context,
    required bool zh,
    required String title,
    required KitModAction? action,
    required String defaultArg,
    required ValueChanged<KitModAction?> onChanged,
  }) {
    final kind = action?.kind ?? KitModActionKind.none;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsRow(
          label: title,
          trailing: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final ak in <KitModActionKind>[
                KitModActionKind.none,
                KitModActionKind.shellAction,
                KitModActionKind.shellCommand,
                KitModActionKind.openUrl,
                KitModActionKind.toggleState,
                KitModActionKind.incrementState,
              ])
                KitSettingsChip(
                  label: zh ? ak.zhLabel : ak.label,
                  selected: kind == ak,
                  onTap: () => onChanged(
                    ak == KitModActionKind.none
                        ? null
                        : (action ?? const KitModAction()).copyWith(kind: ak),
                  ),
                ),
            ],
          ),
        ),
        if (action != null && action.kind == KitModActionKind.shellAction)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final act in kitActions.specs)
                  KitSettingsChip(
                    label: act.label(chinese: zh),
                    selected:
                        KitActionRegistry.normalizeId(action.target) == act.id,
                    onTap: () {
                      final nextArg = switch (act.id) {
                        'system.volume_adjust' || 'system.brightness_adjust' =>
                          action.arg.isEmpty ? defaultArg : action.arg,
                        'workspace.switch' =>
                          action.arg.isEmpty
                              ? (defaultArg.startsWith('-') ? 'prev' : 'next')
                              : action.arg,
                        _ => action.arg,
                      };
                      onChanged(
                        action.copyWith(
                          kind: KitModActionKind.shellAction,
                          target: act.id,
                          arg: nextArg,
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
      ],
    );
  }

}
