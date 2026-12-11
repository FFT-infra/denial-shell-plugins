part of 'bar_settings_panel.dart';

extension _BarIslandWorkspacesPage on _BarSettingsPanelState {
  String _why(BuildContext context, IslandWhy why) => context.tr(switch (why) {
    IslandWhy.barHidden => 'The bar is hidden.',
    IslandWhy.barNotOnTop =>
      'The island needs the bar at the top of the screen.',
    IslandWhy.islandOff => 'Turn on the Dynamic Island first.',
    IslandWhy.islandOnly =>
      'Always shown while the bar is reduced to its island.',
    IslandWhy.needsFade => 'Only while the island fades under the pointer.',
    IslandWhy.needsNotifications => 'Only while notifications show here.',
    IslandWhy.needsTwoLive =>
      'Needs two of Now Playing, Timer, Screen recording and Downloads.',
    IslandWhy.needsPages =>
      'Needs two activities to turn between, or one and the home panel.',
    IslandWhy.needsPanel => 'Needs an activity that opens a panel.',
    IslandWhy.fadesOnHover =>
      'Disabled while the island fades under the pointer.',
  });

  List<Widget> _island(BuildContext context, BarSettings s, _Save save) {
    final hostSide = ref.watch(
      shellSettingsProvider.select((v) => effectiveTopBarSide(v.layout)),
    );
    final side = s.barSide.resolve(hostSide);
    final isTop = side == PanelEdge.top || side == PanelEdge.hidden;
    final mode = shellSurfaceRuntime.effectiveBarMode(
      dockEnabled: kitDockEnabled.value,
    );
    final options = IslandOptions(s, mode: mode, top: isTop);
    final absent = options.present ? null : options[IslandOption.media].why;
    String? note(IslandOption option) {
      final why = options[option].why;
      return why == null || why == absent ? null : _why(context, why);
    }

    KitSettingsToggle toggle(IslandOption option, String label) {
      final state = options[option];
      return KitSettingsToggle(
        label: context.tr(label),
        value: state.on,
        enabled: state.enabled,
        note: note(option),
        onChanged: (v) => save(
          (s) => IslandOptions(s, mode: options.mode, top: isTop)
              .set(option, v),
        ),
      );
    }

    return <Widget>[
      if (absent != null)
        KitSettingsBanner(
          message: _why(context, absent),
          accentTone: absent == IslandWhy.islandOff,
          actionLabel: absent == IslandWhy.islandOff
              ? kitTr(context, 'Enable')
              : null,
          onAction: absent == IslandWhy.islandOff
              ? () => save(
                  (s) => IslandOptions(s, mode: options.mode, top: isTop)
                      .set(IslandOption.shown, true),
                )
              : null,
        )
      else if (options.workspacesLost)
        KitSettingsBanner(
          message: context.tr(
            'The workspace switcher is set to ride in the island, so it shows nowhere while the island is off.',
          ),
          accentTone: true,
        )
      else
        KitSettingsBanner(
          message: context.tr(
            'Pressing and holding opens it too; click outside or press Esc to close it.',
          ),
        ),
      KitSettingsAnchor(
        anchorId: 'bar.island',
        child: KitSettingsSection(
          title: context.tr('Dynamic Island'),
          note: context.tr(
            'The island sits in the middle of a bar at the top of the screen. Click or tap it to open the activity; drag down to pull it open.',
          ),
          children: <Widget>[
          toggle(IslandOption.shown, 'Show Dynamic Island'),
          KitSettingsToggle(
            label: context.tr('Notch-style island'),
            value: s.islandNotch,
            enabled: options.present,
            note: options.present
                ? context.tr(
                    'Fuses the island to the top screen edge with curved notch ears.',
                  )
                : note(IslandOption.shown),
            onChanged: (v) => save((s) => s.copyWith(islandNotch: v)),
          ),
          _InlineTextSettingRow(
            label: context.tr('Idle notch label'),
            note: context.tr('Optional text displayed inside the resting island.'),
            hint: context.tr('Default (blank)'),
            value: s.islandNotchLabel ?? '',
            enabled: options.present,
            maxLength: 32,
            onChanged: (v) => save((s) => s.copyWith(islandNotchLabel: v)),
          ),
          toggle(IslandOption.hoverPeek, 'Open when the pointer rests on it'),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: context.tr('Hover intent delay'),
              value: s.islandHoverIntentMs.toDouble(),
              min: BarMetric.islandHoverIntentMsMin.toDouble(),
              max: BarMetric.islandHoverIntentMsMax.toDouble(),
              step: 20,
              enabled: options.inForce(IslandOption.hoverPeek),
              text: (v) => context.tr('{} ms', v.round()),
              onReset: s.islandHoverIntentMs != BarMetric.islandHoverIntentMs
                  ? () => save(
                      (s) => s.copyWith(
                        islandHoverIntentMs: BarMetric.islandHoverIntentMs,
                      ),
                    )
                  : null,
              onChanged: (v) =>
                  save((s) => s.copyWith(islandHoverIntentMs: v.round())),
            ),
            second: KitSettingsSlider(
              label: context.tr('Leave grace delay'),
              value: s.islandLeaveGraceMs.toDouble(),
              min: BarMetric.islandLeaveGraceMsMin.toDouble(),
              max: BarMetric.islandLeaveGraceMsMax.toDouble(),
              step: 10,
              enabled: options.present,
              text: (v) => context.tr('{} ms', v.round()),
              onReset: s.islandLeaveGraceMs != BarMetric.islandLeaveGraceMs
                  ? () => save(
                      (s) => s.copyWith(
                        islandLeaveGraceMs: BarMetric.islandLeaveGraceMs,
                      ),
                    )
                  : null,
              onChanged: (v) =>
                  save((s) => s.copyWith(islandLeaveGraceMs: v.round())),
            ),
          ),
          toggle(IslandOption.hoverFade, 'Fade away under the pointer'),
          toggle(IslandOption.cursorAbsorb, 'Absorb cursor on hover'),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: context.tr('Fade after the pointer rests for'),
              value: s.islandFadeDelayMs.toDouble(),
              min: BarMetric.islandFadeDelayMsMin.toDouble(),
              max: BarMetric.islandFadeDelayMsMax.toDouble(),
              step: 50,
              enabled: options[IslandOption.fadeDelay].enabled,
              note: note(IslandOption.fadeDelay),
              text: (v) => context.tr('{} ms', v.round()),
              onChanged: (v) =>
                  save((s) => s.copyWith(islandFadeDelayMs: v.round())),
            ),
            second: KitSettingsSlider(
              label: context.tr('Press and hold to open after'),
              value: s.islandLongPressMs.toDouble(),
              min: BarMetric.islandLongPressMsMin.toDouble(),
              max: BarMetric.islandLongPressMsMax.toDouble(),
              step: 10,
              enabled: options[IslandOption.longPress].enabled,
              note: note(IslandOption.longPress),
              text: (v) => context.tr('{} ms', v.round()),
              onChanged: (v) =>
                  save((s) => s.copyWith(islandLongPressMs: v.round())),
            ),
          ),
          KitSettingsSegmentedRow<BarIslandScrollAction>(
            label: context.tr('Scroll action'),
            enabled: options.present,
            value: s.islandScrollAction,
            onReset: s.islandScrollAction != BarIslandScrollAction.volume
                ? () => save(
                    (s) => s.copyWith(
                      islandScrollAction: BarIslandScrollAction.volume,
                    ),
                  )
                : null,
            options: <KitSegmentOption<BarIslandScrollAction>>[
              KitSegmentOption<BarIslandScrollAction>(
                value: BarIslandScrollAction.volume,
                label: context.tr('Volume'),
              ),
              KitSegmentOption<BarIslandScrollAction>(
                value: BarIslandScrollAction.brightness,
                label: context.tr('Brightness'),
              ),
              KitSegmentOption<BarIslandScrollAction>(
                value: BarIslandScrollAction.track,
                label: context.tr('Track'),
              ),
              KitSegmentOption<BarIslandScrollAction>(
                value: BarIslandScrollAction.none,
                label: context.tr('None'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(islandScrollAction: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Scroll step'),
            value: s.islandScrollStep,
            min: BarMetric.islandScrollStepMin,
            max: BarMetric.islandScrollStepMax,
            step: 0.01,
            enabled:
                options.present &&
                (s.islandScrollAction == BarIslandScrollAction.volume ||
                    s.islandScrollAction == BarIslandScrollAction.brightness),
            text: (v) => '${(v * 100).round()}%',
            onReset:
                (s.islandScrollStep - BarMetric.islandScrollStep).abs() > 0.005
                ? () => save(
                    (s) => s.copyWith(
                      islandScrollStep: BarMetric.islandScrollStep,
                    ),
                  )
                : null,
            onChanged: (v) => save((s) => s.copyWith(islandScrollStep: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Width at rest'),
            value: s.islandWidth.toDouble(),
            min: BarMetric.islandWidthMin.toDouble(),
            max: BarMetric.islandWidthMax.toDouble(),
            step: 10,
            enabled: options.present,
            text: (v) => v.round() == BarMetric.islandWidth
                ? context.tr('As the look has it')
                : '${v.round()}%',
            onReset: s.islandWidth != BarMetric.islandWidth
                ? () => save((s) => s.copyWith(islandWidth: BarMetric.islandWidth))
                : null,
            onChanged: (v) => save((s) => s.copyWith(islandWidth: v.round())),
          ),
          ],
        ),
      ),
      KitSettingsSection(
        title: context.tr('Live Activities'),
        note: context.tr(
          'Denial still shows its own volume and brightness display: a plugin cannot replace it.',
        ),
        children: <Widget>[
          toggle(IslandOption.media, 'Now Playing'),
          KitSettingsToggle(
            label: context.tr('Show track lyrics'),
            value: s.islandLyricsEnabled,
            enabled: options.inForce(IslandOption.media),
            onReset: !s.islandLyricsEnabled
                ? () => save((s) => s.copyWith(islandLyricsEnabled: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(islandLyricsEnabled: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Fetch online lyrics'),
            note: context.tr(
              'Look up synced lyrics online when local metadata has none.',
            ),
            value: s.islandOnlineLyrics,
            enabled:
                options.inForce(IslandOption.media) && s.islandLyricsEnabled,
            onReset: s.islandOnlineLyrics
                ? () => save((s) => s.copyWith(islandOnlineLyrics: false))
                : null,
            onChanged: (v) => save((s) => s.copyWith(islandOnlineLyrics: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show lyrics in compact pill'),
            note: context.tr(
              'Show the active lyric line beside the artwork in the compact media island.',
            ),
            value: s.islandCompactLyrics,
            enabled:
                options.inForce(IslandOption.media) && s.islandLyricsEnabled,
            onReset: s.islandCompactLyrics
                ? () => save((s) => s.copyWith(islandCompactLyrics: false))
                : null,
            onChanged: (v) => save((s) => s.copyWith(islandCompactLyrics: v)),
          ),
          toggle(IslandOption.notifications, 'Notifications'),
          toggle(IslandOption.charging, 'Charging and low battery'),
          toggle(IslandOption.hud, 'Volume and brightness'),
          KitSettingsSlider(
            label: context.tr('HUD hold duration'),
            value: s.islandHudHoldMs.toDouble(),
            min: BarMetric.islandHudHoldMsMin.toDouble(),
            max: BarMetric.islandHudHoldMsMax.toDouble(),
            step: 100,
            enabled: options.inForce(IslandOption.hud),
            text: (v) => context.tr('{} ms', v.round()),
            onReset: s.islandHudHoldMs != BarMetric.islandHudHoldMs
                ? () => save(
                    (s) => s.copyWith(islandHudHoldMs: BarMetric.islandHudHoldMs),
                  )
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(islandHudHoldMs: v.round())),
          ),
          toggle(IslandOption.recording, 'Screen recording'),
          toggle(IslandOption.timer, 'Timer'),
          toggle(IslandOption.progress, 'Downloads and file copies'),
          toggle(IslandOption.status, 'Bluetooth, Wi-Fi and Focus changes'),
          KitSettingsSlider(
            label: context.tr('Status hold duration'),
            value: s.islandStatusHoldMs.toDouble(),
            min: BarMetric.islandStatusHoldMsMin.toDouble(),
            max: BarMetric.islandStatusHoldMsMax.toDouble(),
            step: 100,
            enabled: options.inForce(IslandOption.status),
            text: (v) => context.tr('{} ms', v.round()),
            onReset: s.islandStatusHoldMs != BarMetric.islandStatusHoldMs
                ? () => save(
                    (s) => s.copyWith(
                      islandStatusHoldMs: BarMetric.islandStatusHoldMs,
                    ),
                  )
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(islandStatusHoldMs: v.round())),
          ),
          KitSettingsSlider(
            label: context.tr('Keep a notification for'),
            enabled: options[IslandOption.noticeHold].enabled,
            note: note(IslandOption.noticeHold),
            value: s.islandNoticeSeconds.toDouble().clamp(2, 12),
            min: 2,
            max: 12,
            step: 1,
            text: (v) => context.tr('{} s', v.round()),
            onReset: s.islandNoticeSeconds != 5
                ? () => save((s) => s.copyWith(islandNoticeSeconds: 5))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(islandNoticeSeconds: v.round())),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Several Activities'),
        note: context.tr(
          'Downloads and file copies come from applications that report progress to docks. Timers start from the Timer control in Control Center or from the home card.',
        ),
        children: <Widget>[
          toggle(IslandOption.split, 'Show other activities beside the island'),
          toggle(IslandOption.swipe, 'Swipe sideways to switch activities'),
          toggle(IslandOption.home, 'Open a home card from the resting island'),
          KitSettingsSegmentedRow<int>(
            label: context.tr('Timers on the home card'),
            enabled:
                options.inForce(IslandOption.home) &&
                options.inForce(IslandOption.timer),
            note:
                options.inForce(IslandOption.home) &&
                    options.inForce(IslandOption.timer)
                ? null
                : context.tr('Needs the home card and the Timer activity.'),
            value: s.islandTimerSet,
            options: <KitSegmentOption<int>>[
              for (var i = 0; i < BarMetric.islandTimerSets.length; i++)
                KitSegmentOption<int>(
                  value: i,
                  label: BarMetric.islandTimerSets[i].join(' / '),
                ),
            ],
            onChanged: (v) => save((s) => s.copyWith(islandTimerSet: v)),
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
                        context.tr('Home card shortcuts'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    Text(
                      options.inForce(IslandOption.home)
                          ? context.tr('Pick up to 5')
                          : context.tr('Turn on the home card first.'),
                      style: KitSettingsType.note(context),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ValueListenableBuilder<List<String>>(
                  valueListenable: islandHomeActions,
                  builder: (context, selected, _) => Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final item in islandHomeActionCatalog)
                        KitSettingsChip(
                          label: context.tr(item.$2),
                          selected: selected.contains(item.$1),
                          enabled: options.inForce(IslandOption.home),
                          onTap: () {
                            final on = selected.contains(item.$1);
                            if (on && selected.length <= 1) return;
                            if (!on && selected.length >= 5) return;
                            final next = on
                                ? selected
                                      .where((id) => id != item.$1)
                                      .toList()
                                : <String>[...selected, item.$1];
                            setIslandHomeActions(next);
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Expanded home module'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    Text(
                      context.tr(
                        'Replace the resting Dynamic Island card with any custom module.',
                      ),
                      style: KitSettingsType.note(context),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ValueListenableBuilder<String?>(
                  valueListenable: islandHomeModuleId,
                  builder: (context, selectedId, _) {
                    final userMods = kitModules.all
                        .where((m) => !m.id.startsWith('panel.'))
                        .toList(growable: false);
                    return Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: <Widget>[
                        KitSettingsChip(
                          label: context.tr('Default home card'),
                          selected: selectedId == null,
                          enabled: options.inForce(IslandOption.home),
                          onTap: () => setIslandHomeModuleId(null),
                        ),
                        for (final mod in userMods)
                          KitSettingsChip(
                            label: mod.name,
                            selected: selectedId == mod.id,
                            enabled: options.inForce(IslandOption.home),
                            onTap: () => setIslandHomeModuleId(mod.id),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    ];
  }

}
