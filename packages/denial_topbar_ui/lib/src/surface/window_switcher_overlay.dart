import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show KitCard;
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared state controller for the global Alt-Tab window switcher overlay.
class ShellWindowSwitcherController extends ChangeNotifier {
  bool _open = false;
  int _selectedIndex = 0;
  int _stepNonce = 0;
  int _pendingStep = 0;

  bool get isOpen => _open;
  int get selectedIndex => _selectedIndex;
  int get stepNonce => _stepNonce;

  void step(int delta) {
    if (!_open) {
      _open = true;
      _selectedIndex = delta >= 0 ? 1 : -1;
      _pendingStep = 0;
    } else {
      _pendingStep = delta;
    }
    _stepNonce++;
    notifyListeners();
  }

  int consumePendingStep() {
    final v = _pendingStep;
    _pendingStep = 0;
    return v;
  }

  void setIndex(int index) {
    if (_selectedIndex == index) return;
    _selectedIndex = index;
    notifyListeners();
  }

  void close() {
    if (!_open) return;
    _open = false;
    _selectedIndex = 0;
    _pendingStep = 0;
    notifyListeners();
  }
}

final ShellWindowSwitcherController shellWindowSwitcher =
    ShellWindowSwitcherController();

/// Zero-idle centered glass Alt-Tab window switcher mounted on `aboveWindows`.
///
/// Renders `SizedBox.shrink()` with zero listeners or input regions while closed.
class WindowSwitcherOverlayHost extends ConsumerStatefulWidget {
  const WindowSwitcherOverlayHost({
    required this.services,
    super.key,
  });

  final ShellServices services;

  @override
  ConsumerState<WindowSwitcherOverlayHost> createState() =>
      _WindowSwitcherOverlayHostState();
}

class _WindowSwitcherOverlayHostState
    extends ConsumerState<WindowSwitcherOverlayHost> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'window-switcher');

  @override
  void initState() {
    super.initState();
    shellWindowSwitcher.addListener(_onChanged);
  }

  @override
  void dispose() {
    shellWindowSwitcher.removeListener(_onChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    setState(() {});
    if (shellWindowSwitcher.isOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && shellWindowSwitcher.isOpen) {
          _focusNode.requestFocus();
        }
      });
    }
  }

  void _commit(List<DenialWindow> windows, int idx) {
    if (windows.isNotEmpty) {
      final safe = ((idx % windows.length) + windows.length) % windows.length;
      widget.services.activateWindow(windows[safe].objectId);
    }
    shellWindowSwitcher.close();
  }

  @override
  Widget build(BuildContext context) {
    if (!shellWindowSwitcher.isOpen) return const SizedBox.shrink();
    final windows = ref.watch(
      shellControllerProvider.select(
        (s) => s.openAppWindows.where((w) => w.isUserApp).toList(growable: false),
      ),
    );
    if (windows.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) shellWindowSwitcher.close();
      });
      return const SizedBox.shrink();
    }

    final pending = shellWindowSwitcher.consumePendingStep();
    var idx = shellWindowSwitcher.selectedIndex + pending;
    idx = ((idx % windows.length) + windows.length) % windows.length;
    if (idx != shellWindowSwitcher.selectedIndex) {
      shellWindowSwitcher.setIndex(idx);
    }

    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);

    return Positioned.fill(
      child: ShellInputRegion(
        debugLabel: 'denial_shell.window_switcher',
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: shellWindowSwitcher.close,
          child: Center(
            child: Focus(
              focusNode: _focusNode,
              autofocus: true,
              onKeyEvent: (_, event) {
                if (event is KeyUpEvent &&
                    (event.logicalKey == LogicalKeyboardKey.altLeft ||
                        event.logicalKey == LogicalKeyboardKey.altRight)) {
                  _commit(windows, idx);
                  return KeyEventResult.handled;
                }
                if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
                  return KeyEventResult.ignored;
                }
                if (event.logicalKey == LogicalKeyboardKey.escape) {
                  shellWindowSwitcher.close();
                  return KeyEventResult.handled;
                }
                if (event.logicalKey == LogicalKeyboardKey.enter ||
                    event.logicalKey == LogicalKeyboardKey.space) {
                  _commit(windows, idx);
                  return KeyEventResult.handled;
                }
                if (event.logicalKey == LogicalKeyboardKey.tab ||
                    event.logicalKey == LogicalKeyboardKey.arrowRight) {
                  final backward = HardwareKeyboard.instance.isShiftPressed;
                  shellWindowSwitcher.step(backward ? -1 : 1);
                  return KeyEventResult.handled;
                }
                if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                  shellWindowSwitcher.step(-1);
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: GestureDetector(
                onTap: () {},
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: KitCard(
                    radius: style.corner(22),
                    tier: KitTier.popover,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.only(left: 4, bottom: 10),
                            child: Text(
                              zh
                                  ? '切换窗口 (${idx + 1}/${windows.length})'
                                  : 'Switch Window (${idx + 1}/${windows.length})',
                              style: KitTypography.caption.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: ink.withValues(alpha: 0.72),
                              ),
                            ),
                          ),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: <Widget>[
                              for (var i = 0; i < windows.length; i++)
                                _WindowTile(
                                  window: windows[i],
                                  services: widget.services,
                                  selected: i == idx,
                                  ink: ink,
                                  accent: accent,
                                  radius: style.corner(14),
                                  onHover: () => shellWindowSwitcher.setIndex(i),
                                  onTap: () => _commit(windows, i),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WindowTile extends StatelessWidget {
  const _WindowTile({
    required this.window,
    required this.services,
    required this.selected,
    required this.ink,
    required this.accent,
    required this.radius,
    required this.onHover,
    required this.onTap,
  });

  final DenialWindow window;
  final ShellServices services;
  final bool selected;
  final Color ink;
  final Color accent;
  final double radius;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = window.title.trim().isNotEmpty
        ? window.title.trim()
        : window.appId;
    return MouseRegion(
      onEnter: (_) => onHover(),
      child: Pressable(
        onTap: onTap,
        semanticLabel: label,
        semanticSelected: selected,
        shape: BorderRadius.circular(radius),
        child: Container(
          width: 112,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.22)
                : ink.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: selected
                  ? accent.withValues(alpha: 0.75)
                  : ink.withValues(alpha: 0.08),
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(
                width: 44,
                height: 44,
                child: services.buildApplicationIcon(context, window.appId),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: KitTypography.caption.copyWith(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: ink.withValues(alpha: selected ? 0.96 : 0.80),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
