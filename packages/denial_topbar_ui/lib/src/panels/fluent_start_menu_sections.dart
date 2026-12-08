/// Section builders and power footer for [FluentStartMenuAtom].
library;

import 'dart:io';

import 'dart:async';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/recent_items.dart';
import 'package:flutter/widgets.dart';

class StartRecommendedEntry {
  const StartRecommendedEntry._({
    required this.title,
    required this.subtitle,
    this.app,
    this.doc,
  });

  factory StartRecommendedEntry.app({
    required LaunchableApplication app,
    required String subtitle,
  }) => StartRecommendedEntry._(title: app.name, subtitle: subtitle, app: app);

  factory StartRecommendedEntry.doc({
    required RecentDocument doc,
    required String subtitle,
  }) => StartRecommendedEntry._(title: doc.name, subtitle: subtitle, doc: doc);

  final String title;
  final String subtitle;
  final LaunchableApplication? app;
  final RecentDocument? doc;
}

Widget buildStartSectionHeader({
  required ShellThemeData theme,
  required bool dark,
  required String title,
  required String buttonLabel,
  required IconData buttonIcon,
  required bool iconTrailing,
  required VoidCallback onButtonTap,
}) {
  return Row(
    children: <Widget>[
      Text(
        title,
        style: KitTypography.title.copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: theme.colors.textPrimary,
        ),
      ),
      const Spacer(),
      Pressable(
        onTap: onButtonTap,
        scale: 0.96,
        wash: true,
        shape: BorderRadius.circular(5),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: theme.colors.textPrimary.withValues(
              alpha: dark ? 0.08 : 0.06,
            ),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: theme.colors.textPrimary.withValues(
                alpha: dark ? 0.10 : 0.08,
              ),
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (!iconTrailing) ...<Widget>[
                Icon(buttonIcon, size: 11, color: theme.colors.textPrimary),
                const SizedBox(width: 4),
              ],
              Text(
                buttonLabel,
                style: KitTypography.caption.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: theme.colors.textPrimary,
                ),
              ),
              if (iconTrailing) ...<Widget>[
                const SizedBox(width: 4),
                Icon(buttonIcon, size: 11, color: theme.colors.textPrimary),
              ],
            ],
          ),
        ),
      ),
    ],
  );
}

Widget buildStartAllAppsView({
  required BuildContext context,
  required ShellServices services,
  required ShellThemeData theme,
  required bool dark,
  required bool zh,
  required List<LaunchableApplication> catalog,
  required VoidCallback onBack,
  required ValueChanged<LaunchableApplication> onLaunch,
}) {
  final sorted = List<LaunchableApplication>.of(catalog)
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  final rows = <Widget>[];
  String? lastLetter;
  for (final app in sorted) {
    final first = app.name.trim().isEmpty
        ? '#'
        : app.name.trim().substring(0, 1).toUpperCase();
    final bucket = RegExp(r'^[A-Z]$').hasMatch(first) ? first : '#';
    if (bucket != lastLetter) {
      lastLetter = bucket;
      rows.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
          child: Text(
            bucket,
            style: KitTypography.caption.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: theme.colors.textSecondary,
            ),
          ),
        ),
      );
    }
    rows.add(
      Pressable(
        onTap: () => onLaunch(app),
        scale: 0.985,
        wash: true,
        shape: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 26,
                height: 26,
                child: services.buildApplicationIcon(context, app.appId),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  app.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitTypography.menuRow.copyWith(
                    fontSize: 13,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      buildStartSectionHeader(
        theme: theme,
        dark: dark,
        title: zh ? '所有应用' : 'All apps',
        buttonLabel: zh ? '返回' : 'Back',
        buttonIcon: KitIcons.chevronLeft,
        iconTrailing: false,
        onButtonTap: onBack,
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 396,
        child: ListView(padding: EdgeInsets.zero, children: rows),
      ),
    ],
  );
}

Widget buildStartSearchResults({
  required BuildContext context,
  required ShellServices services,
  required ShellThemeData theme,
  required Color accent,
  required bool dark,
  required bool zh,
  required List<LaunchableApplication> matches,
  required ValueChanged<LaunchableApplication> onLaunch,
}) {
  if (matches.isEmpty) {
    return SizedBox(
      height: 220,
      child: Center(
        child: Text(
          zh ? '未找到匹配的应用' : 'No matching applications',
          style: KitTypography.caption.copyWith(
            fontSize: 13,
            color: theme.colors.textSecondary,
          ),
        ),
      ),
    );
  }
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Text(
        zh ? '最佳匹配' : 'Best match',
        style: KitTypography.title.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: theme.colors.textPrimary,
        ),
      ),
      const SizedBox(height: 8),
      SizedBox(
        height: 376,
        child: ListView.separated(
          padding: EdgeInsets.zero,
          itemCount: matches.length,
          separatorBuilder: (_, _) => const SizedBox(height: 4),
          itemBuilder: (context, index) {
            final app = matches[index];
            final best = index == 0;
            return Pressable(
              onTap: () => onLaunch(app),
              scale: 0.985,
              wash: true,
              shape: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: best
                      ? accent.withValues(alpha: dark ? 0.22 : 0.14)
                      : null,
                  borderRadius: BorderRadius.circular(6),
                  border: best
                      ? Border.all(
                          color: accent.withValues(alpha: 0.35),
                          width: 0.8,
                        )
                      : null,
                ),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: services.buildApplicationIcon(context, app.appId),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            app.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KitTypography.menuRow.copyWith(
                              fontSize: 13,
                              fontWeight: best
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: theme.colors.textPrimary,
                            ),
                          ),
                          Text(
                            app.appId,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KitTypography.caption.copyWith(
                              fontSize: 11,
                              color: theme.colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (best)
                      Text(
                        'Enter',
                        style: KitTypography.caption.copyWith(
                          fontSize: 10.5,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ],
  );
}

Widget buildStartFooterStrip({
  required ShellThemeData theme,
  required Color accent,
  required bool dark,
  required bool zh,
  required bool powerMenuOpen,
  required VoidCallback onTogglePowerMenu,
  required void Function(ShellActionEnvelope env) onDispatch,
}) {
  final user = (Platform.environment['USER'] ?? 'User').trim();
  final initial = user.isEmpty ? 'U' : user.substring(0, 1).toUpperCase();
  final footerTint = dark
      ? const Color(0xff000000).withValues(alpha: 0.24)
      : const Color(0xff000000).withValues(alpha: 0.045);
  final hairline = theme.colors.textPrimary.withValues(
    alpha: dark ? 0.10 : 0.09,
  );
  return Container(
    height: 58,
    decoration: BoxDecoration(
      color: footerTint,
      border: Border(top: BorderSide(color: hairline, width: 0.9)),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 26),
    child: Row(
      children: <Widget>[
        Pressable(
          onTap: () {
            onDispatch(const ShellActionEnvelope(id: 'surface.close'));
            onDispatch(
              const ShellActionEnvelope(
                id: 'dialog.open',
                params: <String, Object?>{'kind': 'settings'},
              ),
            );
          },
          scale: 0.97,
          wash: true,
          shape: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent.withValues(alpha: dark ? 0.30 : 0.20),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.55),
                      width: 1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    initial,
                    style: KitTypography.caption.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: theme.colors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  user,
                  style: KitTypography.menuRow.copyWith(
                    fontSize: 12.8,
                    fontWeight: FontWeight.w500,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
        const Spacer(),
        Pressable(
          onTap: onTogglePowerMenu,
          scale: Pressable.small,
          wash: true,
          shape: BorderRadius.circular(6),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: powerMenuOpen
                  ? theme.colors.textPrimary.withValues(alpha: 0.12)
                  : null,
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.center,
            child: Icon(
              KitIcons.power,
              size: 16.5,
              color: theme.colors.textPrimary,
              semanticLabel: zh ? '电源' : 'Power',
            ),
          ),
        ),
      ],
    ),
  );
}

Widget buildStartPowerPopover({
  required ShellThemeData theme,
  required bool dark,
  required bool zh,
  required VoidCallback onDismiss,
  required void Function(ShellActionEnvelope env) onDispatch,
}) => _FluentStartPowerPopover(
  theme: theme,
  dark: dark,
  zh: zh,
  onDismiss: onDismiss,
  onDispatch: onDispatch,
);

class _FluentStartPowerPopover extends StatefulWidget {
  const _FluentStartPowerPopover({
    required this.theme,
    required this.dark,
    required this.zh,
    required this.onDismiss,
    required this.onDispatch,
  });

  final ShellThemeData theme;
  final bool dark;
  final bool zh;
  final VoidCallback onDismiss;
  final void Function(ShellActionEnvelope env) onDispatch;

  @override
  State<_FluentStartPowerPopover> createState() =>
      _FluentStartPowerPopoverState();
}

class _FluentStartPowerPopoverState extends State<_FluentStartPowerPopover> {
  String? _armedKey;
  Timer? _armTimer;

  @override
  void dispose() {
    _armTimer?.cancel();
    super.dispose();
  }

  void _arm(String key) {
    _armTimer?.cancel();
    setState(() => _armedKey = key);
    _armTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _armedKey = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final dark = widget.dark;
    final zh = widget.zh;
    final bg = dark
        ? const Color(0xff25262b).withValues(alpha: 0.96)
        : const Color(0xfff9f9fb).withValues(alpha: 0.97);
    final border = theme.colors.textPrimary.withValues(
      alpha: dark ? 0.14 : 0.12,
    );
    final items = <(String, IconData, String, bool, ShellActionEnvelope)>[
      (
        'lock',
        KitIcons.lockFill,
        zh ? '锁定' : 'Lock',
        false,
        const ShellActionEnvelope(id: 'power.lock'),
      ),
      (
        'sleep',
        KitIcons.moonFill,
        zh ? '睡眠' : 'Sleep',
        false,
        const ShellActionEnvelope(id: 'power.suspend'),
      ),
      (
        'reboot',
        KitIcons.arrowClockwise,
        zh ? '重启' : 'Restart',
        true,
        const ShellActionEnvelope(
          id: 'power.confirm_action',
          params: <String, Object?>{'action': 'reboot'},
        ),
      ),
      (
        'poweroff',
        KitIcons.power,
        zh ? '关机' : 'Shut down',
        true,
        const ShellActionEnvelope(
          id: 'power.confirm_action',
          params: <String, Object?>{'action': 'poweroff'},
        ),
      ),
    ];
    return Container(
      width: 176,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border, width: 0.9),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xff000000).withValues(alpha: dark ? 0.42 : 0.16),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final (key, icon, label, needsConfirm, action) in items)
            () {
              final armed = _armedKey == key;
              final display = armed
                  ? (zh ? '再点确认$label' : 'Confirm $label')
                  : label;
              final fg = armed
                  ? const Color(0xffff453a)
                  : theme.colors.textPrimary;
              return Pressable(
                onTap: () {
                  if (needsConfirm && !armed) {
                    _arm(key);
                    return;
                  }
                  _armTimer?.cancel();
                  widget.onDismiss();
                  widget.onDispatch(
                    const ShellActionEnvelope(id: 'surface.close'),
                  );
                  widget.onDispatch(action);
                },
                scale: 0.98,
                wash: true,
                semanticLabel: display,
                shape: BorderRadius.circular(5),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(icon, size: 14.5, color: fg),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          display,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KitTypography.menuRow.copyWith(
                            fontSize: 12.5,
                            fontWeight: armed
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: fg,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }(),
        ],
      ),
    );
  }
}
