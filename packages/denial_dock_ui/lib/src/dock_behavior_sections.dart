part of 'dock_settings_panel.dart';

extension _DockBehaviorSections on _DockSettingsPanelState {
  List<Widget> _behaviorPreviewAndTouchSections(
    BuildContext context,
    DockSettings settings,
  ) {
    return <Widget>[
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
          KitSettingsToggle(
            label: kitTr(context, 'Action feedback toasts'),
            note: kitTr(
              context,
              'Show floating toasts when unpinning apps or dropping files on the Dock',
            ),
            value: settings.showActionToasts,
            onReset: settings.showActionToasts
                ? () => _controller.setShowActionToasts(show: false)
                : null,
            onChanged: (v) => _controller.setShowActionToasts(show: v),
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
          value: DockModifierClickAction.showInFiles,
          label: _t('Show in Files', '显示位置'),
        ),
        KitSegmentOption<DockModifierClickAction>(
          value: DockModifierClickAction.hideOthers,
          label: _t('Hide others', '隐藏其他'),
        ),
        KitSegmentOption<DockModifierClickAction>(
          value: DockModifierClickAction.none,
          label: _t('Normal', '常规'),
        ),
      ];

}
