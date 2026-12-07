import 'dart:async';

import 'package:denial_design/kit_controls.dart' show KitSwitch;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show KitBarMode, shellManifestRegistry, shellSurfaceRuntime;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/manifest_settings_form.dart'
    show syncShellSettingsBlueprint;
import 'package:denial_module_engine/script_packs_cards.dart'
    show ScriptPermissionReviewBanner;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';

/// No-code "另存为我的风格" visual builder allowing users to name their style,
/// preview a live desktop thumbnail, customize/reorder Settings hubs, persist
/// a real [ShellSettingsBlueprint] into `~/.config/denial/presets/`, and
/// optionally export as a JS pack.
class CustomPresetBuilderSheet extends StatefulWidget {
  const CustomPresetBuilderSheet({
    required this.basePreset,
    required this.settings,
    required this.onSaved,
    required this.onCancel,
    super.key,
  });

  final ShellPreset basePreset;
  final BarSettings settings;
  final ValueChanged<String> onSaved;
  final VoidCallback onCancel;

  @override
  State<CustomPresetBuilderSheet> createState() =>
      _CustomPresetBuilderSheetState();
}

class _CustomPresetBuilderSheetState extends State<CustomPresetBuilderSheet> {
  late final TextEditingController _nameCtrl = TextEditingController();
  late final TextEditingController _barTitleCtrl = TextEditingController();
  late List<String> _hubOrder = <String>[
    'shell.home',
    'shell.appearance',
    'shell.bar',
    'shell.dock',
    'shell.extensions',
    'shell.system',
  ];
  final Set<String> _hiddenHubs = <String>{};
  bool _hideIslandTab = false;
  bool _hideWaveMag = false;
  bool _alsoExportJs = false;
  bool _saving = false;
  String? _error;
  String? _pendingSensitivePackId;
  String? _pendingSavedLabel;
  String? _pendingSavedMessage;
  Set<String> _pendingSensitivePerms = const <String>{};
  Set<String> _pendingUnreviewedPerms = const <String>{};

  static const Map<String, (String en, String zh)> _hubNames =
      <String, (String, String)>{
        'shell.home': ('Desktop Style', '桌面风格'),
        'shell.appearance': ('Appearance & Theme', '外观与主题'),
        'shell.bar': ('Status Bar & Desktop', '状态栏与桌面'),
        'shell.dock': ('Dock', '程序坞'),
        'shell.extensions': ('Extensions & Custom', '插件与定制'),
        'shell.system': ('System & Shortcuts', '系统与快捷'),
      };

  @override
  void initState() {
    super.initState();
    final curBp = kitSettingsBlueprint.blueprint;
    final barOv = curBp.overrideFor('shell.bar');
    final dockOv = curBp.overrideFor('shell.dock');
    _hideIslandTab = barOv?.hiddenTabs.contains('island') ?? false;
    _hideWaveMag = dockOv?.hiddenSections.contains('waveMagnification') ?? false;
    if (barOv?.zhTitle != null) {
      _barTitleCtrl.text = barOv!.zhTitle!;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _barTitleCtrl.dispose();
    super.dispose();
  }

  void _moveHub(int index, int delta) {
    final next = index + delta;
    if (next < 0 || next >= _hubOrder.length) return;
    setState(() {
      final item = _hubOrder.removeAt(index);
      _hubOrder.insert(next, item);
    });
  }

  ShellSettingsBlueprint _buildBlueprint() {
    final overrides = <String, ShellSettingsHubOverride>{};
    final customBarTitle = _barTitleCtrl.text.trim();
    for (final hubId in _hubOrder) {
      final isHidden = hubId != 'shell.home' && _hiddenHubs.contains(hubId);
      final hiddenTabs = <String>[
        if (hubId == 'shell.bar' && _hideIslandTab) 'island',
      ];
      final hiddenSections = <String>[
        if (hubId == 'shell.dock' && _hideWaveMag) 'waveMagnification',
      ];
      final ov = ShellSettingsHubOverride(
        title: hubId == 'shell.bar' && customBarTitle.isNotEmpty
            ? customBarTitle
            : null,
        zhTitle: hubId == 'shell.bar' && customBarTitle.isNotEmpty
            ? customBarTitle
            : null,
        hiddenTabs: hiddenTabs,
        hiddenSections: hiddenSections,
        hidden: isHidden,
      );
      if (!ov.isEmpty) {
        overrides[hubId] = ov;
      }
    }
    return ShellSettingsBlueprint(
      hubOverrides: overrides,
      hubOrder: List<String>.of(_hubOrder),
    );
  }

  Future<void> _saveStyle() async {
    if (_saving) return;
    final zh = kitIsChinese(context);
    final label = _nameCtrl.text.trim();
    if (label.isEmpty) {
      setState(() {
        _error = zh ? '请先输入一个风格名称' : 'Please enter a style name first';
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final bp = _buildBlueprint();
      final base = snapshotShellPreset(
        widget.settings,
        id: kitPresets.freshId(),
        label: label,
      );
      final preset = base.renamed(settingsBlueprint: bp);
      kitPresets.save(preset);
      final writtenFile = kitPresets.exportFile(preset);
      kitPreset.value = preset.id;
      syncShellSettingsBlueprint();

      var jsSuffix = '';
      String? exportedPackId;
      if (_alsoExportJs) {
        final root = shellScriptManager.rootDirectory;
        final activeManifest = shellManifestRegistry.resolveActive(
          widget.basePreset.id,
        );
        if (root != null && activeManifest != null) {
          final slug = label
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9_]+'), '_')
              .replaceAll(RegExp(r'^_+|_+$'), '');
          final targetId = slug.isEmpty ? 'my_style' : slug;
          final cloned = cloneManifestToScriptPack(
            rootDirectory: root,
            manifest: activeManifest.copyWith(
              name: label,
              zhName: label,
              settingsBlueprint: bp,
            ),
            targetId: targetId,
          );
          await shellScriptManager.reloadAll();
          exportedPackId = cloned.packId;
          jsSuffix = zh
              ? '，并已导出至 shells/${cloned.packId}/'
              : ', and exported to shells/${cloned.packId}/';
        }
      }

      if (!mounted) return;
      final pathHint = writtenFile != null
          ? ' (${writtenFile.uri.pathSegments.last})'
          : '';
      final savedMessage = zh
          ? '已保存「$label」并应用专属设置布局$pathHint$jsSuffix'
          : 'Saved "$label" with custom settings layout$pathHint$jsSuffix';
      if (exportedPackId != null) {
        final unreviewed = shellScriptManager
            .unreviewedSensitivePermissionsForPack(exportedPackId);
        if (unreviewed.isNotEmpty) {
          setState(() {
            _pendingSensitivePackId = exportedPackId;
            _pendingSavedLabel = label;
            _pendingSavedMessage = savedMessage;
            _pendingSensitivePerms = shellScriptManager
                .unapprovedSensitivePermissionsForPack(exportedPackId!);
            _pendingUnreviewedPerms = unreviewed;
          });
          return;
        }
      }
      widget.onSaved(savedMessage);
    } on Object catch (err) {
      if (!mounted) return;
      setState(() => _error = zh ? '保存失败: $err' : 'Save failed: $err');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: dark ? 0.045 : 0.032),
        borderRadius: BorderRadius.circular(style.corner(11)),
        border: Border.all(color: accent.withValues(alpha: 0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _MiniStylePreviewThumb(
                accent: accent,
                dark: dark,
                barHidden: shellSurfaceRuntime.barMode == KitBarMode.hidden,
                dockVisible: kitDockEnabled.value,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      zh ? '另存为我的风格' : 'Save as My Style',
                      style: KitSettingsType.rowLabel(context).copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      zh
                          ? '保存当前外观、状态栏与程序坞配置，并可无代码定制该风格显示的设置分组。'
                          : 'Captures your live look, bar, and dock layout along with a custom Settings blueprint.',
                      style: KitSettingsType.note(context),
                    ),
                    const SizedBox(height: 10),
                    KitSettingsTextField(
                      controller: _nameCtrl,
                      hint: zh
                          ? '输入风格名称（例如：极简办公）'
                          : 'Style name (e.g. Clean Studio)',
                      onSubmitted: () => unawaited(_saveStyle()),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            zh ? '定制该风格的设置侧栏与显示项' : 'Customize Settings Hubs for This Style',
            style: KitSettingsType.sectionTitle(context),
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < _hubOrder.length; i++)
            Builder(
              builder: (context) {
                final id = _hubOrder[i];
                final locked = id == 'shell.home';
                final visible = locked || !_hiddenHubs.contains(id);
                final names = _hubNames[id] ?? (id, id);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: <Widget>[
                      KitSwitch(
                        value: visible,
                        onChanged: locked
                            ? null
                            : (v) => setState(() {
                                if (v) {
                                  _hiddenHubs.remove(id);
                                } else {
                                  _hiddenHubs.add(id);
                                }
                              }),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          zh ? names.$2 : names.$1,
                          style: KitSettingsType.caption(
                            context,
                            color: visible
                                ? theme.colors.textPrimary
                                : theme.colors.textTertiary,
                          ),
                        ),
                      ),
                      KitSettingsButton(
                        label: '↑',
                        onTap: i > 0 ? () => _moveHub(i, -1) : null,
                      ),
                      const SizedBox(width: 4),
                      KitSettingsButton(
                        label: '↓',
                        onTap: i < _hubOrder.length - 1
                            ? () => _moveHub(i, 1)
                            : null,
                      ),
                    ],
                  ),
                );
              },
            ),
          const SizedBox(height: 8),
          KitSettingsTextField(
            controller: _barTitleCtrl,
            autofocus: false,
            hint: zh
                ? '状态栏分组名称（可选，如：任务栏与桌面）'
                : 'Custom bar hub title (optional)',
            onSubmitted: () => unawaited(_saveStyle()),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              KitSettingsChip(
                label: zh ? '默认折叠「灵动岛」页签' : 'Hide Dynamic Island tab',
                selected: _hideIslandTab,
                onTap: () => setState(() => _hideIslandTab = !_hideIslandTab),
              ),
              KitSettingsChip(
                label: zh ? '默认折叠「波浪放大」' : 'Hide wave magnification',
                selected: _hideWaveMag,
                onTap: () => setState(() => _hideWaveMag = !_hideWaveMag),
              ),
              KitSettingsChip(
                label: zh ? '同时导出为 JS 风格包' : 'Also export as JS pack',
                selected: _alsoExportJs,
                onTap: () => setState(() => _alsoExportJs = !_alsoExportJs),
              ),
            ],
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: KitSettingsType.note(
                context,
                color: const Color(0xffff453a),
              ),
            ),
          ],
          if (_pendingSensitivePackId != null) ...<Widget>[
            const SizedBox(height: 10),
            ScriptPermissionReviewBanner(
              permissions: _pendingSensitivePerms,
              unreviewedPermissions: _pendingUnreviewedPerms,
              packLabel: _pendingSavedLabel ?? _pendingSensitivePackId,
              titleOverride: zh
                  ? '导出的 JS 风格包申请以下敏感权限 (默认已拒绝)'
                  : 'Exported JS pack requests sensitive permissions (denied by default)',
              onApprove: () {
                final packId = _pendingSensitivePackId!;
                final baseMsg = _pendingSavedMessage ?? '';
                shellScriptManager.approvePermissionsForPack(
                  packId,
                  _pendingSensitivePerms,
                );
                setState(() => _pendingSensitivePackId = null);
                widget.onSaved(
                  zh
                      ? '$baseMsg (已批准敏感权限)'
                      : '$baseMsg (sensitive permissions approved)',
                );
              },
              onDeny: () {
                final packId = _pendingSensitivePackId!;
                final baseMsg = _pendingSavedMessage ?? '';
                shellScriptManager.denyPermissionsForPack(
                  packId,
                  _pendingUnreviewedPerms,
                );
                setState(() => _pendingSensitivePackId = null);
                widget.onSaved(
                  zh
                      ? '$baseMsg (保持拒绝敏感权限)'
                      : '$baseMsg (sensitive permissions kept denied)',
                );
              },
            ),
          ] else ...<Widget>[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                KitSettingsButton(
                  label: zh ? '取消' : 'Cancel',
                  onTap: _saving ? null : widget.onCancel,
                ),
                const SizedBox(width: 8),
                KitSettingsButton(
                  label: _saving
                      ? (zh ? '保存中…' : 'Saving…')
                      : (zh ? '保存风格' : 'Save Style'),
                  icon: Icons.check_rounded,
                  primary: true,
                  onTap: _saving ? null : () => unawaited(_saveStyle()),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniStylePreviewThumb extends StatelessWidget {
  const _MiniStylePreviewThumb({
    required this.accent,
    required this.dark,
    required this.barHidden,
    required this.dockVisible,
  });

  final Color accent;
  final bool dark;
  final bool barHidden;
  final bool dockVisible;

  @override
  Widget build(BuildContext context) {
    final bgTop = dark ? const Color(0xff1c2436) : const Color(0xffdbe8ff);
    final bgBottom = Color.lerp(bgTop, accent, dark ? 0.36 : 0.28)!;
    final barColor = dark
        ? const Color(0xb010141c)
        : const Color(0xd8ffffff);
    return Container(
      width: 112,
      height: 74,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[bgTop, bgBottom],
        ),
        border: Border.all(
          color: accent.withValues(alpha: 0.40),
          width: 1,
        ),
      ),
      child: Stack(
        children: <Widget>[
          if (!barHidden)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 12,
              child: Container(
                decoration: BoxDecoration(
                  color: barColor,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(9),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Container(
                      width: 12,
                      height: 4,
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Container(
                      width: 18,
                      height: 5,
                      decoration: BoxDecoration(
                        color: dark
                            ? const Color(0x99ffffff)
                            : const Color(0x99000000),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (dockVisible)
            Positioned(
              left: 18,
              right: 18,
              bottom: 6,
              height: 14,
              child: Container(
                decoration: BoxDecoration(
                  color: barColor,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: <Widget>[
                    for (var i = 0; i < 4; i++)
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: i == 0 ? accent : accent.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
