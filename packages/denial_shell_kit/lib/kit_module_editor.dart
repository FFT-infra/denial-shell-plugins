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
import 'package:flutter/widgets.dart';

import 'glass_card.dart';
import 'kit_action_registry.dart';
import 'kit_controls.dart';
import 'kit_l10n.dart';
import 'kit_module_runtime.dart';
import 'kit_module_schema.dart';
import 'kit_pressable.dart';
import 'kit_settings.dart';
import 'kit_settings_ui.dart';
import 'kit_style.dart';
import 'kit_tiles.dart' show KitTileSize;
import 'kit_widgets.dart' show KitWidgetSize;

bool _studioRegistered = false;

/// Registers the Shell Settings page `shell.modules` ("Custom Modules" / "自定义模块").
void registerKitModuleStudioPage() {
  if (_studioRegistered) return;
  _studioRegistered = true;
  kitSettingsPages.register(<KitSettingsPage>[
    KitSettingsPage(
      id: 'shell.modules',
      groupId: 'shell',
      readable: false,
      title: (context) => kitTr(context, 'Custom Modules'),
      group: (context) => kitTr(context, 'Shell'),
      subtitle: (context) => kitIsChinese(context)
          ? '可视化工坊：所见即所得组装顶栏、程序坞、控制中心与桌面小组件'
          : 'Visual WYSIWYG composer for Bar, Dock, Control Centre & Widgets',
      keywords: const <String>[
        'custom',
        'module',
        'studio',
        'blueprint',
        'widget',
        'tile',
        'bar',
        'json',
        '自定义',
        '模块',
        '工坊',
        '组件',
        '模板',
        '蓝图',
        '编辑',
      ],
      icon: Icons.widgets_rounded,
      colour: const Color(0xff5e5ce6),
      order: 60,
      builder: (_) => const KitModStudioPage(),
    ),
  ]);
}

/// Progressive WYSIWYG Module Studio embedded inside Shell Settings (`shell.modules`).
class KitModStudioPage extends StatefulWidget {
  const KitModStudioPage({super.key});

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

  @override
  void initState() {
    super.initState();
    kitModules.addListener(_onRegistryChanged);
    syncKitDeclarativeModules();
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
              text: '{{time.hhmm}} · CPU {{system.cpu}}%',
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
              text: 'CPU {{system.cpu}}% · RAM {{system.ram}}%',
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
              onTap: _undo.isNotEmpty ? _doUndo : () {},
            ),
            const SizedBox(width: 6),
            KitSettingsButton(
              label: zh ? '重做' : 'Redo',
              icon: Icons.redo_rounded,
              onTap: _redo.isNotEmpty ? _doRedo : () {},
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

  List<Widget> _buildQuickTab(
    BuildContext context,
    KitModSpec d,
    KitModNode node,
  ) {
    final zh = kitIsChinese(context);
    final selectedAction = node.onTap;
    final atoms = kitModAtoms.all;
    return <Widget>[
      KitSettingsSection(
        title: zh ? '模块基本信息与投放位置' : 'MODULE IDENTITY & SURFACES',
        children: <Widget>[
          KitSettingsRow(
            label: zh ? '名称' : 'Name',
            trailing: SizedBox(
              width: 240,
              child: KitSettingsTextField(
                controller: _nameCtrl,
                autofocus: false,
                hint: zh ? '输入模块名称' : 'Module title',
                onSubmitted: () => _mutateDraft(
                  d.copyWith(name: _nameCtrl.text.trim().isEmpty ? d.name : _nameCtrl.text.trim()),
                ),
              ),
            ),
          ),
          KitSettingsRow(
            label: zh ? '简介' : 'Description',
            trailing: SizedBox(
              width: 240,
              child: KitSettingsTextField(
                controller: _descCtrl,
                autofocus: false,
                maxLength: 80,
                hint: zh ? '可选说明' : 'Optional description',
                onSubmitted: () => _mutateDraft(
                  d.copyWith(description: _descCtrl.text.trim()),
                ),
              ),
            ),
          ),
          KitSettingsRow(
            label: zh ? '允许放置的位置' : 'Target Surfaces',
            trailing: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final h in KitModHost.values)
                  KitSettingsChip(
                    label: zh ? h.zhLabel : h.label,
                    selected: d.hosts.contains(h),
                    onTap: () {
                      final next = Set<KitModHost>.of(d.hosts);
                      if (next.contains(h) && next.length > 1) {
                        next.remove(h);
                      } else {
                        next.add(h);
                      }
                      _mutateDraft(d.copyWith(hosts: next));
                    },
                  ),
              ],
            ),
          ),
          if (d.hosts.contains(KitModHost.controlCenter))
            KitSettingsSegmentedRow<KitTileSize>(
              label: zh ? '控制中心默认尺寸' : 'Control Centre Size',
              value: d.tileSize,
              options: <KitSegmentOption<KitTileSize>>[
                for (final sz in KitTileSize.values)
                  KitSegmentOption(value: sz, label: sz.code),
              ],
              onChanged: (sz) => _mutateDraft(d.copyWith(tileSize: sz)),
            ),
          if (d.hosts.contains(KitModHost.widget))
            KitSettingsSegmentedRow<KitWidgetSize>(
              label: zh ? '小组件默认尺寸' : 'Widget Size',
              value: d.widgetSize,
              options: <KitSegmentOption<KitWidgetSize>>[
                KitSegmentOption(
                  value: KitWidgetSize.small,
                  label: zh ? '小 (2x2)' : 'Small',
                ),
                KitSegmentOption(
                  value: KitWidgetSize.medium,
                  label: zh ? '中 (4x2)' : 'Medium',
                ),
                KitSegmentOption(
                  value: KitWidgetSize.large,
                  label: zh ? '大 (4x4)' : 'Large',
                ),
              ],
              onChanged: (sz) => _mutateDraft(d.copyWith(widgetSize: sz)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  zh ? '代表图标' : 'Module Icon',
                  style: KitSettingsType.rowLabel(context),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final iconName in _commonIcons)
                      KitSettingsChip(
                        label: '',
                        icon: kitModIconForName(iconName),
                        selected: d.icon == iconName,
                        onTap: () => _mutateDraft(d.copyWith(icon: iconName)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),

      // Selected Node Inspector
      KitSettingsSection(
        title: zh
            ? '当前选中组件 · ${node.kind.zhLabel} (${node.id})'
            : 'SELECTED NODE · ${node.kind.label} (${node.id})',
        children: <Widget>[
          if (node.kind == KitModNodeKind.atom)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    zh
                        ? '原生系统能力组件 (${node.atomId})'
                        : 'Native Capability Component (${node.atomId})',
                    style: KitSettingsType.rowLabel(context),
                  ),
                  const SizedBox(height: 8),
                  if (atoms.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: <Widget>[
                        for (final atom in atoms)
                          KitSettingsChip(
                            label: zh ? atom.zhLabel : atom.label,
                            icon: kitModIconForName(atom.icon),
                            selected: node.atomId == atom.id,
                            onTap: () => _mutateSelectedNode(
                              (n) => n.copyWith(
                                atomId: atom.id,
                                icon: atom.icon,
                              ),
                            ),
                          ),
                      ],
                    )
                  else
                    Text(
                      zh
                          ? '当前标识: ${node.atomId}'
                          : 'Registered atom ID: ${node.atomId}',
                      style: KitSettingsType.note(context),
                    ),
                ],
              ),
            ),
          if (node.kind == KitModNodeKind.text ||
              node.kind == KitModNodeKind.button ||
              node.kind == KitModNodeKind.toggle ||
              node.kind == KitModNodeKind.ring ||
              node.kind == KitModNodeKind.popover)
            KitSettingsRow(
              label: zh ? '显示文字 / 模板' : 'Text / Template',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SizedBox(
                    width: 210,
                    child: KitSettingsTextField(
                      controller: _textCtrl,
                      autofocus: false,
                      maxLength: 120,
                      hint: zh ? '支持 {{变量}} 占位符' : 'Supports {{path}}',
                      onSubmitted: () => _mutateSelectedNode(
                        (n) => n.copyWith(text: _textCtrl.text),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  KitSettingsButton(
                    label: zh ? '应用' : 'Set',
                    onTap: () => _mutateSelectedNode(
                      (n) => n.copyWith(text: _textCtrl.text),
                    ),
                  ),
                ],
              ),
            ),
          if (node.kind == KitModNodeKind.ring ||
              node.kind == KitModNodeKind.bar ||
              node.kind == KitModNodeKind.toggle ||
              node.kind == KitModNodeKind.slider)
            KitSettingsRow(
              label: zh ? '数值绑定表达式' : 'Value Expression',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SizedBox(
                    width: 210,
                    child: KitSettingsTextField(
                      controller: _valueExprCtrl,
                      autofocus: false,
                      maxLength: 80,
                      hint: '{{system.cpu}} / state.count',
                      onSubmitted: () => _mutateSelectedNode(
                        (n) => n.copyWith(valueExpr: _valueExprCtrl.text.trim()),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  KitSettingsButton(
                    label: zh ? '应用' : 'Set',
                    onTap: () => _mutateSelectedNode(
                      (n) => n.copyWith(valueExpr: _valueExprCtrl.text.trim()),
                    ),
                  ),
                ],
              ),
            ),
          if (node.kind == KitModNodeKind.chart ||
              node.kind == KitModNodeKind.list)
            KitSettingsRow(
              label: zh ? '数组序列绑定' : 'Series / List Path',
              trailing: SizedBox(
                width: 230,
                child: KitSettingsTextField(
                  controller: _seriesExprCtrl,
                  autofocus: false,
                  maxLength: 80,
                  hint: 'system.cpuHistory',
                  onSubmitted: () => _mutateSelectedNode(
                    (n) => n.copyWith(seriesExpr: _seriesExprCtrl.text.trim()),
                  ),
                ),
              ),
            ),
          if (node.kind == KitModNodeKind.image)
            KitSettingsRow(
              label: zh ? '图片地址 / 变量' : 'Image URL / Binding',
              trailing: SizedBox(
                width: 230,
                child: KitSettingsTextField(
                  controller: _imageUrlCtrl,
                  autofocus: false,
                  maxLength: 200,
                  hint: '{{media.artUrl}}',
                  onSubmitted: () => _mutateSelectedNode(
                    (n) => n.copyWith(imageUrl: _imageUrlCtrl.text.trim()),
                  ),
                ),
              ),
            ),
          if (node.kind == KitModNodeKind.icon ||
              node.kind == KitModNodeKind.button ||
              node.kind == KitModNodeKind.popover)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    zh ? '组件图标（点选）' : 'Node Icon',
                    style: KitSettingsType.rowLabel(context),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final ic in _commonIcons)
                        KitSettingsChip(
                          label: '',
                          icon: kitModIconForName(ic),
                          selected: node.icon == ic,
                          onTap: () => _mutateSelectedNode(
                            (n) => n.copyWith(icon: ic),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          KitSettingsRow(
            label: zh ? '显示条件 (visibleWhen)' : 'Visibility Condition',
            trailing: SizedBox(
              width: 230,
              child: KitSettingsTextField(
                controller: _visibleWhenCtrl,
                autofocus: false,
                maxLength: 100,
                hint: 'system.cpu >= 50',
                onSubmitted: () => _mutateSelectedNode(
                  (n) => n.copyWith(visibleWhen: _visibleWhenCtrl.text.trim()),
                ),
              ),
            ),
          ),

          // Point-and-click variable binding picker!
          if (node.kind != KitModNodeKind.atom)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    zh
                        ? '一键插入实时数据变量（点选即绑定，无需手写代码）'
                        : 'Click-to-Bind Live Telemetry Variables',
                    style: KitSettingsType.rowLabel(context),
                  ),
                  const SizedBox(height: 6),
                  for (final group in kitModBuiltinBindings) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 4),
                      child: Text(
                        zh ? group.zhGroup : group.group,
                        style: KitSettingsType.note(context),
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: <Widget>[
                        for (final item in group.items)
                          KitSettingsChip(
                            label: zh ? item.zhLabel : item.label,
                            selected:
                                node.valueExpr.contains(item.path) ||
                                node.text.contains(item.path) ||
                                node.seriesExpr.contains(item.path),
                            onTap: () {
                              final token = '{{${item.path}}}';
                              if (node.kind == KitModNodeKind.chart ||
                                  node.kind == KitModNodeKind.list) {
                                _mutateSelectedNode(
                                  (n) => n.copyWith(seriesExpr: item.path),
                                  syncText: true,
                                );
                              } else if (node.kind == KitModNodeKind.ring ||
                                  node.kind == KitModNodeKind.bar ||
                                  node.kind == KitModNodeKind.slider ||
                                  node.kind == KitModNodeKind.toggle) {
                                _mutateSelectedNode(
                                  (n) => n.copyWith(
                                    valueExpr: token,
                                    text: node.kind == KitModNodeKind.ring &&
                                            n.text.isEmpty
                                        ? token
                                        : n.text,
                                  ),
                                  syncText: true,
                                );
                              } else {
                                _mutateSelectedNode(
                                  (n) => n.copyWith(
                                    text: n.text.isEmpty ? token : '${n.text} $token',
                                  ),
                                  syncText: true,
                                );
                              }
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

          // Styling & spacing controls
          KitSettingsRow(
            label: zh ? '前景色角色' : 'Foreground Color',
            trailing: Wrap(
              spacing: 6,
              children: <Widget>[
                for (final r in <(String, String)>[
                  ('primary', zh ? '主色' : 'Ink'),
                  ('secondary', zh ? '次色' : 'Muted'),
                  ('accent', zh ? '强调色' : 'Accent'),
                  ('green', zh ? '绿' : 'Green'),
                  ('orange', zh ? '橙' : 'Orange'),
                  ('red', zh ? '红' : 'Red'),
                ])
                  KitSettingsChip(
                    label: r.$2,
                    selected: node.colorRole == r.$1,
                    onTap: () => _mutateSelectedNode(
                      (n) => n.copyWith(colorRole: r.$1),
                    ),
                  ),
              ],
            ),
          ),
          KitSettingsRow(
            label: zh ? '背景板样式' : 'Background',
            trailing: Wrap(
              spacing: 6,
              children: <Widget>[
                for (final r in <(String, String)>[
                  ('none', zh ? '透明' : 'None'),
                  ('surface', zh ? '面板' : 'Surface'),
                  ('pill', zh ? '胶囊' : 'Pill'),
                  ('accent', zh ? '强调淡色' : 'Tint'),
                ])
                  KitSettingsChip(
                    label: r.$2,
                    selected: node.bgRole == r.$1,
                    onTap: () => _mutateSelectedNode(
                      (n) => n.copyWith(bgRole: r.$1),
                    ),
                  ),
              ],
            ),
          ),
          if (node.kind == KitModNodeKind.text ||
              node.kind == KitModNodeKind.button ||
              node.kind == KitModNodeKind.toggle ||
              node.kind == KitModNodeKind.ring) ...<Widget>[
            KitSettingsSlider(
              label: zh ? '文字字号' : 'Font Size',
              value: (node.fontSize ?? 13).clamp(9, 36),
              min: 9,
              max: 36,
              step: 1,
              commitOnRelease: false,
              text: (v) => '${v.round()} px',
              onChanged: (v) =>
                  _mutateSelectedNode((n) => n.copyWith(fontSize: v.roundToDouble())),
            ),
            KitSettingsRow(
              label: zh ? '字重' : 'Font Weight',
              trailing: Wrap(
                spacing: 6,
                children: <Widget>[
                  for (final w in <(String, String)>[
                    ('normal', zh ? '常规' : 'Normal'),
                    ('medium', zh ? '中等' : 'Medium'),
                    ('semibold', zh ? '半粗' : 'Semibold'),
                    ('bold', zh ? '粗体' : 'Bold'),
                  ])
                    KitSettingsChip(
                      label: w.$2,
                      selected: node.fontWeight == w.$1,
                      onTap: () => _mutateSelectedNode(
                        (n) => n.copyWith(fontWeight: w.$1),
                      ),
                    ),
                ],
              ),
            ),
          ],
          KitSettingsSlider(
            label: zh ? '圆角半径' : 'Corner Radius',
            value: (node.radius ?? 10).clamp(0, 28),
            min: 0,
            max: 28,
            step: 2,
            commitOnRelease: false,
            text: (v) => '${v.round()} px',
            onChanged: (v) =>
                _mutateSelectedNode((n) => n.copyWith(radius: v.roundToDouble())),
          ),
          KitSettingsSlider(
            label: zh ? '内边距' : 'Padding',
            value: node.padding.clamp(0, 24),
            min: 0,
            max: 24,
            step: 2,
            commitOnRelease: false,
            text: (v) => '${v.round()} px',
            onChanged: (v) =>
                _mutateSelectedNode((n) => n.copyWith(padding: v.roundToDouble())),
          ),
          KitSettingsSlider(
            label: zh ? '子项间距' : 'Child Gap',
            value: node.gap.clamp(0, 24),
            min: 0,
            max: 24,
            step: 2,
            commitOnRelease: false,
            text: (v) => '${v.round()} px',
            onChanged: (v) =>
                _mutateSelectedNode((n) => n.copyWith(gap: v.roundToDouble())),
          ),
          KitSettingsRow(
            label: zh ? '对齐方式' : 'Align',
            trailing: Wrap(
              spacing: 6,
              children: <Widget>[
                for (final a in <(String, String)>[
                  ('start', zh ? '靠前' : 'Start'),
                  ('center', zh ? '居中' : 'Center'),
                  ('end', zh ? '靠后' : 'End'),
                  ('stretch', zh ? '拉伸' : 'Stretch'),
                ])
                  KitSettingsChip(
                    label: a.$2,
                    selected: node.align == a.$1,
                    onTap: () => _mutateSelectedNode(
                      (n) => n.copyWith(align: a.$1),
                    ),
                  ),
              ],
            ),
          ),

          // Interaction / Action configuration
          _buildActionPickerSection(
            context: context,
            zh: zh,
            title: zh ? '点击交互动作' : 'Tap Action',
            action: selectedAction,
            defaultArg: '',
            onChanged: (next) => _mutateSelectedNode(
              (n) => n.copyWith(
                clearOnTap: next == null,
                onTap: next,
              ),
              syncText: true,
            ),
          ),
          if (selectedAction != null &&
              (selectedAction.kind == KitModActionKind.shellCommand ||
                  selectedAction.kind == KitModActionKind.openUrl))
            KitSettingsRow(
              label: selectedAction.kind == KitModActionKind.openUrl
                  ? 'URL'
                  : (zh ? 'Shell 命令' : 'Command'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SizedBox(
                    width: 210,
                    child: KitSettingsTextField(
                      controller: _actionTargetCtrl,
                      autofocus: false,
                      maxLength: 200,
                      hint: selectedAction.kind == KitModActionKind.openUrl
                          ? 'https://...'
                          : 'alacritty &',
                      onSubmitted: () => _mutateSelectedNode(
                        (n) => n.copyWith(
                          onTap: (n.onTap ?? const KitModAction()).copyWith(
                            target: _actionTargetCtrl.text.trim(),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  KitSettingsButton(
                    label: zh ? '应用' : 'Set',
                    onTap: () => _mutateSelectedNode(
                      (n) => n.copyWith(
                        onTap: (n.onTap ?? const KitModAction()).copyWith(
                          target: _actionTargetCtrl.text.trim(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          _buildActionPickerSection(
            context: context,
            zh: zh,
            title: zh ? '滚轮上滑动作' : 'Scroll Up',
            action: node.onScrollUp,
            defaultArg: '+5',
            onChanged: (next) => _mutateSelectedNode(
              (n) => n.copyWith(
                clearOnScrollUp: next == null,
                onScrollUp: next,
              ),
            ),
          ),
          _buildActionPickerSection(
            context: context,
            zh: zh,
            title: zh ? '滚轮下滑动作' : 'Scroll Down',
            action: node.onScrollDown,
            defaultArg: '-5',
            onChanged: (next) => _mutateSelectedNode(
              (n) => n.copyWith(
                clearOnScrollDown: next == null,
                onScrollDown: next,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),

      // External Data Sources (Shell / Waybar / HTTP JSON)
      KitSettingsSection(
        title: zh
            ? '外部数据源 (${d.dataSources.length})'
            : 'EXTERNAL DATA SOURCES (${d.dataSources.length})',
        children: <Widget>[
          for (var i = 0; i < d.dataSources.length; i++)
            _DataSourceRow(
              source: d.dataSources[i],
              onChanged: (updated) {
                final list = List<KitModDataSource>.of(d.dataSources);
                list[i] = updated;
                _mutateDraft(d.copyWith(dataSources: list));
              },
              onRemove: () {
                final list = List<KitModDataSource>.of(d.dataSources)
                  ..removeAt(i);
                _mutateDraft(d.copyWith(dataSources: list));
              },
            ),
          KitSettingsRow(
            label: zh ? '添加外部数据源' : 'Add Data Source',
            note: zh
                ? '运行 Shell/Waybar 脚本或定时请求 HTTP JSON 接口，并在文本中使用 {{source.text}}'
                : 'Poll a Shell/Waybar script or HTTP JSON API and bind via {{source.text}}',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KitSettingsButton(
                  label: zh ? '+ Shell 命令' : '+ Shell',
                  onTap: () {
                    final list = List<KitModDataSource>.of(d.dataSources)
                      ..add(
                        KitModDataSource(
                          id: 'cmd_${d.dataSources.length + 1}',
                          kind: KitModDataSourceKind.shell,
                          command: 'uptime -p',
                          intervalSeconds: 30,
                        ),
                      );
                    _mutateDraft(d.copyWith(dataSources: list));
                  },
                ),
                const SizedBox(width: 8),
                KitSettingsButton(
                  label: '+ HTTP',
                  onTap: () {
                    final list = List<KitModDataSource>.of(d.dataSources)
                      ..add(
                        KitModDataSource(
                          id: 'http_${d.dataSources.length + 1}',
                          kind: KitModDataSourceKind.http,
                          url: 'https://wttr.in/?format=%t',
                          intervalSeconds: 300,
                        ),
                      );
                    _mutateDraft(d.copyWith(dataSources: list));
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildStructureTab(BuildContext context, KitModSpec d) {
    final zh = kitIsChinese(context);
    final activeRoot = _activeRoot(d);
    final selected = activeRoot.findById(_selectedNodeId) ?? activeRoot;
    final flat = <({KitModNode node, int depth, KitModNode? parent, int index})>[];
    void walk(KitModNode node, int depth, KitModNode? parent, int index) {
      flat.add((node: node, depth: depth, parent: parent, index: index));
      for (var i = 0; i < node.children.length; i++) {
        walk(node.children[i], depth + 1, node, i);
      }
      if (node.popoverContent != null) {
        walk(node.popoverContent!, depth + 1, node, -1);
      }
      if (node.itemTemplate != null) {
        walk(node.itemTemplate!, depth + 1, node, -2);
      }
    }

    walk(activeRoot, 0, null, 0);

    final targetParent = selected.kind.isContainer ? selected : activeRoot;
    void insertNode(KitModNode child) {
      _mutateDraft(
        _replaceActiveRoot(d, (r) => r.insertChild(targetParent.id, child)),
      );
      _selectNode(child.id);
    }

    final atoms = kitModAtoms.all;
    final blocks = <({String label, KitModNode Function() build})>[
      (
        label: zh ? '统计胶囊 (图标+数值)' : 'Stat Pill',
        build: () => KitModNode(
          id: _freshNodeId(KitModNodeKind.row),
          kind: KitModNodeKind.row,
          bgRole: 'pill',
          padding: 8,
          gap: 6,
          align: 'center',
          children: <KitModNode>[
            KitModNode(
              id: _freshNodeId(KitModNodeKind.icon),
              kind: KitModNodeKind.icon,
              icon: 'cpu',
              colorRole: 'accent',
            ),
            KitModNode(
              id: _freshNodeId(KitModNodeKind.text),
              kind: KitModNodeKind.text,
              text: 'CPU {{system.cpu}}%',
              fontWeight: 'semibold',
            ),
          ],
        ),
      ),
      (
        label: zh ? '环形仪表卡片' : 'Ring Card',
        build: () => KitModNode(
          id: _freshNodeId(KitModNodeKind.card),
          kind: KitModNodeKind.card,
          bgRole: 'surface',
          padding: 10,
          radius: 14,
          gap: 6,
          children: <KitModNode>[
            KitModNode(
              id: _freshNodeId(KitModNodeKind.ring),
              kind: KitModNodeKind.ring,
              valueExpr: '{{system.cpu}}',
              text: '{{system.cpu}}%',
              width: 52,
              height: 52,
              colorRole: 'accent',
            ),
          ],
        ),
      ),
      (
        label: zh ? '进度条行' : 'Progress Tile',
        build: () => KitModNode(
          id: _freshNodeId(KitModNodeKind.column),
          kind: KitModNodeKind.column,
          bgRole: 'surface',
          padding: 10,
          radius: 12,
          gap: 6,
          children: <KitModNode>[
            KitModNode(
              id: _freshNodeId(KitModNodeKind.text),
              kind: KitModNodeKind.text,
              text: 'RAM {{system.ram}}%',
              fontSize: 12,
              fontWeight: 'semibold',
            ),
            KitModNode(
              id: _freshNodeId(KitModNodeKind.bar),
              kind: KitModNodeKind.bar,
              valueExpr: '{{system.ram}}',
              colorRole: 'green',
            ),
          ],
        ),
      ),
      (
        label: zh ? '折线图表卡片' : 'Line Chart Card',
        build: () => KitModNode(
          id: _freshNodeId(KitModNodeKind.card),
          kind: KitModNodeKind.card,
          bgRole: 'surface',
          padding: 10,
          radius: 14,
          gap: 6,
          children: <KitModNode>[
            KitModNode(
              id: _freshNodeId(KitModNodeKind.chart),
              kind: KitModNodeKind.chart,
              seriesExpr: 'system.cpuHistory',
              height: 36,
              colorRole: 'accent',
            ),
          ],
        ),
      ),
    ];

    return <Widget>[
      KitSettingsSection(
        title: zh ? '组件层级树' : 'COMPONENT TREE',
        children: <Widget>[
          for (final entry in flat)
            KitSettingsRow(
              label:
                  '${'  ' * entry.depth}${zh ? entry.node.kind.zhLabel : entry.node.kind.label} · ${entry.node.id}',
              note: entry.node.atomId.isNotEmpty
                  ? entry.node.atomId
                  : (entry.node.text.isNotEmpty ? entry.node.text : null),
              onTap: () => _selectNode(entry.node.id),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (entry.node.id == _selectedNodeId)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: KitSettingsChip(
                        label: zh ? '当前' : 'Selected',
                        selected: true,
                        onTap: () {},
                      ),
                    ),
                  if (entry.parent != null && entry.index > 0)
                    KitSettingsButton(
                      label: '↑',
                      onTap: () {
                        final parent = entry.parent!;
                        final list = List<KitModNode>.of(parent.children);
                        final item = list.removeAt(entry.index);
                        list.insert(entry.index - 1, item);
                        _mutateDraft(
                          _replaceActiveRoot(
                            d,
                            (r) => r.replaceById(
                              parent.id,
                              (p) => p.copyWith(children: list),
                            ),
                          ),
                        );
                      },
                    ),
                  if (entry.parent != null &&
                      entry.index >= 0 &&
                      entry.index < entry.parent!.children.length - 1) ...<Widget>[
                    const SizedBox(width: 4),
                    KitSettingsButton(
                      label: '↓',
                      onTap: () {
                        final parent = entry.parent!;
                        final list = List<KitModNode>.of(parent.children);
                        final item = list.removeAt(entry.index);
                        list.insert(entry.index + 1, item);
                        _mutateDraft(
                          _replaceActiveRoot(
                            d,
                            (r) => r.replaceById(
                              parent.id,
                              (p) => p.copyWith(children: list),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                  if (entry.node.id != activeRoot.id) ...<Widget>[
                    const SizedBox(width: 6),
                    KitSettingsButton(
                      label: zh ? '删除' : 'Del',
                      onTap: () => _mutateDraft(
                        _replaceActiveRoot(
                          d,
                          (r) => r.removeById(entry.node.id),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
      const SizedBox(height: 16),
      KitSettingsSection(
        title: zh
            ? '+ 添加组件到「${targetParent.id}」'
            : '+ ADD COMPONENT TO "${targetParent.id}"',
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (atoms.isNotEmpty) ...<Widget>[
                  Text(
                    zh ? '原生系统能力组件' : 'Native System Capabilities',
                    style: KitSettingsType.note(context),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final atom in atoms)
                        KitSettingsChip(
                          label: '+ ${zh ? atom.zhLabel : atom.label}',
                          icon: kitModIconForName(atom.icon),
                          selected: false,
                          onTap: () => insertNode(
                            KitModNode(
                              id: _freshNodeId(KitModNodeKind.atom),
                              kind: KitModNodeKind.atom,
                              atomId: atom.id,
                              icon: atom.icon,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                Text(
                  zh ? '常用语义积木' : 'Composed Blocks',
                  style: KitSettingsType.note(context),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final b in blocks)
                      KitSettingsChip(
                        label: '+ ${b.label}',
                        selected: false,
                        onTap: () => insertNode(b.build()),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  zh ? '基础原语' : 'Primitives',
                  style: KitSettingsType.note(context),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final kind in KitModNodeKind.values)
                      KitSettingsChip(
                        label: '+ ${zh ? kind.zhLabel : kind.label}',
                        selected: false,
                        onTap: () => insertNode(_defaultNodeFor(kind)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildJsonTab(BuildContext context, KitModSpec d) {
    final zh = kitIsChinese(context);
    return <Widget>[
      KitSettingsSection(
        title: zh ? '完整 JSON 定义（可分享与版本控制）' : 'FULL DECLARATIVE JSON',
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _MultilineJsonBox(
                  controller: _jsonCtrl,
                  maxLines: 16,
                  hint: '{ "id": "...", "name": "...", "root": { ... } }',
                ),
                if (_jsonError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _jsonError!,
                      style: KitSettingsType.caption(
                        context,
                        color: const Color(0xffff453a),
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    KitSettingsButton(
                      label: zh ? '复制 JSON' : 'Copy JSON',
                      icon: Icons.copy_rounded,
                      onTap: () async {
                        await Clipboard.setData(
                          ClipboardData(text: _jsonCtrl.text),
                        );
                        if (mounted) {
                          setState(() {
                            _statusMessage = zh ? '已复制 JSON' : 'JSON copied';
                          });
                        }
                      },
                    ),
                    const SizedBox(width: 8),
                    KitSettingsButton(
                      label: zh ? '从草稿刷新' : 'Sync from Visual',
                      icon: Icons.refresh_rounded,
                      onTap: () => setState(() {
                        _jsonCtrl.text = d.exportJsonString();
                        _jsonError = null;
                      }),
                    ),
                    const Spacer(),
                    KitSettingsButton(
                      label: zh ? '应用 JSON 到画布' : 'Apply JSON',
                      icon: Icons.check_rounded,
                      primary: true,
                      onTap: () {
                        final res = KitModSpec.importJsonString(_jsonCtrl.text);
                        if (res.spec == null) {
                          setState(() => _jsonError = res.error);
                          return;
                        }
                        _jsonError = null;
                        _mutateDraft(res.spec!);
                        _syncControllersFromDraft();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ];
  }

  List<KitModNode> _pathToNode(KitModNode root, String targetId) {
    if (root.id == targetId) return <KitModNode>[root];
    for (final c in root.children) {
      final sub = _pathToNode(c, targetId);
      if (sub.isNotEmpty) return <KitModNode>[root, ...sub];
    }
    if (root.popoverContent != null) {
      final sub = _pathToNode(root.popoverContent!, targetId);
      if (sub.isNotEmpty) return <KitModNode>[root, ...sub];
    }
    if (root.itemTemplate != null) {
      final sub = _pathToNode(root.itemTemplate!, targetId);
      if (sub.isNotEmpty) return <KitModNode>[root, ...sub];
    }
    return const <KitModNode>[];
  }

  static const List<String> _commonIcons = <String>[
    'sparkles',
    'cpu',
    'battery.full',
    'play.fill',
    'clock',
    'timer',
    'wifi',
    'bluetooth',
    'speaker.wave.3.fill',
    'sun.max.fill',
    'moon.fill',
    'terminal',
    'bolt.fill',
    'flame.fill',
    'camera',
    'paintbrush',
    'globe',
    'star.fill',
  ];
}

class _PreviewSurfaceFrame extends StatelessWidget {
  const _PreviewSurfaceFrame({
    required this.host,
    required this.tileSize,
    required this.widgetSize,
    required this.child,
  });

  final KitModHost host;
  final KitTileSize tileSize;
  final KitWidgetSize widgetSize;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final boxColor = theme.colors.panelBackground.withValues(alpha: 0.84);
    final radius = style.corner(16);

    return switch (host) {
      KitModHost.bar => Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: boxColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: theme.colors.textPrimary.withValues(alpha: 0.14),
          ),
        ),
        child: IntrinsicWidth(child: Center(child: child)),
      ),
      KitModHost.dock => Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: boxColor,
          borderRadius: BorderRadius.circular(style.corner(16)),
          border: Border.all(
            color: theme.colors.textPrimary.withValues(alpha: 0.14),
          ),
        ),
        child: IntrinsicWidth(child: Center(child: child)),
      ),
      KitModHost.controlCenter => Container(
        width: tileSize.w * 78.0 + (tileSize.w - 1) * 10,
        constraints: BoxConstraints(minHeight: tileSize.h * 72.0),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: boxColor,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: theme.colors.textPrimary.withValues(alpha: 0.14),
          ),
        ),
        child: child,
      ),
      KitModHost.widget => Container(
        width: widgetSize == KitWidgetSize.small ? 184 : 340,
        constraints: BoxConstraints(
          minHeight: widgetSize == KitWidgetSize.large ? 220 : 140,
        ),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: boxColor,
          borderRadius: BorderRadius.circular(style.corner(20)),
          border: Border.all(
            color: theme.colors.textPrimary.withValues(alpha: 0.14),
          ),
        ),
        child: child,
      ),
    };
  }
}

class _SavedModuleRow extends StatelessWidget {
  const _SavedModuleRow({
    required this.spec,
    required this.onEdit,
    required this.onDuplicate,
    required this.onCopyJson,
    required this.onDelete,
  });

  final KitModSpec spec;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onCopyJson;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final hostsText = spec.hosts
        .map((h) => zh ? h.zhLabel : h.label)
        .join(' · ');
    return KitSettingsRow(
      leading: Icon(
        kitModIconForName(spec.icon),
        size: 18,
        color: KitStyle.of(context).accent(context.shellTheme),
      ),
      label: spec.name,
      note: hostsText,
      onTap: onEdit,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          KitSettingsButton(
            label: zh ? '编辑' : 'Edit',
            primary: true,
            onTap: onEdit,
          ),
          const SizedBox(width: 6),
          KitSettingsButton(
            label: zh ? '复制' : 'Clone',
            onTap: onDuplicate,
          ),
          const SizedBox(width: 6),
          KitSettingsButton(
            label: 'JSON',
            onTap: onCopyJson,
          ),
          const SizedBox(width: 6),
          KitSettingsButton(
            label: zh ? '删除' : 'Delete',
            onTap: onDelete,
          ),
        ],
      ),
    );
  }
}

class _BlueprintCard extends StatelessWidget {
  const _BlueprintCard({required this.spec, required this.onClone});

  final KitModSpec spec;
  final VoidCallback onClone;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final host = spec.hosts.isNotEmpty ? spec.hosts.first : KitModHost.widget;
    final hostsLabel = spec.hosts
        .map((h) => zh ? h.zhLabel : h.label)
        .join(' / ');

    return GlassCard(
      radius: style.corner(14),
      fill: theme.colors.textPrimary.withValues(
        alpha: theme.brightness == Brightness.dark ? 0.06 : 0.04,
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  kitModIconForName(spec.icon),
                  size: 16,
                  color: style.accent(theme),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    spec.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitSettingsType.rowLabel(context),
                  ),
                ),
                Text(
                  hostsLabel,
                  style: KitSettingsType.note(context),
                ),
              ],
            ),
            if (spec.description.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                spec.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: KitSettingsType.caption(context),
              ),
            ],
            const SizedBox(height: 10),
            Container(
              height: 82,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.colors.panelBackground.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(style.corner(10)),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: KitModRenderer(
                  spec: spec,
                  host: host,
                  useMockData: true,
                  interactive: false,
                  compactPreview: host == KitModHost.bar,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: KitSettingsButton(
                label: zh ? '克隆并编辑' : 'Clone & Edit',
                icon: Icons.auto_fix_high_rounded,
                primary: true,
                onTap: onClone,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DataSourceRow extends StatefulWidget {
  const _DataSourceRow({
    required this.source,
    required this.onChanged,
    required this.onRemove,
  });

  final KitModDataSource source;
  final ValueChanged<KitModDataSource> onChanged;
  final VoidCallback onRemove;

  @override
  State<_DataSourceRow> createState() => _DataSourceRowState();
}

class _DataSourceRowState extends State<_DataSourceRow> {
  late final TextEditingController _cmdCtrl = TextEditingController(
    text: widget.source.kind == KitModDataSourceKind.http
        ? widget.source.url
        : widget.source.command,
  );

  @override
  void dispose() {
    _cmdCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final isHttp = widget.source.kind == KitModDataSourceKind.http;
    final isListen = !isHttp && widget.source.mode == 'listen';
    return KitSettingsRow(
      label: '${widget.source.id} (${isHttp ? "HTTP" : (isListen ? "Listen" : "Poll")})',
      note: isListen
          ? (zh ? '实时流监听 stdout · {{source.text}}' : 'Streaming stdout · {{source.text}}')
          : (zh
                ? '每 ${widget.source.intervalSeconds} 秒刷新 · {{source.text}}'
                : 'Every ${widget.source.intervalSeconds}s · {{source.text}}'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (!isHttp) ...<Widget>[
            KitSettingsChip(
              label: isListen ? (zh ? '常驻流' : 'Listen') : (zh ? '定时轮询' : 'Poll'),
              selected: isListen,
              onTap: () => widget.onChanged(
                widget.source.copyWith(
                  mode: isListen ? 'poll' : 'listen',
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          SizedBox(
            width: 170,
            child: KitSettingsTextField(
              controller: _cmdCtrl,
              autofocus: false,
              maxLength: 200,
              hint: isHttp ? 'https://...' : 'uptime -p',
              onSubmitted: () => widget.onChanged(
                isHttp
                    ? widget.source.copyWith(url: _cmdCtrl.text.trim())
                    : widget.source.copyWith(command: _cmdCtrl.text.trim()),
              ),
            ),
          ),
          const SizedBox(width: 6),
          KitSettingsButton(
            label: zh ? '删除' : 'Del',
            onTap: widget.onRemove,
          ),
        ],
      ),
    );
  }
}

class _MultilineJsonBox extends StatelessWidget {
  const _MultilineJsonBox({
    required this.controller,
    required this.hint,
    this.maxLines = 8,
  });

  final TextEditingController controller;
  final String hint;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: ink.withValues(
          alpha: theme.brightness == Brightness.dark ? 0.08 : 0.05,
        ),
        borderRadius: BorderRadius.circular(style.corner(10)),
        border: Border.all(color: ink.withValues(alpha: 0.14)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: TextField(
          controller: controller,
          maxLines: maxLines,
          minLines: 5,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 11.5,
            color: ink,
            height: 1.35,
          ),
          cursorColor: style.accent(theme),
          decoration: InputDecoration(
            isCollapsed: true,
            border: InputBorder.none,
            hintText: hint,
            hintStyle: TextStyle(
              color: ink.withValues(alpha: 0.4),
              fontSize: 11.5,
            ),
          ),
        ),
      ),
    );
  }
}
