import 'dart:async';

import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/shell_data_bus.dart'
    show ShellBusSubscription, shellDataBus;
import 'package:material_ui/material_ui.dart' show Colors;
import 'package:flutter/widgets.dart';

import 'ime_badge_format.dart';

export 'ime_badge_format.dart';

@immutable
class _ImeHudState {
  const _ImeHudState({
    required this.badge,
    required this.label,
    required this.imActive,
    required this.nonce,
  });

  final String badge;
  final String label;
  final bool imActive;
  final int nonce;
}

final ValueNotifier<_ImeHudState?> _imeHudState = ValueNotifier<_ImeHudState?>(
  null,
);
Timer? _imeHudTimer;
int _imeHudNonce = 0;

/// Programmatically triggers the centered macOS-style IME Switch HUD.
void showMacImeSwitchHud({
  required String badge,
  required String label,
  required bool imActive,
  Duration hold = const Duration(milliseconds: 1200),
}) {
  if (kitStore.read()['keyboardLedOsd'] == false) return;
  _imeHudTimer?.cancel();
  _imeHudNonce++;
  _imeHudState.value = _ImeHudState(
    badge: badge,
    label: label,
    imActive: imActive,
    nonce: _imeHudNonce,
  );
  _imeHudTimer = Timer(hold, () {
    _imeHudState.value = null;
  });
}

/// Centered macOS Sonoma/Sequoia-style floating IME switch HUD overlay.
///
/// Always click-through (`IgnorePointer`), works whether Dynamic Island is on
/// or off, and reacts immediately to Fcitx5 / IBus / XKB layout changes.
class ShellImeSwitchHudOverlay extends StatefulWidget {
  const ShellImeSwitchHudOverlay({super.key});

  @override
  State<ShellImeSwitchHudOverlay> createState() =>
      _ShellImeSwitchHudOverlayState();
}

class _ShellImeSwitchHudOverlayState extends State<ShellImeSwitchHudOverlay> {
  final DateTime _born = DateTime.now();
  ShellBusSubscription? _busSub;
  bool? _lastImActive;
  String? _lastImName;
  String? _lastLayout;

  @override
  void initState() {
    super.initState();
    _imeHudState.addListener(_onHudStateChanged);
    _busSub = shellDataBus.subscribe(
      const <String>['keyboard'],
      _onKeyboardTopicChanged,
    );
  }

  @override
  void dispose() {
    _imeHudState.removeListener(_onHudStateChanged);
    _busSub?.cancel();
    _busSub = null;
    super.dispose();
  }

  void _onHudStateChanged() {
    if (mounted) setState(() {});
  }

  void _onKeyboardTopicChanged() {
    if (!mounted) return;
    final kb = shellDataBus.readTopic('keyboard');
    if (kb.isEmpty) return;
    final imActive = kb['imActive'] == true;
    final imName = (kb['imName']?.toString() ?? '').trim();
    final layout = (kb['layout']?.toString() ?? '').trim();

    final prevImActive = _lastImActive;
    final prevImName = _lastImName;
    final prevLayout = _lastLayout;
    _lastImActive = imActive;
    _lastImName = imName;
    _lastLayout = layout;

    if (DateTime.now().difference(_born) < const Duration(seconds: 3)) return;
    if (prevImActive == null) return;
    final changed =
        prevImActive != imActive ||
        (imActive && prevImName != imName) ||
        (!imActive && prevLayout != null && prevLayout != layout);
    if (!changed) return;

    final zh = kitIsChinese(context);
    showMacImeSwitchHud(
      badge: formatMacImeBadge(kb),
      label: formatMacImeLabel(kb, zh: zh),
      imActive: imActive,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hud = _imeHudState.value;
    final visible = hud != null;
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;

    return IgnorePointer(
      child: Center(
        child: AnimatedOpacity(
          opacity: visible ? 1.0 : 0.0,
          duration: Duration(milliseconds: visible ? 140 : 220),
          curve: visible ? Curves.easeOutCubic : Curves.easeInCubic,
          child: AnimatedScale(
            scale: visible ? 1.0 : 0.92,
            duration: Duration(milliseconds: visible ? 170 : 220),
            curve: Curves.easeOutCubic,
            child: hud == null
                ? const SizedBox.shrink()
                : KitGlass(
                    material: kitMaterialOf(context, KitTier.popover),
                    radius: style.corner(18),
                    child: Container(
                      height: 64,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      constraints: const BoxConstraints(minWidth: 168),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          Container(
                            height: 36,
                            constraints: const BoxConstraints(minWidth: 38),
                            padding: const EdgeInsets.symmetric(horizontal: 9),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: hud.imActive
                                  ? accent
                                  : ink.withValues(alpha: dark ? 0.14 : 0.09),
                              borderRadius: BorderRadius.circular(
                                style.corner(9),
                              ),
                              border: hud.imActive
                                  ? null
                                  : Border.all(
                                      color: ink.withValues(alpha: 0.22),
                                      width: 1,
                                    ),
                            ),
                            child: Text(
                              hud.badge,
                              style: BarType.title.copyWith(
                                fontSize: hud.badge.length <= 1 ? 17 : 13.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: hud.badge.length <= 1 ? 0 : 0.4,
                                color: hud.imActive ? Colors.white : ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                hud.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BarType.title.copyWith(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                kitIsChinese(context)
                                    ? (hud.imActive ? '中文输入' : '英文键盘')
                                    : (hud.imActive
                                          ? 'Input Method'
                                          : 'Keyboard Layout'),
                                maxLines: 1,
                                style: BarType.caption.copyWith(
                                  fontSize: 11.5,
                                  color: theme.colors.textSecondary,
                                ),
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
    );
  }
}
