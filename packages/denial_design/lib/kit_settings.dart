import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'kit_l10n.dart';
import 'kit_layer.dart';
import 'kit_motion.dart';
import 'kit_setting_schema.dart';
import 'kit_settings_commands.dart';
import 'kit_settings_order.dart';
import 'kit_settings_theme.dart';
import 'kit_settings_undo.dart';
import 'kit_store.dart';
import 'kit_style.dart';
import 'src/kit_settings_blueprint_controller.dart';
import 'src/kit_settings_canvas.dart';
import 'src/kit_settings_chrome.dart';
import 'src/kit_settings_sidebar.dart';
import 'src/kit_settings_ux_widgets.dart';

export 'kit_setting_schema.dart';
export 'kit_setting_schema_ui.dart';
export 'kit_settings_blueprint.dart';
export 'kit_settings_commands.dart';
export 'kit_settings_theme.dart';
export 'kit_settings_undo.dart';
export 'src/kit_settings_ux_widgets.dart';
export 'kit_settings_order.dart'
    show
        KitSettingsSearchItem,
        KitSettingsSearchMatch,
        KitSettingsTarget,
        KitSettingsToggleEntry,
        KitSettingsToggleRegistry,
        kitCanonicalSettingsHubIds,
        kitSettingsToggles;
export 'src/kit_settings_blueprint_controller.dart'
    show KitSettingsBlueprintController, kitSettingsBlueprint;

/// One indented child row shown beneath a parent hub in the settings sidebar
/// (Noctalia-style multi-instance Bar/Dock and per-monitor override tree).
@immutable
class KitSettingsSidebarChild {
  const KitSettingsSidebarChild({
    required this.label,
    required this.onTap,
    this.icon = Icons.tune_rounded,
    this.selected = false,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
}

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
    this.searchItems = const <KitSettingsSearchItem>[],
    this.order = 500,
    this.colour = const Color(0xff8e8e93),
    this.readable = true,
    this.fullWidth = false,
    this.sidebarChildrenBuilder,
    this.onAddSidebarChild,
  });

  /// `plugin.page`, such as `shell.home` or `shell.dock`.
  final String id;

  /// Optional canonical sidebar group identifier (e.g. `desktop`, `system`,
  /// or a third-party plugin group id). Defaults to the prefix before `.`.
  final String? groupId;

  /// The page's name in the shell's language.
  final String Function(BuildContext context) title;

  /// Optional sidebar section header for grouping related pages.
  final String Function(BuildContext context)? group;

  /// Optional short description shown below the page heading.
  final String Function(BuildContext context)? subtitle;

  /// Additional words matched by the sidebar search box.
  final List<String> keywords;

  /// Pure-Dart declarative search metadata entries for instant, zero-lag
  /// bilingual search and direct sub-tab / focus navigation.
  final List<KitSettingsSearchItem> searchItems;

  /// Retained for source compatibility only; search uses declarative
  /// [searchItems] and [keywords] with zero offstage widget-tree scraping.
  final bool readable;
  final IconData icon;

  /// The plate under the icon in the sidebar and page header.
  final Color colour;

  /// Where the page stands in the sidebar, lowest first.
  final int order;

  /// The page itself, filling the room beside the sidebar. It scrolls on its
  /// own when it is longer than the window.
  final WidgetBuilder builder;

  /// When `true`, skips the centered 680px reading canvas constraint (used by
  /// full-bleed workbench surfaces).
  final bool fullWidth;

  /// Optional indented child rows rendered directly beneath this hub in the
  /// left sidebar (e.g. Bar/Dock multi-instance and per-monitor overrides).
  final List<KitSettingsSidebarChild> Function(BuildContext context)?
  sidebarChildrenBuilder;

  /// Optional trailing `+` button shown on the hub's sidebar row.
  final VoidCallback? onAddSidebarChild;
}

/// Every settings page the running plugins offer, in sidebar order.
/// Optional callback registered by the shell host to launch Denial's native
/// System Settings app from the sidebar footer shortcut.
VoidCallback? kitSettingsHostSystemSettingsOpener;

/// The single registry of every page shown in the Shell Settings window.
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
  /// plugins can group pages cleanly without modifying `denial_design`.
  void registerGroup(String groupId, {required String label, int order = 500}) {
    kitSettingsGroups.register(groupId, label: label, order: order);
  }
}

/// The popup key of the shell's settings window. A host that must know
/// whether the window is open looks for it among the shell's popups.
const String kitSettingsKey = 'denial_shell.settings';

const double _settingsWidth = 980;
const double _settingsHeight = 700;
const double _settingsMinWidth = 680;
const double _settingsMinHeight = 560;
const double _sidebarWidth = 210;
const double _drawerCollapseWidth = 840;

int _routeNonce = 0;

/// Raw page id last requested (used for exact-id lookup before alias fallback).
final ValueNotifier<String?> _wantedRaw = ValueNotifier<String?>(null);

/// Active deep-link navigation target (`pageId`, optional `tabId` & `focusId`).
/// Hub pages listen to this notifier to switch sub-tabs or focus an item.
final ValueNotifier<KitSettingsTarget?> kitSettingsRoute =
    ValueNotifier<KitSettingsTarget?>(null);

/// Returns the requested sub-tab id for [pageId], if the active route targets it.
String? kitSettingsActiveTab(String pageId) {
  final route = kitSettingsRoute.value;
  return route != null && route.pageId == pageId ? route.tabId : null;
}

/// Returns the requested focus id for [pageId], if the active route targets it.
String? kitSettingsActiveFocus(String pageId) {
  final route = kitSettingsRoute.value;
  return route != null && route.pageId == pageId ? route.focusId : null;
}

void _publishNavigation(String? pageId, {String? tab, String? focusId}) {
  _routeNonce++;
  _wantedRaw.value = pageId;
  kitSettingsRoute.value = kitResolveSettingsTarget(
    pageId,
    tab: tab,
    focusId: focusId,
    nonce: _routeNonce,
  );
}

/// Switches an already-open shell settings window to [pageId] and optional
/// [tab] / [focusId] (supporting `page#tab` syntax and all legacy aliases).
void openKitSettingsPage(String pageId, {String? tab, String? focusId}) {
  _publishNavigation(pageId, tab: tab, focusId: focusId);
}

/// Closes the active shell settings window if one is mounted and not already
/// dismissing. Returns whether a window was closed.
bool closeKitSettings() {
  final active = _activeSettingsWindow;
  if (active == null || active._closing) return false;
  active._closeWindow();
  return true;
}

/// Opens the shell's settings window at [page] (and optional [tab] / [focusId]).
/// An already-open window switches directly to the target page and sub-tab.
void showKitSettings({
  required WidgetRef ref,
  String? page,
  String? tab,
  String? focusId,
}) {
  if (page != null || tab != null || focusId != null) {
    _publishNavigation(page, tab: tab, focusId: focusId);
  }
  if (_activeSettingsWindow != null &&
      !_activeSettingsWindow!._closing &&
      isKitDialogOpen(kitSettingsKey)) {
    _activeSettingsWindow!._focusWindow();
    return;
  }
  final sceneSize =
      MediaQuery.maybeSizeOf(ref.context) ?? const Size(1440.0, 900.0);
  final marginX = sceneSize.width < 720.0 ? 16.0 : 48.0;
  final marginY = sceneSize.height < 640.0 ? 24.0 : 80.0;
  final dialogWidth = sceneSize.width < _settingsWidth + 32.0
      ? math.max(280.0, sceneSize.width - marginX)
      : math.max(_settingsWidth, sceneSize.width - 32.0);
  showKitDialog(
    ref: ref,
    width: dialogWidth,
    radius: 24,
    keyName: kitSettingsKey,
    debugLabel: 'Desktop settings',
    dismissOnOutsideTap: false,
    passthrough: true,
    captureKeyboardWhenActive: true,
    insetPadding: EdgeInsets.symmetric(
      horizontal: marginX / 2,
      vertical: marginY / 2,
    ),
    builder: (context, close) {
      final liveSize = MediaQuery.sizeOf(context);
      final liveMarginX = liveSize.width < 720.0 ? 16.0 : 48.0;
      final liveMarginY = liveSize.height < 640.0 ? 24.0 : 80.0;
      return _KitSettingsWindow(
        onClose: close,
        maxWidth: math.max(280.0, liveSize.width - liveMarginX),
        maxHeight: math.max(240.0, liveSize.height - liveMarginY),
      );
    },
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
  String? _page = _wantedRaw.value ?? kitSettingsRoute.value?.pageId;
  final List<({String pageId, String? tabId})> _navStack =
      <({String pageId, String? tabId})>[];
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final FocusNode _windowFocus = FocusNode(debugLabel: 'kit-settings-window');
  String _query = '';
  bool _closing = false;
  bool _drawerOpen = false;
  KitLayer? _kitLayer;

  double get _effectiveMaxWidth => math.max(280.0, widget.maxWidth);
  double get _effectiveMaxHeight => math.max(240.0, widget.maxHeight);
  double get _effectiveMinWidth =>
      math.min(_settingsMinWidth, _effectiveMaxWidth);
  double get _effectiveMinHeight =>
      math.min(_settingsMinHeight, _effectiveMaxHeight);

  late double _winWidth = _readDim(
    'settingsWidth',
    _settingsWidth,
    min: _effectiveMinWidth,
    max: _effectiveMaxWidth,
  );
  late double _winHeight = _readDim(
    'settingsHeight',
    _settingsHeight,
    min: _effectiveMinHeight,
    max: _effectiveMaxHeight,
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

  void _focusWindow() {
    if (!mounted || _closing) return;
    context.findAncestorStateOfType<KitWindowState>()?.activateKeyboard();
    if (!_windowFocus.hasFocus && !_searchFocus.hasFocus) {
      _windowFocus.requestFocus();
    }
  }

  void _resizeBy(double dx, double dy) {
    final minW = _effectiveMinWidth;
    final maxW = _effectiveMaxWidth;
    final minH = _effectiveMinHeight;
    final maxH = _effectiveMaxHeight;
    setState(() {
      _winWidth = (_winWidth + dx).clamp(minW, maxW).toDouble();
      _winHeight = (_winHeight + dy).clamp(minH, maxH).toDouble();
      if (_winWidth >= _drawerCollapseWidth && _drawerOpen) {
        _drawerOpen = false;
      }
    });
  }

  void _persistSize() {
    kitStore.put('settingsWidth', _winWidth.roundToDouble());
    kitStore.put('settingsHeight', _winHeight.roundToDouble());
  }

  @override
  void initState() {
    super.initState();
    _activeSettingsWindow = this;
    kitSettingsRoute.addListener(_turn);
    kitLocaleOverride.addListener(_changed);
    kitSettingsDensity.addListener(_changed);
    kitSettingsPages.addListener(_changed);
    kitSettingsGroups.addListener(_changed);
    kitSettingsBlueprint.addListener(_changed);
    kitSettingsCommands.addListener(_changed);
    kitSettingsToggles.addListener(_changed);
    kitSettingSchema.addListener(_changed);
    kitSettingsContext.addListener(_changed);
    kitSettingsUndo.addListener(_changed);
    _searchFocus.addListener(_onSearchFocusChanged);
    _search.addListener(_searched);
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_closing) {
        _windowFocus.requestFocus();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final layer = context.dependOnInheritedWidgetOfExactType<KitLayer>();
    if (!identical(layer, _kitLayer)) {
      _kitLayer?.interceptBack?.call(null);
      _kitLayer = layer;
      _kitLayer?.interceptBack?.call(_interceptBack);
    }
  }

  bool _interceptBack() {
    if (_drawerOpen) {
      setState(() => _drawerOpen = false);
      return true;
    }
    if (_query.isNotEmpty) {
      _search.clear();
      _searchFocus.unfocus();
      return true;
    }
    if (_searchFocus.hasFocus) {
      _searchFocus.unfocus();
      return true;
    }
    return _goBack();
  }

  static bool _isEditableFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  void dispose() {
    _kitLayer?.interceptBack?.call(null);
    _kitLayer = null;
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    if (identical(_activeSettingsWindow, this)) {
      _activeSettingsWindow = null;
    }
    kitSettingsRoute.removeListener(_turn);
    kitLocaleOverride.removeListener(_changed);
    kitSettingsDensity.removeListener(_changed);
    kitSettingsPages.removeListener(_changed);
    kitSettingsGroups.removeListener(_changed);
    kitSettingsBlueprint.removeListener(_changed);
    kitSettingsCommands.removeListener(_changed);
    kitSettingsToggles.removeListener(_changed);
    kitSettingSchema.removeListener(_changed);
    kitSettingsContext.removeListener(_changed);
    kitSettingsUndo.removeListener(_changed);
    _searchFocus
      ..removeListener(_onSearchFocusChanged)
      ..dispose();
    _windowFocus.dispose();
    _search
      ..removeListener(_searched)
      ..dispose();
    super.dispose();
  }

  void _onSearchFocusChanged() {}

  void _focusSidebarSearch() {
    if (!mounted) return;
    context.findAncestorStateOfType<KitWindowState>()?.activateKeyboard();
    if (_winWidth < _drawerCollapseWidth && !_drawerOpen) {
      setState(() => _drawerOpen = true);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _searchFocus.requestFocus();
      if (_search.text.isNotEmpty) {
        _search.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _search.text.length,
        );
      }
    });
  }

  bool _onHardwareKey(KeyEvent event) {
    if (!mounted || _closing || event is! KeyDownEvent) return false;
    final win = context.findAncestorStateOfType<KitWindowState>();
    if (win != null && !win.isKeyboardCaptured) return false;
    final key = event.logicalKey;
    final ctrlOrMeta =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (ctrlOrMeta &&
        (key == LogicalKeyboardKey.keyK || key == LogicalKeyboardKey.keyF)) {
      _focusSidebarSearch();
      return true;
    }
    return false;
  }

  KeyEventResult _handleKeyEvent(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final ctrlOrMeta =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;
    if (ctrlOrMeta &&
        (key == LogicalKeyboardKey.keyK || key == LogicalKeyboardKey.keyF)) {
      _focusSidebarSearch();
      return KeyEventResult.handled;
    }
    final editingText = _isEditableFocused();
    if (ctrlOrMeta && !editingText && key == LogicalKeyboardKey.keyZ) {
      if (shift) {
        if (kitSettingsUndo.redo()) return KeyEventResult.handled;
      } else {
        if (kitSettingsUndo.undo()) return KeyEventResult.handled;
      }
    }
    if (ctrlOrMeta && !shift && !alt && !editingText) {
      final digitIndex = _digitShortcutIndex(key);
      if (digitIndex != null) {
        final pages = kitSettingsPages.pages;
        if (digitIndex < pages.length) {
          _selectPage(pages[digitIndex].id, closeDrawer: true);
          return KeyEventResult.handled;
        }
      }
    }
    if (!ctrlOrMeta &&
        !_searchFocus.hasFocus &&
        !editingText &&
        key == LogicalKeyboardKey.slash) {
      _focusSidebarSearch();
      return KeyEventResult.handled;
    }
    if ((alt && key == LogicalKeyboardKey.arrowLeft) ||
        (!_searchFocus.hasFocus &&
            !editingText &&
            !ctrlOrMeta &&
            key == LogicalKeyboardKey.backspace)) {
      if (_goBack()) return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_interceptBack()) return KeyEventResult.handled;
      _closeWindow();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  static int? _digitShortcutIndex(LogicalKeyboardKey key) {
    const keys = <LogicalKeyboardKey>[
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit9,
    ];
    final idx = keys.indexOf(key);
    return idx >= 0 ? idx : null;
  }

  bool _goBack() {
    if (_navStack.isEmpty) return false;
    final prev = _navStack.removeLast();
    _publishNavigation(prev.pageId, tab: prev.tabId);
    setState(() => _page = prev.pageId);
    return true;
  }

  void _searched() {
    final next = _search.text;
    if (next == _query || !mounted) return;
    setState(() => _query = next);
  }

  void _turn() {
    if (!mounted) return;
    setState(() {
      _page = _wantedRaw.value ?? kitSettingsRoute.value?.pageId;
    });
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _selectPage(
    String pageId, {
    String? tabId,
    String? focusId,
    bool closeDrawer = false,
  }) {
    final prevPage = _page ?? kitSettingsRoute.value?.pageId;
    final prevTab = prevPage == null ? null : kitSettingsActiveTab(prevPage);
    final isDeepJump = tabId != null || focusId != null;
    if (!isDeepJump) {
      // Top-level sidebar switching resets back-navigation history so primary
      // hubs do not show a redundant back arrow beside the permanent sidebar.
      _navStack.clear();
    } else if (prevPage != null && (prevPage != pageId || prevTab != tabId)) {
      _navStack.add((pageId: prevPage, tabId: prevTab));
      if (_navStack.length > 24) _navStack.removeAt(0);
    }
    _publishNavigation(pageId, tab: tabId, focusId: focusId);
    setState(() {
      _page = pageId;
      if (closeDrawer) _drawerOpen = false;
    });
  }

  String _groupOf(BuildContext context, KitSettingsPage entry) {
    final explicit = entry.group?.call(context);
    if (explicit != null) return explicit;
    final gid = kitSettingsGroupId(entry.id, groupId: entry.groupId);
    return kitTr(context, kitSettingsGroups.labelFor(gid));
  }

  String _titleOf(BuildContext context, KitSettingsPage entry) {
    final base = entry.title(context);
    final ov = kitSettingsBlueprint.overrideFor(entry.id);
    if (ov == null) return base;
    return ov.displayTitle(chinese: kitIsChinese(context), fallback: base);
  }

  String? _subtitleOf(BuildContext context, KitSettingsPage entry) {
    final base = entry.subtitle?.call(context);
    final ov = kitSettingsBlueprint.overrideFor(entry.id);
    if (ov == null) return base;
    return ov.displaySubtitle(chinese: kitIsChinese(context), fallback: base);
  }

  @override
  Widget build(BuildContext context) {
    final bp = kitSettingsBlueprint.blueprint;
    final registeredPages = kitOrderPages<KitSettingsPage>(
      kitSettingsPages.pages,
      orderOf: (p) => bp.effectiveHubOrder(p.id, p.order),
    );
    final rawPages = <KitSettingsPage>[
      for (final p in registeredPages)
        if (kitSettingsBlueprint.isHubVisible(p.id)) p,
    ];
    final allPages = rawPages.isEmpty ? registeredPages : rawPages;
    final width = _winWidth
        .clamp(_effectiveMinWidth, _effectiveMaxWidth)
        .toDouble();
    final height = _winHeight
        .clamp(_effectiveMinHeight, _effectiveMaxHeight)
        .toDouble();
    if (allPages.isEmpty) {
      return SizedBox(width: width, height: math.min(160, height));
    }

    final zh = kitIsChinese(context);
    final collapsed = width < _drawerCollapseWidth;
    final hasQuery = _query.trim().isNotEmpty;

    final filtered = kitFilterPages<KitSettingsPage>(
      hasQuery ? registeredPages : allPages,
      _query,
      titleOf: (entry) => _titleOf(context, entry),
      groupOf: (entry) => _groupOf(context, entry),
      keywordsOf: (entry) => <String>[
        ...entry.keywords,
        entry.title(context),
        if (_subtitleOf(context, entry) case final sub?) sub,
      ],
      searchItemsOf: (entry) => <KitSettingsSearchItem>[
        ...entry.searchItems,
        for (final se in kitSettingSchema.forSection(entry.id))
          se.toSearchItem(),
      ],
    );

    final schemaHits = hasQuery
        ? kitSettingSchema.search(_query, chinese: zh, maxResults: 16)
        : const <KitSettingsSearchMatch>[];
    final pageHits = hasQuery
        ? kitSearchSettingsItems<KitSettingsPage>(
            registeredPages,
            _query,
            idOf: (p) => p.id,
            titleOf: (p) => _titleOf(context, p),
            groupOf: (p) => _groupOf(context, p),
            searchItemsOf: (p) => p.searchItems,
            limit: 8,
          )
        : const <KitSettingsSearchMatch>[];
    final seenFocus = <String>{};
    final searchMatches = <KitSettingsSearchMatch>[
      for (final hit in <KitSettingsSearchMatch>[...schemaHits, ...pageHits])
        if (seenFocus.add('${hit.pageId}:${hit.item.focusId ?? hit.item.label}'))
          hit,
    ];

    final pageById = <String, KitSettingsPage>{
      for (final p in registeredPages) p.id: p,
    };
    final ids = <String>[for (final p in allPages) p.id];
    final groupById = <String, String>{
      for (final p in allPages)
        p.id: kitSettingsGroupId(p.id, groupId: p.groupId),
    };
    final directPage = _page != null ? pageById[_page!] : null;
    final chosen =
        directPage ??
        allPages[kitPageIndex(ids, _page, groupOf: (id) => groupById[id])];
    final index = filtered.indexOf(chosen);
    final page = index >= 0 || filtered.isEmpty || directPage != null
        ? chosen
        : filtered.first;

    final layerScale = KitLayerSpace.maybeOf(context)?.scale ?? 1.0;
    return Focus(
      focusNode: _windowFocus,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            _window(
              context,
              filtered: filtered,
              searchMatches: searchMatches,
              pageById: pageById,
              page: page,
              collapsed: collapsed,
              zh: zh,
            ),
            KitSettingsResizeHandles(
              layerScale: layerScale,
              onResizeBy: _resizeBy,
              onPersistSize: _persistSize,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebar(
    BuildContext context, {
    required List<KitSettingsPage> filtered,
    required List<KitSettingsSearchMatch> searchMatches,
    required Map<String, KitSettingsPage> pageById,
    required KitSettingsPage page,
    required bool asDrawer,
    required bool zh,
  }) => KitSettingsSidebarPane(
    width: _sidebarWidth,
    searchController: _search,
    searchFocusNode: _searchFocus,
    query: _query,
    filtered: filtered,
    searchMatches: searchMatches,
    pageById: pageById,
    activePage: page,
    asDrawer: asDrawer,
    zh: zh,
    titleOf: _titleOf,
    groupOf: _groupOf,
    onSelectPage: _selectPage,
    onEnteredEdit: _closeWindow,
  );

  Widget _window(
    BuildContext context, {
    required List<KitSettingsPage> filtered,
    required List<KitSettingsSearchMatch> searchMatches,
    required Map<String, KitSettingsPage> pageById,
    required KitSettingsPage page,
    required bool collapsed,
    required bool zh,
  }) {
    final theme = context.shellTheme;
    final look = KitStyle.of(context);
    final p = KitSettingsThemePalette.of(context);
    final dark = p.isDark;
    final outerRadius = look.outer(theme, 20);
    final reducedMotion = KitMotion.reduced(context);

    final mainContent = ColoredBox(
      color: p.canvasBg,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              KitWindowHandle(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    collapsed ? 14 : 26,
                    15,
                    16,
                    13,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      if (collapsed) ...<Widget>[
                        KitSettingsDrawerToggle(
                          open: _drawerOpen,
                          onTap: () =>
                              setState(() => _drawerOpen = !_drawerOpen),
                        ),
                        const SizedBox(width: 10),
                      ],
                      if (_navStack.isNotEmpty) ...<Widget>[
                        KitSettingsDrawerToggle(
                          open: false,
                          iconOverride: Icons.arrow_back_rounded,
                          tooltip: zh ? '返回' : 'Back',
                          onTap: _goBack,
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Text(
                          _titleOf(context, page),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: kitSettingsChromeType(
                            context,
                            17,
                            FontWeight.w700,
                            p.textPrimary,
                            letterSpacing: -0.25,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      KitSettingsCloseButton(onTap: _closeWindow),
                    ],
                  ),
                ),
              ),
              SizedBox(
                height: 1,
                child: ColoredBox(color: p.hairline),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: reducedMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 165),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, anim) {
                    if (reducedMotion) return child;
                    return FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.015),
                          end: Offset.zero,
                        ).animate(anim),
                        child: child,
                      ),
                    );
                  },
                  layoutBuilder: (current, previous) => Stack(
                    fit: StackFit.expand,
                    children: <Widget>[...previous, ?current],
                  ),
                  child: KeyedSubtree(
                    key: PageStorageKey<String>('settings.${page.id}'),
                    child: page.fullWidth
                        ? page.builder(context)
                        : KitSettingsCanvas(
                            maxWidth: 760,
                            horizontalMargin: collapsed ? 16 : 32,
                            child: page.builder(context),
                          ),
                  ),
                ),
              ),
            ],
          ),
          const KitSettingsUndoBar(),
        ],
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(outerRadius),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.windowBg,
          borderRadius: BorderRadius.circular(outerRadius),
          border: Border.all(color: p.hairlineStrong, width: 0.9),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (!collapsed)
                  _buildSidebar(
                    context,
                    filtered: filtered,
                    searchMatches: searchMatches,
                    pageById: pageById,
                    page: page,
                    asDrawer: false,
                    zh: zh,
                  ),
                Expanded(child: mainContent),
              ],
            ),
            if (collapsed && _drawerOpen) ...<Widget>[
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _drawerOpen = false),
                  child: ColoredBox(
                    color: const Color(0xff000000).withValues(
                      alpha: dark ? 0.42 : 0.22,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: math.min(_sidebarWidth, _effectiveMaxWidth * 0.78),
                child: _buildSidebar(
                  context,
                  filtered: filtered,
                  searchMatches: searchMatches,
                  pageById: pageById,
                  page: page,
                  asDrawer: true,
                  zh: zh,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
