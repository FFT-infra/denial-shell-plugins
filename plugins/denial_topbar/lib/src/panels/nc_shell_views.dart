part of 'notification_center.dart';

/// Renders the user's configured Notification Center widgets ([BarSettings.widgets])
/// honoring [BarSettings.ncWidgetColumns] inside any archetype panel.
class _ArchUserWidgetsSection extends ConsumerWidget {
  const _ArchUserWidgetsSection({
    required this.services,
    required this.onClose,
    this.padding = EdgeInsets.zero,
    this.plateRadius = 12,
  });

  final ShellServices services;
  final VoidCallback onClose;
  final EdgeInsetsGeometry padding;
  final double plateRadius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ensureCustomWidgetsLoaded();
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final order = settings.widgets;
    if (order.isEmpty) return const SizedBox.shrink();
    final sizes = parseTileSizes(settings.tileSizes);
    final shown = <String>[
      for (final id in order)
        if (widgetTileSize(id, sizes) != null) id,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    final columns = settings.ncWidgetColumns.clamp(
      BarMetric.ncWidgetColumnsMin,
      BarMetric.ncWidgetColumnsMax,
    );
    final wStyle = KitStyle.of(context).widgetStyle;
    final theme = context.shellTheme;

    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availW = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 280.0;
          const gap = 8.0;
          final cellW = math.max(
            48.0,
            (availW - (columns - 1) * gap) / columns,
          );
          final cellH = columns == 1
              ? math.min(cellW * 0.48, 128.0)
              : (columns == 3
                    ? math.max(cellW, 120.0)
                    : math.min(cellW, 132.0));
          return TileGrid(
            tiles: <Tile>[
              for (final id in shown)
                Tile(
                  id: id,
                  size: widgetTileSize(id, sizes)!,
                  child: Container(
                    decoration: BoxDecoration(
                      color:
                          widgetPlate(id, theme, style: wStyle) ??
                          theme.colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(plateRadius),
                    ),
                    clipBehavior: Clip.antiAlias,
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
            cell: Size(cellW, cellH),
            gap: gap,
            editing: false,
            showEntrance: false,
            onReorder: (_) {},
            onRemove: (_) {},
          );
        },
      ),
    );
  }
}

class _ArchNcHost implements NcHost {
  @override
  final ValueNotifier<bool> keys = ValueNotifier<bool>(false);

  @override
  final ValueNotifier<bool> glass = ValueNotifier<bool>(true);

  @override
  double get outward => 1;

  @override
  bool get framed => true;

  @override
  void attach(int id, FocusNode node) {}

  @override
  void detach(int id, FocusNode node) {}

  @override
  void leave(int id) {}

  @override
  void showMenu(Rect anchor, List<NcMenuItem> items) {}

  void dispose() {
    keys.dispose();
    glass.dispose();
  }
}

/// Notification list wrapper for shell archetypes that draw their own headers
/// (passing `showHeader: false` to `_Column`), adding a lightweight search &
/// app filter bar while preserving `_Column` behavior when unfiltered.
class _ArchNotifFeed extends ConsumerStatefulWidget {
  const _ArchNotifFeed({
    required this.services,
    required this.side,
    required this.barHeight,
    required this.onClose,
    this.compact = false,
    this.expand = true,
    this.emptyBuilder,
  });

  final ShellServices services;
  final PanelEdge side;
  final double barHeight;
  final VoidCallback onClose;
  final bool compact;
  final bool expand;
  final WidgetBuilder? emptyBuilder;

  @override
  ConsumerState<_ArchNotifFeed> createState() => _ArchNotifFeedState();
}

class _ArchNotifFeedState extends ConsumerState<_ArchNotifFeed> {
  final TextEditingController _searchCtrl = TextEditingController();
  final _ArchNcHost _host = _ArchNcHost();
  String _query = '';
  String? _appFilter;
  bool _searchOpen = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _host.dispose();
    super.dispose();
  }

  bool _matches(DesktopNotificationGroup group) {
    final note = group.newest.notification;
    if (_appFilter != null && ncAppName(note) != _appFilter) return false;
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    for (final m in group.members) {
      final n = m.notification;
      if (ncAppName(n).toLowerCase().contains(q) ||
          n.summary.toLowerCase().contains(q) ||
          n.body.toLowerCase().contains(q)) {
        return true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final groups = ref.watch(
      desktopNotificationsProvider.select((s) => s.groups),
    );
    final filtering = _query.trim().isNotEmpty || _appFilter != null;
    final hasAny = groups.isNotEmpty;

    if (!hasAny && !filtering && widget.emptyBuilder != null) {
      return widget.emptyBuilder!(context);
    }

    final appNames = <String>[
      ...<String>{for (final g in groups) ncAppName(g.newest.notification)},
    ];
    if (_appFilter != null && !appNames.contains(_appFilter)) {
      appNames.insert(0, _appFilter!);
    }

    final showSearchBar =
        (!widget.compact && (hasAny || filtering)) ||
        _searchOpen ||
        filtering;

    Widget feedContent;
    if (!filtering) {
      feedContent = _Column(
        services: widget.services,
        side: widget.side,
        barHeight: widget.barHeight,
        notifications: true,
        widgets: false,
        framed: true,
        showDndToggle: false,
        showHeader: false,
        onClose: widget.onClose,
      );
    } else {
      final matched = groups.where(_matches).toList(growable: false);
      final notifier = ref.read(desktopNotificationsProvider.notifier);
      feedContent = NcScope(
        host: _host,
        child: matched.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    context.tr('No Notifications'),
                    style: BarType.menuRow.copyWith(
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
              )
            : ListView.builder(
                shrinkWrap: !widget.expand,
                padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
                itemCount: matched.length,
                itemBuilder: (context, index) {
                  final note = matched[index].newest.notification;
                  return NcCard(
                    key: ValueKey<int>(note.id),
                    notification: note,
                    services: widget.services,
                    index: 0,
                    gap: NcLook.layout.gap,
                    clearable: note.clearable,
                    onTap: () {
                      notifier.invokeDefaultAction(note.id);
                      widget.onClose();
                    },
                    onDismiss: (_) => notifier.dismiss(note.id),
                    onAction: (key) => notifier.invokeAction(note.id, key),
                  );
                },
              ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (widget.compact && hasAny && !showSearchBar)
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Pressable(
                onTap: () => setState(() => _searchOpen = true),
                scale: Pressable.small,
                wash: true,
                shape: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      BarGlyph(
                        BarIcons.search,
                        size: 11,
                        color: theme.colors.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        context.tr('Search'),
                        style: BarType.caption.copyWith(
                          fontSize: 10.5,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (showSearchBar)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  decoration: BoxDecoration(
                    color: theme.colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(style.pill(28)),
                  ),
                  child: Row(
                    children: <Widget>[
                      BarGlyph(
                        BarIcons.search,
                        size: 11.5,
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
                              fontSize: 11.5,
                              color: theme.colors.textPrimary,
                            ),
                            decoration: InputDecoration(
                              isCollapsed: true,
                              border: InputBorder.none,
                              hintText: context.tr('Filter notifications…'),
                              hintStyle: BarType.caption.copyWith(
                                fontSize: 11.5,
                                color: theme.colors.textTertiary,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_query.isNotEmpty || _appFilter != null || _searchOpen)
                        Pressable(
                          onTap: () {
                            _searchCtrl.clear();
                            setState(() {
                              _query = '';
                              _appFilter = null;
                              _searchOpen = false;
                            });
                          },
                          scale: Pressable.small,
                          wash: true,
                          shape: style.disc(18),
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: BarGlyph(
                              BarIcons.xmark,
                              size: 9.5,
                              color: theme.colors.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (appNames.length > 1) ...<Widget>[
                  const SizedBox(height: 5),
                  SizedBox(
                    height: 22,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: appNames.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 5),
                      itemBuilder: (context, idx) {
                        final app = appNames[idx];
                        final selected = _appFilter == app;
                        return Pressable(
                          onTap: () => setState(
                            () => _appFilter = selected ? null : app,
                          ),
                          scale: Pressable.small,
                          shape: BorderRadius.circular(style.pill(22)),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selected
                                  ? accent.withValues(alpha: 0.2)
                                  : theme.colors.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(
                                style.pill(22),
                              ),
                              border: Border.all(
                                color: selected
                                    ? accent
                                    : theme.colors.hairline,
                                width: 0.7,
                              ),
                            ),
                            child: Text(
                              app,
                              style: BarType.caption.copyWith(
                                fontSize: 10.5,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: selected
                                    ? accent
                                    : theme.colors.textSecondary,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (widget.expand)
          Expanded(child: feedContent)
        else
          Flexible(child: feedContent),
      ],
    );
  }
}

/// GNOME Shell centered-clock dual-pane popover: left notification list with
/// Do Not Disturb switch and Clear button; right date heading and interactive
/// month calendar.
class _GnomeDateMenu extends ConsumerWidget {
  const _GnomeDateMenu({
    required this.services,
    required this.side,
    required this.barHeight,
    required this.onClose,
  });

  final ShellServices services;
  final PanelEdge side;
  final double barHeight;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final hasAny = ref.watch(
      desktopNotificationsProvider.select((s) => s.groups.isNotEmpty),
    );
    return SizedBox(
      height: 416,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            flex: 11,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: _ArchNotifFeed(
                    services: services,
                    side: side,
                    barHeight: barHeight,
                    onClose: onClose,
                  ),
                ),
                if (settings.ncShowDndToggle || hasAny)
                  Container(
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: theme.colors.hairline,
                          width: 0.8,
                        ),
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        if (settings.ncShowDndToggle) ...<Widget>[
                          Text(
                            context.tr('Do Not Disturb'),
                            style: BarType.menuRow.copyWith(
                              color: theme.colors.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          MacSwitch(
                            value: dnd,
                            onChanged: (_) => ref
                                .read(desktopNotificationsProvider.notifier)
                                .toggleDoNotDisturb(),
                          ),
                        ],
                        const Spacer(),
                        Pressable(
                          onTap: hasAny
                              ? () => ref
                                    .read(desktopNotificationsProvider.notifier)
                                    .clearAll()
                              : null,
                          shape: BorderRadius.circular(14),
                          child: Container(
                            height: 28,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: theme.colors.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              context.tr('Clear'),
                              style: BarType.caption.copyWith(
                                fontSize: 12,
                                color: hasAny
                                    ? theme.colors.textPrimary
                                    : theme.colors.textTertiary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Container(width: 1, color: theme.colors.hairline),
          SizedBox(
            width: 268,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const CompactMonthCalendar(),
                  if (settings.widgets.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 12),
                    _ArchUserWidgetsSection(
                      services: services,
                      onClose: onClose,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Windows 11 Fluent Notification Centre: stacked Fluent cards —
/// Notifications (with DND + Clear All) above a collapsible month calendar card
/// and optional user widgets card.
class _WindowsNotificationCenter extends ConsumerStatefulWidget {
  const _WindowsNotificationCenter({
    required this.services,
    required this.side,
    required this.barHeight,
    required this.onClose,
  });

  final ShellServices services;
  final PanelEdge side;
  final double barHeight;
  final VoidCallback onClose;

  @override
  ConsumerState<_WindowsNotificationCenter> createState() =>
      _WindowsNotificationCenterState();
}

class _WindowsNotificationCenterState
    extends ConsumerState<_WindowsNotificationCenter> {
  bool _calendarOpen = true;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final material = kitMaterialOf(context, KitTier.popover);
    final radius = style.outer(theme, BarTokens.popoverRadius);
    final (year, month, day) = ref.watch(
      clockProvider.select((async) {
        final d = async.value ?? DateTime.now();
        return (d.year, d.month, d.day);
      }),
    );
    final dateTitle = calendarDayLabel(context, DateTime(year, month, day));
    return BackdropGroup(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            KitGlass(
              material: material,
              tier: KitTier.popover,
              radius: radius,
              grouped: true,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 330),
                child: _Column(
                  services: widget.services,
                  side: widget.side,
                  barHeight: widget.barHeight,
                  notifications: true,
                  widgets: false,
                  framed: true,
                  showDndToggle: settings.ncShowDndToggle,
                  onClose: widget.onClose,
                ),
              ),
            ),
            const SizedBox(height: 10),
            KitGlass(
              material: material,
              tier: KitTier.popover,
              radius: radius,
              grouped: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            dateTitle,
                            style: BarType.title.copyWith(
                              fontSize: 13.5,
                              color: theme.colors.textPrimary,
                            ),
                          ),
                        ),
                        Pressable(
                          onTap: () =>
                              setState(() => _calendarOpen = !_calendarOpen),
                          shape: BorderRadius.circular(5),
                          child: Container(
                            width: 26,
                            height: 26,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: theme.colors.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: theme.colors.hairline,
                                width: 0.8,
                              ),
                            ),
                            child: AnimatedRotation(
                              turns: _calendarOpen ? 0 : 0.5,
                              duration: KitMotion.duration(
                                context,
                                KitMotion.enter,
                              ),
                              child: BarGlyph(
                                BarIcons.chevronDown,
                                size: 11,
                                color: theme.colors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Reveal(
                    open: _calendarOpen,
                    child: const Padding(
                      padding: EdgeInsets.fromLTRB(14, 0, 14, 14),
                      child: CompactMonthCalendar(showHeader: false),
                    ),
                  ),
                ],
              ),
            ),
            if (settings.widgets.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              KitGlass(
                material: material,
                tier: KitTier.popover,
                radius: radius,
                grouped: true,
                child: _ArchUserWidgetsSection(
                  services: widget.services,
                  onClose: widget.onClose,
                  padding: const EdgeInsets.all(12),
                  plateRadius: 8,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Caelestia full-height right-edge M3 notification sidebar
/// with stacked alert groups and quick clear actions.
class _CaelestiaNotifSidebar extends ConsumerWidget {
  const _CaelestiaNotifSidebar({
    required this.services,
    required this.side,
    required this.barHeight,
    required this.onClose,
  });

  final ShellServices services;
  final PanelEdge side;
  final double barHeight;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final state = ref.watch(desktopNotificationsProvider);
    final groups = state.groups;
    final dnd = state.doNotDisturb;
    final total = groups.fold<int>(0, (acc, g) => acc + g.members.length);
    final clearable = groups.any((g) => g.clearable);
    final topPad = side == PanelEdge.top ? barHeight + 8 : 12.0;
    final bottomPad = side == PanelEdge.bottom ? barHeight + 8 : 12.0;

    return Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          12,
          topPad,
          side == PanelEdge.right ? barHeight + 8 : 12,
          bottomPad,
        ),
        child: SizedBox(
          width: 360,
          child: KitGlass(
            material: kitMaterialOf(context, KitTier.popover),
            tier: KitTier.popover,
            radius: style.outer(theme, 24),
            fade: KitLayer.of(context).animation,
            child: Stack(
              children: <Widget>[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 14, 10),
                      child: Row(
                        children: <Widget>[
                          Text(
                            context.tr('Notifications'),
                            style: BarType.title.copyWith(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: theme.colors.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$total',
                              style: BarType.caption.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (settings.ncShowDndToggle) ...<Widget>[
                            Pressable(
                              onTap: () => ref
                                  .read(desktopNotificationsProvider.notifier)
                                  .toggleDoNotDisturb(),
                              scale: Pressable.small,
                              shape: BorderRadius.circular(14),
                              child: Container(
                                height: 26,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: dnd
                                      ? accent
                                      : theme.colors.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    BarGlyph(
                                      BarIcons.moonFill,
                                      size: 11,
                                      color: dnd
                                          ? onAccent
                                          : theme.colors.textSecondary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      context.tr('Focus'),
                                      style: BarType.caption.copyWith(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: dnd
                                            ? onAccent
                                            : theme.colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Pressable(
                            onTap: onClose,
                            shape: BorderRadius.circular(14),
                            wash: true,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: BarGlyph(
                                BarIcons.xmark,
                                size: 12,
                                color: theme.colors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(height: 1, color: theme.colors.hairline),
                    if (settings.widgets.isNotEmpty) ...<Widget>[
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 196),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                          child: _ArchUserWidgetsSection(
                            services: services,
                            onClose: onClose,
                            plateRadius: style.corner(16),
                          ),
                        ),
                      ),
                      Container(height: 1, color: theme.colors.hairline),
                    ],
                    Expanded(
                      child: _ArchNotifFeed(
                        services: services,
                        side: side,
                        barHeight: barHeight,
                        onClose: onClose,
                        emptyBuilder: (context) => Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(24),
                                ),
                                alignment: Alignment.center,
                                child: BarGlyph(
                                  BarIcons.bell,
                                  size: 20,
                                  color: accent,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                context.tr('All up to date!'),
                                style: BarType.title.copyWith(
                                  fontSize: 13.5,
                                  color: theme.colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (clearable)
                  Positioned(
                    right: 16,
                    bottom: 16,
                    child: Pressable(
                      onTap: () => ref
                          .read(desktopNotificationsProvider.notifier)
                          .clearAll(),
                      shape: BorderRadius.circular(18),
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            BarGlyph(
                              BarIcons.trash,
                              size: 13,
                              color: onAccent,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              context.tr('Clear All'),
                              style: BarType.caption.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: onAccent,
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
      ),
    );
  }
}

/// HyprPanel right-side Clock, Calendar & Notifications popover
/// featuring large Catppuccin pastel
/// digital clock card above the unified month calendar and notification feed.
class _HyprPanelClockMenu extends ConsumerWidget {
  const _HyprPanelClockMenu({
    required this.services,
    required this.side,
    required this.barHeight,
    required this.onClose,
  });

  final ShellServices services;
  final PanelEdge side;
  final double barHeight;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final dark = theme.brightness == Brightness.dark;
    final cardBg = theme.colors.surfaceContainerHigh;
    final border = theme.colors.hairline;
    final cPink = dark ? const Color(0xfff5c2e7) : const Color(0xffea76cb);
    final cTeal = dark ? const Color(0xff94e2d5) : const Color(0xff179299);
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final date = DateTime(now.year, now.month, now.day);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Card 1: Big pastel Catppuccin digital clock (top-right)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border, width: 0.8),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  '$hh:$mm',
                  style: BarType.title.copyWith(
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                    color: cPink,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  calendarDayLabel(context, date),
                  style: BarType.caption.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cTeal,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Card 2: Interactive month calendar (middle-right)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border, width: 0.8),
            ),
            child: const CompactMonthCalendar(),
          ),
          const SizedBox(height: 10),
          // Card 3: Catppuccin Weather Card (bottom-right)
          const _HyprPanelWeatherCard(),
          const SizedBox(height: 10),
          // Card 4: Notifications feed with DND switch
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: Container(
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: border, width: 0.8),
              ),
              child: _Column(
                services: services,
                side: side,
                barHeight: barHeight,
                notifications: true,
                widgets: false,
                framed: true,
                showDndToggle: settings.ncShowDndToggle,
                onClose: onClose,
              ),
            ),
          ),
          if (settings.widgets.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: border, width: 0.8),
              ),
              child: _ArchUserWidgetsSection(
                services: services,
                onClose: onClose,
                plateRadius: 8,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HyprPanelWeatherCard extends StatefulWidget {
  const _HyprPanelWeatherCard();

  @override
  State<_HyprPanelWeatherCard> createState() => _HyprPanelWeatherCardState();
}

class _HyprPanelWeatherCardState extends State<_HyprPanelWeatherCard> {
  WeatherSummary? _summary = cachedWeatherSummary;

  @override
  void initState() {
    super.initState();
    unawaited(
      fetchWeatherSummary().then((w) {
        if (mounted && w != null) setState(() => _summary = w);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final cYellow = dark ? const Color(0xfff9e2af) : const Color(0xffdf8e1d);
    final cSky = dark ? const Color(0xff89dceb) : const Color(0xff04a5e5);
    final w = _summary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colors.hairline, width: 0.8),
      ),
      child: Row(
        children: <Widget>[
          BarGlyph(w?.icon ?? BarIcons.sunMax, size: 22, color: cYellow),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  w == null
                      ? context.tr('Weather')
                      : '${w.city} · ${context.tr(w.condition)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 12,
                    color: theme.colors.textPrimary,
                  ),
                ),
                Text(
                  w == null
                      ? context.tr('Offline')
                      : 'H:${w.highC}°  L:${w.lowC}° · ${w.windKmh} km/h · ${w.humidity}%',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.caption.copyWith(
                    fontSize: 10.5,
                    color: cSky,
                  ),
                ),
              ],
            ),
          ),
          Text(
            w == null ? '--°' : '${w.tempC}°C',
            style: BarType.title.copyWith(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: cYellow,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Omarchy 0px monospace Clock/Calendar popup with Year Progress bar.
class _OmarchyClockPanel extends ConsumerWidget {
  const _OmarchyClockPanel({
    required this.services,
    required this.side,
    required this.barHeight,
    required this.onClose,
  });

  final ShellServices services;
  final PanelEdge side;
  final double barHeight;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final fg = theme.colors.textPrimary;
    final sub = theme.colors.textSecondary;
    final line = fg.withValues(alpha: 0.20);
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dayOfYear = today.difference(DateTime(now.year, 1, 1)).inDays + 1;
    final daysInYear =
        DateTime(now.year + 1, 1, 1).difference(DateTime(now.year, 1, 1)).inDays;
    final yearRatio = (dayOfYear / daysInYear).clamp(0.0, 1.0);
    final yearPct = (yearRatio * 100).round();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final hasNotifs = ref.watch(
      desktopNotificationsProvider.select((s) => s.groups.isNotEmpty),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                '$hh:$mm',
                style: BarType.title.copyWith(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: fg,
                  fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  calendarDayLabel(context, today).toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.caption.copyWith(
                    fontSize: 11,
                    letterSpacing: 0.8,
                    fontWeight: FontWeight.w600,
                    color: sub,
                  ),
                ),
              ),
              if (settings.ncShowDndToggle)
                Pressable(
                  onTap: () => ref
                      .read(desktopNotificationsProvider.notifier)
                      .toggleDoNotDisturb(),
                  scale: Pressable.small,
                  shape: BorderRadius.circular(3),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: dnd
                          ? accent.withValues(alpha: 0.22)
                          : const Color(0x00000000),
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(
                        color: dnd ? accent : line,
                        width: 0.9,
                      ),
                    ),
                    child: Text(
                      context.tr('Focus').toUpperCase(),
                      style: BarType.caption.copyWith(
                        fontSize: 10,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w700,
                        color: dnd ? accent : sub,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Container(height: 1, color: line),
          const SizedBox(height: 10),
          const CompactMonthCalendar(),
          const SizedBox(height: 10),
          Container(height: 1, color: line),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Text(
                context.tr('YEAR'),
                style: BarType.caption.copyWith(
                  fontSize: 10.5,
                  letterSpacing: 1.0,
                  fontWeight: FontWeight.w700,
                  color: sub,
                ),
              ),
              const Spacer(),
              Text(
                '$yearPct%',
                style: BarType.caption.copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: fg,
                  fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Container(
            height: 6,
            color: fg.withValues(alpha: 0.14),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: yearRatio.clamp(0.02, 1.0),
              child: ColoredBox(color: fg.withValues(alpha: 0.86)),
            ),
          ),
          if (hasNotifs) ...<Widget>[
            const SizedBox(height: 10),
            Container(height: 1, color: line),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 168),
              child: _ArchNotifFeed(
                services: services,
                side: side,
                barHeight: barHeight,
                onClose: onClose,
                compact: true,
                expand: false,
              ),
            ),
          ],
          if (settings.widgets.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Container(height: 1, color: line),
            const SizedBox(height: 10),
            _ArchUserWidgetsSection(
              services: services,
              onClose: onClose,
              plateRadius: 4,
            ),
          ],
        ],
      ),
    );
  }
}

/// KDE Plasma 6 dual-pane Digital Clock & Notifications Breeze popup.
class _PlasmaDigitalClockPanel extends ConsumerWidget {
  const _PlasmaDigitalClockPanel({
    required this.services,
    required this.side,
    required this.barHeight,
    required this.onClose,
  });

  final ShellServices services;
  final PanelEdge side;
  final double barHeight;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    return SizedBox(
      height: 356,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 8),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          context.tr('Today'),
                          style: BarType.title.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: theme.colors.textPrimary,
                          ),
                        ),
                      ),
                      if (settings.ncShowDndToggle) ...<Widget>[
                        Text(
                          context.tr('Do Not Disturb'),
                          style: BarType.caption.copyWith(
                            fontSize: 11,
                            color: theme.colors.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        MacSwitch(
                          value: dnd,
                          onChanged: (_) => ref
                              .read(desktopNotificationsProvider.notifier)
                              .toggleDoNotDisturb(),
                        ),
                      ],
                    ],
                  ),
                ),
                Container(height: 1, color: theme.colors.hairline),
                Expanded(
                  child: _ArchNotifFeed(
                    services: services,
                    side: side,
                    barHeight: barHeight,
                    onClose: onClose,
                  ),
                ),
              ],
            ),
          ),
          Container(width: 1, color: theme.colors.hairline),
          SizedBox(
            width: 260,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const CompactMonthCalendar(),
                  if (settings.widgets.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 12),
                    _ArchUserWidgetsSection(
                      services: services,
                      onClose: onClose,
                      plateRadius: 8,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Framed Date, Calendar & Notification feed for desktop shells without
/// macOS desktop widget grids (`material`, `noctalia`, `cosmic`, `cutefish`, `taskbar`).
class _DesktopDateNotifPanel extends ConsumerWidget {
  const _DesktopDateNotifPanel({
    required this.services,
    required this.side,
    required this.barHeight,
    required this.onClose,
  });

  final ShellServices services;
  final PanelEdge side;
  final double barHeight;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final accent = style.accent(theme);
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final hasAny = ref.watch(
      desktopNotificationsProvider.select((s) => s.groups.isNotEmpty),
    );
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  calendarDayLabel(context, today),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              if (settings.ncShowDndToggle) ...<Widget>[
                Text(
                  context.tr('Do Not Disturb'),
                  style: BarType.caption.copyWith(
                    fontSize: 11,
                    color: theme.colors.textSecondary,
                  ),
                ),
                const SizedBox(width: 6),
                MacSwitch(
                  value: dnd,
                  onChanged: (_) => ref
                      .read(desktopNotificationsProvider.notifier)
                      .toggleDoNotDisturb(),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(style.corner(12)),
            ),
            child: const CompactMonthCalendar(),
          ),
          if (settings.widgets.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            _ArchUserWidgetsSection(
              services: services,
              onClose: onClose,
              plateRadius: style.corner(12),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Text(
                context.tr('Notifications'),
                style: BarType.title.copyWith(
                  fontSize: 12,
                  color: theme.colors.textSecondary,
                ),
              ),
              const Spacer(),
              if (hasAny)
                Pressable(
                  onTap: () => ref
                      .read(desktopNotificationsProvider.notifier)
                      .clearAll(),
                  shape: BorderRadius.circular(10),
                  wash: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    child: Text(
                      context.tr('Clear All'),
                      style: BarType.caption.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: _ArchNotifFeed(
              services: services,
              side: side,
              barHeight: barHeight,
              onClose: onClose,
              expand: false,
            ),
          ),
        ],
      ),
    );
  }
}
