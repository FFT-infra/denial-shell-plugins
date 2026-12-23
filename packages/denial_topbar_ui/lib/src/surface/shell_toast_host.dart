import 'dart:async';

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_layer.dart' show kitOpenPanel;
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'shell_top_right_stack.dart'
    show
        ShellMeasuredHeightBox,
        doesOpenPanelBlockTopRightSurface,
        shellTopRightStack;

/// Immutable toast notification item displayed by [ShellToastHost].
///
/// Supports optional [actionLabel] and [onAction] for Undo-over-Confirm flows.
class ShellToastItem {
  const ShellToastItem({
    required this.id,
    required this.title,
    this.body = '',
    this.icon = 'bell',
    this.tone = 'neutral',
    this.actionLabel,
    this.onAction,
    this.durationMs = 3500,
  });

  final int id;
  final String title;
  final String body;
  final String icon;
  final String tone;
  final String? actionLabel;
  final VoidCallback? onAction;
  final int durationMs;
}

/// Process-local bounded toast store driven by `toast.show` actions and host
/// feedback messages, including hover-pausable Undo toasts.
class ShellToastStore extends ChangeNotifier {
  static const int _maxToasts = 4;
  final List<ShellToastItem> _items = <ShellToastItem>[];
  final Map<int, Timer> _timers = <int, Timer>{};
  int _nextId = 1;

  List<ShellToastItem> get items => List<ShellToastItem>.unmodifiable(_items);

  int show({
    required String title,
    String body = '',
    String icon = 'bell',
    String tone = 'neutral',
    String? actionLabel,
    VoidCallback? onAction,
    int? durationMs,
  }) {
    final cleanTitle = title.trim();
    final cleanBody = body.trim();
    if (cleanTitle.isEmpty && cleanBody.isEmpty) return 0;
    final cleanAction = actionLabel?.trim();
    final hasAction =
        cleanAction != null && cleanAction.isNotEmpty && onAction != null;
    final effectiveMs = (durationMs ?? (hasAction ? 5000 : 3500)).clamp(
      800,
      15000,
    );
    final id = _nextId++;
    _items.insert(
      0,
      ShellToastItem(
        id: id,
        title: cleanTitle.isEmpty ? cleanBody : cleanTitle,
        body: cleanTitle.isEmpty ? '' : cleanBody,
        icon: icon.trim().isEmpty ? 'bell' : icon.trim(),
        tone: tone.trim().isEmpty ? 'neutral' : tone.trim(),
        actionLabel: hasAction ? cleanAction : null,
        onAction: hasAction ? onAction : null,
        durationMs: effectiveMs,
      ),
    );
    while (_items.length > _maxToasts) {
      final dropped = _items.removeLast();
      _timers.remove(dropped.id)?.cancel();
    }
    _armTimer(id, effectiveMs);
    notifyListeners();
    return id;
  }

  /// Pauses auto-dismissal while the pointer hovers over toast [id].
  void pauseTimer(int id) {
    _timers.remove(id)?.cancel();
  }

  /// Resumes auto-dismissal after pointer exit for toast [id].
  void resumeTimer(int id, {int? durationMs}) {
    final idx = _items.indexWhere((item) => item.id == id);
    if (idx < 0) return;
    final ms = (durationMs ?? (_items[idx].onAction != null ? 2400 : 1600))
        .clamp(600, 15000);
    _armTimer(id, ms);
  }

  /// Invokes the optional action callback on toast [id] and dismisses it.
  void triggerAction(int id) {
    final idx = _items.indexWhere((item) => item.id == id);
    if (idx < 0) return;
    final callback = _items[idx].onAction;
    dismiss(id);
    callback?.call();
  }

  void _armTimer(int id, int durationMs) {
    _timers.remove(id)?.cancel();
    _timers[id] = Timer(
      Duration(milliseconds: durationMs),
      () => dismiss(id),
    );
  }

  void dismiss(int id) {
    _timers.remove(id)?.cancel();
    final before = _items.length;
    _items.removeWhere((item) => item.id == id);
    if (_items.length != before) notifyListeners();
  }

  void clear() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    if (_items.isEmpty) return;
    _items.clear();
    notifyListeners();
  }
}

final ShellToastStore shellToastStore = ShellToastStore();

/// Top-right glass toast stack mounted on the primary output `aboveWindows`
/// layer.
class ShellToastHost extends StatefulWidget {
  const ShellToastHost({super.key});

  @override
  State<ShellToastHost> createState() => _ShellToastHostState();
}

class _ShellToastHostState extends State<ShellToastHost> {
  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellToastStore.addListener(_onChanged);
    shellTopRightStack.addListener(_onChanged);
    kitOpenPanel.addListener(_onChanged);
  }

  @override
  void dispose() {
    shellToastStore.removeListener(_onChanged);
    shellTopRightStack.removeListener(_onChanged);
    kitOpenPanel.removeListener(_onChanged);
    shellTopRightStack.setToastHeight(0.0);
    super.dispose();
  }

  void _reportToastHeight(double h) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      shellTopRightStack.setToastHeight(h);
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = shellToastStore.items;
    if (items.isEmpty || doesOpenPanelBlockTopRightSurface(kitOpenPanel.value)) {
      if (shellTopRightStack.toastHeight > 0.0) {
        _reportToastHeight(0.0);
      }
      return const SizedBox.shrink();
    }
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final isBottomFluent = style.entry == KitPanelEntry.slide;
    if (isBottomFluent && shellTopRightStack.toastHeight > 0.0) {
      _reportToastHeight(0.0);
    }
    final cardRadius = isBottomFluent ? 8.0 : style.corner(14);
    final orderedItems = isBottomFluent ? items.reversed.toList() : items;
    final topY = isBottomFluent
        ? null
        : 46.0 + shellTopRightStack.toastTopOffset;

    final Widget stackCol = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
          for (var i = 0; i < orderedItems.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: 8),
            () {
              final item = orderedItems[i];
              final toneColor = switch (item.tone) {
                'success' || 'ok' => const Color(0xFF30D158),
                'warning' => const Color(0xFFFF9F0A),
                'error' || 'danger' => const Color(0xFFFF453A),
                _ => accent,
              };
              return Semantics(
                liveRegion: true,
                label: item.body.isNotEmpty
                    ? '${item.title}: ${item.body}'
                    : item.title,
                child: ShellInputRegion(
                  debugLabel: 'denial_shell.toast.${item.id}',
                  child: MouseRegion(
                    onEnter: (_) => shellToastStore.pauseTimer(item.id),
                    onExit: (_) => shellToastStore.resumeTimer(item.id),
                    child: Pressable(
                      onTap: () => shellToastStore.dismiss(item.id),
                      semanticLabel: item.title,
                      shape: BorderRadius.circular(cardRadius),
                      child: GlassCard(
                        radius: cardRadius,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: <Widget>[
                              Container(
                                width: 3,
                                height: item.body.isNotEmpty ? 30 : 18,
                                decoration: BoxDecoration(
                                  color: toneColor,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                            ),
                            const SizedBox(width: 9),
                            Icon(
                              kitIconForName(item.icon, fallback: KitIcons.bell),
                              size: 16,
                              color: toneColor,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5 * style.fontScale,
                                      fontWeight: FontWeight.w600,
                                      color: theme.colors.textPrimary,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                  if (item.body.isNotEmpty) ...<Widget>[
                                    const SizedBox(height: 2),
                                    Text(
                                      item.body,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5 * style.fontScale,
                                        color: theme.colors.textSecondary,
                                        decoration: TextDecoration.none,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (item.actionLabel != null &&
                                item.onAction != null) ...<Widget>[
                              const SizedBox(width: 8),
                              Pressable(
                                onTap: () =>
                                    shellToastStore.triggerAction(item.id),
                                scale: Pressable.small,
                                wash: true,
                                semanticLabel: item.actionLabel,
                                shape: BorderRadius.circular(style.corner(8)),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: toneColor.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(
                                      style.corner(8),
                                    ),
                                  ),
                                  child: Text(
                                    item.actionLabel!,
                                    style: TextStyle(
                                      fontSize: 11.5 * style.fontScale,
                                      fontWeight: FontWeight.w600,
                                      color: toneColor,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              );
            }(),
          ],
        ],
      );
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      top: topY,
      bottom: isBottomFluent ? 60 : null,
      right: isBottomFluent ? 14 : 16,
      width: isBottomFluent ? 344 : 312,
      child: isBottomFluent
          ? stackCol
          : ShellMeasuredHeightBox(
              onHeight: _reportToastHeight,
              child: stackCol,
            ),
    );
  }
}
