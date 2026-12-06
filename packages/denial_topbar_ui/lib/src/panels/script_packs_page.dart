import 'dart:async';

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_options.dart' show KitPartOption;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';
import 'package:denial_module_engine/shell_surface_runtime.dart';
import 'package:flutter/material.dart'
    show Icons, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/widgets.dart';

import 'manifest_settings_form.dart';
import 'script_packs_cards.dart';

/// Unified "Shell Packs & Extensions" (`shell.scripts`) management page inside
/// Shell Settings: lists `shells/` and `extensions/`, shows QuickJS-ng
/// runtime health & per-pack telemetry, embeds `ManifestSettingsForm`, clones
/// built-in presets into hot-editable JS packs, and triggers 15s Try-On.
class ScriptPacksPage extends StatefulWidget {
  const ScriptPacksPage({super.key});

  @override
  State<ScriptPacksPage> createState() => _ScriptPacksPageState();
}

class _ScriptPacksPageState extends State<ScriptPacksPage> {
  final TextEditingController _cloneIdCtrl = TextEditingController();
  String? _selectedPackId;
  String? _statusMessage;
  String? _lastClonedPackId;
  bool _busy = false;

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellScriptManager.addListener(_onChanged);
    shellScriptManager.tryOn.addListener(_onChanged);
    shellManifestRegistry.addListener(_onChanged);
    kitPreset.addListener(_onChanged);
  }

  @override
  void dispose() {
    _cloneIdCtrl.dispose();
    shellScriptManager.removeListener(_onChanged);
    shellScriptManager.tryOn.removeListener(_onChanged);
    shellManifestRegistry.removeListener(_onChanged);
    kitPreset.removeListener(_onChanged);
    super.dispose();
  }

  Future<void> _cloneActivePreset(BuildContext context) async {
    final zh = kitIsChinese(context);
    final root = shellScriptManager.rootDirectory;
    final current = shellManifestRegistry.resolveActive(kitPreset.value);
    if (root == null || current == null) {
      setState(() {
        _statusMessage = zh
            ? '未找到插件根目录或当前活跃预设清单'
            : 'Plugin root directory or active manifest unavailable';
      });
      return;
    }
    setState(() => _busy = true);
    try {
      final result = cloneManifestToScriptPack(
        rootDirectory: root,
        manifest: current,
        targetId: _cloneIdCtrl.text.trim(),
      );
      await shellScriptManager.reloadAll();
      if (!mounted) return;
      setState(() {
        _selectedPackId = result.packId;
        _lastClonedPackId = result.packId;
        _cloneIdCtrl.clear();
        _statusMessage = zh
            ? '已克隆至 shells/${result.packId}/ (含 package.json, index.js, surfaces.js, settings.js)'
            : 'Cloned to shells/${result.packId}/ (package.json, index.js, surfaces.js, settings.js)';
      });
    } on Object catch (err) {
      if (!mounted) return;
      setState(() {
        _statusMessage = zh ? '克隆失败: $err' : 'Clone failed: $err';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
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
    final shellPacks = discovered
        .where((p) => p.mode == ScriptPackMode.shell)
        .toList(growable: false);
    final extPacks = discovered
        .where((p) => p.mode != ScriptPackMode.shell)
        .toList(growable: false);

    final activeSelection = _resolveSelectedPack(discovered);
    final selectedSchema = activeSelection == null
        ? const <KitPartOption>[]
        : shellScriptManager.settingsSchemaForPack(activeSelection.id);

    final activePreset = ShellPreset.byId(kitPreset.value);
    final activePresetName = zh
        ? kitTr(context, activePreset.label)
        : activePreset.label;

    return KitSettingsScrollView(
      children: <Widget>[
        KitSettingsSection(
          title: zh ? 'QuickJS-ng 运行时状态' : 'QuickJS-ng Runtime Status',
          note: available
              ? (zh
                    ? '引擎运行在独立 Isolate 沙箱中，所有外部脚本与主界面隔离，默认仅放行安全 UI 动作。'
                    : 'Scripts run inside isolated background Dart Isolates with memory caps, timeouts, and permission guards.')
              : (zh
                    ? '未检测到 libdenial_qjs.so，宿主已安全降级为原生内置预设渲染，桌面不受影响。'
                    : 'libdenial_qjs.so is unavailable; host gracefully falls back to built-in native manifests.'),
          children: <Widget>[
            KitSettingsRow(
              label: zh ? '引擎状态' : 'Runtime Engine',
              note: available
                  ? 'quickjs-ng ($arch)  |  $libPath\n$rootPath'
                  : (diag ?? (zh ? '缺失原生库' : 'Native library missing')),
              trailing: KitSettingsButton(
                label: zh ? '全部重载' : 'Reload All',
                icon: Icons.refresh,
                onTap: _busy
                    ? null
                    : () => unawaited(shellScriptManager.reloadAll()),
              ),
            ),
            KitSettingsRow(
              label: zh ? '运行遥测' : 'Telemetry',
              note: zh
                  ? '已发现 ${discovered.length} 个脚本包 (完整壳包 ${shellPacks.length}, 扩展与服务 ${extPacks.length})  |  最近全局重载 $reloadMs ms'
                  : 'Discovered ${discovered.length} packs (${shellPacks.length} shells, ${extPacks.length} extensions)  |  Last reload $reloadMs ms',
              trailing: Text(
                '${discovered.length}',
                style: KitSettingsType.value(context),
              ),
            ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '一键克隆预设为模块化 JS 壳包' : 'Clone Built-in Preset to JS Pack',
          note: zh
              ? '将当前激活桌面 ($activePresetName) 的布局、圆角与设置项导出至 shells/<id>/，生成可读可改的 index.js + surfaces.js 骨架。'
              : 'Export the active preset ($activePresetName) into shells/<id>/ as hot-editable CommonJS files (index.js, surfaces.js, settings.js).',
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
                            color: theme.colors.textPrimary.withValues(
                              alpha: 0.06,
                            ),
                            borderRadius: BorderRadius.circular(
                              style.corner(8),
                            ),
                            border: Border.all(
                              color: theme.colors.textPrimary.withValues(
                                alpha: 0.14,
                              ),
                              width: 0.8,
                            ),
                          ),
                          child: Material(
                            type: MaterialType.transparency,
                            child: TextField(
                              controller: _cloneIdCtrl,
                              style: KitSettingsType.rowLabel(context),
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                isDense: true,
                                hintText: zh
                                    ? '自定义壳包 ID (留空则用 custom_${activePreset.id})'
                                    : 'Custom pack ID (default: custom_${activePreset.id})',
                                hintStyle: KitSettingsType.note(context),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      KitSettingsButton(
                        label: zh ? '克隆为模块化 JS 壳包' : 'Clone to JS Pack',
                        icon: Icons.copy_all_rounded,
                        onTap: _busy ? null : () => _cloneActivePreset(context),
                      ),
                    ],
                  ),
                  if (_statusMessage != null) ...<Widget>[
                    const SizedBox(height: 8),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            _statusMessage!,
                            style: KitSettingsType.note(context).copyWith(
                              color: style.accent(theme),
                            ),
                          ),
                        ),
                        if (_lastClonedPackId != null)
                          KitSettingsButton(
                            label: zh ? '立即试穿 15 秒' : 'Try On (15s)',
                            onTap: () => unawaited(
                              shellScriptManager.activateShellWithTryOn(
                                _lastClonedPackId!,
                                previousPresetId: kitPreset.value,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        _buildPackSection(
          context,
          title: zh ? '完整壳包 (shells/)' : 'Full Shell Packs (shells/)',
          note: zh
              ? '接管整套桌面Manifest、顶栏、程序坞与面板。激活时将进入 15 秒安全试穿模式，超时自动回退原桌面。'
              : 'Takes over full desktop ShellManifest v1. Activating enters a 15s Try-On window with automatic rollback.',
          emptyText: zh
              ? '暂未在 shells/ 目录发现脚本壳包，可点击上方按钮从当前预设一键克隆。'
              : 'No packs in shells/. Clone the active preset above to start hacking.',
          packs: shellPacks,
          runtimePacks: runtimePacks,
          selectedId: activeSelection?.id,
        ),
        _buildPackSection(
          context,
          title: zh
              ? '叠加扩展与后台服务 (extensions/)'
              : 'Overlay Extensions & Services (extensions/)',
          note: zh
              ? '在不替换现有桌面的前提下挂载桌面小组件、后台定时/进程/DBus服务或启动器搜索源。'
              : 'Mount desktop widgets, background services, or launcher sources onto any active desktop.',
          emptyText: zh
              ? '暂未在 extensions/ 目录发现扩展或服务包。'
              : 'No extensions or services found in extensions/.',
          packs: extPacks,
          runtimePacks: runtimePacks,
          selectedId: activeSelection?.id,
        ),
        if (activeSelection != null && selectedSchema.isNotEmpty)
          ManifestSettingsForm(
            manifestId: activeSelection.id,
            schema: selectedSchema,
            titleOverride: zh && activeSelection.zhName.isNotEmpty
                ? activeSelection.zhName
                : activeSelection.name,
          ),
      ],
    );
  }

  ScriptPackMeta? _resolveSelectedPack(List<ScriptPackMeta> discovered) {
    if (discovered.isEmpty) return null;
    if (_selectedPackId != null) {
      for (final p in discovered) {
        if (p.id == _selectedPackId) return p;
      }
    }
    if (shellScriptManager.activeShellId != null) {
      for (final p in discovered) {
        if (p.id == shellScriptManager.activeShellId) return p;
      }
    }
    for (final p in discovered) {
      if (shellScriptManager.settingsSchemaForPack(p.id).isNotEmpty) {
        return p;
      }
    }
    return discovered.first;
  }

  Widget _buildPackSection(
    BuildContext context, {
    required String title,
    required String note,
    required String emptyText,
    required List<ScriptPackMeta> packs,
    required Map<String, Map<String, Object?>> runtimePacks,
    required String? selectedId,
  }) {
    return KitSettingsSection(
      title: title,
      note: note,
      children: <Widget>[
        if (packs.isEmpty)
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text(emptyText, style: KitSettingsType.note(context)),
          )
        else
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              children: <Widget>[
                for (final meta in packs)
                  ScriptPackCard(
                    meta: meta,
                    runtimeInfo: runtimePacks[meta.id],
                    selected: meta.id == selectedId,
                    hasSchema: shellScriptManager
                        .settingsSchemaForPack(meta.id)
                        .isNotEmpty,
                    onSelect: () => setState(() => _selectedPackId = meta.id),
                    onToggleEnabled: (v) =>
                        unawaited(shellScriptManager.setPackEnabled(meta.id, v)),
                    onReload: () =>
                        unawaited(shellScriptManager.reloadPack(meta.id)),
                    onTryOn: meta.mode == ScriptPackMode.shell
                        ? () => unawaited(
                            shellScriptManager.activateShellWithTryOn(
                              meta.id,
                              previousPresetId: kitPreset.value,
                            ),
                          )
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
                    onTogglePermission: (perm, next) => shellScriptManager
                        .setPermissionGranted(meta.id, perm, next),
                    onClearLogs: () =>
                        shellScriptManager.clearPackLogs(meta.id),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
