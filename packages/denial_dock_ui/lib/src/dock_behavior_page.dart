part of 'dock_settings_panel.dart';

extension _DockBehaviorPage on _DockSettingsPanelState {
  List<Widget> _behaviorPage(BuildContext context, DockSettings settings) {
    final hides = settings.visibility != DockVisibilityMode.always;
    return <Widget>[
      const KitSchemaSectionView(sectionId: 'dock'),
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
          if (settings.visibility == DockVisibilityMode.smart)
            KitSettingsSegmentedRow<DockHideScope>(
              label: _t('Windows that hide the Dock', '触发收起的窗口'),
              expanded: true,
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
          if (hides) ...<Widget>[
            KitSettingsPair(
              first: KitSettingsSlider(
                label: _t('Delay before showing', '出现前等待'),
                value: settings.revealDelayMs.toDouble(),
                min: 0,
                max: DockSettings.maxRevealDelayMs.toDouble(),
                step: DockSettings.delayStepMs.toDouble(),
                text: (v) => _delayText(v.round()),
                onChanged: (v) => _controller.setRevealDelayMs(v.round()),
              ),
              second: KitSettingsSlider(
                label: _t('Delay before hiding', '收起前等待'),
                value: settings.hideDelayMs.toDouble(),
                min: 0,
                max: DockSettings.maxHideDelayMs.toDouble(),
                step: DockSettings.delayStepMs.toDouble(),
                text: (v) => _delayText(v.round()),
                onChanged: (v) => _controller.setHideDelayMs(v.round()),
              ),
            ),
            KitSettingsToggle(
              label: _t('Show a handle while hidden', '收起时显示边缘提示条'),
              value: settings.revealIndicator,
              onChanged: (v) => _controller.setRevealIndicator(show: v),
            ),
            KitSettingsSlider(
              label: _t('Auto-hide overlap depth', '触发隐藏重叠深度'),
              note: _t(
                'How far a window must enter the Dock area before hiding.',
                '窗口需要覆盖程序坞边缘多少像素才触发自动收起。',
              ),
              value: settings.autoHideEdgeDepth,
              min: DockSettings.minAutoHideEdgeDepth,
              max: DockSettings.maxAutoHideEdgeDepth,
              step: DockSettings.autoHideEdgeDepthStep,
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
          ],
          KitSettingsToggle(
            label: _t(
              'Keep clear of a bar on the same edge',
              (kitSettingsBlueprint.overrideFor('bar')?.zhTitle ?? '').contains(
                    '菜单栏',
                  )
                  ? '避开同一边上的菜单栏'
                  : '避开同一边上的顶栏',
            ),
            note: _t(
              'When a bar holds the same edge, the Dock sits inside it.',
              (kitSettingsBlueprint.overrideFor('bar')?.zhTitle ?? '').contains(
                    '菜单栏',
                  )
                  ? '菜单栏或其他面板占用同一条边时，程序坞让到其内侧。'
                  : '顶栏或其他面板占用同一条边时，程序坞让到其内侧。',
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
        title: _t('Minimize Animation', '窗口最小化效果'),
        note: _t(
          'Off by default to avoid overlapping with Denial native minimize motion; optionally enable macOS Genie (Magic Lamp) or Scale glide.',
          '默认关闭以避免与系统原生最小化过渡重叠，可按需开启 macOS 神奇效果（漏斗吸入）或缩放效果。',
        ),
        children: <Widget>[
          ValueListenableBuilder<String>(
            valueListenable: kitDockMinimizeEffect,
            builder: (context, effect, _) => KitSettingsSegmentedRow<String>(
              label: _t('Minimize effect', '最小化窗口时使用'),
              expanded: true,
              value: effect,
              options: <KitSegmentOption<String>>[
                KitSegmentOption<String>(
                  value: 'genie',
                  label: _t('Genie Effect', '神奇效果'),
                ),
                KitSegmentOption<String>(
                  value: 'scale',
                  label: _t('Scale Effect', '缩放效果'),
                ),
                KitSegmentOption<String>(
                  value: 'off',
                  label: _t('Off', '关闭'),
                ),
              ],
              onChanged: setKitDockMinimizeEffect,
            ),
          ),
          ValueListenableBuilder<int>(
            valueListenable: kitDockMinimizeDurationMs,
            builder: (context, dur, _) => KitSettingsSegmentedRow<int>(
              label: _t('Animation speed', '最小化动画时长'),
              expanded: true,
              value: dur <= 280 ? 240 : (dur >= 400 ? 460 : 340),
              options: <KitSegmentOption<int>>[
                KitSegmentOption<int>(
                  value: 240,
                  label: _t('Snappy (240ms)', '轻快 (240ms)'),
                ),
                KitSegmentOption<int>(
                  value: 340,
                  label: _t('macOS (340ms)', '标准 (340ms)'),
                ),
                KitSegmentOption<int>(
                  value: 460,
                  label: _t('Smooth (460ms)', '舒缓 (460ms)'),
                ),
              ],
              onChanged: setKitDockMinimizeDurationMs,
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: kitDockMinimizeIntoAppIcon,
            builder: (context, intoApp, _) => KitSettingsToggle(
              label: _t(
                'Minimize windows into application icon',
                '将窗口最小化到应用程序图标',
              ),
              note: _t(
                'Folds minimized windows directly into their app icon instead of adding separate thumbnail slots beside Trash.',
                '开启后最小化动画直接吸入对应应用图标，不在废纸篓旁单独堆放最小化缩略图。',
              ),
              value: intoApp,
              onChanged: setKitDockMinimizeIntoAppIcon,
            ),
          ),
        ],
      ),
      KitSettingsSection(
        title: _t('macOS Finder & Trash', 'macOS 访达与废纸篓'),
        note: _t(
          'Optional macOS Finder icon mapping for Linux file managers and Trash safety prompt.',
          '可将 Linux 文件管理器映射为经典蓝白访达图标与菜单，并自定义清倒废纸篓前的确认提示。',
        ),
        children: <Widget>[
          ValueListenableBuilder<bool>(
            valueListenable: kitDockFinderStyle,
            builder: (context, finderOn, _) => KitSettingsToggle(
              label: _t('Finder icon & menu for Files', '为文件管理器启用访达 (Finder) 图标与菜单'),
              note: _t(
                'Displays the blue-and-white Finder face on Nautilus/Dolphin/Thunar and adds New Finder Window shortcuts.',
                '为 Nautilus、Dolphin、Thunar 等显示经典蓝白访达图标，并在右键菜单中加入新建访达窗口。',
              ),
              value: finderOn,
              onChanged: setKitDockFinderStyle,
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: kitDockConfirmEmptyTrash,
            builder: (context, confirmTrash, _) => KitSettingsToggle(
              label: _t('Confirm before emptying Trash', '清倒废纸篓前弹窗确认'),
              note: _t(
                'Shows a macOS-style confirmation dialog before permanently erasing Trash items.',
                '开启后右键清倒废纸篓会先弹出确认框，关闭则直接清空。',
              ),
              value: confirmTrash,
              onChanged: setKitDockConfirmEmptyTrash,
            ),
          ),
        ],
      ),
      KitSettingsSection(
        title: _t('Clicks, Modifiers & Wheel', '点击、修饰键与滚轮'),
        note: _t(
          'System shortcuts list "Activate Dock application 1–9"; configure what they do below.',
          '系统快捷键提供「激活程序坞第 1–9 个应用」，可在下方自定义触发行为。',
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
              KitSegmentOption<DockClickAction>(
                value: DockClickAction.raiseAll,
                label: _t('Raise all (macOS)', '置前全部'),
                icon: Icons.layers_outlined,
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
          KitSettingsSegmentedRow<DockModifierClickAction>(
            label: _t('Super / Cmd + Click on application', 'Super / Cmd + 左键点击应用'),
            expanded: true,
            value: settings.metaClickAction,
            options: _modifierClickOptions(),
            onChanged: (v) => _controller.setMetaClickAction(v),
          ),
          ValueListenableBuilder<String>(
            valueListenable: kitDockLauncherAction,
            builder: (context, launcherAction, _) =>
                KitSettingsSegmentedRow<String>(
                  label: _t('Dock Launcher button opens', '点击程序坞「启动台」按钮打开'),
                  note: _t(
                    'Choose classic full-screen Launchpad, macOS 26 Spotlight Apps grid, system launcher, or Spotlight Search.',
                    '可自由切换经典全屏 Launchpad、macOS 26 应用程序网格、系统默认启动台或全局 Spotlight。',
                  ),
                  expanded: true,
                  value: launcherAction,
                  onReset: launcherAction != 'launchpad'
                      ? () => kitDockLauncherAction.value = 'launchpad'
                      : null,
                  options: <KitSegmentOption<String>>[
                    KitSegmentOption<String>(
                      value: 'launchpad',
                      label: _t('Launchpad', '经典启动台'),
                    ),
                    KitSegmentOption<String>(
                      value: 'spotlight_apps',
                      label: _t('Apps Grid', 'macOS 26 应用'),
                    ),
                    KitSegmentOption<String>(
                      value: 'system_launcher',
                      label: _t('System', '系统启动台'),
                    ),
                    KitSegmentOption<String>(
                      value: 'spotlight',
                      label: 'Spotlight',
                    ),
                  ],
                  onChanged: (v) => kitDockLauncherAction.value = v,
                ),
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
      KitPartGesturesEditor(
        partLabel: _t('Dock Divider (dock.divider)', '分隔线 (dock.divider)'),
        gestures: settings.effectiveDividerGestures(),
        onChanged: (next) => _controller.setDividerGestures(
          next == DockSettings.defaultDividerGestures ? null : next,
        ),
      ),
      KitPartGesturesEditor(
        partLabel: _t('Dock Background (dock.plate)', '空白区域 (dock.plate)'),
        gestures: settings.effectivePlateGesturesForChrome(
          KitStyle.of(context).chrome,
        ),
        onChanged: (next) {
          final chrome = KitStyle.of(context).chrome;
          final isDefault =
              next ==
              (chrome.dockPlateMacGestures
                  ? KitPartGestures.empty
                  : DockSettings.defaultDividerGestures);
          _controller.setPlateGestures(isDefault ? null : next);
        },
      ),
      ..._behaviorPreviewAndTouchSections(context, settings),
    ];
  }
}
