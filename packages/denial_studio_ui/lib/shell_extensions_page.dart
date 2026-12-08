import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/manifest_settings_form.dart';
import 'package:denial_module_engine/preset_dock_menu_packs.dart';
import 'package:denial_module_engine/preset_popover_packs.dart';
import 'package:denial_module_engine/script_packs_cards.dart';
import 'package:flutter/material.dart'
    show Icons, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/widgets.dart';

import 'module_studio.dart';
import 'studio_native_extensions_card.dart';

bool _extensionsHubRegistered = false;

/// Registers canonical Hub 5 (`shell.extensions` - "Extensions & Custom" /
/// "插件与定制") under the `system` sidebar group.
void registerShellExtensionsPage() {
  if (_extensionsHubRegistered) return;
  _extensionsHubRegistered = true;
  kitSettingsPages.register(<KitSettingsPage>[
    KitSettingsPage(
      id: 'shell.extensions',
      groupId: 'tools',
      order: 210,
      icon: Icons.extension_rounded,
      colour: const Color(0xff5e5ce6),
      title: (context) => kitIsChinese(context) ? '插件商店' : 'Plugin Store',
      group: (context) => kitIsChinese(context) ? '工具与扩展' : 'Tools & Extensions',
      subtitle: (context) => kitIsChinese(context)
          ? '浏览并开关已安装的桌面扩展与小组件；需要进阶可视化定制可从左下角进入工坊。'
          : 'Browse and toggle desktop extensions and widgets; open Studio below for advanced workbench editing.',
      keywords: const <String>[
        'extension',
        'extensions',
        'script',
        'scripts',
        'quickjs',
        'permission',
        'permissions',
        'logs',
        'module',
        'studio',
        'blueprint',
        'widget',
        'panel',
        'popover',
        'control center',
        'notification center',
        '扩展',
        '脚本',
        '服务',
        '权限',
        '日志',
        '模块',
        '工坊',
        '自定义',
        '面板',
        '弹层',
        '控制中心',
        '通知中心',
      ],
      searchItems: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: 'JS Extensions & Background Services',
          zhLabel: 'JS 扩展与后台服务',
          section: 'Extensions & Services',
          zhSection: '扩展与服务',
          tabId: 'packs',
          keywords: <String>['quickjs', 'extensions', 'launcher', 'reload', '脚本', '扩展'],
        ),
        KitSettingsSearchItem(
          label: 'Script Permissions & Sandbox',
          zhLabel: '脚本沙箱权限开关',
          section: 'Extensions & Services',
          zhSection: '扩展与服务',
          tabId: 'packs',
          keywords: <String>['network.localhost', 'system.exec', 'fs.read', 'dbus', '权限'],
        ),
        KitSettingsSearchItem(
          label: 'Console Logs & Diagnostics',
          zhLabel: '实时控制台日志与诊断',
          section: 'Extensions & Services',
          zhSection: '扩展与服务',
          tabId: 'packs',
          keywords: <String>['logs', 'diagnostics', 'telemetry', 'console', '日志', '遥测'],
        ),
        KitSettingsSearchItem(
          label: 'WYSIWYG Module Studio',
          zhLabel: '可视化模块工坊',
          section: 'Module Studio',
          zhSection: '模块工坊',
          tabId: 'studio',
          keywords: <String>['custom module', 'json', 'canvas', 'blueprint', '模块', '工坊'],
        ),
        KitSettingsSearchItem(
          label: 'Customize Control Center & Popovers',
          zhLabel: '定制控制中心、通知中心与系统弹层',
          section: 'Panels & Popovers',
          zhSection: '面板与弹层定制',
          tabId: 'panels',
          keywords: <String>['control center', 'notification center', 'wifi', 'bluetooth', 'sound', 'battery', 'media', '控制中心', '通知中心', '弹层'],
        ),
      ],
      builder: (_) => const ShellExtensionsHubPage(),
    ),
  ]);
}

/// Canonical Hub 5 (`shell.extensions`) with 3 sub-tabs:
/// 1. `packs` — JS extensions, inline config drawer, permissions, and logs
/// 2. `studio` — WYSIWYG Module Studio with `editModuleId` deep-link support
/// 3. `panels` — 1-click Control Center, Notification Center, and 6 popovers
class ShellExtensionsHubPage extends StatefulWidget {
  const ShellExtensionsHubPage({super.key});

  @override
  State<ShellExtensionsHubPage> createState() => _ShellExtensionsHubPageState();
}

class _ShellExtensionsHubPageState extends State<ShellExtensionsHubPage> {
  static const List<String> _validTabs = <String>['packs', 'studio', 'panels'];

  late String _tab = _initialTab();
  late String? _editModuleId = _initialModuleId();
  late String? _editPackId = _initialPackId();
  int _lastNonce = kitSettingsRoute.value?.nonce ?? -1;

  static String _initialTab() {
    final active = kitSettingsActiveTab('shell.extensions');
    return active != null && _validTabs.contains(active) ? active : 'packs';
  }

  static String? _initialModuleId() {
    final focus = kitSettingsActiveFocus('shell.extensions');
    if (focus == null || focus.isEmpty || focus.startsWith('pack:')) return null;
    if (shellScriptManager.discoveredPacks().any((p) => p.id == focus)) {
      return null;
    }
    return focus;
  }

  static String? _initialPackId() {
    final focus = kitSettingsActiveFocus('shell.extensions');
    if (focus == null || focus.isEmpty) return null;
    if (focus.startsWith('pack:')) return focus.substring(5);
    if (shellScriptManager.discoveredPacks().any((p) => p.id == focus)) {
      return focus;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    kitSettingsRoute.addListener(_onRouteChanged);
  }

  @override
  void dispose() {
    kitSettingsRoute.removeListener(_onRouteChanged);
    super.dispose();
  }

  void _onRouteChanged() {
    final route = kitSettingsRoute.value;
    if (route == null ||
        route.pageId != 'shell.extensions' ||
        route.nonce == _lastNonce) {
      return;
    }
    _lastNonce = route.nonce;
    final nextTab = route.tabId != null && _validTabs.contains(route.tabId)
        ? route.tabId!
        : _tab;
    final nextFocus = route.focusId;
    if (mounted) {
      setState(() {
        _tab = nextTab;
        if (nextFocus != null && nextFocus.isNotEmpty) {
          if (nextFocus.startsWith('pack:')) {
            _editPackId = nextFocus.substring(5);
            _editModuleId = null;
          } else if (shellScriptManager
              .discoveredPacks()
              .any((p) => p.id == nextFocus)) {
            _editPackId = nextFocus;
            _editModuleId = null;
          } else {
            _editModuleId = nextFocus;
            _editPackId = null;
          }
        }
      });
    }
  }

  void _openModuleInStudio(String moduleId) {
    setState(() {
      _editModuleId = moduleId;
      _editPackId = null;
      _tab = 'studio';
    });
  }

  void _openPackInStudio(String packId) {
    setState(() {
      _editPackId = packId;
      _editModuleId = null;
      _tab = 'studio';
    });
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsSubTabs<String>(
          active: _tab,
          onChanged: (next) => setState(() => _tab = next),
          tabs: <KitSettingsSubTab<String>>[
            KitSettingsSubTab<String>(
              id: 'packs',
              label: zh ? '扩展插件' : 'Extensions',
              icon: Icons.extension_outlined,
            ),
            KitSettingsSubTab<String>(
              id: 'studio',
              label: zh ? '自定义小组件' : 'Custom Widgets',
              icon: Icons.widgets_outlined,
            ),
            KitSettingsSubTab<String>(
              id: 'panels',
              label: zh ? '控制中心与面板' : 'Control Center & Panels',
              icon: Icons.tune_rounded,
            ),
          ],
        ),
        Expanded(
          child: switch (_tab) {
            'packs' => _ExtensionsPacksTab(onOpenInStudio: _openPackInStudio),
            'studio' => KitModStudioPage(
              editModuleId: _editModuleId,
              editPackId: _editPackId,
              showBuiltInPanelCloner: false,
            ),
            _ => _PanelsCustomizeTab(onEditModule: _openModuleInStudio),
          },
        ),
      ],
    );
  }
}

class _ExtensionsPacksTab extends StatefulWidget {
  const _ExtensionsPacksTab({required this.onOpenInStudio});

  final ValueChanged<String> onOpenInStudio;

  @override
  State<_ExtensionsPacksTab> createState() => _ExtensionsPacksTabState();
}

class _ExtensionsPacksTabState extends State<_ExtensionsPacksTab> {
  final TextEditingController _installPathCtrl = TextEditingController();
  String? _expandedConfigPackId;
  String? _installStatus;
  String? _pendingReviewPackId;
  String? _pendingTryOnPackId;
  bool _installError = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    shellScriptManager.addListener(_changed);
    shellScriptManager.tryOn.addListener(_changed);
    shellManifestRegistry.addListener(_changed);
  }

  @override
  void dispose() {
    shellScriptManager.removeListener(_changed);
    shellScriptManager.tryOn.removeListener(_changed);
    shellManifestRegistry.removeListener(_changed);
    _installPathCtrl.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _reloadAll() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await shellScriptManager.reloadAll();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _installFromPath(BuildContext context) async {
    if (_busy) return;
    final zh = kitIsChinese(context);
    final root = shellScriptManager.rootDirectory;
    final sourcePath = _installPathCtrl.text.trim();
    if (root == null) {
      setState(() {
        _installError = true;
        _installStatus = zh ? '未找到脚本根目录' : 'Script root directory unavailable';
      });
      return;
    }
    if (sourcePath.isEmpty) {
      setState(() {
        _installError = true;
        _installStatus = zh
            ? '请输入包含 package.json 的本地脚本包目录路径'
            : 'Enter a local pack folder path containing package.json';
      });
      return;
    }
    setState(() {
      _busy = true;
      _installStatus = null;
      _installError = false;
    });
    try {
      final res = installLocalScriptPack(
        rootDirectory: root,
        sourcePath: sourcePath,
      );
      await shellScriptManager.reloadAll();
      if (!mounted) return;
      final unreviewed = shellScriptManager.unreviewedSensitivePermissionsForPack(
        res.packId,
      );
      setState(() {
        _installPathCtrl.clear();
        _installError = false;
        _pendingReviewPackId = unreviewed.isNotEmpty ? res.packId : null;
        _installStatus = unreviewed.isNotEmpty
            ? (zh
                  ? '已安装 ${res.groupFolder}/${res.packId} (共 ${res.fileCount} 个文件)。敏感权限 (${unreviewed.join(', ')}) 默认已拒绝，请在下方确认。'
                  : 'Installed ${res.groupFolder}/${res.packId} (${res.fileCount} files). Sensitive permissions (${unreviewed.join(', ')}) are denied by default until reviewed below.')
            : (zh
                  ? '已安装 ${res.groupFolder}/${res.packId} (共 ${res.fileCount} 个文件) 并完成重载'
                  : 'Installed ${res.groupFolder}/${res.packId} (${res.fileCount} files) and reloaded');
      });
    } on Object catch (err) {
      if (!mounted) return;
      setState(() {
        _installError = true;
        _installStatus = zh ? '安装失败: $err' : 'Install failed: $err';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final snap = shellScriptManager.statusSnapshot();
    final available = snap['available'] == true;
    final arch = snap['arch']?.toString() ?? '';
    final libPath = snap['libraryPath']?.toString();
    final diag = snap['diagnostic']?.toString();
    final reloadMs = snap['lastReloadMs'] is num
        ? (snap['lastReloadMs'] as num).round()
        : 0;
    final rootPath = snap['rootDirectory']?.toString() ?? '-';

    final runtimePacks = <String, Map<String, Object?>>{};
    if (snap['packs'] is List) {
      for (final raw in snap['packs'] as List) {
        if (raw is Map && raw['id'] is String) {
          runtimePacks[raw['id'] as String] = raw.map<String, Object?>(
            (k, v) => MapEntry(k.toString(), v),
          );
        }
      }
    }

    final discovered = shellScriptManager.discoveredPacks();
    final extPacks = discovered
        .where((p) => p.mode != ScriptPackMode.shell)
        .toList(growable: false);
    final shellPacks = discovered
        .where((p) => p.mode == ScriptPackMode.shell)
        .toList(growable: false);

    Future<void> togglePackEnabled(ScriptPackMeta meta, bool enabled) async {
      await shellScriptManager.setPackEnabled(meta.id, enabled);
      if (!mounted) return;
      if (enabled) {
        final unreviewed = shellScriptManager
            .unreviewedSensitivePermissionsForPack(meta.id);
        setState(() {
          _pendingReviewPackId = unreviewed.isNotEmpty ? meta.id : null;
        });
      } else if (_pendingReviewPackId == meta.id || _pendingTryOnPackId == meta.id) {
        setState(() {
          if (_pendingReviewPackId == meta.id) _pendingReviewPackId = null;
          if (_pendingTryOnPackId == meta.id) _pendingTryOnPackId = null;
        });
      }
    }

    void requestTryOn(ScriptPackMeta meta) {
      final unreviewed = shellScriptManager
          .unreviewedSensitivePermissionsForPack(meta.id);
      if (unreviewed.isNotEmpty) {
        setState(() => _pendingTryOnPackId = meta.id);
        return;
      }
      unawaited(
        shellScriptManager.activateShellWithTryOn(
          meta.id,
          previousPresetId: kitPreset.value,
        ),
      );
    }

    Widget buildCard(ScriptPackMeta meta) {
      final schema = shellScriptManager.settingsSchemaForPack(meta.id);
      final expanded = _expandedConfigPackId == meta.id && schema.isNotEmpty;
      final displayTitle = zh && meta.zhName.isNotEmpty ? meta.zhName : meta.name;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ScriptPackCard(
            meta: meta,
            runtimeInfo: runtimePacks[meta.id],
            selected: expanded,
            hasSchema: schema.isNotEmpty,
            onSelect: () => setState(() {
              _expandedConfigPackId = expanded ? null : meta.id;
            }),
            onToggleEnabled: (v) => unawaited(togglePackEnabled(meta, v)),
            onReload: () => unawaited(shellScriptManager.reloadPack(meta.id)),
            onTryOn: meta.mode == ScriptPackMode.shell
                ? () => requestTryOn(meta)
                : null,
            onDeactivate: meta.mode == ScriptPackMode.shell
                ? () {
                    if (shellScriptManager.tryOn.isActive &&
                        shellScriptManager.tryOn.state.packId == meta.id) {
                      unawaited(shellScriptManager.tryOn.revertNow());
                    } else {
                      shellScriptManager.deactivateShell();
                    }
                  }
                : null,
            onTogglePermission: (perm, next) =>
                shellScriptManager.setPermissionGranted(meta.id, perm, next),
            onApproveSensitive: () =>
                shellScriptManager.approvePermissionsForPack(
                  meta.id,
                  shellScriptManager.unapprovedSensitivePermissionsForPack(
                    meta.id,
                  ),
                ),
            onDenySensitive: () => shellScriptManager.denyPermissionsForPack(
              meta.id,
              shellScriptManager.unreviewedSensitivePermissionsForPack(meta.id),
            ),
            onClearLogs: () => shellScriptManager.clearPackLogs(meta.id),
            onOpenFolder: () =>
                unawaited(openScriptPackFolder(meta.directoryPath)),
            inlineConfig: expanded
                ? ManifestSettingsForm(
                    key: ValueKey<String>('inline_cfg_${meta.id}'),
                    manifestId: meta.id,
                    schema: schema,
                    titleOverride: displayTitle,
                    embedded: true,
                  )
                : null,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Align(
              alignment: Alignment.centerRight,
              child: KitSettingsButton(
                label: zh ? '在工坊中编辑' : 'Open in Studio',
                icon: Icons.edit_note_rounded,
                onTap: () => widget.onOpenInStudio(meta.id),
              ),
            ),
          ),
        ],
      );
    }

    final reviewPackId = _pendingReviewPackId;
    final reviewPerms = reviewPackId == null
        ? const <String>{}
        : shellScriptManager.unreviewedSensitivePermissionsForPack(reviewPackId);
    final tryOnPackId = _pendingTryOnPackId;
    final tryOnPerms = tryOnPackId == null
        ? const <String>{}
        : shellScriptManager.unreviewedSensitivePermissionsForPack(tryOnPackId);

    return KitSettingsScrollView(
      children: <Widget>[
        if (reviewPackId != null && reviewPerms.isNotEmpty)
          _buildReviewBanner(reviewPackId, reviewPerms),
        if (tryOnPackId != null && tryOnPerms.isNotEmpty)
          _buildTryOnBanner(context, zh, tryOnPackId, tryOnPerms),
        KitSettingsSection(
          title: zh ? '已安装的扩展插件' : 'Installed Extensions',
          note: zh
              ? '点击「编辑配置」直接在卡片内展开参数；点击权限胶囊可随时开关权限。'
              : 'Click Edit Config to tune options inline; toggle permission pills anytime.',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              KitSettingsButton(
                label: zh ? '打开插件目录' : 'Open Folder',
                icon: Icons.folder_open_rounded,
                onTap: () {
                  final root = shellScriptManager.rootDirectory;
                  if (root != null) {
                    unawaited(
                      openScriptPackFolder(root.path, createIfMissing: true),
                    );
                  }
                },
              ),
              const SizedBox(width: 8),
              KitSettingsButton(
                label: zh ? '刷新' : 'Reload',
                icon: Icons.refresh,
                onTap: _busy ? null : _reloadAll,
              ),
            ],
          ),
          children: <Widget>[
            if (extPacks.isEmpty)
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  zh
                      ? '暂未安装扩展插件，可在下方「高级与开发者」中从本地目录导入。'
                      : 'No extensions installed yet. Import a local pack under Advanced & Developer below.',
                  style: KitSettingsType.note(context),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  children: <Widget>[for (final meta in extPacks) buildCard(meta)],
                ),
              ),
          ],
        ),
        const StudioNativeExtensionsCard(),
        if (shellPacks.isNotEmpty)
          KitSettingsSection(
            title: zh ? '自定义风格包权限与日志' : 'Custom Style Packs: Permissions & Logs',
            trailing: KitSettingsButton(
              label: zh ? '前往桌面风格' : 'Desktop Style',
              onTap: () => openKitSettingsPage('shell.home', tab: 'gallery'),
            ),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  children: <Widget>[
                    for (final meta in shellPacks) buildCard(meta),
                  ],
                ),
              ),
            ],
          ),
        _buildAdvancedDeveloperSection(
          context,
          zh: zh,
          available: available,
          arch: arch,
          libPath: libPath,
          diag: diag,
          reloadMs: reloadMs,
          rootPath: rootPath,
          discoveredCount: discovered.length,
          extCount: extPacks.length,
          shellCount: shellPacks.length,
        ),
      ],
    );
  }

  Widget _buildReviewBanner(String reviewPackId, Set<String> reviewPerms) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: ScriptPermissionReviewBanner(
          packLabel: reviewPackId,
          permissions: reviewPerms,
          unreviewedPermissions: reviewPerms,
          onApprove: () {
            shellScriptManager.approvePermissionsForPack(
              reviewPackId,
              reviewPerms,
            );
            setState(() => _pendingReviewPackId = null);
          },
          onDeny: () {
            shellScriptManager.denyPermissionsForPack(
              reviewPackId,
              reviewPerms,
            );
            setState(() => _pendingReviewPackId = null);
          },
          onCancel: () => setState(() => _pendingReviewPackId = null),
        ),
      );

  Widget _buildTryOnBanner(
    BuildContext context,
    bool zh,
    String tryOnPackId,
    Set<String> tryOnPerms,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: ScriptPermissionReviewBanner(
      packLabel: tryOnPackId,
      titleOverride: zh
          ? '试穿前确认敏感权限: $tryOnPackId'
          : 'Review sensitive permissions before Try On: $tryOnPackId',
      permissions: tryOnPerms,
      unreviewedPermissions: tryOnPerms,
      approveLabel: zh ? '批准并试穿 15 秒' : 'Approve & Try On',
      denyLabel: zh ? '保持拒绝并试穿' : 'Keep Denied & Try On',
      onApprove: () {
        shellScriptManager.approvePermissionsForPack(tryOnPackId, tryOnPerms);
        setState(() => _pendingTryOnPackId = null);
        unawaited(
          shellScriptManager.activateShellWithTryOn(
            tryOnPackId,
            previousPresetId: kitPreset.value,
          ),
        );
      },
      onDeny: () {
        shellScriptManager.denyPermissionsForPack(tryOnPackId, tryOnPerms);
        setState(() => _pendingTryOnPackId = null);
        unawaited(
          shellScriptManager.activateShellWithTryOn(
            tryOnPackId,
            previousPresetId: kitPreset.value,
          ),
        );
      },
      onCancel: () => setState(() => _pendingTryOnPackId = null),
    ),
  );

  Widget _buildAdvancedDeveloperSection(
    BuildContext context, {
    required bool zh,
    required bool available,
    required String arch,
    required String? libPath,
    required String? diag,
    required int reloadMs,
    required String rootPath,
    required int discoveredCount,
    required int extCount,
    required int shellCount,
  }) => KitSettingsAdvancedSection(
    title: zh ? '高级与开发者' : 'Advanced & Developer',
    subtitle: zh
        ? '脚本引擎状态、重载耗时与从本地目录安装插件包'
        : 'Script runtime telemetry and local pack installer',
    icon: Icons.terminal_rounded,
    initiallyExpanded: _installStatus != null,
    children: <Widget>[
      KitSettingsSection(
        title: zh ? '从本地目录安装插件包' : 'Install Local Pack',
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Container(
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        alignment: Alignment.centerLeft,
                        decoration: BoxDecoration(
                          color: context.shellTheme.colors.textPrimary
                              .withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(
                            KitStyle.of(context).corner(8),
                          ),
                          border: Border.all(
                            color: context.shellTheme.colors.textPrimary
                                .withValues(alpha: 0.14),
                            width: 0.8,
                          ),
                        ),
                        child: Material(
                          type: MaterialType.transparency,
                          child: TextField(
                            controller: _installPathCtrl,
                            style: KitSettingsType.rowLabel(context),
                            onSubmitted: (_) => _installFromPath(context),
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              isDense: true,
                              hintText: zh
                                  ? '输入含 package.json 的目录路径'
                                  : 'Folder path containing package.json',
                              hintStyle: KitSettingsType.note(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    KitSettingsButton(
                      label: zh ? '安装并重载' : 'Install & Reload',
                      icon: Icons.download_rounded,
                      primary: true,
                      onTap: _busy ? null : () => _installFromPath(context),
                    ),
                  ],
                ),
                if (_installStatus != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    _installStatus!,
                    style: KitSettingsType.note(context).copyWith(
                      color: _installError
                          ? const Color(0xffff453a)
                          : KitStyle.of(context).accent(context.shellTheme),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      KitSettingsSection(
        title: zh ? '脚本引擎与诊断' : 'Script Engine & Telemetry',
        children: <Widget>[
          KitSettingsRow(
            label: zh ? '引擎状态' : 'Runtime Engine',
            note: available
                ? 'quickjs-ng ($arch) | $libPath\n$rootPath'
                : (diag ?? (zh ? '缺失原生库' : 'Native library missing')),
            trailing: Text(
              available ? (zh ? '正常' : 'OK') : (zh ? '未就绪' : 'Off'),
              style: KitSettingsType.value(context),
            ),
          ),
          KitSettingsRow(
            label: zh ? '加载耗时与统计' : 'Telemetry',
            note: zh
                ? '已发现 $discoveredCount 个包（扩展 $extCount，风格包 $shellCount）| 最近重载 $reloadMs ms'
                : '$discoveredCount packs ($extCount extensions, $shellCount style packs) | Reload $reloadMs ms',
            trailing: Text(
              '$reloadMs ms',
              style: KitSettingsType.value(context),
            ),
          ),
        ],
      ),
    ],
  );
}

class _PanelsCustomizeTab extends StatefulWidget {
  const _PanelsCustomizeTab({required this.onEditModule});

  final ValueChanged<String> onEditModule;

  @override
  State<_PanelsCustomizeTab> createState() => _PanelsCustomizeTabState();
}

class _PanelsCustomizeTabState extends State<_PanelsCustomizeTab> {
  KitShellArchetype _archetype = kitStyle.value.archetype;

  @override
  void initState() {
    super.initState();
    registerCoreShellManifests();
    shellManifestRegistry.addListener(_changed);
    kitModules.addListener(_changed);
  }

  @override
  void dispose() {
    shellManifestRegistry.removeListener(_changed);
    kitModules.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _cloneAndEditSurface(String slot) {
    registerCoreShellManifests();
    final cloned = shellManifestRegistry.cloneSurfaceToUser(
      _archetype.name,
      slot,
    );
    if (cloned != null) {
      widget.onEditModule(cloned.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final ccCustom = shellManifestRegistry.hasUserSurfaceOverride(
      _archetype.name,
      'primaryPanel',
    );
    final ncCustom = shellManifestRegistry.hasUserSurfaceOverride(
      _archetype.name,
      'notificationPanel',
    );
    final dockAppCustom = PresetDockMenuPacks.hasUserOverride(_archetype);
    final dockSysCustom = PresetDockSystemMenuPacks.hasUserOverride(_archetype);

    return KitSettingsScrollView(
      children: <Widget>[
        KitSettingsSection(
          title: zh ? '目标外观原型' : 'Target Shell Archetype',
          note: zh
              ? '选择要定制的预设风格（默认为当前激活风格），点击下方任意面板或弹层即可一键克隆并在模块工坊中编辑。'
              : 'Pick a shell archetype (defaults to active), then click any panel or popover below to clone and customize in Module Studio.',
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final arch in KitShellArchetype.values)
                    KitSettingsChip(
                      label: arch.label,
                      selected: _archetype == arch,
                      onTap: () => setState(() => _archetype = arch),
                    ),
                ],
              ),
            ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '核心面板与程序坞菜单' : 'Core Panels & Dock Menus',
          children: <Widget>[
            KitSettingsAnchor(
              anchorId: 'panels.control_center',
              child: KitSettingsRow(
                label: zh ? '控制中心' : 'Control Center',
                note: ccCustom
                    ? (zh ? '已存在自定义布局，可继续编辑' : 'Custom layout active')
                    : (zh ? '使用内置预设布局' : 'Using built-in preset layout'),
                trailing: KitSettingsButton(
                  label: ccCustom
                      ? (zh ? '继续编辑' : 'Edit Custom')
                      : (zh ? '克隆并定制' : 'Customize'),
                  icon: kitIconForName('slider.horizontal.3'),
                  primary: ccCustom,
                  onTap: () => _cloneAndEditSurface('primaryPanel'),
                ),
              ),
            ),
            KitSettingsRow(
              label: zh ? '通知中心' : 'Notification Center',
              note: ncCustom
                  ? (zh ? '已存在自定义布局，可继续编辑' : 'Custom layout active')
                  : (zh ? '使用内置预设布局' : 'Using built-in preset layout'),
              trailing: KitSettingsButton(
                label: ncCustom
                    ? (zh ? '继续编辑' : 'Edit Custom')
                    : (zh ? '克隆并定制' : 'Customize'),
                icon: kitIconForName('bell.fill'),
                primary: ncCustom,
                onTap: () => _cloneAndEditSurface('notificationPanel'),
              ),
            ),
            KitSettingsRow(
              label: zh ? '程序坞应用右键菜单' : 'Dock App Context Menu',
              note: dockAppCustom
                  ? (zh ? '已存在自定义菜单模板' : 'Custom menu template active')
                  : (zh ? '使用内置菜单模板' : 'Using built-in menu template'),
              trailing: KitSettingsButton(
                label: dockAppCustom
                    ? (zh ? '继续编辑' : 'Edit Custom')
                    : (zh ? '克隆并定制' : 'Customize'),
                icon: kitIconForName('square.stack.3d.up'),
                primary: dockAppCustom,
                onTap: () {
                  final cloned = PresetDockMenuPacks.cloneToUser(_archetype);
                  widget.onEditModule(cloned.id);
                },
              ),
            ),
            KitSettingsRow(
              label: zh ? '程序坞分隔线菜单' : 'Dock Divider Menu',
              note: dockSysCustom
                  ? (zh ? '已存在自定义菜单模板' : 'Custom menu template active')
                  : (zh ? '使用内置菜单模板' : 'Using built-in menu template'),
              trailing: KitSettingsButton(
                label: dockSysCustom
                    ? (zh ? '继续编辑' : 'Edit Custom')
                    : (zh ? '克隆并定制' : 'Customize'),
                icon: kitIconForName('dock.rectangle'),
                primary: dockSysCustom,
                onTap: () {
                  final cloned = PresetDockSystemMenuPacks.cloneToUser(
                    _archetype,
                  );
                  widget.onEditModule(cloned.id);
                },
              ),
            ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '6 个系统详情弹层' : '6 System Detail Popovers',
          note: zh
              ? '覆盖无线网络、蓝牙、声音、显示、电池与媒体播放详情弹层。'
              : 'Customize Wi-Fi, Bluetooth, Sound, Display, Battery, and Media detail popovers.',
          children: <Widget>[
            for (final kind in KitPopoverKind.values)
              Builder(
                builder: (context) {
                  final custom = PresetPopoverPacks.hasUserOverride(
                    kind,
                    _archetype,
                  );
                  return KitSettingsRow(
                    leading: Icon(
                      kitIconForName(kind.icon),
                      size: 16,
                      color: KitStyle.of(context).accent(
                        context.shellTheme,
                      ),
                    ),
                    label: zh ? '${kind.zhLabel}弹层' : '${kind.label} Popover',
                    note: custom
                        ? (zh ? '已自定布局' : 'Custom override active')
                        : (zh ? '内置默认' : 'Built-in default'),
                    trailing: KitSettingsButton(
                      label: custom
                          ? (zh ? '编辑' : 'Edit')
                          : (zh ? '定制' : 'Customize'),
                      primary: custom,
                      onTap: () {
                        final cloned = PresetPopoverPacks.cloneToUser(
                          kind,
                          _archetype,
                        );
                        widget.onEditModule(cloned.id);
                      },
                    ),
                  );
                },
              ),
          ],
        ),
      ],
    );
  }
}
