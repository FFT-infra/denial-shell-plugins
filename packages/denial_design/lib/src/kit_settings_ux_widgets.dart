/// `DESIGN.md` interactive UX primitives for Denial Shell Settings:
/// - [KitKeycap]: Raycast-grade tactile keyboard shortcut glyph
/// - [KitProgressiveDrawer]: Progressive-disclosure collapsible card with badge
/// - [KitSettingsEmptyState]: First-class polished edge/empty state card
/// - [KitSettingsUndoBar]: Floating bottom 8-second Undo/Redo bar (`Ctrl+Z`)
/// - [KitSettingsCommandPaletteModal]: Centered floating `Ctrl+K` Intent & Search Palette
library;

import 'package:flutter/material.dart'
    show Icons, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../kit_controls.dart' show KitSwitch;
import '../kit_icons.dart';
import '../kit_l10n.dart';
import '../kit_motion.dart';
import '../kit_pressable.dart';
import '../kit_settings.dart';
import '../kit_settings_ui.dart';
import 'kit_settings_chrome.dart';

// -----------------------------------------------------------------------------
// 1. Tactile Keycap Badge (`KitKeycap`)
// -----------------------------------------------------------------------------

class KitKeycap extends StatelessWidget {
  const KitKeycap(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = KitSettingsThemePalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2),
      decoration: BoxDecoration(
        color: p.keycapBg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: p.hairlineStrong, width: 0.75),
      ),
      child: Text(
        label,
        style: kitSettingsChromeType(
          context,
          10,
          FontWeight.w600,
          p.textSecondary,
          letterSpacing: 0.2,
        ).copyWith(fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 2. Progressive Disclosure Drawer (`KitProgressiveDrawer`)
// -----------------------------------------------------------------------------

class KitProgressiveDrawer extends StatefulWidget {
  const KitProgressiveDrawer({
    required this.title,
    required this.children,
    this.subtitle,
    this.icon = Icons.tune_rounded,
    this.badgeText,
    this.initiallyExpanded = false,
    super.key,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final String? badgeText;
  final bool initiallyExpanded;
  final List<Widget> children;

  @override
  State<KitProgressiveDrawer> createState() => _KitProgressiveDrawerState();
}

class _KitProgressiveDrawerState extends State<KitProgressiveDrawer> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final p = KitSettingsThemePalette.of(context);
    final reduced = KitMotion.reduced(context);
    return Padding(
      padding: EdgeInsets.only(bottom: p.sectionGap),
      child: Container(
        decoration: BoxDecoration(
          color: p.cardBg,
          borderRadius: BorderRadius.circular(p.cardRadius),
          border: Border.all(color: p.hairline, width: 0.9),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Pressable(
              onTap: () => setState(() => _expanded = !_expanded),
              semanticLabel: widget.title,
              wash: true,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: p.cardPadding + 2,
                  vertical: p.rowVerticalPadding + 1,
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: p.cardElevatedBg,
                        borderRadius: BorderRadius.circular(p.controlRadius),
                        border: Border.all(color: p.hairline, width: 0.75),
                      ),
                      child: Icon(widget.icon, size: 14, color: p.textSecondary),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: kitSettingsChromeType(
                              context,
                              13,
                              FontWeight.w600,
                              p.textPrimary,
                            ),
                          ),
                          if (widget.subtitle != null &&
                              widget.subtitle!.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 1.5),
                            Text(
                              widget.subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: kitSettingsChromeType(
                                context,
                                11.5,
                                FontWeight.w400,
                                p.textTertiary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (widget.badgeText != null &&
                        widget.badgeText!.isNotEmpty) ...<Widget>[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: p.accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          widget.badgeText!,
                          style: kitSettingsChromeType(
                            context,
                            10.5,
                            FontWeight.w600,
                            p.accent,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 6),
                    AnimatedRotation(
                      turns: _expanded ? 0.5 : 0.0,
                      duration: reduced
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: p.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedCrossFade(
              firstChild: const SizedBox.shrink(),
              secondChild: KitSettingsEmbeddedScope(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: p.hairline, width: 0.8),
                    ),
                  ),
                  padding: EdgeInsets.fromLTRB(
                    p.cardPadding,
                    p.cardPadding,
                    p.cardPadding,
                    4,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: widget.children,
                  ),
                ),
              ),
              crossFadeState: _expanded
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              duration: reduced
                  ? Duration.zero
                  : const Duration(milliseconds: 190),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 3. First-Class Edge / Empty State Card (`KitSettingsEmptyState`)
// -----------------------------------------------------------------------------

class KitSettingsEmptyState extends StatelessWidget {
  const KitSettingsEmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.primaryLabel,
    this.onPrimaryTap,
    this.secondaryLabel,
    this.onSecondaryTap,
    this.suggestions = const <({String label, VoidCallback onTap})>[],
    super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? primaryLabel;
  final VoidCallback? onPrimaryTap;
  final String? secondaryLabel;
  final VoidCallback? onSecondaryTap;
  final List<({String label, VoidCallback onTap})> suggestions;

  @override
  Widget build(BuildContext context) {
    final p = KitSettingsThemePalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
      decoration: BoxDecoration(
        color: p.cardBg,
        borderRadius: BorderRadius.circular(p.cardRadius),
        border: Border.all(color: p.hairline, width: 0.9),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: p.cardElevatedBg,
              shape: BoxShape.circle,
              border: Border.all(color: p.hairlineStrong, width: 0.8),
            ),
            child: Icon(icon, size: 19, color: p.textSecondary),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: kitSettingsChromeType(
              context,
              13.5,
              FontWeight.w600,
              p.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              subtitle,
              textAlign: TextAlign.center,
              style: kitSettingsChromeType(
                context,
                12,
                FontWeight.w400,
                p.textSecondary,
              ),
            ),
          ),
          if (primaryLabel != null && onPrimaryTap != null) ...<Widget>[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: <Widget>[
                KitSettingsButton(
                  label: primaryLabel!,
                  primary: true,
                  onTap: onPrimaryTap,
                ),
                if (secondaryLabel != null && onSecondaryTap != null)
                  KitSettingsButton(
                    label: secondaryLabel!,
                    onTap: onSecondaryTap,
                  ),
              ],
            ),
          ],
          if (suggestions.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: <Widget>[
                for (final s in suggestions)
                  Pressable(
                    onTap: s.onTap,
                    wash: true,
                    shape: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: p.cardElevatedBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: p.hairline, width: 0.75),
                      ),
                      child: Text(
                        s.label,
                        style: kitSettingsChromeType(
                          context,
                          11.5,
                          FontWeight.w500,
                          p.textSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 4. Floating Bottom Undo Bar (`KitSettingsUndoBar`)
// -----------------------------------------------------------------------------

class KitSettingsUndoBar extends StatefulWidget {
  const KitSettingsUndoBar({super.key});

  @override
  State<KitSettingsUndoBar> createState() => _KitSettingsUndoBarState();
}

class _KitSettingsUndoBarState extends State<KitSettingsUndoBar> {
  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    kitSettingsUndo.addListener(_onChanged);
  }

  @override
  void dispose() {
    kitSettingsUndo.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final action = kitSettingsUndo.bannerAction;
    if (action == null) return const SizedBox.shrink();
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final wasUndo = kitSettingsUndo.bannerWasUndo;
    final label = action.displayLabel(chinese: zh);

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 460),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: p.overlayBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.hairlineStrong, width: 1.0),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                wasUndo ? Icons.redo_rounded : Icons.check_circle_outline_rounded,
                size: 15,
                color: p.accent,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  wasUndo
                      ? (zh ? '已撤销：$label' : 'Undid: $label')
                      : label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: kitSettingsChromeType(
                    context,
                    12.5,
                    FontWeight.w500,
                    p.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Pressable(
                onTap: () => wasUndo
                    ? kitSettingsUndo.redo()
                    : kitSettingsUndo.undo(),
                wash: true,
                shape: BorderRadius.circular(p.controlRadius),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(p.controlRadius),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        wasUndo ? (zh ? '重做' : 'Redo') : (zh ? '撤销' : 'Undo'),
                        style: kitSettingsChromeType(
                          context,
                          12,
                          FontWeight.w600,
                          p.accent,
                        ),
                      ),
                      const SizedBox(width: 5),
                      KitKeycap(wasUndo ? 'Ctrl+Shift+Z' : 'Ctrl+Z'),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Pressable(
                onTap: kitSettingsUndo.dismissBanner,
                semanticLabel: zh ? '关闭提示' : 'Dismiss',
                shape: BorderRadius.circular(6),
                wash: true,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(Icons.close_rounded, size: 14, color: p.textTertiary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 5. Centered Floating `Ctrl+K` Intent & Search Palette
// -----------------------------------------------------------------------------

enum _PaletteRowKind { intent, toggle, setting }

class _PaletteRow {
  const _PaletteRow({
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onActivate,
    this.badge,
    this.toggleValue,
  });

  final _PaletteRowKind kind;
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onActivate;
  final String? badge;
  final bool? toggleValue;
}

class KitSettingsCommandPaletteModal extends StatefulWidget {
  const KitSettingsCommandPaletteModal({
    required this.pages,
    required this.titleOf,
    required this.onSelectPage,
    required this.onDismiss,
    super.key,
  });

  final List<KitSettingsPage> pages;
  final String Function(BuildContext, KitSettingsPage) titleOf;
  final void Function(String pageId, {String? tabId, String? focusId})
  onSelectPage;
  final VoidCallback onDismiss;

  @override
  State<KitSettingsCommandPaletteModal> createState() =>
      _KitSettingsCommandPaletteModalState();
}

class _KitSettingsCommandPaletteModalState
    extends State<KitSettingsCommandPaletteModal> {
  final TextEditingController _ctrl = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_onQueryChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _inputFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _ctrl
      ..removeListener(_onQueryChanged)
      ..dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _onQueryChanged() {
    if (mounted) setState(() => _selectedIndex = 0);
  }

  List<_PaletteRow> _buildRows(BuildContext context, bool zh) {
    final query = _ctrl.text.trim();
    final pageById = <String, KitSettingsPage>{
      for (final p in widget.pages) p.id: p,
    };
    final rows = <_PaletteRow>[];

    // 1. Natural-language Intents
    final intentHits = kitSettingsIntents.match(query, chinese: zh, limit: 5);
    for (final hit in intentHits) {
      final intent = hit.intent;
      rows.add(
        _PaletteRow(
          kind: _PaletteRowKind.intent,
          title: intent.displayTitle(chinese: zh),
          subtitle: intent.displaySubtitle(chinese: zh),
          icon: kitIconForName(intent.iconName, fallback: Icons.auto_awesome_rounded),
          badge: zh ? '意图动作' : 'Intent',
          onActivate: () {
            intent.onExecute();
            widget.onDismiss();
          },
        ),
      );
    }

    // 2. Live Inline Toggles (toggle without leaving palette)
    if (query.isNotEmpty) {
      final toggleHits = kitSettingsToggles.search(query, limit: 4);
      for (final t in toggleHits) {
        final cur = t.read();
        rows.add(
          _PaletteRow(
            kind: _PaletteRowKind.toggle,
            title: zh && t.zhLabel.isNotEmpty ? t.zhLabel : t.label,
            subtitle: zh ? '回车直接切换开关' : 'Press Enter to toggle inline',
            icon: Icons.toggle_on_rounded,
            toggleValue: cur,
            onActivate: () {
              t.write(!cur);
              kitSettingSchema.notifyValuesChanged();
              setState(() {});
            },
          ),
        );
      }
    }

    // 3. Real Schema Settings (full-text search)
    if (query.isNotEmpty) {
      final schemaHits = kitSettingSchema.search(query, chinese: zh, maxResults: 8);
      for (final hit in schemaHits) {
        final targetPage = pageById[hit.pageId];
        final pageTitle = targetPage != null
            ? widget.titleOf(context, targetPage)
            : hit.pageId;
        final sec = hit.item.displaySection(chinese: zh);
        rows.add(
          _PaletteRow(
            kind: _PaletteRowKind.setting,
            title: hit.item.displayLabel(chinese: zh),
            subtitle: sec.isNotEmpty ? '$pageTitle / $sec' : pageTitle,
            icon: targetPage?.icon ?? Icons.tune_rounded,
            badge: zh ? '跳转设置' : 'Setting',
            onActivate: () {
              widget.onSelectPage(
                hit.pageId,
                tabId: hit.item.tabId,
                focusId: hit.item.focusId,
              );
              widget.onDismiss();
            },
          ),
        );
      }
    }

    return rows;
  }

  KeyEventResult _handleKey(KeyEvent event, List<_PaletteRow> rows) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      widget.onDismiss();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown && rows.isNotEmpty) {
      setState(() => _selectedIndex = (_selectedIndex + 1) % rows.length);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp && rows.isNotEmpty) {
      setState(
        () => _selectedIndex = (_selectedIndex - 1 + rows.length) % rows.length,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter && rows.isNotEmpty) {
      final idx = _selectedIndex.clamp(0, rows.length - 1);
      rows[idx].onActivate();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final rows = _buildRows(context, zh);
    final activeIdx = rows.isEmpty ? -1 : _selectedIndex.clamp(0, rows.length - 1);

    return Focus(
      onKeyEvent: (_, e) => _handleKey(e, rows),
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onDismiss,
              child: Container(
                color: const Color(0x66000000),
              ),
            ),
          ),
          Align(
            alignment: const Alignment(0, -0.35),
            child: Container(
              width: 540,
              constraints: const BoxConstraints(maxHeight: 420),
              margin: const EdgeInsets.symmetric(horizontal: 24),
              decoration: BoxDecoration(
                color: p.overlayBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: p.hairlineStrong, width: 1.0),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  // Search & Intent Input Row
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.search_rounded, size: 18, color: p.accent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Material(
                            type: MaterialType.transparency,
                            child: TextField(
                              controller: _ctrl,
                              focusNode: _inputFocus,
                              maxLines: 1,
                              style: kitSettingsChromeType(
                                context,
                                14,
                                FontWeight.w400,
                                p.textPrimary,
                              ),
                              cursorColor: p.accent,
                              decoration: InputDecoration(
                                isDense: true,
                                isCollapsed: true,
                                border: InputBorder.none,
                                hintText: zh
                                    ? '输入意图或设置名，例如「太亮了」「省电」「Linear」「时钟」…'
                                    : 'Type an intent or setting, e.g. "too bright", "battery", "linear", "clock"...',
                                hintStyle: kitSettingsChromeType(
                                  context,
                                  13.5,
                                  FontWeight.w400,
                                  p.textTertiary,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (_ctrl.text.isNotEmpty)
                          Pressable(
                            onTap: _ctrl.clear,
                            wash: true,
                            shape: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.close_rounded,
                                size: 15,
                                color: p.textTertiary,
                              ),
                            ),
                          ),
                        const SizedBox(width: 6),
                        const KitKeycap('Esc'),
                      ],
                    ),
                  ),
                  Container(height: 1, color: p.hairline),
                  if (rows.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: KitSettingsEmptyState(
                        icon: Icons.search_off_rounded,
                        title: zh
                            ? '没有找到「${_ctrl.text.trim()}」'
                            : 'No matches for "${_ctrl.text.trim()}"',
                        subtitle: zh
                            ? '试试直接描述你想做的事，比如「护眼」「省电」「备份」或「换风格」。'
                            : 'Try describing what you want to do, like "eye strain", "battery", or "backup".',
                        primaryLabel: zh ? '清除搜索' : 'Clear Query',
                        onPrimaryTap: _ctrl.clear,
                        suggestions: <({String label, VoidCallback onTap})>[
                          (
                            label: zh ? '太亮了 / 护眼' : 'Too bright',
                            onTap: () => _ctrl.text = zh ? '护眼' : 'bright',
                          ),
                          (
                            label: zh ? '省电优化' : 'Battery saver',
                            onTap: () => _ctrl.text = zh ? '省电' : 'battery',
                          ),
                          (
                            label: zh ? 'Linear 风格' : 'Linear style',
                            onTap: () => _ctrl.text = 'Linear',
                          ),
                        ],
                      ),
                    )
                  else
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            for (var i = 0; i < rows.length; i++)
                              _buildResultRow(
                                context,
                                row: rows[i],
                                selected: i == activeIdx,
                                p: p,
                                onHover: () {
                                  if (_selectedIndex != i) {
                                    setState(() => _selectedIndex = i);
                                  }
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  Container(height: 1, color: p.hairline),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Row(
                      children: <Widget>[
                        const KitKeycap('↑↓'),
                        const SizedBox(width: 5),
                        Text(
                          zh ? '移动' : 'Navigate',
                          style: kitSettingsChromeType(
                            context,
                            11,
                            FontWeight.w400,
                            p.textTertiary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const KitKeycap('↵'),
                        const SizedBox(width: 5),
                        Text(
                          zh ? '执行 / 跳转' : 'Run / Jump',
                          style: kitSettingsChromeType(
                            context,
                            11,
                            FontWeight.w400,
                            p.textTertiary,
                          ),
                        ),
                        const Spacer(),
                        const KitKeycap('Ctrl+Z'),
                        const SizedBox(width: 5),
                        Text(
                          zh ? '撤销操作' : 'Undo',
                          style: kitSettingsChromeType(
                            context,
                            11,
                            FontWeight.w400,
                            p.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultRow(
    BuildContext context, {
    required _PaletteRow row,
    required bool selected,
    required KitSettingsThemePalette p,
    required VoidCallback onHover,
  }) {
    return MouseRegion(
      onEnter: (_) => onHover(),
      child: Pressable(
        onTap: row.onActivate,
        shape: BorderRadius.circular(8),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 1.5),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? p.cardElevatedBg : null,
            borderRadius: BorderRadius.circular(8),
            border: selected
                ? Border.all(color: p.accent.withValues(alpha: 0.45), width: 0.85)
                : null,
          ),
          child: Row(
            children: <Widget>[
              Icon(
                row.icon,
                size: 16,
                color: selected ? p.accent : p.textSecondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      row.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: kitSettingsChromeType(
                        context,
                        13,
                        selected ? FontWeight.w600 : FontWeight.w500,
                        p.textPrimary,
                      ),
                    ),
                    if (row.subtitle.isNotEmpty)
                      Text(
                        row.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: kitSettingsChromeType(
                          context,
                          11.5,
                          FontWeight.w400,
                          p.textTertiary,
                        ),
                      ),
                  ],
                ),
              ),
              if (row.toggleValue != null)
                KitSwitch(
                  value: row.toggleValue!,
                  onChanged: (_) => row.onActivate(),
                )
              else if (row.badge != null) ...<Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: p.keycapBg,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    row.badge!,
                    style: kitSettingsChromeType(
                      context,
                      10,
                      FontWeight.w500,
                      p.textSecondary,
                    ),
                  ),
                ),
                if (selected) ...<Widget>[
                  const SizedBox(width: 6),
                  const KitKeycap('↵'),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
