part of 'bar_settings_panel.dart';

extension _BarItemsTrayTiersSection on _BarSettingsPanelState {
  Widget _buildTrayTierOrderSection(
    BuildContext context, {
    required BarSettings s,
    required _Save save,
    required ShellServices? services,
    required List<String> trayIds,
  }) {
    final liveByKey = <String, String>{};
    final liveKeys = <String>[];
    for (final id in trayIds) {
      final key = trayNames.of(id).key;
      if (!liveByKey.containsKey(key)) {
        liveByKey[key] = id;
        liveKeys.add(key);
      }
    }
    final builtinByKey = <String, (String, IconData)>{
      for (final (key, label, icon) in _BarItemsSettingsPage._collapsibleStatusCatalog)
        key: (label, icon),
    };
    final offlineSniKeys = <String>[
      for (final key in <String>{
        ...s.trayShown,
        ...s.trayHidden,
        ...s.trayAlwaysHidden,
        ...s.trayNever,
        ...s.trayOrder,
      })
        if (!key.startsWith('status.') && !liveByKey.containsKey(key)) key,
    ];
    final availableKeys = <String>[
      ...liveKeys,
      for (final item in _BarItemsSettingsPage._collapsibleStatusCatalog) item.$1,
      ...offlineSniKeys,
    ];
    final availableSet = availableKeys.toSet();
    final orderedKeys = <String>[];
    final emitted = <String>{};
    for (final raw in s.trayOrder) {
      if (availableSet.contains(raw) && emitted.add(raw)) {
        orderedKeys.add(raw);
      }
    }
    for (final key in availableKeys) {
      if (emitted.add(key)) orderedKeys.add(key);
    }

    final part = s.partitionTrayItems(
      availableKeys,
      usageCounts: trayUsage.counts,
    );
    final shownSet = s.trayShown;
    final hiddenSet = s.trayHidden.toSet();
    final alwaysHiddenSet = s.trayAlwaysHidden;
    final neverSet = s.trayNever.toSet();
    final hasRules =
        shownSet.isNotEmpty ||
        hiddenSet.isNotEmpty ||
        alwaysHiddenSet.isNotEmpty ||
        neverSet.isNotEmpty ||
        s.trayOrder.isNotEmpty;

    String labelForKey(String key) {
      final liveId = liveByKey[key];
      if (liveId != null) return trayNames.of(liveId).title;
      final builtin = builtinByKey[key];
      if (builtin != null) return context.tr(builtin.$1);
      return key;
    }

    final combinedLaneKeys = <String>[
      ...part.alwaysHidden,
      ...part.hidden,
      ...part.shown,
      ...part.never,
    ];

    void dropIntoSection(
      String draggedKey,
      TrayItemTier targetTier, {
      String? beforeKey,
    }) {
      final canonical = canonicalTrayItemKey(draggedKey);
      if (isTrayNonCollapsibleKey(canonical) &&
          targetTier != TrayItemTier.shown &&
          targetTier != TrayItemTier.auto) {
        return;
      }
      final laneList = switch (targetTier) {
        TrayItemTier.alwaysHidden => part.alwaysHidden,
        TrayItemTier.hidden => part.hidden,
        TrayItemTier.shown => part.shown,
        _ => part.shown,
      };
      var targetCombinedIndex = switch (targetTier) {
        TrayItemTier.alwaysHidden => 0,
        TrayItemTier.hidden => part.alwaysHidden.length,
        _ => part.alwaysHidden.length + part.hidden.length,
      };
      if (beforeKey != null) {
        final idxInLane = laneList.indexOf(beforeKey);
        if (idxInLane >= 0) {
          targetCombinedIndex += idxInLane;
        } else {
          targetCombinedIndex += laneList.length;
        }
      } else {
        targetCombinedIndex += laneList.length;
      }
      final effectiveTier =
          !s.trayEnableAlwaysHidden && targetTier == TrayItemTier.alwaysHidden
          ? TrayItemTier.hidden
          : targetTier;
      save(
        (cur) => cur.withTrayRulesUpdate(
          reorderTrayItem(
            key: canonical,
            targetIndex: targetCombinedIndex,
            targetTier: effectiveTier,
            currentKeys: combinedLaneKeys,
            order: cur.trayOrder,
            shown: cur.trayShown,
            hidden: cur.trayHidden.toSet(),
            alwaysHidden: cur.trayAlwaysHidden,
            never: cur.trayNever.toSet(),
          ),
        ),
      );
    }

    final filterQuery = _trayFilter.trim().toLowerCase();
    List<String> applyFilter(List<String> keys) => filterQuery.isEmpty
        ? keys
        : keys
              .where(
                (k) =>
                    labelForKey(k).toLowerCase().contains(filterQuery) ||
                    k.toLowerCase().contains(filterQuery),
              )
              .toList(growable: false);

    Widget buildIconForKey(String key, bool enabled) {
      final liveId = liveByKey[key];
      final builtin = builtinByKey[key];
      if (liveId != null && services != null) {
        return IgnorePointer(
          child: SizedBox(
            width: 16,
            height: 16,
            child: Center(
              child: services.buildSystemTray(
                context,
                horizontal: true,
                itemIds: <String>[liveId],
              ),
            ),
          ),
        );
      }
      if (builtin != null) {
        return BarGlyph(
          builtin.$2,
          size: 14,
          color: context.shellTheme.colors.textPrimary,
        );
      }
      return Icon(
        Icons.extension_outlined,
        size: 14,
        color: context.shellTheme.colors.textTertiary,
      );
    }

    Widget buildChip(
      String key,
      TrayItemTier laneTier, {
      bool isOffline = false,
      bool isNever = false,
    }) {
      final builtin = builtinByKey[key];
      final enabled = builtin != null ? s.trayCollapseBuiltinStatus : s.showTray;
      final label = labelForKey(key);
      final configuredTier = effectiveTrayItemTier(
        key,
        shownPins: shownSet,
        hiddenSet: hiddenSet,
        alwaysHiddenSet: alwaysHiddenSet,
        neverSet: neverSet,
      );
      final isAuto = configuredTier == TrayItemTier.auto;
      final theme = context.shellTheme;
      final style = KitStyle.of(context);
      final accent = style.accent(theme);
      final ink = theme.colors.textPrimary;

      Widget pill = Builder(
        builder: (chipCtx) => GestureDetector(
          onTapUp: !enabled
              ? null
              : (d) {
                  if (isNever) {
                    save((cur) => cur.withTrayItemTier(key, TrayItemTier.auto));
                  } else {
                    showTrayItemTierMenu(
                      context: chipCtx,
                      ref: ref,
                      key: key,
                      title: label,
                      settings: s,
                      globalPosition: d.globalPosition,
                    );
                  }
                },
          onSecondaryTapUp: !enabled
              ? null
              : (d) => showTrayItemTierMenu(
                  context: chipCtx,
                  ref: ref,
                  key: key,
                  title: label,
                  settings: s,
                  globalPosition: d.globalPosition,
                ),
          child: AnimatedOpacity(
            duration: KitMotion.duration(context, KitMotion.fill),
            opacity: enabled ? 1.0 : 0.42,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: ink.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(style.corner(8)),
                border: Border.all(
                  color: ink.withValues(alpha: 0.12),
                  width: 0.75,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  buildIconForKey(key, enabled),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 130),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitSettingsType.caption(
                        context,
                        color: theme.colors.textPrimary,
                      ).copyWith(fontWeight: FontWeight.w500),
                    ),
                  ),
                  if (isAuto && !isNever) ...<Widget>[
                    const SizedBox(width: 5),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.7),
                        borderRadius: style.disc(5),
                      ),
                    ),
                  ] else if (isOffline) ...<Widget>[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.circle_outlined,
                      size: 8,
                      color: theme.colors.textTertiary,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );

      if (!enabled || isNever) return pill;

      return DragTarget<String>(
        onWillAcceptWithDetails: (details) => details.data != key,
        onAcceptWithDetails: (details) =>
            dropIntoSection(details.data, laneTier, beforeKey: key),
        builder: (context, candidate, _) => Draggable<String>(
          data: key,
          feedback: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: theme.panelColor(theme.colors.surfaceContainer),
                borderRadius: BorderRadius.circular(style.corner(8)),
                border: Border.all(color: accent.withValues(alpha: 0.7)),
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x28000000),
                    blurRadius: 8,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  buildIconForKey(key, true),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: KitSettingsType.caption(
                      context,
                      color: theme.colors.textPrimary,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.3, child: pill),
          child: DecoratedBox(
            decoration: candidate.isNotEmpty
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(style.corner(8)),
                    border: Border(left: BorderSide(color: accent, width: 2)),
                  )
                : const BoxDecoration(),
            child: pill,
          ),
        ),
      );
    }

    Widget buildLane({
      required String title,
      required TrayItemTier tier,
      required List<String> rawKeys,
      bool collapsibleStatusOnly = false,
    }) {
      final filteredKeys = applyFilter(rawKeys);
      final theme = context.shellTheme;
      final style = KitStyle.of(context);
      final accent = style.accent(theme);
      final ink = theme.colors.textPrimary;

      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  title,
                  style: KitSettingsType.rowLabel(context),
                ),
                const SizedBox(width: 6),
                Text(
                  '${rawKeys.length}',
                  style: KitSettingsType.caption(context),
                ),
                const Spacer(),
                if (rawKeys.length >= 2)
                  Pressable(
                    onTap: () {
                      final sorted = sortTraySectionAlphabetically(
                        sectionKeys: rawKeys,
                        order: s.trayOrder,
                        allKnownKeys: availableKeys,
                        labelForKey: labelForKey,
                      );
                      save((cur) => cur.withTrayOrder(sorted));
                    },
                    scale: 0.96,
                    child: Text(
                      context.tr('Sort A→Z'),
                      style: KitSettingsType.caption(
                        context,
                        color: accent,
                      ).copyWith(fontWeight: FontWeight.w500),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            DragTarget<String>(
              onWillAcceptWithDetails: (details) => true,
              onAcceptWithDetails: (details) =>
                  dropIntoSection(details.data, tier),
              builder: (context, candidates, _) => AnimatedContainer(
                duration: KitMotion.duration(context, KitMotion.fill),
                constraints: const BoxConstraints(minHeight: 42),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: candidates.isNotEmpty
                      ? accent.withValues(alpha: 0.08)
                      : ink.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(style.corner(10)),
                  border: Border.all(
                    color: candidates.isNotEmpty
                        ? accent.withValues(alpha: 0.55)
                        : ink.withValues(alpha: 0.09),
                    width: candidates.isNotEmpty ? 1.2 : 0.75,
                  ),
                ),
                child: filteredKeys.isEmpty
                    ? Center(
                        child: Text(
                          filterQuery.isNotEmpty
                              ? context.tr('No matching items')
                              : context.tr('Drag icons here'),
                          style: KitSettingsType.caption(context),
                        ),
                      )
                    : Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          for (final k in filteredKeys)
                            buildChip(
                              k,
                              tier,
                              isOffline:
                                  liveByKey[k] == null &&
                                  builtinByKey[k] == null,
                            ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      );
    }

    final neverFiltered = applyFilter(part.never);
    final theme = context.shellTheme;

    return KitSettingsSection(
      title: context.tr('Selective Item Tiers & Order'),
      note: context.tr(
        'Drag icons between bars to change visibility or reorder them; click any icon chip to pick Auto, Shown, Hidden, Always Hidden, or Never.',
      ),
      resetLabel: hasRules ? context.tr('Reset') : null,
      onReset: hasRules
          ? () => save(
              (cur) => cur.copyWith(
                trayShown: const <String>{},
                trayHidden: const <String>[],
                trayAlwaysHidden: const <String>{},
                trayNever: const <String>[],
                trayOrder: const <String>[],
              ),
            )
          : null,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
          child: KitTextField(
            controller: _trayFilterCtrl,
            height: 32,
            hintText: context.tr('Filter icons…'),
            leading: BarGlyph(
              BarIcons.search,
              size: 13,
              color: theme.colors.textSecondary,
            ),
            trailing: _trayFilter.isNotEmpty
                ? GestureDetector(
                    onTap: () => _refreshState(() {
                      _trayFilterCtrl.clear();
                      _trayFilter = '';
                    }),
                    child: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: theme.colors.textSecondary,
                    ),
                  )
                : null,
            onChanged: (val) => _refreshState(() => _trayFilter = val),
          ),
        ),
        buildLane(
          title: context.tr('Shown'),
          tier: TrayItemTier.shown,
          rawKeys: part.shown,
        ),
        buildLane(
          title: context.tr('Hidden'),
          tier: TrayItemTier.hidden,
          rawKeys: part.hidden,
        ),
        if (s.trayEnableAlwaysHidden)
          buildLane(
            title: context.tr('Always Hidden'),
            tier: TrayItemTier.alwaysHidden,
            rawKeys: part.alwaysHidden,
          ),
        if (neverFiltered.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  '${context.tr('Hidden completely')} (${part.never.length})',
                  style: KitSettingsType.note(context),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final k in neverFiltered)
                      buildChip(
                        k,
                        TrayItemTier.never,
                        isOffline:
                            liveByKey[k] == null && builtinByKey[k] == null,
                        isNever: true,
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

}
