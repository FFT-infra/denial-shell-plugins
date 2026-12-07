part of 'bar_settings_panel.dart';

extension _BarItemsSettingsPage on _BarSettingsPanelState {
  static Map<String, (String, IconData)> get _statusItems =>
      _BarSettingsPanelState._statusItems;

  static bool _shown(BarSettings s, String id) => switch (id) {
    'tray' => s.showTray,
    'wifi' => s.showWifi,
    'bluetooth' => s.showBluetooth,
    'volume' => s.showVolume,
    'battery' => s.showBattery,
    'keyboard' => s.showKeyboard,
    'search' => s.showSearch,
    'clipboard' => s.showClipboard,
    'notifications' => s.showNotifications,
    'controlcenter' => s.showControlCenter,
    _ => s.showSettingsButton,
  };

  static BarSettings _show(BarSettings s, String id, bool v) => switch (id) {
    'tray' => s.copyWith(showTray: v),
    'wifi' => s.copyWith(showWifi: v),
    'bluetooth' => s.copyWith(showBluetooth: v),
    'volume' => s.copyWith(showVolume: v),
    'battery' => s.copyWith(showBattery: v),
    'keyboard' => s.copyWith(showKeyboard: v),
    'search' => s.copyWith(showSearch: v),
    'clipboard' => s.copyWith(showClipboard: v),
    'notifications' => s.copyWith(showNotifications: v),
    'controlcenter' => s.copyWith(showControlCenter: v),
    _ => s.copyWith(showSettingsButton: v),
  };

  static const List<(String, String, IconData)> _collapsibleStatusCatalog =
      <(String, String, IconData)>[
        ('status.wifi', 'Wi-Fi', BarIcons.wifi),
        ('status.bluetooth', 'Bluetooth', BarIcons.bluetooth),
        ('status.battery', 'Battery', BarIcons.batteryFull),
        ('status.volume', 'Sound', BarIcons.speaker3Fill),
        ('status.caffeine', 'Caffeine', Icons.coffee_rounded),
        ('status.clipboard', 'Clipboard History', BarIcons.clipboard),
        ('status.vitals', 'System Vitals', BarIcons.cpu),
        ('status.media', 'Now Playing', BarIcons.playFill),
        ('status.mic', 'Microphone', Icons.mic_rounded),
        ('status.keyboard', 'Keyboard layout', BarIcons.globe),
        ('status.bell', 'Notifications', BarIcons.bellFill),
        ('status.privacy', 'Privacy', BarIcons.eyeSlash),
      ];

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
      for (final (key, label, icon) in _collapsibleStatusCatalog)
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
      for (final item in _collapsibleStatusCatalog) item.$1,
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

  List<Widget> _itemsAndClock(BuildContext context, BarSettings s, _Save save) {
    final services = widget.services;
    final trayIds = services == null
        ? const <String>[]
        : ref.watch(services.trayItemIds);
    trayNames.resolve(trayIds);

    final order = <String>[
      ...<String>{...s.statusOrder, ..._statusItems.keys},
    ].where(_statusItems.containsKey).toList();
    final foldingActive =
        s.collapseItems ||
        s.trayHidden.isNotEmpty ||
        s.trayAlwaysHidden.isNotEmpty ||
        s.trayAutoHideByFreq ||
        s.trayCollapseBuiltinStatus;
    final trayCollapseModified =
        s.collapseItems ||
        s.trayFold != BarTrayFold.inline ||
        s.collapseAutoSeconds != 15 ||
        s.trayAutoHideByFreq ||
        s.trayAutoHideThreshold != 3 ||
        s.trayShowDivider ||
        s.trayHighlightHidden ||
        s.trayInlineHoverExpand ||
        !s.trayExpandOnScroll ||
        !s.trayAutoRehideOnOutsideClick ||
        s.trayCollapseBuiltinStatus ||
        !s.trayEnableAlwaysHidden ||
        s.trayDragModifier != BarTrayDragModifier.alt ||
        !s.trayShowAllOnDrag ||
        !s.trayModClickAlwaysHidden ||
        !s.trayDoubleClickAlwaysHidden ||
        s.trayHoverDelayMs != 150 ||
        s.trayDividerStyle != BarTrayDividerStyle.chevron ||
        s.trayRehideStrategy != BarTrayRehideStrategy.smart ||
        s.trayTempShowSeconds != 8 ||
        s.trayFloatingLocation != BarTrayFloatingLocation.dynamic ||
        s.trayItemSpacingOffset != 0 ||
        s.trayHideAppMenusWhenCrowded ||
        s.traySurfaceAttentionItems;
    const vitalsCatalog = <(String, String)>[
      ('cpu', 'CPU'),
      ('ram', 'Memory'),
      ('gpu', 'GPU'),
      ('temp', 'Temperature'),
      ('net', 'Network'),
    ];
    return <Widget>[
      KitSettingsSection(
        title: context.tr('Left side'),
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('System menu'),
            value: s.hasPart(BarPart.system),
            onChanged: (v) => save((s) => s.withPart(BarPart.system, v)),
          ),
          KitSettingsToggle(
            label: context.tr('Application name'),
            value: s.hasPart(BarPart.app),
            onChanged: (v) => save((s) => s.withPart(BarPart.app, v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show app icon beside application name'),
            value: s.barShowAppIcon,
            enabled: s.hasPart(BarPart.app),
            onReset: s.barShowAppIcon
                ? () => save((s) => s.copyWith(barShowAppIcon: false))
                : null,
            onChanged: (v) => save((s) => s.copyWith(barShowAppIcon: v)),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('System Menu'),
        note: context.tr(
          'Optional shortcut rows inside the top-left System Menu.',
        ),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('System Menu icon'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    if (s.systemMenuIcon != 'auto' ||
                        s.systemMenuIconPath.isNotEmpty)
                      Pressable(
                        onTap: () => save(
                          (s) => s.copyWith(
                            systemMenuIcon: 'auto',
                            systemMenuIconPath: '',
                          ),
                        ),
                        scale: 0.96,
                        child: Text(
                          context.tr('Reset'),
                          style: KitSettingsType.caption(
                            context,
                            color: KitStyle.of(context).accent(
                              context.shellTheme,
                            ),
                          ).copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final item in systemMenuIconCatalog)
                      _SystemIconChoiceChip(
                        meta: item,
                        selected:
                            s.systemMenuIconPath.isEmpty &&
                            s.systemMenuIcon == item.id,
                        colorful: s.systemMenuIconColorful,
                        onTap: () => save(
                          (s) => s.copyWith(
                            systemMenuIcon: item.id,
                            systemMenuIconPath: '',
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          _AboutImagePickerRow(
            label: context.tr('Custom system menu icon'),
            hint: context.tr(
              'Optional PNG/JPEG/WebP path (overrides built-in icon)',
            ),
            path: s.systemMenuIconPath,
            onChanged: (path) =>
                save((s) => s.copyWith(systemMenuIconPath: path)),
          ),
          KitSettingsToggle(
            label: context.tr('Colorful system menu icon'),
            note: context.tr(
              'Use brand or multi-color styling instead of matching the bar text color.',
            ),
            value: s.systemMenuIconColorful,
            onReset: s.systemMenuIconColorful
                ? () => save((s) => s.copyWith(systemMenuIconColorful: false))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(systemMenuIconColorful: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show Shell Settings…'),
            value: s.systemMenuShowShellSettings,
            onReset: !s.systemMenuShowShellSettings
                ? () => save(
                    (s) => s.copyWith(systemMenuShowShellSettings: true),
                  )
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(systemMenuShowShellSettings: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show Change Wallpaper…'),
            value: s.systemMenuShowWallpaper,
            onReset: s.systemMenuShowWallpaper
                ? () => save((s) => s.copyWith(systemMenuShowWallpaper: false))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(systemMenuShowWallpaper: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show Caffeine'),
            value: s.systemMenuShowCaffeine,
            onReset: s.systemMenuShowCaffeine
                ? () => save((s) => s.copyWith(systemMenuShowCaffeine: false))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(systemMenuShowCaffeine: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show Shortcuts Cheat Sheet'),
            value: s.systemMenuShowShortcuts,
            onReset: s.systemMenuShowShortcuts
                ? () => save((s) => s.copyWith(systemMenuShowShortcuts: false))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(systemMenuShowShortcuts: v)),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('About This System'),
        note: context.tr(
          'Use a photo of your hardware or a custom illustration, and choose which Fastfetch fields appear.',
        ),
        children: <Widget>[
          _AboutImagePickerRow(
            path: s.aboutImagePath,
            onChanged: (path) => save((s) => s.copyWith(aboutImagePath: path)),
          ),
          KitSettingsSegmentedRow<String>(
            label: context.tr('Image fit'),
            value: s.aboutImageFit,
            onReset: s.aboutImageFit != 'contain'
                ? () => save((s) => s.copyWith(aboutImageFit: 'contain'))
                : null,
            options: <KitSegmentOption<String>>[
              KitSegmentOption<String>(
                value: 'contain',
                label: context.tr('Contain'),
              ),
              KitSegmentOption<String>(
                value: 'cover',
                label: context.tr('Cover'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(aboutImageFit: v)),
          ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: context.tr('Image height'),
              value: s.aboutImageHeight,
              min: BarMetric.aboutImageHeightMin,
              max: BarMetric.aboutImageHeightMax,
              step: 4,
              text: (v) => '${v.round()} px',
              onReset: (s.aboutImageHeight - BarMetric.aboutImageHeight).abs() > 1
                  ? () => save(
                      (s) => s.copyWith(
                        aboutImageHeight: BarMetric.aboutImageHeight,
                      ),
                    )
                  : null,
              onChanged: (v) => save((s) => s.copyWith(aboutImageHeight: v)),
            ),
            second: KitSettingsSlider(
              label: context.tr('Corner radius'),
              value: s.aboutImageRadius,
              min: BarMetric.aboutImageRadiusMin,
              max: BarMetric.aboutImageRadiusMax,
              step: 2,
              text: (v) => '${v.round()} px',
              onReset: (s.aboutImageRadius - BarMetric.aboutImageRadius).abs() > 1
                  ? () => save(
                      (s) => s.copyWith(
                        aboutImageRadius: BarMetric.aboutImageRadius,
                      ),
                    )
                  : null,
              onChanged: (v) => save((s) => s.copyWith(aboutImageRadius: v)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Displayed fields'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    if (s.aboutFields.join(',') !=
                        defaultAboutFields.join(','))
                      Pressable(
                        onTap: () => save(
                          (s) => s.copyWith(aboutFields: defaultAboutFields),
                        ),
                        scale: 0.96,
                        child: Text(
                          context.tr('Reset'),
                          style: KitSettingsType.caption(
                            context,
                            color: KitStyle.of(context).accent(
                              context.shellTheme,
                            ),
                          ).copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final (id, label) in const <(String, String)>[
                      ('chip', 'Chip'),
                      ('gpu', 'Graphics'),
                      ('memory', 'Memory'),
                      ('disk', 'Disk'),
                      ('display', 'Display'),
                      ('os', 'OS'),
                      ('kernel', 'Kernel'),
                      ('host', 'Host'),
                      ('uptime', 'Uptime'),
                      ('shell', 'Shell'),
                    ])
                      KitSettingsChip(
                        label: context.tr(label),
                        selected: s.aboutFields.contains(id),
                        onTap: () {
                          final on = s.aboutFields.contains(id);
                          if (on && s.aboutFields.length <= 1) return;
                          final nextSet = s.aboutFields.toSet();
                          if (on) {
                            nextSet.remove(id);
                          } else {
                            nextSet.add(id);
                          }
                          const allOrder = <String>[
                            'chip',
                            'gpu',
                            'memory',
                            'disk',
                            'display',
                            'os',
                            'kernel',
                            'host',
                            'uptime',
                            'shell',
                          ];
                          final ordered = <String>[
                            for (final f in allOrder)
                              if (nextSet.contains(f)) f,
                          ];
                          save((s) => s.copyWith(aboutFields: ordered));
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Window Title & Vitals'),
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('Show app icon in window title'),
            value: s.windowTitleShowIcon,
            onReset: !s.windowTitleShowIcon
                ? () => save((s) => s.copyWith(windowTitleShowIcon: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(windowTitleShowIcon: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Window title max width'),
            value: s.windowTitleMaxWidth,
            min: BarMetric.windowTitleMaxWidthMin,
            max: BarMetric.windowTitleMaxWidthMax,
            step: 10,
            text: (v) => '${v.round()} px',
            onReset: s.windowTitleMaxWidth != BarMetric.windowTitleMaxWidth
                ? () => save(
                    (s) => s.copyWith(
                      windowTitleMaxWidth: BarMetric.windowTitleMaxWidth,
                    ),
                  )
                : null,
            onChanged: (v) => save((s) => s.copyWith(windowTitleMaxWidth: v)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Vitals metrics'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    if (s.vitalsMetrics.join(',') !=
                        defaultVitalsMetrics.join(','))
                      Pressable(
                        onTap: () => save(
                          (s) => s.copyWith(vitalsMetrics: defaultVitalsMetrics),
                        ),
                        scale: 0.96,
                        child: Text(
                          context.tr('Reset'),
                          style: KitSettingsType.caption(
                            context,
                            color: KitStyle.of(context).accent(
                              context.shellTheme,
                            ),
                          ).copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final (id, label) in vitalsCatalog)
                      KitSettingsChip(
                        label: context.tr(label),
                        selected: s.vitalsMetrics.contains(id),
                        onTap: () {
                          final on = s.vitalsMetrics.contains(id);
                          if (on && s.vitalsMetrics.length <= 1) return;
                          final nextSet = s.vitalsMetrics.toSet();
                          if (on) {
                            nextSet.remove(id);
                          } else {
                            nextSet.add(id);
                          }
                          final ordered = <String>[
                            for (final item in vitalsCatalog)
                              if (nextSet.contains(item.$1)) item.$1,
                          ];
                          save((s) => s.copyWith(vitalsMetrics: ordered));
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
          KitSettingsToggle(
            label: context.tr('Show icons in vitals pill'),
            value: s.vitalsShowIcons,
            onReset: !s.vitalsShowIcons
                ? () => save((s) => s.copyWith(vitalsShowIcons: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(vitalsShowIcons: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Peek mode for bar widgets'),
            note: context.tr(
              'Show compact icons at rest and smoothly reveal live readouts on hover.',
            ),
            value: s.widgetPeek,
            onReset: s.widgetPeek
                ? () => save((s) => s.copyWith(widgetPeek: false))
                : null,
            onChanged: (v) => save((s) => s.copyWith(widgetPeek: v)),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Right side'),
        note: context.tr(
          'Drag the handle to change the order in the menu bar.',
        ),
        children: <Widget>[
          _OrderList(
            ids: order,
            onReorder: (ids) => save((s) => s.copyWith(statusOrder: ids)),
            rowBuilder: (id) => (
              icon: _statusItems[id]!.$2,
              label: context.tr(_statusItems[id]!.$1),
              value: _shown(s, id),
              onChanged: (v) => save((s) => _show(s, id, v)),
              mode: id == 'volume'
                  ? (s.volumeVisibility == BarStatusVisibility.never
                        ? BarStatusVisibility.always
                        : s.volumeVisibility)
                  : id == 'keyboard'
                  ? (s.keyboardVisibility == BarStatusVisibility.never
                        ? BarStatusVisibility.whenActive
                        : s.keyboardVisibility)
                  : null,
              onModeChanged: id == 'volume'
                  ? (mode) => save((s) => s.withVolumeVisibility(mode))
                  : id == 'keyboard'
                  ? (mode) => save((s) => s.withKeyboardVisibility(mode))
                  : null,
            ),
          ),
          KitSettingsRow(
            label: context.tr('Now Playing'),
            note: context.tr(
              'Applies when the Now Playing part is placed in the menu bar.',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _StatusVisibilityChip(
                  mode: s.mediaVisibility == BarStatusVisibility.never
                      ? BarStatusVisibility.always
                      : s.mediaVisibility,
                  enabled: s.mediaVisibility != BarStatusVisibility.never,
                  onChanged: (mode) => save((s) => s.withMediaVisibility(mode)),
                ),
                const SizedBox(width: 6),
                Transform.scale(
                  scale: 0.88,
                  alignment: Alignment.centerRight,
                  child: KitSwitch(
                    value: s.mediaVisibility != BarStatusVisibility.never,
                    onChanged: (on) => save(
                      (s) => s.withMediaVisibility(
                        on
                            ? BarStatusVisibility.always
                            : BarStatusVisibility.never,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Clock & Notifications'),
        note: context.tr(
          'Widgets are arranged from the Edit Widgets button at the bottom of the column; Control Center has its own Edit Controls button.',
        ),
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('24-hour clock'),
            value: s.clockFormat24h,
            onReset: !s.clockFormat24h
                ? () => save((s) => s.copyWith(clockFormat24h: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(clockFormat24h: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show seconds'),
            value: s.clockShowSeconds,
            onReset: s.clockShowSeconds
                ? () => save((s) => s.copyWith(clockShowSeconds: false))
                : null,
            onChanged: (v) => save((s) => s.copyWith(clockShowSeconds: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show the date'),
            value: s.clockShowDate,
            onReset: !s.clockShowDate
                ? () => save((s) => s.copyWith(clockShowDate: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(clockShowDate: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show the day of the week'),
            value: s.clockShowWeekday,
            enabled: s.clockShowDate,
            note: s.clockShowDate
                ? null
                : context.tr('Turn on “Show the date” first.'),
            onReset: !s.clockShowWeekday
                ? () => save((s) => s.copyWith(clockShowWeekday: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(clockShowWeekday: v)),
          ),
          _InlineTextSettingRow(
            label: context.tr('Custom clock format'),
            note: context.tr(
              'Optional pattern (e.g. HH:mm:ss, EEE d MMM); leave blank for system format.',
            ),
            hint: 'HH:mm EEE d MMM',
            value: s.clockCustomFormat ?? '',
            maxLength: 40,
            onChanged: (v) => save((s) => s.copyWith(clockCustomFormat: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Open notifications and widgets from the clock'),
            value: s.mergedNotificationCenter,
            onReset: !s.mergedNotificationCenter
                ? () => save((s) => s.copyWith(mergedNotificationCenter: true))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(mergedNotificationCenter: v)),
          ),
          KitSettingsSegmentedRow<int>(
            label: context.tr('Notification Center widget columns'),
            value: s.ncWidgetColumns,
            onReset: s.ncWidgetColumns != BarMetric.ncWidgetColumns
                ? () => save(
                    (s) => s.copyWith(
                      ncWidgetColumns: BarMetric.ncWidgetColumns,
                    ),
                  )
                : null,
            options: <KitSegmentOption<int>>[
              for (
                var cols = BarMetric.ncWidgetColumnsMin;
                cols <= BarMetric.ncWidgetColumnsMax;
                cols++
              )
                KitSegmentOption<int>(value: cols, label: '$cols'),
            ],
            onChanged: (v) => save((s) => s.copyWith(ncWidgetColumns: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show Do Not Disturb toggle in header'),
            value: s.ncShowDndToggle,
            onReset: !s.ncShowDndToggle
                ? () => save((s) => s.copyWith(ncShowDndToggle: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(ncShowDndToggle: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show search and app filter bar in Notification Centre'),
            value: s.ncShowFilterBar,
            onReset: s.ncShowFilterBar
                ? () => save((s) => s.copyWith(ncShowFilterBar: false))
                : null,
            onChanged: (v) => save((s) => s.copyWith(ncShowFilterBar: v)),
          ),
          KitSettingsSegmentedRow<bool?>(
            label: context.tr('Control Center power strip'),
            value: s.ccShowPowerRow,
            onReset: s.ccShowPowerRow != null
                ? () => save((s) => s.copyWith(ccShowPowerRow: null))
                : null,
            options: <KitSegmentOption<bool?>>[
              KitSegmentOption<bool?>(
                value: null,
                label: context.tr('Follow look'),
              ),
              KitSegmentOption<bool?>(
                value: true,
                label: context.tr('Shown'),
              ),
              KitSegmentOption<bool?>(
                value: false,
                label: context.tr('Hidden'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(ccShowPowerRow: v)),
          ),
          KitSettingsSegmentedRow<BarCcSliderReading>(
            label: context.tr('Slider percentage'),
            value: s.ccSliderReading,
            onReset: s.ccSliderReading != BarCcSliderReading.followLook
                ? () => save(
                    (s) => s.copyWith(
                      ccSliderReading: BarCcSliderReading.followLook,
                    ),
                  )
                : null,
            options: <KitSegmentOption<BarCcSliderReading>>[
              KitSegmentOption<BarCcSliderReading>(
                value: BarCcSliderReading.followLook,
                label: context.tr('Follow look'),
              ),
              KitSegmentOption<BarCcSliderReading>(
                value: BarCcSliderReading.whileDragging,
                label: context.tr('While dragging'),
              ),
              KitSegmentOption<BarCcSliderReading>(
                value: BarCcSliderReading.always,
                label: context.tr('Always'),
              ),
              KitSegmentOption<BarCcSliderReading>(
                value: BarCcSliderReading.hidden,
                label: context.tr('Hidden'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(ccSliderReading: v)),
          ),
          KitSettingsSegmentedRow<BarCcDetailLayout>(
            label: context.tr('Control Center detail style'),
            value: s.ccDetailLayout,
            onReset: s.ccDetailLayout != BarCcDetailLayout.followLook
                ? () => save(
                    (s) => s.copyWith(
                      ccDetailLayout: BarCcDetailLayout.followLook,
                    ),
                  )
                : null,
            options: <KitSegmentOption<BarCcDetailLayout>>[
              KitSegmentOption<BarCcDetailLayout>(
                value: BarCcDetailLayout.followLook,
                label: context.tr('Follow look'),
              ),
              KitSegmentOption<BarCcDetailLayout>(
                value: BarCcDetailLayout.compactPopover,
                label: context.tr('Compact'),
              ),
              KitSegmentOption<BarCcDetailLayout>(
                value: BarCcDetailLayout.fullPanel,
                label: context.tr('Expanded'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(ccDetailLayout: v)),
          ),
          _motionChipRow<BarCcOpenMotion>(
            context,
            label: context.tr('Open animation'),
            value: s.ccOpenMotion,
            defaultValue: BarCcOpenMotion.dissolve,
            values: BarCcOpenMotion.values,
            labelFor: (motion) => switch (motion) {
              BarCcOpenMotion.dissolve => context.tr('Glass dissolve'),
              BarCcOpenMotion.softBloom => context.tr('Soft bloom'),
              BarCcOpenMotion.cascade => context.tr('Cascade'),
              BarCcOpenMotion.spring => context.tr('Spring'),
              BarCcOpenMotion.instant => context.tr('Instant'),
            },
            onSelected: (motion) => save((s) => s.copyWith(ccOpenMotion: motion)),
          ),
          _motionChipRow<BarPopoverMotion>(
            context,
            label: context.tr('Status popover animation'),
            value: s.popoverMotion,
            defaultValue: BarPopoverMotion.subtle,
            values: BarPopoverMotion.values,
            labelFor: (motion) => switch (motion) {
              BarPopoverMotion.subtle => context.tr('Subtle (macOS)'),
              BarPopoverMotion.softBloom => context.tr('Soft bloom'),
              BarPopoverMotion.spring => context.tr('Spring'),
              BarPopoverMotion.instant => context.tr('Instant'),
            },
            onSelected: (motion) => save((s) => s.copyWith(popoverMotion: motion)),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Tray & Menu Bar Collapse'),
        resetLabel: trayCollapseModified ? context.tr('Reset') : null,
        onReset: trayCollapseModified
            ? () => save(
                (s) => s.copyWith(
                  collapseItems: false,
                  trayFold: BarTrayFold.inline,
                  collapseAutoSeconds: 15,
                  trayAutoHideByFreq: false,
                  trayAutoHideThreshold: 3,
                  trayShowDivider: false,
                  trayHighlightHidden: false,
                  trayInlineHoverExpand: false,
                  trayExpandOnScroll: true,
                  trayAutoRehideOnOutsideClick: true,
                  trayCollapseBuiltinStatus: false,
                  trayEnableAlwaysHidden: true,
                  trayDragModifier: BarTrayDragModifier.alt,
                  trayShowAllOnDrag: true,
                  trayModClickAlwaysHidden: true,
                  trayDoubleClickAlwaysHidden: true,
                  trayHoverDelayMs: 150,
                  trayDividerStyle: BarTrayDividerStyle.chevron,
                  trayRehideStrategy: BarTrayRehideStrategy.smart,
                  trayTempShowSeconds: 8,
                  trayFloatingLocation: BarTrayFloatingLocation.dynamic,
                  trayItemSpacingOffset: 0,
                  trayHideAppMenusWhenCrowded: false,
                  traySurfaceAttentionItems: false,
                ),
              )
            : null,
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('Icons in colour'),
            value: s.trayColour,
            enabled: s.showTray,
            note: s.showTray
                ? null
                : context.tr(
                    'Enable System tray above to change icon appearance.',
                  ),
            onChanged: (v) => save((s) => s.copyWith(trayColour: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Collect tray icons'),
            value: s.collapseItems,
            enabled: s.showTray,
            note: !s.showTray
                ? context.tr('System tray is turned off.')
                : s.trayHidden.isNotEmpty || s.trayAlwaysHidden.isNotEmpty
                ? context.tr(
                    'Items marked Hidden below are collected either way; this adds every other icon.',
                  )
                : null,
            onChanged: (v) => save((s) => s.copyWith(collapseItems: v)),
          ),
          KitSettingsActionRow(
            icon: Icons.tune_rounded,
            label: kitIsChinese(context)
                ? '展开托盘收纳策略与 3 档图标排列板'
                : 'Tray Folding Rules & 3-Tier Icon Board',
            note: kitIsChinese(context)
                ? '折叠样式、悬停/滚轮触发、频率收纳及逐图标拖动排列。'
                : 'Collapse style, hover/scroll rules, usage folding, and per-icon tier board.',
            trailingText: _trayFoldExpanded
                ? (kitIsChinese(context) ? '收起' : 'Hide')
                : trayFoldModeLabel(context, s.trayFold),
            onTap: () =>
                _refreshState(() => _trayFoldExpanded = !_trayFoldExpanded),
          ),
          if (_trayFoldExpanded) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Collapse style'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    if (s.trayFold != BarTrayFold.inline)
                      Pressable(
                        onTap: () => save(
                          (s) => s.copyWith(trayFold: BarTrayFold.inline),
                        ),
                        scale: 0.96,
                        child: Text(
                          context.tr('Reset'),
                          style: KitSettingsType.caption(
                            context,
                            color: KitStyle.of(context).accent(
                              context.shellTheme,
                            ),
                          ).copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                  ],
                ),
                if (!s.showTray)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      context.tr('System tray is turned off.'),
                      style: KitSettingsType.caption(context),
                    ),
                  )
                else if (s.trayFold == BarTrayFold.controlCenter &&
                    !s.showControlCenter)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      context.tr(
                        'Control Center is off in the menu bar, so the icons open in a grid instead.',
                      ),
                      style: KitSettingsType.caption(context),
                    ),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final mode in BarTrayFold.values)
                      KitSettingsChip(
                        label: trayFoldModeLabel(context, mode),
                        selected: s.trayFold == mode,
                        enabled: s.showTray,
                        onTap: () => save((s) => s.copyWith(trayFold: mode)),
                      ),
                  ],
                ),
              ],
            ),
          ),
          KitSettingsSegmentedRow<BarTrayDragModifier>(
            label: context.tr('Drag modifier'),
            enabled: s.showTray,
            value: s.trayDragModifier,
            onReset: s.trayDragModifier != BarTrayDragModifier.alt
                ? () => save(
                    (s) => s.copyWith(trayDragModifier: BarTrayDragModifier.alt),
                  )
                : null,
            options: <KitSegmentOption<BarTrayDragModifier>>[
              const KitSegmentOption<BarTrayDragModifier>(
                value: BarTrayDragModifier.alt,
                label: 'Alt',
              ),
              const KitSegmentOption<BarTrayDragModifier>(
                value: BarTrayDragModifier.shift,
                label: 'Shift',
              ),
              const KitSegmentOption<BarTrayDragModifier>(
                value: BarTrayDragModifier.superKey,
                label: 'Super',
              ),
              const KitSegmentOption<BarTrayDragModifier>(
                value: BarTrayDragModifier.ctrl,
                label: 'Ctrl',
              ),
              KitSegmentOption<BarTrayDragModifier>(
                value: BarTrayDragModifier.none,
                label: context.tr('Off'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(trayDragModifier: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Reveal all sections while dragging'),
            enabled: s.showTray,
            value: s.trayShowAllOnDrag,
            onChanged: (v) => save((s) => s.copyWith(trayShowAllOnDrag: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Enable Always Hidden section'),
            enabled: s.showTray,
            value: s.trayEnableAlwaysHidden,
            onChanged: (v) =>
                save((s) => s.copyWith(trayEnableAlwaysHidden: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Modifier-click for Always Hidden'),
            enabled: s.showTray && s.trayEnableAlwaysHidden,
            value: s.trayModClickAlwaysHidden,
            onChanged: (v) =>
                save((s) => s.copyWith(trayModClickAlwaysHidden: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Double-click for Always Hidden'),
            enabled: s.showTray && s.trayEnableAlwaysHidden,
            value: s.trayDoubleClickAlwaysHidden,
            onChanged: (v) =>
                save((s) => s.copyWith(trayDoubleClickAlwaysHidden: v)),
          ),
          KitSettingsSegmentedRow<BarTrayDividerStyle>(
            label: context.tr('Divider style'),
            enabled: s.showTray,
            value: s.trayDividerStyle,
            onReset: s.trayDividerStyle != BarTrayDividerStyle.chevron
                ? () => save(
                    (s) => s.copyWith(
                      trayDividerStyle: BarTrayDividerStyle.chevron,
                    ),
                  )
                : null,
            options: <KitSegmentOption<BarTrayDividerStyle>>[
              KitSegmentOption<BarTrayDividerStyle>(
                value: BarTrayDividerStyle.chevron,
                label: context.tr('Chevron'),
              ),
              KitSegmentOption<BarTrayDividerStyle>(
                value: BarTrayDividerStyle.dot,
                label: context.tr('Dot'),
              ),
              KitSegmentOption<BarTrayDividerStyle>(
                value: BarTrayDividerStyle.none,
                label: context.tr('None'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(trayDividerStyle: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show divider'),
            value: s.trayShowDivider,
            enabled: s.showTray,
            onChanged: (v) => save((s) => s.copyWith(trayShowDivider: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Highlight hidden zone'),
            value: s.trayHighlightHidden,
            enabled: s.showTray,
            onChanged: (v) => save((s) => s.copyWith(trayHighlightHidden: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Expand inline on hover'),
            value: s.trayInlineHoverExpand,
            enabled: s.showTray && s.trayFold == BarTrayFold.inline,
            onChanged: (v) =>
                save((s) => s.copyWith(trayInlineHoverExpand: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Hover expand delay'),
            enabled:
                s.showTray &&
                (s.trayFold == BarTrayFold.hover || s.trayInlineHoverExpand),
            value: s.trayHoverDelayMs.toDouble().clamp(0, 1000),
            min: 0,
            max: 1000,
            step: 50,
            text: (v) => context.tr('{} ms', v.round()),
            onReset: s.trayHoverDelayMs != 150
                ? () => save((s) => s.copyWith(trayHoverDelayMs: 150))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(trayHoverDelayMs: v.round())),
          ),
          KitSettingsToggle(
            label: context.tr('Expand on scroll'),
            value: s.trayExpandOnScroll,
            enabled: s.showTray,
            onChanged: (v) => save((s) => s.copyWith(trayExpandOnScroll: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Re-hide on outside click'),
            value: s.trayAutoRehideOnOutsideClick,
            enabled: s.showTray,
            onChanged: (v) =>
                save((s) => s.copyWith(trayAutoRehideOnOutsideClick: v)),
          ),
          KitSettingsSegmentedRow<BarTrayRehideStrategy>(
            label: context.tr('Auto-rehide strategy'),
            enabled: s.showTray,
            value: s.trayRehideStrategy,
            onReset: s.trayRehideStrategy != BarTrayRehideStrategy.smart
                ? () => save(
                    (s) => s.copyWith(
                      trayRehideStrategy: BarTrayRehideStrategy.smart,
                    ),
                  )
                : null,
            options: <KitSegmentOption<BarTrayRehideStrategy>>[
              KitSegmentOption<BarTrayRehideStrategy>(
                value: BarTrayRehideStrategy.smart,
                label: context.tr('Smart'),
              ),
              KitSegmentOption<BarTrayRehideStrategy>(
                value: BarTrayRehideStrategy.timed,
                label: context.tr('Timed'),
              ),
              KitSegmentOption<BarTrayRehideStrategy>(
                value: BarTrayRehideStrategy.focusedApp,
                label: context.tr('Focus'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(trayRehideStrategy: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Keep opened hidden items visible'),
            enabled: s.showTray,
            value: s.trayTempShowSeconds.toDouble().clamp(0, 30),
            min: 0,
            max: 30,
            step: 1,
            text: (v) =>
                v.round() == 0 ? context.tr('Off') : context.tr('{} s', v.round()),
            onReset: s.trayTempShowSeconds != 8
                ? () => save((s) => s.copyWith(trayTempShowSeconds: 8))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(trayTempShowSeconds: v.round())),
          ),
          KitSettingsSegmentedRow<BarTrayFloatingLocation>(
            label: context.tr('Floating shelf location'),
            enabled: s.showTray && s.trayFold == BarTrayFold.floatingBar,
            value: s.trayFloatingLocation,
            onReset: s.trayFloatingLocation != BarTrayFloatingLocation.dynamic
                ? () => save(
                    (s) => s.copyWith(
                      trayFloatingLocation: BarTrayFloatingLocation.dynamic,
                    ),
                  )
                : null,
            options: <KitSegmentOption<BarTrayFloatingLocation>>[
              KitSegmentOption<BarTrayFloatingLocation>(
                value: BarTrayFloatingLocation.dynamic,
                label: context.tr('Dynamic'),
              ),
              KitSegmentOption<BarTrayFloatingLocation>(
                value: BarTrayFloatingLocation.mousePointer,
                label: context.tr('Pointer'),
              ),
              KitSegmentOption<BarTrayFloatingLocation>(
                value: BarTrayFloatingLocation.triggerIcon,
                label: context.tr('Trigger Icon'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(trayFloatingLocation: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Icon spacing offset'),
            enabled: s.showTray,
            value: s.trayItemSpacingOffset.clamp(-2.0, 8.0),
            min: -2,
            max: 8,
            step: 1,
            text: (v) => '${v.round()} px',
            onReset: s.trayItemSpacingOffset != 0
                ? () => save((s) => s.copyWith(trayItemSpacingOffset: 0))
                : null,
            onChanged: (v) => save((s) => s.copyWith(trayItemSpacingOffset: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Hide app name when expanded'),
            enabled: s.showTray,
            value: s.trayHideAppMenusWhenCrowded,
            onChanged: (v) =>
                save((s) => s.copyWith(trayHideAppMenusWhenCrowded: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Surface attention-seeking icons'),
            enabled: s.showTray,
            value: s.traySurfaceAttentionItems,
            onChanged: (v) =>
                save((s) => s.copyWith(traySurfaceAttentionItems: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Include built-in status items in collapse'),
            note: context.tr(
              'Allow Wi-Fi, Bluetooth, Battery, Volume, and other status pills to tier and collapse alongside tray icons.',
            ),
            value: s.trayCollapseBuiltinStatus,
            onChanged: (v) =>
                save((s) => s.copyWith(trayCollapseBuiltinStatus: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Auto-hide by usage frequency'),
            value: s.trayAutoHideByFreq,
            enabled: s.showTray,
            note: !s.showTray
                ? context.tr('System tray is turned off.')
                : context.tr(
                    'Icons clicked fewer times than the threshold fold automatically.',
                  ),
            onChanged: (v) => save((s) => s.copyWith(trayAutoHideByFreq: v)),
          ),
          KitSettingsRow(
            label: context.tr('Usage threshold'),
            enabled: s.showTray && s.trayAutoHideByFreq,
            note: !s.showTray
                ? context.tr('System tray is turned off.')
                : !s.trayAutoHideByFreq
                ? context.tr('Turn on “Auto-hide by usage frequency” first.')
                : context.tr(
                    'Icons with fewer clicks than this number are folded.',
                  ),
            onReset: s.trayAutoHideThreshold != 3
                ? () => save((s) => s.copyWith(trayAutoHideThreshold: 3))
                : null,
            trailing: KitSettingsStepper(
              value: s.trayAutoHideThreshold,
              min: 1,
              max: 20,
              onChanged: (v) =>
                  save((s) => s.copyWith(trayAutoHideThreshold: v)),
            ),
          ),
          if (trayUsage.counts.isNotEmpty)
            KitSettingsRow(
              label: context.tr('Usage history'),
              note: context.tr('{} recorded', trayUsage.counts.length),
              trailing: KitSettingsButton(
                label: context.tr('Clear history'),
                onTap: trayUsage.clear,
              ),
            ),
          KitSettingsSlider(
            label: context.tr('Fold again after'),
            enabled:
                s.showTray &&
                foldingActive &&
                s.trayFold != BarTrayFold.controlCenter,
            note: !s.showTray
                ? context.tr('System tray is turned off.')
                : !foldingActive
                ? context.tr(
                    'Turn on folding or set an item below to Hidden first.',
                  )
                : s.trayFold == BarTrayFold.controlCenter
                ? context.tr(
                    'Not used while icons sit inside Control Center.',
                  )
                : null,
            value: s.collapseAutoSeconds.toDouble().clamp(0, 120),
            min: 0,
            max: 120,
            step: 5,
            text: (v) => v.round() == 0
                ? context.tr('Never')
                : context.tr('{} s', v.round()),
            onReset: s.collapseAutoSeconds != 15
                ? () => save((s) => s.copyWith(collapseAutoSeconds: 15))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(collapseAutoSeconds: v.round())),
          ),
          KitSettingsRow(
            label: context.tr('Arrange Icons on Menu Bar'),
            note: context.tr(
              'Toggle live drag-reorder and divider shifting directly on the menu bar.',
            ),
            enabled: s.showTray,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KitSettingsButton(
                  label: context.tr('Search Menu Bar Icons'),
                  onTap: s.showTray
                      ? shellSurfaceRuntime.trayState().openSearch
                      : null,
                ),
                const SizedBox(width: 8),
                KitSettingsButton(
                  label: shellSurfaceRuntime.trayState().arrangeMode
                      ? context.tr('Done Arranging')
                      : context.tr('Arrange Icons'),
                  primary: shellSurfaceRuntime.trayState().arrangeMode,
                  onTap: s.showTray
                      ? shellSurfaceRuntime.trayState().toggleArrangeMode
                      : null,
                ),
              ],
            ),
          ),
          ],
        ],
      ),
      if (_trayFoldExpanded)
        _buildTrayTierOrderSection(
          context,
          s: s,
          save: save,
          services: services,
          trayIds: trayIds,
        ),
      KitSettingsSection(
        title: context.tr('Indicators & Menus'),
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('Scroll status icons for volume & brightness'),
            note: context.tr(
              'Adjust volume or screen brightness by scrolling over the speaker or brightness icon.',
            ),
            value: s.barStatusScrollActions,
            onReset: !s.barStatusScrollActions
                ? () => save((s) => s.copyWith(barStatusScrollActions: true))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(barStatusScrollActions: v)),
          ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: context.tr('Volume scroll step'),
              value: s.statusScrollVolumeStep,
              min: BarMetric.statusScrollStepMin,
              max: BarMetric.statusScrollStepMax,
              step: 0.01,
              text: (v) => '${(v * 100).round()}%',
              onReset:
                  (s.statusScrollVolumeStep - BarMetric.statusScrollStep)
                          .abs() >
                      0.005
                  ? () => save(
                      (s) => s.copyWith(
                        statusScrollVolumeStep: BarMetric.statusScrollStep,
                      ),
                    )
                  : null,
              onChanged: (v) =>
                  save((s) => s.copyWith(statusScrollVolumeStep: v)),
            ),
            second: KitSettingsSlider(
              label: context.tr('Brightness scroll step'),
              value: s.statusScrollBrightnessStep,
              min: BarMetric.statusScrollStepMin,
              max: BarMetric.statusScrollStepMax,
              step: 0.01,
              text: (v) => '${(v * 100).round()}%',
              onReset:
                  (s.statusScrollBrightnessStep - BarMetric.statusScrollStep)
                          .abs() >
                      0.005
                  ? () => save(
                      (s) => s.copyWith(
                        statusScrollBrightnessStep: BarMetric.statusScrollStep,
                      ),
                    )
                  : null,
              onChanged: (v) =>
                  save((s) => s.copyWith(statusScrollBrightnessStep: v)),
            ),
          ),
          KitSettingsToggle(
            label: context.tr('Show unread count badge'),
            note: s.showNotifications
                ? null
                : context.tr('Enable Notifications in the list above first.'),
            value: s.bellShowUnreadCount,
            enabled: s.showNotifications,
            onReset: !s.bellShowUnreadCount
                ? () => save((s) => s.copyWith(bellShowUnreadCount: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(bellShowUnreadCount: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Clipboard history limit'),
            value: s.clipboardLimit.toDouble(),
            min: BarMetric.clipboardLimitMin.toDouble(),
            max: BarMetric.clipboardLimitMax.toDouble(),
            step: 5,
            text: (v) => '${v.round()}',
            onReset: s.clipboardLimit != BarMetric.clipboardLimit
                ? () => save(
                    (s) => s.copyWith(clipboardLimit: BarMetric.clipboardLimit),
                  )
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(clipboardLimit: v.round())),
          ),
          KitSettingsToggle(
            label: context.tr('Show percentage'),
            note: s.showBattery
                ? null
                : context.tr('Enable Battery in the list above first.'),
            value: s.showBatteryPercent,
            enabled: s.showBattery,
            onReset: s.showBatteryPercent
                ? () => save((s) => s.copyWith(showBatteryPercent: false))
                : null,
            onChanged: (v) => save((s) => s.copyWith(showBatteryPercent: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show signal & band in Wi-Fi menu'),
            note: context.tr(
              'Clean single-line rows match macOS 26/27; enable for signal strength and frequency details.',
            ),
            value: s.popoverNetworkDetails,
            onReset: s.popoverNetworkDetails
                ? () => save((s) => s.copyWith(popoverNetworkDetails: false))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(popoverNetworkDetails: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show a stop button while recording the screen'),
            value: s.showRecording,
            onChanged: (v) => save((s) => s.copyWith(showRecording: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show a dot while the microphone is in use'),
            value: s.showMic,
            onChanged: (v) => save((s) => s.copyWith(showMic: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show places and servers in Recent Items'),
            value: s.recentPlaces,
            onChanged: (v) => save((s) => s.copyWith(recentPlaces: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show names when the pointer rests on an item'),
            value: s.barTooltipEnabled,
            onReset: !s.barTooltipEnabled
                ? () => save((s) => s.copyWith(barTooltipEnabled: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(barTooltipEnabled: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Tooltip hover delay'),
            value: s.barTooltipDelayMs.toDouble(),
            min: BarMetric.barTooltipDelayMsMin.toDouble(),
            max: BarMetric.barTooltipDelayMsMax.toDouble(),
            step: 50,
            enabled: s.barTooltipEnabled,
            text: (v) => v.round() == 0
                ? context.tr('None')
                : context.tr('{} ms', v.round()),
            onReset: s.barTooltipDelayMs != BarMetric.barTooltipDelayMs
                ? () => save(
                    (s) => s.copyWith(
                      barTooltipDelayMs: BarMetric.barTooltipDelayMs,
                    ),
                  )
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(barTooltipDelayMs: v.round())),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Bar Gestures'),
        children: <Widget>[
          for (final (title, current, onPick)
              in <(
                String,
                BarEmptyClickAction,
                ValueChanged<BarEmptyClickAction>,
              )>[
                (
                  'Double-click empty bar',
                  s.barEmptyDoubleClickAction,
                  (v) => save((s) => s.copyWith(barEmptyDoubleClickAction: v)),
                ),
                (
                  'Middle-click empty bar',
                  s.barEmptyMiddleClickAction,
                  (v) => save((s) => s.copyWith(barEmptyMiddleClickAction: v)),
                ),
              ])
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          context.tr(title),
                          style: KitSettingsType.rowLabel(context),
                        ),
                      ),
                      if (current != BarEmptyClickAction.none)
                        Pressable(
                          onTap: () => onPick(BarEmptyClickAction.none),
                          scale: 0.96,
                          child: Text(
                            context.tr('Reset'),
                            style: KitSettingsType.caption(
                              context,
                              color: KitStyle.of(context).accent(
                                context.shellTheme,
                              ),
                            ).copyWith(fontWeight: FontWeight.w500),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final (action, label)
                          in const <(BarEmptyClickAction, String)>[
                            (BarEmptyClickAction.none, 'None'),
                            (BarEmptyClickAction.overview, 'Overview'),
                            (BarEmptyClickAction.controlCentre, 'Control Center'),
                            (BarEmptyClickAction.notifications, 'Notifications'),
                            (BarEmptyClickAction.toggleAutoHide, 'Auto-Hide'),
                            (BarEmptyClickAction.toggleDnd, 'Do Not Disturb'),
                            (BarEmptyClickAction.toggleCaffeine, 'Caffeine'),
                            (
                              BarEmptyClickAction.toggleTrayFold,
                              'Expand / Collapse Tray',
                            ),
                            (
                              BarEmptyClickAction.toggleTrayAlwaysHidden,
                              'Reveal Always Hidden',
                            ),
                            (
                              BarEmptyClickAction.searchTrayItems,
                              'Search Menu Bar Icons',
                            ),
                            (BarEmptyClickAction.lockScreen, 'Lock Screen'),
                          ])
                        KitSettingsChip(
                          label: context.tr(label),
                          selected: current == action,
                          onTap: () => onPick(action),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          KitSettingsSegmentedRow<BarEmptyScrollAction>(
            label: context.tr('Scroll empty bar'),
            value: s.barEmptyScrollAction,
            onReset: s.barEmptyScrollAction != BarEmptyScrollAction.none
                ? () => save(
                    (s) => s.copyWith(
                      barEmptyScrollAction: BarEmptyScrollAction.none,
                    ),
                  )
                : null,
            options: <KitSegmentOption<BarEmptyScrollAction>>[
              KitSegmentOption<BarEmptyScrollAction>(
                value: BarEmptyScrollAction.none,
                label: context.tr('None'),
              ),
              KitSegmentOption<BarEmptyScrollAction>(
                value: BarEmptyScrollAction.switchWorkspace,
                label: context.tr('Workspaces'),
              ),
              KitSegmentOption<BarEmptyScrollAction>(
                value: BarEmptyScrollAction.volume,
                label: context.tr('Volume'),
              ),
              KitSegmentOption<BarEmptyScrollAction>(
                value: BarEmptyScrollAction.brightness,
                label: context.tr('Brightness'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(barEmptyScrollAction: v)),
          ),
        ],
      ),
    ];
  }
}
