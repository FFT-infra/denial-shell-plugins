import 'dart:math' as math;

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/glass_card.dart' show GlassCard;
import 'package:denial_design/kit_chrome_spec.dart' show KitSwitcherStyle;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show KitCard;
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/input.dart'
    show ShellInputRegion, ShellKeyboardPolicy, ShellPointerPolicy;
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'shell_overlay_slot_policy.dart';
import 'window_switcher_hover_gate.dart';
import 'window_switcher_policy.dart';

export 'window_switcher_policy.dart';

const String _switcherStyleStoreKey = 'windowSwitcherStyle';
const String _switcherGroupStoreKey = 'windowSwitcherGroup';

/// Persisted user override for the global Cmd-Tab / Alt-Tab switcher style.
final ValueNotifier<WindowSwitcherStyleOverride> kitWindowSwitcherStyle =
    ValueNotifier<WindowSwitcherStyleOverride>(
      WindowSwitcherStyleOverride.parse(
        kitStore.read()[_switcherStyleStoreKey],
      ),
    );

/// Persisted user override for grouping windows by application in Cmd-Tab.
final ValueNotifier<WindowSwitcherGroupOverride> kitWindowSwitcherGroup =
    ValueNotifier<WindowSwitcherGroupOverride>(
      WindowSwitcherGroupOverride.parse(
        kitStore.read()[_switcherGroupStoreKey],
      ),
    );

void setKitWindowSwitcherStyle(WindowSwitcherStyleOverride style) {
  if (kitWindowSwitcherStyle.value != style) {
    kitWindowSwitcherStyle.value = style;
  }
  kitStore.put(_switcherStyleStoreKey, style.id);
}

void setKitWindowSwitcherGroup(WindowSwitcherGroupOverride group) {
  if (kitWindowSwitcherGroup.value != group) {
    kitWindowSwitcherGroup.value = group;
  }
  kitStore.put(_switcherGroupStoreKey, group.id);
}

/// True when the active desktop pack claims the `windowSwitcher` slot.
bool isBaseWindowSwitcherTakenOverByPack() => manifestClaimsOverlaySlot(
  shellManifestRegistry.resolveActive(kitPreset.value),
  ShellOverlaySlots.windowSwitcher,
);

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
  final SwitcherHoverGate _hoverGate = SwitcherHoverGate();
  bool _wasOpen = false;
  int _lastStepNonce = 0;

  @override
  void initState() {
    super.initState();
    shellWindowSwitcher.addListener(_onChanged);
    kitWindowSwitcherStyle.addListener(_onChanged);
    kitWindowSwitcherGroup.addListener(_onChanged);
  }

  @override
  void dispose() {
    shellWindowSwitcher.removeListener(_onChanged);
    kitWindowSwitcherStyle.removeListener(_onChanged);
    kitWindowSwitcherGroup.removeListener(_onChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    final nowOpen = shellWindowSwitcher.isOpen;
    final stepNonce = shellWindowSwitcher.stepNonce;
    if (nowOpen != _wasOpen || stepNonce != _lastStepNonce) {
      _wasOpen = nowOpen;
      _lastStepNonce = stepNonce;
      _hoverGate.reset();
    }
    setState(() {});
    if (nowOpen) {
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
    final rawWindows = ref.watch(
      shellControllerProvider.select(
        (s) => s.openAppWindows.where((w) => w.isUserApp).toList(growable: false),
      ),
    );
    if (rawWindows.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) shellWindowSwitcher.close();
      });
      return const SizedBox.shrink();
    }

    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final styleOverride = kitWindowSwitcherStyle.value;
    final resolved = resolveSwitcherPresentation(
      chrome: style.chrome,
      styleOverride: styleOverride,
      groupOverride: kitWindowSwitcherGroup.value,
    );
    final entries = groupSwitcherEntries<DenialWindow>(
      rawWindows,
      appKeyOf: (w) => normalizeSwitcherAppKey(w.appId, '${w.objectId}'),
      groupByApp: resolved.groupByApp,
    );
    final windows = <DenialWindow>[for (final e in entries) e.primary];
    final pending = shellWindowSwitcher.consumePendingStep();
    var idx = shellWindowSwitcher.selectedIndex + pending;
    idx = ((idx % windows.length) + windows.length) % windows.length;
    if (idx != shellWindowSwitcher.selectedIndex) {
      shellWindowSwitcher.setIndex(idx);
    }

    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);

    return Positioned.fill(
      child: ShellInputRegion(
        debugLabel: 'denial_shell.window_switcher',
        pointerPolicy: ShellPointerPolicy.fullScene,
        keyboardPolicy: ShellKeyboardPolicy.capture,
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
                child: Builder(
                  builder: (context) {
                    final viewport = MediaQuery.sizeOf(context);
                    final safeW = viewport.width > 0 ? viewport.width : 1280.0;
                    final safeH = viewport.height > 0 ? viewport.height : 800.0;
                    if (resolved.style == KitSwitcherStyle.iconBar) {
                      return _MacIconBarSwitcher(
                        entries: entries,
                        selectedIndex: idx,
                        services: widget.services,
                        viewportWidth: safeW,
                        ink: ink,
                        dark: theme.brightness == Brightness.dark,
                        style: style,
                        macPillBar:
                            styleOverride == WindowSwitcherStyleOverride.iconBar ||
                            style.chrome.macHudLayout,
                        onHover: (i, pos) {
                          if (_hoverGate.allowSelect(pos.dx, pos.dy)) {
                            shellWindowSwitcher.setIndex(i);
                          }
                        },
                        onTap: (i) => _commit(windows, i),
                      );
                    }
                    if (resolved.style == KitSwitcherStyle.compactList) {
                      return _CompactListSwitcher(
                        entries: entries,
                        selectedIndex: idx,
                        services: widget.services,
                        viewportWidth: safeW,
                        viewportHeight: safeH,
                        ink: ink,
                        accent: accent,
                        dark: theme.brightness == Brightness.dark,
                        style: style,
                        zh: zh,
                        onHover: (i, pos) {
                          if (_hoverGate.allowSelect(pos.dx, pos.dy)) {
                            shellWindowSwitcher.setIndex(i);
                          }
                        },
                        onTap: (i) => _commit(windows, i),
                      );
                    }
                    final maxW = math.min(
                      920.0,
                      math.max(280.0, safeW - 32.0),
                    );
                    final maxH = math.max(180.0, safeH - 64.0);
                    final forceFluent =
                        styleOverride ==
                            WindowSwitcherStyleOverride.thumbnailGrid ||
                        style.entry == KitPanelEntry.slide;
                    return ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: maxW,
                        maxHeight: maxH,
                      ),
                      child: KitCard(
                        radius: forceFluent ? 8 : style.corner(14),
                        tier: KitTier.popover,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 4,
                                  bottom: 10,
                                ),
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
                              Flexible(
                                child: SingleChildScrollView(
                                  child: LayoutBuilder(
                                    builder: (context, box) {
                                      final count = windows.length;
                                      var cardW = 196.0;
                                      var cardH = 138.0;
                                      final availW = box.maxWidth.isFinite
                                          ? box.maxWidth
                                          : maxW - 28.0;
                                      while (count > 4 &&
                                          cardW > 118.0 &&
                                          (cardW + 10) *
                                                  (count < 5 ? count : 4) >
                                              availW) {
                                        cardW *= 0.9;
                                        cardH *= 0.9;
                                      }
                                      final fluentCards = forceFluent;
                                      return Wrap(
                                        alignment: WrapAlignment.center,
                                        spacing: 10,
                                        runSpacing: 10,
                                        children: <Widget>[
                                          for (
                                            var i = 0;
                                            i < windows.length;
                                            i++
                                          )
                                            _WindowTile(
                                              window: windows[i],
                                              services: widget.services,
                                              selected: i == idx,
                                              width: cardW,
                                              height: cardH,
                                              ink: ink,
                                              accent: accent,
                                              radius: fluentCards
                                                  ? 6
                                                  : style.corner(10),
                                              fluentStyle: fluentCards,
                                              onHover: (pos) {
                                                if (_hoverGate.allowSelect(
                                                  pos.dx,
                                                  pos.dy,
                                                )) {
                                                  shellWindowSwitcher.setIndex(
                                                    i,
                                                  );
                                                }
                                              },
                                              onTap: () => _commit(windows, i),
                                              onClose: () => ref
                                                  .read(
                                                    shellControllerProvider
                                                        .notifier,
                                                  )
                                                  .closeWindow(windows[i]),
                                            ),
                                        ],
                                      );
                                    },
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
          ),
        ),
      ),
    );
  }
}

/// Native macOS 27 horizontal full-pill Liquid Glass application switcher bar
/// (`cmdtab_left_2x` / `cmdtab.png`): full-stadium pill ends, tight outlined
/// selection frame around the active icon, and the selected app name centered
/// directly beneath the active icon slot.
class _MacIconBarSwitcher extends StatelessWidget {
  const _MacIconBarSwitcher({
    required this.entries,
    required this.selectedIndex,
    required this.services,
    required this.viewportWidth,
    required this.ink,
    required this.dark,
    required this.style,
    required this.macPillBar,
    required this.onHover,
    required this.onTap,
  });

  final List<({DenialWindow primary, int count})> entries;
  final int selectedIndex;
  final ShellServices services;
  final double viewportWidth;
  final Color ink;
  final bool dark;
  final KitStyle style;
  final bool macPillBar;
  final void Function(int index, Offset position) onHover;
  final ValueChanged<int> onTap;

  String _labelFor(DenialWindow w) {
    final t = w.title.trim();
    if (t.isNotEmpty) return t;
    return w.appId;
  }

  @override
  Widget build(BuildContext context) {
    final maxBarW = math.max(220.0, viewportWidth - 80.0);
    final padX = macPillBar ? 36.0 : 22.0;
    const padTop = 18.0;
    const padBottom = 10.0;
    const labelH = 22.0;
    const gap = 8.0;
    final count = math.max(1, entries.length);
    final rawSlot = (maxBarW - padX * 2 - (count - 1) * gap) / count;
    final slot = rawSlot.clamp(56.0, 92.0).toDouble();
    final iconExtent = (slot - 16.0).clamp(40.0, 74.0).toDouble();
    final frameExtent = iconExtent + 10.0;
    final frameRadius = (frameExtent * 0.27).clamp(12.0, 22.0).toDouble();
    final barHeight = padTop + slot + labelH + padBottom;
    final barRadius = macPillBar
        ? barHeight / 2
        : style.corner((slot * 0.28).clamp(16.0, 24.0));
    final selFill = dark
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.14)
        : const Color(0xFF000000).withValues(alpha: 0.06);
    final selBorder = dark
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.36)
        : const Color(0xFF000000).withValues(alpha: 0.26);

    final row = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (var i = 0; i < entries.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: gap),
          MouseRegion(
            onHover: (e) => onHover(i, e.position),
            child: Pressable(
              onTap: () => onTap(i),
              scale: Pressable.small,
              wash: false,
              semanticLabel: _labelFor(entries[i].primary),
              semanticSelected: i == selectedIndex,
              shape: BorderRadius.circular(frameRadius),
              child: SizedBox(
                width: slot,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SizedBox(
                      width: slot,
                      height: slot,
                      child: Center(
                        child: Container(
                          width: frameExtent,
                          height: frameExtent,
                          alignment: Alignment.center,
                          decoration: i == selectedIndex
                              ? ShapeDecoration(
                                  color: selFill,
                                  shape: ContinuousCorners(
                                    radius: frameRadius,
                                    side: BorderSide(
                                      color: selBorder,
                                      width: 1.5,
                                    ),
                                  ),
                                )
                              : null,
                          child: SizedBox(
                            width: iconExtent,
                            height: iconExtent,
                            child: services.buildApplicationIcon(
                              context,
                              entries[i].primary.appId,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: slot,
                      height: labelH,
                      child: i == selectedIndex
                          ? OverflowBox(
                              minWidth: 0,
                              maxWidth: math.max(slot + 64.0, 148.0),
                              alignment: Alignment.center,
                              child: Text(
                                _labelFor(entries[i].primary),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: KitTypography.title.copyWith(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: ink.withValues(alpha: 0.94),
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );

    final contentW = padX * 2 + count * slot + (count - 1) * gap;
    final barW = contentW.clamp(math.min(180.0, maxBarW), maxBarW).toDouble();

    return SizedBox(
      width: barW,
      child: GlassCard(
        radius: barRadius,
        preserveRadius: true,
        tier: KitTier.popover,
        child: Padding(
          padding: EdgeInsets.fromLTRB(padX, padTop, padX, padBottom),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: row,
          ),
        ),
      ),
    );
  }
}

/// Keyboard-first compact vertical list switcher (Omarchy / tiling presets,
/// or user-selected compact mode).
class _CompactListSwitcher extends StatelessWidget {
  const _CompactListSwitcher({
    required this.entries,
    required this.selectedIndex,
    required this.services,
    required this.viewportWidth,
    required this.viewportHeight,
    required this.ink,
    required this.accent,
    required this.dark,
    required this.style,
    required this.zh,
    required this.onHover,
    required this.onTap,
  });

  final List<({DenialWindow primary, int count})> entries;
  final int selectedIndex;
  final ShellServices services;
  final double viewportWidth;
  final double viewportHeight;
  final Color ink;
  final Color accent;
  final bool dark;
  final KitStyle style;
  final bool zh;
  final void Function(int index, Offset position) onHover;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final w = math.min(420.0, math.max(260.0, viewportWidth - 48.0));
    final maxH = math.max(160.0, viewportHeight - 96.0);
    final rowRadius = style.corner(style.chrome.rowCorner);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: w, maxHeight: maxH),
      child: KitCard(
        radius: style.corner(12),
        tier: KitTier.popover,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
                child: Text(
                  zh
                      ? '切换应用 (${selectedIndex + 1}/${entries.length})'
                      : 'Switch App (${selectedIndex + 1}/${entries.length})',
                  style: KitTypography.caption.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: ink.withValues(alpha: 0.65),
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (var i = 0; i < entries.length; i++)
                        MouseRegion(
                          onHover: (e) => onHover(i, e.position),
                          child: Pressable(
                            onTap: () => onTap(i),
                            scale: Pressable.small,
                            wash: false,
                            shape: BorderRadius.circular(rowRadius),
                            child: Container(
                              height: 38,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              decoration: BoxDecoration(
                                color: i == selectedIndex
                                    ? accent.withValues(
                                        alpha: dark ? 0.28 : 0.16,
                                      )
                                    : null,
                                borderRadius: BorderRadius.circular(rowRadius),
                                border: i == selectedIndex
                                    ? Border.all(
                                        color: accent.withValues(alpha: 0.72),
                                        width: 1,
                                      )
                                    : null,
                              ),
                              child: Row(
                                children: <Widget>[
                                  SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: services.buildApplicationIcon(
                                      context,
                                      entries[i].primary.appId,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      entries[i].primary.title.trim().isNotEmpty
                                          ? entries[i].primary.title.trim()
                                          : entries[i].primary.appId,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: KitTypography.title.copyWith(
                                        fontSize: 13,
                                        fontWeight: i == selectedIndex
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                        color: ink,
                                        decoration: TextDecoration.none,
                                      ),
                                    ),
                                  ),
                                  if (entries[i].count > 1)
                                    Text(
                                      '×${entries[i].count}',
                                      style: KitTypography.caption.copyWith(
                                        fontSize: 11,
                                        color: ink.withValues(alpha: 0.58),
                                        decoration: TextDecoration.none,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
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

class _WindowTile extends StatefulWidget {
  const _WindowTile({
    required this.window,
    required this.services,
    required this.selected,
    required this.width,
    required this.height,
    required this.ink,
    required this.accent,
    required this.radius,
    required this.onHover,
    required this.onTap,
    required this.onClose,
    this.fluentStyle = false,
  });

  final DenialWindow window;
  final ShellServices services;
  final bool selected;
  final double width;
  final double height;
  final Color ink;
  final Color accent;
  final double radius;
  final void Function(Offset position) onHover;
  final VoidCallback onTap;
  final VoidCallback onClose;
  final bool fluentStyle;

  @override
  State<_WindowTile> createState() => _WindowTileState();
}

class _WindowTileState extends State<_WindowTile> {
  bool _closeHovered = false;

  @override
  Widget build(BuildContext context) {
    final window = widget.window;
    final services = widget.services;
    final selected = widget.selected;
    final ink = widget.ink;
    final accent = widget.accent;
    final radius = widget.radius;
    final label = window.title.trim().isNotEmpty
        ? window.title.trim()
        : window.appId;
    final previewH = (widget.height - 38).clamp(64.0, 140.0);
    return MouseRegion(
      onHover: (event) => widget.onHover(event.position),
      child: Pressable(
        onTap: widget.onTap,
        semanticLabel: label,
        semanticSelected: selected,
        shape: BorderRadius.circular(radius),
        child: Container(
          width: widget.width,
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: widget.fluentStyle ? 0.14 : 0.20)
                : ink.withValues(alpha: 0.045),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: selected
                  ? (widget.fluentStyle ? accent : accent.withValues(alpha: 0.80))
                  : ink.withValues(alpha: 0.09),
              width: selected ? (widget.fluentStyle ? 2.0 : 1.5) : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: services.buildApplicationIcon(context, window.appId),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.caption.copyWith(
                        fontSize: 11,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                        color: ink.withValues(alpha: selected ? 0.96 : 0.82),
                      ),
                    ),
                  ),
                  MouseRegion(
                    onEnter: (_) => setState(() => _closeHovered = true),
                    onExit: (_) => setState(() => _closeHovered = false),
                    child: Pressable(
                      onTap: widget.onClose,
                      scale: Pressable.small,
                      wash: !widget.fluentStyle,
                      semanticLabel: 'Close $label',
                      shape: BorderRadius.circular(4),
                      child: Container(
                        width: 22,
                        height: 20,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: widget.fluentStyle && _closeHovered
                              ? const Color(0xFFC42B1C)
                              : null,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '×',
                          style: KitTypography.caption.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: widget.fluentStyle && _closeHovered
                                ? const Color(0xFFFFFFFF)
                                : ink.withValues(alpha: 0.72),
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular((radius - 3).clamp(4.0, 12.0)),
                child: SizedBox(
                  height: previewH,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ink.withValues(alpha: 0.07),
                    ),
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: SizedBox(
                        width: 320,
                        height: 200,
                        child: services.buildWindowPreview(
                          context,
                          window.objectId,
                        ),
                      ),
                    ),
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
