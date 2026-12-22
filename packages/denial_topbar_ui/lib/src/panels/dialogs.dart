import 'package:denial_design/kit_control_math.dart'
    show shouldStackAlertActions;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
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
    height: KitStyle.of(context).chrome.barMenuCompact ? 28 : 30,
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
    final macAlert = KitStyle.of(context).chrome.barMenuCompact;
    final iconExtent = macAlert ? 64.0 : 58.0;
    return KitWindowHandle(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          macAlert ? 20 : 22,
          macAlert ? 20 : 20,
          macAlert ? 20 : 22,
          macAlert ? 16 : 18,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: iconExtent,
                  height: iconExtent,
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
                          fontSize: macAlert ? 13 : 15,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: ink,
                        ),
                      ),
                      if (message != null) ...<Widget>[
                        const SizedBox(height: 6),
                        Text(
                          message!,
                          style: BarType.caption.copyWith(
                            fontSize: macAlert ? 13 : 12.5,
                            height: 1.38,
                            color: ink.withValues(alpha: 0.78),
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
                          if (i < actions.length - 1)
                            SizedBox(height: macAlert ? 6 : 8),
                          actions[i],
                        ],
                      ],
                    );
                  }
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      for (var i = 0; i < actions.length; i++) ...<Widget>[
                        if (i > 0) SizedBox(width: macAlert ? 8 : 10),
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

  static const double width = 260;

  final Widget? mark;
  final String title;
  final String detail;
  final String action;
  final VoidCallback onConfirm;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final macAlert = KitStyle.of(context).chrome.barMenuCompact;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: macAlert
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: <Widget>[
          if (mark != null) ...<Widget>[
            SizedBox(
              width: macAlert ? 64 : 52,
              height: macAlert ? 64 : 52,
              child: mark,
            ),
            const SizedBox(height: 14),
          ],
          Text(
            title,
            textAlign: macAlert ? TextAlign.left : TextAlign.center,
            style: BarType.title.copyWith(
              fontSize: macAlert ? 13 : 14,
              fontWeight: FontWeight.w700,
              color: theme.colors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            detail,
            textAlign: macAlert ? TextAlign.left : TextAlign.center,
            style: BarType.caption.copyWith(
              fontSize: macAlert ? 13 : 12,
              color: theme.colors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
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

  KeyEventResult _handleKey(
    KeyEvent event,
    List<String> ids,
    String? selected,
  ) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      widget.onClose();
      return KeyEventResult.handled;
    }
    if (ids.isEmpty) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowDown) {
      final idx = selected == null ? -1 : ids.indexOf(selected);
      setState(() => _selected = ids[(idx + 1) % ids.length]);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      final idx = selected == null ? 0 : ids.indexOf(selected);
      setState(() => _selected = ids[(idx - 1 + ids.length) % ids.length]);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (selected != null) {
        closeApplication(ref, selected);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final zh = kitIsChinese(context);
    final ink = theme.colors.textPrimary;
    final state = ref.watch(shellControllerProvider);
    final catalog = ref.watch(widget.services.applications);
    final front = state.foregroundWindow?.appId;

    final apps = <String, String>{};
    final windowCounts = <String, int>{};
    for (final window in state.openAppWindows) {
      if (window.appId.isEmpty) continue;
      windowCounts[window.appId] = (windowCounts[window.appId] ?? 0) + 1;
      if (apps.containsKey(window.appId)) continue;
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
        : (ids.contains(front) ? front : (ids.isNotEmpty ? ids.first : null));

    return Focus(
      autofocus: true,
      onKeyEvent: (_, event) => _handleKey(event, ids, selected),
      child: Column(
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
              zh
                  ? '如果某个应用无响应，请选择它并点按“强制退出”（支持上下方向键与回车）。'
                  : context.tr('Select an app and click Force Quit.'),
              style: BarType.menuRow.copyWith(color: ink),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              height: 236,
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
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: ids.length,
                      itemExtent: 36,
                      itemBuilder: (context, index) {
                        final id = ids[index];
                        final active = id == selected;
                        final count = windowCounts[id] ?? 1;
                        final isFront = id == front;
                        final onAccent = KitStyle.of(context).onAccent(theme);
                        return GestureDetector(
                          onDoubleTap: () => closeApplication(ref, id),
                          child: Pressable(
                            scale: 1,
                            wash: !active,
                            shape: BorderRadius.zero,
                            onTap: () => setState(() => _selected = id),
                            child: ColoredBox(
                              color: active
                                  ? theme.kitAccent
                                  : const Color(0x00000000),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: Row(
                                  children: <Widget>[
                                    SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: widget.services
                                          .buildApplicationIcon(context, id),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        apps[id]!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: BarType.menuRow.copyWith(
                                          fontSize: 13.5,
                                          fontWeight: isFront
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                          color: active ? onAccent : ink,
                                        ),
                                      ),
                                    ),
                                    if (isFront || count > 1)
                                      Text(
                                        isFront && count > 1
                                            ? (zh
                                                  ? '当前 ($count)'
                                                  : 'Active ($count)')
                                            : isFront
                                            ? (zh ? '当前' : 'Active')
                                            : (zh
                                                  ? '$count 个窗口'
                                                  : '$count windows'),
                                        style: BarType.caption.copyWith(
                                          fontSize: 11,
                                          color: active
                                              ? onAccent.withValues(alpha: 0.82)
                                              : theme.colors.textSecondary,
                                        ),
                                      ),
                                  ],
                                ),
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
                  destructive: true,
                  onTap: selected == null
                      ? null
                      : () => closeApplication(ref, selected),
                ),
              ],
            ),
          ),
        ],
      ),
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
