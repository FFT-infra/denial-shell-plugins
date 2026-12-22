import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart'
    show ShellInputRegion, ShellPointerPolicy;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_icons.dart';
import 'bar_panel.dart';
import 'package:denial_design/kit_typography.dart';

sealed class BarMenuEntry {
  const BarMenuEntry();
}

class BarMenuSeparator extends BarMenuEntry {
  const BarMenuSeparator();
}

class BarMenuHeader extends BarMenuEntry {
  const BarMenuHeader(this.label);

  final String label;
}

/// One circular tag color inside a [BarMenuTagRow].
class BarMenuTagSwatch {
  const BarMenuTagSwatch({
    required this.id,
    required this.hoverLabel,
    required this.color,
    required this.active,
  });

  final String id;
  final String hoverLabel;
  final Color color;
  final bool active;
}

/// Inline macOS Finder-style horizontal row of tag color swatches.
class BarMenuTagRow extends BarMenuEntry {
  const BarMenuTagRow({
    required this.swatches,
    required this.onSelect,
    this.idleCaption,
  });

  final List<BarMenuTagSwatch> swatches;
  final ValueChanged<String> onSelect;
  final String? idleCaption;
}

class BarMenuItem extends BarMenuEntry {
  const BarMenuItem({
    required this.label,
    this.icon,
    this.leading,
    this.badge,
    this.shortcut,
    this.enabled = true,
    this.checked = false,
    this.onSelected,
    this.submenu,
    this.alternate,
    this.tint,
  });

  final String label;
  final IconData? icon;

  /// A 16 pt widget in the icon column, for application icons.
  final Widget? leading;
  final String? badge;
  final String? shortcut;
  final bool enabled;
  final bool checked;
  final VoidCallback? onSelected;
  final List<BarMenuEntry>? submenu;

  /// Shown in this item's place while Alt or Shift is held.
  final BarMenuItem? alternate;

  /// Optional icon color, used by the desktop menus for colored quick actions
  /// (compress, encrypt, share) the way macOS tints its own action rows.
  final Color? tint;

  bool get selectable => enabled && (onSelected != null || submenu != null);
}

/// Optional geometry overrides so one caller (the desktop) can use a roomier,
/// icon-sparse menu without changing the bar, dock or tray menus.
class BarMenuMetrics {
  const BarMenuMetrics({
    this.rowHeight = _M.rowHeight,
    this.minWidth = _M.minWidth,
    this.maxWidth = _M.maxWidth,
    this.radius = _M.radius,
    this.rowRadius = _M.rowRadius,
    this.inset = _M.inset,
    this.horizontalPadding = 10,
    this.leadingWidth = 24,
    this.shortcutGap = 24,
    this.separatorInset = 10,
    this.separatorPadding = 5,
    this.showShortcuts = true,
    this.flushWithoutLeading = false,
    this.minOpacityDark,
    this.minOpacityLight,
  });

  final double rowHeight;
  final double minWidth;
  final double maxWidth;
  final double radius;
  final double rowRadius;
  final double inset;
  final double horizontalPadding;
  final double leadingWidth;
  final double shortcutGap;
  final double separatorInset;
  final double separatorPadding;
  final bool showShortcuts;
  final bool flushWithoutLeading;
  final double? minOpacityDark;
  final double? minOpacityLight;

  /// Calibrated macOS menu-bar dropdown geometry matching live `AXMenu`:
  /// `rowHeight = 24 pt`, `radius = 13 pt`, `rowRadius = 7 pt`, `inset = 5 pt`,
  /// `separatorHeight = 11 pt`.
  static const BarMenuMetrics macBar = BarMenuMetrics(
    rowHeight: 24,
    minWidth: 220,
    maxWidth: 440,
    radius: 13,
    rowRadius: 7,
    inset: 5,
    horizontalPadding: 11,
    leadingWidth: 24,
    shortcutGap: 18,
    separatorInset: 11,
    separatorPadding: 5,
    showShortcuts: true,
    flushWithoutLeading: false,
  );

  /// Roomier macOS Finder context-menu geometry: restrained corner radius,
  /// sparse leading icons, and high-legibility frosted glass opacity floor.
  static const BarMenuMetrics desktop = BarMenuMetrics(
    rowHeight: 24,
    minWidth: 256,
    maxWidth: 400,
    radius: 13,
    rowRadius: 7,
    inset: 5,
    horizontalPadding: 11,
    leadingWidth: 24,
    shortcutGap: 18,
    separatorInset: 11,
    separatorPadding: 5,
    showShortcuts: true,
    flushWithoutLeading: true,
    minOpacityDark: 0.60,
    minOpacityLight: 0.72,
  );

  /// Windows 11 / Fluent Explorer context-menu geometry: crisp 8px corners,
  /// aligned icon column, and comfortable touch/pointer row height.
  static const BarMenuMetrics desktopTaskbar = BarMenuMetrics(
    rowHeight: 30,
    minWidth: 236,
    maxWidth: 380,
    radius: 8,
    rowRadius: 4,
    inset: 4,
    horizontalPadding: 10,
    leadingWidth: 28,
    shortcutGap: 20,
    separatorInset: 8,
    separatorPadding: 4,
    showShortcuts: true,
    flushWithoutLeading: false,
  );

  /// Material 3 desktop context-menu geometry: tonal pill rows with icons.
  static const BarMenuMetrics desktopMaterial = BarMenuMetrics(
    rowHeight: 32,
    minWidth: 236,
    maxWidth: 380,
    radius: 12,
    rowRadius: 8,
    inset: 6,
    horizontalPadding: 12,
    leadingWidth: 28,
    shortcutGap: 20,
    separatorInset: 10,
    separatorPadding: 5,
    showShortcuts: true,
    flushWithoutLeading: false,
  );

  /// Capsule / GNOME-inspired desktop context-menu geometry.
  static const BarMenuMetrics desktopCapsule = BarMenuMetrics(
    rowHeight: 28,
    minWidth: 244,
    maxWidth: 390,
    radius: 14,
    rowRadius: 8,
    inset: 5,
    horizontalPadding: 11,
    leadingWidth: 26,
    shortcutGap: 18,
    separatorInset: 10,
    separatorPadding: 5,
    showShortcuts: true,
    flushWithoutLeading: false,
  );

  /// Omarchy minimal tiling-WM desktop context-menu geometry: sharp corners
  /// and compact high-contrast rows.
  static const BarMenuMetrics desktopOmarchy = BarMenuMetrics(
    rowHeight: 26,
    minWidth: 216,
    maxWidth: 360,
    radius: 2,
    rowRadius: 2,
    inset: 4,
    horizontalPadding: 10,
    leadingWidth: 24,
    shortcutGap: 16,
    separatorInset: 6,
    separatorPadding: 4,
    showShortcuts: true,
    flushWithoutLeading: false,
  );

  /// Resolves desktop context-menu geometry directly from a pure-data
  /// `KitChromeSpec.contextMenuStyle` token (`desktop`, `taskbar`, `material`,
  /// `capsule`, `omarchy`).
  static BarMenuMetrics forChromeStyle(String style) {
    return switch (style.trim().toLowerCase()) {
      'taskbar' || 'windows' || 'plasma' => desktopTaskbar,
      'material' || 'dms' => desktopMaterial,
      'capsule' || 'noctalia' || 'caelestia' || 'gnome' || 'cosmic' =>
        desktopCapsule,
      'omarchy' => desktopOmarchy,
      _ => desktop,
    };
  }

  /// Resolves the canonical desktop context-menu geometry, preferring the
  /// active look's `chrome.contextMenuStyle` when an external desktop pack or
  /// manifest override is active, and falling back to [presetId].
  static BarMenuMetrics forDesktopPreset(
    String presetId, {
    String? chromeStyle,
  }) {
    if (chromeStyle != null && chromeStyle.trim().isNotEmpty) {
      return forChromeStyle(chromeStyle);
    }
    if (kitStyle.hasManifestOverride) {
      return forChromeStyle(kitStyle.value.chrome.contextMenuStyle);
    }
    return forChromeStyle(presetId);
  }
}

abstract final class _M {
  static const double rowHeight = 28;
  static const double radius = 16;
  static const double inset = 6;
  static const double rowRadius = 10;
  static const double minWidth = 220;
  static const double maxWidth = 440;
}

/// Opens a menu under [anchor] (or beside it for a vertical bar).
/// How a menu is anchored to the point it was opened from.
enum BarMenuAnchor {
  /// Below-right of the anchor: the bar's usual drop-down behaviour.
  belowStart,

  /// Context-menu placement the way macOS does it: the menu's top-left corner
  /// sits at the pointer and it grows down-right. When there is not enough
  /// room on the right the menu flips so the pointer lands on its top-right
  /// corner instead, and it shifts up when it would run past the bottom edge.
  pointerCorner,
}

void showBarMenu({
  required WidgetRef ref,
  required String panelId,
  List<BarMenuEntry> Function(BuildContext context)? entries,
  List<BarMenuEntry> Function(BuildContext context, WidgetRef ref)?
      watchEntries,
  GlobalKey? anchor,
  Offset? at,
  bool vertical = false,
  bool fromRight = false,
  bool flushWithoutLeading = false,
  double? minWidth,
  BarMenuMetrics? metrics,
  BarMenuAnchor anchorMode = BarMenuAnchor.belowStart,
}) {
  assert(
    entries != null || watchEntries != null,
    'showBarMenu requires entries or watchEntries',
  );
  if (kitOpenPanel.value == panelId) {
    closeKitPanel();
    return;
  }
  if (kitConsumeRecentOutsideDismiss(panelId)) return;
  final rect = at != null
      ? (anchorMode == BarMenuAnchor.pointerCorner
            ? Rect.fromLTWH(at.dx, at.dy, 0, 0)
            : Rect.fromLTWH(at.dx + 4, at.dy, 0, 0))
      : (anchor == null ? null : kitSceneRect(anchor)) ?? Rect.zero;
  showKitLayer(
    ref: ref,
    keyName: kitPanelKey,
    panelId: panelId,
    open: KitMotion.menuOpen,
    close: KitMotion.menuExit,
    useOutsidePressScope: true,
    near: rect.center,
    builder: (context, close) {
      if (watchEntries != null) {
        return Consumer(
          builder: (context, menuRef, _) => _MenuTree(
            anchor: rect,
            vertical: vertical,
            fromRight: fromRight,
            flushWithoutLeading: flushWithoutLeading,
            minWidth: minWidth,
            metrics: metrics,
            anchorMode: anchorMode,
            entries: watchEntries(context, menuRef),
            close: close,
          ),
        );
      }
      return _MenuTree(
        anchor: rect,
        vertical: vertical,
        fromRight: fromRight,
        flushWithoutLeading: flushWithoutLeading,
        minWidth: minWidth,
        metrics: metrics,
        anchorMode: anchorMode,
        entries: entries!(context),
        close: close,
      );
    },
  );
}

class _MenuTree extends StatefulWidget {
  const _MenuTree({
    required this.anchor,
    required this.vertical,
    required this.fromRight,
    required this.entries,
    required this.close,
    this.flushWithoutLeading = false,
    this.minWidth,
    this.metrics,
    this.anchorMode = BarMenuAnchor.belowStart,
  });

  final Rect anchor;
  final bool vertical;
  final bool fromRight;
  final List<BarMenuEntry> entries;
  final VoidCallback close;
  final bool flushWithoutLeading;
  final double? minWidth;
  final BarMenuMetrics? metrics;
  final BarMenuAnchor anchorMode;

  @override
  State<_MenuTree> createState() => _MenuTreeState();
}

class _MenuTreeState extends State<_MenuTree> {
  final FocusNode _focus = FocusNode(debugLabel: 'bar-menu');
  final GlobalKey _rootKey = GlobalKey();

  /// Highlighted row per level; level 1 is the open submenu.
  final List<int?> _highlight = <int?>[null, null];
  final Map<int, GlobalKey> _rowKeys = <int, GlobalKey>{};
  String _typed = '';
  DateTime _typedAt = DateTime(0);
  int? _openIndex;
  Timer? _hoverOpen;
  bool _modifier = false;
  int? _blink;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    _modifier = _modifierHeld;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    _hoverOpen?.cancel();
    _focus.dispose();
    super.dispose();
  }

  bool get _modifierHeld =>
      HardwareKeyboard.instance.isAltPressed ||
      HardwareKeyboard.instance.isShiftPressed;

  bool _onHardwareKey(KeyEvent event) {
    final held = _modifierHeld;
    if (held != _modifier && mounted) setState(() => _modifier = held);
    return false;
  }

  BarMenuEntry _resolve(BarMenuEntry entry) =>
      entry is BarMenuItem && _modifier ? (entry.alternate ?? entry) : entry;

  List<BarMenuEntry> get _root =>
      widget.entries.map(_resolve).toList(growable: false);

  List<BarMenuEntry> get _sub {
    final index = _openIndex;
    if (index == null || index < 0 || index >= _root.length) {
      return const <BarMenuEntry>[];
    }
    final entry = _root[index];
    final submenu = entry is BarMenuItem ? entry.submenu : null;
    return submenu?.map(_resolve).toList(growable: false) ??
        const <BarMenuEntry>[];
  }

  void _openSubmenu(int index, {bool highlightFirst = false}) {
    final entry = _root[index];
    if (entry is! BarMenuItem || entry.submenu == null || !entry.enabled) {
      return;
    }
    setState(() {
      _openIndex = index;
      _highlight[1] = highlightFirst ? _step(_sub, null, 1) : null;
    });
  }

  void _closeSubmenu() {
    if (_openIndex == null) return;
    setState(() {
      _openIndex = null;
      _highlight[1] = null;
    });
  }

  void _hover(int level, int? index) {
    if (_blink != null) return;
    if (_highlight[level] != index) {
      setState(() => _highlight[level] = index);
    }
    if (level != 0) return;
    _hoverOpen?.cancel();
    if (index == null || index == _openIndex) return;
    final entry = _root[index];
    final hasSub = entry is BarMenuItem && entry.submenu != null;
    _hoverOpen = Timer(Duration(milliseconds: hasSub ? 90 : 220), () {
      if (!mounted || _highlight[0] != index) return;
      hasSub ? _openSubmenu(index) : _closeSubmenu();
    });
  }

  /// Blinks the chosen row once, the way a Mac menu confirms a pick, then
  /// closes and runs the action.
  Future<void> _activate(int level, int index) async {
    final list = level == 0 ? _root : _sub;
    final entry = list[index];
    if (entry is! BarMenuItem || !entry.selectable || _blink != null) return;
    if (entry.submenu != null) {
      _openSubmenu(index);
      return;
    }
    setState(() {
      _highlight[level] = null;
      _blink = index;
    });
    await Future<void>.delayed(const Duration(milliseconds: 60));
    if (!mounted) return;
    setState(() => _highlight[level] = index);
    await Future<void>.delayed(const Duration(milliseconds: 70));
    if (!mounted) return;
    widget.close();
    entry.onSelected?.call();
  }

  int? _step(List<BarMenuEntry> list, int? from, int delta) {
    if (list.isEmpty) return null;
    var index = from ?? (delta > 0 ? -1 : list.length);
    for (var tries = 0; tries < list.length; tries++) {
      index = (index + delta) % list.length;
      if (index < 0) index += list.length;
      final entry = list[index];
      if (entry is BarMenuItem && entry.selectable) return index;
    }
    return from;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final level = _openIndex != null && _highlight[1] != null ? 1 : 0;
    final list = level == 0 ? _root : _sub;
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      final delta = key == LogicalKeyboardKey.arrowDown ? 1 : -1;
      setState(() => _highlight[level] = _step(list, _highlight[level], delta));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      final index = _highlight[0];
      if (level == 0 && index != null) {
        _openSubmenu(index, highlightFirst: true);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _closeSubmenu();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      final index = _highlight[level];
      if (index != null) _activate(level, index);
      return KeyEventResult.handled;
    }
    final character = event.character?.toLowerCase();
    if (character != null && character.trim().isNotEmpty) {
      // Letters typed in quick succession spell out a prefix.
      final now = DateTime.now();
      final fresh =
          now.difference(_typedAt) > const Duration(milliseconds: 900);
      _typed = fresh ? character : _typed + character;
      _typedAt = now;
      for (var index = 0; index < list.length; index++) {
        final entry = list[index];
        if (entry is BarMenuItem &&
            entry.selectable &&
            entry.label.toLowerCase().startsWith(_typed)) {
          setState(() => _highlight[level] = index);
          return KeyEventResult.handled;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  GlobalKey _rowKeyFor(int index) =>
      _rowKeys.putIfAbsent(index, GlobalKey.new);

  @override
  Widget build(BuildContext context) {
    final scene = MediaQuery.sizeOf(context);
    const margin = 6.0;
    final anchor = KitLayerSpace.rectIn(context, widget.anchor);
    final rootMaxHeight = scene.height - margin * 2;
    final compactMac = KitStyle.of(context).chrome.barMenuCompact;
    final metrics =
        widget.metrics ??
        (compactMac ? BarMenuMetrics.macBar : const BarMenuMetrics());
    final openRowKey = _openIndex == null ? null : _rowKeyFor(_openIndex!);

    final root = _MenuCard(
      key: _rootKey,
      entries: _root,
      highlight: _highlight[0],
      openIndex: _openIndex,
      maxHeight: rootMaxHeight,
      flushWithoutLeading:
          widget.flushWithoutLeading || metrics.flushWithoutLeading,
      metrics: metrics,
      onClose: widget.close,
      onHover: (index) => _hover(0, index),
      onTap: (index) => _activate(0, index),
      rowKeyFor: _rowKeyFor,
    );

    final sub = _sub;
    return Focus(
      focusNode: _focus,
      onKeyEvent: _onKey,
      child: KitSwell(
        alignment: Alignment.topLeft,
        fadeOnly: true,
        child: CustomMultiChildLayout(
          delegate: _MenuLayout(
            anchor: anchor,
            vertical: widget.vertical,
            fromRight: widget.fromRight,
            margin: margin,
            gap: compactMac ? 1.0 : 4.0,
            inset: metrics.inset,
            minWidth: widget.minWidth ?? metrics.minWidth,
            maxWidth: metrics.maxWidth,
            hasSub: sub.isNotEmpty,
            anchorMode: widget.anchorMode,
            openRowKey: openRowKey,
            rootKey: _rootKey,
          ),
          children: <Widget>[
            LayoutId(id: 0, child: root),
            if (sub.isNotEmpty)
              LayoutId(
                id: 1,
                child: _MenuCard(
                  key: ValueKey<int?>(_openIndex),
                  entries: sub,
                  highlight: _highlight[1],
                  openIndex: null,
                  maxHeight: rootMaxHeight,
                  appear: true,
                  metrics: metrics,
                  onClose: widget.close,
                  onHover: (index) => _hover(1, index),
                  onTap: (index) => _activate(1, index),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MenuLayout extends MultiChildLayoutDelegate {
  _MenuLayout({
    required this.anchor,
    required this.vertical,
    required this.fromRight,
    required this.margin,
    this.gap = 4.0,
    required this.inset,
    required this.minWidth,
    required this.maxWidth,
    required this.hasSub,
    required this.openRowKey,
    required this.rootKey,
    this.anchorMode = BarMenuAnchor.belowStart,
  });

  final Rect anchor;
  final bool vertical;
  final bool fromRight;
  final double margin;
  final double gap;
  final double inset;
  final double minWidth;
  final double maxWidth;
  final bool hasSub;
  final GlobalKey? openRowKey;
  final GlobalKey rootKey;
  final BarMenuAnchor anchorMode;

  bool _isDescendantOf(RenderObject child, RenderObject ancestor) {
    RenderObject? current = child;
    while (current != null) {
      if (identical(current, ancestor)) return true;
      current = current.parent;
    }
    return false;
  }

  /// Resolves the open parent row's top edge in this layout's coordinate space
  /// synchronously after [layoutChild(0, ...)] completes, eliminating the
  /// one-frame jump caused by post-frame rect measurement.
  double? _resolveOpenRowTop(double rootTop) {
    final rowRender = openRowKey?.currentContext?.findRenderObject();
    final rootRender = rootKey.currentContext?.findRenderObject();
    if (rowRender is! RenderBox ||
        rootRender is! RenderBox ||
        !rowRender.attached ||
        !rootRender.attached ||
        !rowRender.hasSize ||
        !rootRender.hasSize ||
        !_isDescendantOf(rowRender, rootRender)) {
      return null;
    }
    final offset = rowRender.localToGlobal(Offset.zero, ancestor: rootRender);
    if (!offset.dy.isFinite) return null;
    return rootTop + offset.dy;
  }

  @override
  void performLayout(Size size) {
    final loose = BoxConstraints(
      minWidth: minWidth,
      maxWidth: math.min(maxWidth, size.width - margin * 2),
      maxHeight: size.height - margin * 2,
    );
    final root = layoutChild(0, loose);
    // The menu's place comes from the kit, so a menu and the bar's popovers
    // agree on margins and on how they follow their item; the item's rect is
    // all this delegate knows and all the rule needs.
    final KitMenuPlace place;
    if (anchorMode == BarMenuAnchor.pointerCorner) {
      // macOS context menus: the pointer starts on the menu's top-left corner
      // and the menu grows down-right. If the menu would run past the right
      // edge it flips, putting the pointer on the top-right corner; if it
      // would run past the bottom it slides up to stay on screen.
      final maxX = math.max(margin, size.width - root.width - margin);
      final maxY = math.max(margin, size.height - root.height - margin);
      var x = anchor.left;
      if (x + root.width > size.width - margin) x = anchor.left - root.width;
      var y = anchor.top;
      if (y + root.height > size.height - margin) y = maxY;
      place = KitMenuPlace(
        x.clamp(margin, maxX).toDouble(),
        y.clamp(margin, maxY).toDouble(),
      );
    } else {
      place = kitMenuPlace(
        sceneWidth: size.width,
        sceneHeight: size.height,
        anchorLeft: anchor.left,
        anchorTop: anchor.top,
        anchorRight: anchor.right,
        anchorBottom: anchor.bottom,
        width: root.width,
        height: root.height,
        vertical: vertical,
        fromRight: fromRight,
        margin: margin,
        gap: gap,
        sideGap: 6,
        sideLift: inset,
      );
    }
    final x = place.left;
    final y = place.top;
    positionChild(0, Offset(x, y));

    if (!hasSub || !hasChild(1)) return;
    final sub = layoutChild(1, loose);
    final rowTop = _resolveOpenRowTop(y) ?? y;
    var sx = x + root.width - 3;
    if (sx + sub.width > size.width - margin) sx = x - sub.width + 3;
    var sy = rowTop - inset;
    sx = sx.clamp(margin, math.max(margin, size.width - sub.width - margin));
    sy = sy.clamp(margin, math.max(margin, size.height - sub.height - margin));
    positionChild(1, Offset(sx, sy));
  }

  @override
  bool shouldRelayout(_MenuLayout oldDelegate) => true;
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({
    required this.entries,
    required this.highlight,
    required this.openIndex,
    required this.maxHeight,
    required this.onHover,
    required this.onTap,
    this.flushWithoutLeading = false,
    this.rowKeyFor,
    this.onClose,
    this.appear = false,
    this.metrics,
    super.key,
  });

  final List<BarMenuEntry> entries;
  final int? highlight;
  final int? openIndex;
  final double maxHeight;
  final bool flushWithoutLeading;
  final ValueChanged<int?> onHover;
  final ValueChanged<int> onTap;
  final GlobalKey Function(int index)? rowKeyFor;
  final VoidCallback? onClose;
  final bool appear;
  final BarMenuMetrics? metrics;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final hasLead = entries.any(
      (entry) =>
          entry is BarMenuItem &&
          (entry.icon != null || entry.leading != null || entry.checked),
    );
    final style = KitStyle.of(context);
    final isMacLiquid =
        style.surfaceMode == KitSurfaceMode.liquidGlass &&
        !style.usesSystemGlass;
    final m = metrics ?? const BarMenuMetrics();
    final isDark = theme.brightness == Brightness.dark;
    final defaultFloor = isMacLiquid
        ? 0.0
        : (isDark ? 0.56 : 0.68);
    final customFloor = isDark ? m.minOpacityDark : m.minOpacityLight;
    Widget card = ShellInputRegion(
      debugLabel: appear ? 'BarSubMenuCard' : 'BarMenuCard',
      pointerPolicy: ShellPointerPolicy.childBounds,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        child: KitCard(
          radius: m.radius,
          tier: KitTier.menu,
          elevation: 0.9,
          minOpacity: customFloor ?? defaultFloor,
          child: MouseRegion(
            onExit: (_) => onHover(openIndex),
            child: IntrinsicWidth(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(m.inset),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (var index = 0; index < entries.length; index++)
                      switch (entries[index]) {
                        BarMenuSeparator() => _Separator(metrics: m),
                        BarMenuHeader(:final label) => _Header(label: label),
                        BarMenuTagRow(
                          :final swatches,
                          :final onSelect,
                          :final idleCaption,
                        ) =>
                          _TagSwatchRow(
                            swatches: swatches,
                            idleCaption: idleCaption,
                            metrics: m,
                            onHoverStart: () => onHover(null),
                            onSelect: (id) {
                              onClose?.call();
                              onSelect(id);
                            },
                          ),
                        final BarMenuItem item => _Row(
                          key: rowKeyFor?.call(index),
                          item: item,
                          metrics: m,
                          lead:
                              hasLead &&
                              (!flushWithoutLeading ||
                                  item.leading != null ||
                                  item.icon != null ||
                                  item.checked),
                          active: highlight == index || openIndex == index,
                          onHover: () => onHover(index),
                          onTap: () => onTap(index),
                        ),
                      },
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (appear) {
      card = TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: KitMotion.duration(context, KitMotion.tap),
        curve: KitMotion.outCubic,
        builder: (context, t, child) => Transform.scale(
          scale: 0.96 + 0.04 * t,
          alignment: Alignment.topLeft,
          child: child,
        ),
        child: card,
      );
    }
    return card;
  }
}

class _Separator extends StatelessWidget {
  const _Separator({this.metrics});

  final BarMenuMetrics? metrics;

  @override
  Widget build(BuildContext context) {
    final m = metrics ?? const BarMenuMetrics();
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: m.separatorInset,
        vertical: m.separatorPadding,
      ),
      child: SizedBox(
        height: 1,
        child: ColoredBox(color: context.shellTheme.colors.hairline),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 5, 10, 3),
      child: Text(
        label,
        style: BarType.caption.copyWith(
          fontWeight: FontWeight.w600,
          color: context.shellTheme.colors.textTertiary,
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.item,
    required this.lead,
    required this.active,
    required this.onHover,
    required this.onTap,
    this.metrics,
    super.key,
  });

  final BarMenuItem item;
  final bool lead;
  final bool active;
  final VoidCallback onHover;
  final VoidCallback onTap;
  final BarMenuMetrics? metrics;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final m = metrics ?? const BarMenuMetrics();
    final lit = active && item.selectable;
    final row = KitStyle.of(context)
        .menuRow(theme, hot: lit, enabled: item.enabled);
    final ink = row.ink;
    final dim = row.dim;

    Widget? leading;
    if (item.checked) {
      leading = BarGlyph(BarIcons.checkmark, size: 12, color: ink);
    } else if (item.leading != null) {
      leading = item.leading;
    } else if (item.icon != null) {
      // Idle tinted icons display their semantic color (red bin, orange
      // compress, green extract); when highlighted on the accent fill they
      // switch to the contrasting row ink for legibility.
      final glyphColor = item.tint == null
          ? ink
          : (lit
                ? ink
                : (item.enabled
                      ? item.tint!
                      : item.tint!.withValues(alpha: 0.42)));
      leading = BarGlyph(item.icon!, size: 15, color: glyphColor);
    }

    final showShortcut = item.shortcut != null && m.showShortcuts;

    return MouseRegion(
      cursor: item.selectable ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => onHover(),
      onHover: (_) {
        if (!active) onHover();
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => onHover(),
        onTap: item.selectable ? onTap : null,
        child: Container(
          height: m.rowHeight,
          padding: EdgeInsets.symmetric(horizontal: m.horizontalPadding),
          decoration: BoxDecoration(
            color: row.fill,
            borderRadius: BorderRadius.circular(
              KitStyle.of(context).corner(m.rowRadius),
            ),
          ),
          child: Row(
            children: <Widget>[
              if (lead)
                SizedBox(
                  width: m.leadingWidth,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(width: 16, height: 16, child: leading),
                  ),
                ),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.menuRow.copyWith(color: ink),
                ),
              ),
              if (item.badge != null)
                Container(
                  margin: const EdgeInsets.only(left: 16),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  height: 18,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: ink.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(
                      KitStyle.of(context).pill(18),
                    ),
                  ),
                  child: Text(
                    item.badge!,
                    style: BarType.caption.copyWith(
                      fontWeight: FontWeight.w600,
                      color: ink.withValues(alpha: 0.85),
                    ),
                  ),
                ),
              if (showShortcut)
                Padding(
                  padding: EdgeInsets.only(left: m.shortcutGap),
                  child: Text(
                    item.shortcut!,
                    style: BarType.shortcut.copyWith(color: dim),
                  ),
                ),
              if (item.submenu != null)
                Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: BarGlyph(BarIcons.chevronRight, size: 11, color: ink),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TagSwatchRow extends StatefulWidget {
  const _TagSwatchRow({
    required this.swatches,
    required this.idleCaption,
    required this.metrics,
    required this.onSelect,
    required this.onHoverStart,
  });

  final List<BarMenuTagSwatch> swatches;
  final String? idleCaption;
  final BarMenuMetrics metrics;
  final ValueChanged<String> onSelect;
  final VoidCallback onHoverStart;

  @override
  State<_TagSwatchRow> createState() => _TagSwatchRowState();
}

class _TagSwatchRowState extends State<_TagSwatchRow> {
  int? _hovered;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final isDark = theme.brightness == Brightness.dark;
    final hoveredSwatch =
        (_hovered != null && _hovered! >= 0 && _hovered! < widget.swatches.length)
        ? widget.swatches[_hovered!]
        : null;
    final caption = hoveredSwatch?.hoverLabel ?? widget.idleCaption;
    return MouseRegion(
      onEnter: (_) => widget.onHoverStart(),
      onExit: (_) {
        if (_hovered != null) setState(() => _hovered = null);
      },
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          widget.metrics.horizontalPadding,
          5,
          widget.metrics.horizontalPadding,
          4,
        ),
        child: Row(
          children: <Widget>[
            for (var i = 0; i < widget.swatches.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 3),
              _buildDot(widget.swatches[i], i, isDark),
            ],
            const SizedBox(width: 6),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  caption ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.caption.copyWith(
                    color: hoveredSwatch != null
                        ? theme.colors.textPrimary
                        : theme.colors.textSecondary,
                    fontWeight: hoveredSwatch != null
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDot(BarMenuTagSwatch swatch, int index, bool isDark) {
    final hovered = _hovered == index;
    final showHalo = swatch.active || hovered;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = index),
      onExit: (_) {
        if (_hovered == index) setState(() => _hovered = null);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onSelect(swatch.id),
        child: SizedBox(
          width: 22,
          height: 22,
          child: Center(
            child: AnimatedScale(
              scale: hovered ? 1.18 : 1.0,
              duration: const Duration(milliseconds: 90),
              curve: Curves.easeOutCubic,
              child: Container(
                width: 15,
                height: 15,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: swatch.color,
                  border: Border.all(
                    color: isDark
                        ? const Color(0x28FFFFFF)
                        : const Color(0x1E000000),
                    width: 0.6,
                  ),
                  boxShadow: showHalo
                      ? <BoxShadow>[
                          BoxShadow(
                            color: swatch.color.withValues(
                              alpha: swatch.active ? 0.44 : 0.34,
                            ),
                            blurRadius: 1.5,
                            spreadRadius: 2.0,
                          ),
                        ]
                      : null,
                ),
                child: swatch.active
                    ? const Center(
                        child: Icon(
                          Icons.check_rounded,
                          size: 9.5,
                          color: Colors.white,
                        ),
                      )
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
