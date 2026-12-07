part of 'bar_settings_panel.dart';

extension _LayoutPageSections on _LayoutPageState {
  Widget _buildLayoutBody(BuildContext context) {
    final theme = context.shellTheme;
    final s = _s;
    final save = widget.save;
    final zones = s.zones;
    final strip = s.shape == BarShape.strip;
    final plated = s.ground != BarGround.none;

    var picked = _picked;
    if (picked != null && picked.$2 >= zones.zone(picked.$1).length) {
      picked = null;
    }
    final pickedId = picked == null ? null : zones.zone(picked.$1)[picked.$2];
    final pickedPart = pickedId == null ? null : kitParts[pickedId];

    final candidateIds = <String>[
      ...BarPart.all,
      for (final part in kitParts.partsFor(KitHostKind.bar))
        if (!BarPart.all.contains(part.id)) part.id,
    ];
    final seenCandidates = <String>{};
    final uniqueCandidates = <String>[
      for (final id in candidateIds)
        if (seenCandidates.add(id)) id,
    ];
    final palette = <String>[
      for (final id in uniqueCandidates)
        if (id != BarPart.gap &&
            (() {
              final reg = kitParts[id];
              final single = reg != null ? reg.single : !BarPart.repeats(id);
              return !single ||
                  !zones.contains(id) ||
                  (id == BarPart.island && !s.islandEnabled);
            })())
          id,
    ];

    Widget choice<T>(
      String label,
      T value,
      List<(T, String)> options,
      ValueChanged<T> set, {
      bool enabled = true,
      String? why,
    }) => KitSettingsFieldCell(
      label: label,
      meta: !enabled ? why : null,
      enabled: enabled,
      child: KitSegmentedControl<T>(
        value: value,
        enabled: enabled,
        options: <KitSegmentOption<T>>[
          for (final (option, text) in options)
            KitSegmentOption<T>(value: option, label: text),
        ],
        onChanged: set,
      ),
    );

    final shapeModified =
        s.shape != BarSettings.defaults.shape ||
        s.cap != BarSettings.defaults.cap ||
        s.partPill != BarSettings.defaults.partPill ||
        s.barHeight != null ||
        s.ground != BarSettings.defaults.ground ||
        s.groundTint != BarSettings.defaults.groundTint ||
        s.groundOpacity != BarSettings.defaults.groundOpacity ||
        s.cornerRadius != BarSettings.defaults.cornerRadius ||
        s.borderWidth != BarSettings.defaults.borderWidth ||
        s.borderColour != BarSettings.defaults.borderColour;

    final measuresModified =
        s.textScale != BarSettings.defaults.textScale ||
        s.partGap != BarSettings.defaults.partGap ||
        s.edgeMargin != BarSettings.defaults.edgeMargin ||
        s.endInset != null ||
        s.contentPadding != BarSettings.defaults.contentPadding ||
        s.concaveEdge != BarSettings.defaults.concaveEdge ||
        s.barCompactMode != BarSettings.defaults.barCompactMode;

    final positionModified =
        s.barSide != BarSide.auto ||
        s.barAutoHideMode != BarAutoHideMode.never ||
        s.barRevealDelayMs != BarMetric.barRevealDelayMs ||
        s.barHideDelayMs != BarMetric.barHideDelayMs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsSection(
          title: context.tr('Position & Visibility'),
          resetLabel: positionModified ? context.tr('Reset') : null,
          onReset: positionModified
              ? () => save(
                  (s) => s.copyWith(
                    barSide: BarSide.auto,
                    barAutoHideMode: BarAutoHideMode.never,
                    autoHideDelayMs: barAutoHideDelayDefault,
                    barRevealDelayMs: BarMetric.barRevealDelayMs,
                    barHideDelayMs: BarMetric.barHideDelayMs,
                  ),
                )
              : null,
          note: context.tr(
            'The bar slides away and returns when the pointer or a finger touches its strip at the screen edge. Windows keep that strip free.',
          ),
          children: <Widget>[
            KitSettingsSegmentedRow<BarSide>(
              label: context.tr('Screen edge'),
              value: s.barSide,
              options: <KitSegmentOption<BarSide>>[
                KitSegmentOption<BarSide>(
                  value: BarSide.auto,
                  label: context.tr('Auto'),
                ),
                KitSegmentOption<BarSide>(
                  value: BarSide.top,
                  label: context.tr('Top'),
                ),
                KitSegmentOption<BarSide>(
                  value: BarSide.bottom,
                  label: context.tr('Bottom'),
                ),
                KitSegmentOption<BarSide>(
                  value: BarSide.left,
                  label: context.tr('Left'),
                ),
                KitSegmentOption<BarSide>(
                  value: BarSide.right,
                  label: context.tr('Right'),
                ),
              ],
              onChanged: (side) => save((s) => s.copyWith(barSide: side)),
            ),
            KitSettingsSegmentedRow<BarAutoHideMode>(
              label: context.tr('Auto-hide mode'),
              expanded: true,
              value: s.barAutoHideMode,
              options: <KitSegmentOption<BarAutoHideMode>>[
                KitSegmentOption<BarAutoHideMode>(
                  value: BarAutoHideMode.never,
                  label: context.tr('Never'),
                ),
                KitSegmentOption<BarAutoHideMode>(
                  value: BarAutoHideMode.always,
                  label: context.tr('Always'),
                ),
                KitSegmentOption<BarAutoHideMode>(
                  value: BarAutoHideMode.dodgeActive,
                  label: context.tr('Dodge active'),
                ),
                KitSegmentOption<BarAutoHideMode>(
                  value: BarAutoHideMode.dodgeMaximized,
                  label: context.tr('Dodge maximized'),
                ),
                KitSegmentOption<BarAutoHideMode>(
                  value: BarAutoHideMode.dodgeAll,
                  label: context.tr('Dodge all'),
                ),
              ],
              onChanged: (mode) =>
                  save((s) => s.copyWith(barAutoHideMode: mode)),
            ),
            KitSettingsPair(
              first: KitSettingsSlider(
                label: context.tr('Reveal delay'),
                enabled: s.autoHide,
                note: s.autoHide
                    ? null
                    : context.tr('Enable an auto-hide mode above first.'),
                value: s.barRevealDelayMs.toDouble(),
                min: BarMetric.barRevealDelayMsMin.toDouble(),
                max: BarMetric.barRevealDelayMsMax.toDouble(),
                step: 20,
                text: (v) => v.round() == 0
                    ? context.tr('None')
                    : context.tr('{} ms', v.round()),
                onChanged: (v) => save(
                  (s) => s.copyWith(
                    barRevealDelayMs: v.round(),
                    autoHideDelayMs: clampAutoHideDelay(v),
                  ),
                ),
              ),
              second: KitSettingsSlider(
                label: context.tr('Hide delay'),
                enabled: s.autoHide,
                note: s.autoHide
                    ? null
                    : context.tr('Enable an auto-hide mode above first.'),
                value: s.barHideDelayMs.toDouble(),
                min: BarMetric.barHideDelayMsMin.toDouble(),
                max: BarMetric.barHideDelayMsMax.toDouble(),
                step: 50,
                text: (v) => context.tr('{} ms', v.round()),
                onChanged: (v) =>
                    save((s) => s.copyWith(barHideDelayMs: v.round())),
              ),
            ),
          ],
        ),
        Stack(
          key: _groupKeys[0],
          clipBehavior: Clip.none,
          children: <Widget>[
            KitSettingsSection(
              title: context.tr('Parts'),
              note: context.tr(
                'Drag a part to where it should sit; by touch, press and hold it first. Or pick a part, then move it along the bar with the arrows; at the end of a zone it goes on into the next. With pointed ends, a separator starts a new segment.',
              ),
              children: <Widget>[
                for (var zone = 0; zone < BarZones.count; zone++)
                  Padding(
                    key: _rowKeys[0][zone],
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(
                          width: 56,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Text(
                              context.tr(_zoneNames[zone]),
                              style: KitSettingsType.caption(context),
                            ),
                          ),
                        ),
                        Expanded(
                          child: zones.zone(zone).isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 5),
                                  child: Text(
                                    context.tr('Empty'),
                                    style: KitSettingsType.note(context),
                                  ),
                                )
                              : Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: <Widget>[
                                    for (
                                      var at = 0;
                                      at < zones.zone(zone).length;
                                      at++
                                    )
                                      _carried(
                                        0,
                                        zone,
                                        at,
                                        _PartChip(
                                          id: zones.zone(zone)[at],
                                          selected: picked == (zone, at),
                                          dimmed:
                                              zones.zone(zone)[at] ==
                                                  BarPart.island &&
                                              !s.islandEnabled,
                                          onTap: () => _refresh(
                                            () => _picked = picked == (zone, at)
                                                ? null
                                                : (zone, at),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                        ),
                      ],
                    ),
                  ),
                KitSettingsRow(
                  label: pickedId == null
                      ? context.tr('No part picked')
                      : context.tr(_partInfo(pickedId).$1),
                  enabled: pickedId != null,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      _SmallIconButton(
                        icon: Icons.chevron_left_rounded,
                        onTap: () => _move(-1),
                      ),
                      const SizedBox(width: 6),
                      _SmallIconButton(
                        icon: Icons.chevron_right_rounded,
                        onTap: () => _move(1),
                      ),
                      const SizedBox(width: 6),
                      KitSettingsButton(
                        label: context.tr('Remove'),
                        danger: true,
                        onTap: _remove,
                      ),
                    ],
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
                              context.tr('Add to'),
                              style: KitSettingsType.rowLabel(context),
                            ),
                          ),
                          KitSegmentedControl<int>(
                            value: _target,
                            options: <KitSegmentOption<int>>[
                              for (var zone = 0; zone < BarZones.count; zone++)
                                KitSegmentOption<int>(
                                  value: zone,
                                  label: context.tr(_zoneNames[zone]),
                                ),
                            ],
                            onChanged: (zone) => _refresh(() => _target = zone),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          for (final id in palette)
                            _PartChip(id: id, add: true, onTap: () => _add(id)),
                        ],
                      ),
                    ],
                  ),
                ),
                if (s.explicitZones != null)
                  KitSettingsRow(
                    label: context.tr('Follow the switches on the other pages'),
                    trailing: KitSettingsButton(
                      label: context.tr('Reset'),
                      onTap: () {
                        _refresh(() => _picked = null);
                        save((s) => s.copyWith(zones: null));
                      },
                    ),
                  ),
              ],
            ),
            ..._dragLayer(0, theme),
          ],
        ),
        if (pickedId != null && pickedPart != null && pickedPart.hasOptions)
          KitOptionsEditor(
            title: context.tr(
              'Part options: {}',
              context.tr(_partInfo(pickedId).$1),
            ),
            note: pickedPart.description.isEmpty
                ? null
                : context.tr(pickedPart.description),
            schema: pickedPart.optionsSchema,
            defaults: pickedPart.defaultOptions,
            values: s.partOptionsFor(pickedId),
            onReset: s.partOptionsFor(pickedId).isNotEmpty
                ? () => save(
                    (cur) => cur.withPartOptions(
                      pickedId,
                      const <String, Object?>{},
                    ),
                  )
                : null,
            onChanged: (next) => save(
              (cur) => cur.withPartOptions(
                pickedId,
                _LayoutPageState._compactPartOptions(pickedPart, next),
              ),
            ),
          ),
        if (pickedId != null &&
            pickedId != BarPart.spacer &&
            pickedId != BarPart.fixedSpacer &&
            pickedId != BarPart.gap &&
            pickedId != BarPart.separator)
          KitPartGesturesEditor(
            partLabel: context.tr(_partInfo(pickedId).$1),
            gestures: KitPartGestures.fromJson(
              s.partOptionsFor(pickedId)['gestures'],
            ),
            onChanged: (nextGestures) => save((cur) {
              final nextMap = Map<String, Object?>.of(
                cur.partOptionsFor(pickedId),
              );
              if (nextGestures.hasAny) {
                nextMap['gestures'] = nextGestures.toJson();
              } else {
                nextMap.remove('gestures');
              }
              return cur.withPartOptions(pickedId, nextMap);
            }),
          ),
        KitSettingsSection(
          title: context.tr('Shape'),
          onReset: shapeModified
              ? () => save(
                  (s) => s.copyWith(
                    shape: BarSettings.defaults.shape,
                    cap: BarSettings.defaults.cap,
                    partPill: BarSettings.defaults.partPill,
                    barHeight: null,
                    ground: BarSettings.defaults.ground,
                    groundTint: BarSettings.defaults.groundTint,
                    groundOpacity: BarSettings.defaults.groundOpacity,
                    cornerRadius: BarSettings.defaults.cornerRadius,
                    borderWidth: BarSettings.defaults.borderWidth,
                    borderColour: BarSettings.defaults.borderColour,
                  ),
                )
              : null,
          children: <Widget>[
            KitSettingsPair(
              first: choice<BarShape>(
                context.tr('Shape'),
                s.shape,
                <(BarShape, String)>[
                  (BarShape.strip, context.tr('Strip')),
                  (BarShape.floating, context.tr('Floating')),
                  (BarShape.islands, context.tr('Islands')),
                ],
                (v) => save((s) => s.copyWith(shape: v)),
              ),
              second: choice<BarCap>(
                context.tr('Ends'),
                s.cap,
                <(BarCap, String)>[
                  (BarCap.round, context.tr('Round')),
                  (BarCap.square, context.tr('Square')),
                  (BarCap.arrow, context.tr('Pointed')),
                ],
                (v) => save((s) => s.copyWith(cap: v)),
                enabled: !strip,
                why: context.tr('Floating shapes only'),
              ),
            ),
            KitSettingsPair(
              first: choice<BarPartPill>(
                context.tr('Part pills'),
                s.partPill,
                <(BarPartPill, String)>[
                  (BarPartPill.none, context.tr('None')),
                  (BarPartPill.uniform, context.tr('Uniform')),
                  (BarPartPill.tinted, context.tr('Tinted')),
                  (BarPartPill.split, context.tr('Split')),
                ],
                (v) => save((s) => s.copyWith(partPill: v)),
              ),
              second: KitSettingsSlider(
                label: context.tr('Bar height'),
                value: s.barHeight ?? 28,
                min: BarMetric.barHeightMin,
                max: BarMetric.barHeightMax,
                step: 1,
                text: (v) =>
                    s.barHeight == null ? context.tr('Auto') : '${v.round()} px',
                resetLabel: context.tr('Auto'),
                onReset: s.barHeight != null
                    ? () => save((s) => s.copyWith(barHeight: null))
                    : null,
                onChanged: (v) => save((s) => s.copyWith(barHeight: v)),
              ),
            ),
            KitSettingsPair(
              first: choice<BarGround>(
                context.tr('Background'),
                s.ground,
                <(BarGround, String)>[
                  (BarGround.none, context.tr('None')),
                  (BarGround.plate, context.tr('Plate')),
                  (BarGround.glass, context.tr('Glass')),
                ],
                (v) => save((s) => s.copyWith(ground: v)),
              ),
              second: choice<BarInkMode>(
                context.tr('Bar foreground'),
                s.inkMode,
                <(BarInkMode, String)>[
                  (BarInkMode.auto, context.tr('Auto')),
                  (BarInkMode.light, context.tr('Light')),
                  (BarInkMode.dark, context.tr('Dark')),
                ],
                (v) => save((s) => s.copyWith(inkMode: v)),
              ),
            ),
            KitSettingsPair(
              first: choice<BarGroundTint>(
                context.tr('Colour from'),
                s.groundTint,
                <(BarGroundTint, String)>[
                  (BarGroundTint.wallpaper, context.tr('Wallpaper')),
                  (BarGroundTint.panel, context.tr('Theme')),
                  (BarGroundTint.accent, context.tr('Accent')),
                ],
                (v) => save((s) => s.copyWith(groundTint: v)),
                enabled: plated,
                why: context.tr('Needs a background'),
              ),
              second: KitSettingsSlider(
                label: context.tr('Background opacity'),
                value: s.groundOpacity,
                min: BarMetric.opacityMin,
                max: BarMetric.opacityMax,
                step: 0.05,
                text: _percent,
                enabled: plated,
                note: plated ? null : context.tr('Needs a background'),
                onChanged: (v) => save((s) => s.copyWith(groundOpacity: v)),
              ),
            ),
            KitSettingsSlider(
              label: context.tr('Corner radius'),
              value: s.cornerRadius,
              min: BarMetric.cornerRadiusMin,
              max: BarMetric.cornerRadiusMax,
              enabled: !strip && s.cap == BarCap.round,
              note: !strip && s.cap == BarCap.round
                  ? null
                  : (strip
                        ? context.tr('Floating shapes only')
                        : context.tr('Round ends only')),
              onChanged: (v) => save((s) => s.copyWith(cornerRadius: v)),
            ),
            KitSettingsPair(
              first: KitSettingsSlider(
                label: context.tr('Border width'),
                value: s.borderWidth,
                min: BarMetric.borderWidthMin,
                max: BarMetric.borderWidthMax,
                step: 0.2,
                enabled: plated,
                note: plated ? null : context.tr('Needs a background'),
                onChanged: (v) => save((s) => s.copyWith(borderWidth: v)),
              ),
              second: choice<BarBorderColour>(
                context.tr('Border colour'),
                s.borderColour,
                <(BarBorderColour, String)>[
                  (BarBorderColour.ink, context.tr('Ink')),
                  (BarBorderColour.accent, context.tr('Accent')),
                ],
                (v) => save((s) => s.copyWith(borderColour: v)),
                enabled: plated && s.borderWidth > 0,
                why: plated
                    ? context.tr('Needs a border')
                    : context.tr('Needs a background'),
              ),
            ),
          ],
        ),
        KitSettingsSection(
          title: context.tr('Measures'),
          onReset: measuresModified
              ? () => save(
                  (s) => s.copyWith(
                    textScale: BarSettings.defaults.textScale,
                    partGap: BarSettings.defaults.partGap,
                    edgeMargin: BarSettings.defaults.edgeMargin,
                    endInset: null,
                    contentPadding: BarSettings.defaults.contentPadding,
                    concaveEdge: BarSettings.defaults.concaveEdge,
                    barCompactMode: BarSettings.defaults.barCompactMode,
                  ),
                )
              : null,
          children: <Widget>[
            KitSettingsPair(
              first: KitSettingsSlider(
                label: context.tr('Text size'),
                value: s.textScale,
                min: BarMetric.textScaleMin,
                max: BarMetric.textScaleMax,
                step: 0.05,
                text: _percent,
                onChanged: (v) => save((s) => s.copyWith(textScale: v)),
              ),
              second: KitSettingsSlider(
                label: context.tr('Space between parts'),
                value: s.partGap,
                min: BarMetric.partGapMin,
                max: BarMetric.partGapMax,
                onChanged: (v) => save((s) => s.copyWith(partGap: v)),
              ),
            ),
            KitSettingsPair(
              first: KitSettingsSlider(
                label: context.tr('Gap to the screen edge'),
                value: s.edgeMargin,
                min: BarMetric.edgeMarginMin,
                max: BarMetric.edgeMarginMax,
                enabled: !strip,
                note: strip ? context.tr('Floating shapes only') : null,
                onChanged: (v) => save((s) => s.copyWith(edgeMargin: v)),
              ),
              second: KitSettingsSlider(
                label: context.tr('Inset at both ends'),
                value: s.endInset ??
                    (strip ? BarTokens.insetLeft : BarTokens.insetFloating),
                min: BarMetric.endInsetMin,
                max: BarMetric.endInsetMax,
                onChanged: (v) => save((s) => s.copyWith(endInset: v)),
              ),
            ),
            KitSettingsSlider(
              label: context.tr('Padding inside the background'),
              value: s.contentPadding,
              min: BarMetric.contentPaddingMin,
              max: BarMetric.contentPaddingMax,
              onChanged: (v) => save((s) => s.copyWith(contentPadding: v)),
            ),
            KitSettingsToggle(
              label: context.tr('Compact bar spacing'),
              note: context.tr(
                'Tighter horizontal padding and spacing across bar pills.',
              ),
              value: s.barCompactMode,
              onChanged: (v) => save((s) => s.copyWith(barCompactMode: v)),
            ),
            KitSettingsToggle(
              label: context.tr('Concave bar corners'),
              value: s.concaveEdge,
              enabled: strip && plated,
              note: strip && plated
                  ? null
                  : context.tr('Strip with a background only'),
              onChanged: (v) => save((s) => s.copyWith(concaveEdge: v)),
            ),
          ],
        ),
      ],
    );
  }
}
