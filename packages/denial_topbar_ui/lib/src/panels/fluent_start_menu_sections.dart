/// Section builders, Windows 11 Search split pane, All Apps alphabet jump grid,
/// account flyout, and power footer for [FluentStartMenuAtom].
library;

import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/recent_items.dart';
import 'package:denial_services/system_launchers.dart'
    show launchSystemFileManager;
import 'package:flutter/gestures.dart';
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
            color: dark
                ? const Color(0xFFFFFFFF).withValues(alpha: 0.065)
                : const Color(0xFFFFFFFF).withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: theme.colors.textPrimary.withValues(
                alpha: dark ? 0.11 : 0.09,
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

/// Windows 11 All Apps list with clickable letter headers that flip into the
/// iconic 4x7 `# A-Z` alphabet jump grid.
class FluentStartAllAppsView extends StatefulWidget {
  const FluentStartAllAppsView({
    required this.services,
    required this.theme,
    required this.accent,
    required this.dark,
    required this.zh,
    required this.catalog,
    required this.onBack,
    required this.onLaunch,
    required this.onAppContextMenu,
    super.key,
  });

  final ShellServices services;
  final ShellThemeData theme;
  final Color accent;
  final bool dark;
  final bool zh;
  final List<LaunchableApplication> catalog;
  final VoidCallback onBack;
  final ValueChanged<LaunchableApplication> onLaunch;
  final void Function(LaunchableApplication app, Offset globalPos)
      onAppContextMenu;

  @override
  State<FluentStartAllAppsView> createState() => _FluentStartAllAppsViewState();
}

class _FluentStartAllAppsViewState extends State<FluentStartAllAppsView> {
  static const List<String> _alphabet = <String>[
    '#',
    'A',
    'B',
    'C',
    'D',
    'E',
    'F',
    'G',
    'H',
    'I',
    'J',
    'K',
    'L',
    'M',
    'N',
    'O',
    'P',
    'Q',
    'R',
    'S',
    'T',
    'U',
    'V',
    'W',
    'X',
    'Y',
    'Z',
  ];

  final ScrollController _scrollCtrl = ScrollController();
  bool _pickingLetter = false;

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  static String _bucketOf(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '#';
    final first = trimmed.substring(0, 1).toUpperCase();
    return RegExp(r'^[A-Z]$').hasMatch(first) ? first : '#';
  }

  @override
  Widget build(BuildContext context) {
    final sorted = List<LaunchableApplication>.of(widget.catalog)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final offsetsByLetter = <String, double>{};
    final rows = <Widget>[];
    String? lastLetter;
    var cursorY = 0.0;
    for (final app in sorted) {
      final bucket = _bucketOf(app.name);
      if (bucket != lastLetter) {
        lastLetter = bucket;
        offsetsByLetter[bucket] = cursorY;
        cursorY += 34.0;
        rows.add(
          Pressable(
            onTap: () => setState(() => _pickingLetter = true),
            scale: 0.98,
            wash: true,
            shape: BorderRadius.circular(5),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
              child: Text(
                bucket,
                style: KitTypography.caption.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: widget.theme.colors.textPrimary,
                ),
              ),
            ),
          ),
        );
      }
      cursorY += 40.0;
      rows.add(
        Listener(
          onPointerDown: (event) {
            if (event.kind == PointerDeviceKind.mouse &&
                event.buttons == kSecondaryMouseButton) {
              widget.onAppContextMenu(app, event.position);
            }
          },
          child: Pressable(
            onTap: () => widget.onLaunch(app),
            scale: 0.985,
            wash: true,
            shape: BorderRadius.circular(5),
            child: SizedBox(
              height: 40,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: widget.services.buildApplicationIcon(
                        context,
                        app.appId,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        app.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KitTypography.menuRow.copyWith(
                          fontSize: 13,
                          color: widget.theme.colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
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
          theme: widget.theme,
          dark: widget.dark,
          title: widget.zh ? '所有应用' : 'All apps',
          buttonLabel: widget.zh ? '返回' : 'Back',
          buttonIcon: KitIcons.chevronLeft,
          iconTrailing: false,
          onButtonTap: _pickingLetter
              ? () => setState(() => _pickingLetter = false)
              : widget.onBack,
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 420,
          child: _pickingLetter
              ? _buildAlphabetGrid(offsetsByLetter)
              : ListView(
                  controller: _scrollCtrl,
                  padding: EdgeInsets.zero,
                  children: rows,
                ),
        ),
      ],
    );
  }

  Widget _buildAlphabetGrid(Map<String, double> offsetsByLetter) {
    return Center(
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          for (final letter in _alphabet)
            () {
              final has = offsetsByLetter.containsKey(letter);
              return Pressable(
                onTap: has
                    ? () {
                        final target = offsetsByLetter[letter] ?? 0.0;
                        setState(() => _pickingLetter = false);
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (_scrollCtrl.hasClients) {
                            _scrollCtrl.jumpTo(
                              target.clamp(
                                0.0,
                                _scrollCtrl.position.maxScrollExtent,
                              ),
                            );
                          }
                        });
                      }
                    : null,
                scale: 0.94,
                wash: has,
                shape: BorderRadius.circular(6),
                child: Container(
                  width: 54,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: has
                        ? widget.theme.colors.textPrimary.withValues(
                            alpha: widget.dark ? 0.06 : 0.04,
                          )
                        : null,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    letter,
                    style: KitTypography.title.copyWith(
                      fontSize: 16,
                      fontWeight: has ? FontWeight.w600 : FontWeight.w400,
                      color: has
                          ? widget.theme.colors.textPrimary
                          : widget.theme.colors.textSecondary.withValues(
                              alpha: 0.32,
                            ),
                    ),
                  ),
                ),
              );
            }(),
        ],
      ),
    );
  }
}

/// Windows 11 Search two-column split view: left match list with 3px accent
/// selection bar, right Best Match action preview card.
Widget buildStartSearchResults({
  required BuildContext context,
  required ShellServices services,
  required ShellThemeData theme,
  required Color accent,
  required bool dark,
  required bool zh,
  required List<LaunchableApplication> matches,
  required int selectedIndex,
  required ValueChanged<int> onSelectIndex,
  required ValueChanged<LaunchableApplication> onLaunch,
  required bool Function(LaunchableApplication app) isPinnedStart,
  required bool Function(LaunchableApplication app) isPinnedTaskbar,
  required ValueChanged<LaunchableApplication> onTogglePinStart,
  required ValueChanged<LaunchableApplication> onTogglePinTaskbar,
}) {
  if (matches.isEmpty) {
    return SizedBox(
      height: 360,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              KitIcons.search,
              size: 28,
              color: theme.colors.textSecondary.withValues(alpha: 0.55),
            ),
            const SizedBox(height: 10),
            Text(
              zh ? '未找到匹配的应用' : 'No matching applications',
              style: KitTypography.caption.copyWith(
                fontSize: 13,
                color: theme.colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  final safeIdx = selectedIndex.clamp(0, matches.length - 1);
  final previewApp = matches[safeIdx];
  final pinnedStart = isPinnedStart(previewApp);
  final pinnedTaskbar = isPinnedTaskbar(previewApp);
  final cardBg = dark
      ? const Color(0xFFFFFFFF).withValues(alpha: 0.055)
      : const Color(0xFFFFFFFF).withValues(alpha: 0.68);
  final hairline = theme.colors.textPrimary.withValues(
    alpha: dark ? 0.10 : 0.085,
  );

  return SizedBox(
    height: 416,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                zh ? '最佳匹配' : 'Best match',
                style: KitTypography.title.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.separated(
                  padding: EdgeInsets.zero,
                  itemCount: matches.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 3),
                  itemBuilder: (context, index) {
                    final app = matches[index];
                    final selected = index == safeIdx;
                    return MouseRegion(
                      onEnter: (_) => onSelectIndex(index),
                      child: Pressable(
                        onTap: () => onLaunch(app),
                        scale: 0.985,
                        wash: true,
                        shape: BorderRadius.circular(5),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? (dark
                                      ? const Color(0xFFFFFFFF)
                                            .withValues(alpha: 0.085)
                                      : const Color(0xFFFFFFFF)
                                            .withValues(alpha: 0.78))
                                : null,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Row(
                            children: <Widget>[
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 120),
                                width: 3,
                                height: selected ? 18 : 0,
                                margin: const EdgeInsets.only(right: 8),
                                decoration: BoxDecoration(
                                  color: accent,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              SizedBox(
                                width: 26,
                                height: 26,
                                child: services.buildApplicationIcon(
                                  context,
                                  app.appId,
                                ),
                              ),
                              const SizedBox(width: 10),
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
                                        fontWeight: selected
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                        color: theme.colors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      zh ? '应用' : 'App',
                                      maxLines: 1,
                                      style: KitTypography.caption.copyWith(
                                        fontSize: 11,
                                        color: theme.colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          flex: 4,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: hairline, width: 0.8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SizedBox(height: 10),
                Center(
                  child: SizedBox.square(
                    dimension: 52,
                    child: services.buildApplicationIcon(
                      context,
                      previewApp.appId,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  previewApp.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: KitTypography.title.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  zh ? '应用' : 'App',
                  textAlign: TextAlign.center,
                  style: KitTypography.caption.copyWith(
                    fontSize: 11.5,
                    color: theme.colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                Container(height: 0.8, color: hairline),
                const SizedBox(height: 10),
                _SearchPreviewActionRow(
                  icon: KitIcons.macwindow,
                  label: zh ? '打开' : 'Open',
                  theme: theme,
                  onTap: () => onLaunch(previewApp),
                ),
                _SearchPreviewActionRow(
                  icon: pinnedStart ? KitIcons.minusCircle : KitIcons.plusCircle,
                  label: pinnedStart
                      ? (zh ? '从「开始」屏幕取消固定' : 'Unpin from Start')
                      : (zh ? '固定到「开始」屏幕' : 'Pin to Start'),
                  theme: theme,
                  onTap: () => onTogglePinStart(previewApp),
                ),
                _SearchPreviewActionRow(
                  icon: pinnedTaskbar
                      ? KitIcons.minusCircle
                      : KitIcons.plusCircle,
                  label: pinnedTaskbar
                      ? (zh ? '从任务栏取消固定' : 'Unpin from taskbar')
                      : (zh ? '固定到任务栏' : 'Pin to taskbar'),
                  theme: theme,
                  onTap: () => onTogglePinTaskbar(previewApp),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _SearchPreviewActionRow extends StatelessWidget {
  const _SearchPreviewActionRow({
    required this.icon,
    required this.label,
    required this.theme,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final ShellThemeData theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.985,
      wash: true,
      shape: BorderRadius.circular(5),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 14.5, color: theme.colors.textPrimary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KitTypography.menuRow.copyWith(
                  fontSize: 12.5,
                  color: theme.colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Authentic Windows 11 Start Menu footer with user account button, quick
/// folder shortcuts (Explorer, Downloads, Settings), and power button.
Widget buildStartFooterStrip({
  required ShellThemeData theme,
  required Color accent,
  required bool dark,
  required bool zh,
  required bool accountMenuOpen,
  required bool powerMenuOpen,
  required VoidCallback onToggleAccountMenu,
  required VoidCallback onTogglePowerMenu,
  required void Function(ShellActionEnvelope env) onDispatch,
}) {
  final user = (Platform.environment['USER'] ?? 'User').trim();
  final initial = user.isEmpty ? 'U' : user.substring(0, 1).toUpperCase();
  final home = Platform.environment['HOME']?.trim() ?? '';
  final footerTint = dark
      ? const Color(0xff000000).withValues(alpha: 0.24)
      : const Color(0xff000000).withValues(alpha: 0.045);
  final hairline = theme.colors.textPrimary.withValues(
    alpha: dark ? 0.10 : 0.09,
  );

  Widget footerIconBtn({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool active = false,
  }) => Pressable(
    onTap: onTap,
    scale: Pressable.small,
    wash: true,
    shape: BorderRadius.circular(5),
    semanticLabel: label,
    child: Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: active ? theme.colors.textPrimary.withValues(alpha: 0.12) : null,
        borderRadius: BorderRadius.circular(5),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 16, color: theme.colors.textPrimary),
    ),
  );

  return Container(
    height: 60,
    decoration: BoxDecoration(
      color: footerTint,
      border: Border(top: BorderSide(color: hairline, width: 0.9)),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 28),
    child: Row(
      children: <Widget>[
        Pressable(
          onTap: onToggleAccountMenu,
          scale: 0.97,
          wash: true,
          shape: BorderRadius.circular(5),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: accountMenuOpen
                  ? theme.colors.textPrimary.withValues(alpha: 0.10)
                  : null,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 30,
                  height: 30,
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
                      fontSize: 13,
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
        footerIconBtn(
          icon: KitIcons.folder,
          label: zh ? '文件资源管理器' : 'File Explorer',
          onTap: () {
            onDispatch(const ShellActionEnvelope(id: 'surface.close'));
            unawaited(launchSystemFileManager());
          },
        ),
        if (home.isNotEmpty) ...<Widget>[
          const SizedBox(width: 4),
          footerIconBtn(
            icon: KitIcons.doc,
            label: zh ? '文档' : 'Documents',
            onTap: () {
              onDispatch(const ShellActionEnvelope(id: 'surface.close'));
              final docs = Directory('$home/Documents');
              openPath(docs.existsSync() ? docs.path : home);
            },
          ),
        ],
        const SizedBox(width: 4),
        footerIconBtn(
          icon: KitIcons.gear,
          label: zh ? '设置' : 'Settings',
          onTap: () {
            onDispatch(const ShellActionEnvelope(id: 'surface.close'));
            onDispatch(
              const ShellActionEnvelope(
                id: 'dialog.open',
                params: <String, Object?>{'kind': 'settings'},
              ),
            );
          },
        ),
        const SizedBox(width: 6),
        footerIconBtn(
          icon: KitIcons.power,
          label: zh ? '电源' : 'Power',
          active: powerMenuOpen,
          onTap: onTogglePowerMenu,
        ),
      ],
    ),
  );
}

Widget buildStartAccountPopover({
  required ShellThemeData theme,
  required bool dark,
  required bool zh,
  required VoidCallback onDismiss,
  required void Function(ShellActionEnvelope env) onDispatch,
}) {
  final bg = dark
      ? const Color(0xff25262b).withValues(alpha: 0.96)
      : const Color(0xfff9f9fb).withValues(alpha: 0.97);
  final border = theme.colors.textPrimary.withValues(alpha: dark ? 0.14 : 0.12);
  final items = <(IconData, String, VoidCallback)>[
    (
      KitIcons.gear,
      zh ? '更改账户与外壳设置' : 'Change account & shell settings',
      () {
        onDismiss();
        onDispatch(const ShellActionEnvelope(id: 'surface.close'));
        onDispatch(
          const ShellActionEnvelope(
            id: 'dialog.open',
            params: <String, Object?>{'kind': 'settings'},
          ),
        );
      },
    ),
    (
      KitIcons.lockFill,
      zh ? '锁定' : 'Lock',
      () {
        onDismiss();
        onDispatch(const ShellActionEnvelope(id: 'surface.close'));
        onDispatch(const ShellActionEnvelope(id: 'power.lock'));
      },
    ),
    (
      KitIcons.person,
      zh ? '注销' : 'Sign out',
      () {
        onDismiss();
        onDispatch(const ShellActionEnvelope(id: 'surface.close'));
        onDispatch(
          const ShellActionEnvelope(
            id: 'power.confirm_action',
            params: <String, Object?>{'action': 'logout'},
          ),
        );
      },
    ),
  ];
  return Container(
    width: 214,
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
        for (final (icon, label, action) in items)
          Pressable(
            onTap: action,
            scale: 0.98,
            wash: true,
            shape: BorderRadius.circular(5),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: <Widget>[
                  Icon(icon, size: 14.5, color: theme.colors.textPrimary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.menuRow.copyWith(
                        fontSize: 12.5,
                        color: theme.colors.textPrimary,
                      ),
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
