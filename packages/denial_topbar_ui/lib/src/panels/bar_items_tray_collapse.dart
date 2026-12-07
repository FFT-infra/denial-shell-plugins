part of 'bar_settings_panel.dart';

extension _BarItemsTrayCollapseSection on _BarSettingsPanelState {
  List<Widget> _buildTrayCollapseSections(
    BuildContext context, {
    required BarSettings s,
    required _Save save,
    required ShellServices? services,
    required List<String> trayIds,
    required bool foldingActive,
    required bool trayCollapseModified,
  }) => <Widget>[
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
  ];
}
