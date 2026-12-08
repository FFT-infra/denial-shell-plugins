import 'package:denial_design/kit_control_math.dart'
    show shouldStackAlertActions;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_menus.dart';
import 'package:denial_design/kit_icons.dart';
import '../bar_panel.dart';
import 'package:denial_design/kit_typography.dart';
import '../l10n.dart';
import 'package:denial_design/mac_kit.dart';

/// A capsule push button; delegates to canonical [KitPushButton].
class DialogButton extends StatelessWidget {
  const DialogButton({
    required this.label,
    required this.onTap,
    this.primary = false,
    this.destructive = false,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool destructive;

  @override
  Widget build(BuildContext context) => KitPushButton(
    label: label,
    onTap: onTap,
    primary: primary,
    destructive: destructive,
    height: 30,
    minWidth: 78,
  );
}

/// Two-column macOS Tahoe alert layout: a 58 pt leading mark on the left,
/// title/subtitle/form on the right, and right-aligned action buttons below.
class MacAlertLayout extends StatelessWidget {
  const MacAlertLayout({
    required this.leading,
    required this.title,
    required this.actions,
    this.message,
    this.body,
    super.key,
  });

  final Widget leading;
  final String title;
  final String? message;
  final Widget? body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final ink = theme.colors.textPrimary;
    return KitWindowHandle(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: 58,
                  height: 58,
                  child: Center(child: leading),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        title,
                        style: BarType.title.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          height: 1.28,
                          color: ink,
                        ),
                      ),
                      if (message != null) ...<Widget>[
                        const SizedBox(height: 6),
                        Text(
                          message!,
                          style: BarType.caption.copyWith(
                            fontSize: 12.5,
                            height: 1.38,
                            color: ink.withValues(alpha: 0.72),
                          ),
                        ),
                      ],
                      if (body != null) ...<Widget>[
                        const SizedBox(height: 14),
                        body!,
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (actions.isNotEmpty) ...<Widget>[
              const SizedBox(height: 18),
              LayoutBuilder(
                builder: (context, constraints) {
                  final estWidths = List<double>.filled(actions.length, 108.0);
                  final stackVert = shouldStackAlertActions(
                    availableWidth: constraints.maxWidth,
                    actionWidths: estWidths,
                  );
                  if (stackVert) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        for (var i = actions.length - 1; i >= 0; i--) ...<Widget>[
                          if (i < actions.length - 1) const SizedBox(height: 8),
                          actions[i],
                        ],
                      ],
                    );
                  }
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      for (var i = 0; i < actions.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(width: 10),
                        actions[i],
                      ],
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// An alert: a mark, a bold question, a line of detail, Cancel and the action.
class ConfirmDialog extends StatelessWidget {
  const ConfirmDialog({
    this.mark,
    required this.title,
    required this.detail,
    required this.action,
    required this.onConfirm,
    required this.onClose,
    super.key,
  });

  static const double width = 280;

  final Widget? mark;
  final String title;
  final String detail;
  final String action;
  final VoidCallback onConfirm;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (mark != null) ...<Widget>[
            SizedBox(width: 52, height: 52, child: mark),
            const SizedBox(height: 14),
          ],
          Text(
            title,
            textAlign: TextAlign.center,
            style: BarType.title.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: theme.colors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: BarType.caption.copyWith(
              fontSize: 12,
              color: theme.colors.textSecondary,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: <Widget>[
              Expanded(
                child: DialogButton(
                  label: context.tr('Cancel'),
                  onTap: onClose,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DialogButton(
                  label: action,
                  primary: true,
                  onTap: () {
                    onClose();
                    onConfirm();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Force Quit Applications: the running applications in a list, one selected,
/// and a button that closes every window of it.
class ForceQuitDialog extends ConsumerStatefulWidget {
  const ForceQuitDialog({
    required this.services,
    required this.onClose,
    super.key,
  });

  static const double width = 400;

  final ShellServices services;
  final VoidCallback onClose;

  @override
  ConsumerState<ForceQuitDialog> createState() => _ForceQuitDialogState();
}

class _ForceQuitDialogState extends ConsumerState<ForceQuitDialog> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final ink = theme.colors.textPrimary;
    final state = ref.watch(shellControllerProvider);
    final catalog = ref.watch(widget.services.applications);
    final front = state.foregroundWindow?.appId;

    final apps = <String, String>{};
    for (final window in state.openAppWindows) {
      if (window.appId.isEmpty || apps.containsKey(window.appId)) continue;
      var name = '';
      for (final application in catalog) {
        if (application.appId == window.appId ||
            application.windowAppIds.contains(window.appId)) {
          name = application.name;
          break;
        }
      }
      apps[window.appId] = name.isEmpty ? window.appId : name;
    }
    final ids = apps.keys.toList()
      ..sort(
        (a, b) => apps[a]!.toLowerCase().compareTo(apps[b]!.toLowerCase()),
      );
    final selected = ids.contains(_selected)
        ? _selected
        : (ids.contains(front) ? front : null);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        WindowHeader(
          icon: BarIcons.xmarkCircleFill,
          title: context.tr('Force Quit Applications'),
          onClose: widget.onClose,
        ),
        SizedBox(height: 1, child: ColoredBox(color: theme.colors.hairline)),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
          child: Text(
            context.tr('Select an app and click Force Quit.'),
            style: BarType.menuRow.copyWith(color: ink),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Container(
            height: 224,
            decoration: BoxDecoration(
              color: theme.colors.brightness == Brightness.dark
                  ? ink.withValues(alpha: 0.06)
                  : const Color(0xb8ffffff),
              borderRadius: BorderRadius.circular(
                KitStyle.of(context).corner(10),
              ),
              border: Border.all(color: theme.colors.hairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: ids.isEmpty
                ? Center(
                    child: Text(
                      context.tr('No Open Applications'),
                      style: BarType.menuRow.copyWith(
                        color: theme.colors.textTertiary,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: ids.length,
                    itemExtent: 32,
                    itemBuilder: (context, index) {
                      final id = ids[index];
                      final active = id == selected;
                      return Pressable(
                        scale: 1,
                        wash: !active,
                        shape: BorderRadius.zero,
                        onTap: () => setState(() => _selected = id),
                        child: ColoredBox(
                          color: active
                              ? theme.kitAccent
                              : const Color(0x00000000),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Row(
                              children: <Widget>[
                                SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: widget.services.buildApplicationIcon(
                                    context,
                                    id,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    apps[id]!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: BarType.menuRow.copyWith(
                                      fontSize: 14,
                                      color: active
                                          ? KitStyle.of(context).onAccent(theme)
                                          : ink,
                                    ),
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
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              DialogButton(
                label: context.tr('Cancel'),
                onTap: widget.onClose,
              ),
              const SizedBox(width: 10),
              DialogButton(
                label: context.tr('Force Quit'),
                primary: true,
                onTap: selected == null
                    ? null
                    : () => closeApplication(ref, selected),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The title strip Denial's own settings windows use: an accent tile, the
/// title and a close button. Dragging it moves the window.
class WindowHeader extends StatelessWidget {
  const WindowHeader({
    required this.icon,
    required this.title,
    required this.onClose,
    super.key,
  });

  final IconData icon;
  final String title;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return KitWindowHandle(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
        child: SizedBox(
          height: 56,
          child: Row(
            children: <Widget>[
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: theme.kitAccent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(
                    kitStyle.value.radius(theme, 8),
                  ),
                  border: Border.all(
                    color: theme.kitAccent.withValues(alpha: 0.26),
                  ),
                ),
                child: BarGlyph(icon, size: 17, color: theme.kitAccent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              Pressable(
                onTap: onClose,
                scale: 0.88,
                child: const SizedBox.shrink(),
                builder: (context, hovered, pressed) => Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: theme.colors.textPrimary.withValues(
                      alpha: hovered ? 0.10 : 0,
                    ),
                    borderRadius: BorderRadius.circular(
                      kitStyle.value.radius(theme, 7),
                    ),
                  ),
                  child: BarGlyph(
                    BarIcons.xmark,
                    size: 13,
                    color: theme.colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
