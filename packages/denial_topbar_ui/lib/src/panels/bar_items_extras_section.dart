part of 'bar_settings_panel.dart';

extension _BarItemsExtrasSection on _BarSettingsPanelState {
  Widget _buildClockNotificationsSection(
    BuildContext context,
    BarSettings s,
    _Save save,
  ) =>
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
      );

  List<Widget> _buildIndicatorsAndGesturesSections(
    BuildContext context,
    BarSettings s,
    _Save save,
  ) => <Widget>[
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
