part of 'tray_flyout.dart';

extension _TrayPopoverOverflow on _TrayPopoverState {
  // ---- 1) Ice Bar Floating Shelf (BarTrayFold.floatingBar) ----

  Widget _buildFloatingShelf(
    BuildContext context, {
    required BarSettings settings,
    required List<_FlyoutEntry> hiddenItems,
    required List<_FlyoutEntry> alwaysHiddenItems,
    required List<_FlyoutEntry> combinedItems,
    required List<String> allOrder,
    required double density,
  }) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);

    if (hiddenItems.isEmpty && alwaysHiddenItems.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 10 * density,
          vertical: 6 * density,
        ),
        child: Text(
          context.tr('No folded tray icons.'),
          style: BarType.menuRow.copyWith(color: theme.colors.textTertiary),
        ),
      );
    }

    Widget buildShelfTile(
      _FlyoutEntry entry,
      int globalIndex, {
      required bool stagger,
    }) {
      final tile = _wrapDragAndMenu(
        context,
        entry: entry,
        list: combinedItems,
        allOrder: allOrder,
        settings: settings,
        child: Tooltip(
          message:
              '${entry.title}\n${context.tr('Shift+Right-click to pin or move')}',
          child: TrayInteractiveSlot(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            radius: style.corner(8),
            hoverColor: ink.withValues(alpha: 0.10),
            pressColor: ink.withValues(alpha: 0.16),
            hoverScale: 1.06,
            pressScale: 0.90,
            dropIndicatorEdge: (_draggingKey != null && _dropIndex == globalIndex)
                ? AxisDirection.left
                : null,
            accentColor: accent,
            child: _buildIconContent(
              context,
              entry,
              settings,
              ink,
              maxExtent: 22,
            ),
          ),
        ),
      );
      if (!stagger) return tile;
      return TrayStaggerReveal(
        axis: Axis.horizontal,
        index: globalIndex,
        stepMs: 12,
        maxDelayMs: 72,
        slideOffset: 4.0,
        child: tile,
      );
    }

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 10 * density,
        vertical: 5 * density,
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < hiddenItems.length; i++) ...<Widget>[
              if (i > 0) SizedBox(width: 4 * density),
              buildShelfTile(hiddenItems[i], i, stagger: true),
            ],
            if (alwaysHiddenItems.isNotEmpty) ...<Widget>[
              TraySpringReveal(
                expanded: _showAlwaysHidden,
                axis: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (hiddenItems.isNotEmpty) ...<Widget>[
                      SizedBox(width: 6 * density),
                      Container(
                        width: 1,
                        height: 16 * density,
                        color: ink.withValues(alpha: 0.14),
                      ),
                      SizedBox(width: 6 * density),
                    ],
                    for (var j = 0; j < alwaysHiddenItems.length; j++) ...<Widget>[
                      if (j > 0) SizedBox(width: 4 * density),
                      buildShelfTile(
                        alwaysHiddenItems[j],
                        hiddenItems.length + j,
                        stagger: false,
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: 6 * density),
              _AlwaysHiddenToggleChip(
                active: _showAlwaysHidden,
                count: alwaysHiddenItems.length,
                compact: true,
                onTap: () => _refreshTray(() {
                  _showAlwaysHidden = !_showAlwaysHidden;
                  shellSurfaceRuntime.trayState().setPopupAlwaysHidden(
                    _showAlwaysHidden,
                  );
                }),
              ),
            ],
            SizedBox(width: 4 * density),
            _SmallIconAction(
              icon: BarIcons.search,
              tooltip: context.tr('Search Menu Bar Icons…'),
              onTap: () {
                widget.onClose();
                shellSurfaceRuntime.trayState().openSearch();
              },
            ),
            SizedBox(width: 4 * density),
            _SmallIconAction(
              icon: BarIcons.gear,
              tooltip: context.tr('Tray Settings…'),
              onTap: _openSettings,
            ),
          ],
        ),
      ),
    );
  }

  // ---- 2) Windows 11 Grid Flyout (BarTrayFold.popover) ----

  Widget _buildGridFlyout(
    BuildContext context, {
    required BarSettings settings,
    required List<_FlyoutEntry> hiddenItems,
    required List<_FlyoutEntry> alwaysHiddenItems,
    required List<_FlyoutEntry> combinedItems,
    required List<String> allOrder,
    required double density,
  }) {
    final ink = context.shellTheme.colors.textPrimary;
    TrayOverflowTileEntry toTile(_FlyoutEntry entry) => TrayOverflowTileEntry(
      key: entry.key,
      instanceId: entry.instanceId,
      title: entry.title,
      tier: entry.tier,
      sniId: entry.sniId,
      isStatusItem: entry.isStatusItem,
      iconBuilder: (ctx, maxExtent) =>
          _buildIconContent(ctx, entry, settings, ink, maxExtent: maxExtent),
    );
    return TrayOverflowGridPopover(
      services: widget.services,
      settings: settings,
      hiddenEntries: <TrayOverflowTileEntry>[
        for (final entry in hiddenItems) toTile(entry),
      ],
      alwaysHiddenEntries: <TrayOverflowTileEntry>[
        for (final entry in alwaysHiddenItems) toTile(entry),
      ],
      allOrder: allOrder,
      showAlwaysHidden: _showAlwaysHidden,
      onToggleAlwaysHidden: () => _refreshTray(() {
        _showAlwaysHidden = !_showAlwaysHidden;
        shellSurfaceRuntime.trayState().setPopupAlwaysHidden(_showAlwaysHidden);
      }),
      onPauseAutoClose: () => _autoClose?.cancel(),
      onResumeAutoClose: _arm,
      onClose: widget.onClose,
      onOpenSettings: _openSettings,
    );
  }

  // ---- 3) KDE Plasma Labeled Drawer (BarTrayFold.labeledDrawer) ----

  Widget _buildLabeledDrawer(
    BuildContext context, {
    required BarSettings settings,
    required List<_FlyoutEntry> hiddenItems,
    required List<_FlyoutEntry> alwaysHiddenItems,
    required List<String> allOrder,
    required double density,
  }) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final arranging = shellSurfaceRuntime.trayState().arrangeMode;

    Widget buildCardList(
      List<_FlyoutEntry> items,
      bool twoCols, {
      required bool stagger,
    }) {
      final combined = <String>[
        for (final e in hiddenItems) e.key,
        for (final e in alwaysHiddenItems) e.key,
      ];
      return LayoutBuilder(
        builder: (context, constraints) {
          final maxW = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 320.0;
          final gap = 6.0 * density;
          final cols = twoCols && maxW >= 250 ? 2 : 1;
          final cardW = (maxW - gap * (cols - 1)) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: <Widget>[
              for (var i = 0; i < items.length; i++)
                SizedBox(
                  width: cardW,
                  child: TrayStaggerReveal(
                    axis: Axis.vertical,
                    index: i,
                    enabled: stagger,
                    stepMs: 14,
                    maxDelayMs: 84,
                    slideOffset: 5.0,
                    child: _wrapDragAndMenu(
                      context,
                      entry: items[i],
                      list: items,
                      allOrder: combined.isEmpty ? allOrder : combined,
                      settings: settings,
                      child: _LabeledDrawerCard(
                        entry: items[i],
                        accent: accent,
                        highlighted: _draggingKey != null && _dropIndex == i,
                        iconWidget: _buildIconContent(
                          context,
                          items[i],
                          settings,
                          ink,
                          maxExtent: 20,
                        ),
                        onCycleTier: () => updateTrayItemTier(
                          ref,
                          key: items[i].key,
                          tier: nextTrayItemTier(items[i].tier),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
    }

    return Padding(
      padding: EdgeInsets.all(10 * density),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    context.tr('Tray items'),
                    style: BarType.menuRow.copyWith(
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                ),
                _SmallIconAction(
                  icon: BarIcons.search,
                  tooltip: context.tr('Search Menu Bar Icons…'),
                  onTap: () {
                    widget.onClose();
                    shellSurfaceRuntime.trayState().openSearch();
                  },
                ),
                const SizedBox(width: 6),
                _SmallPillButton(
                  label: context.tr(arranging ? 'Done' : 'Arrange Icons'),
                  active: arranging,
                  onTap: shellSurfaceRuntime.trayState().toggleArrangeMode,
                ),
                const SizedBox(width: 6),
                _SmallIconAction(
                  icon: BarIcons.gear,
                  tooltip: context.tr('Tray Settings…'),
                  onTap: _openSettings,
                ),
              ],
            ),
            SizedBox(height: 8 * density),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (hiddenItems.isEmpty && alwaysHiddenItems.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          context.tr('No folded tray icons.'),
                          textAlign: TextAlign.center,
                          style: BarType.menuRow.copyWith(
                            color: theme.colors.textTertiary,
                          ),
                        ),
                      )
                    else ...<Widget>[
                      if (hiddenItems.isNotEmpty)
                        buildCardList(hiddenItems, true, stagger: true),
                      if (alwaysHiddenItems.isNotEmpty) ...<Widget>[
                        SizedBox(height: hiddenItems.isNotEmpty ? 10 : 0),
                        TrayActionChip(
                          onTap: () => _refreshTray(
                            () => _showAlwaysHidden = !_showAlwaysHidden,
                          ),
                          radius: style.corner(7),
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          hoverFillColor: ink.withValues(alpha: 0.06),
                          pressFillColor: ink.withValues(alpha: 0.11),
                          hoverScale: 1.0,
                          pressScale: 0.985,
                          child: Row(
                            children: <Widget>[
                              AnimatedRotation(
                                duration: KitMotion.duration(
                                  context,
                                  const Duration(milliseconds: 180),
                                ),
                                curve: KitMotion.outCubic,
                                turns: _showAlwaysHidden ? 0.25 : 0.0,
                                child: Icon(
                                  BarIcons.chevronRight,
                                  size: 11,
                                  color: theme.colors.textSecondary,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                context.tr('Always Hidden'),
                                style: BarType.caption.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: theme.colors.textSecondary,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '(${alwaysHiddenItems.length})',
                                style: BarType.caption.copyWith(
                                  color: theme.colors.textTertiary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TraySpringReveal(
                          expanded: _showAlwaysHidden,
                          axis: Axis.vertical,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: buildCardList(
                              alwaysHiddenItems,
                              true,
                              stagger: false,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

}
