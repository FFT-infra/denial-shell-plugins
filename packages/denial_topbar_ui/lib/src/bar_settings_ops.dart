part of 'bar_settings.dart';

extension BarSettingsOps on BarSettings {
  Map<String, Map<String, Object?>> get effectivePartOptions {
    final zoneOptions = explicitZones?.partOptions;
    if (zoneOptions == null || zoneOptions.isEmpty) return partOptions;
    if (partOptions.isEmpty) return zoneOptions;
    return <String, Map<String, Object?>>{...zoneOptions, ...partOptions};
  }

  /// What the bar draws in its start, centre and end.
  BarZones get zones {
    final opts = effectivePartOptions;
    final explicit = explicitZones;
    if (explicit != null) {
      return (opts.isEmpty
              ? explicit
              : explicit.copyWith(partOptions: opts))
          .sanitized();
    }
    return BarZones.legacy(
      systemMenu: showSystemMenu,
      appMenu: showAppMenu,
      island: islandEnabled,
      workspaces: workspacePlacement.key,
      partOptions: opts,
    );
  }

  /// Returns options configured for bar part [id].
  Map<String, Object?> partOptionsFor(String id) =>
      effectivePartOptions[id] ?? const <String, Object?>{};

  /// Returns a new [BarSettings] with [options] set for bar part [id].
  BarSettings withPartOptions(String id, Map<String, Object?> options) {
    final next = Map<String, Map<String, Object?>>.of(effectivePartOptions);
    final cleaned = sanitizeOptionMap(options);
    if (cleaned.isEmpty || !BarPart.valid(id)) {
      next.remove(id);
    } else {
      next[id] = cleaned;
    }
    final sanitized = BarZones.sanitizePartOptions(next);
    return copyWith(
      partOptions: sanitized,
      zones: explicitZones?.copyWith(partOptions: sanitized),
    );
  }

  /// Updates one option [key] for bar part [id].
  BarSettings withPartOption(String id, String key, Object? value) {
    final current = Map<String, Object?>.of(partOptionsFor(id));
    if (value == null) {
      current.remove(key);
    } else {
      current[key] = value;
    }
    return withPartOptions(id, current);
  }

  /// Returns options configured for Notification Centre widget [id].
  Map<String, Object?> widgetOptionsFor(String id) =>
      widgetOptions[id] ?? const <String, Object?>{};

  /// Returns a new [BarSettings] with [options] set for widget [id].
  BarSettings withWidgetOptions(String id, Map<String, Object?> options) {
    final key = id.trim();
    if (key.isEmpty) return this;
    final next = Map<String, Map<String, Object?>>.of(widgetOptions);
    final cleaned = sanitizeOptionMap(options);
    if (cleaned.isEmpty) {
      next.remove(key);
    } else {
      next[key] = cleaned;
    }
    return copyWith(widgetOptions: next);
  }

  /// Updates one option [key] for widget [id].
  BarSettings withWidgetOption(String id, String key, Object? value) {
    final current = Map<String, Object?>.of(widgetOptionsFor(id));
    if (value == null) {
      current.remove(key);
    } else {
      current[key] = value;
    }
    return withWidgetOptions(id, current);
  }

  /// Custom label for 1-based workspace [index], or `null` if unset.
  String? workspaceName(int index) =>
      WorkspaceNames.customName(workspaceNames, index);

  /// Updates or clears the custom label for 1-based workspace [index].
  BarSettings withWorkspaceName(int index, String? name) =>
      copyWith(workspaceNames: WorkspaceNames.withName(workspaceNames, index, name));

  /// The island needs both its switch and a place in the centre.
  bool get showsIsland =>
      islandEnabled && zones.center.contains(BarPart.island);

  /// The switcher rides inside the island unless a zone holds it.
  bool get workspacesInIsland =>
      workspacePlacement == BarWorkspacePlacement.island &&
      !zones.contains(BarPart.workspaces);

  bool hasPart(String id) =>
      id == BarPart.island ? showsIsland : zones.contains(id);

  /// Shows or hides one of the parts that has had a switch of its own since
  /// before zones: the switch is kept, and arranged zones follow it.
  BarSettings withPart(String id, bool shown) {
    final next = switch (id) {
      BarPart.system => copyWith(showSystemMenu: shown),
      BarPart.app => copyWith(showAppMenu: shown),
      BarPart.island => copyWith(islandEnabled: shown),
      _ => this,
    };
    final zones = explicitZones;
    if (zones == null) return next;
    if (!shown) {
      // The island's switch alone hides it, so it keeps its place.
      return id == BarPart.island
          ? next
          : next.copyWith(zones: zones.without(id));
    }
    if (zones.contains(id)) return next;
    return next.copyWith(
      zones: switch (id) {
        BarPart.system => zones.inserted(0, id, 0),
        BarPart.app => zones.inserted(0, id),
        BarPart.island => zones.inserted(1, id, 0),
        _ => zones.inserted(2, id),
      },
    );
  }

  /// Where the switcher shows, as the older setting names it. Null when an
  /// arranged bar holds it in the centre, which that setting cannot say.
  BarWorkspacePlacement? get workspacesShownIn {
    final zones = explicitZones;
    if (zones == null) return workspacePlacement;
    return switch (zones.sanitized().zoneOf(BarPart.workspaces)) {
      0 => BarWorkspacePlacement.leading,
      2 => BarWorkspacePlacement.trailing,
      1 => null,
      _ =>
        workspacePlacement == BarWorkspacePlacement.island
            ? BarWorkspacePlacement.island
            : BarWorkspacePlacement.hidden,
    };
  }

  BarSettings withWorkspacePlacement(BarWorkspacePlacement placement) {
    final next = copyWith(workspacePlacement: placement);
    final zones = explicitZones?.without(BarPart.workspaces);
    if (zones == null) return next;
    return next.copyWith(
      zones: switch (placement) {
        BarWorkspacePlacement.leading => zones.inserted(
          0,
          BarPart.workspaces,
          zones.start.contains(BarPart.system) ? 1 : 0,
        ),
        BarWorkspacePlacement.trailing => zones.inserted(
          2,
          BarPart.workspaces,
          0,
        ),
        _ => zones,
      },
    );
  }

  /// The settings a preset decides, under the keys they are stored by, as
  /// the bar draws them now: the zones are the ones in force whether or not
  /// they were ever arranged, and an island that is switched off is not in
  /// them.
  Map<String, Object?> layoutJson() {
    final zones = this.zones;
    return <String, Object?>{
      'shape': shape.key,
      'barSide': barSide.key,
      'cap': cap.key,
      'ground': ground.key,
      'groundOpacity': groundOpacity,
      'groundTint': groundTint.key,
      'inkMode': inkMode.key,
      'borderWidth': borderWidth,
      'borderColour': borderColour.key,
      'textScale': textScale,
      'partGap': partGap,
      'edgeMargin': edgeMargin,
      'endInset': endInset,
      'contentPadding': contentPadding,
      'cornerRadius': cornerRadius,
      'partPill': partPill.key,
      'barHeight': barHeight,
      'clockCustomFormat': clockCustomFormat,
      'concaveEdge': concaveEdge,
      'islandNotch': islandNotch,
      'workspaceStyle': workspaceStyle.name,
      'workspacePlacement': workspacesShownIn?.key,
      'collapseItems': collapseItems,
      'trayFold': trayFold.key,
      'trayChevronStyle': trayChevronStyle?.key ?? 'followPreset',
      'trayPopoutOnAttention': trayPopoutOnAttention,
      'trayShowDivider': trayShowDivider,
      'trayHighlightHidden': trayHighlightHidden,
      'trayCollapseBuiltinStatus': trayCollapseBuiltinStatus,
      'volumeVisibility': volumeVisibility.key,
      'mediaVisibility': mediaVisibility.key,
      'focusVisibility': focusVisibility.key,
      'displayVisibility': displayVisibility.key,
      'systemMenuIcon': systemMenuIcon,
      'start': zones.start,
      'center': <String>[
        for (final id in zones.center)
          if (id != BarPart.island || islandEnabled) id,
      ],
      'end': zones.end,
    };
  }

  /// Alias for [withLayout] that applies layout/preset JSON over these settings.
  BarSettings applyLayoutJson(Map<String, Object?> layout) =>
      withLayout(layout);

  /// These settings with a preset's layout keys laid over them. Everything
  /// the preset does not name stays, and an island the preset places is
  /// switched on.
  BarSettings withLayout(Map<String, Object?> layout) {
    final json = <String, dynamic>{};
    writeJson(json);
    final merged = <String, dynamic>{...json, ...layout};
    if (layout.containsKey('workspaceStyle') &&
        !layout.containsKey('workspaceIndicatorStyle')) {
      merged['workspaceIndicatorStyle'] = layout['workspaceStyle'];
    }
    final next = BarSettings.fromJson(merged);
    return next.zones.center.contains(BarPart.island)
        ? next.copyWith(islandEnabled: true)
        : next;
  }

  /// Toggles visibility of a built-in right-side status item by its canonical
  /// [id] (`wifi`, `bluetooth`, `volume`, `display`, `battery`, `focus`,
  /// `search`, `clipboard`, `notifications`, `keyboard`, `media`, `settings`,
  /// `controlcenter`).
  BarSettings withStatusItemVisible(String id, bool visible) => switch (id) {
    'wifi' => copyWith(showWifi: visible),
    'bluetooth' => copyWith(showBluetooth: visible),
    'volume' => copyWith(showVolume: visible),
    'display' => copyWith(
      displayVisibility: visible
          ? BarStatusVisibility.always
          : BarStatusVisibility.never,
    ),
    'battery' => copyWith(showBattery: visible),
    'focus' => copyWith(
      focusVisibility: visible
          ? BarStatusVisibility.always
          : BarStatusVisibility.never,
    ),
    'media' => copyWith(
      mediaVisibility: visible
          ? BarStatusVisibility.always
          : BarStatusVisibility.never,
    ),
    'search' => copyWith(showSearch: visible),
    'clipboard' => copyWith(showClipboard: visible),
    'notifications' => copyWith(showNotifications: visible),
    'keyboard' => copyWith(showKeyboard: visible),
    'settings' => copyWith(showSettingsButton: visible),
    'controlcenter' => copyWith(showControlCenter: visible),
    _ => this,
  };

  /// Sets the macOS 3-state visibility of the built-in Sound indicator.
  BarSettings withVolumeVisibility(BarStatusVisibility mode) =>
      copyWith(volumeVisibility: mode);

  /// Sets the macOS 3-state visibility of the built-in Focus indicator.
  BarSettings withFocusVisibility(BarStatusVisibility mode) =>
      copyWith(focusVisibility: mode);

  /// Sets the macOS 3-state visibility of the built-in Display indicator.
  BarSettings withDisplayVisibility(BarStatusVisibility mode) =>
      copyWith(displayVisibility: mode);

  /// Sets the macOS 3-state visibility of the built-in Keyboard layout indicator.
  BarSettings withKeyboardVisibility(BarStatusVisibility mode) =>
      switch (mode) {
        BarStatusVisibility.always => copyWith(
          showKeyboard: true,
          keyboardAlwaysShow: true,
        ),
        BarStatusVisibility.whenActive => copyWith(
          showKeyboard: true,
          keyboardAlwaysShow: false,
        ),
        BarStatusVisibility.never => copyWith(showKeyboard: false),
      };

  /// Sets the macOS 3-state visibility of the built-in Now Playing indicator.
  BarSettings withMediaVisibility(BarStatusVisibility mode) =>
      copyWith(mediaVisibility: mode);

  /// Returns a complete, immutable JSON representation of these settings.
  Map<String, Object?> toJson() {
    final json = <String, dynamic>{};
    writeJson(json);
    return Map<String, Object?>.unmodifiable(json);
  }

  /// Exports a full portable user setup bundle including layout, controls,
  /// widgets, tile sizes, per-part & per-widget options, and workspace names.
  Map<String, Object?> exportBundle() {
    final json = <String, dynamic>{};
    writeJson(json);
    final layout = layoutJson();
    return Map<String, Object?>.unmodifiable(<String, Object?>{
      ...json,
      ...layout,
      'controls': List<String>.of(controls),
      'widgets': List<String>.of(widgets),
      'tileSizes': List<String>.of(tileSizes),
      'partOptions': BarZones.partOptionsToJson(effectivePartOptions),
      'widgetOptions': <String, Map<String, Object?>>{
        for (final entry in widgetOptions.entries)
          entry.key: Map<String, Object?>.of(entry.value),
      },
      'workspaceNames': WorkspaceNames.toJson(workspaceNames),
    });
  }

  /// Applies an exported bundle over these settings, restoring layout and all
  /// extension/customization payloads losslessly.
  BarSettings applyBundle(Map<String, Object?> bundle) {
    final json = <String, dynamic>{};
    writeJson(json);
    final merged = <String, dynamic>{...json, ...bundle};
    if (bundle.containsKey('workspaceStyle') &&
        !bundle.containsKey('workspaceIndicatorStyle')) {
      merged['workspaceIndicatorStyle'] = bundle['workspaceStyle'];
    }
    if (bundle.containsKey('tooltips') &&
        !bundle.containsKey('barTooltipEnabled')) {
      merged['barTooltipEnabled'] = bundle['tooltips'];
    }
    if (bundle.containsKey('showClockDate') &&
        !bundle.containsKey('clockShowDate')) {
      merged['clockShowDate'] = bundle['showClockDate'];
    }
    if (bundle.containsKey('clockWeekday') &&
        !bundle.containsKey('clockShowWeekday')) {
      merged['clockShowWeekday'] = bundle['clockWeekday'];
    }
    return BarSettings.fromJson(merged);
  }


  /// Partitions [itemKeys] (SNI tray keys and/or `'status.<id>'` built-in
  /// keys) according to the current selective collapse rules.
  TrayPartitionResult partitionTrayItems(
    List<String> itemKeys, {
    Map<String, int> usageCounts = const <String, int>{},
  }) => partitionCollapsibleItems(
    itemKeys: itemKeys,
    collapseItems: collapseItems,
    shownPins: trayShown,
    hiddenSet: trayHidden.toSet(),
    alwaysHiddenSet: trayAlwaysHidden,
    neverSet: trayNever.toSet(),
    customOrder: trayOrder,
    enableAlwaysHidden: trayEnableAlwaysHidden,
    autoHideByFreq: trayAutoHideByFreq,
    usageCounts: usageCounts,
    freqThreshold: trayAutoHideThreshold,
  );

  /// Applies a [TrayRulesUpdate] returned by [setTrayItemTier],
  /// [reorderTrayItem], or [shiftTrayDivider].
  BarSettings withTrayRulesUpdate(TrayRulesUpdate update) => copyWith(
    trayOrder: update.order,
    trayShown: update.shown,
    trayHidden: update.hidden.toList(growable: false),
    trayAlwaysHidden: update.alwaysHidden,
    trayNever: update.never.toList(growable: false),
  );

  /// Moves [key] to [tier], keeping tier sets mutually exclusive and honoring
  /// [trayNonCollapsibleKeys].
  BarSettings withTrayItemTier(String key, TrayItemTier tier) =>
      withTrayRulesUpdate(
        setTrayItemTier(
          key: key,
          tier: tier,
          order: trayOrder,
          shown: trayShown,
          hidden: trayHidden.toSet(),
          alwaysHidden: trayAlwaysHidden,
          never: trayNever.toSet(),
        ),
      );

  /// Updates the custom item order for tray and collapsible status items.
  BarSettings withTrayOrder(List<String> order) {
    final seen = <String>{};
    final cleaned = <String>[];
    for (final raw in order) {
      final key = raw.trim();
      if (key.isEmpty || !seen.add(key)) continue;
      cleaned.add(key);
    }
    return copyWith(trayOrder: List<String>.unmodifiable(cleaned));
  }

  Duration get islandNoticeHold => Duration(seconds: islandNoticeSeconds);

  Duration get islandFadeDwell => Duration(milliseconds: islandFadeDelayMs);

  Duration get islandLongPress => Duration(milliseconds: islandLongPressMs);

  Duration get islandHoverIntent =>
      Duration(milliseconds: islandHoverIntentMs);

  Duration get islandLeaveGrace => Duration(milliseconds: islandLeaveGraceMs);

  Duration get islandHudHold => Duration(milliseconds: islandHudHoldMs);

  Duration get islandStatusHold => Duration(milliseconds: islandStatusHoldMs);

  Duration get workspacePreviewDelay =>
      Duration(milliseconds: workspacePreviewDelayMs);

  Duration get workspacePreviewLeaveGrace =>
      Duration(milliseconds: workspacePreviewLeaveGraceMs);

  Duration get barRevealDelay => Duration(milliseconds: barRevealDelayMs);

  Duration get barHideDelay => Duration(milliseconds: barHideDelayMs);

}
