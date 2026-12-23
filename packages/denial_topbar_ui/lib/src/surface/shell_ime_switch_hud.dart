import 'dart:async';

import 'package:denial_design/kit_chrome_spec.dart' show KitOverlayChromeSkin;
import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_l10n.dart'
    show kitIsChinese, kitIsChineseNoContext;
import 'package:denial_design/kit_material.dart' show KitSurfaceMode, KitTier;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/shell_data_bus.dart'
    show ShellBusSubscription, shellDataBus;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Colors, Icons;

import 'ime_badge_format.dart';
import 'shell_overlay_slot_policy.dart';

export 'ime_badge_format.dart';

const String _imeSwitchStyleStoreKey = 'imeSwitchStyle';

/// User-selectable macOS IME switch HUD presentation style, persisted under
/// `imeSwitchStyle` in `kitStore`. Defaults to [ImeSwitchHudStyle.capsule].
final ValueNotifier<ImeSwitchHudStyle> kitImeSwitchHudStyle =
    ValueNotifier<ImeSwitchHudStyle>(
      ImeSwitchHudStyle.parse(kitStore.read()[_imeSwitchStyleStoreKey]),
    );

/// Updates and persists the active IME switch HUD style.
void setKitImeSwitchHudStyle(ImeSwitchHudStyle style) {
  if (kitImeSwitchHudStyle.value != style) {
    kitImeSwitchHudStyle.value = style;
  }
  kitStore.put(_imeSwitchStyleStoreKey, style.id);
}

@immutable
class _ImeHudState {
  const _ImeHudState({
    required this.badge,
    required this.glyph,
    required this.label,
    required this.imActive,
    required this.style,
    required this.sources,
    required this.nonce,
  });

  final String badge;
  final String glyph;
  final String label;
  final bool imActive;
  final ImeSwitchHudStyle style;
  final List<ImeSwitchSourceOption> sources;
  final int nonce;
}

final ValueNotifier<_ImeHudState?> _imeHudState = ValueNotifier<_ImeHudState?>(
  null,
);
Timer? _imeHudTimer;
int _imeHudNonce = 0;
String? _lastKnownImName;

/// True when the active desktop pack / manifest owns the `imeHud` slot so the
/// base macOS-style IME switch HUD yields automatically without double-popping.
bool isBaseImeHudTakenOverByPack() => manifestClaimsOverlaySlot(
  shellManifestRegistry.resolveActive(kitPreset.value),
  ShellOverlaySlots.imeHud,
);

/// Programmatically triggers the macOS-style IME Switch HUD.
void showMacImeSwitchHud({
  required String badge,
  required String label,
  required bool imActive,
  String? glyph,
  List<ImeSwitchSourceOption>? sources,
  ImeSwitchHudStyle? styleOverride,
  bool forcePreview = false,
  Duration hold = const Duration(milliseconds: 1180),
}) {
  if (!forcePreview && isBaseImeHudTakenOverByPack()) return;
  final effectiveStyle = styleOverride ?? kitImeSwitchHudStyle.value;
  if (effectiveStyle == ImeSwitchHudStyle.off) {
    _imeHudTimer?.cancel();
    _imeHudState.value = null;
    return;
  }
  if (!forcePreview && kitStore.read()['keyboardLedOsd'] == false) return;

  final kb = shellDataBus.readTopic('keyboard');
  final busImName = (kb['imName']?.toString() ?? '').trim();
  final busLower = busImName.toLowerCase();
  if (imActive &&
      busImName.isNotEmpty &&
      busLower != 'keyboard' &&
      !busLower.startsWith('keyboard-')) {
    _lastKnownImName = busImName;
  }

  final resolvedGlyph = (glyph != null && glyph.isNotEmpty)
      ? glyph
      : ((badge == 'ABC' || badge == 'US' || badge == 'EN')
            ? 'A'
            : (badge.runes.length == 1
                  ? badge
                  : (badge.length <= 2 ? badge : badge.substring(0, 2))));
  final zh = kitIsChineseNoContext() || label.runes.any((r) => r > 127);
  final resolvedSources =
      sources ??
      buildMacImeSwitchSources(
        activeGlyph: resolvedGlyph,
        activeLabel: label,
        imActive: imActive,
        zh: zh,
        rememberedImName: _lastKnownImName,
      );

  _imeHudTimer?.cancel();
  _imeHudNonce++;
  _imeHudState.value = _ImeHudState(
    badge: badge,
    glyph: resolvedGlyph,
    label: label,
    imActive: imActive,
    style: effectiveStyle,
    sources: resolvedSources,
    nonce: _imeHudNonce,
  );
  _imeHudTimer = Timer(hold, () {
    _imeHudState.value = null;
  });
}

/// Switchable macOS-style floating IME switch HUD overlay supporting:
/// - [ImeSwitchHudStyle.capsule]: Sonoma / Tahoe compact floating glass pill
/// - [ImeSwitchHudStyle.switcher]: classic `Control+Space` source switcher card
/// - [ImeSwitchHudStyle.card]: prominent centered frosted glass card
/// - [ImeSwitchHudStyle.off]: disabled
///
/// Always click-through (`IgnorePointer`), caches the departing snapshot so
/// fade-out animates smoothly instead of snapping out in a single frame, and
/// morphs in place when toggling rapidly between input sources.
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
  _ImeHudState? _displayed;
  Timer? _clearDisplayedTimer;

  @override
  void initState() {
    super.initState();
    _displayed = _imeHudState.value;
    _imeHudState.addListener(_onHudStateChanged);
    _busSub = shellDataBus.subscribe(
      const <String>['keyboard'],
      _onKeyboardTopicChanged,
    );
  }

  @override
  void dispose() {
    _clearDisplayedTimer?.cancel();
    _imeHudState.removeListener(_onHudStateChanged);
    _busSub?.cancel();
    _busSub = null;
    super.dispose();
  }

  void _onHudStateChanged() {
    if (!mounted) return;
    final next = _imeHudState.value;
    _clearDisplayedTimer?.cancel();
    if (next != null) {
      setState(() => _displayed = next);
    } else {
      // Keep _displayed mounted during the 220ms fade-out so exit animates
      // cleanly instead of popping out in one frame.
      setState(() {});
      _clearDisplayedTimer = Timer(const Duration(milliseconds: 240), () {
        if (mounted && _imeHudState.value == null) {
          setState(() => _displayed = null);
        }
      });
    }
  }

  void _onKeyboardTopicChanged() {
    if (!mounted) return;
    final kb = shellDataBus.readTopic('keyboard');
    if (kb.isEmpty) return;
    final imActive = kb['imActive'] == true;
    final imName = (kb['imName']?.toString() ?? '').trim();
    final layout = (kb['layout']?.toString() ?? '').trim();

    final imLower = imName.toLowerCase();
    if (imActive &&
        imName.isNotEmpty &&
        imLower != 'keyboard' &&
        !imLower.startsWith('keyboard-')) {
      _lastKnownImName = imName;
    }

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
      glyph: formatMacImeGlyph(kb),
      label: formatMacImeLabel(kb, zh: zh),
      imActive: imActive,
    );
  }

  @override
  Widget build(BuildContext context) {
    final live = _imeHudState.value;
    final hud = live ?? _displayed;
    if (hud == null) return const SizedBox.shrink();

    final visible = live != null;
    final reduced = KitMotion.reduced(context);
    final enterMs = reduced ? 0 : 140;
    final exitMs = reduced ? 0 : 210;
    final morphMs = reduced ? 0 : 160;
    final alignment = hud.style == ImeSwitchHudStyle.capsule
        ? const Alignment(0.0, -0.06)
        : Alignment.center;

    return IgnorePointer(
      child: Align(
        alignment: alignment,
        child: AnimatedOpacity(
          opacity: visible ? 1.0 : 0.0,
          duration: Duration(milliseconds: visible ? enterMs : exitMs),
          curve: visible ? Curves.easeOutCubic : Curves.easeInCubic,
          child: AnimatedSlide(
            offset: visible ? Offset.zero : const Offset(0.0, 0.10),
            duration: Duration(milliseconds: visible ? enterMs : exitMs),
            curve: visible ? Curves.easeOutCubic : Curves.easeInCubic,
            child: AnimatedScale(
              scale: visible ? 1.0 : 0.94,
              duration: Duration(milliseconds: visible ? enterMs : exitMs),
              curve: visible ? Curves.easeOutCubic : Curves.easeInCubic,
              child: switch (hud.style) {
                ImeSwitchHudStyle.capsule => _MacImeCapsulePill(
                  hud: hud,
                  morphMs: morphMs,
                ),
                ImeSwitchHudStyle.switcher => _MacImeSwitcherPanel(
                  hud: hud,
                  morphMs: morphMs,
                ),
                ImeSwitchHudStyle.card => _MacImeCenterCard(
                  hud: hud,
                  morphMs: morphMs,
                ),
                ImeSwitchHudStyle.off => const SizedBox.shrink(),
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact rounded square glyph tile matching native macOS Sonoma / Tahoe
/// input-source pills (`A` on solid ink square, `拼`/`中`/`あ`/`한` on accent).
class _ImeGlyphTile extends StatelessWidget {
  const _ImeGlyphTile({
    required this.glyph,
    required this.imActive,
    required this.accent,
    required this.dark,
    required this.size,
    required this.radius,
    required this.morphMs,
  });

  final String glyph;
  final bool imActive;
  final Color accent;
  final bool dark;
  final double size;
  final double radius;
  final int morphMs;

  @override
  Widget build(BuildContext context) {
    final bg = imActive
        ? accent
        : (dark ? const Color(0xFFF2F2F7) : const Color(0xFF1D1D1F));
    final fg = imActive
        ? Colors.white
        : (dark ? const Color(0xFF141416) : Colors.white);
    final isSingle = glyph.runes.length <= 1;
    final fontSize = isSingle ? size * 0.58 : size * 0.44;

    return AnimatedContainer(
      duration: Duration(milliseconds: morphMs),
      curve: Curves.easeOutCubic,
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: AnimatedSwitcher(
        duration: Duration(milliseconds: morphMs),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: Text(
          glyph,
          key: ValueKey<String>('$glyph:$imActive'),
          maxLines: 1,
          style: BarType.title.copyWith(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            height: 1.0,
            letterSpacing: isSingle ? 0.0 : -0.2,
            color: fg,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}

/// Style 1: macOS Sonoma / Sequoia / Tahoe compact floating glass capsule.
class _MacImeCapsulePill extends StatelessWidget {
  const _MacImeCapsulePill({required this.hud, required this.morphMs});

  final _ImeHudState hud;
  final int morphMs;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final skin = style.chrome.overlaySkin;
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;

    final capsuleLabel = (!hud.imActive && hud.badge == 'ABC') ? 'ABC' : hud.label;
    final isOmarchy = skin == KitOverlayChromeSkin.omarchy;
    final capsuleRadius = switch (skin) {
      KitOverlayChromeSkin.omarchy => 0.0,
      KitOverlayChromeSkin.fluent || KitOverlayChromeSkin.breeze => 6.0,
      KitOverlayChromeSkin.adwaita => 16.0,
      KitOverlayChromeSkin.cosmic => 10.0,
      KitOverlayChromeSkin.frosted => 12.0,
      KitOverlayChromeSkin.liquidGlass => style.corner(9),
    };
    final capsuleBg = switch (skin) {
      KitOverlayChromeSkin.omarchy =>
        theme.colors.panelBackground.withValues(alpha: 1.0),
      KitOverlayChromeSkin.adwaita =>
        dark ? const Color(0xFA2B2B2E) : const Color(0xFAFFFFFF),
      KitOverlayChromeSkin.cosmic =>
        dark ? const Color(0xF523252C) : const Color(0xF7F2F4F8),
      KitOverlayChromeSkin.fluent =>
        dark ? const Color(0xEB292929) : const Color(0xF5F9F9F9),
      KitOverlayChromeSkin.breeze =>
        theme.colors.panelBackground.withValues(alpha: dark ? 0.94 : 0.96),
      KitOverlayChromeSkin.frosted =>
        theme.colors.panelBackground.withValues(alpha: dark ? 0.90 : 0.94),
      KitOverlayChromeSkin.liquidGlass =>
        dark
            ? const Color(0xFF28282C).withValues(alpha: 0.94)
            : const Color(0xFFFFFFFF).withValues(alpha: 0.96),
    };
    final capsuleBorder = isOmarchy
        ? accent.withValues(alpha: 0.78)
        : (dark
              ? const Color(0xFFFFFFFF).withValues(alpha: 0.14)
              : const Color(0xFF000000).withValues(alpha: 0.10));
    final capsuleInk = isOmarchy
        ? theme.colors.textPrimary
        : (dark ? const Color(0xFFF5F5F7) : const Color(0xFF1D1D1F));

    return DecoratedBox(
      decoration: BoxDecoration(
        color: capsuleBg,
        borderRadius: BorderRadius.circular(capsuleRadius),
        border: Border.all(
          color: capsuleBorder,
          width: isOmarchy ? 2.0 : 0.8,
        ),
        boxShadow: isOmarchy
            ? const <BoxShadow>[]
            : <BoxShadow>[
                BoxShadow(
                  color: const Color(0xFF000000).withValues(
                    alpha: dark ? 0.34 : 0.14,
                  ),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: AnimatedSize(
        duration: Duration(milliseconds: morphMs),
        curve: Curves.easeOutCubic,
        alignment: Alignment.center,
        child: Container(
          height: 32,
          padding: const EdgeInsets.fromLTRB(6, 0, 11, 0),
          constraints: const BoxConstraints(minWidth: 78),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              _ImeGlyphTile(
                glyph: hud.glyph,
                imActive: hud.imActive,
                accent: accent,
                dark: dark,
                size: 20,
                radius: style.corner(5),
                morphMs: morphMs,
              ),
              const SizedBox(width: 7),
              AnimatedSwitcher(
                duration: Duration(milliseconds: morphMs),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: Text(
                  capsuleLabel,
                  key: ValueKey<String>(capsuleLabel),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    height: 1.1,
                    color: capsuleInk,
                    decoration: TextDecoration.none,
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

/// Style 2: Classic macOS `Control+Space` centered input-source switcher list.
class _MacImeSwitcherPanel extends StatelessWidget {
  const _MacImeSwitcherPanel({required this.hud, required this.morphMs});

  final _ImeHudState hud;
  final int morphMs;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final skin = style.chrome.overlaySkin;
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final selBg = dark
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.16)
        : const Color(0xFF000000).withValues(alpha: 0.085);

    return _ImeSurfaceFrame(
      skin: skin,
      accent: accent,
      dark: dark,
      radius: style.corner(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 216, maxWidth: 268),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var i = 0; i < hud.sources.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(height: 3),
                _SwitcherRow(
                  option: hud.sources[i],
                  accent: accent,
                  dark: dark,
                  ink: ink,
                  selBg: selBg,
                  rowRadius: skin == KitOverlayChromeSkin.omarchy
                      ? 0.0
                      : style.corner(11),
                  badgeRadius: skin == KitOverlayChromeSkin.omarchy
                      ? 0.0
                      : style.corner(6.5),
                  morphMs: morphMs,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SwitcherRow extends StatelessWidget {
  const _SwitcherRow({
    required this.option,
    required this.accent,
    required this.dark,
    required this.ink,
    required this.selBg,
    required this.rowRadius,
    required this.badgeRadius,
    required this.morphMs,
  });

  final ImeSwitchSourceOption option;
  final Color accent;
  final bool dark;
  final Color ink;
  final Color selBg;
  final double rowRadius;
  final double badgeRadius;
  final int morphMs;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: Duration(milliseconds: morphMs),
    curve: Curves.easeOutCubic,
    height: 38,
    padding: const EdgeInsets.symmetric(horizontal: 9),
    decoration: BoxDecoration(
      color: option.selected ? selBg : const Color(0x00000000),
      borderRadius: BorderRadius.circular(rowRadius),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.max,
      children: <Widget>[
        _ImeGlyphTile(
          glyph: option.glyph,
          imActive: option.imActive,
          accent: accent,
          dark: dark,
          size: 24,
          radius: badgeRadius,
          morphMs: morphMs,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            option.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: BarType.title.copyWith(
              fontSize: 13.5,
              fontWeight: option.selected ? FontWeight.w600 : FontWeight.w400,
              color: option.selected ? ink : ink.withValues(alpha: 0.72),
              decoration: TextDecoration.none,
            ),
          ),
        ),
        AnimatedOpacity(
          opacity: option.selected ? 1.0 : 0.0,
          duration: Duration(milliseconds: morphMs),
          child: Icon(
            Icons.check_rounded,
            size: 16,
            color: option.imActive ? accent : ink.withValues(alpha: 0.75),
          ),
        ),
      ],
    ),
  );
}

/// Style 3: Refined prominent centered frosted glass card (`64 pt`).
class _MacImeCenterCard extends StatelessWidget {
  const _MacImeCenterCard({required this.hud, required this.morphMs});

  final _ImeHudState hud;
  final int morphMs;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final skin = style.chrome.overlaySkin;
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;

    return _ImeSurfaceFrame(
      skin: skin,
      accent: accent,
      dark: dark,
      radius: style.corner(18),
      child: AnimatedSize(
        duration: Duration(milliseconds: morphMs),
        curve: Curves.easeOutCubic,
        alignment: Alignment.center,
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          constraints: const BoxConstraints(minWidth: 176),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              _ImeGlyphTile(
                glyph: hud.glyph,
                imActive: hud.imActive,
                accent: accent,
                dark: dark,
                size: 36,
                radius: skin == KitOverlayChromeSkin.omarchy
                    ? 0.0
                    : style.corner(9),
                morphMs: morphMs,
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
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    kitIsChinese(context)
                        ? (hud.imActive ? '中文输入' : '英文键盘')
                        : (hud.imActive ? 'Input Method' : 'Keyboard Layout'),
                    maxLines: 1,
                    style: BarType.caption.copyWith(
                      fontSize: 12.0,
                      color: theme.colors.textSecondary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImeSurfaceFrame extends StatelessWidget {
  const _ImeSurfaceFrame({
    required this.skin,
    required this.accent,
    required this.dark,
    required this.radius,
    required this.child,
  });

  final KitOverlayChromeSkin skin;
  final Color accent;
  final bool dark;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return switch (skin) {
      KitOverlayChromeSkin.liquidGlass => KitGlass(
        material: kitMaterialOf(context, KitTier.popover),
        radius: radius,
        child: child,
      ),
      KitOverlayChromeSkin.omarchy => Container(
        decoration: BoxDecoration(
          color: theme.colors.panelBackground.withValues(alpha: 1.0),
          borderRadius: BorderRadius.zero,
          border: Border.all(color: accent.withValues(alpha: 0.78), width: 2.0),
        ),
        child: child,
      ),
      KitOverlayChromeSkin.adwaita => Container(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFA2B2B2E) : const Color(0xFAFFFFFF),
          borderRadius: BorderRadius.circular(18.0),
          border: Border.all(
            color: dark ? const Color(0x24FFFFFF) : const Color(0x1C000000),
            width: 1.0,
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: const Color(0xFF000000).withValues(
                alpha: dark ? 0.36 : 0.14,
              ),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: child,
      ),
      KitOverlayChromeSkin.cosmic => Container(
        decoration: BoxDecoration(
          color: dark ? const Color(0xF523252C) : const Color(0xF7F2F4F8),
          borderRadius: BorderRadius.circular(14.0),
          border: Border.all(
            color: dark ? const Color(0x2BFFFFFF) : const Color(0x1E000000),
            width: 1.0,
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: const Color(0xFF000000).withValues(
                alpha: dark ? 0.32 : 0.14,
              ),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: child,
      ),
      KitOverlayChromeSkin.fluent => KitGlass(
        material: kitMaterialOf(context, KitTier.popover),
        radius: 8.0,
        surfaceMode: KitSurfaceMode.blur,
        convexityOverride: 0.0,
        fill: dark ? const Color(0xDC292929) : const Color(0xEAF9F9F9),
        child: child,
      ),
      KitOverlayChromeSkin.breeze => KitGlass(
        material: kitMaterialOf(context, KitTier.popover),
        radius: 6.0,
        surfaceMode: KitSurfaceMode.blur,
        convexityOverride: 0.0,
        fill: theme.colors.panelBackground.withValues(
          alpha: dark ? 0.90 : 0.94,
        ),
        child: child,
      ),
      KitOverlayChromeSkin.frosted => KitGlass(
        material: kitMaterialOf(context, KitTier.popover),
        radius: 16.0,
        surfaceMode: KitSurfaceMode.blur,
        convexityOverride: 0.0,
        child: child,
      ),
    };
  }
}
