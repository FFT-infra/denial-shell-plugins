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
      KitSettingsSection(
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
          'Downloads and file copies come from applications that report progress to docks. Timers start from the Timer control in Control Centre or from the home card.',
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
                        KitSettingsChip(
                          label: kitTr(context, 'Custom Modules'),
                          selected: false,
                          icon: Icons.widgets_rounded,
                          onTap: () => openKitSettingsPage('shell.modules'),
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

  List<Widget> _workspaces(BuildContext context, BarSettings s, _Save save) {
    final layout = ref.watch(shellSettingsProvider.select((v) => v.layout));
    final shell = ref.read(shellSettingsProvider.notifier);
    final placement = s.workspacesShownIn;
    final shown = placement != BarWorkspacePlacement.hidden;
    final previewModified =
        !s.workspacePreview ||
        s.workspacePreviewMode != BarWorkspacePreviewMode.overview ||
        s.workspacePreviewDelayMs != BarMetric.workspacePreviewDelayMs ||
        !s.workspacePreviewHoverClose ||
        s.workspacePreviewLeaveGraceMs != BarMetric.workspacePreviewLeaveGraceMs;
    final overviewModified =
        !s.overviewShowMinimised ||
        !s.overviewShowWallpaper ||
        !s.overviewCloseOnSwitch ||
        !s.overviewMiddleClickCloses ||
        !s.overviewLiveCurrentWorkspace ||
        !s.overviewLiveOtherWorkspaces ||
        s.overviewLiveLimit != BarMetric.overviewLiveLimit ||
        s.overviewShowWindowTitles != BarOverviewWindowTitles.hover ||
        s.overviewCardSize != BarOverviewCardSize.standard ||
        s.overviewCardWidth != 300;
    final maxNamedIndex = s.workspaceNames.keys.fold<int>(0, math.max);
    final nameSlots = math.max(layout.workspaceCount, maxNamedIndex);

    return <Widget>[
      KitSettingsSection(
        title: context.tr('Indicator'),
        note: context.tr(
          'In the overview, tap a desktop to go there, or drag a window onto another desktop to move it. Hold or right-click the indicator to open it at any time.',
        ),
        children: <Widget>[
          KitSettingsSegmentedRow<BarWorkspacePlacement?>(
            label: context.tr('Show in'),
            value: placement,
            options: <KitSegmentOption<BarWorkspacePlacement?>>[
              KitSegmentOption<BarWorkspacePlacement?>(
                value: BarWorkspacePlacement.island,
                label: context.tr('Island'),
              ),
              KitSegmentOption<BarWorkspacePlacement?>(
                value: BarWorkspacePlacement.leading,
                label: context.tr('Left'),
              ),
              KitSegmentOption<BarWorkspacePlacement?>(
                value: BarWorkspacePlacement.trailing,
                label: context.tr('Right'),
              ),
              KitSegmentOption<BarWorkspacePlacement?>(
                value: BarWorkspacePlacement.hidden,
                label: context.tr('Hidden'),
              ),
            ],
            onChanged: (v) {
              if (v != null) save((s) => s.withWorkspacePlacement(v));
            },
          ),
          KitSettingsSegmentedRow<WorkspaceLabelStyle>(
            label: context.tr('Style'),
            enabled: shown,
            expanded: true,
            note: shown
                ? null
                : context.tr(
                    'Choose where to show the workspace switcher above first.',
                  ),
            value: s.workspaceIndicatorStyle,
            onReset: s.workspaceIndicatorStyle != WorkspaceLabelStyle.dots
                ? () => save(
                    (s) => s.copyWith(
                      workspaceIndicatorStyle: WorkspaceLabelStyle.dots,
                    ),
                  )
                : null,
            options: <KitSegmentOption<WorkspaceLabelStyle>>[
              KitSegmentOption<WorkspaceLabelStyle>(
                value: WorkspaceLabelStyle.dots,
                label: context.tr('Dots'),
              ),
              KitSegmentOption<WorkspaceLabelStyle>(
                value: WorkspaceLabelStyle.numbers,
                label: context.tr('Numbers'),
              ),
              KitSegmentOption<WorkspaceLabelStyle>(
                value: WorkspaceLabelStyle.roman,
                label: context.tr('Roman'),
              ),
              KitSegmentOption<WorkspaceLabelStyle>(
                value: WorkspaceLabelStyle.kanji,
                label: context.tr('Kanji'),
              ),
              KitSegmentOption<WorkspaceLabelStyle>(
                value: WorkspaceLabelStyle.pills,
                label: context.tr('Pills'),
              ),
            ],
            onChanged: (v) =>
                save((s) => s.copyWith(workspaceIndicatorStyle: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show empty workspaces'),
            value: s.workspaceShowEmpty,
            enabled: shown,
            onChanged: (v) => save((s) => s.copyWith(workspaceShowEmpty: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show window dots'),
            value: s.workspaceShowWindowDots,
            enabled: shown,
            onChanged: (v) =>
                save((s) => s.copyWith(workspaceShowWindowDots: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Tap active workspace to open overview'),
            value: s.workspaceTapActiveOpensOverview,
            enabled: shown,
            onChanged: (v) =>
                save((s) => s.copyWith(workspaceTapActiveOpensOverview: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Scroll or swipe on the indicator to switch'),
            value: s.workspaceScroll,
            enabled: shown,
            note: shown
                ? null
                : context.tr(
                    'Choose where to show the workspace switcher above first.',
                  ),
            onChanged: (v) => save((s) => s.copyWith(workspaceScroll: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Wrap around when scrolling past ends'),
            value: s.workspaceScrollWrap,
            enabled: shown && s.workspaceScroll,
            onChanged: (v) => save((s) => s.copyWith(workspaceScrollWrap: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Reverse scroll direction'),
            value: s.workspaceScrollReverse,
            enabled: shown && s.workspaceScroll,
            onChanged: (v) =>
                save((s) => s.copyWith(workspaceScrollReverse: v)),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Hover Preview'),
        onReset: previewModified
            ? () => save(
                (s) => s.copyWith(
                  workspacePreview: true,
                  workspacePreviewMode: BarWorkspacePreviewMode.overview,
                  workspacePreviewDelayMs: BarMetric.workspacePreviewDelayMs,
                  workspacePreviewHoverClose: true,
                  workspacePreviewLeaveGraceMs:
                      BarMetric.workspacePreviewLeaveGraceMs,
                ),
              )
            : null,
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('Show preview when the pointer rests'),
            value: s.workspacePreview,
            enabled: shown,
            note: shown
                ? null
                : context.tr(
                    'Choose where to show the workspace switcher above first.',
                  ),
            onChanged: (v) => save((s) => s.copyWith(workspacePreview: v)),
          ),
          KitSettingsSegmentedRow<BarWorkspacePreviewMode>(
            label: context.tr('Preview mode'),
            enabled: shown && s.workspacePreview,
            value: s.workspacePreviewMode,
            options: <KitSegmentOption<BarWorkspacePreviewMode>>[
              KitSegmentOption<BarWorkspacePreviewMode>(
                value: BarWorkspacePreviewMode.overview,
                label: context.tr('Overview'),
              ),
              KitSegmentOption<BarWorkspacePreviewMode>(
                value: BarWorkspacePreviewMode.focusedSpace,
                label: context.tr('Focused space'),
              ),
              KitSegmentOption<BarWorkspacePreviewMode>(
                value: BarWorkspacePreviewMode.tooltip,
                label: context.tr('Tooltip'),
              ),
            ],
            onChanged: (v) =>
                save((s) => s.copyWith(workspacePreviewMode: v)),
          ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: context.tr('Hover delay'),
              value: s.workspacePreviewDelayMs.toDouble(),
              min: BarMetric.workspacePreviewDelayMsMin.toDouble(),
              max: BarMetric.workspacePreviewDelayMsMax.toDouble(),
              step: 20,
              enabled: shown && s.workspacePreview,
              text: (v) => context.tr('{} ms', v.round()),
              onChanged: (v) =>
                  save((s) => s.copyWith(workspacePreviewDelayMs: v.round())),
            ),
            second: KitSettingsSlider(
              label: context.tr('Leave grace'),
              value: s.workspacePreviewLeaveGraceMs.toDouble(),
              min: BarMetric.workspacePreviewLeaveGraceMsMin.toDouble(),
              max: BarMetric.workspacePreviewLeaveGraceMsMax.toDouble(),
              step: 10,
              enabled:
                  shown && s.workspacePreview && s.workspacePreviewHoverClose,
              text: (v) => context.tr('{} ms', v.round()),
              onChanged: (v) => save(
                (s) => s.copyWith(workspacePreviewLeaveGraceMs: v.round()),
              ),
            ),
          ),
          KitSettingsToggle(
            label: context.tr('Close preview when pointer leaves'),
            value: s.workspacePreviewHoverClose,
            enabled: shown && s.workspacePreview,
            onChanged: (v) =>
                save((s) => s.copyWith(workspacePreviewHoverClose: v)),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Workspace Names'),
        note: context.tr(
          'Optional custom labels shown on workspace pills, tooltips and overview cards.',
        ),
        onReset: s.workspaceNames.isNotEmpty
            ? () => save(
                (s) => s.copyWith(workspaceNames: const <int, String>{}),
              )
            : null,
        children: <Widget>[
          for (var index = 1; index <= nameSlots; index++)
            _InlineTextSettingRow(
              label: context.tr('Desktop {}', index),
              hint: WorkspaceNames.formatIndex(
                index,
                s.workspaceIndicatorStyle == WorkspaceLabelStyle.dots
                    ? WorkspaceLabelStyle.numbers
                    : s.workspaceIndicatorStyle,
              ),
              value: s.workspaceName(index) ?? '',
              maxLength: 24,
              onChanged: (val) =>
                  save((s) => s.withWorkspaceName(index, val)),
            ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Overview'),
        resetLabel: overviewModified ? context.tr('Reset') : null,
        onReset: overviewModified
            ? () => save(
                (s) => s.copyWith(
                  overviewShowMinimised: true,
                  overviewShowWallpaper: true,
                  overviewCloseOnSwitch: true,
                  overviewMiddleClickCloses: true,
                  overviewLiveCurrentWorkspace: true,
                  overviewLiveOtherWorkspaces: true,
                  overviewLiveLimit: BarMetric.overviewLiveLimit,
                  overviewShowWindowTitles: BarOverviewWindowTitles.hover,
                  overviewCardSize: BarOverviewCardSize.standard,
                  overviewCardWidth: 300,
                ),
              )
            : null,
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('Show minimised windows'),
            value: s.overviewShowMinimised,
            onChanged: (v) =>
                save((s) => s.copyWith(overviewShowMinimised: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show wallpaper backdrop'),
            value: s.overviewShowWallpaper,
            onChanged: (v) =>
                save((s) => s.copyWith(overviewShowWallpaper: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Close overview on switch'),
            value: s.overviewCloseOnSwitch,
            onChanged: (v) =>
                save((s) => s.copyWith(overviewCloseOnSwitch: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Middle-click a thumbnail to close window'),
            value: s.overviewMiddleClickCloses,
            onChanged: (v) =>
                save((s) => s.copyWith(overviewMiddleClickCloses: v)),
          ),
          KitSettingsSegmentedRow<BarOverviewWindowTitles>(
            label: context.tr('Window titles'),
            value: s.overviewShowWindowTitles,
            options: <KitSegmentOption<BarOverviewWindowTitles>>[
              KitSegmentOption<BarOverviewWindowTitles>(
                value: BarOverviewWindowTitles.hover,
                label: context.tr('Hover'),
              ),
              KitSegmentOption<BarOverviewWindowTitles>(
                value: BarOverviewWindowTitles.always,
                label: context.tr('Always'),
              ),
              KitSegmentOption<BarOverviewWindowTitles>(
                value: BarOverviewWindowTitles.never,
                label: context.tr('Never'),
              ),
            ],
            onChanged: (v) =>
                save((s) => s.copyWith(overviewShowWindowTitles: v)),
          ),
          KitSettingsSegmentedRow<BarOverviewCardSize>(
            label: context.tr('Card density'),
            value: s.overviewCardSize,
            options: <KitSegmentOption<BarOverviewCardSize>>[
              KitSegmentOption<BarOverviewCardSize>(
                value: BarOverviewCardSize.compact,
                label: context.tr('Compact'),
              ),
              KitSegmentOption<BarOverviewCardSize>(
                value: BarOverviewCardSize.standard,
                label: context.tr('Standard'),
              ),
              KitSegmentOption<BarOverviewCardSize>(
                value: BarOverviewCardSize.large,
                label: context.tr('Large'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(overviewCardSize: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Live preview for current desktop'),
            value: s.overviewLiveCurrentWorkspace,
            onChanged: (v) =>
                save((s) => s.copyWith(overviewLiveCurrentWorkspace: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Live thumbnails on other desktops'),
            value: s.overviewLiveOtherWorkspaces,
            onChanged: (v) =>
                save((s) => s.copyWith(overviewLiveOtherWorkspaces: v)),
          ),
          KitSettingsRow(
            label: context.tr('Live thumbnails per desktop'),
            onReset: s.overviewLiveLimit != BarMetric.overviewLiveLimit
                ? () => save(
                    (s) => s.copyWith(
                      overviewLiveLimit: BarMetric.overviewLiveLimit,
                    ),
                  )
                : null,
            trailing: KitSettingsStepper(
              value: s.overviewLiveLimit,
              min: BarMetric.overviewLiveLimitMin,
              max: BarMetric.overviewLiveLimitMax,
              onChanged: (v) => save((s) => s.copyWith(overviewLiveLimit: v)),
            ),
          ),
          KitSettingsSlider(
            label: context.tr('Overview card size'),
            value: s.overviewCardWidth,
            min: 200,
            max: 420,
            step: 10,
            text: (v) => '${v.round()} px',
            resetLabel: context.tr('Reset'),
            onReset: s.overviewCardWidth != 300
                ? () => save((s) => s.copyWith(overviewCardWidth: 300))
                : null,
            onChanged: (v) => save((s) => s.copyWith(overviewCardWidth: v)),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('System'),
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('Use workspaces'),
            value: layout.workspacesEnabled,
            onChanged: shell.setWorkspacesEnabled,
          ),
          KitSettingsRow(
            label: context.tr('Number of desktops'),
            enabled: layout.workspacesEnabled,
            note: layout.workspacesEnabled
                ? null
                : context.tr('Enable “Use workspaces” first.'),
            trailing: KitSettingsStepper(
              value: layout.workspaceCount,
              min: minimumWorkspaceCount,
              max: maximumWorkspaceCount,
              onChanged: (v) => shell.setWorkspaceCount(v.toDouble()),
            ),
          ),
        ],
      ),
    ];
  }
}
