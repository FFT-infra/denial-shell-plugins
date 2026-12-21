/// `DESIGN.md` interactive UX primitives for Denial Shell Settings:
/// - [KitKeycap]: Raycast-grade tactile keyboard shortcut glyph
/// - [KitProgressiveDrawer]: Progressive-disclosure collapsible card with badge
/// - [KitSettingsEmptyState]: First-class polished edge/empty state card
/// - [KitSettingsUndoBar]: Floating bottom 8-second Undo/Redo bar (`Ctrl+Z`)
/// - [KitSettingsCommandPaletteModal]: Centered floating `Ctrl+K` Intent & Search Palette
library;

import 'package:denial_flutter_sdk/input.dart' show KeyboardOnTap;
import 'package:flutter/gestures.dart' show TapDragUpDetails;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../kit_controls.dart' show KitSwitch;
import '../kit_icons.dart';
import '../kit_l10n.dart';
import '../kit_motion.dart';
import '../kit_pressable.dart';
import '../kit_settings.dart';
import '../kit_settings_order.dart' show kitSearchSettingsItems;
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
    this.revealAnchorIds = const <String>[],
    this.routePageId,
    this.routeTabId,
    super.key,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final String? badgeText;
  final bool initiallyExpanded;

  /// Anchors inside this drawer. A deep link (`Ctrl+K`, search hit, canvas
  /// hotspot) that targets one of them opens the drawer so the row it points
  /// at is actually reachable.
  final List<String> revealAnchorIds;

  /// When set together with [routeTabId], opening the page on this sub-tab
  /// (or switching to it) expands this drawer and scrolls it into view, so a
  /// `settings <page> <tab>` deep link lands on the section it names instead
  /// of the top of the page.
  final String? routePageId;
  final String? routeTabId;

  final List<Widget> children;

  @override
  State<KitProgressiveDrawer> createState() => _KitProgressiveDrawerState();
}

class _KitProgressiveDrawerState extends State<KitProgressiveDrawer> {
  late bool _expanded = widget.initiallyExpanded;
  int _lastRevealNonce = -1;

  @override
  void initState() {
    super.initState();
    kitSettingsRoute.addListener(_onRouteChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onRouteChanged());
  }

  @override
  void didUpdateWidget(KitProgressiveDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Hub pages pick their expanded drawer from the active sub-tab, which a
    // deep link can change after this drawer was already built collapsed.
    if (widget.initiallyExpanded && !oldWidget.initiallyExpanded) {
      if (!_expanded) _expanded = true;
      _scrollSelfIntoView();
    }
  }

  @override
  void dispose() {
    kitSettingsRoute.removeListener(_onRouteChanged);
    super.dispose();
  }

  /// Brings this drawer's header to the top of the page after it opens for a
  /// deep link or sub-tab switch. Without this the drawer expands below the
  /// fold and the user still sees the top of the page.
  void _scrollSelfIntoView() {
    if (!mounted) return;
    void scroll() {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        duration: KitMotion.reduced(context)
            ? Duration.zero
            : const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: 0.0,
      );
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => scroll());
    // The body is still cross-fading open on that frame, so the scrollable is
    // shorter than its final extent and cannot reach this header yet. Scroll
    // once more after the reveal settles.
    if (!KitMotion.reduced(context)) {
      Future<void>.delayed(const Duration(milliseconds: 260), scroll);
    }
  }

  void _onRouteChanged() {
    if (!mounted) return;
    final route = kitSettingsRoute.value;
    if (route == null || route.nonce == _lastRevealNonce) return;
    // A sub-tab deep link names the drawer directly even when it carries no
    // anchor (e.g. `settings bar layout`).
    final tabMatch =
        widget.routePageId != null &&
        widget.routeTabId != null &&
        route.pageId == widget.routePageId &&
        route.tabId == widget.routeTabId;
    final anchorMatch =
        widget.revealAnchorIds.isNotEmpty &&
        route.focusId != null &&
        widget.revealAnchorIds.contains(route.focusId);
    if (!tabMatch && !anchorMatch) return;
    _lastRevealNonce = route.nonce;
    if (_expanded) {
      if (tabMatch) _scrollSelfIntoView();
      return;
    }
    // The route can be published from inside a build; expanding a frame later
    // keeps that path legal while still landing before the anchor scrolls.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _expanded) return;
      setState(() => _expanded = true);
      if (tabMatch) _scrollSelfIntoView();
    });
  }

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
    extends State<KitSettingsCommandPaletteModal>
    implements TextSelectionGestureDetectorBuilderDelegate {
  final TextEditingController _ctrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  @override
  final GlobalKey<EditableTextState> editableTextKey =
      GlobalKey<EditableTextState>();
  @override
  bool get forcePressEnabled => false;
  @override
  bool get selectionEnabled => true;
  late final _PaletteFieldGestures _fieldGestures = _PaletteFieldGestures(
    delegate: this,
  );
  late final FocusNode _inputFocus = FocusNode(
    debugLabel: 'settings-command-palette-input',
    onKeyEvent: (_, event) => _handleKey(event, _latestRows),
  );
  int _selectedIndex = 0;
  List<_PaletteRow> _latestRows = const <_PaletteRow>[];
  final Map<int, GlobalKey> _rowKeys = <int, GlobalKey>{};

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
    _scrollCtrl.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _onQueryChanged() {
    if (mounted) setState(() => _selectedIndex = 0);
  }

  void _setQuery(String next) {
    _ctrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    _inputFocus.requestFocus();
  }

  void _scrollSelectedIntoView() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _rowKeys[_selectedIndex]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: const Duration(milliseconds: 90),
        );
      }
    });
  }

  void _activateSelected(List<_PaletteRow> rows) {
    if (rows.isEmpty) return;
    final idx = _selectedIndex.clamp(0, rows.length - 1);
    rows[idx].onActivate();
  }

  List<_PaletteRow> _buildRows(BuildContext context, bool zh) {
    final query = _ctrl.text.trim();
    final pageById = <String, KitSettingsPage>{
      for (final p in widget.pages) p.id: p,
    };
    final rows = <_PaletteRow>[];
    // One row per destination: the schema and the per-page search metadata
    // describe some of the same controls, and a palette that lists the same
    // setting twice looks broken.
    final seenTargets = <String>{};

    // 1. Natural-language Intents
    final seenActionTitles = <String>{};
    final intentHits = kitSettingsIntents.match(query, chinese: zh, limit: 6);
    for (final hit in intentHits) {
      final intent = hit.intent;
      final title = intent.displayTitle(chinese: zh);
      seenActionTitles.add(title.toLowerCase());
      rows.add(
        _PaletteRow(
          kind: _PaletteRowKind.intent,
          title: title,
          subtitle: intent.displaySubtitle(chinese: zh),
          icon: kitIconForName(
            intent.iconName,
            fallback: Icons.auto_awesome_rounded,
          ),
          badge: zh ? '意图动作' : 'Intent',
          onActivate: () {
            intent.onExecute();
            widget.onDismiss();
          },
        ),
      );
    }

    // 1b. Registered Quick Commands (e.g. dark/light mode, night light, presets)
    final cmdHits = kitMatchSettingsCommands(
      kitSettingsCommands.all,
      query,
      limit: 5,
      includeFeaturedWhenEmpty: query.isEmpty,
    );
    for (final hit in cmdHits) {
      final cmd = hit.command;
      final title = cmd.displayLabel(chinese: zh);
      if (!seenActionTitles.add(title.toLowerCase())) continue;
      rows.add(
        _PaletteRow(
          kind: _PaletteRowKind.intent,
          title: title,
          subtitle: cmd.displaySubtitle(chinese: zh),
          icon: kitIconForName(cmd.iconName, fallback: Icons.bolt_rounded),
          badge: zh ? '快捷指令' : 'Action',
          onActivate: () {
            cmd.onExecute?.call();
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
              _inputFocus.requestFocus();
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
        if (targetPage == null) continue;
        final targetKey =
            '${hit.pageId}:${hit.item.focusId ?? hit.item.tabId ?? hit.item.label}';
        if (!seenTargets.add(targetKey)) continue;
        final pageTitle = widget.titleOf(context, targetPage);
        final sec = hit.item.displaySection(chinese: zh);
        rows.add(
          _PaletteRow(
            kind: _PaletteRowKind.setting,
            title: hit.item.displayLabel(chinese: zh),
            subtitle: sec.isNotEmpty ? '$pageTitle / $sec' : pageTitle,
            icon: targetPage.icon,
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

      // 4. Declarative per-page search metadata (the same entries the sidebar
      // search lists). Without this the palette cannot find whole sections
      // that are hand-built rather than schema-backed, e.g. dock zones.
      final pageHits = kitSearchSettingsItems<KitSettingsPage>(
        widget.pages,
        query,
        idOf: (p) => p.id,
        titleOf: (p) => widget.titleOf(context, p),
        searchItemsOf: (p) => p.searchItems,
        limit: 8,
      );
      for (final hit in pageHits) {
        final targetPage = pageById[hit.pageId];
        if (targetPage == null) continue;
        final targetKey =
            '${hit.pageId}:${hit.item.focusId ?? hit.item.tabId ?? hit.item.label}';
        if (!seenTargets.add(targetKey)) continue;
        final pageTitle = widget.titleOf(context, targetPage);
        final sec = hit.item.displaySection(chinese: zh);
        rows.add(
          _PaletteRow(
            kind: _PaletteRowKind.setting,
            title: hit.item.displayLabel(chinese: zh),
            subtitle: sec.isNotEmpty ? '$pageTitle / $sec' : pageTitle,
            icon: targetPage.icon,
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
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    // Never steal Enter/Arrows/Esc from an active IME composing session.
    final composing = _ctrl.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      widget.onDismiss();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown && rows.isNotEmpty) {
      setState(() => _selectedIndex = (_selectedIndex + 1) % rows.length);
      _scrollSelectedIntoView();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp && rows.isNotEmpty) {
      setState(
        () => _selectedIndex = (_selectedIndex - 1 + rows.length) % rows.length,
      );
      _scrollSelectedIntoView();
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter) &&
        rows.isNotEmpty) {
      _activateSelected(rows);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final rows = _buildRows(context, zh);
    _latestRows = rows;
    final activeIdx = rows.isEmpty ? -1 : _selectedIndex.clamp(0, rows.length - 1);

    return Stack(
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
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: (_, event) => _handleKey(event, _latestRows),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _inputFocus.requestFocus(),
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
                          child: DefaultTextEditingShortcuts(
                            child: MouseRegion(
                              cursor: SystemMouseCursors.text,
                              child: KeyboardOnTap(
                                focusNode: _inputFocus,
                                child: _fieldGestures.buildGestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  child: Stack(
                                    alignment: Alignment.centerLeft,
                                    children: <Widget>[
                                      if (_ctrl.text.isEmpty)
                                        IgnorePointer(
                                          child: Text(
                                            zh
                                                ? '输入意图或设置名，例如「太亮了」「省电」「废纸篓」「语言」...'
                                                : 'Type an intent or setting, e.g. "too bright", "battery", "trash", "language"...',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: kitSettingsChromeType(
                                              context,
                                              13.5,
                                              FontWeight.w400,
                                              p.textTertiary,
                                            ),
                                          ),
                                        ),
                                      EditableText(
                                        key: editableTextKey,
                                        controller: _ctrl,
                                        focusNode: _inputFocus,
                                        autofocus: true,
                                        maxLines: 1,
                                        keyboardType: TextInputType.text,
                                        textInputAction: TextInputAction.go,
                                        autocorrect: false,
                                        enableSuggestions: false,
                                        rendererIgnoresPointer: true,
                                        onEditingComplete: () {},
                                        onSubmitted: (_) =>
                                            _activateSelected(rows),
                                        onTapOutside: (_) {},
                                        style: kitSettingsChromeType(
                                          context,
                                          14,
                                          FontWeight.w400,
                                          p.textPrimary,
                                        ),
                                        cursorColor: p.accent,
                                        backgroundCursorColor: p.textTertiary,
                                        selectionColor: p.accent.withValues(
                                          alpha: 0.28,
                                        ),
                                      ),
                                    ],
                                  ),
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
                            onTap: () => _setQuery(zh ? '护眼' : 'bright'),
                          ),
                          (
                            label: zh ? '省电优化' : 'Battery saver',
                            onTap: () => _setQuery(zh ? '省电' : 'battery'),
                          ),
                          (
                            label: zh ? 'Linear 风格' : 'Linear style',
                            onTap: () => _setQuery('Linear'),
                          ),
                        ],
                      ),
                    )
                  else
                    Flexible(
                      child: SingleChildScrollView(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            for (var i = 0; i < rows.length; i++)
                              KeyedSubtree(
                                key: _rowKeys.putIfAbsent(i, GlobalKey.new),
                                child: _buildResultRow(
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
            ),
          ),
        ],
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
                  compact: true,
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

class _PaletteFieldGestures extends TextSelectionGestureDetectorBuilder {
  _PaletteFieldGestures({required super.delegate});

  @override
  void onSingleTapUp(TapDragUpDetails details) {
    super.onSingleTapUp(details);
    editableText.requestKeyboard();
  }
}
