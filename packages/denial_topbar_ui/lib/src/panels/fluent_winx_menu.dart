/// Authentic Windows 11 Start button right-click (Win+X) Power User menu
/// rendered as a generic declarative atom (`start.winx_menu`).
library;

import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings.dart' show showKitSettings;
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/system_launchers.dart';
import 'package:flutter/services.dart' show KeyDownEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'fluent_winx_menu_spec.dart';

export 'fluent_winx_menu_spec.dart';

IconData _winXIcon(String name) => switch (name) {
  'square.grid.2x2' => KitIcons.grid,
  'terminal' => KitIcons.terminal,
  'folder' => KitIcons.folder,
  'gauge' => KitIcons.cpu,
  'gear' => KitIcons.gear,
  'search' => KitIcons.search,
  'play' => KitIcons.playFill,
  'power' => KitIcons.power,
  'lock' => KitIcons.lockFill,
  'moon' => KitIcons.moonFill,
  'refresh' => KitIcons.arrowClockwise,
  'desktopcomputer' => KitIcons.desktopcomputer,
  _ => KitIcons.ellipsis,
};

/// Declarative Fluent Win+X Power User menu atom (`start.winx_menu`).
class FluentWinXMenuAtom extends ConsumerStatefulWidget {
  const FluentWinXMenuAtom({
    required this.services,
    required this.options,
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<FluentWinXMenuAtom> createState() => _FluentWinXMenuAtomState();
}

class _FluentWinXMenuAtomState extends ConsumerState<FluentWinXMenuAtom> {
  bool _powerExpanded = false;

  void _dispatch(ShellActionEnvelope env) =>
      unawaited(shellActions.dispatch(env));

  String? _resolveLauncherSurfaceId() {
    final activeId = shellManifestRegistry.activeOverrideId ?? kitPreset.value;
    return shellManifestRegistry
        .resolveSurfaceForSlot(activeId, 'launcherPanel')
        ?.id;
  }

  void _closeMenu() => _dispatch(const ShellActionEnvelope(id: 'surface.close'));

  void _runAction(WinXActionId id) {
    switch (id) {
      case WinXActionId.powerSubmenu:
        setState(() => _powerExpanded = !_powerExpanded);
      case WinXActionId.installedApps:
        final startSid = _resolveLauncherSurfaceId();
        _closeMenu();
        if (startSid != null) {
          _dispatch(
            ShellActionEnvelope(
              id: 'surface.open',
              params: <String, Object?>{
                'surfaceId': startSid,
                'initialAllApps': true,
              },
            ),
          );
        } else {
          showKitSettings(ref: ref, page: 'profiles');
        }
      case WinXActionId.terminal:
        _closeMenu();
        unawaited(launchSystemTerminal());
      case WinXActionId.fileExplorer:
        _closeMenu();
        unawaited(launchSystemFileManager());
      case WinXActionId.taskManager:
        _closeMenu();
        unawaited(launchSystemTaskManager());
      case WinXActionId.settings:
        _closeMenu();
        showKitSettings(ref: ref, page: 'appearance');
      case WinXActionId.search:
        final startSid = _resolveLauncherSurfaceId();
        _closeMenu();
        if (startSid != null) {
          _dispatch(
            ShellActionEnvelope(
              id: 'surface.open',
              params: <String, Object?>{
                'surfaceId': startSid,
                'autoFocusSearch': true,
              },
            ),
          );
        } else {
          _dispatch(const ShellActionEnvelope(id: 'window.toggle_launcher'));
        }
      case WinXActionId.run:
        _closeMenu();
        _dispatch(const ShellActionEnvelope(id: 'window.toggle_launcher'));
      case WinXActionId.desktop:
        _closeMenu();
        _dispatch(const ShellActionEnvelope(id: 'window.toggle_desktop'));
      case WinXActionId.powerLock:
        _closeMenu();
        _dispatch(const ShellActionEnvelope(id: 'power.lock'));
      case WinXActionId.powerSleep:
        _closeMenu();
        _dispatch(const ShellActionEnvelope(id: 'power.suspend'));
      case WinXActionId.powerRestart:
        _closeMenu();
        _dispatch(
          const ShellActionEnvelope(
            id: 'power.confirm_action',
            params: <String, Object?>{'action': 'reboot'},
          ),
        );
      case WinXActionId.powerShutdown:
        _closeMenu();
        _dispatch(
          const ShellActionEnvelope(
            id: 'power.confirm_action',
            params: <String, Object?>{'action': 'poweroff'},
          ),
        );
    }
  }

  Widget _buildRow(
    BuildContext context, {
    required WinXMenuItemSpec item,
    required bool zh,
    required ShellThemeData theme,
    required Color accent,
    required bool dark,
    bool indent = false,
  }) {
    final isPowerToggle = item.id == WinXActionId.powerSubmenu;
    final fg = theme.colors.textPrimary;
    final muted = theme.colors.textSecondary;

    return Pressable(
      onTap: () => _runAction(item.id),
      scale: 0.985,
      wash: true,
      shape: BorderRadius.circular(5),
      child: Container(
        height: indent ? 30 : 32,
        padding: EdgeInsets.only(
          left: indent ? 28 : 11,
          right: 10,
        ),
        decoration: isPowerToggle && _powerExpanded
            ? BoxDecoration(
                color: fg.withValues(alpha: dark ? 0.08 : 0.05),
                borderRadius: BorderRadius.circular(5),
              )
            : null,
        child: Row(
          children: <Widget>[
            Icon(
              _winXIcon(item.iconName),
              size: indent ? 13 : 14.5,
              color: isPowerToggle && _powerExpanded
                  ? accent
                  : fg.withValues(alpha: 0.88),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                item.label(zh: zh),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KitTypography.menuRow.copyWith(
                  fontSize: indent ? 12.2 : 12.8,
                  fontWeight: FontWeight.w400,
                  color: fg,
                ),
              ),
            ),
            if (item.hasSubmenu)
              AnimatedRotation(
                duration: KitMotion.duration(
                  context,
                  const Duration(milliseconds: 160),
                ),
                curve: KitMotion.outCubic,
                turns: _powerExpanded ? 0.25 : 0.0,
                child: Icon(
                  KitIcons.chevronRight,
                  size: 11,
                  color: muted.withValues(alpha: 0.85),
                ),
              )
            else if (item.mnemonic != null)
              Text(
                item.mnemonic!,
                style: KitTypography.caption.copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: muted.withValues(alpha: 0.62),
                ),
              ),
          ],
        ),
      ),
    );
  }

  KeyEventResult _handleMnemonicKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final ch = (event.character ?? '').trim().toUpperCase();
    if (ch.length != 1) return KeyEventResult.ignored;
    for (final group in kFluentWinXMenuGroups) {
      for (final item in group.items) {
        if (_powerExpanded && item.hasSubmenu) {
          for (final sub in item.children) {
            if (sub.mnemonic?.toUpperCase() == ch) {
              _runAction(sub.id);
              return KeyEventResult.handled;
            }
          }
        }
        if (item.mnemonic?.toUpperCase() == ch) {
          _runAction(item.id);
          return KeyEventResult.handled;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final zh = kitIsChinese(context);
    final dividerColor = theme.colors.textPrimary.withValues(
      alpha: dark ? 0.11 : 0.09,
    );

    return Focus(
      autofocus: true,
      onKeyEvent: _handleMnemonicKey,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (var g = 0; g < kFluentWinXMenuGroups.length; g++) ...<Widget>[
              if (g > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                  child: Container(height: 1, color: dividerColor),
                ),
              for (final item in kFluentWinXMenuGroups[g].items) ...<Widget>[
                _buildRow(
                  context,
                  item: item,
                  zh: zh,
                theme: theme,
                accent: accent,
                dark: dark,
              ),
              if (item.hasSubmenu && _powerExpanded)
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 2),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final sub in item.children)
                        _buildRow(
                          context,
                          item: sub,
                          zh: zh,
                          theme: theme,
                          accent: accent,
                          dark: dark,
                          indent: true,
                        ),
                    ],
                  ),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
