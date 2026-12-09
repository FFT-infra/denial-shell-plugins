import 'dart:async';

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
import 'studio_canvas_card.dart';
import 'studio_code_split_pane.dart';
import 'studio_databus_inspector.dart';
import 'studio_material_overrides_tab.dart';
import 'studio_pack_browser.dart';
import 'studio_script_pack_bridge.dart';
import 'studio_surface_export_sheet.dart';
import 'studio_surface_exporter.dart';
import 'studio_tree_drag_editor.dart';

import 'package:denial_design/glass_card.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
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

/// Progressive WYSIWYG Module & QuickJS Live Studio 2.0 embedded inside
/// `shell.extensions#studio`.
class KitModStudioPage extends StatefulWidget {
  const KitModStudioPage({
    this.editModuleId,
    this.editPackId,
    this.showBuiltInPanelCloner = true,
    super.key,
  });

  /// Optional module id to open directly inside the visual editor.
  final String? editModuleId;

  /// Optional QuickJS script pack id to open directly in Studio 2.0.
  final String? editPackId;

  /// Whether to render the built-in panel/popover cloner below the gallery.
  final bool showBuiltInPanelCloner;

  @override
  State<KitModStudioPage> createState() => _KitModStudioPageState();
}

enum _EditorTab { quick, structure, codeJs, material, databus, json }

class _KitModStudioPageState extends State<KitModStudioPage> {
  KitModSpec? _draft;
  String _selectedNodeId = 'root';
  KitModHost _previewHost = KitModHost.widget;
  bool _mockData = true;
  _EditorTab _tab = _EditorTab.quick;
  KitModHost? _galleryFilter;
  KitShellArchetype _cloneArchetype = kitStyle.value.archetype;

  StudioScriptPackSession? _packSession;
  String? _packSurfaceId;
  String? _packSubpageId;
  bool _showExportDrawer = false;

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
  String? _lastAppliedPackId;

  @override
  void initState() {
    super.initState();
    kitModules.addListener(_onRegistryChanged);
    shellScriptManager.addListener(_onRegistryChanged);
    shellManifestRegistry.addListener(_onRegistryChanged);
    syncKitDeclarativeModules();
    if (widget.editPackId != null && widget.editPackId!.isNotEmpty) {
      _tryOpenRequestedPack(widget.editPackId, notifySetState: false);
    } else {
      _tryOpenRequestedModule(widget.editModuleId, notifySetState: false);
    }
  }

  @override
  void didUpdateWidget(covariant KitModStudioPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.editPackId != oldWidget.editPackId &&
        widget.editPackId != null &&
        widget.editPackId!.isNotEmpty) {
      _tryOpenRequestedPack(widget.editPackId, notifySetState: true);
    } else if (widget.editModuleId != oldWidget.editModuleId) {
      _tryOpenRequestedModule(widget.editModuleId, notifySetState: true);
    }
  }

  void _tryOpenRequestedPack(String? packId, {required bool notifySetState}) {
    final clean = (packId ?? '').trim();
    if (clean.isEmpty || clean == _lastAppliedPackId) return;
    final found = shellScriptManager
        .discoveredPacks()
        .where((p) => p.id == clean)
        .firstOrNull;
    if (found == null) return;
    _lastAppliedPackId = clean;
    _openPackSession(found, openCodeTab: true, notifySetState: notifySetState);
  }

  void _tryOpenRequestedModule(String? id, {required bool notifySetState}) {
    if (id == null || id.isEmpty || id == _lastAppliedEditId) return;
    if (id.startsWith('pack:')) {
      _tryOpenRequestedPack(id.substring(5), notifySetState: notifySetState);
      return;
    }
    final found = kitModules.byId(id);
    if (found == null) {
      final pack = shellScriptManager
          .discoveredPacks()
          .where((p) => p.id == id)
          .firstOrNull;
      if (pack != null) {
        _tryOpenRequestedPack(pack.id, notifySetState: notifySetState);
      }
      return;
    }
    _lastAppliedEditId = id;
    _openEditor(found, notifySetState: notifySetState);
  }

  @override
  void dispose() {
    kitModules.removeListener(_onRegistryChanged);
    shellScriptManager.removeListener(_onRegistryChanged);
    shellManifestRegistry.removeListener(_onRegistryChanged);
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
    _packSession?.syncCleanBuffersFromDisk();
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

  void _openEditor(
    KitModSpec spec, {
    bool clearHistory = true,
    bool keepPackSession = false,
    bool notifySetState = true,
  }) {
    void apply() {
      if (!keepPackSession) {
        _packSession = null;
        _packSurfaceId = null;
        _packSubpageId = null;
      }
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
    }

    if (notifySetState) {
      setState(apply);
    } else {
      apply();
    }
  }

  void _openPackSession(
    ScriptPackMeta pack, {
    bool openCodeTab = false,
    bool notifySetState = true,
  }) {
    final session = StudioScriptPackSession(pack);
    final opts = session.surfaceOptions();
    final first = opts.isNotEmpty ? opts.first : null;
    final loaded = session.loadLiveSurfaceAsModSpec(
      surfaceId: first?.surfaceId,
      subpageId: first?.subpageId,
    );
    if (loaded == null) return;
    void apply() {
      _packSession = session;
      _packSurfaceId = first?.surfaceId;
      _packSubpageId = first?.subpageId;
      if (openCodeTab) _tab = _EditorTab.codeJs;
    }

    if (notifySetState) {
      setState(apply);
    } else {
      apply();
    }
    _openEditor(loaded, keepPackSession: true, notifySetState: notifySetState);
  }

  void _selectPackSurface(StudioPackSurfaceOption opt) {
    final session = _packSession;
    if (session == null) return;
    setState(() {
      _packSurfaceId = opt.surfaceId;
      _packSubpageId = opt.subpageId;
    });
    _loadVisualFromPack();
  }

  void _loadVisualFromPack() {
    final session = _packSession;
    if (session == null) return;
    final loaded = session.loadLiveSurfaceAsModSpec(
      surfaceId: _packSurfaceId,
      subpageId: _packSubpageId,
    );
    if (loaded == null) return;
    _mutateDraft(loaded);
    _syncControllersFromDraft();
    setState(() {
      _statusMessage = kitIsChinese(context)
          ? '已从脚本包 ${session.meta.id} 载入最新组件树'
          : 'Loaded live tree from pack ${session.meta.id}';
    });
  }

  Future<void> _applyVisualToPack() async {
    final session = _packSession;
    final d = _draft;
    if (session == null || d == null) return;
    final zh = kitIsChinese(context);
    final res = await session.applyVisualTreeToPack(
      d,
      host: _previewHost,
      surfaceId: _packSurfaceId,
      subpageId: _packSubpageId,
      reload: true,
    );
    if (!mounted) return;
    if (!res.ok && res.isCodeOwned) {
      setState(() {
        _tab = _EditorTab.codeJs;
        _statusMessage = zh
            ? '脚本包 ${session.meta.id} 为代码托管模式 (codeOwned)，已切换至 Code / JS 编辑'
            : 'Pack ${session.meta.id} is code-owned JS; switched to Code / JS tab';
      });
      return;
    }
    setState(() {
      _statusMessage = zh
          ? '已同步画布组件树至 ${res.targetFile} 并热重载'
          : res.message;
    });
  }

  void _insertDataBusPath(String path) {
    final clean = path.trim();
    final d = _draft;
    if (clean.isEmpty || d == null) return;
    final zh = kitIsChinese(context);
    final activeRoot = _activeRoot(d);
    final selected = activeRoot.findById(_selectedNodeId) ?? activeRoot;

    switch (selected.kind) {
      case KitModNodeKind.ring:
      case KitModNodeKind.bar:
      case KitModNodeKind.slider:
      case KitModNodeKind.toggle:
        _mutateSelectedNode(
          (n) => n.copyWith(valueExpr: clean),
          syncText: true,
        );
        setState(() {
          _statusMessage = zh
              ? '已绑定节点 ${selected.id} 的数值表达式为 $clean'
              : 'Bound valueExpr on "${selected.id}" to $clean';
        });
      case KitModNodeKind.chart:
      case KitModNodeKind.list:
        _mutateSelectedNode(
          (n) => n.copyWith(seriesExpr: clean),
          syncText: true,
        );
        setState(() {
          _statusMessage = zh
              ? '已绑定节点 ${selected.id} 的序列数据源为 $clean'
              : 'Bound seriesExpr on "${selected.id}" to $clean';
        });
      case KitModNodeKind.text:
      case KitModNodeKind.markdown:
      case KitModNodeKind.button:
        _mutateSelectedNode(
          (n) => n.copyWith(
            text: n.text.trim().isEmpty
                ? '{{$clean}}'
                : '${n.text.trimRight()} {{$clean}}',
          ),
          syncText: true,
        );
        setState(() {
          _statusMessage = zh
              ? '已向节点 ${selected.id} 插入绑定 {{$clean}}'
              : 'Inserted {{$clean}} into "${selected.id}"';
        });
      default:
        if (canAcceptChildNode(selected.kind)) {
          final textNode = KitModNode(
            id: _freshNodeId(KitModNodeKind.text),
            kind: KitModNodeKind.text,
            text: '{{$clean}}',
          );
          _insertTreeNodeAt(textNode, selected.id, ModTreeDropPosition.inside);
          setState(() {
            _statusMessage = zh
                ? '已在容器 ${selected.id} 中插入文本节点 {{$clean}}'
                : 'Inserted text node {{$clean}} into "${selected.id}"';
          });
        } else {
          setState(() {
            _statusMessage = zh
                ? '已复制 {{$clean}} 至剪贴板'
                : 'Copied {{$clean}} to clipboard';
          });
        }
    }
  }

  Future<void> _createPackFromDraft() async {
    final d = _draft;
    final root = shellScriptManager.rootDirectory;
    final zh = kitIsChinese(context);
    if (d == null || root == null) {
      if (mounted) {
        setState(() {
          _statusMessage = zh
              ? '脚本根目录未就绪，无法创建扩展包'
              : 'Script root directory unavailable';
        });
      }
      return;
    }
    final surf = buildExportableShellSurfaceSpec(
      mod: d,
      role: switch (_previewHost) {
        KitModHost.bar => ShellSurfaceRole.bar,
        KitModHost.dock => ShellSurfaceRole.dock,
        KitModHost.drawer => ShellSurfaceRole.drawer,
        KitModHost.island => ShellSurfaceRole.island,
        KitModHost.widget => ShellSurfaceRole.desktopLayer,
        KitModHost.controlCenter => ShellSurfaceRole.panel,
      },
      hostOverride: _previewHost,
    );
    final res = exportSurfaceExtensionPackToDisk(
      rootDirectory: root,
      surface: surf,
      packId: d.id,
      name: d.name,
      zhName: d.name,
    );
    await shellScriptManager.reloadAll();
    if (!mounted) return;
    final created = shellScriptManager
        .discoveredPacks()
        .where((p) => p.id == res.packId)
        .firstOrNull;
    if (created != null) {
      _openPackSession(created, openCodeTab: true);
    }
  }

  void _moveTreeNode(
    String draggedId,
    String targetId,
    ModTreeDropPosition position,
  ) {
    final d = _draft;
    if (d == null) return;
    final next = _replaceActiveRoot(
      d,
      (r) => moveModNodeInTree(
        r,
        draggedId: draggedId,
        targetId: targetId,
        position: position,
      ),
    );
    _mutateDraft(next);
    _selectNode(draggedId);
  }

  void _insertTreeNodeAt(
    KitModNode newNode,
    String targetId,
    ModTreeDropPosition position,
  ) {
    final d = _draft;
    if (d == null) return;
    final next = _replaceActiveRoot(
      d,
      (r) => insertModNodeInTree(
        r,
        newNode: newNode,
        targetId: targetId,
        position: position,
      ),
    );
    _mutateDraft(next);
    _selectNode(newNode.id);
  }

  void _reorderSibling(String parentId, int fromIndex, int toIndex) {
    final d = _draft;
    if (d == null) return;
    _mutateDraft(
      _replaceActiveRoot(
        d,
        (r) => r.replaceById(parentId, (parent) {
          if (fromIndex < 0 ||
              fromIndex >= parent.children.length ||
              toIndex < 0 ||
              toIndex >= parent.children.length) {
            return parent;
          }
          final list = List<KitModNode>.of(parent.children);
          final item = list.removeAt(fromIndex);
          list.insert(toIndex, item);
          return parent.copyWith(children: list);
        }),
      ),
    );
  }

  void _deleteTreeNode(String nodeId) {
    final d = _draft;
    if (d == null) return;
    _mutateDraft(_replaceActiveRoot(d, (r) => r.removeById(nodeId)));
  }

  String _canvasDropTargetId(KitModNode activeRoot, KitModNode selected) {
    if (canAcceptChildNode(selected.kind)) return selected.id;
    final flat = flattenModTree(activeRoot);
    for (final e in flat) {
      if (e.node.id == selected.id && e.parentId != null) {
        final parent = activeRoot.findById(e.parentId!);
        if (parent != null && canAcceptChildNode(parent.kind)) {
          return parent.id;
        }
      }
    }
    return activeRoot.id;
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
    final nextJson = next.exportJsonString();
    if (nextJson == prev.exportJsonString()) return;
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
        _jsonCtrl.text = nextJson;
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
    final style = KitStyle.of(context);
    final theme = context.shellTheme;

    return KitSettingsScrollView(
      children: <Widget>[
        _buildEditorTopBar(context, zh),
        if (_statusMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _statusMessage!,
              style: KitSettingsType.caption(context, color: style.accent(theme)),
            ),
          ),
        const SizedBox(height: 10),
        StudioActiveSourceBar(
          draft: d,
          session: _packSession,
          selectedSurfaceId: _packSurfaceId,
          selectedSubpageId: _packSubpageId,
          onSelectPackSurface: _selectPackSurface,
          onLoadFromPack: _loadVisualFromPack,
          onApplyToPack: () => unawaited(_applyVisualToPack()),
          onSwitchToPack: (p) => _openPackSession(p, openCodeTab: _tab == _EditorTab.codeJs),
          onSwitchToModule: (m) => _openEditor(m),
          onOpenCodeTab: () => setState(() => _tab = _EditorTab.codeJs),
          onDetachPack: _packSession != null
              ? () => setState(() {
                  _packSession = null;
                  _packSurfaceId = null;
                  _packSubpageId = null;
                })
              : null,
        ),
        const SizedBox(height: 12),
        if (_showExportDrawer)
          StudioSurfaceExportPanel(
            draft: d,
            previewHost: _previewHost,
            onClose: () => setState(() => _showExportDrawer = false),
            onExportedPack: (meta) => _openPackSession(meta, openCodeTab: true),
          ),
        if (_tab != _EditorTab.codeJs) ...<Widget>[
          StudioCanvasCard(
            draft: d,
            previewHost: _previewHost,
            mockData: _mockData,
            selectedNodeId: _selectedNodeId,
            breadcrumb: _pathToNode(activeRoot, selected.id),
            dropTargetContainerId: _canvasDropTargetId(activeRoot, selected),
            onSelectHost: (h) => setState(() {
              _previewHost = h;
              final r = d.rootFor(h);
              if (r.findById(_selectedNodeId) == null) _selectedNodeId = r.id;
              _syncNodeControllers(r.findById(_selectedNodeId) ?? r);
            }),
            onToggleVariant: () => _mutateDraft(
              d.withVariant(
                _previewHost,
                d.variants.containsKey(_previewHost) ? null : activeRoot,
              ),
            ),
            onSelectNode: _selectNode,
            onDropNewNode: (newNode, targetId) =>
                _insertTreeNodeAt(newNode, targetId, ModTreeDropPosition.inside),
            onDropExistingNode: (draggedId, targetId) =>
                _moveTreeNode(draggedId, targetId, ModTreeDropPosition.inside),
            onDropNewNodeAt: _insertTreeNodeAt,
            onDropExistingNodeAt: _moveTreeNode,
          ),
          const SizedBox(height: 14),
        ],
        _buildEditorTabBar(zh, d),
        const SizedBox(height: 14),
        ..._buildActiveTabBody(context, d, selected),
      ],
    );
  }

  Widget _buildEditorTopBar(BuildContext context, bool zh) => Wrap(
    spacing: 6,
    runSpacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: <Widget>[
      KitSettingsButton(
        label: zh ? '返回列表' : 'Gallery',
        icon: Icons.arrow_back_rounded,
        onTap: () => setState(() {
          _draft = null;
          _packSession = null;
          _packSurfaceId = null;
          _packSubpageId = null;
          _showExportDrawer = false;
          _lastAppliedEditId = null;
          _lastAppliedPackId = null;
        }),
      ),
      KitSettingsButton(
        label: zh ? '撤销' : 'Undo',
        icon: Icons.undo_rounded,
        onTap: _undo.isNotEmpty ? _doUndo : null,
      ),
      KitSettingsButton(
        label: zh ? '重做' : 'Redo',
        icon: Icons.redo_rounded,
        onTap: _redo.isNotEmpty ? _doRedo : null,
      ),
      KitSettingsChip(
        label: _mockData
            ? (zh ? '示例数据' : 'Mock Data')
            : (zh ? '实时数据' : 'Live Data'),
        selected: _mockData,
        icon: _mockData ? Icons.science_rounded : Icons.sensors_rounded,
        onTap: () => setState(() => _mockData = !_mockData),
      ),
      KitSettingsButton(
        label: zh ? '导出完整表面' : 'Export Surface',
        icon: Icons.ios_share_rounded,
        onTap: () => setState(() => _showExportDrawer = !_showExportDrawer),
      ),
      KitSettingsButton(
        label: _packSession != null && !_packSession!.isCodeOwned
            ? (zh ? '保存并同步包' : 'Save & Sync Pack')
            : (_packSession != null
                  ? (zh ? '保存模块副本' : 'Save Module Copy')
                  : (zh ? '保存并应用' : 'Save & Apply')),
        icon: Icons.check_rounded,
        primary: true,
        onTap: () {
          _saveDraft();
          if (_packSession != null && !_packSession!.isCodeOwned) {
            unawaited(_applyVisualToPack());
          }
        },
      ),
    ],
  );

  Widget _buildEditorTabBar(bool zh, KitModSpec d) => Center(
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: KitSegmentedControl<_EditorTab>(
        value: _tab,
        options: <KitSegmentOption<_EditorTab>>[
          KitSegmentOption(value: _EditorTab.quick, label: zh ? '快捷设置' : 'Quick'),
          KitSegmentOption(
            value: _EditorTab.structure,
            label: zh ? '组件树' : 'Structure',
          ),
          KitSegmentOption(
            value: _EditorTab.codeJs,
            label: 'Code / JS',
          ),
          KitSegmentOption(
            value: _EditorTab.material,
            label: zh ? '材质' : 'Material',
          ),
          KitSegmentOption(
            value: _EditorTab.databus,
            label: zh ? 'DataBus 调试' : 'DataBus',
          ),
          KitSegmentOption(value: _EditorTab.json, label: 'JSON'),
        ],
        onChanged: (next) => setState(() {
          _tab = next;
          if (next == _EditorTab.json) {
            _jsonCtrl.text = d.exportJsonString();
            _jsonError = null;
          }
        }),
      ),
    ),
  );

  List<Widget> _buildActiveTabBody(
    BuildContext context,
    KitModSpec d,
    KitModNode selected,
  ) => switch (_tab) {
    _EditorTab.quick => _buildQuickTab(context, d, selected),
    _EditorTab.structure => _buildStructureTab(context, d),
    _EditorTab.codeJs => <Widget>[
      StudioCodeSplitPane(
        draft: d,
        previewHost: _previewHost,
        mockData: _mockData,
        selectedNodeId: _selectedNodeId,
        onSelectNode: _selectNode,
        onToggleMockData: () => setState(() => _mockData = !_mockData),
        session: _packSession,
        selectedSurfaceId: _packSurfaceId,
        selectedSubpageId: _packSubpageId,
        onSelectPackSurface: _selectPackSurface,
        onOpenPack: (p) => _openPackSession(p, openCodeTab: true),
        onCreatePackFromDraft: _createPackFromDraft,
        onLoadVisualFromPack: _loadVisualFromPack,
        onApplyVisualToPack: () => unawaited(_applyVisualToPack()),
      ),
    ],
    _EditorTab.material => const <Widget>[StudioMaterialOverridesTab()],
    _EditorTab.databus => <Widget>[
      StudioDatabusInspectorTab(onInsertPath: _insertDataBusPath),
    ],
    _EditorTab.json => _buildJsonTab(context, d),
  };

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
