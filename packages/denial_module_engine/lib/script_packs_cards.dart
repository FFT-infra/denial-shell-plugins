import 'package:denial_design/kit_controls.dart' show KitSwitch;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'shell_script_runtime.dart';

/// Localized concise meaning for sensitive script permissions shown in review
/// banners.
String scriptSensitivePermissionMeaning(
  String perm, {
  required bool chinese,
}) => switch (perm) {
  'system.exec' => chinese ? '运行本地进程' : 'Run local processes',
  'system.dbus' => chinese ? '调用 DBus 服务' : 'Call DBus services',
  'fs.read' => chinese ? '读取扩展目录外文件' : 'Read files outside pack directory',
  'fs.write' => chinese ? '写入扩展目录外文件' : 'Write files outside pack directory',
  ScriptPermissionsStore.permNetworkLocalhost =>
    chinese ? '访问本机回环服务' : 'Access localhost loopback services',
  '*' => chinese ? '全部主机与敏感权限' : 'Full host and privileged access',
  _ => ScriptPermissionsStore.permissionDescriptions[perm] ?? perm,
};

/// Compact review banner listing unapproved sensitive permissions for a pack
/// with one-click Approve and Keep Denied actions.
class ScriptPermissionReviewBanner extends StatelessWidget {
  const ScriptPermissionReviewBanner({
    super.key,
    required this.permissions,
    required this.unreviewedPermissions,
    this.packLabel,
    this.titleOverride,
    this.approveLabel,
    this.denyLabel,
    this.cancelLabel,
    this.onApprove,
    this.onDeny,
    this.onCancel,
  });

  final Set<String> permissions;
  final Set<String> unreviewedPermissions;
  final String? packLabel;
  final String? titleOverride;
  final String? approveLabel;
  final String? denyLabel;
  final String? cancelLabel;
  final VoidCallback? onApprove;
  final VoidCallback? onDeny;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    if (permissions.isEmpty) return const SizedBox.shrink();
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final sorted = permissions.toList()..sort();
    final hasUnreviewed = sorted.any(unreviewedPermissions.contains);
    const warnColor = Color(0xffff9f0a);
    final title =
        titleOverride ??
        (hasUnreviewed
            ? (zh
                  ? '${packLabel != null ? '$packLabel: ' : ''}包含敏感权限 (默认已拒绝)'
                  : '${packLabel != null ? '$packLabel: ' : ''}Sensitive permissions (denied by default)')
            : (zh
                  ? '${packLabel != null ? '$packLabel: ' : ''}敏感权限已拒绝'
                  : '${packLabel != null ? '$packLabel: ' : ''}Sensitive permissions denied'));

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: warnColor.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(style.corner(9)),
        border: Border.all(
          color: warnColor.withValues(alpha: 0.36),
          width: 0.9,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.shield_outlined, size: 15, color: warnColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: KitSettingsType.caption(
                    context,
                    color: theme.colors.textPrimary,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final perm in sorted)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                '$perm: ${scriptSensitivePermissionMeaning(perm, chinese: zh)}'
                '${unreviewedPermissions.contains(perm) ? (zh ? ' (待审批)' : ' (Pending)') : (zh ? ' (已拒绝)' : ' (Denied)')}',
                style: KitSettingsType.note(
                  context,
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
          if (onApprove != null || onDeny != null || onCancel != null) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: <Widget>[
                if (onApprove != null)
                  KitSettingsButton(
                    label: approveLabel ??
                        (zh ? '批准全部敏感权限' : 'Approve Sensitive'),
                    icon: Icons.verified_user_outlined,
                    primary: true,
                    onTap: onApprove,
                  ),
                if (hasUnreviewed && onDeny != null)
                  KitSettingsButton(
                    label: denyLabel ?? (zh ? '保持拒绝' : 'Keep Denied'),
                    onTap: onDeny,
                  ),
                if (onCancel != null)
                  KitSettingsButton(
                    label: cancelLabel ?? (zh ? '取消' : 'Cancel'),
                    onTap: onCancel,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Card widget displaying one discovered script pack (`shells/` or
/// `extensions/`), interactive permission toggle pills, live console log
/// drawer, runtime telemetry, errors, lifecycle controls, and an optional
/// [inlineConfig] drawer rendered right inside the card when selected.
class ScriptPackCard extends StatefulWidget {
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
    this.onTogglePermission,
    this.onApproveSensitive,
    this.onDenySensitive,
    this.onClearLogs,
    this.onOpenFolder,
    this.inlineConfig,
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
  final void Function(String permission, bool granted)? onTogglePermission;
  final VoidCallback? onApproveSensitive;
  final VoidCallback? onDenySensitive;
  final VoidCallback? onClearLogs;
  final VoidCallback? onOpenFolder;

  /// Optional inline configuration panel rendered directly inside this card
  /// when [selected] is true so users never have to hunt off-screen.
  final Widget? inlineConfig;

  @override
  State<ScriptPackCard> createState() => _ScriptPackCardState();
}

class _ScriptPackCardState extends State<ScriptPackCard> {
  bool _logsExpanded = false;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final meta = widget.meta;
    final info = widget.runtimeInfo;
    final status = !meta.enabled
        ? 'disabled'
        : (info?['status']?.toString() ?? 'idle');
    final isActive = info?['active'] == true;
    final reloadMs = info?['lastReloadMs'] is num
        ? (info!['lastReloadMs'] as num).round()
        : 0;
    final memBytes = info?['memoryUsageBytes'] is num
        ? (info!['memoryUsageBytes'] as num).toInt()
        : 0;
    final surfaces = info?['surfaces'] is num
        ? (info!['surfaces'] as num).toInt()
        : 0;
    final error = info?['error']?.toString();
    final diags = info?['diagnostics'] is List
        ? (info!['diagnostics'] as List).map((e) => '$e').toList()
        : const <String>[];
    final logs = info?['logs'] is List
        ? (info!['logs'] as List).map((e) => '$e').toList()
        : const <String>[];
    final granted = info?['grantedPermissions'] is List
        ? <String>{for (final p in info!['grantedPermissions'] as List) '$p'}
        : shellScriptManager.permissionsStore.effectivePermissions(
            meta.id,
            meta.permissions,
          );
    final unapprovedSensitive = info?['unapprovedSensitivePermissions'] is List
        ? <String>{
            for (final p in info!['unapprovedSensitivePermissions'] as List)
              '$p',
          }
        : <String>{
            for (final p in meta.permissions)
              if (ScriptPermissionsStore.isSensitivePermission(p) &&
                  !granted.contains(p))
                p,
          };
    final unreviewedSensitive = info?['unreviewedSensitivePermissions'] is List
        ? <String>{
            for (final p in info!['unreviewedSensitivePermissions'] as List)
              '$p',
          }
        : shellScriptManager.permissionsStore.unreviewedSensitivePermissions(
            meta.id,
            meta.permissions,
          );

    final (statusLabel, statusColor) = switch (status) {
      'active' => (zh ? '已激活' : 'Active', const Color(0xff30d158)),
      'running' => (zh ? '运行中' : 'Running', const Color(0xff30d158)),
      'ready' || 'loaded' => (zh ? '就绪' : 'Ready', accent),
      'standby' => (zh ? '待命' : 'Standby', theme.colors.textSecondary),
      'error' => (zh ? '异常' : 'Error', const Color(0xffff453a)),
      'disabled' => (zh ? '已禁用' : 'Disabled', theme.colors.textSecondary),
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

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: widget.selected
            ? accent.withValues(alpha: 0.07)
            : theme.colors.textPrimary.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(style.corner(12)),
        border: Border.all(
          color: widget.selected
              ? accent.withValues(alpha: 0.50)
              : theme.colors.textPrimary.withValues(alpha: 0.10),
          width: widget.selected ? 1.4 : 0.9,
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
                            style: KitSettingsType.rowLabel(
                              context,
                            ).copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _PillTag(label: modeLabel, color: accent),
                        const SizedBox(width: 6),
                        _PillTag(label: statusLabel, color: statusColor),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(meta.id, style: KitSettingsType.note(context)),
                  ],
                ),
              ),
              KitSwitch(
                value: meta.enabled,
                onChanged: widget.onToggleEnabled,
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
                  _PermissionTogglePill(
                    permission: perm,
                    granted: granted.contains(perm),
                    isSensitive: ScriptPermissionsStore.isSensitivePermission(
                      perm,
                    ),
                    isUnreviewed: unreviewedSensitive.contains(perm),
                    onTap: widget.onTogglePermission == null
                        ? null
                        : () => widget.onTogglePermission!(
                            perm,
                            !granted.contains(perm),
                          ),
                  ),
              if (meta.contributions.launcherSource)
                _PillTag(
                  label: zh ? '启动器搜索源' : 'Launcher Source',
                  color: const Color(0xffbf5af2),
                ),
              if (widget.hasSchema)
                _PillTag(label: zh ? '含配置项' : 'Configurable', color: accent),
            ],
          ),
          if (unapprovedSensitive.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            ScriptPermissionReviewBanner(
              permissions: unapprovedSensitive,
              unreviewedPermissions: unreviewedSensitive,
              onApprove: widget.onApproveSensitive,
              onDeny: widget.onDenySensitive,
            ),
          ],
          if (meta.enabled && info != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              zh
                  ? '重载耗时: $reloadMs ms | 内存: ${(memBytes / 1024).round()} KiB | 挂载表面: $surfaces'
                  : 'Reload: $reloadMs ms | Memory: ${(memBytes / 1024).round()} KiB | Surfaces: $surfaces',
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
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xffff453a),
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
              style: KitSettingsType.note(
                context,
              ).copyWith(color: const Color(0xffff9f0a)),
            ),
          ],
          const SizedBox(height: 10),
          _buildActionButtons(context, zh: zh, meta: meta, isActive: isActive, logs: logs),
          if (widget.selected && widget.inlineConfig != null) ...<Widget>[
            const SizedBox(height: 12),
            widget.inlineConfig!,
          ],
          if (_logsExpanded && logs.isNotEmpty)
            _buildConsoleOutput(
              context,
              zh: zh,
              theme: theme,
              style: style,
              accent: accent,
              logs: logs,
            ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(
    BuildContext context, {
    required bool zh,
    required ScriptPackMeta meta,
    required bool isActive,
    required List<String> logs,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        KitSettingsButton(
          label: zh ? '重载' : 'Reload',
          icon: Icons.refresh,
          onTap: widget.onReload,
        ),
        if (meta.mode == ScriptPackMode.shell && meta.enabled)
          isActive
              ? KitSettingsButton(
                  label: zh ? '停用并回退' : 'Deactivate',
                  danger: true,
                  onTap: widget.onDeactivate,
                )
              : KitSettingsButton(
                  label: zh ? '试穿 15 秒' : 'Try On (15s)',
                  icon: Icons.play_arrow_rounded,
                  onTap: widget.onTryOn,
                ),
        if (widget.hasSchema)
          KitSettingsButton(
            label: widget.selected
                ? (zh ? '收起配置' : 'Hide Config')
                : (zh ? '编辑配置' : 'Edit Config'),
            icon: widget.selected
                ? Icons.expand_less_rounded
                : Icons.tune_rounded,
            primary: widget.selected,
            onTap: widget.onSelect,
          ),
        if (widget.onOpenFolder != null)
          KitSettingsButton(
            label: zh ? '打开目录' : 'Open Folder',
            icon: Icons.folder_open_rounded,
            onTap: widget.onOpenFolder,
          ),
        if (logs.isNotEmpty)
          KitSettingsButton(
            label: zh ? '日志 (${logs.length})' : 'Logs (${logs.length})',
            onTap: () => setState(() => _logsExpanded = !_logsExpanded),
          ),
      ],
    );
  }

  Widget _buildConsoleOutput(
    BuildContext context, {
    required bool zh,
    required ShellThemeData theme,
    required KitStyle style,
    required Color accent,
    required List<String> logs,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: theme.colors.textPrimary.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(style.corner(8)),
          border: Border.all(
            color: theme.colors.textPrimary.withValues(alpha: 0.09),
            width: 0.8,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  zh ? '控制台输出' : 'Console Output',
                  style: KitSettingsType.note(context).copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                  ),
                ),
                const Spacer(),
                if (widget.onClearLogs != null)
                  Pressable(
                    onTap: widget.onClearLogs,
                    child: Text(
                      zh ? '清空' : 'Clear',
                      style: KitSettingsType.note(
                        context,
                      ).copyWith(color: accent),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            for (final entry in logs.reversed.take(12))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 1.5),
                child: Text(
                  entry,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: entry.startsWith('error:')
                        ? const Color(0xffff453a)
                        : (entry.startsWith('warn:')
                              ? const Color(0xffff9f0a)
                              : theme.colors.textSecondary),
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PermissionTogglePill extends StatelessWidget {
  const _PermissionTogglePill({
    required this.permission,
    required this.granted,
    required this.isSensitive,
    required this.isUnreviewed,
    required this.onTap,
  });

  final String permission;
  final bool granted;
  final bool isSensitive;
  final bool isUnreviewed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final Color color;
    final String label;
    if (isSensitive) {
      if (granted) {
        color = const Color(0xff30d158);
        label = zh ? '$permission (敏感: 已批准 ✓)' : '$permission (Granted ✓)';
      } else if (isUnreviewed) {
        color = const Color(0xffff9f0a);
        label = zh ? '$permission (待审批)' : '$permission (Pending)';
      } else {
        color = const Color(0xffff453a);
        label = zh ? '$permission (已拒绝 ✕)' : '$permission (Denied ✕)';
      }
    } else {
      color = granted ? const Color(0xff30d158) : const Color(0xffff453a);
      label = granted ? '$permission (✓)' : '$permission (✕)';
    }
    return Pressable(
      onTap: onTap,
      shape: BorderRadius.circular(999),
      child: _PillTag(
        label: label,
        color: color,
        leadingIcon: isSensitive ? Icons.shield_outlined : null,
      ),
    );
  }
}

class _PillTag extends StatelessWidget {
  const _PillTag({
    required this.label,
    required this.color,
    this.leadingIcon,
  });

  final String label;
  final Color color;
  final IconData? leadingIcon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: color.withValues(alpha: 0.35), width: 0.7),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (leadingIcon != null) ...<Widget>[
          Icon(leadingIcon, size: 11, color: color),
          const SizedBox(width: 4),
        ],
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
            color: color,
            decoration: TextDecoration.none,
          ),
        ),
      ],
    ),
  );
}
