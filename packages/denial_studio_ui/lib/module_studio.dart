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

  KitModNode _defaultNodeFor(KitModNodeKind kind) {
    final id = _freshNodeId(kind);
    return switch (kind) {
      KitModNodeKind.row => KitModNode(id: id, kind: kind, gap: 6, align: 'center'),
      KitModNodeKind.column => KitModNode(id: id, kind: kind, gap: 6),
      KitModNodeKind.card => KitModNode(
        id: id,
        kind: kind,
        bgRole: 'surface',
        padding: 10,
        radius: 14,
        gap: 6,
      ),
      KitModNodeKind.stack => KitModNode(id: id, kind: kind, align: 'center'),
      KitModNodeKind.grid => KitModNode(id: id, kind: kind, columns: 2, gap: 6),
      KitModNodeKind.scroll => KitModNode(id: id, kind: kind, gap: 6),
      KitModNodeKind.canvas => KitModNode(
        id: id,
        kind: kind,
        width: 160,
        height: 96,
      ),
      KitModNodeKind.tileGrid => KitModNode(
        id: id,
        kind: kind,
        columns: 4,
        gap: 10,
      ),
      KitModNodeKind.spacer => KitModNode(id: id, kind: kind, width: 8, height: 8),
      KitModNodeKind.divider => KitModNode(id: id, kind: kind, height: 1),
      KitModNodeKind.text => KitModNode(
        id: id,
        kind: kind,
        text: '{{time.hhmm}}',
        fontSize: 13,
      ),
      KitModNodeKind.icon => KitModNode(
        id: id,
        kind: kind,
        icon: 'sparkles',
        colorRole: 'accent',
      ),
      KitModNodeKind.image => KitModNode(
        id: id,
        kind: kind,
        width: 36,
        height: 36,
        radius: 8,
      ),
      KitModNodeKind.ring => KitModNode(
        id: id,
        kind: kind,
        valueExpr: '{{system.cpu}}',
        text: '{{system.cpu}}%',
        width: 48,
        height: 48,
        colorRole: 'accent',
      ),
      KitModNodeKind.bar => KitModNode(
        id: id,
        kind: kind,
        valueExpr: '{{system.ram}}',
        colorRole: 'accent',
      ),
      KitModNodeKind.chart => KitModNode(
        id: id,
        kind: kind,
        seriesExpr: 'system.cpuHistory',
        height: 32,
        colorRole: 'accent',
      ),
      KitModNodeKind.list => KitModNode(
        id: id,
        kind: kind,
        seriesExpr: 'system.cpuHistory',
        itemTemplate: KitModNode(
          id: '${id}_item',
          kind: KitModNodeKind.text,
          text: '• {{item}}',
        ),
      ),
      KitModNodeKind.button => KitModNode(
        id: id,
        kind: kind,
        text: 'Action',
        icon: 'bolt.fill',
        onTap: const KitModAction(
          kind: KitModActionKind.incrementState,
          key: 'count',
          delta: 1,
        ),
      ),
      KitModNodeKind.toggle => KitModNode(
        id: id,
        kind: kind,
        text: 'Switch',
        valueExpr: 'state.active',
        onChanged: const KitModAction(
          kind: KitModActionKind.toggleState,
          key: 'active',
        ),
      ),
      KitModNodeKind.slider => KitModNode(
        id: id,
        kind: kind,
        valueExpr: 'state.count',
        maxValue: 100,
        onChanged: const KitModAction(
          kind: KitModActionKind.setStateValue,
          key: 'count',
        ),
      ),
      KitModNodeKind.popover => KitModNode(
        id: id,
        kind: kind,
        text: 'Details',
        icon: 'info.circle',
        onTap: const KitModAction(kind: KitModActionKind.openPopover),
        popoverContent: KitModNode(
          id: '${id}_pop',
          kind: KitModNodeKind.column,
          children: <KitModNode>[
            KitModNode(
              id: '${id}_pop_txt',
              kind: KitModNodeKind.text,
              text: 'CPU {{system.cpu}}% / RAM {{system.ram}}%',
            ),
          ],
        ),
      ),
      KitModNodeKind.expandable => KitModNode(
        id: id,
        kind: kind,
        text: 'More Options',
        icon: 'chevron.right',
        children: <KitModNode>[
          KitModNode(
            id: '${id}_body',
            kind: KitModNodeKind.text,
            text: 'Collapsible details',
          ),
        ],
      ),
      KitModNodeKind.tabs => KitModNode(
        id: id,
        kind: kind,
        children: <KitModNode>[
          KitModNode(
            id: '${id}_tab1',
            kind: KitModNodeKind.column,
            text: 'Tab 1',
            children: <KitModNode>[
              KitModNode(
                id: '${id}_t1_txt',
                kind: KitModNodeKind.text,
                text: 'First tab content',
              ),
            ],
          ),
          KitModNode(
            id: '${id}_tab2',
            kind: KitModNodeKind.column,
            text: 'Tab 2',
            children: <KitModNode>[
              KitModNode(
                id: '${id}_t2_txt',
                kind: KitModNodeKind.text,
                text: 'Second tab content',
              ),
            ],
          ),
        ],
      ),
      KitModNodeKind.input => KitModNode(
        id: id,
        kind: kind,
        text: 'Filter...',
        icon: 'magnifyingglass',
        valueExpr: 'query',
      ),
      KitModNodeKind.dropZone => KitModNode(
        id: id,
        kind: kind,
        padding: 12,
        children: <KitModNode>[
          KitModNode(
            id: '${id}_hint',
            kind: KitModNodeKind.text,
            text: 'Drop files here',
          ),
        ],
      ),
      KitModNodeKind.markdown => KitModNode(
        id: id,
        kind: kind,
        text: '# Heading\n\nBody text',
      ),
      KitModNodeKind.select => KitModNode(
        id: id,
        kind: kind,
        options: const <Map<String, Object?>>[
          <String, Object?>{'value': 'a', 'label': 'Option A'},
        ],
        selectedValue: 'a',
      ),
      KitModNodeKind.atom => KitModNode(
        id: id,
        kind: kind,
        atomId: kitModAtoms.all.isNotEmpty
            ? kitModAtoms.all.first.id
            : 'audio.slider',
        icon: kitModAtoms.all.isNotEmpty
            ? kitModAtoms.all.first.icon
            : 'speaker.wave.3.fill',
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    if (_draft != null) {
      return _buildEditor(context);
    }
    return _buildGallery(context);
  }

  Widget _buildGallery(BuildContext context) {
    final zh = kitIsChinese(context);
    final saved = kitModules.all;
    final blueprints = _galleryFilter == null
        ? KitModBlueprints.all
        : <KitModSpec>[
            for (final bp in KitModBlueprints.all)
              if (bp.hosts.contains(_galleryFilter)) bp,
          ];

    return KitSettingsScrollView(
      children: <Widget>[
        KitSettingsSection(
          title: zh ? '开始创作' : 'CREATE',
          note: zh
              ? '创建一次即可投放到顶栏、程序坞、控制中心或通知中心桌面小组件。'
              : 'Author once and deploy to Menu Bar, Dock, Control Centre, or Widgets.',
          children: <Widget>[
            KitSettingsRow(
              label: zh ? '新建自定义模块' : 'New Module',
              note: zh
                  ? '从空白画布开始自由拼装任意组件、数据与动作'
                  : 'Start with a clean declarative tree and live bindings',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  KitSettingsButton(
                    label: zh ? '导入 JSON' : 'Import JSON',
                    icon: Icons.download_rounded,
                    onTap: () => setState(() => _showImport = !_showImport),
                  ),
                  const SizedBox(width: 8),
                  KitSettingsButton(
                    label: zh ? '新建空白模块' : 'New Blank',
                    icon: Icons.add_rounded,
                    primary: true,
                    onTap: _createBlank,
                  ),
                ],
              ),
            ),
            if (_showImport)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _MultilineJsonBox(
                      controller: _importCtrl,
                      hint: zh
                          ? '在此粘贴导出的模块 JSON 配置…'
                          : 'Paste exported module JSON here…',
                    ),
                    if (_importError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          _importError!,
                          style: KitSettingsType.caption(
                            context,
                            color: const Color(0xffff453a),
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        KitSettingsButton(
                          label: zh ? '从剪贴板读取' : 'Paste',
                          icon: Icons.content_paste_rounded,
                          onTap: () async {
                            final clip = await Clipboard.getData('text/plain');
                            if (clip?.text != null && mounted) {
                              setState(() {
                                _importCtrl.text = clip!.text!;
                                _importError = null;
                              });
                            }
                          },
                        ),
                        const SizedBox(width: 8),
                        KitSettingsButton(
                          label: zh ? '解析并打开编辑器' : 'Import & Edit',
                          primary: true,
                          onTap: () {
                            final parsed = KitModSpec.importJsonString(
                              _importCtrl.text,
                            );
                            if (parsed.spec == null) {
                              setState(() => _importError = parsed.error);
                              return;
                            }
                            final imported = parsed.spec!.copyWith(
                              id: kitModules.byId(parsed.spec!.id) != null
                                  ? kitModules.freshId(parsed.spec!.name)
                                  : parsed.spec!.id,
                            );
                            _showImport = false;
                            _importCtrl.clear();
                            _importError = null;
                            _openEditor(imported);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        KitSettingsSection(
          title: zh ? '我的自定义模块 (${saved.length})' : 'MY MODULES (${saved.length})',
          children: <Widget>[
            if (saved.isEmpty)
              KitSettingsRow(
                label: zh ? '还没有自定义模块' : 'No custom modules yet',
                note: zh
                    ? '点击上方「新建空白模块」或从下方蓝图模板库一键克隆。'
                    : 'Click New Blank above or clone any blueprint below.',
                trailing: const SizedBox.shrink(),
              )
            else
              for (final spec in saved)
                _SavedModuleRow(
                  spec: spec,
                  onEdit: () => _openEditor(spec),
                  onDuplicate: () {
                    final dup = spec.copyWith(
                      id: kitModules.freshId(spec.name),
                      name: '${spec.name} (Copy)',
                    );
                    kitModules.upsert(dup);
                    syncKitDeclarativeModules();
                  },
                  onCopyJson: () async {
                    await Clipboard.setData(
                      ClipboardData(text: spec.exportJsonString()),
                    );
                    if (mounted) {
                      setState(() {
                        _statusMessage = zh
                            ? '已复制「${spec.name}」的 JSON 到剪贴板'
                            : 'Copied JSON for "${spec.name}"';
                      });
                    }
                  },
                  onDelete: () {
                    kitModules.remove(spec.id);
                    syncKitDeclarativeModules();
                  },
                ),
          ],
        ),
        if (_statusMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              _statusMessage!,
              style: KitSettingsType.caption(
                context,
                color: KitStyle.of(context).accent(context.shellTheme),
              ),
            ),
          ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Row(
            children: <Widget>[
              Text(
                zh ? '蓝图模板库 (${blueprints.length})' : 'BLUEPRINTS (${blueprints.length})',
                style: KitSettingsType.sectionTitle(context),
              ),
              const Spacer(),
            ],
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            KitSettingsChip(
              label: zh ? '全部' : 'All',
              selected: _galleryFilter == null,
              onTap: () => setState(() => _galleryFilter = null),
            ),
            for (final h in KitModHost.values)
              KitSettingsChip(
                label: zh ? h.zhLabel : h.label,
                selected: _galleryFilter == h,
                onTap: () => setState(() => _galleryFilter = h),
              ),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoCol = constraints.maxWidth >= 520;
            final cardW = twoCol
                ? (constraints.maxWidth - 12) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: <Widget>[
                for (final bp in blueprints)
                  SizedBox(
                    width: cardW,
                    child: _BlueprintCard(
                      spec: bp,
                      onClone: () => _cloneFromBlueprint(bp),
                    ),
                  ),
              ],
            );
          },
        ),
        if (kitModAtoms.all.isNotEmpty) ...<Widget>[
          const SizedBox(height: 18),
          KitSettingsSection(
            title: zh
                ? '克隆内置系统组件 (${kitModAtoms.all.length})'
                : 'CLONE NATIVE COMPONENTS (${kitModAtoms.all.length})',
            note: zh
                ? '一键把任意内置滑块、开关、播放器或日历包装成可自由拼装与改样的自定义模块。'
                : 'Clone any native slider, toggle, player, or calendar into an editable multi-surface module.',
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final atom in kitModAtoms.all)
                      KitSettingsButton(
                        label: zh ? atom.zhLabel : atom.label,
                        icon: kitModIconForName(atom.icon),
                        onTap: () => _cloneFromAtom(atom),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
        if (widget.showBuiltInPanelCloner) ...<Widget>[
        const SizedBox(height: 18),
        KitSettingsSection(
          title: zh
              ? '克隆并改造预设面板与弹层'
              : 'CUSTOMIZE PRESET PANELS & POPOVERS',
          note: zh
              ? '先选目标预设（默认当前预设），即可一键克隆其控制中心、通知中心、程序坞应用右键菜单或 6 个系统弹层并可视化编辑。'
              : 'Pick a preset (defaults to active) to clone and edit its Control Center, Notification Center, Dock App Menu, or any of the 6 detail popovers.',
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final arch in KitShellArchetype.values)
                    KitSettingsChip(
                      label: arch.label,
                      selected: _cloneArchetype == arch,
                      onTap: () => setState(() => _cloneArchetype = arch),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  KitSettingsButton(
                    label: () {
                      registerCoreShellManifests();
                      final custom = shellManifestRegistry
                          .hasUserSurfaceOverride(
                            _cloneArchetype.name,
                            'primaryPanel',
                          );
                      return zh
                          ? '${_cloneArchetype.label} 控制中心${custom ? '（已自定）' : ''}'
                          : '${_cloneArchetype.label} Control Centre${custom ? ' (Custom)' : ''}';
                    }(),
                    icon: kitModIconForName('slider.horizontal.3'),
                    primary: shellManifestRegistry.hasUserSurfaceOverride(
                      _cloneArchetype.name,
                      'primaryPanel',
                    ),
                    onTap: () {
                      registerCoreShellManifests();
                      final cloned = shellManifestRegistry.cloneSurfaceToUser(
                        _cloneArchetype.name,
                        'primaryPanel',
                      );
                      if (cloned != null) _openEditor(cloned);
                    },
                  ),
                  KitSettingsButton(
                    label: () {
                      registerCoreShellManifests();
                      final custom = shellManifestRegistry
                          .hasUserSurfaceOverride(
                            _cloneArchetype.name,
                            'notificationPanel',
                          );
                      return zh
                          ? '${_cloneArchetype.label} 通知中心${custom ? '（已自定）' : ''}'
                          : '${_cloneArchetype.label} Notification Centre${custom ? ' (Custom)' : ''}';
                    }(),
                    icon: kitModIconForName('bell.fill'),
                    primary: shellManifestRegistry.hasUserSurfaceOverride(
                      _cloneArchetype.name,
                      'notificationPanel',
                    ),
                    onTap: () {
                      registerCoreShellManifests();
                      final cloned = shellManifestRegistry.cloneSurfaceToUser(
                        _cloneArchetype.name,
                        'notificationPanel',
                      );
                      if (cloned != null) _openEditor(cloned);
                    },
                  ),
                  KitSettingsButton(
                    label: zh
                        ? '${_cloneArchetype.label} Dock 应用菜单${PresetDockMenuPacks.hasUserOverride(_cloneArchetype) ? '（已自定）' : ''}'
                        : '${_cloneArchetype.label} Dock App Menu${PresetDockMenuPacks.hasUserOverride(_cloneArchetype) ? ' (Custom)' : ''}',
                    icon: kitModIconForName('square.stack.3d.up'),
                    primary: PresetDockMenuPacks.hasUserOverride(
                      _cloneArchetype,
                    ),
                    onTap: () {
                      final cloned = PresetDockMenuPacks.cloneToUser(
                        _cloneArchetype,
                      );
                      _openEditor(cloned);
                    },
                  ),
                  KitSettingsButton(
                    label: zh
                        ? '${_cloneArchetype.label} Dock 分隔线菜单${PresetDockSystemMenuPacks.hasUserOverride(_cloneArchetype) ? '（已自定）' : ''}'
                        : '${_cloneArchetype.label} Dock Menu${PresetDockSystemMenuPacks.hasUserOverride(_cloneArchetype) ? ' (Custom)' : ''}',
                    icon: kitModIconForName('dock.rectangle'),
                    primary: PresetDockSystemMenuPacks.hasUserOverride(
                      _cloneArchetype,
                    ),
                    onTap: () {
                      final cloned = PresetDockSystemMenuPacks.cloneToUser(
                        _cloneArchetype,
                      );
                      _openEditor(cloned);
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final kind in KitPopoverKind.values)
                    KitSettingsButton(
                      label: zh
                          ? '${kind.zhLabel}弹层${PresetPopoverPacks.hasUserOverride(kind, _cloneArchetype) ? '（已自定）' : ''}'
                          : '${kind.label}${PresetPopoverPacks.hasUserOverride(kind, _cloneArchetype) ? ' (Custom)' : ''}',
                      icon: kitModIconForName(kind.icon),
                      primary: PresetPopoverPacks.hasUserOverride(
                        kind,
                        _cloneArchetype,
                      ),
                      onTap: () {
                        final cloned = PresetPopoverPacks.cloneToUser(
                          kind,
                          _cloneArchetype,
                        );
                        _openEditor(cloned);
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
        ],
      ],
    );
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
              onTap: () => setState(() => _draft = null),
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
