import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/rendering.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/kit_glass.dart';
import 'package:denial_module_engine/kit_host.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/glass_card.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show KitModPanelCallbacks, KitModPanelScope, KitModRenderer;
import 'package:denial_module_engine/kit_module_schema.dart'
    show KitModHost, kitModules;
import 'package:denial_module_engine/preset_panel_packs.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_settings.dart'
    show openKitSettingsPage, showKitSettings;
import 'package:denial_design/kit_springs.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_icons.dart';
import '../bar_panel.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import 'package:denial_design/kit_typography.dart';
import '../debug_remote.dart';
import '../l10n.dart';
import 'package:denial_design/mac_kit.dart';
import 'nc_card.dart';
import 'nc_motion.dart';
import 'nc_parts.dart';
import 'package:denial_design/tile_grid.dart';
import 'widget_gallery.dart';
import 'widgets.dart';
import 'world_clock_card.dart';

double get notificationCenterWidth => NcLook.layout.width;

/// Opens the column of notifications and widgets at the bar's far end. There
/// is no slab under it: every card and every widget is a piece of its own on
/// the wallpaper, which is dimmed behind the column so the text reads.
///
/// Non-macOS shell archetypes open their native Notification Centre layout:
/// - GNOME: centered-clock dual-pane Notifications (left + DND) & Calendar (right)
/// - Windows 11: bottom-right Fluent Notifications + collapsible Calendar card
/// - Omarchy / COSMIC / HyprPanel / Material / Noctalia / Caelestia / Plasma / Ax-Shell:
///   framed anchored panel matching the active look's chrome & palette.
void showNotificationCenter({
  required WidgetRef ref,
  required ShellServices services,
  required PanelEdge side,
  required double barHeight,
  GlobalKey? anchor,
  bool notifications = true,
  bool widgets = true,
  String panelId = 'clock',
}) {
  if (closeKitPanel(panelId)) return;
  final style = kitStyle.value;
  final arch = style.archetype;
  final ncLayout = style.ncLayout;
  final explicitLayout = style.look.ncLayout;
  final anchorRect = anchor == null ? null : kitSceneRect(anchor);
  final fallbackCanvas =
      Offset.zero & (MediaQuery.maybeSizeOf(ref.context) ?? const Size(1440, 900));
  final out = kitOutputAt(
    ref.read(displayLayoutProvider),
    anchorRect?.center,
    fallbackCanvas,
  );
  final sceneWidth = out.rect.width;

  final isTaskbarDenial =
      kitBarModeInForce == KitBarMode.hidden && arch == KitShellArchetype.denial;
  final useDeclarativeNc =
      ncLayout == KitNcLayout.dualPane ||
      ncLayout == KitNcLayout.bottomCard ||
      ncLayout == KitNcLayout.sideDrawer ||
      (ncLayout != KitNcLayout.floatingColumn &&
          PresetPanelPacks.hasUserNotificationCenterOverride(arch)) ||
      (explicitLayout == null &&
          (arch.usesFramedNotificationCenter ||
              arch == KitShellArchetype.cutefish ||
              isTaskbarDenial));

  if (useDeclarativeNc) {
    final pack = PresetPanelPacks.resolveNotificationCenter(arch);
    final explicitPlacement = style.ncPlacement;
    final effectivePlacement = switch (explicitPlacement) {
      KitNcPlacement.sideDrawer => PresetNcPlacement.sideDrawer,
      KitNcPlacement.centered => PresetNcPlacement.centred,
      KitNcPlacement.clock || KitNcPlacement.trailing => PresetNcPlacement.clock,
      null => switch (ncLayout) {
        KitNcLayout.sideDrawer => PresetNcPlacement.sideDrawer,
        KitNcLayout.dualPane => PresetNcPlacement.centred,
        KitNcLayout.bottomCard => PresetNcPlacement.clock,
        _ => pack.placement,
      },
    };
    Widget buildDeclarativeBody(BuildContext context, VoidCallback close) =>
        KitModPanelScope(
          callbacks: KitModPanelCallbacks(
            onClose: close,
            onSettings: () {
              close();
              showKitSettings(ref: ref);
            },
            onEditPanel: () {
              PresetPanelPacks.cloneNotificationCenterToUser(arch);
              close();
              openKitSettingsPage('shell.modules');
            },
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: KitModRenderer(
              spec: pack.spec,
              host: effectivePlacement == PresetNcPlacement.sideDrawer &&
                      pack.spec.hosts.contains(KitModHost.drawer)
                  ? KitModHost.drawer
                  : KitModHost.controlCenter,
            ),
          ),
        );

    if (effectivePlacement == PresetNcPlacement.sideDrawer) {
      final drawerW = math.min(pack.width, sceneWidth - 24);
      showKitLayer(
        ref: ref,
        keyName: kitPanelKey,
        panelId: panelId,
        open: KitMotion.settle,
        close: KitMotion.enter,
        builder: (context, close) => Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              12,
              side == PanelEdge.top ? barHeight + 10 : 12,
              12,
              side == PanelEdge.bottom ? barHeight + 10 : 12,
            ),
            child: SizedBox(
              width: drawerW,
              child: GlassCard(
                radius: style.corner(18),
                tier: KitTier.popover,
                child: SingleChildScrollView(
                  child: buildDeclarativeBody(context, close),
                ),
              ),
            ),
          ),
        ),
      );
      return;
    }

    if (anchor != null) {
      showBarPanel(
        ref: ref,
        panelId: panelId,
        anchor: anchor,
        side: side,
        barHeight: barHeight,
        gap: style.panelStyle == KitPanelStyle.attached ? 0 : null,
        placement: explicitPlacement == KitNcPlacement.trailing
            ? BarPanelAnchor.trailing
            : effectivePlacement == PresetNcPlacement.centred
            ? BarPanelAnchor.centred
            : BarPanelAnchor.clock,
        frameless: pack.frameless || ncLayout == KitNcLayout.bottomCard,
        width: math.min(pack.width, sceneWidth - 16),
        builder: buildDeclarativeBody,
      );
      return;
    }
  }

  if (anchor != null &&
      (ncLayout == KitNcLayout.framedPanel ||
          NcMotion.hangs(square: style.square, anchored: true))) {
    final ncShowDnd =
        ref.read(barSettingsProvider).value?.ncShowDndToggle ?? true;
    final showDnd = ncShowDnd && arch.notificationCenterShowsDnd;
    final includeWidgets = widgets && arch.notificationCenterShowsWidgets;
    final placement = arch.centersNotificationCenter
        ? BarPanelAnchor.sceneCenter
        : arch.anchorsNotificationCenterAtClock
        ? BarPanelAnchor.clock
        : BarPanelAnchor.centred;
    showBarPanel(
      ref: ref,
      panelId: panelId,
      anchor: anchor,
      side: side,
      barHeight: barHeight,
      gap: arch.centersNotificationCenter
          ? -2
          : style.panelStyle == KitPanelStyle.attached
          ? 0
          : null,
      placement: placement,
      width: NcMotion.hangWidth(
        plate: NcLook.layout.width,
        reach: NcCard.reach,
        sceneWidth: sceneWidth,
      ),
      builder: (context, close) => _Column(
        services: services,
        side: side,
        barHeight: barHeight,
        notifications: notifications,
        widgets: includeWidgets,
        framed: true,
        showDndToggle: showDnd,
        onClose: close,
      ),
    );
    return;
  }
  showKitLayer(
    ref: ref,
    keyName: kitPanelKey,
    panelId: panelId,
    // The column goes out on a spring, so it says when it is gone; the
    // durations only time the layer's own progress, which nothing here draws.
    contentEndsClose: true,
    open: KitMotion.settle,
    close: KitMotion.enter,
    builder: (context, close) => _Column(
      services: services,
      side: side,
      barHeight: barHeight,
      notifications: notifications,
      widgets: widgets,
      onClose: close,
    ),
  );
}

/// A row on its way out: how long it waits, and whether it has already been
/// dragged out of sight.
typedef _Going = ({Duration delay, bool swiped});

class _Column extends ConsumerStatefulWidget {
  const _Column({
    required this.services,
    required this.side,
    required this.barHeight,
    required this.notifications,
    required this.widgets,
    required this.onClose,
    this.framed = false,
    this.showDndToggle,
  });

  /// Hung in a framed panel under a bar item; see [NcHost.framed].
  final bool framed;

  /// Explicit override for DND switch visibility (`null` follows
  /// [BarSettings.ncShowDndToggle]).
  final bool? showDndToggle;
  final ShellServices services;
  final PanelEdge side;
  final double barHeight;
  final bool notifications;
  final bool widgets;
  final VoidCallback onClose;

  @override
  ConsumerState<_Column> createState() => _ColumnState();
}

class _ColumnState extends ConsumerState<_Column>
    with TickerProviderStateMixin
    implements NcHost {
  /// The column on screen and where its slide is. One opened in the frame
  /// another is taken down, as when the bar's item is pressed again while
  /// the column leaves, carries on from there instead of starting over from
  /// the edge.
  static _ColumnState? _live;
  static double _liveValue = 0;
  static double _liveVelocity = 0;

  late final DesktopNotificationsController _controller;

  // ── The slide ──
  late final KitSpring _slide = KitSpring(0, ncSpring(NcMotion.slide));
  late final KitSprings _springs = KitSprings(this, <KitSpring>[_slide]);
  final ValueNotifier<Offset> _shift = ValueNotifier<Offset>(Offset.zero);

  /// How far in the column is, for the dimming behind it.
  final ValueNotifier<double> _shown = ValueNotifier<double>(0);

  /// Whether cards blur what is behind them: enabled from frame 0 inside the
  /// column's single [BackdropGroup] so cards and widgets slide in with their
  /// final glass material and never flash or jump after landing.
  final ValueNotifier<bool> _glass = ValueNotifier<bool>(true);
  Animation<double>? _layer;
  VoidCallback? _finish;
  double _travel = NcLook.layout.width + NcCard.reach * 2 + 24;
  bool _opened = false;
  bool _closing = false;

  // ── What is shown ──
  /// The older stacks are listed too, after a press on the pill that stood
  /// for them.
  bool _all = false;
  bool _editing = false;
  late bool _ready = widget.framed;
  bool _readScheduled = false;
  List<DesktopNotificationGroup> _groups = const <DesktopNotificationGroup>[];
  final Set<String> _seen = <String>{};
  final Set<String> _fresh = <String>{};
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String? _appFilter;
  final Set<String> _collapsedGroups = <String>{};

  // ── What is leaving ──
  final Map<String, _Going> _groupsGoing = <String, _Going>{};
  final Map<int, _Going> _cardsGoing = <int, _Going>{};
  bool _clearing = false;
  Timer? _clearTimer;

  // ── Keyboard ──
  final ValueNotifier<bool> _keys = ValueNotifier<bool>(false);
  final FocusScopeNode _scope = FocusScopeNode(debugLabel: 'nc');
  final Map<int, FocusNode> _nodes = <int, FocusNode>{};
  final ScrollController _scroll = ScrollController();

  // ── The menu of a card's further actions ──
  final GlobalKey _sceneKey = GlobalKey();
  ({Rect anchor, List<NcMenuItem> items})? _menu;
  FocusNode? _menuReturn;

  ShellServices get services => widget.services;
  PanelEdge get side => widget.side;
  double get barHeight => widget.barHeight;
  bool get notifications => widget.notifications;
  bool get widgets => widget.widgets;
  VoidCallback get onClose => widget.onClose;

  @override
  bool get framed => widget.framed;

  void _onWidgetsMetaChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _controller = ref.read(desktopNotificationsProvider.notifier);
    debugCommand.addListener(_debug);
    kitWidgetStyle.addListener(_onWidgetsMetaChanged);
    kitWidgetRegistry.addListener(_onWidgetsMetaChanged);
    if (framed) {
      // The panel that frames it does the coming and going.
      _slide.value = 1;
    } else {
      _slide
        ..value = _liveValue.clamp(0.0, 1.0)
        ..velocity = _liveVelocity;
      _live = this;
    }
    _springs
      ..addListener(_place)
      ..onRest = _rested;
    // Place the column off-screen synchronously before frame 0 paints so
    // CompositedTranslation never flashes one frame at Offset.zero.
    _place();
    // The spring starts once the first frame is out. That frame builds the
    // column, the heaviest one there is, and a motion that begins inside it
    // would spend its opening on a frame nobody sees move.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _opened = true;
      if (!_ready) setState(() => _ready = true);
      _springs.kick(reduceMotion: KitMotion.reduced(context));
      _scope.requestFocus();
      final first = _focusable().firstOrNull;
      if (first != null) _nodes[first]?.requestFocus();
    });
  }

  KitLayer? _hostLayer;

  bool _handleBack() {
    if (_menu != null) {
      _closeMenu();
      return true;
    }
    if (_editing) {
      setState(() => _editing = false);
      return true;
    }
    return false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final layer = KitLayer.of(context);
    if (_hostLayer != layer) {
      _hostLayer?.interceptBack?.call(null);
      _hostLayer = layer;
      layer.interceptBack?.call(_handleBack);
    }
    _finish = layer.finish;
    if (layer.animation != _layer) {
      _layer?.removeStatusListener(_onStatus);
      _layer = layer.animation..addStatusListener(_onStatus);
      _slide.target = layer.animation.status == AnimationStatus.reverse ? 0 : 1;
    }
  }

  @override
  void dispose() {
    _hostLayer?.interceptBack?.call(null);
    debugCommand.removeListener(_debug);
    kitWidgetStyle.removeListener(_onWidgetsMetaChanged);
    kitWidgetRegistry.removeListener(_onWidgetsMetaChanged);
    _layer?.removeStatusListener(_onStatus);
    _clearTimer?.cancel();
    if (_live == this) {
      _live = null;
      // Kept until this frame is over, for a column that replaces this one.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_live == null) {
          _liveValue = 0;
          _liveVelocity = 0;
        }
      });
    }
    // What the user cleared just before closing is still cleared.
    final controller = _controller;
    final all = _clearing;
    final groups = _groupsGoing.keys.toList();
    final cards = _cardsGoing.keys.toList();
    if (all || groups.isNotEmpty || cards.isNotEmpty) {
      scheduleMicrotask(() {
        if (all) {
          controller.clearAll();
          return;
        }
        groups.forEach(controller.dismissGroupFromHistory);
        cards.forEach(controller.dismissFromHistory);
      });
    }
    _springs.dispose();
    _shift.dispose();
    _shown.dispose();
    _glass.dispose();
    _keys.dispose();
    _scope.dispose();
    _scroll.dispose();
    _searchCtrl.dispose();
    closeKitDialog(widgetGalleryDialogKey);
    super.dispose();
  }

  // ── The slide ──

  void _onStatus(AnimationStatus status) {
    final open = switch (status) {
      AnimationStatus.forward => true,
      AnimationStatus.reverse => false,
      _ => null,
    };
    if (open == null) return;
    if (framed) {
      if (_closing == open) setState(() => _closing = !open);
      return;
    }
    // The same spring both ways: a close while the column is still coming in
    // turns it round from where it is, at the speed it has.
    _slide.target = open ? 1 : 0;
    if (_closing == open) setState(() => _closing = !open);
    if (_opened) _springs.kick(reduceMotion: KitMotion.reduced(context));
  }

  void _place() {
    final sign = side == PanelEdge.left ? -1.0 : 1.0;
    _shift.value = Offset(sign * _travel * (1 - _slide.value), 0);
    _shown.value = _slide.value.clamp(0.0, 1.0);
    if (_live == this) {
      _liveValue = _slide.value;
      _liveVelocity = _slide.velocity;
    }
  }

  void _rested() {
    if (_slide.target == 0) {
      if (_live == this) {
        _liveValue = 0;
        _liveVelocity = 0;
      }
      // Reduced motion gets here inside the call that started the close.
      final finish = _finish;
      if (_closing && finish != null) scheduleMicrotask(finish);
    } else if (mounted) {
      // Mark listed notifications as read once the slide settles without
      // triggering a redundant notification if everything is already read.
      if (notifications &&
          _groups.isNotEmpty &&
          ref.read(desktopNotificationsProvider).unreadCount > 0) {
        _controller.markAllRead();
      }
    }
  }

  // ── Debug commands ──

  void _debug() {
    final words = debugWords();
    if (words.isEmpty) return;
    switch (words.first) {
      case 'ncedit':
        setState(() => _editing = !_editing);
      case 'widgets' when words.length > 1:
        _save(words[1].split(','));
      case 'wide' when words.length > 1:
        _resize(words[1]);
    }
  }

  // ── Widgets ──

  void _save(List<String> ids) => ref
      .read(barSettingsProvider.notifier)
      .save((s) => s.copyWith(widgets: ids));

  void _resizeTo(String id, TileSize next) =>
      ref.read(barSettingsProvider.notifier).save((s) {
        final sizes = parseTileSizes(s.tileSizes);
        return s.copyWith(
          tileSizes: writeTileSizes(<String, TileSize>{
            ...sizes,
            widgetSizeKey(id): next,
          }),
        );
      });

  void _resize(String id) {
    final s = ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    final sizes = parseTileSizes(s.tileSizes);
    final spec = kitWidgetRegistry.byId(id);
    if (spec == null || !spec.resizable) return;
    final cur = resolveWidgetSize(id, sizes) ?? spec.defaultSize;
    final next = spec.nextSize(cur);
    _resizeTo(id, TileSize(next.w, next.h));
  }

  void _openGallery(List<String> order) {
    List<String> liveOrder() =>
        ref.read(barSettingsProvider).value?.widgets ?? order;
    showWidgetGalleryDialog(
      ref: ref,
      services: services,
      activeIds: liveOrder(),
      keepPanelOpen: true,
      onAdd: (id, size) {
        _resizeTo(id, TileSize(size.w, size.h));
        final cur = liveOrder();
        if (!cur.contains(id)) {
          _save(<String>[...cur, id]);
        }
      },
      onRemoveFromGrid: (id) {
        final cur = liveOrder();
        _save(<String>[
          for (final other in cur)
            if (other != id) other,
        ]);
      },
      onResizeActive: (id, size) => _resizeTo(id, TileSize(size.w, size.h)),
    );
  }

  void _showWidgetMenu(
    BuildContext context,
    String id,
    Rect anchor,
    List<String> order,
    Map<String, TileSize> sizes,
  ) {
    final spec = kitWidgetRegistry.byId(id);
    if (spec == null) return;
    final cur = resolveWidgetSize(id, sizes) ?? spec.defaultSize;
    final items = <NcMenuItem>[
      if (spec.supportedSizes.length > 1)
        for (final sz in spec.supportedSizes)
          NcMenuItem(
            label:
                '${sz == cur ? '✓ ' : '   '}${context.tr(sz.label)} (${sz.gridLabel})',
            onTap: () => _resizeTo(id, TileSize(sz.w, sz.h)),
          ),
      if (id == 'clock')
        NcMenuItem(
          label: context.tr(
            widgetClockDigital.value ? 'Analog Clock' : 'Digital Clock',
          ),
          onTap: () {
            final next = !widgetClockDigital.value;
            setWidgetClockDigital(next);
            ref
                .read(barSettingsProvider.notifier)
                .save((s) => s.withWidgetOption('clock', 'digital', next));
          },
        ),
      if (id == 'worldclock')
        NcMenuItem(
          label: context.tr('Configure Cities…'),
          onTap: () {
            final opts =
                (ref.read(barSettingsProvider).value ?? BarSettings.defaults)
                    .widgetOptionsFor('worldclock');
            final fromOpts = parseWorldClockCities(opts['cities']);
            showWorldClockCityPickerDialog(
              ref: ref,
              initialCities: fromOpts.isNotEmpty
                  ? fromOpts
                  : worldClockCities.value,
              onSaved: (cities) => ref
                  .read(barSettingsProvider.notifier)
                  .save(
                    (s) => s.withWidgetOption(
                      'worldclock',
                      'cities',
                      worldClockCitiesToJson(cities),
                    ),
                  ),
            );
          },
        ),
      if (spec.isCustom) ...<NcMenuItem>[
        NcMenuItem(
          label: context.tr('Edit Widget'),
          onTap: () {
            widget.onClose();
            showKitSettings(ref: ref);
            openKitSettingsPage('shell.modules');
          },
        ),
        NcMenuItem(
          label: context.tr('Delete Custom Widget'),
          onTap: () {
            _save(<String>[
              for (final other in order)
                if (other != id) other,
            ]);
            kitModules.remove(id);
          },
        ),
      ],
      NcMenuItem(
        label: context.tr(
          KitStyle.of(context).widgetStyle == KitWidgetStyle.glass
              ? 'Use Color Cards'
              : 'Use Glass Cards',
        ),
        onTap: () => kitWidgetStyle.value =
            KitStyle.of(context).widgetStyle == KitWidgetStyle.glass
            ? KitWidgetStyle.color
            : KitWidgetStyle.glass,
      ),
      NcMenuItem(
        label: context.tr(_editing ? 'Done' : 'Edit Widgets'),
        onTap: () => setState(() => _editing = !_editing),
      ),
      NcMenuItem(
        label: context.tr('Remove Widget'),
        onTap: () => _save(<String>[
          for (final other in order)
            if (other != id) other,
        ]),
      ),
    ];
    showMenu(anchor, items);
  }

  List<Widget> _widgets(BuildContext context, double width) {
    final theme = context.shellTheme;
    final wStyle = KitStyle.of(context).widgetStyle;
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final sizes = parseTileSizes(settings.tileSizes);
    final order = settings.widgets;
    final columns = settings.ncWidgetColumns.clamp(
      BarMetric.ncWidgetColumnsMin,
      BarMetric.ncWidgetColumnsMax,
    );
    final shown = <String>[
      for (final id in order)
        if (widgetTileSize(id, sizes) != null) id,
    ];
    const gap = NcMotion.widgetGap;
    final cellW = columns == NcMotion.widgetColumns
        ? NcMotion.widgetCell(width)
        : math.max(0.0, (width - (columns - 1) * gap) / columns);
    final cellH = columns == 1
        ? NcMotion.widgetCell(width)
        : (columns == 3 ? math.max(cellW, 148.0) : cellW);
    final cell = Size(cellW, cellH);
    final Widget grid;
    if (_ready) {
      grid = TileGrid(
        tiles: <Tile>[
          for (final id in shown)
            Tile(
              id: id,
              size: widgetTileSize(id, sizes)!,
              supportedSizes: widgetSupportedTileSizes(id),
              onResize: widgetResizable(id) ? () => _resize(id) : null,
              onResizeTo: widgetResizable(id)
                  ? (next) => _resizeTo(id, next)
                  : null,
              onSecondaryTap: (anchor) =>
                  _showWidgetMenu(context, id, anchor, order, sizes),
              child: _Surface(
                fill: widgetPlate(id, theme, style: wStyle),
                child: buildBarWidget(
                  id,
                  services,
                  cellW,
                  size: resolveWidgetSize(id, sizes)!,
                  widgetStyle: wStyle,
                  options: settings.widgetOptionsFor(id),
                  onOptionsChanged: (next) => ref
                      .read(barSettingsProvider.notifier)
                      .save((s) => s.withWidgetOptions(id, next)),
                  onClosePanel: onClose,
                ),
              ),
            ),
        ],
        columns: columns,
        cell: cell,
        gap: gap,
        editing: _editing,
        onRequestEdit: () => setState(() => _editing = true),
        onReorder: _save,
        onRemove: (id) => _save(<String>[
          for (final other in order)
            if (other != id) other,
        ]),
      );
    } else {
      // The widgets come one frame after the column, so the frame that
      // opens it is only the cards. Their room is kept, so nothing moves
      // when they arrive.
      final rows = packTiles(<TileSize>[
        for (final id in shown) widgetTileSize(id, sizes)!,
      ], columns).rows;
      final placeholderH = rows <= 0
          ? 0.0
          : rows * cell.height + (rows - 1) * gap;
      grid = SizedBox(height: placeholderH);
    }
    return <Widget>[
      grid,
      const SizedBox(height: 14),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          if (_editing) ...<Widget>[
            NcChip(
              label: context.tr('+ Widget'),
              large: true,
              onTap: () => _openGallery(order),
            ),
            const SizedBox(width: 8),
            NcChip(
              label: context.tr('Reset'),
              large: true,
              onTap: () {
                ref.read(barSettingsProvider.notifier).save((s) {
                  final keptSizes = <String>[
                    for (final entry in s.tileSizes)
                      if (!entry.startsWith('w.')) entry,
                  ];
                  return s.copyWith(
                    widgets: defaultWidgets,
                    tileSizes: keptSizes,
                  );
                });
              },
            ),
            const SizedBox(width: 8),
          ],
          NcChip(
            label: context.tr(_editing ? 'Done' : 'Edit Widgets'),
            large: true,
            onTap: () => setState(() => _editing = !_editing),
          ),
          const SizedBox(width: 8),
          // Closes the column, as a press on the wallpaper does.
          NcDot(extent: _floatDot, floating: true, onTap: onClose),
        ],
      ),
    ];
  }

  // ── Clearing ──

  void _clearGroup(String key, bool swiped) {
    if (_groupsGoing.containsKey(key)) return;
    setState(() => _groupsGoing[key] = (delay: Duration.zero, swiped: swiped));
    _keepFocus();
  }

  void _groupGone(String key) {
    // Clear All takes everything at once when its last row has gone.
    if (_clearing || !_groupsGoing.containsKey(key)) return;
    _controller.dismissGroupFromHistory(key);
    // A group its sender does not let go is still listed after this, and
    // comes back into its place.
    setState(() => _groupsGoing.remove(key));
  }

  void _clearCard(int id, bool swiped) {
    if (_cardsGoing.containsKey(id)) return;
    setState(() => _cardsGoing[id] = (delay: Duration.zero, swiped: swiped));
    _keepFocus();
  }

  void _cardGone(int id) {
    if (_clearing || !_cardsGoing.containsKey(id)) return;
    _controller.dismissFromHistory(id);
    setState(() => _cardsGoing.remove(id));
  }

  /// Clears the list one row after another, top first, and tells the store
  /// once the last has gone. Rows the list has not built have nothing to
  /// play, so the wait is timed rather than counted.
  void _clearAll() {
    final leaving = <DesktopNotificationGroup>[
      for (final group in _groups)
        if (group.clearable && !_groupsGoing.containsKey(group.key)) group,
    ];
    if (leaving.isEmpty || _clearing) return;
    setState(() {
      _clearing = true;
      for (var i = 0; i < leaving.length; i++) {
        _groupsGoing[leaving[i].key] = (
          delay: Duration(milliseconds: NcMotion.clearDelay(i).round()),
          swiped: false,
        );
      }
    });
    final wait = KitMotion.duration(
      context,
      Duration(milliseconds: NcMotion.clearDelay(leaving.length - 1).round()) +
          KitMotion.fade +
          KitMotion.rebound,
    );
    _clearTimer?.cancel();
    _clearTimer = Timer(wait, () {
      if (!mounted) return;
      _controller.clearAll();
      setState(() {
        _clearing = false;
        _groupsGoing.clear();
        _cardsGoing.clear();
      });
    });
    _scope.requestScopeFocus();
  }

  // ── Keyboard ──

  @override
  ValueListenable<bool> get keys => _keys;

  @override
  ValueListenable<bool> get glass => _glass;

  @override
  double get outward => side == PanelEdge.left ? -1 : 1;

  @override
  void attach(int id, FocusNode node) => _nodes[id] = node;

  @override
  void detach(int id, FocusNode node) {
    if (_nodes[id] == node) _nodes.remove(id);
  }

  /// The cards the keyboard can land on, top to bottom.
  List<int> _focusable() => <int>[
    for (final group in _groups)
      if (!_groupsGoing.containsKey(group.key) &&
          !_collapsedGroups.contains(group.key))
        for (final record in group.members)
          if (!_cardsGoing.containsKey(record.notification.id) &&
              (_nodes[record.notification.id]?.canRequestFocus ?? false) &&
              _nodes[record.notification.id]!.context != null)
            record.notification.id,
  ];

  @override
  void leave(int id) {
    if (!(_nodes[id]?.hasFocus ?? false)) return;
    final ids = _focusable();
    final at = ids.indexOf(id);
    final next = at < 0
        ? null
        : at + 1 < ids.length
        ? ids[at + 1]
        : at > 0
        ? ids[at - 1]
        : null;
    if (next == null) {
      _scope.requestScopeFocus();
    } else {
      _nodes[next]?.requestFocus();
    }
  }

  /// After something that held the focus has gone, the column takes it back,
  /// so the keys keep reaching it.
  void _keepFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_scope.hasFocus) _scope.requestFocus();
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    // Escape belongs to the layer, which closes the column.
    if (key == LogicalKeyboardKey.escape || _closing) {
      return KeyEventResult.ignored;
    }
    // Never hijack Space/Tab/Arrows/Backspace while the user is typing in a
    // widget TextField (e.g. Reminders or Custom Widget creator).
    final focusedCtx = FocusManager.instance.primaryFocus?.context;
    if (focusedCtx != null &&
        (focusedCtx.widget is EditableText ||
            focusedCtx.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return KeyEventResult.ignored;
    }
    final arrow =
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp;
    final steers =
        arrow ||
        key == LogicalKeyboardKey.tab ||
        key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.backspace ||
        ncActivates(event);
    if (steers && !_keys.value) {
      // The first key only shows where the focus is. Until then nothing
      // marks the card it is on, and a key must not act on a card the user
      // cannot see is chosen.
      _keys.value = true;
      final ids = _focusable();
      if (ids.any((id) => _nodes[id]!.hasFocus)) return KeyEventResult.handled;
      if (ids.isNotEmpty) {
        _nodes[ids.first]!.requestFocus();
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.tab) {
      final back = HardwareKeyboard.instance.isShiftPressed;
      final focus = FocusManager.instance.primaryFocus;
      if (focus == null || focus == _scope || focus.context == null) {
        _focusEdge(last: back);
      } else if (back) {
        focus.previousFocus();
      } else {
        focus.nextFocus();
      }
      return KeyEventResult.handled;
    }
    if (arrow) {
      final ids = _focusable();
      if (ids.isEmpty) return KeyEventResult.handled;
      final down = key == LogicalKeyboardKey.arrowDown;
      final at = ids.indexWhere((id) => _nodes[id]!.hasFocus);
      final next = at < 0
          ? (down ? 0 : ids.length - 1)
          : (at + (down ? 1 : -1)).clamp(0, ids.length - 1);
      _nodes[ids[next]]!.requestFocus();
      return KeyEventResult.handled;
    }
    final page = switch (key) {
      LogicalKeyboardKey.pageDown => 0.8,
      LogicalKeyboardKey.pageUp => -0.8,
      LogicalKeyboardKey.end => double.infinity,
      LogicalKeyboardKey.home => double.negativeInfinity,
      _ => null,
    };
    if (page == null || !_scroll.hasClients) return KeyEventResult.ignored;
    final position = _scroll.position;
    final to = (position.pixels + page * position.viewportDimension).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    final time = KitMotion.duration(context, KitMotion.enter);
    if (time == Duration.zero) {
      _scroll.jumpTo(to);
    } else {
      _scroll.animateTo(to, duration: time, curve: KitMotion.out);
    }
    return KeyEventResult.handled;
  }

  void _focusEdge({required bool last}) {
    final ids = _focusable();
    if (ids.isEmpty) return;
    _nodes[last ? ids.last : ids.first]!.requestFocus();
  }

  // ── The menu ──

  @override
  void showMenu(Rect anchor, List<NcMenuItem> items) {
    final scene = _sceneKey.currentContext?.findRenderObject();
    final local = scene is RenderBox && scene.hasSize
        ? Rect.fromPoints(
            scene.globalToLocal(anchor.topLeft),
            scene.globalToLocal(anchor.bottomRight),
          )
        : anchor;
    _menuReturn = FocusManager.instance.primaryFocus;
    setState(() => _menu = (anchor: local, items: items));
  }

  void _closeMenu() {
    if (_menu == null) return;
    setState(() => _menu = null);
    final back = _menuReturn;
    _menuReturn = null;
    if (back != null && back.context != null && back.canRequestFocus) {
      back.requestFocus();
    } else {
      _keepFocus();
    }
  }

  // ── The column ──

  /// The round controls that stand on the wallpaper.
  static const double _floatDot = 28;

  static Timer? _timedDndTimer;
  static DateTime? _timedDndUntil;

  bool _dndPickerOpen = false;
  late final Set<String> _mutedApps = _loadMutedApps();

  static Set<String> _loadMutedApps() {
    final raw = kitStore.read()['ncMutedApps'];
    if (raw is! List) return <String>{};
    return <String>{
      for (final item in raw)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    };
  }

  void _toggleMuteApp(String appName) {
    setState(() {
      if (!_mutedApps.remove(appName)) {
        _mutedApps.add(appName);
      }
    });
    kitStore.put('ncMutedApps', _mutedApps.toList(growable: false));
  }

  void _scheduleTimedDnd(Duration? duration) {
    _timedDndTimer?.cancel();
    _timedDndTimer = null;
    if (duration == null) {
      _timedDndUntil = null;
      ref.read(desktopNotificationsProvider.notifier).setDoNotDisturb(false);
    } else {
      final until = DateTime.now().add(duration);
      _timedDndUntil = until;
      ref.read(desktopNotificationsProvider.notifier).setDoNotDisturb(true);
      final notifier = ref.read(desktopNotificationsProvider.notifier);
      _timedDndTimer = Timer(duration, () {
        _timedDndTimer = null;
        _timedDndUntil = null;
        notifier.setDoNotDisturb(false);
      });
    }
    setState(() => _dndPickerOpen = false);
  }

  String _focusLabel(BuildContext context, bool dnd) {
    final base = context.tr('Focus');
    final until = _timedDndUntil;
    if (!dnd || until == null) return base;
    final rem = until.difference(DateTime.now());
    if (rem <= Duration.zero) return base;
    final mins = (rem.inSeconds / 60).ceil();
    if (mins >= 60) {
      final hrs = (mins / 60).floor();
      return '$base · ${hrs}h';
    }
    return '$base · ${mins}m';
  }

  /// The heading, written straight on the wallpaper, and the round button
  /// that clears the list. The button says what it does under the pointer.
  Widget _title(BuildContext context, bool canClear) {
    final style = KitStyle.of(context);
    final bool showDnd =
        widget.showDndToggle ??
        ((!framed && style.archetype == KitShellArchetype.macos)
            ? false
            : ref.watch(
                barSettingsProvider.select<bool>(
                  (s) => s.value?.ncShowDndToggle ?? true,
                ),
              ));
    final dnd = showDnd
        ? ref.watch(
            desktopNotificationsProvider.select((s) => s.doNotDisturb),
          )
        : false;
    final theme = context.shellTheme;
    final accent = style.accent(theme);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        NcCard.reach + 8,
        2,
        NcCard.reach + 2,
        0,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            height: 34,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    context.tr('Notification Center'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.title.copyWith(
                      fontSize: framed ? 16 : 22,
                      fontWeight: FontWeight.w700,
                      color: ncGroundInk(context, framed: framed),
                      shadows: ncGroundShadow(context),
                    ),
                  ),
                ),
                if (showDnd) ...<Widget>[
                  Pressable(
                    onTap: () {
                      if (dnd) {
                        _scheduleTimedDnd(null);
                      } else {
                        ref
                            .read(desktopNotificationsProvider.notifier)
                            .setDoNotDisturb(true);
                      }
                    },
                    onSecondaryTap: () =>
                        setState(() => _dndPickerOpen = !_dndPickerOpen),
                    onLongPress: () =>
                        setState(() => _dndPickerOpen = !_dndPickerOpen),
                    scale: Pressable.small,
                    wash: true,
                    shape: BorderRadius.circular(style.pill(26)),
                    child: Container(
                      height: 26,
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      decoration: BoxDecoration(
                        color: dnd
                            ? accent
                            : framed
                            ? theme.colors.surfaceContainerHigh
                            : ncFloatFill(theme),
                        borderRadius: BorderRadius.circular(style.pill(26)),
                        border: framed || dnd
                            ? null
                            : ncChipBorder(context),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          BarGlyph(
                            BarIcons.moonFill,
                            size: 12,
                            color: dnd
                                ? style.onAccent(theme)
                                : theme.colors.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _focusLabel(context, dnd),
                            style: BarType.caption.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: dnd
                                  ? style.onAccent(theme)
                                  : theme.colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Pressable(
                    onTap: () =>
                        setState(() => _dndPickerOpen = !_dndPickerOpen),
                    scale: Pressable.small,
                    wash: true,
                    shape: BorderRadius.circular(style.pill(26)),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: _dndPickerOpen
                            ? accent
                            : framed
                            ? theme.colors.surfaceContainerHigh
                            : ncFloatFill(theme),
                        borderRadius: BorderRadius.circular(style.pill(26)),
                        border: framed || _dndPickerOpen
                            ? null
                            : ncChipBorder(context),
                      ),
                      child: BarGlyph(
                        BarIcons.clock,
                        size: 12,
                        color: _dndPickerOpen
                            ? style.onAccent(theme)
                            : theme.colors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                IgnorePointer(
                  ignoring: !canClear,
                  child: AnimatedOpacity(
                    duration: KitMotion.duration(context, KitMotion.fill),
                    opacity: canClear ? 1 : 0,
                    child: NcDot(
                      extent: _floatDot,
                      floating: true,
                      label: context.tr('Clear All'),
                      enabled: canClear,
                      onTap: _clearAll,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (showDnd && _dndPickerOpen) ...<Widget>[
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  _FilterPill(
                    label: context.tr('30 min'),
                    selected: false,
                    accent: accent,
                    framed: framed,
                    onTap: () => _scheduleTimedDnd(const Duration(minutes: 30)),
                  ),
                  const SizedBox(width: 6),
                  _FilterPill(
                    label: context.tr('1 hour'),
                    selected: false,
                    accent: accent,
                    framed: framed,
                    onTap: () => _scheduleTimedDnd(const Duration(hours: 1)),
                  ),
                  const SizedBox(width: 6),
                  _FilterPill(
                    label: context.tr('Tomorrow'),
                    selected: false,
                    accent: accent,
                    framed: framed,
                    onTap: () {
                      final now = DateTime.now();
                      var next8 = DateTime(now.year, now.month, now.day, 8);
                      if (!next8.isAfter(now)) {
                        next8 = next8.add(const Duration(days: 1));
                      }
                      _scheduleTimedDnd(next8.difference(now));
                    },
                  ),
                  if (dnd) ...<Widget>[
                    const SizedBox(width: 6),
                    _FilterPill(
                      label: context.tr('Off'),
                      selected: true,
                      accent: accent,
                      framed: framed,
                      onTap: () => _scheduleTimedDnd(null),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  bool _matchesFilter(DesktopNotificationGroup group) {
    final appName = ncAppName(group.newest.notification);
    if (_appFilter != null) {
      if (appName != _appFilter) return false;
    } else if (_mutedApps.contains(appName)) {
      return false;
    }
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    for (final rec in group.members) {
      final n = rec.notification;
      if (n.summary.toLowerCase().contains(q) ||
          n.body.toLowerCase().contains(q) ||
          n.appName.toLowerCase().contains(q) ||
          n.sender.toLowerCase().contains(q)) {
        return true;
      }
    }
    return false;
  }

  Widget _filterBar(
    BuildContext context,
    List<DesktopNotificationGroup> allGroups,
  ) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final appNames = <String>[
      ...<String>{for (final g in allGroups) ncAppName(g.newest.notification)},
    ];
    if (_appFilter != null && !appNames.contains(_appFilter)) {
      appNames.insert(0, _appFilter!);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        NcCard.reach + 2,
        8,
        NcCard.reach + 2,
        2,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: framed
                  ? theme.colors.surfaceContainerHigh
                  : ncFloatFill(theme),
              borderRadius: BorderRadius.circular(style.pill(30)),
              border: framed ? null : ncChipBorder(context),
            ),
            child: Row(
              children: <Widget>[
                BarGlyph(
                  BarIcons.search,
                  size: 12,
                  color: theme.colors.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Material(
                    type: MaterialType.transparency,
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _query = v),
                      style: BarType.caption.copyWith(
                        fontSize: 12,
                        color: theme.colors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        isCollapsed: true,
                        border: InputBorder.none,
                        hintText: context.tr('Filter notifications…'),
                        hintStyle: BarType.caption.copyWith(
                          fontSize: 12,
                          color: theme.colors.textTertiary,
                        ),
                      ),
                    ),
                  ),
                ),
                if (_query.isNotEmpty)
                  Pressable(
                    onTap: () {
                      _searchCtrl.clear();
                      setState(() => _query = '');
                    },
                    scale: Pressable.small,
                    wash: true,
                    shape: style.disc(20),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: BarGlyph(
                        BarIcons.xmark,
                        size: 10,
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (appNames.length > 1 || _appFilter != null) ...<Widget>[
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  _FilterPill(
                    label: context.tr('All'),
                    selected: _appFilter == null,
                    accent: accent,
                    framed: framed,
                    onTap: () => setState(() => _appFilter = null),
                  ),
                  for (final name in appNames) ...<Widget>[
                    const SizedBox(width: 6),
                    _FilterPill(
                      label: _mutedApps.contains(name) ? '$name (×)' : name,
                      selected: _appFilter == name,
                      accent: accent,
                      framed: framed,
                      onTap: () => setState(
                        () => _appFilter = _appFilter == name ? null : name,
                      ),
                    ),
                  ],
                  if (_appFilter != null) ...<Widget>[
                    const SizedBox(width: 6),
                    _FilterPill(
                      label: _mutedApps.contains(_appFilter)
                          ? context.tr('Unmute')
                          : context.tr('Mute App'),
                      selected: _mutedApps.contains(_appFilter),
                      accent: accent,
                      framed: framed,
                      onTap: () => _toggleMuteApp(_appFilter!),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      NcScope(host: this, child: Builder(builder: _body));

  Widget _body(BuildContext context) {
    final scene = MediaQuery.sizeOf(context);
    final (rawGroups, unreadCount) = notifications && !_closing
        ? ref.watch(
            desktopNotificationsProvider.select(
              (s) => (s.groups, s.unreadCount),
            ),
          )
        : (_closing ? _groups : const <DesktopNotificationGroup>[], 0);
    final groups = rawGroups;
    if (!_closing) _groups = groups;
    final filteredGroups = groups.where(_matchesFilter).toList(growable: false);
    final ncWidgetColumns = widgets
        ? ref.watch(
            barSettingsProvider.select(
              (s) => s.value?.ncWidgetColumns ?? BarMetric.ncWidgetColumns,
            ),
          )
        : BarMetric.ncWidgetColumns;
    // Whatever is listed here has been seen, including what arrives while
    // the column is open. The state may not change during a build, and the
    // column is not rebuilt for it while it slides.
    if (notifications &&
        unreadCount > 0 &&
        !_readScheduled &&
        _opened &&
        !_springs.moving) {
      _readScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _readScheduled = false;
        if (mounted) _controller.markAllRead();
      });
    }
    // The newest stacks are listed; the older ones wait behind a pill.
    final listed = NcMotion.groupsListed(filteredGroups.length, all: _all);
    final shown = filteredGroups.sublist(0, listed);
    var older = 0;
    for (final group in filteredGroups.skip(listed)) {
      older += group.members.length;
    }
    // A stack that turns up once the column is open grows into its place,
    // whether it has just arrived or has come out from behind the pill.
    final keys = <String>{for (final group in shown) group.key};
    for (final key in keys) {
      if (_seen.add(key) && _opened) _fresh.add(key);
    }
    _seen.retainAll(keys);
    if (_fresh.isNotEmpty) {
      // Only the frame a stack arrives in: a row built later, because it
      // scrolled into view, is simply there.
      WidgetsBinding.instance.addPostFrameCallback((_) => _fresh.clear());
    }

    // The cards are [plate] wide and stand [NcLook.edge] from the screen's
    // edge. The column's own box is wider by what a card's close dot reaches
    // past its plate.
    final desiredPlate = ncWidgetColumns == 3 && !framed
        ? math.max(NcLook.layout.width, 500.0)
        : NcLook.layout.width;
    final plate = framed
        ? NcMotion.hangPlate(
            width: NcMotion.hangWidth(
              plate: NcLook.layout.width,
              reach: NcCard.reach,
              sceneWidth: scene.width,
            ),
            reach: NcCard.reach,
          )
        : math.min(desiredPlate, scene.width - NcLook.layout.edge * 2);
    final width = plate + NcCard.reach * 2;
    final inset = NcLook.layout.edge - NcCard.reach;
    final onLeft = side == PanelEdge.left;
    final nextTravel = width + 24;
    if ((nextTravel - _travel).abs() > 0.5) {
      _travel = nextTravel;
      if (_opened) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _place();
        });
      }
    }

    final staying = <DesktopNotificationGroup>[
      for (final group in groups)
        if (!_groupsGoing.containsKey(group.key)) group,
    ];
    final canClear = !_clearing && staying.any((group) => group.clearable);

    final showFilterBar = ref.watch(
      barSettingsProvider.select((s) => s.value?.ncShowFilterBar ?? false),
    );
    final rows = <Widget>[
      if (notifications)
        KeyedSubtree(
          key: const ValueKey<String>('title'),
          child: _title(context, canClear),
        ),
      if (showFilterBar &&
          notifications &&
          (groups.isNotEmpty || _query.isNotEmpty || _appFilter != null))
        KeyedSubtree(
          key: const ValueKey<String>('filter'),
          child: _filterBar(context, groups),
        ),
      if (notifications || !widgets)
        NcPresence(
          key: const ValueKey<String>('empty'),
          // Once the list is really empty, so it follows a Clear All rather
          // than opening its room among cards that are still going.
          present: filteredGroups.isEmpty,
          child: SizedBox(
            height: widgets ? 46 : 72,
            child: Center(
              child: Text(
                context.tr(
                  groups.isEmpty
                      ? 'No Notifications'
                      : 'No matching notifications',
                ),
                style: BarType.menuRow.copyWith(
                  color: ncGroundInk(context, dim: true, framed: framed),
                  shadows: ncGroundShadow(context),
                ),
              ),
            ),
          ),
        ),
      for (final group in shown)
        NcPresence(
          key: ValueKey<String>('group:${group.key}'),
          present: !_groupsGoing.containsKey(group.key),
          delay: _groupsGoing[group.key]?.delay ?? Duration.zero,
          swiped: _groupsGoing[group.key]?.swiped ?? false,
          appear: _fresh.contains(group.key),
          onGone: () => _groupGone(group.key),
          child: _GroupStack(
            group: group,
            services: services,
            going: _cardsGoing,
            leaving: _groupsGoing.containsKey(group.key),
            showGroupHeader: shown.length > 1 || group.members.length > 1,
            collapsed: _collapsedGroups.contains(group.key),
            onToggleCollapsed: () => setState(() {
              if (!_collapsedGroups.add(group.key)) {
                _collapsedGroups.remove(group.key);
              }
            }),
            onActivate: (id) {
              _controller.invokeDefaultAction(id);
              onClose();
            },
            onAction: (id, key) {
              _controller.invokeAction(id, key);
            },
            onClearCard: _clearCard,
            onCardGone: _cardGone,
            onClearGroup: (swiped) => _clearGroup(group.key, swiped),
          ),
        ),
      if (notifications)
        NcPresence(
          key: const ValueKey<String>('older'),
          present: older > 0 && !_clearing,
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Center(
              child: NcChip(
                label: context.tr('{} More Notifications', older),
                large: true,
                enabled: older > 0,
                onTap: () {
                  setState(() => _all = true);
                  _keepFocus();
                },
              ),
            ),
          ),
        ),
      if (widgets)
        Padding(
          key: const ValueKey<String>('widgets'),
          padding: const EdgeInsets.fromLTRB(NcCard.reach, 16, NcCard.reach, 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _widgets(context, plate),
          ),
        ),
    ];
    final places = <Key, int>{
      for (var i = 0; i < rows.length; i++) rows[i].key!: i,
    };
    final menu = _menu;

    final styleNow = KitStyle.of(context);
    final hasCustomMacNc =
        !framed &&
        PresetPanelPacks.hasUserNotificationCenterOverride(styleNow.archetype);
    final Widget? customMacNcBody = hasCustomMacNc
        ? KitModPanelScope(
            callbacks: KitModPanelCallbacks(
              onClose: onClose,
              onSettings: () {
                onClose();
                showKitSettings(ref: ref);
              },
              onEditPanel: () {
                PresetPanelPacks.cloneNotificationCenterToUser(
                  styleNow.archetype,
                );
                onClose();
                openKitSettingsPage('shell.modules');
              },
              nativeNcFeedBuilder: (_) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final row in rows)
                    if (row.key != const ValueKey<String>('widgets')) row,
                ],
              ),
              nativeNcWidgetsBuilder: (_) => widgets
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(
                        NcCard.reach,
                        16,
                        NcCard.reach,
                        0,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _widgets(context, plate),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            child: KitModRenderer(
              spec: PresetPanelPacks.resolveNotificationCenter(
                styleNow.archetype,
              ).spec,
              host: KitModHost.controlCenter,
            ),
          )
        : null;

    // One reading of the screen for every card's blur.
    final list = BackdropGroup(
      // What scrolls is cut above and below, where the column ends. Its
      // sides are open: a card dragged away leaves across the screen's
      // edge, and a shadow is not cut off beside its card.
      child: ClipRect(
        clipper: const NcBandClip(),
        // From the first row's top to the last one's bottom the whole
        // width scrolls, under a wheel or a drag, the space between the
        // cards included. On the wallpaper a tap in that space closes the
        // column, as a press beside it does; in a framed panel the space is
        // the panel's and does nothing.
        child: _GapTap(
          onTap: framed ? null : onClose,
          child: CustomScrollView(
            controller: _scroll,
            shrinkWrap: true,
            clipBehavior: Clip.none,
            hitTestBehavior: HitTestBehavior.opaque,
            slivers: <Widget>[
              if (customMacNcBody != null)
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 4),
                  sliver: SliverToBoxAdapter(child: customMacNcBody),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 4),
                  sliver: SliverList(
                    // Every row keeps the repaint boundary the delegate gives
                    // it, so a scroll moves painted cards.
                    delegate: SliverChildBuilderDelegate(
                      (context, index) =>
                          _Row(key: rows[index].key, child: rows[index]),
                      childCount: rows.length,
                      findChildIndexCallback: (key) => places[key],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    final layers = <Widget>[
      if (menu != null && !_closing)
        Positioned.fill(
          child: NcMenu(
            anchor: menu.anchor,
            items: menu.items,
            keyboard: _keys.value,
            onClose: _closeMenu,
          ),
        ),
    ];

    final Widget body;
    if (framed) {
      // The panel around it is the frame, the fill and the motion; this is
      // only the list, held to its share of the screen.
      body = ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: NcMotion.hangHeight(scene.height),
        ),
        child: IgnorePointer(
          ignoring: _closing,
          child: Stack(
            key: _sceneKey,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(NcMotion.hangPad),
                child: list,
              ),
              ...layers,
            ],
          ),
        ),
      );
    } else {
      body = Stack(
        key: _sceneKey,
        fit: StackFit.expand,
        children: <Widget>[
          // The wallpaper darkens toward the edge the column is at. It is
          // paint only, and follows the slide without a build.
          Positioned(
            left: onLeft ? 0 : null,
            right: onLeft ? null : 0,
            top: 0,
            bottom: 0,
            width: math.min(
              scene.width,
              width +
                  inset +
                  NcLook.layout.dimReach +
                  (onLeft || side == PanelEdge.right ? barHeight : 0),
            ),
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _DimPainter(shown: _shown, fromLeft: onLeft),
                ),
              ),
            ),
          ),
          Positioned(
            left: onLeft ? barHeight + inset : null,
            right: onLeft
                ? null
                : (side == PanelEdge.right ? barHeight + inset : inset),
            top: side == PanelEdge.top ? barHeight + 8 : 10,
            bottom: side == PanelEdge.bottom ? barHeight + 8 : 10,
            width: width,
            // The slide moves a layer that is already painted: no frame of
            // it builds, lays out or paints the column again.
            child: CompositedTranslation(
              translation: _shift,
              devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
              // A column on its way out takes no more input.
              child: IgnorePointer(
                ignoring: _closing,
                child: Align(alignment: Alignment.topCenter, child: list),
              ),
            ),
          ),
          ...layers,
        ],
      );
    }

    return FocusScope(
      node: _scope,
      onKeyEvent: _onKey,
      child: FocusTraversalGroup(
        child: Listener(
          onPointerDown: (_) => _keys.value = false,
          child: body,
        ),
      ),
    );
  }
}

/// Marks a row of the column, so a press can be told from one that fell in
/// the space between rows.
class _Row extends SingleChildRenderObjectWidget {
  const _Row({required Widget super.child, super.key});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderRow();
}

class _RenderRow extends RenderProxyBox {}

/// Tells a tap in the space between the rows below it from everything else.
///
/// The list under it takes every press in its box, so a wheel or a drag
/// scrolls from anywhere in the column. A press that reached no row is in a
/// gap: it joins the same contest as the list's drag, and counts as a tap
/// only if the pointer comes up without having scrolled.
class _GapTap extends SingleChildRenderObjectWidget {
  const _GapTap({required this.onTap, required Widget super.child});

  final VoidCallback? onTap;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGapTap()..onTap = onTap;

  @override
  void updateRenderObject(BuildContext context, _RenderGapTap renderObject) =>
      renderObject.onTap = onTap;
}

class _RenderGapTap extends RenderProxyBox {
  final TapGestureRecognizer _tap = TapGestureRecognizer(
    debugOwner: 'notification centre gap',
  );

  VoidCallback? get onTap => _tap.onTap;
  set onTap(VoidCallback? value) => _tap.onTap = value;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    final before = result.path.length;
    final taken = hitTestChildren(result, position: position);
    final onRow = result.path
        .skip(before)
        .any((entry) => entry.target is _RenderRow);
    // Only a press in a gap is this box's own; one on a row belongs to the
    // row, and what it leaves alone stays alone.
    if (taken && !onRow && onTap != null) {
      result.add(BoxHitTestEntry(this, position));
    }
    return taken;
  }

  @override
  void handleEvent(PointerEvent event, BoxHitTestEntry entry) {
    if (event is PointerDownEvent) _tap.addPointer(event);
  }

  @override
  void dispose() {
    _tap.dispose();
    super.dispose();
  }
}

/// The dimming behind the column: dark at the screen's edge and gone a
/// little way past the column. It comes and goes with the slide.
class _DimPainter extends CustomPainter {
  _DimPainter({required this.shown, required this.fromLeft})
    : super(repaint: shown);

  final ValueListenable<double> shown;
  final bool fromLeft;

  @override
  void paint(Canvas canvas, Size size) {
    final strength = NcLook.layout.dim * shown.value.clamp(0.0, 1.0);
    if (strength <= 0 || size.isEmpty) return;
    Color dark(double share) =>
        Color.fromRGBO(0, 0, 0, (strength * share).clamp(0.0, 1.0));
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: fromLeft ? Alignment.centerLeft : Alignment.centerRight,
          end: fromLeft ? Alignment.centerRight : Alignment.centerLeft,
          // Even under the column, then eased out to nothing.
          colors: <Color>[dark(1), dark(0.82), dark(0.3), dark(0)],
          stops: const <double>[0, 0.55, 0.82, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_DimPainter old) =>
      old.shown != shown || old.fromLeft != fromLeft;
}

/// A widget's card: follows unified [KitGlass] (all 5 [KitSurfaceMode]s, shared
/// in the column's [BackdropGroup]) when [KitWidgetStyle.glass] is active, or
/// draws its signature opaque/paper colour plate when [KitWidgetStyle.color] is
/// chosen.
class _Surface extends StatelessWidget {
  const _Surface({required this.child, this.fill});

  /// The widget's signature colour under [KitWidgetStyle.color]; null uses
  /// unified [KitGlass].
  final Color? fill;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final host = NcScope.of(context);
    final framed = host.framed;
    final radius = style.outer(theme, NcLook.widgetRadius);
    if (fill == null &&
        style.widgetStyle == KitWidgetStyle.glass &&
        !framed) {
      return Listener(
        behavior: HitTestBehavior.opaque,
        child: ValueListenableBuilder<bool>(
          valueListenable: host.glass,
          builder: (context, blurs, child) => KitGlass(
            material: kitMaterialOf(context, KitTier.card),
            tier: KitTier.card,
            radius: radius,
            grouped: true,
            blur: blurs,
            child: child,
          ),
          child: child,
        ),
      );
    }
    final shape = ContinuousCorners(radius: radius);
    return Listener(
      behavior: HitTestBehavior.opaque,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape,
          color: fill ?? NcLook.widgetFill(theme),
          shadows: framed ? null : style.cast(NcLook.widgetShadow(theme)),
        ),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(
            shape: ContinuousCorners(
              radius: shape.radius,
              side: style.flat
                  ? BorderSide(color: theme.colors.hairline)
                  : BorderSide(color: theme.colors.hairlineSoft, width: 0.5),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.accent,
    required this.framed,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final bool framed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return NcTap(
      onTap: onTap,
      scale: 0.94,
      builder: (context, hovered, pressed, focused) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(style.pill(ncPillHeight)),
          color: selected
              ? accent
              : framed
              ? theme.colors.surfaceContainerHigh
              : ncFloatFill(theme, hovered: hovered || pressed),
          border: selected
              ? null
              : ncChipBorder(context, focused: focused),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: NcChip.style(theme).copyWith(
              fontSize: 11.5,
              color: selected ? style.onAccent(theme) : theme.colors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// One application's notifications. Two or more sit as a stack: the newest
/// card whole, and the lower edges of two more showing under it. A tap fans
/// the stack open.
///
/// One number moves all of it: how far the stack is open. Each card's room,
/// its plate, its text, the group's title and the space the edges need are
/// all read from that number, so they cannot fall out of step.
class _GroupStack extends StatefulWidget {
  const _GroupStack({
    required this.group,
    required this.services,
    required this.going,
    required this.leaving,
    required this.onActivate,
    required this.onAction,
    required this.onClearCard,
    required this.onCardGone,
    required this.onClearGroup,
    this.showGroupHeader = false,
    this.collapsed = false,
    this.onToggleCollapsed,
  });

  final DesktopNotificationGroup group;
  final ShellServices services;

  /// The cards on their way out, by id.
  final Map<int, _Going> going;

  /// The whole group is on its way out.
  final bool leaving;
  final bool showGroupHeader;
  final bool collapsed;
  final VoidCallback? onToggleCollapsed;
  final ValueChanged<int> onActivate;
  final void Function(int id, String key) onAction;
  final void Function(int id, bool swiped) onClearCard;
  final ValueChanged<int> onCardGone;
  final ValueChanged<bool> onClearGroup;

  @override
  State<_GroupStack> createState() => _GroupStackState();
}

class _GroupStackState extends State<_GroupStack>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  late final KitSpring _fold = KitSpring(0, ncSpring(NcMotion.unfold));
  late final KitSprings _springs = KitSprings(this, <KitSpring>[_fold]);
  final ValueNotifier<double> _t = ValueNotifier<double>(0);

  /// Asked to be open, and whether the cards behind are built. They are
  /// from the moment the stack starts to open until it has folded again;
  /// folded, the front card draws their edges itself.
  bool _open = false;
  bool _spread = false;

  /// Open and come to rest: the cards lie clear of one another, and those
  /// behind may blur what is behind them as the front one does.
  bool _still = false;

  /// An open stack stays open when the list scrolls it out of reach.
  @override
  bool get wantKeepAlive => _spread;

  @override
  void initState() {
    super.initState();
    _springs
      ..addListener(() => _t.value = _fold.value)
      ..onRest = _rested;
  }

  @override
  void didUpdateWidget(_GroupStack old) {
    super.didUpdateWidget(old);
    // A stack cleared down to one card is no stack; its title folds away.
    if (_open && !widget.group.stacked) {
      _open = false;
      _still = false;
      _aim();
    }
  }

  @override
  void dispose() {
    _springs.dispose();
    _t.dispose();
    super.dispose();
  }

  void _setOpen(bool open) {
    if (open == _open || (open && !widget.group.stacked)) return;
    setState(() {
      _open = open;
      _still = false;
      if (open) _spread = true;
    });
    updateKeepAlive();
    _aim();
  }

  void _aim() {
    _fold
      ..tune(
        ncTuning(
          context,
          plain: NcMotion.unfold,
          liquid: NcMotion.unfoldLiquid,
        ),
      )
      ..target = _open ? 1 : 0;
    _springs.kick(reduceMotion: KitMotion.reduced(context));
  }

  void _rested() {
    // This can be reached from a build, when motion is reduced.
    scheduleMicrotask(() {
      if (!mounted || _springs.moving) return;
      if (_open) {
        if (!_still) setState(() => _still = true);
        return;
      }
      if (!_spread) return;
      setState(() => _spread = false);
      updateKeepAlive();
    });
  }

  Widget _member(int index) {
    final group = widget.group;
    final count = group.members.length;
    final note = group.members[index].notification;
    final going = widget.going[note.id];
    final folded = group.stacked && !_open;
    return NcPresence(
      key: ValueKey<int>(note.id),
      present: going == null,
      swiped: going?.swiped ?? false,
      onGone: () => widget.onCardGone(note.id),
      child: ValueListenableBuilder<double>(
        valueListenable: _t,
        // A card behind takes its room as the stack opens. The front card's
        // room is its own from the start.
        builder: (context, t, child) => Align(
          alignment: Alignment.topCenter,
          heightFactor: index == 0 ? 1 : math.max(0, t),
          child: child,
        ),
        child: NcCard(
          notification: note,
          services: widget.services,
          index: index,
          gap: NcLook.layout.gap,
          unfold: _t,
          more: index == 0 ? count - 1 : 0,
          peeks: index == 0 && !_spread ? NcMotion.peeks(count) : 0,
          settled: index == 0 || (_open && _still),
          stacked: index == 0 && folded,
          reachable: index == 0 || _open,
          leaving: widget.leaving || going != null,
          clearable: folded ? group.clearable : note.clearable,
          onUnfold: index == 0 && folded ? () => _setOpen(true) : null,
          onTap: folded
              ? () => _setOpen(true)
              : () => widget.onActivate(note.id),
          // Folded, the stack is one thing and goes as one: its close dot
          // says so, and the edges under the card are the card's own, so
          // they travel with it while it is dragged.
          onDismiss: (swiped) => folded || count == 1
              ? widget.onClearGroup(swiped)
              : widget.onClearCard(note.id, swiped),
          onAction: (key) => widget.onAction(note.id, key),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final group = widget.group;
    final count = group.members.length;
    final built = _spread ? count : 1;
    final showCollapsibleHeader = widget.showGroupHeader && !_spread;

    // Laid out from the bottom up, so the list reads back to front: a card
    // is painted over the ones behind it, and the front card over them all.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (showCollapsibleHeader)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              NcCard.reach + 8,
              12,
              NcCard.reach + 2,
              0,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: NcTap(
                    onTap: widget.onToggleCollapsed ?? () {},
                    scale: 0.98,
                    builder: (context, hovered, pressed, focused) => Row(
                      children: <Widget>[
                        AnimatedRotation(
                          duration: KitMotion.duration(
                            context,
                            KitMotion.enter,
                          ),
                          turns: widget.collapsed ? 0 : 0.25,
                          child: BarGlyph(
                            BarIcons.chevronRight,
                            size: 11,
                            color: ncGroundInk(context, dim: true),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            ncAppName(group.newest.notification),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BarType.title.copyWith(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: ncGroundInk(context),
                              shadows: ncGroundShadow(context),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '$count',
                          style: BarType.caption.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: ncGroundInk(context, dim: true),
                            shadows: ncGroundShadow(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (group.clearable)
                  NcDot(
                    onTap: () => widget.onClearGroup(false),
                    floating: true,
                    label: context.tr('Clear'),
                  ),
              ],
            ),
          ),
        AnimatedSize(
          duration: KitMotion.duration(context, KitMotion.enter),
          curve: KitMotion.outCubic,
          alignment: Alignment.topCenter,
          child: widget.collapsed
              ? const SizedBox(width: double.infinity, height: 0)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  verticalDirection: VerticalDirection.up,
                  children: <Widget>[
                    ValueListenableBuilder<double>(
                      valueListenable: _t,
                      builder: (context, t, _) =>
                          SizedBox(height: NcMotion.peekRoom(count, t)),
                    ),
                    for (var index = built - 1; index >= 0; index--)
                      _member(index),
                    if (_spread)
                      ValueListenableBuilder<double>(
                        valueListenable: _t,
                        builder: (context, t, child) {
                          final shown = t.clamp(0.0, 1.0);
                          return ClipRect(
                            child: Align(
                              alignment: Alignment.topCenter,
                              heightFactor: shown,
                              child: Opacity(
                                opacity: shown,
                                child: IgnorePointer(
                                  ignoring: shown < 0.5,
                                  child: child,
                                ),
                              ),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            NcCard.reach + 8,
                            14,
                            NcCard.reach + 2,
                            0,
                          ),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  ncAppName(group.newest.notification),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: BarType.title.copyWith(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: ncGroundInk(context),
                                    shadows: ncGroundShadow(context),
                                  ),
                                ),
                              ),
                              NcChip(
                                label: context.tr('Show Less'),
                                enabled: _open,
                                onTap: () => _setOpen(false),
                              ),
                              if (group.clearable) ...<Widget>[
                                const SizedBox(width: 6),
                                NcChip(
                                  label: context.tr('Clear'),
                                  enabled: _open,
                                  onTap: () => widget.onClearGroup(false),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
