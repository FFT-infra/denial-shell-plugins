import 'dart:async';

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart' show kitModules;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/manifest_settings_form.dart';
import 'package:denial_module_engine/script_packs_cards.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';
import 'package:denial_module_engine/shell_surface_runtime.dart';
import 'package:flutter/material.dart'
    show Icons, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../island/island.dart' show setIslandHomeActions;
import '../l10n.dart';
import 'bar_settings_panel.dart' show ShellPresetShelfView;
import 'settings_mini_desktop_canvas.dart';
import 'shell_home_style_status_card.dart';

/// Canonical Hub 1 (`shell.home` — "Shells & Presets" / "壳包与预设"):
/// - Tab 1 (`gallery`): Built-in presets + JS `shells/` packs, L1 provenance
///   badge, 15s Try-On + Keep/Revert controls, and 1-click Clone Preset to JS.
/// - Tab 2 (`snapshots`): PresetTools export/import/reset + shell defaults reset.
class ShellHomeHubPage extends ConsumerStatefulWidget {
  const ShellHomeHubPage({super.key});

  @override
  ConsumerState<ShellHomeHubPage> createState() => _ShellHomeHubPageState();
}

class _ShellHomeHubPageState extends ConsumerState<ShellHomeHubPage> {
  static const List<String> _validTabs = <String>['gallery', 'snapshots'];

  late String _tab = _initialTab();
  int _lastNonce = kitSettingsRoute.value?.nonce ?? -1;

  final TextEditingController _cloneIdCtrl = TextEditingController();
  String? _expandedPackId;
  String? _cloneMessage;
  String? _lastClonedPackId;
  String? _pendingReviewPackId;
  String? _pendingTryOnPackId;
  bool _busy = false;

  static String _initialTab() {
    final active = kitSettingsActiveTab('shell.home');
    return active != null && _validTabs.contains(active) ? active : 'gallery';
  }

  @override
  void initState() {
    super.initState();
    kitSettingsRoute.addListener(_onRouteChanged);
    kitPreset.addListener(_changed);
    kitPresets.addListener(_changed);
    kitStyle.addListener(_changed);
    shellScriptManager.addListener(_changed);
    shellScriptManager.tryOn.addListener(_changed);
    shellManifestRegistry.addListener(_changed);
  }

  @override
  void dispose() {
    kitSettingsRoute.removeListener(_onRouteChanged);
    kitPreset.removeListener(_changed);
    kitPresets.removeListener(_changed);
    kitStyle.removeListener(_changed);
    shellScriptManager.removeListener(_changed);
    shellScriptManager.tryOn.removeListener(_changed);
    shellManifestRegistry.removeListener(_changed);
    _cloneIdCtrl.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _onRouteChanged() {
    final route = kitSettingsRoute.value;
    if (route == null ||
        route.pageId != 'shell.home' ||
        route.nonce == _lastNonce) {
      return;
    }
    _lastNonce = route.nonce;
    if (route.tabId != null && _validTabs.contains(route.tabId) && mounted) {
      setState(() => _tab = route.tabId!);
    }
  }

  Future<void> _cloneActivePreset(BuildContext context) async {
    final zh = kitIsChinese(context);
    final root = shellScriptManager.rootDirectory;
    final current = shellManifestRegistry.resolveActive(kitPreset.value);
    if (root == null || current == null) {
      setState(() {
        _cloneMessage = zh
            ? '未找到脚本根目录或当前活跃预设清单'
            : 'Script root directory or active manifest unavailable';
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
      final unreviewed = shellScriptManager.unreviewedSensitivePermissionsForPack(
        result.packId,
      );
      setState(() {
        _expandedPackId = result.packId;
        _lastClonedPackId = result.packId;
        _pendingReviewPackId = unreviewed.isNotEmpty ? result.packId : null;
        _cloneIdCtrl.clear();
        _cloneMessage = unreviewed.isNotEmpty
            ? (zh
                  ? '已克隆至 shells/${result.packId}/。该风格包包含敏感权限 (${unreviewed.join(', ')})，默认已拒绝，请在下方确认。'
                  : 'Cloned to shells/${result.packId}/. Sensitive permissions (${unreviewed.join(', ')}) are denied by default until approved below.')
            : (zh
                  ? '已克隆至 shells/${result.packId}/ (index.js, surfaces.json, settings.js)'
                  : 'Cloned to shells/${result.packId}/ (index.js, surfaces.json, settings.js)');
      });
    } on Object catch (err) {
      if (!mounted) return;
      setState(() {
        _cloneMessage = zh ? '克隆失败: $err' : 'Clone failed: $err';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePackEnabled(String packId, bool enabled) async {
    await shellScriptManager.setPackEnabled(packId, enabled);
    if (!mounted) return;
    if (enabled) {
      final unreviewed = shellScriptManager.unreviewedSensitivePermissionsForPack(
        packId,
      );
      setState(() {
        _pendingReviewPackId = unreviewed.isNotEmpty ? packId : null;
      });
    } else if (_pendingReviewPackId == packId || _pendingTryOnPackId == packId) {
      setState(() {
        if (_pendingReviewPackId == packId) _pendingReviewPackId = null;
        if (_pendingTryOnPackId == packId) _pendingTryOnPackId = null;
      });
    }
  }

  void _requestTryOn(String packId) {
    final unreviewed = shellScriptManager.unreviewedSensitivePermissionsForPack(
      packId,
    );
    if (unreviewed.isNotEmpty) {
      setState(() => _pendingTryOnPackId = packId);
      return;
    }
    unawaited(
      shellScriptManager.activateShellWithTryOn(
        packId,
        previousPresetId: kitPreset.value,
      ),
    );
  }

  void _resetShellOverrides() {
    kitSurfaceMode.value = null;
    kitPanelStyle.value = null;
    kitWidgetStyle.value = null;
    kitSaturate.value = true;
    kitGlassPreset.value = KitGlassPreset.system;
    kitGlassFrost.value = KitGlassFrostNotifier.defaultValue;
    kitGlassFollowSystem.value = false;
    kitGlassOpacity.value = 0.42;
    kitGlassRefraction.value = 1.0;
    kitGlassRim.value = 1.0;
    kitGlassBlur.value = 1.0;
    kitGlassSurfaces.clearAll();
    kitGlassTint.value = false;
    kitGlassBatterySaver.value = false;
    kitSpeed.value = 1.0;
    kitShellScale.value = null;
  }

  void _restoreBarDefaults() {
    kitSaturate.value = true;
    kitGlassRefraction.value = 1.0;
    kitGlassRim.value = 1.0;
    kitGlassBlur.value = 1.0;
    kitGlassSurfaces.clearAll();
    kitModules.loadJson(const <Object>[], persist: true);
    setIslandHomeActions(const <String>[]);
    ref
        .read(barSettingsProvider.notifier)
        .save((s) => BarSettings(recentsClearedAt: s.recentsClearedAt));
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final activePreset = ShellPreset.byId(kitPreset.value);
    final activeJsShell = shellScriptManager.activeShellId;
    final presetName = activePreset.group == ShellPresetGroup.user
        ? activePreset.label
        : context.tr(activePreset.label);
    final statusPillLabel = activeJsShell != null
        ? (zh ? '风格包：$activeJsShell' : 'Pack: $activeJsShell')
        : (zh ? '当前：$presetName' : 'Active: $presetName');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsSubTabs<String>(
          active: _tab,
          onChanged: (next) => setState(() => _tab = next),
          trailing: _tab == 'snapshots'
              ? KitSettingsStatusPill(label: statusPillLabel)
              : null,
          tabs: <KitSettingsSubTab<String>>[
            KitSettingsSubTab<String>(
              id: 'gallery',
              label: zh ? '桌面风格画廊' : 'Style Gallery',
              icon: Icons.auto_awesome_mosaic_outlined,
            ),
            KitSettingsSubTab<String>(
              id: 'snapshots',
              label: zh ? '快照与备份' : 'Snapshots & Backup',
              icon: Icons.backup_outlined,
            ),
          ],
        ),
        Expanded(
          child: KitSettingsScrollView(
            children: _tab == 'gallery'
                ? _buildGalleryTab(context, settings, activePreset)
                : _buildSnapshotsTab(context, settings, activePreset),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildGalleryTab(
    BuildContext context,
    BarSettings settings,
    ShellPreset activePreset,
  ) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final tryOn = shellScriptManager.tryOn;
    final snap = shellScriptManager.statusSnapshot();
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
    final shellPacks = shellScriptManager
        .discoveredPacks()
        .where((p) => p.mode == ScriptPackMode.shell)
        .toList(growable: false);
    final activePresetName = zh
        ? kitTr(context, activePreset.label)
        : activePreset.label;

    return <Widget>[
      if (tryOn.isActive)
        KitSettingsSection(
          title: zh ? '15 秒安全试穿进行中' : '15s Safe Try-On Active',
          children: <Widget>[
            KitSettingsRow(
              label: zh
                  ? '正在试穿风格包 ${tryOn.state.packId}（剩余 ${tryOn.state.remainingSeconds} 秒）'
                  : 'Trying style pack ${tryOn.state.packId} (${tryOn.state.remainingSeconds}s remaining)',
              note: zh
                  ? '超时后将自动回退到原桌面，点击「保留」即可持久启用。'
                  : 'Automatically reverts when timer expires; click Keep to persist.',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  KitSettingsButton(
                    label: zh ? '保留此风格' : 'Keep',
                    primary: true,
                    onTap: () => tryOn.confirmKeep(),
                  ),
                  const SizedBox(width: 8),
                  KitSettingsButton(
                    label: zh ? '立即回退' : 'Revert',
                    danger: true,
                    onTap: () => unawaited(tryOn.revertNow()),
                  ),
                ],
              ),
            ),
          ],
        ),
      const SettingsMiniDesktopCanvas(),
      KitSettingsAnchor(
        anchorId: 'home.style_status',
        child: ShellHomeStyleStatusCard(
          activePreset: activePreset,
          settings: settings,
        ),
      ),
      KitSettingsAnchor(
        anchorId: 'home.presets',
        child: ShellPresetShelfView(settings: settings, showTools: false),
      ),
      const ShellBlueprintCustomSections(hubId: 'shell.home', tabId: 'gallery'),
      KitSettingsAdvancedSection(
        title: zh ? '高级与开发者（JS 风格包与克隆）' : 'Advanced & Developer (JS Style Packs)',
        subtitle: zh
            ? '管理自定义 JS 风格包或将当前预设克隆为可编程代码包'
            : 'Manage custom JS style packs or clone the active preset into code',
        icon: Icons.code_rounded,
        initiallyExpanded: shellPacks.isNotEmpty || _cloneMessage != null,
        children: <Widget>[
      KitSettingsSection(
        title: zh ? '一键克隆当前预设为 JS 风格包' : 'Clone Active Preset to JS Pack',
        note: zh
            ? '将当前桌面 ($activePresetName) 的布局、圆角与选项导出到 shells/<id>/，生成可热编辑的代码骨架。'
            : 'Export $activePresetName into shells/<id>/ as hot-editable JS files (index.js, surfaces.js, settings.js).',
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
                          borderRadius: BorderRadius.circular(style.corner(8)),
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
                                  ? '自定义风格包 ID (留空则用 custom_${activePreset.id})'
                                  : 'Custom pack ID (default: custom_${activePreset.id})',
                              hintStyle: KitSettingsType.note(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    KitSettingsButton(
                      label: zh ? '克隆为 JS 风格包' : 'Clone to JS',
                      icon: Icons.copy_all_rounded,
                      onTap: _busy ? null : () => _cloneActivePreset(context),
                    ),
                  ],
                ),
                if (_cloneMessage != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          _cloneMessage!,
                          style: KitSettingsType.note(
                            context,
                          ).copyWith(color: style.accent(theme)),
                        ),
                      ),
                      if (_lastClonedPackId != null)
                        KitSettingsButton(
                          label: zh ? '试穿 15 秒' : 'Try On (15s)',
                          onTap: () => _requestTryOn(_lastClonedPackId!),
                        ),
                    ],
                  ),
                ],
                if (_pendingReviewPackId != null &&
                    shellScriptManager
                        .unreviewedSensitivePermissionsForPack(
                          _pendingReviewPackId!,
                        )
                        .isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Builder(
                    builder: (context) {
                      final packId = _pendingReviewPackId!;
                      final perms = shellScriptManager
                          .unreviewedSensitivePermissionsForPack(packId);
                      return ScriptPermissionReviewBanner(
                        packLabel: packId,
                        permissions: perms,
                        unreviewedPermissions: perms,
                        onApprove: () {
                          shellScriptManager.approvePermissionsForPack(
                            packId,
                            perms,
                          );
                          setState(() => _pendingReviewPackId = null);
                        },
                        onDeny: () {
                          shellScriptManager.denyPermissionsForPack(
                            packId,
                            perms,
                          );
                          setState(() => _pendingReviewPackId = null);
                        },
                        onCancel: () =>
                            setState(() => _pendingReviewPackId = null),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      KitSettingsSection(
        title: zh ? '已安装的 JS 风格包 (shells/)' : 'Installed JS Style Packs (shells/)',
        note: zh
            ? '风格包可声明式替换整套状态栏、程序坞与面板，激活时默认进入 15 秒试穿保护。'
            : 'Style packs replace desktop surfaces declaratively with automatic 15s Try-On rollback protection.',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            KitSettingsButton(
              label: zh ? '打开目录' : 'Open Folder',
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
              label: zh ? '重载列表' : 'Reload',
              icon: Icons.refresh_rounded,
              onTap: _busy
                  ? null
                  : () => unawaited(shellScriptManager.reloadAll()),
            ),
          ],
        ),
        children: <Widget>[
          if (shellPacks.isEmpty)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                zh
                    ? '暂未在 shells/ 目录发现风格包，可点击上方按钮从任意内置预设一键克隆。'
                    : 'No packs in shells/ yet. Clone any built-in preset above to get started.',
                style: KitSettingsType.note(context),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                children: <Widget>[
                  if (_pendingTryOnPackId != null &&
                      shellScriptManager
                          .unreviewedSensitivePermissionsForPack(
                            _pendingTryOnPackId!,
                          )
                          .isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      child: Builder(
                        builder: (context) {
                          final packId = _pendingTryOnPackId!;
                          final perms = shellScriptManager
                              .unreviewedSensitivePermissionsForPack(packId);
                          return ScriptPermissionReviewBanner(
                            packLabel: packId,
                            titleOverride: zh
                                ? '试穿前确认敏感权限: $packId'
                                : 'Review sensitive permissions before Try On: $packId',
                            permissions: perms,
                            unreviewedPermissions: perms,
                            approveLabel: zh ? '批准并试穿 15 秒' : 'Approve & Try On',
                            denyLabel: zh ? '保持拒绝并试穿' : 'Keep Denied & Try On',
                            onApprove: () {
                              shellScriptManager.approvePermissionsForPack(
                                packId,
                                perms,
                              );
                              setState(() => _pendingTryOnPackId = null);
                              unawaited(
                                shellScriptManager.activateShellWithTryOn(
                                  packId,
                                  previousPresetId: kitPreset.value,
                                ),
                              );
                            },
                            onDeny: () {
                              shellScriptManager.denyPermissionsForPack(
                                packId,
                                perms,
                              );
                              setState(() => _pendingTryOnPackId = null);
                              unawaited(
                                shellScriptManager.activateShellWithTryOn(
                                  packId,
                                  previousPresetId: kitPreset.value,
                                ),
                              );
                            },
                            onCancel: () =>
                                setState(() => _pendingTryOnPackId = null),
                          );
                        },
                      ),
                    ),
                  for (final meta in shellPacks)
                    Builder(
                      builder: (context) {
                        final schema = shellScriptManager.settingsSchemaForPack(
                          meta.id,
                        );
                        final expanded =
                            _expandedPackId == meta.id && schema.isNotEmpty;
                        return ScriptPackCard(
                          meta: meta,
                          runtimeInfo: runtimePacks[meta.id],
                          selected: expanded,
                          hasSchema: schema.isNotEmpty,
                          onSelect: () => setState(() {
                            _expandedPackId = expanded ? null : meta.id;
                          }),
                          onToggleEnabled: (v) =>
                              unawaited(_togglePackEnabled(meta.id, v)),
                          onReload: () =>
                              unawaited(shellScriptManager.reloadPack(meta.id)),
                          onTryOn: () => _requestTryOn(meta.id),
                          onDeactivate: () {
                            if (shellScriptManager.tryOn.isActive &&
                                shellScriptManager.tryOn.state.packId ==
                                    meta.id) {
                              unawaited(shellScriptManager.tryOn.revertNow());
                            } else {
                              shellScriptManager.deactivateShell();
                            }
                          },
                          onTogglePermission: (perm, next) => shellScriptManager
                              .setPermissionGranted(meta.id, perm, next),
                          onApproveSensitive: () => shellScriptManager
                              .approvePermissionsForPack(
                                meta.id,
                                shellScriptManager
                                    .unapprovedSensitivePermissionsForPack(
                                      meta.id,
                                    ),
                              ),
                          onDenySensitive: () => shellScriptManager
                              .denyPermissionsForPack(
                                meta.id,
                                shellScriptManager
                                    .unreviewedSensitivePermissionsForPack(
                                      meta.id,
                                    ),
                              ),
                          onClearLogs: () =>
                              shellScriptManager.clearPackLogs(meta.id),
                          onOpenFolder: () =>
                              unawaited(openScriptPackFolder(meta.directoryPath)),
                          inlineConfig: expanded
                              ? ManifestSettingsForm(
                                  key: ValueKey<String>(
                                    'home_cfg_${meta.id}',
                                  ),
                                  manifestId: meta.id,
                                  schema: schema,
                                  titleOverride: zh && meta.zhName.isNotEmpty
                                      ? meta.zhName
                                      : meta.name,
                                  embedded: true,
                                )
                              : null,
                        );
                      },
                    ),
                ],
              ),
            ),
        ],
      ),
        ],
      ),
      const KitSettingsShowAllUnderlyingBar(),
    ];
  }

  List<Widget> _buildSnapshotsTab(
    BuildContext context,
    BarSettings settings,
    ShellPreset activePreset,
  ) {
    final zh = kitIsChinese(context);
    final modified = shellPresetModified(activePreset, settings);
    return <Widget>[
      KitSettingsSection(
        title: zh ? '预设快照与导入导出' : 'Preset Snapshots & Bundles',
        note: zh
            ? '保存当前桌面为新预设、通过剪贴板或文件分享完整配置包，并支持一键撤销上次导入。'
            : 'Save your current setup as a preset, export or import complete bundles via file or clipboard, and undo the last import.',
        children: <Widget>[
          PresetTools(
            current: activePreset,
            modified: modified,
            settings: settings,
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Reset'),
        note: context.tr(
          'Menu Bar Defaults resets top bar layout and items; Shell Overrides clears surface material, panel style, glass sliders, speed and custom scale.',
        ),
        children: <Widget>[
          KitSettingsRow(
            label: context.tr('Restore defaults'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KitSettingsButton(
                  label: context.tr('Reset Shell Overrides'),
                  onTap: _resetShellOverrides,
                ),
                const SizedBox(width: 8),
                KitSettingsButton(
                  label: context.tr('Restore Bar Defaults'),
                  danger: true,
                  onTap: _restoreBarDefaults,
                ),
              ],
            ),
          ),
        ],
      ),
    ];
  }
}
