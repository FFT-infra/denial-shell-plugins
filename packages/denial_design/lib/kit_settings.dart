import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart'
    show Icons, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'kit_icons.dart';
import 'kit_l10n.dart';
import 'kit_layer.dart';
import 'kit_motion.dart';
import 'kit_pressable.dart';
import 'kit_settings_order.dart';
import 'kit_store.dart';
import 'kit_style.dart';

/// One page of the shell's settings window.
///
/// The plugins of the shell may not import one another, yet their settings
/// belong in one window. Each plugin registers its pages here; the window
/// lists whatever is registered, so with one plugin running it holds that
/// plugin's pages and nothing else.
@immutable
class KitSettingsPage {
  const KitSettingsPage({
    required this.id,
    required this.title,
    required this.icon,
    required this.builder,
    this.groupId,
    this.group,
    this.subtitle,
    this.keywords = const <String>[],
    this.order = 500,
    this.colour = const Color(0xff8e8e93),
    this.readable = true,
  });

  /// `plugin.page`, such as `bar.layout` or `dock.behavior`.
  final String id;

  /// Optional canonical sidebar group identifier (e.g. `bar`, `dock`, or a
  /// third-party plugin group id). Defaults to the prefix before `.` in [id].
  final String? groupId;

  /// The page's name in the shell's language.
  final String Function(BuildContext context) title;

  /// Optional sidebar section header for grouping related pages.
  final String Function(BuildContext context)? group;

  /// Optional short description shown below the page heading.
  final String Function(BuildContext context)? subtitle;

  /// Additional words matched by the sidebar search box.
  final List<String> keywords;

  /// Whether the search box may build the page out of sight to read what
  /// its rows say. A page that acts on the shell just by being built, such
  /// as one that previews a draft, turns this off and is found by its
  /// [keywords] alone.
  final bool readable;
  final IconData icon;

  /// The plate under the icon in the sidebar and page header.
  final Color colour;

  /// Where the page stands in the sidebar, lowest first.
  final int order;

  /// The page itself, filling the room beside the sidebar. It scrolls on its
  /// own when it is longer than the window.
  final WidgetBuilder builder;
}

/// Every settings page the running plugins offer, in sidebar order.
final KitSettingsPages kitSettingsPages = KitSettingsPages._();

class KitSettingsPages extends ChangeNotifier {
  KitSettingsPages._();

  final List<KitSettingsPage> _pages = <KitSettingsPage>[];

  List<KitSettingsPage> get pages =>
      kitOrderPages(_pages, orderOf: (page) => page.order);

  /// Adds [pages], replacing any registered under the same id. Safe to call
  /// again with the same pages.
  void register(Iterable<KitSettingsPage> pages) {
    if (kitMergePages(_pages, pages, idOf: (page) => page.id)) {
      notifyListeners();
    }
  }

  /// Registers a custom sidebar group label for [groupId] so third-party
  /// plugins can group pages cleanly without modifying `denial_shell_kit`.
  void registerGroup(String groupId, {required String label, int order = 500}) {
    kitSettingsGroups.register(groupId, label: label, order: order);
  }
}

/// The popup key of the shell's settings window. A host that must know
/// whether the window is open looks for it among the shell's popups.
const String kitSettingsKey = 'denial_shell.settings';

const double _settingsWidth = 920;
const double _settingsMinWidth = 680;
const double _settingsMinHeight = 480;
const double _sidebarWidth = 228;

/// The page an open settings window is asked to turn to.
final ValueNotifier<String?> _wanted = ValueNotifier<String?>(null);

/// Switches an already-open shell settings window to [pageId].
void openKitSettingsPage(String pageId) {
  _wanted.value = pageId;
}

/// Closes the active shell settings window if one is mounted and not already
/// dismissing. Returns whether a window was closed.
bool closeKitSettings() {
  final active = _activeSettingsWindow;
  if (active == null || active._closing) return false;
  active._closeWindow();
  return true;
}

/// Opens the shell's settings window at [page]: a page id, or a plugin's
/// name for that plugin's first page. An open window turns to the page.
void showKitSettings({required WidgetRef ref, String? page}) {
  _wanted.value = page;
  if (_activeSettingsWindow != null && !_activeSettingsWindow!._closing) {
    return;
  }
  final sceneWidth = MediaQuery.maybeSizeOf(ref.context)?.width ?? 1440.0;
  showKitDialog(
    ref: ref,
    width: math.max(_settingsWidth, sceneWidth - 32),
    radius: 24,
    keyName: kitSettingsKey,
    debugLabel: 'Desktop settings',
    builder: (context, close) => _KitSettingsWindow(
      onClose: close,
      maxWidth: MediaQuery.sizeOf(context).width - 48,
      maxHeight: MediaQuery.sizeOf(context).height - 80,
    ),
  );
}

_KitSettingsWindowState? _activeSettingsWindow;

class _KitSettingsWindow extends StatefulWidget {
  const _KitSettingsWindow({
    required this.onClose,
    required this.maxWidth,
    required this.maxHeight,
  });

  final VoidCallback onClose;
  final double maxWidth;
  final double maxHeight;

  @override
  State<_KitSettingsWindow> createState() => _KitSettingsWindowState();
}

class _KitSettingsWindowState extends State<_KitSettingsWindow> {
  String? _page = _wanted.value;
  final TextEditingController _search = TextEditingController();
  String _query = '';
  bool _closing = false;
  late double _winWidth = _readDim(
    'settingsWidth',
    _settingsWidth,
    min: _settingsMinWidth,
    max: math.max(_settingsMinWidth, widget.maxWidth),
  );
  late double _winHeight = _readDim(
    'settingsHeight',
    680.0,
    min: _settingsMinHeight,
    max: math.max(_settingsMinHeight, widget.maxHeight),
  );

  static double _readDim(
    String key,
    double fallback, {
    required double min,
    required double max,
  }) {
    final v = kitStore.read()[key];
    final raw = v is num && v.isFinite ? v.toDouble() : fallback;
    return raw.clamp(min, max).toDouble();
  }

  void _closeWindow() {
    _closing = true;
    widget.onClose();
  }

  void _resizeBy(double dx, double dy) {
    final maxW = math.max(_settingsMinWidth, widget.maxWidth);
    final maxH = math.max(_settingsMinHeight, widget.maxHeight);
    setState(() {
      _winWidth = (_winWidth + dx).clamp(_settingsMinWidth, maxW).toDouble();
      _winHeight = (_winHeight + dy).clamp(_settingsMinHeight, maxH).toDouble();
    });
  }

  void _persistSize() {
    kitStore.put('settingsWidth', _winWidth.roundToDouble());
    kitStore.put('settingsHeight', _winHeight.roundToDouble());
  }

  final Map<String, List<String>> _said = <String, List<String>>{};
  bool _reading = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _said.clear();
    _reading = _query.trim().isNotEmpty;
  }

  void _read(String id, List<String> lines) {
    _said[id] = lines;
    if (!mounted) return;
    final pages = kitSettingsPages.pages;
    if (pages.every((page) => !page.readable || _said.containsKey(page.id))) {
      setState(() => _reading = false);
    }
  }

  String? _found(BuildContext context, KitSettingsPage entry) {
    final terms = _query.trim().toLowerCase().split(RegExp(r'\s+'));
    if (terms.first.isEmpty) return null;
    if (terms.every(entry.title(context).toLowerCase().contains)) return null;
    for (final line in _said[entry.id] ?? const <String>[]) {
      final lower = line.toLowerCase();
      if (terms.any(lower.contains)) return line;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _activeSettingsWindow = this;
    _wanted.addListener(_turn);
    kitSettingsPages.addListener(_changed);
    kitSettingsGroups.addListener(_changed);
    _search.addListener(_searched);
  }

  @override
  void dispose() {
    if (identical(_activeSettingsWindow, this)) {
      _activeSettingsWindow = null;
    }
    _wanted.removeListener(_turn);
    kitSettingsPages.removeListener(_changed);
    kitSettingsGroups.removeListener(_changed);
    _search
      ..removeListener(_searched)
      ..dispose();
    super.dispose();
  }

  void _searched() {
    final next = _search.text;
    if (next == _query || !mounted) return;
    setState(() {
      _query = next;
      if (next.trim().isNotEmpty && _said.isEmpty) _reading = true;
    });
  }

  void _turn() {
    if (mounted) setState(() => _page = _wanted.value);
  }

  void _changed() {
    if (!mounted) return;
    setState(() {
      _said.clear();
      _reading = _query.trim().isNotEmpty;
    });
  }

  static TextStyle _type(
    BuildContext context,
    double size,
    FontWeight weight,
    Color colour, {
    double letterSpacing = 0,
  }) {
    final style = KitStyle.of(context);
    return TextStyle(
      fontFamily: style.fontFamily,
      package: style.fontFamily == null ? null : style.fontPackage,
      fontFamilyFallback: const <String>[
        'Source Han Sans CN',
        'Noto Sans CJK SC',
      ],
      fontSize: size * style.fontScale,
      fontWeight: style.weight(weight),
      height: 1.25,
      letterSpacing: letterSpacing,
      color: colour,
      decoration: TextDecoration.none,
    );
  }

  String _groupOf(BuildContext context, KitSettingsPage entry) {
    final explicit = entry.group?.call(context);
    if (explicit != null) return explicit;
    final gid = kitSettingsGroupId(entry.id, groupId: entry.groupId);
    return kitTr(context, kitSettingsGroups.labelFor(gid));
  }

  @override
  Widget build(BuildContext context) {
    final allPages = kitSettingsPages.pages;
    final width = _winWidth
        .clamp(_settingsMinWidth, math.max(_settingsMinWidth, widget.maxWidth))
        .toDouble();
    final height = _winHeight
        .clamp(
          _settingsMinHeight,
          math.max(_settingsMinHeight, widget.maxHeight),
        )
        .toDouble();
    if (allPages.isEmpty) {
      return SizedBox(width: width, height: math.min(160, height));
    }
    final filtered = kitFilterPages<KitSettingsPage>(
      allPages,
      _query,
      titleOf: (entry) => entry.title(context),
      groupOf: (entry) => _groupOf(context, entry),
      keywordsOf: (entry) => <String>[
        ...entry.keywords,
        if (entry.subtitle != null) entry.subtitle!(context),
        ...?_said[entry.id],
      ],
    );
    final ids = <String>[for (final page in allPages) page.id];
    final groupById = <String, String>{
      for (final p in allPages)
        p.id: kitSettingsGroupId(p.id, groupId: p.groupId),
    };
    final chosen =
        allPages[kitPageIndex(ids, _page, groupOf: (id) => groupById[id])];
    final index = filtered.indexOf(chosen);
    final page = index >= 0 || filtered.isEmpty ? chosen : filtered.first;
    final subtitle = page.subtitle?.call(context);

    final layerScale = KitLayerSpace.maybeOf(context)?.scale ?? 1.0;
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (_reading)
            Offstage(
              child: ExcludeFocus(
                child: TickerMode(
                  enabled: false,
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    minWidth: width - _sidebarWidth - 1,
                    maxWidth: width - _sidebarWidth - 1,
                    minHeight: 6000,
                    maxHeight: 6000,
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        for (final entry in allPages)
                          if (entry.readable && !_said.containsKey(entry.id))
                            _PageReader(
                              key: ValueKey<String>('read.${entry.id}'),
                              onRead: (lines) => _read(entry.id, lines),
                              child: entry.builder(context),
                            ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          _window(context, filtered, page, subtitle),
          Positioned(
            top: 48,
            bottom: 18,
            right: 0,
            width: 7,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeLeftRight,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragUpdate: (d) =>
                    _resizeBy(d.delta.dx / layerScale, 0),
                onHorizontalDragEnd: (_) => _persistSize(),
              ),
            ),
          ),
          Positioned(
            left: 18,
            right: 18,
            bottom: 0,
            height: 7,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeUpDown,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onVerticalDragUpdate: (d) =>
                    _resizeBy(0, d.delta.dy / layerScale),
                onVerticalDragEnd: (_) => _persistSize(),
              ),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            width: 18,
            height: 18,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeUpLeftDownRight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (d) => _resizeBy(
                  d.delta.dx / layerScale,
                  d.delta.dy / layerScale,
                ),
                onPanEnd: (_) => _persistSize(),
                child: Align(
                  alignment: Alignment.bottomRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 4, bottom: 4),
                    child: Icon(
                      Icons.drag_handle_rounded,
                      size: 11,
                      color: context.shellTheme.colors.textTertiary.withValues(
                        alpha: 0.55,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _window(
    BuildContext context,
    List<KitSettingsPage> filtered,
    KitSettingsPage page,
    String? subtitle,
  ) {
    final theme = context.shellTheme;
    final look = KitStyle.of(context);
    final colors = theme.colors;
    final dark = theme.brightness == Brightness.dark;
    final outerRadius = look.outer(theme, 20);
    return ClipRRect(
      borderRadius: BorderRadius.circular(outerRadius),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            width: _sidebarWidth,
            decoration: BoxDecoration(
              color: colors.textPrimary.withValues(alpha: dark ? 0.068 : 0.048),
              border: Border(
                right: BorderSide(
                  color: colors.hairline.withValues(alpha: dark ? 0.72 : 0.85),
                  width: 0.75,
                ),
              ),
            ),
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              KitWindowHandle(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 12, 10),
                  child: Text(
                    kitTr(context, 'Desktop Settings'),
                    style: _type(
                      context,
                      16.5,
                      FontWeight.w700,
                      colors.textPrimary,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: _SearchBar(
                  controller: _search,
                  hint: kitTr(context, 'Search settings'),
                  textStyle: _type(
                    context,
                    12.5,
                    FontWeight.w400,
                    colors.textPrimary,
                  ),
                  hintStyle: _type(
                    context,
                    12.5,
                    FontWeight.w400,
                    colors.textTertiary,
                  ),
                  onClear: () => _search.clear(),
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
                        child: Text(
                          kitTr(context, 'No matching settings'),
                          style: _type(
                            context,
                            12.5,
                            FontWeight.w400,
                            colors.textTertiary,
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            for (final (at, entry) in filtered.indexed) ...<Widget>[
                              if (at == 0 ||
                                  _groupOf(context, entry) !=
                                      _groupOf(context, filtered[at - 1]))
                                Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    16,
                                    at == 0 ? 4 : 14,
                                    12,
                                    5,
                                  ),
                                  child: Text(
                                    _groupOf(context, entry),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: _type(
                                      context,
                                      11,
                                      FontWeight.w700,
                                      colors.textSecondary.withValues(
                                        alpha: 0.85,
                                      ),
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ),
                              _SidebarItem(
                                label: entry.title(context),
                                icon: entry.icon,
                                colour: entry.colour,
                                selected: entry.id == page.id,
                                found: _found(context, entry),
                                foundStyle: _type(
                                  context,
                                  11,
                                  FontWeight.w400,
                                  entry.id == page.id
                                      ? look
                                            .onAccent(theme)
                                            .withValues(alpha: 0.82)
                                      : colors.textTertiary,
                                ),
                                style: _type(
                                  context,
                                  13,
                                  entry.id == page.id
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  entry.id == page.id
                                      ? look.onAccent(theme)
                                      : colors.textPrimary,
                                ),
                                onTap: () {
                                  _wanted.value = entry.id;
                                  setState(() => _page = entry.id);
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
              ),
              Container(
                height: 1,
                color: colors.hairline,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: ValueListenableBuilder<bool>(
                  valueListenable: kitDesktopEditMode,
                  builder: (context, editing, _) {
                    final accent = look.accent(theme);
                    return Pressable(
                      onTap: () {
                        kitDesktopEditMode.value = !editing;
                        if (!editing) _closeWindow();
                      },
                      scale: 0.98,
                      shape: BorderRadius.circular(look.corner(9)),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: editing
                              ? accent.withValues(alpha: 0.20)
                              : colors.textPrimary.withValues(
                                  alpha: dark ? 0.07 : 0.055,
                                ),
                          borderRadius: BorderRadius.circular(look.corner(9)),
                          border: Border.all(
                            color: editing
                                ? accent.withValues(alpha: 0.45)
                                : colors.textPrimary.withValues(alpha: 0.08),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              KitIcons.paintbrushFill,
                              size: 13.5,
                              color: editing ? accent : colors.textSecondary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                kitTr(
                                  context,
                                  editing
                                      ? 'Exit Desktop Edit'
                                      : 'Edit Desktop Layout',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _type(
                                  context,
                                  12,
                                  FontWeight.w600,
                                  editing ? accent : colors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              KitWindowHandle(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 14, 16, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: page.colour.withValues(alpha: dark ? 0.22 : 0.14),
                          borderRadius: BorderRadius.circular(look.corner(7)),
                          border: Border.all(
                            color: page.colour.withValues(alpha: 0.35),
                            width: 0.8,
                          ),
                        ),
                        child: Icon(page.icon, size: 15, color: page.colour),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              page.title(context),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _type(
                                context,
                                16,
                                FontWeight.w700,
                                colors.textPrimary,
                              ),
                            ),
                            if (subtitle != null) ...<Widget>[
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: _type(
                                  context,
                                  12,
                                  FontWeight.w400,
                                  colors.textSecondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      _CloseButton(onTap: _closeWindow),
                    ],
                  ),
                ),
              ),
              SizedBox(
                height: 1,
                child: ColoredBox(
                  color: colors.textPrimary.withValues(
                    alpha: dark ? 0.08 : 0.09,
                  ),
                ),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: KitMotion.duration(context, KitMotion.turn),
                  layoutBuilder: (current, previous) => Stack(
                    fit: StackFit.expand,
                    children: <Widget>[...previous, ?current],
                  ),
                  child: KeyedSubtree(
                    key: ValueKey<String>(page.id),
                    child: page.builder(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
      ),
    );
  }
}

class _PageReader extends StatefulWidget {
  const _PageReader({required this.onRead, required this.child, super.key});

  final ValueChanged<List<String>> onRead;
  final Widget child;

  @override
  State<_PageReader> createState() => _PageReaderState();
}

class _PageReaderState extends State<_PageReader> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final lines = <String>{};
      void visit(Element element) {
        final widget = element.widget;
        if (widget is RichText) {
          final line = widget.text.toPlainText().trim();
          if (line.length > 1) lines.add(line);
        }
        element.visitChildren(visit);
      }

      context.visitChildElements(visit);
      widget.onRead(lines.toList());
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.hint,
    required this.textStyle,
    required this.hintStyle,
    required this.onClear,
  });

  final TextEditingController controller;
  final String hint;
  final TextStyle textStyle;
  final TextStyle hintStyle;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final look = KitStyle.of(context);
    final colors = theme.colors;
    final dark = theme.brightness == Brightness.dark;
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: colors.textPrimary.withValues(alpha: dark ? 0.07 : 0.06),
        borderRadius: BorderRadius.circular(look.corner(8)),
        border: Border.all(
          color: colors.textPrimary.withValues(alpha: dark ? 0.09 : 0.10),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.search_rounded, size: 15, color: colors.textTertiary),
          const SizedBox(width: 6),
          Expanded(
            child: Material(
              type: MaterialType.transparency,
              child: TextField(
                controller: controller,
                maxLines: 1,
                style: textStyle,
                cursorColor: look.accent(theme),
                decoration: InputDecoration(
                  isDense: true,
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: hint,
                  hintStyle: hintStyle,
                ),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            Pressable(
              onTap: onClear,
              scale: Pressable.small,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: colors.textTertiary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.label,
    required this.icon,
    required this.colour,
    required this.selected,
    required this.style,
    required this.onTap,
    this.found,
    this.foundStyle,
  });

  final String? found;
  final TextStyle? foundStyle;
  final String label;
  final IconData icon;
  final Color colour;
  final bool selected;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final look = KitStyle.of(context);
    final shape = BorderRadius.circular(look.corner(8));
    final ink = theme.colors.textPrimary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1.5),
      child: Pressable(
        onTap: onTap,
        scale: 0.98,
        shape: shape,
        builder: (context, hovered, _) => AnimatedContainer(
          duration: KitMotion.duration(context, KitMotion.fade),
          height: found == null ? 36 : 48,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: selected
                ? look.accent(theme)
                : hovered
                ? ink.withValues(alpha: 0.08)
                : const Color(0x00000000),
            borderRadius: shape,
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: selected
                      ? look.onAccent(theme).withValues(alpha: 0.18)
                      : colour,
                  borderRadius: BorderRadius.circular(look.corner(6)),
                  border: Border.all(
                    color: const Color(0x28ffffff),
                    width: 0.5,
                  ),
                ),
                child: Icon(
                  icon,
                  size: 13,
                  color: selected
                      ? look.onAccent(theme)
                      : const Color(0xffffffff),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                    if (found != null)
                      Text(
                        found!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: foundStyle,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        child: const SizedBox.shrink(),
      ),
    );
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.shellTheme.colors;
    final shape = KitStyle.of(context).disc(28);
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: shape,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          borderRadius: shape,
          color: colors.textPrimary.withValues(alpha: 0.08),
        ),
        child: CustomPaint(painter: _CrossPainter(colors.textSecondary)),
      ),
    );
  }
}

class _CrossPainter extends CustomPainter {
  const _CrossPainter(this.colour);

  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = colour
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final centre = size.center(Offset.zero);
    const reach = 4.2;
    canvas
      ..drawLine(
        centre - const Offset(reach, reach),
        centre + const Offset(reach, reach),
        paint,
      )
      ..drawLine(
        centre + const Offset(-reach, reach),
        centre + const Offset(reach, -reach),
        paint,
      );
  }

  @override
  bool shouldRepaint(_CrossPainter oldDelegate) => oldDelegate.colour != colour;
}
