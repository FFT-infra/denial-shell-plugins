import 'dart:async';

import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/platform.dart' show DenialInputMethodPanel;
import 'package:denial_flutter_sdk/state.dart' show denialBridgeProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const String _imeCustomPanelStoreKey = 'imeCustomPanel';

/// Whether Denial Shell renders its own preset-themed floating IME candidate
/// panel from Denial 0.7.1's [DenialInputMethodPanel] stream.
///
/// Strictly OFF (`false`) by default so the system default IME candidate UI
/// remains untouched unless the user explicitly opts in.
final ValueNotifier<bool> kitImeCustomPanelEnabled = ValueNotifier<bool>(
  _readInitialImeCustomPanel(),
);

bool _readInitialImeCustomPanel() =>
    kitStore.read()[_imeCustomPanelStoreKey] == true;

void setKitImeCustomPanelEnabled(bool enabled) {
  if (kitImeCustomPanelEnabled.value == enabled) return;
  kitImeCustomPanelEnabled.value = enabled;
  kitStore.put(_imeCustomPanelStoreKey, enabled);
}

/// Optional, preset-themed IME candidate panel driven by Denial 0.7.1's native
/// `DenialInputMethodPanel` stream. Renders nothing and holds zero stream
/// subscriptions while [kitImeCustomPanelEnabled] is `false`.
class ShellImeCandidateOverlay extends ConsumerStatefulWidget {
  const ShellImeCandidateOverlay({super.key});

  @override
  ConsumerState<ShellImeCandidateOverlay> createState() =>
      _ShellImeCandidateOverlayState();
}

class _ShellImeCandidateOverlayState
    extends ConsumerState<ShellImeCandidateOverlay> {
  StreamSubscription<DenialInputMethodPanel>? _sub;
  DenialInputMethodPanel _panel = DenialInputMethodPanel.empty;

  @override
  void initState() {
    super.initState();
    kitImeCustomPanelEnabled.addListener(_syncSubscription);
    _syncSubscription();
  }

  void _syncSubscription() {
    final enabled = kitImeCustomPanelEnabled.value;
    if (enabled && _sub == null) {
      final bridge = ref.read(denialBridgeProvider);
      _panel = bridge.currentInputMethodPanel;
      _sub = bridge.inputMethodPanels.listen((next) {
        if (!mounted) return;
        setState(() => _panel = next);
      });
      if (mounted) setState(() {});
    } else if (!enabled && _sub != null) {
      unawaited(_sub!.cancel());
      _sub = null;
      _panel = DenialInputMethodPanel.empty;
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    kitImeCustomPanelEnabled.removeListener(_syncSubscription);
    unawaited(_sub?.cancel());
    _sub = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!kitImeCustomPanelEnabled.value) return const SizedBox.shrink();
    final hasContent =
        _panel.candidates.isNotEmpty || _panel.preedit.trim().isNotEmpty;
    if (!hasContent) return const SizedBox.shrink();

    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final bridge = ref.read(denialBridgeProvider);
    final radius = style.corner(12);

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 92),
        child: Material(
          color: Colors.transparent,
          child: KitGlass(
            material: kitMaterialOf(context, KitTier.popover),
            radius: radius,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (_panel.preedit.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(
                        left: 4,
                        right: 4,
                        bottom: 6,
                      ),
                      child: Text(
                        _panel.preedit,
                        style: theme.text.systemBarCaption.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: theme.colors.textPrimary,
                        ),
                      ),
                    ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (var i = 0; i < _panel.candidates.length; i++)
                        _CandidateChip(
                          index: i,
                          text: _panel.candidates[i],
                          selected: i == _panel.cursor,
                          accent: accent,
                          theme: theme,
                          radius: style.corner(8),
                          onTap: () {
                            KitHaptics.tick();
                            bridge.selectInputMethodCandidate(i);
                          },
                        ),
                      if (_panel.previous || _panel.next) ...<Widget>[
                        const SizedBox(width: 6),
                        _PageButton(
                          icon: Icons.chevron_left_rounded,
                          enabled: _panel.previous,
                          theme: theme,
                          onTap: () {
                            KitHaptics.tick();
                            bridge.turnInputMethodPage(forward: false);
                          },
                        ),
                        _PageButton(
                          icon: Icons.chevron_right_rounded,
                          enabled: _panel.next,
                          theme: theme,
                          onTap: () {
                            KitHaptics.tick();
                            bridge.turnInputMethodPage(forward: true);
                          },
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CandidateChip extends StatelessWidget {
  const _CandidateChip({
    required this.index,
    required this.text,
    required this.selected,
    required this.accent,
    required this.theme,
    required this.radius,
    required this.onTap,
  });

  final int index;
  final String text;
  final bool selected;
  final Color accent;
  final ShellThemeData theme;
  final double radius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : theme.colors.textPrimary;
    final idxFg = selected
        ? Colors.white.withValues(alpha: 0.78)
        : theme.colors.textSecondary;
    return Semantics(
      button: true,
      selected: selected,
      label: '${index + 1}. $text',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(right: 4),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: selected ? accent : Colors.transparent,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                '${index + 1}',
                style: theme.text.systemBarCaption.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: idxFg,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                text,
                style: theme.text.systemBarCaption.copyWith(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageButton extends StatelessWidget {
  const _PageButton({
    required this.icon,
    required this.enabled,
    required this.theme,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final ShellThemeData theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: Icon(
          icon,
          size: 16,
          color: enabled
              ? theme.colors.textPrimary
              : theme.colors.textSecondary.withValues(alpha: 0.35),
        ),
      ),
    );
  }
}
