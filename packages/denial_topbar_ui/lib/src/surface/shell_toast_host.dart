import 'dart:async';

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

/// Immutable toast notification item displayed by [ShellToastHost].
class ShellToastItem {
  const ShellToastItem({
    required this.id,
    required this.title,
    this.body = '',
    this.icon = 'bell',
    this.tone = 'neutral',
  });

  final int id;
  final String title;
  final String body;
  final String icon;
  final String tone;
}

/// Process-local bounded toast store driven by `toast.show` actions and host
/// feedback messages.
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
    int durationMs = 3500,
  }) {
    final cleanTitle = title.trim();
    final cleanBody = body.trim();
    if (cleanTitle.isEmpty && cleanBody.isEmpty) return 0;
    final id = _nextId++;
    _items.insert(
      0,
      ShellToastItem(
        id: id,
        title: cleanTitle.isEmpty ? cleanBody : cleanTitle,
        body: cleanTitle.isEmpty ? '' : cleanBody,
        icon: icon.trim().isEmpty ? 'bell' : icon.trim(),
        tone: tone.trim().isEmpty ? 'neutral' : tone.trim(),
      ),
    );
    while (_items.length > _maxToasts) {
      final dropped = _items.removeLast();
      _timers.remove(dropped.id)?.cancel();
    }
    _timers[id] = Timer(
      Duration(milliseconds: durationMs.clamp(800, 15000)),
      () => dismiss(id),
    );
    notifyListeners();
    return id;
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
  }

  @override
  void dispose() {
    shellToastStore.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = shellToastStore.items;
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    return Positioned(
      top: 46,
      right: 16,
      width: 312,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < items.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: 8),
            () {
              final item = items[i];
              final toneColor = switch (item.tone) {
                'success' || 'ok' => const Color(0xFF30D158),
                'warning' => const Color(0xFFFF9F0A),
                'error' || 'danger' => const Color(0xFFFF453A),
                _ => accent,
              };
              return ShellInputRegion(
                debugLabel: 'denial_shell.toast.${item.id}',
                child: Pressable(
                  onTap: () => shellToastStore.dismiss(item.id),
                  shape: BorderRadius.circular(style.corner(14)),
                  child: GlassCard(
                    radius: style.corner(14),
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
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }(),
          ],
        ],
      ),
    );
  }
}
