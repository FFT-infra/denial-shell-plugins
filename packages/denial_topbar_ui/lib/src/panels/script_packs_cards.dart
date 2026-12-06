import 'package:denial_design/kit_controls.dart' show KitSwitch;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

/// Card widget displaying one discovered script pack (`shells/` or
/// `extensions/`), declared permission pills, runtime telemetry, errors, and
/// live lifecycle actions (enable toggle, reload, 15s Try-On, deactivate).
class ScriptPackCard extends StatelessWidget {
  const ScriptPackCard({
    super.key,
    required this.meta,
    required this.runtimeInfo,
    required this.selected,
    required this.hasSchema,
    required this.onSelect,
    required this.onToggleEnabled,
    required this.onReload,
    required this.onTryOn,
    required this.onDeactivate,
  });

  final ScriptPackMeta meta;
  final Map<String, Object?>? runtimeInfo;
  final bool selected;
  final bool hasSchema;
  final VoidCallback onSelect;
  final ValueChanged<bool> onToggleEnabled;
  final VoidCallback onReload;
  final VoidCallback? onTryOn;
  final VoidCallback? onDeactivate;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final status = !meta.enabled
        ? 'disabled'
        : (runtimeInfo?['status']?.toString() ?? 'idle');
    final isActive = runtimeInfo?['active'] == true;
    final reloadMs = runtimeInfo?['lastReloadMs'] is num
        ? (runtimeInfo!['lastReloadMs'] as num).round()
        : 0;
    final memBytes = runtimeInfo?['memoryUsageBytes'] is num
        ? (runtimeInfo!['memoryUsageBytes'] as num).toInt()
        : 0;
    final surfaces = runtimeInfo?['surfaces'] is num
        ? (runtimeInfo!['surfaces'] as num).toInt()
        : 0;
    final error = runtimeInfo?['error']?.toString();
    final diags = runtimeInfo?['diagnostics'] is List
        ? (runtimeInfo!['diagnostics'] as List).map((e) => '$e').toList()
        : const <String>[];

    final (statusLabel, statusColor) = switch (status) {
      'active' => (zh ? '已激活' : 'Active', const Color(0xff30d158)),
      'running' => (zh ? '运行中' : 'Running', const Color(0xff30d158)),
      'ready' || 'loaded' => (zh ? '就绪' : 'Ready', accent),
      'error' => (zh ? '异常' : 'Error', const Color(0xffff453a)),
      'disabled' => (
        zh ? '已禁用' : 'Disabled',
        theme.colors.textSecondary,
      ),
      _ => (zh ? '空闲' : 'Idle', theme.colors.textSecondary),
    };

    final displayName = zh && meta.zhName.isNotEmpty ? meta.zhName : meta.name;
    final modeLabel = switch (meta.mode) {
      ScriptPackMode.shell => zh ? '完整壳包' : 'Full Shell',
      ScriptPackMode.widget =>
        meta.contributions.service
            ? (zh ? '组件与服务' : 'Widget + Service')
            : (zh ? '桌面扩展' : 'Extension'),
      ScriptPackMode.service => zh ? '后台服务' : 'Service',
    };

    return Pressable(
      onTap: onSelect,
      scale: 0.995,
      shape: BorderRadius.circular(style.corner(12)),
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.08)
              : theme.colors.textPrimary.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(style.corner(12)),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.55)
                : theme.colors.textPrimary.withValues(alpha: 0.10),
            width: selected ? 1.4 : 0.9,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KitSettingsType.rowLabel(context).copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _PillTag(label: modeLabel, color: accent),
                          const SizedBox(width: 6),
                          _PillTag(label: statusLabel, color: statusColor),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        meta.id,
                        style: KitSettingsType.note(context),
                      ),
                    ],
                  ),
                ),
                KitSwitch(
                  value: meta.enabled,
                  onChanged: onToggleEnabled,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                if (meta.permissions.isEmpty)
                  _PillTag(
                    label: zh ? '只读安全沙箱' : 'Read-only sandbox',
                    color: theme.colors.textSecondary,
                  )
                else
                  for (final perm in meta.permissions.toList()..sort())
                    _PillTag(
                      label: perm,
                      color: const Color(0xffff9f0a),
                    ),
                if (meta.contributions.launcherSource)
                  _PillTag(
                    label: zh ? '启动器搜索源' : 'Launcher Source',
                    color: const Color(0xffbf5af2),
                  ),
                if (hasSchema)
                  _PillTag(
                    label: zh ? '含配置项' : 'Configurable',
                    color: accent,
                  ),
              ],
            ),
            if (meta.enabled && runtimeInfo != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                zh
                    ? '重载耗时: $reloadMs ms  |  内存: ${(memBytes / 1024).round()} KiB  |  挂载表面: $surfaces'
                    : 'Reload: $reloadMs ms  |  Memory: ${(memBytes / 1024).round()} KiB  |  Surfaces: $surfaces',
                style: KitSettingsType.note(context),
              ),
            ],
            if (error != null && error.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xffff453a).withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(style.corner(8)),
                ),
                child: Text(
                  error,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: const Color(0xffff453a),
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ] else if (diags.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                diags.last,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: KitSettingsType.note(context).copyWith(
                  color: const Color(0xffff9f0a),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                KitSettingsButton(
                  label: zh ? '重载' : 'Reload',
                  icon: Icons.refresh,
                  onTap: onReload,
                ),
                if (meta.mode == ScriptPackMode.shell && meta.enabled)
                  isActive
                      ? KitSettingsButton(
                          label: zh ? '停用并回退' : 'Deactivate',
                          danger: true,
                          onTap: onDeactivate,
                        )
                      : KitSettingsButton(
                          label: zh ? '试穿 15 秒' : 'Try On (15s)',
                          icon: Icons.play_arrow_rounded,
                          onTap: onTryOn,
                        ),
                if (hasSchema)
                  KitSettingsButton(
                    label: selected
                        ? (zh ? '已展开配置' : 'Selected')
                        : (zh ? '编辑配置' : 'Configure'),
                    onTap: onSelect,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PillTag extends StatelessWidget {
  const _PillTag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: color.withValues(alpha: 0.35), width: 0.7),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w500,
        color: color,
        decoration: TextDecoration.none,
      ),
    ),
  );
}
