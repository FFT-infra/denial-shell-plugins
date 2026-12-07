part of 'bar_settings_panel.dart';

extension _BarWorkspacesPage on _BarSettingsPanelState {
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
