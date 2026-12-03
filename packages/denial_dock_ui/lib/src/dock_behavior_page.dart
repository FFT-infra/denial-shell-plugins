part of 'dock_settings_panel.dart';

extension _DockBehaviorPage on _DockSettingsPanelState {
  List<Widget> _behaviorPage(BuildContext context, DockSettings settings) {
    final hides = settings.visibility != DockVisibilityMode.always;
    return <Widget>[
      KitSettingsSection(
        title: _t('Position & Visibility', '位置与显示方式'),
        note: _t(
          'Smart hide retracts only when a window reaches the Dock; auto-hide stays away until the pointer touches the screen edge.',
          '智能隐藏仅在窗口遮挡程序坞时收起；自动隐藏则常驻收起，指针触碰屏幕边缘时滑出。',
        ),
        children: <Widget>[
          KitSettingsSegmentedRow<DockPosition>(
            label: _t('Screen edge', '屏幕位置'),
            expanded: true,
            value: settings.position,
            options: <KitSegmentOption<DockPosition>>[
              KitSegmentOption<DockPosition>(
                value: DockPosition.left,
                label: _t('Left', '左边'),
                icon: Icons.align_horizontal_left,
              ),
              KitSegmentOption<DockPosition>(
                value: DockPosition.bottom,
                label: _t('Bottom', '底部'),
                icon: Icons.vertical_align_bottom,
              ),
              KitSegmentOption<DockPosition>(
                value: DockPosition.top,
                label: _t('Top', '顶部'),
                icon: Icons.vertical_align_top,
              ),
              KitSegmentOption<DockPosition>(
                value: DockPosition.right,
                label: _t('Right', '右边'),
                icon: Icons.align_horizontal_right,
              ),
            ],
            onChanged: (v) => _controller.setPosition(v),
          ),
          KitSettingsSegmentedRow<DockVisibilityMode>(
            label: _t('Visibility', '显示方式'),
            expanded: true,
            value: settings.visibility,
            options: <KitSegmentOption<DockVisibilityMode>>[
              KitSegmentOption<DockVisibilityMode>(
                value: DockVisibilityMode.smart,
                label: _t('Smart hide', '智能隐藏'),
                icon: Icons.visibility_off_outlined,
              ),
              KitSegmentOption<DockVisibilityMode>(
                value: DockVisibilityMode.always,
                label: _t('Always show', '始终显示'),
                icon: Icons.visibility_outlined,
              ),
              KitSegmentOption<DockVisibilityMode>(
                value: DockVisibilityMode.persistent,
                label: _t('Auto-hide', '自动隐藏'),
                icon: Icons.vertical_align_bottom,
              ),
            ],
            onChanged: (v) => _controller.setVisibility(v),
          ),
          KitSettingsSegmentedRow<DockHideScope>(
            label: _t('Windows that hide the Dock', '触发收起的窗口'),
            expanded: true,
            enabled: settings.visibility == DockVisibilityMode.smart,
            note: settings.visibility == DockVisibilityMode.smart
                ? null
                : _t(
                    'Only applies under Smart hide.',
                    '仅在「智能隐藏」模式下生效。',
                  ),
            value: settings.hideScope,
            options: <KitSegmentOption<DockHideScope>>[
              KitSegmentOption<DockHideScope>(
                value: DockHideScope.all,
                label: _t('Any window', '所有窗口'),
                icon: Icons.select_all,
              ),
              KitSegmentOption<DockHideScope>(
                value: DockHideScope.active,
                label: _t('Focused window', '当前窗口'),
                icon: Icons.filter_center_focus,
              ),
              KitSegmentOption<DockHideScope>(
                value: DockHideScope.maximized,
                label: _t('Maximized', '最大化窗口'),
                icon: Icons.crop_square,
              ),
              KitSegmentOption<DockHideScope>(
                value: DockHideScope.workspace,
                label: _t('Workspace', '工作区有窗'),
                icon: Icons.layers_outlined,
              ),
            ],
            onChanged: (v) => _controller.setHideScope(v),
          ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: _t('Delay before showing', '出现前等待'),
              note: hides
                  ? null
                  : _t(
                      'Smart hide or Auto-hide only.',
                      '仅智能隐藏或自动隐藏可用。',
                    ),
              value: settings.revealDelayMs.toDouble(),
              min: 0,
              max: DockSettings.maxRevealDelayMs.toDouble(),
              step: DockSettings.delayStepMs.toDouble(),
              text: (v) => _delayText(v.round()),
              enabled: hides,
              onChanged: (v) => _controller.setRevealDelayMs(v.round()),
            ),
            second: KitSettingsSlider(
              label: _t('Delay before hiding', '收起前等待'),
              note: hides
                  ? null
                  : _t(
                      'Smart hide or Auto-hide only.',
                      '仅智能隐藏或自动隐藏可用。',
                    ),
              value: settings.hideDelayMs.toDouble(),
              min: 0,
              max: DockSettings.maxHideDelayMs.toDouble(),
              step: DockSettings.delayStepMs.toDouble(),
              text: (v) => _delayText(v.round()),
              enabled: hides,
              onChanged: (v) => _controller.setHideDelayMs(v.round()),
            ),
          ),
          KitSettingsToggle(
            label: _t('Show a handle while hidden', '收起时显示边缘提示条'),
            note: hides
                ? null
                : _t(
                    'Only applies while Smart hide or Auto-hide is active.',
                    '仅在自动或智能隐藏时显示边缘提示条。',
                  ),
            enabled: hides,
            value: settings.revealIndicator,
            onChanged: (v) => _controller.setRevealIndicator(show: v),
          ),
          KitSettingsSlider(
            label: _t('Auto-hide overlap depth', '触发隐藏重叠深度'),
            note: hides
                ? _t(
                    'How far a window must enter the Dock area before hiding.',
                    '窗口需要覆盖程序坞边缘多少像素才触发自动收起。',
                  )
                : _t(
                    'Only applies while Smart hide or Auto-hide is active.',
                    '仅在智能隐藏或自动隐藏时生效。',
                  ),
            value: settings.autoHideEdgeDepth,
            min: DockSettings.minAutoHideEdgeDepth,
            max: DockSettings.maxAutoHideEdgeDepth,
            step: DockSettings.autoHideEdgeDepthStep,
            enabled: hides,
            text: (v) => '${v.round()} px',
            onReset:
                settings.autoHideEdgeDepth !=
                    DockSettings.defaultAutoHideEdgeDepth
                ? () => _controller.setAutoHideEdgeDepth(
                    DockSettings.defaultAutoHideEdgeDepth,
                  )
                : null,
            onChanged: (v) => _controller.setAutoHideEdgeDepth(v),
          ),
          KitSettingsToggle(
            label: _t(
              'Keep clear of a bar on the same edge',
              '避开同一边上的顶栏',
            ),
            note: _t(
              'When a bar holds the same edge, the Dock sits inside it.',
              '顶栏或其他面板占用同一条边时，程序坞让到其内侧。',
            ),
            value: settings.avoidReservedEdge,
            onChanged: (v) => _controller.setAvoidReservedEdge(avoid: v),
          ),
          KitSettingsSegmentedRow<DockMonitorMode>(
            label: _t('Monitor mode', '显示器显示模式'),
            note: _t(
              'Choose all monitors, primary monitor only, or follow the active pointer.',
              '选择在所有显示器、仅主显示器或随光标所在显示器显示程序坞。',
            ),
            expanded: true,
            value: settings.monitorMode,
            options: <KitSegmentOption<DockMonitorMode>>[
              KitSegmentOption<DockMonitorMode>(
                value: DockMonitorMode.all,
                label: _t('All Monitors', '所有显示器'),
                icon: Icons.monitor_outlined,
              ),
              KitSegmentOption<DockMonitorMode>(
                value: DockMonitorMode.primaryOnly,
                label: _t('Primary Only', '仅主显示器'),
                icon: Icons.desktop_windows_outlined,
              ),
              KitSegmentOption<DockMonitorMode>(
                value: DockMonitorMode.followCursor,
                label: _t('Follow Cursor', '跟随光标'),
                icon: Icons.mouse_outlined,
              ),
            ],
            onChanged: (v) => _controller.setMonitorMode(v),
          ),
          KitSettingsToggle(
            label: _t(
              'Only windows on this monitor',
              '仅显示当前显示器的窗口',
            ),
            note: _t(
              'Filter running apps and windows to the monitor hosting each Dock.',
              '每个程序坞仅显示所属显示器上的运行应用与窗口。',
            ),
            value: settings.currentMonitorOnly,
            onChanged: (v) => _controller.setCurrentMonitorOnly(only: v),
          ),
          KitSettingsToggle(
            label: _t(
              'Only windows on this workspace',
              '仅显示当前工作区的窗口',
            ),
            value: settings.currentWorkspaceOnly,
            onChanged: (v) => _controller.setCurrentWorkspaceOnly(only: v),
          ),
        ],
      ),
      KitMonitorOverridesEditor(
        surface: 'dock',
        outputs: <({String name, bool isMain})>[
          for (final out
              in ref.watch(displayLayoutProvider)?.outputs ?? const [])
            if (!out.inputOnly)
              (
                name: out.name,
                isMain:
                    ref.read(displayLayoutProvider)?.mainOutput?.monitorId ==
                    out.monitorId,
              ),
        ],
      ),
      KitSettingsSection(
        title: _t('Clicks, Modifiers & Wheel', '点击、修饰键与滚轮'),
        note: _t(
          'System shortcuts list "Activate Dock application 1–9"; configure what they do below.',
          '系统快捷键提供「激活 Dock 第 1–9 个应用」，可在下方自定义触发行为。',
        ),
        children: <Widget>[
          KitSettingsSegmentedRow<DockClickAction>(
            label: _t('Clicking an open application', '左键点击已打开的应用'),
            expanded: true,
            value: settings.clickAction,
            options: <KitSegmentOption<DockClickAction>>[
              KitSegmentOption<DockClickAction>(
                value: DockClickAction.minimize,
                label: _t('Minimize', '最小化'),
                icon: Icons.vertical_align_bottom,
              ),
              KitSegmentOption<DockClickAction>(
                value: DockClickAction.cycle,
                label: _t('Cycle windows', '切换窗口'),
                icon: Icons.swap_horiz,
              ),
              KitSegmentOption<DockClickAction>(
                value: DockClickAction.previews,
                label: _t('Previews', '窗口预览'),
                icon: Icons.view_carousel_outlined,
              ),
              KitSegmentOption<DockClickAction>(
                value: DockClickAction.raise,
                label: _t('Raise only', '仅前置'),
                icon: Icons.flip_to_front,
              ),
            ],
            onChanged: (v) => _controller.setClickAction(v),
          ),
          KitSettingsSegmentedRow<DockMiddleClickAction>(
            label: _t(
              'Middle-clicking an open application',
              '中键点击已打开的应用',
            ),
            expanded: true,
            value: settings.middleClickAction,
            options: <KitSegmentOption<DockMiddleClickAction>>[
              KitSegmentOption<DockMiddleClickAction>(
                value: DockMiddleClickAction.newWindow,
                label: _t('New window', '新窗口'),
                icon: Icons.open_in_new,
              ),
              KitSegmentOption<DockMiddleClickAction>(
                value: DockMiddleClickAction.close,
                label: _t('Close', '关闭窗口'),
                icon: Icons.close,
              ),
              KitSegmentOption<DockMiddleClickAction>(
                value: DockMiddleClickAction.minimize,
                label: _t('Minimize', '最小化'),
                icon: Icons.vertical_align_bottom,
              ),
              KitSegmentOption<DockMiddleClickAction>(
                value: DockMiddleClickAction.nothing,
                label: _t('Nothing', '不操作'),
                icon: Icons.block,
              ),
            ],
            onChanged: (v) => _controller.setMiddleClickAction(v),
          ),
          KitSettingsSegmentedRow<DockModifierClickAction>(
            label: _t('Shift + Click on application', 'Shift + 左键点击应用'),
            expanded: true,
            value: settings.shiftClickAction,
            options: _modifierClickOptions(),
            onChanged: (v) => _controller.setShiftClickAction(v),
          ),
          KitSettingsSegmentedRow<DockModifierClickAction>(
            label: _t('Ctrl + Click on application', 'Ctrl + 左键点击应用'),
            expanded: true,
            value: settings.ctrlClickAction,
            options: _modifierClickOptions(),
            onChanged: (v) => _controller.setCtrlClickAction(v),
          ),
          KitSettingsSegmentedRow<DockModifierClickAction>(
            label: _t('Alt + Click on application', 'Alt + 左键点击应用'),
            expanded: true,
            value: settings.altClickAction,
            options: _modifierClickOptions(),
            onChanged: (v) => _controller.setAltClickAction(v),
          ),
          KitSettingsSegmentedRow<DockEmptyClickAction>(
            label: _t('Clicking empty Dock space', '点击程序坞空白处'),
            expanded: true,
            value: settings.emptyClickAction,
            options: <KitSegmentOption<DockEmptyClickAction>>[
              KitSegmentOption<DockEmptyClickAction>(
                value: DockEmptyClickAction.none,
                label: _t('Do nothing', '不操作'),
                icon: Icons.block,
              ),
              KitSegmentOption<DockEmptyClickAction>(
                value: DockEmptyClickAction.launcher,
                label: _t('Launcher', '启动台'),
                icon: Icons.apps_rounded,
              ),
              KitSegmentOption<DockEmptyClickAction>(
                value: DockEmptyClickAction.overview,
                label: _t('Overview', '总览'),
                icon: Icons.dashboard_outlined,
              ),
            ],
            onChanged: (v) => _controller.setEmptyClickAction(v),
          ),
          KitSettingsSegmentedRow<DockEmptyClickAction>(
            label: _t('Double-clicking empty Dock space', '双击程序坞空白处'),
            expanded: true,
            value: settings.emptyDoubleClickAction,
            options: <KitSegmentOption<DockEmptyClickAction>>[
              KitSegmentOption<DockEmptyClickAction>(
                value: DockEmptyClickAction.none,
                label: _t('Do nothing', '不操作'),
                icon: Icons.block,
              ),
              KitSegmentOption<DockEmptyClickAction>(
                value: DockEmptyClickAction.launcher,
                label: _t('Launcher', '启动台'),
                icon: Icons.apps_rounded,
              ),
              KitSegmentOption<DockEmptyClickAction>(
                value: DockEmptyClickAction.overview,
                label: _t('Overview', '总览'),
                icon: Icons.dashboard_outlined,
              ),
            ],
            onChanged: (v) => _controller.setEmptyDoubleClickAction(v),
          ),
          KitSettingsSegmentedRow<DockEmptyScrollAction>(
            label: _t('Scrolling empty Dock space', '在程序坞空白处滚轮'),
            expanded: true,
            value: settings.emptyScrollAction,
            options: <KitSegmentOption<DockEmptyScrollAction>>[
              KitSegmentOption<DockEmptyScrollAction>(
                value: DockEmptyScrollAction.none,
                label: _t('Follow Dock setting', '跟随程序坞设置'),
                icon: Icons.block,
              ),
              KitSegmentOption<DockEmptyScrollAction>(
                value: DockEmptyScrollAction.switchWorkspace,
                label: _t('Switch workspace', '切换工作区'),
                icon: Icons.swap_vert,
              ),
              KitSegmentOption<DockEmptyScrollAction>(
                value: DockEmptyScrollAction.volume,
                label: _t('Adjust volume', '调节音量'),
                icon: Icons.volume_up_outlined,
              ),
            ],
            onChanged: (v) => _controller.setEmptyScrollAction(v),
          ),
          KitSettingsSegmentedRow<DockHotkeyAction>(
            label: _t('Shortcut 1–9 action', '快捷键 1–9 行为'),
            expanded: true,
            value: settings.hotkeyAction,
            options: <KitSegmentOption<DockHotkeyAction>>[
              KitSegmentOption<DockHotkeyAction>(
                value: DockHotkeyAction.activate,
                label: _t('Activate', '激活/切换'),
                icon: Icons.touch_app_outlined,
              ),
              KitSegmentOption<DockHotkeyAction>(
                value: DockHotkeyAction.previews,
                label: _t('Previews', '窗口预览'),
                icon: Icons.view_carousel_outlined,
              ),
              KitSegmentOption<DockHotkeyAction>(
                value: DockHotkeyAction.newWindow,
                label: _t('New window', '新窗口'),
                icon: Icons.open_in_new,
              ),
            ],
            onChanged: (v) => _controller.setHotkeyAction(v),
          ),
          KitSettingsSegmentedRow<DockScrollAction>(
            label: _t('Scrolling over the Dock', '在程序坞上滚动滚轮'),
            expanded: true,
            value: settings.scrollAction,
            options: <KitSegmentOption<DockScrollAction>>[
              KitSegmentOption<DockScrollAction>(
                value: DockScrollAction.nothing,
                label: _t('Do nothing', '不操作'),
                icon: Icons.block,
              ),
              KitSegmentOption<DockScrollAction>(
                value: DockScrollAction.cycleWindows,
                label: _t('Cycle windows', '切换窗口'),
                icon: Icons.swap_vert,
              ),
              KitSegmentOption<DockScrollAction>(
                value: DockScrollAction.switchWorkspace,
                label: _t('Switch workspace', '切换工作区'),
                icon: Icons.space_dashboard_outlined,
              ),
              KitSegmentOption<DockScrollAction>(
                value: DockScrollAction.volume,
                label: _t('Volume', '调节音量'),
                icon: Icons.volume_up_outlined,
              ),
            ],
            onChanged: (v) => _controller.setScrollAction(v),
          ),
          KitSettingsToggle(
            label: _t('Reverse scroll direction', '反向滚动'),
            note: settings.scrollAction != DockScrollAction.nothing
                ? null
                : _t(
                    'Choose a scroll action above first.',
                    '请先在上方启用滚轮操作。',
                  ),
            enabled: settings.scrollAction != DockScrollAction.nothing,
            value: settings.scrollReversed,
            onChanged: (v) => _controller.setScrollReversed(reversed: v),
          ),
          KitSettingsToggle(
            label: _t(
              'Wrap around at the last workspace',
              '滚到尽头时循环到另一端',
            ),
            note: settings.scrollAction == DockScrollAction.switchWorkspace
                ? null
                : _t(
                    'Only applies when scrolling switches workspaces.',
                    '仅在滚轮设为「切换工作区」时生效。',
                  ),
            enabled: settings.scrollAction == DockScrollAction.switchWorkspace,
            value: settings.scrollWraps,
            onChanged: (v) => _controller.setScrollWraps(wraps: v),
          ),
        ],
      ),
      const KitContextMenuActionsEditor(surface: 'dock'),
      KitPartGesturesEditor(
        partLabel: _t('Dock Divider (dock.divider)', '分隔线 (dock.divider)'),
        gestures: settings.effectiveDividerGestures(),
        onChanged: (next) => _controller.setDividerGestures(
          next == DockSettings.defaultDividerGestures ? null : next,
        ),
      ),
      KitPartGesturesEditor(
        partLabel: _t('Dock Background (dock.plate)', '空白区域 (dock.plate)'),
        gestures: settings.effectivePlateGestures(
          KitStyle.of(context).archetype,
        ),
        onChanged: (next) {
          final arch = KitStyle.of(context).archetype;
          final isDefault =
              next ==
              (arch == KitShellArchetype.macos
                  ? KitPartGestures.empty
                  : DockSettings.defaultDividerGestures);
          _controller.setPlateGestures(isDefault ? null : next);
        },
      ),
      KitSettingsSection(
        title: _t('Window Previews & Menus', '窗口预览与菜单'),
        children: <Widget>[
          KitSettingsToggle(
            label: _t('Show window previews on hover', '悬停时显示窗口预览'),
            note: _t(
              'Open multi-window previews when resting the cursor on a Dock icon.',
              '鼠标悬停在多窗口应用图标上时自动展开窗口预览卡片。',
            ),
            value: settings.hoverPreviews,
            onReset: !settings.hoverPreviews
                ? () => _controller.setHoverPreviews(enabled: true)
                : null,
            onChanged: (v) => _controller.setHoverPreviews(enabled: v),
          ),
          KitSettingsSegmentedRow<DockPreviewStyle>(
            label: _t('Preview layout', '预览样式'),
            value: settings.previewStyle,
            options: <KitSegmentOption<DockPreviewStyle>>[
              KitSegmentOption<DockPreviewStyle>(
                value: DockPreviewStyle.cards,
                label: _t('Card row', '横排卡片'),
              ),
              KitSegmentOption<DockPreviewStyle>(
                value: DockPreviewStyle.stack,
                label: _t('Stacked list', '竖排列表'),
              ),
            ],
            onChanged: (v) => _controller.setPreviewStyle(v),
          ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: _t('Delay before previews', '停留多久后弹出预览'),
              value: settings.previewDelayMs.toDouble(),
              min: 0,
              max: DockSettings.maxPreviewDelayMs.toDouble(),
              step: DockSettings.previewDelayStepMs.toDouble(),
              text: (v) => _delayText(v.round()),
              onChanged: (v) => _controller.setPreviewDelayMs(v.round()),
            ),
            second: KitSettingsSlider(
              label: _t('Tooltip label delay', '图标名称提示延迟'),
              value: settings.labelDwellMs.toDouble(),
              min: DockSettings.minLabelDwellMs.toDouble(),
              max: DockSettings.maxLabelDwellMs.toDouble(),
              step: DockSettings.labelDwellStepMs.toDouble(),
              text: (v) => _delayText(v.round()),
              onReset: settings.labelDwellMs != DockSettings.defaultLabelDwellMs
                  ? () => _controller.setLabelDwellMs(
                      DockSettings.defaultLabelDwellMs,
                    )
                  : null,
              onChanged: (v) => _controller.setLabelDwellMs(v.round()),
            ),
          ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: _t('Preview hover focus delay', '预览悬停切换延迟'),
              value: settings.previewHoverDelayMs.toDouble(),
              min: DockSettings.minPreviewHoverDelayMs.toDouble(),
              max: DockSettings.maxPreviewHoverDelayMs.toDouble(),
              step: DockSettings.previewHoverDelayStepMs.toDouble(),
              text: (v) => _delayText(v.round()),
              onReset:
                  settings.previewHoverDelayMs !=
                      DockSettings.defaultPreviewHoverDelayMs
                  ? () => _controller.setPreviewHoverDelayMs(
                      DockSettings.defaultPreviewHoverDelayMs,
                    )
                  : null,
              onChanged: (v) => _controller.setPreviewHoverDelayMs(v.round()),
            ),
            second: KitSettingsSlider(
              label: _t('Preview thumbnail width', '预览缩略图宽度'),
              value: settings.previewThumbSize,
              min: DockSettings.minPreviewThumbSize,
              max: DockSettings.maxPreviewThumbSize,
              step: DockSettings.previewThumbSizeStep,
              text: (v) => '${v.round()} px',
              onReset:
                  settings.previewThumbSize !=
                      DockSettings.defaultPreviewThumbSize
                  ? () => _controller.setPreviewThumbSize(
                      DockSettings.defaultPreviewThumbSize,
                    )
                  : null,
              onChanged: (v) => _controller.setPreviewThumbSize(v),
            ),
          ),
          KitSettingsRow(
            label: _t('Max cards per preview row', '每行最大预览卡片数'),
            note: settings.previewStyle == DockPreviewStyle.cards
                ? null
                : _t('Applies to Card row preview layout.', '仅在「横排卡片」预览样式下生效。'),
            enabled: settings.previewStyle == DockPreviewStyle.cards,
            trailing: KitSettingsStepper(
              value: settings.previewMaxColumns,
              min: DockSettings.minPreviewMaxColumns,
              max: DockSettings.maxPreviewMaxColumns,
              onChanged: (v) => _controller.setPreviewMaxColumns(v),
            ),
          ),
          KitSettingsToggle(
            label: _t('Show close button on previews', '在窗口预览上显示关闭按钮'),
            value: settings.previewShowCloseButton,
            onChanged: (v) => _controller.setPreviewShowCloseButton(show: v),
          ),
          KitSettingsSegmentedRow<DockPreviewHover>(
            label: _t('Resting on a preview', '指针停在预览上'),
            value: settings.previewHover,
            options: <KitSegmentOption<DockPreviewHover>>[
              KitSegmentOption<DockPreviewHover>(
                value: DockPreviewHover.highlight,
                label: _t('Highlight', '突出显示'),
              ),
              KitSegmentOption<DockPreviewHover>(
                value: DockPreviewHover.focus,
                label: _t('Switch', '切换窗口'),
              ),
              KitSegmentOption<DockPreviewHover>(
                value: DockPreviewHover.nothing,
                label: _t('Nothing', '不操作'),
              ),
            ],
            onChanged: (v) => _controller.setPreviewHover(v),
          ),
          KitSettingsToggle(
            label: _t(
              'Middle-click a preview to close window',
              '中键点击预览关闭窗口',
            ),
            value: settings.previewMiddleClose,
            onChanged: (v) => _controller.setPreviewMiddleClose(close: v),
          ),
          KitSettingsToggle(
            label: _t(
              'Show minimized window thumbnails',
              '末端显示最小化窗口缩略图',
            ),
            note: _t(
              'Keep live thumbnails of minimized windows at the trailing end.',
              '像 macOS 一样在程序坞末端显示已最小化窗口的实时缩略图。',
            ),
            value: settings.showMinimizedWindows,
            onChanged: (v) => _controller.setShowMinimizedWindows(show: v),
          ),
          KitSettingsToggle(
            label: _t(
              'List application actions in the menu',
              '右键菜单中显示应用快捷操作',
            ),
            value: settings.showDesktopActions,
            onChanged: (v) => _controller.setShowDesktopActions(show: v),
          ),
        ],
      ),
      KitSettingsSection(
        title: _t('Touch & Tablet', '触控与平板交互'),
        note: _t(
          'Tune edge swipes, touch scrubbing, long-press behavior and finger hit targets.',
          '自定义边缘滑动呼出、指尖滑过放大、长按菜单与小按钮触控热区。',
        ),
        children: <Widget>[
          KitSettingsToggle(
            label: _t(
              'Swipe from screen edge to reveal or hide Dock',
              '从屏幕边缘内滑呼出 / 外滑收起程序坞',
            ),
            value: settings.touchEdgeSwipeReveal,
            onChanged: (v) => _controller.setTouchEdgeSwipeReveal(reveal: v),
          ),
          KitSettingsSlider(
            label: _t('Edge swipe distance', '边缘滑动触发距离'),
            value: settings.touchEdgeSwipeThreshold,
            min: DockSettings.minTouchEdgeSwipeThreshold,
            max: DockSettings.maxTouchEdgeSwipeThreshold,
            step: DockSettings.touchEdgeSwipeThresholdStep,
            enabled: settings.touchEdgeSwipeReveal,
            text: (v) => '${v.round()} px',
            onReset:
                settings.touchEdgeSwipeThreshold !=
                    DockSettings.defaultTouchEdgeSwipeThreshold
                ? () => _controller.setTouchEdgeSwipeThreshold(
                    DockSettings.defaultTouchEdgeSwipeThreshold,
                  )
                : null,
            onChanged: (v) => _controller.setTouchEdgeSwipeThreshold(v),
          ),
          KitSettingsToggle(
            label: _t(
              'Magnify & clear label while scrubbing with finger',
              '指尖划过时放大并上移名称提示',
            ),
            value: settings.touchMagnify,
            onChanged: (v) => _controller.setTouchMagnify(magnify: v),
          ),
          KitSettingsSlider(
            label: _t('Touch long-press delay', '长按触发时间'),
            value: settings.touchLongPressMs.toDouble(),
            min: DockSettings.minTouchLongPressMs.toDouble(),
            max: DockSettings.maxTouchLongPressMs.toDouble(),
            step: DockSettings.touchLongPressStepMs.toDouble(),
            text: (v) => _delayText(v.round()),
            onReset:
                settings.touchLongPressMs != DockSettings.defaultTouchLongPressMs
                ? () => _controller.setTouchLongPressMs(
                    DockSettings.defaultTouchLongPressMs,
                  )
                : null,
            onChanged: (v) => _controller.setTouchLongPressMs(v.round()),
          ),
          KitSettingsSegmentedRow<DockTouchLongPressAction>(
            label: _t('Touch long-press action', '长按应用图标行为'),
            expanded: true,
            value: settings.touchLongPressAction,
            options: <KitSegmentOption<DockTouchLongPressAction>>[
              KitSegmentOption<DockTouchLongPressAction>(
                value: DockTouchLongPressAction.menuAndDrag,
                label: _t('Menu & Drag', '菜单与拖动'),
              ),
              KitSegmentOption<DockTouchLongPressAction>(
                value: DockTouchLongPressAction.dragOnly,
                label: _t('Drag only', '仅拖动'),
              ),
              KitSegmentOption<DockTouchLongPressAction>(
                value: DockTouchLongPressAction.menuOnly,
                label: _t('Menu only', '仅菜单'),
              ),
              KitSegmentOption<DockTouchLongPressAction>(
                value: DockTouchLongPressAction.previews,
                label: _t('Previews', '窗口预览'),
              ),
            ],
            onChanged: (v) => _controller.setTouchLongPressAction(v),
          ),
          KitSettingsSegmentedRow<DockTouchSwipeAction>(
            label: _t('Swipe inward on app icon', '从应用图标向屏幕内滑动'),
            expanded: true,
            value: settings.touchSwipeInwardAction,
            options: <KitSegmentOption<DockTouchSwipeAction>>[
              KitSegmentOption<DockTouchSwipeAction>(
                value: DockTouchSwipeAction.previews,
                label: _t('Previews', '窗口预览'),
              ),
              KitSegmentOption<DockTouchSwipeAction>(
                value: DockTouchSwipeAction.newWindow,
                label: _t('New window', '新窗口'),
              ),
              KitSegmentOption<DockTouchSwipeAction>(
                value: DockTouchSwipeAction.menu,
                label: _t('Menu', '菜单'),
              ),
              KitSegmentOption<DockTouchSwipeAction>(
                value: DockTouchSwipeAction.none,
                label: _t('Off', '关闭'),
              ),
            ],
            onChanged: (v) => _controller.setTouchSwipeInwardAction(v),
          ),
          KitSettingsSlider(
            label: _t('Touch target padding', '小按钮触控热区扩展'),
            note: _t(
              'Expands touch hit targets on preview close buttons and the resize divider.',
              '扩大预览关闭按钮与尺寸分隔线的触控点击范围。',
            ),
            value: settings.touchHitSlop,
            min: DockSettings.minTouchHitSlop,
            max: DockSettings.maxTouchHitSlop,
            step: DockSettings.touchHitSlopStep,
            text: (v) => '${v.round()} px',
            onReset: settings.touchHitSlop != DockSettings.defaultTouchHitSlop
                ? () => _controller.setTouchHitSlop(
                    DockSettings.defaultTouchHitSlop,
                  )
                : null,
            onChanged: (v) => _controller.setTouchHitSlop(v),
          ),
        ],
      ),
    ];
  }

  List<KitSegmentOption<DockModifierClickAction>> _modifierClickOptions() =>
      <KitSegmentOption<DockModifierClickAction>>[
        KitSegmentOption<DockModifierClickAction>(
          value: DockModifierClickAction.newWindow,
          label: _t('New window', '新窗口'),
        ),
        KitSegmentOption<DockModifierClickAction>(
          value: DockModifierClickAction.minimize,
          label: _t('Minimize', '最小化'),
        ),
        KitSegmentOption<DockModifierClickAction>(
          value: DockModifierClickAction.cycle,
          label: _t('Cycle', '切换'),
        ),
        KitSegmentOption<DockModifierClickAction>(
          value: DockModifierClickAction.raise,
          label: _t('Raise', '仅前置'),
        ),
        KitSegmentOption<DockModifierClickAction>(
          value: DockModifierClickAction.close,
          label: _t('Close', '关闭'),
        ),
        KitSegmentOption<DockModifierClickAction>(
          value: DockModifierClickAction.previews,
          label: _t('Previews', '预览'),
        ),
        KitSegmentOption<DockModifierClickAction>(
          value: DockModifierClickAction.none,
          label: _t('Normal', '常规'),
        ),
      ];

}
