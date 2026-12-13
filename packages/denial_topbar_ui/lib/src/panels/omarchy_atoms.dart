import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_palette.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/shell_action_envelope.dart';
import 'package:flutter/widgets.dart';

import '../surface/shell_cc_tile_atom.dart' show pushShellSubpageFromTile;

/// Authentic Omarchy 0px-radius monospace `PopupCard` header modeled after
/// `shell/Ui/PanelHero.qml` & `PanelActionButton.qml`: displays the Omarchy
/// wordmark, active color theme badge, and 1px-bordered quick action buttons.
class OmarchyHeaderAtom extends StatelessWidget {
  const OmarchyHeaderAtom({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;
    final activePalette =
        kitPaletteOverride.palette ?? style.look.palette ?? KitPalette.tokyoNight;

    return Container(
      padding: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: theme.colors.hairline.withValues(alpha: 0.65),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 8,
            height: 8,
            color: accent,
          ),
          const SizedBox(width: 8),
          Text(
            'OMARCHY',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: ink,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              border: Border.all(
                color: accent.withValues(alpha: 0.55),
                width: 1,
              ),
            ),
            child: Text(
              activePalette.label.toUpperCase(),
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
                color: accent,
              ),
            ),
          ),
          const Spacer(),
          _OmarchySquareAction(
            icon: KitIcons.gear,
            onTap: () => unawaited(
              shellActions.dispatch(
                const ShellActionEnvelope(
                  id: 'dialog.open',
                  params: <String, Object?>{'kind': 'settings'},
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          _OmarchySquareAction(
            icon: KitIcons.power,
            onTap: () => pushShellSubpageFromTile(context, 'power'),
          ),
        ],
      ),
    );
  }
}

class _OmarchySquareAction extends StatefulWidget {
  const _OmarchySquareAction({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  State<_OmarchySquareAction> createState() => _OmarchySquareActionState();
}

class _OmarchySquareActionState extends State<_OmarchySquareAction> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final ink = theme.colors.textPrimary;
    final fillAlpha = _pressed ? 0.22 : (_hovered ? 0.08 : 0.04);
    final borderAlpha = _hovered ? 0.55 : 0.32;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: ink.withValues(alpha: fillAlpha),
            border: Border.all(
              color: ink.withValues(alpha: borderAlpha),
              width: 1,
            ),
          ),
          alignment: Alignment.center,
          child: Icon(widget.icon, size: 13.5, color: ink),
        ),
      ),
    );
  }
}

/// Compact 1-click official Omarchy theme switcher (`Tokyo Night`, `Catppuccin`,
/// `Gruvbox`, `Everforest`, `Nord`, `Kanagawa`, `Rosé Pine`, `Matte Black`,
/// `Jade Horse`, `Solitude`) modeled after `omarchy-menu -> Style -> Theme`.
class OmarchyThemeStripAtom extends StatelessWidget {
  const OmarchyThemeStripAtom({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = style.dark(theme);
    final zh = kitIsChinese(context);
    final activeId =
        kitPaletteOverride.value ?? style.look.palette?.id ?? 'tokyo-night';

    return ValueListenableBuilder<String?>(
      valueListenable: kitPaletteOverride,
      builder: (context, overrideId, _) {
        final effectiveId = overrideId ?? activeId;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  zh ? 'THEME // 配色方案' : 'THEME // PALETTE',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                    color: theme.colors.textSecondary,
                  ),
                ),
                const Spacer(),
                if (overrideId != null)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => kitPaletteOverride.set(null),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Text(
                        zh ? '[重置]' : '[RESET]',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: style.accent(theme),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 5,
              runSpacing: 5,
              children: <Widget>[
                for (final palette in KitPalette.omarchyOfficial)
                  _OmarchyThemeChip(
                    palette: palette,
                    dark: dark,
                    selected: effectiveId == palette.id,
                    onTap: () => kitPaletteOverride.set(palette.id),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _OmarchyThemeChip extends StatefulWidget {
  const _OmarchyThemeChip({
    required this.palette,
    required this.dark,
    required this.selected,
    required this.onTap,
  });

  final KitPalette palette;
  final bool dark;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_OmarchyThemeChip> createState() => _OmarchyThemeChipState();
}

class _OmarchyThemeChipState extends State<_OmarchyThemeChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tones = widget.palette.of(dark: widget.dark);
    final bg = Color(0xFF000000 | tones.surface);
    final fg = Color(0xFF000000 | tones.text);
    final accent = Color(0xFF000000 | tones.accent);
    final border = widget.selected
        ? accent
        : fg.withValues(alpha: _hovered ? 0.50 : 0.22);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(
              color: border,
              width: widget.selected ? 2 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(width: 7, height: 7, color: accent),
              const SizedBox(width: 5),
              Text(
                widget.palette.label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight:
                      widget.selected ? FontWeight.w700 : FontWeight.w500,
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

/// Reusable Appearance Settings section for 1-click official color theme
/// switching (Tokyo Night, Catppuccin, Gruvbox, Everforest, Nord, Kanagawa,
/// Rosé Pine, Matte Black, Jade Horse, Solitude) across any active persona.
class ShellPaletteQuickPickerCard extends StatelessWidget {
  const ShellPaletteQuickPickerCard({super.key});

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = style.dark(theme);

    return ValueListenableBuilder<String?>(
      valueListenable: kitPaletteOverride,
      builder: (context, overrideId, _) {
        return KitSettingsSection(
          title: zh ? '官方配色主题快选' : 'Official Color Theme Quick-Pick',
          note: zh
              ? '一键热切 Omarchy 与社区经典配色方案，实时同步顶栏、面板、OSD 与窗口边框；选「跟随预设」恢复当前风格默认配色。'
              : 'Hot-switch curated Omarchy and community color themes across bar, panels, OSD, and window frames; choose Preset Default to follow the active look.',
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  KitSettingsChip(
                    label: zh ? '跟随预设' : 'Preset Default',
                    selected: overrideId == null,
                    onTap: () => kitPaletteOverride.set(null),
                  ),
                  for (final palette in KitPalette.omarchyOfficial)
                    () {
                      final tones = palette.of(dark: dark);
                      return KitSettingsChip(
                        label: palette.label,
                        selected: overrideId == palette.id,
                        swatches: <Color>[
                          Color(0xFF000000 | tones.background),
                          Color(0xFF000000 | tones.surface),
                          Color(0xFF000000 | tones.accent),
                        ],
                        onTap: () => kitPaletteOverride.set(palette.id),
                      );
                    }(),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
