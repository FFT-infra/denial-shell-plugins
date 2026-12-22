part of 'dock_settings_panel.dart';

extension _DockStylePage on _DockSettingsPanelState {
  List<Widget> _stylePage(BuildContext context, DockSettings settings) {
    final theme = context.shellTheme;
    final activeStyle = KitStyle.of(context);
    final look = dockLookNow(settings);
    final fit = dockMetricsNow(settings, look.shape);
    final effectiveIconMode = dockIconModeNow(settings);
    final floating = look.shape == DockShape.floating;
    final radiusLive = floating || look.defloatOnTouch;
    final followLabel = kitTr(context, 'Follow Look');

    String px(double v) => '${v.round()} px';
    String percent(double v) => '${(v * 100).round()}%';

    /// Whether a dock look key differs from the shared Shell Look, whether
    /// set for every look or only for the active one.
    bool lookOverridden(String key) =>
        settings.look.containsKey(key) ||
        (settings.lookByStyle[activeStyle.id]?.containsKey(key) ?? false);

    /// Any of [keys] overridden; drives whether a group header offers Reset
    /// and lights its modified dot.
    bool anyOverridden(Iterable<String> keys) => keys.any(lookOverridden);

    Widget lookSlider({
      required String label,
      required String keyName,
      required double value,
      required double min,
      required double max,
      required double step,
      required String Function(double v) text,
      String? note,
      bool enabled = true,
    }) {
      final overridden =
          settings.look.containsKey(keyName) ||
          (settings.lookByStyle[activeStyle.id]?.containsKey(keyName) ?? false);
      return KitSettingsSlider(
        label: label,
        note: note,
        value: value,
        min: min,
        max: max,
        step: step,
        text: text,
        enabled: enabled,
        commitOnRelease: true,
        resetLabel: followLabel,
        onReset: overridden ? () => _controller.setLook(keyName, null) : null,
        onChanged: (next) => _controller.setLook(keyName, next),
      );
    }

    return <Widget>[
      KitSettingsSection(
        title: _t('Shell Look', '外壳外观'),
        children: <Widget>[
          KitSettingsActionRow(
            icon: Icons.auto_awesome_outlined,
            label: _t('Active look', '当前外壳外观'),
            note: _t(
              'Dock colours, corners and blur follow the shared Shell Look unless overridden below.',
              '程序坞的配色、圆角与模糊默认跟随外壳外观，下方仅需按需微调。',
            ),
            trailingText: activeStyle.custom
                ? activeStyle.label
                : kitTr(context, activeStyle.label),
            onTap: () => openKitSettingsPage(
              'appearance',
              tab: 'material',
            ),
          ),
        ],
      ),
      KitSettingsAnchor(
        anchorId: 'dock.style',
        child: KitSettingsSection(
          title: _t('Shape & Backplate', '底板形状与材质'),
        resetLabel: anyOverridden(const <String>[
              DockLook.blurKey,
              DockLook.opacityKey,
              DockLook.tintKey,
              DockLook.tintShadeKey,
              DockLook.borderKey,
              DockLook.borderWidthKey,
              DockLook.shadowKey,
              DockLook.paddingKey,
              DockLook.gapKey,
              DockLook.edgeMarginKey,
            ])
            ? followLabel
            : null,
        onReset: anyOverridden(const <String>[
              DockLook.blurKey,
              DockLook.opacityKey,
              DockLook.tintKey,
              DockLook.tintShadeKey,
              DockLook.borderKey,
              DockLook.borderWidthKey,
              DockLook.shadowKey,
              DockLook.paddingKey,
              DockLook.gapKey,
              DockLook.edgeMarginKey,
            ]) ||
                settings.cornerRadiusOverride != null ||
                settings.floatingMarginOverride != null
            ? () {
                _controller.resetLook();
                kitGlassSurfaces.clearTier(KitTier.dock);
              }
            : null,
        note: _t(
          'Unmodified sliders follow the active look. Blur is visible while Denial system transparency is on.',
          '未改动的项自动跟随当前外壳外观；模糊效果仅在系统开启透明效果时可见。',
        ),
        children: <Widget>[
          KitSettingsSegmentedRow<DockShape>(
            label: _t('Shape', '底板形状'),
            expanded: true,
            value: look.shape,
            options: <KitSegmentOption<DockShape>>[
              KitSegmentOption<DockShape>(
                value: DockShape.floating,
                label: _t('Floating', '悬浮胶囊'),
                icon: Icons.crop_7_5,
              ),
              KitSegmentOption<DockShape>(
                value: DockShape.bar,
                label: _t('Edge bar', '贴边通栏'),
                icon: Icons.horizontal_rule,
              ),
            ],
            onChanged: (v) => _controller.setLook(DockLook.shapeKey, v.name),
          ),
          KitSettingsToggle(
            label: _t('Snap flush when a window touches', '触窗贴边变形'),
            note: _t(
              'Floats with rounded corners on the desktop and flattens into an edge bar when a window touches it.',
              '桌面空闲时以悬浮圆角显示，有窗口贴近边缘时自动平铺贴边。',
            ),
            value: look.defloatOnTouch,
            onChanged: (v) =>
                _controller.setLook(DockLook.defloatOnTouchKey, v),
          ),
          KitSettingsToggle(
            label: _t(
              'Show window titles on an edge bar',
              '通栏上显示窗口标题',
            ),
            note: look.shape == DockShape.bar
                ? null
                : _t(
                    'Switch Shape to Edge bar first.',
                    '将底板形状切换为「贴边通栏」后可用。',
                  ),
            enabled: look.shape == DockShape.bar,
            value: fit.taskTitles,
            onChanged: (v) =>
                _controller.setLook(DockMetrics.taskTitlesKey, v),
          ),
          KitSettingsPair(
            first: lookSlider(
              label: _t('Blur', '模糊强度'),
              keyName: DockLook.blurKey,
              value: look.blur,
              min: DockLook.minBlur,
              max: DockLook.maxBlur,
              step: DockLook.blurStep,
              text: percent,
            ),
            second: lookSlider(
              label: _t('Opacity', '不透明度'),
              keyName: DockLook.opacityKey,
              value: look.opacity ?? theme.effectivePanelOpacity,
              min: DockLook.minOpacity,
              max: DockLook.maxOpacity,
              step: DockLook.opacityStep,
              text: (v) =>
                  look.opacity == null ? _t('System', '跟随系统') : percent(v),
            ),
          ),
          KitSettingsSegmentedRow<DockTint>(
            label: _t('Tint', '底板着色'),
            value: look.tint,
            options: <KitSegmentOption<DockTint>>[
              KitSegmentOption<DockTint>(
                value: DockTint.theme,
                label: _t('Theme', '跟随主题'),
              ),
              KitSegmentOption<DockTint>(
                value: DockTint.accent,
                label: _t('Accent', '壁纸强调色'),
              ),
              KitSegmentOption<DockTint>(
                value: DockTint.custom,
                label: _t('Custom', '自定深浅'),
              ),
            ],
            onChanged: (v) => _controller.setLook(DockLook.tintKey, v.name),
          ),
          if (look.tint == DockTint.custom)
            lookSlider(
              label: _t('Shade', '自定深浅'),
              keyName: DockLook.tintShadeKey,
              value: look.tintShade,
              min: DockLook.minShade,
              max: DockLook.maxShade,
              step: DockLook.shadeStep,
              text: percent,
            ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: _t('Corner radius', '圆角半径'),
              note: radiusLive
                  ? null
                  : _t('Floating or snap-flush only.', '仅悬浮或触窗变形可用。'),
              value: settings.cornerRadiusOverride ?? look.radius,
              min: DockSettings.minOverrideRadius,
              max: DockSettings.maxOverrideRadius,
              step: DockLook.radiusStep,
              text: px,
              enabled: radiusLive,
              commitOnRelease: true,
              resetLabel: followLabel,
              onReset: settings.cornerRadiusOverride != null
                  ? () => _controller.setCornerRadiusOverride(null)
                  : null,
              onChanged: (v) => _controller.setCornerRadiusOverride(v),
            ),
            second: lookSlider(
              label: _t('Shadow', '阴影强度'),
              keyName: DockLook.shadowKey,
              value: look.shadow,
              min: DockLook.minShadow,
              max: DockLook.maxShadow,
              step: DockLook.shadowStep,
              text: (v) => v == 0 ? _t('Off', '关闭') : percent(v),
            ),
          ),
          KitSettingsToggle(
            label: _t('Border', '底板描边'),
            value: look.border,
            onChanged: (v) => _controller.setLook(DockLook.borderKey, v),
          ),
          if (look.border)
            lookSlider(
              label: _t('Border width', '描边粗细'),
              keyName: DockLook.borderWidthKey,
              value: look.borderWidth,
              min: DockLook.minBorderWidth,
              max: DockLook.maxBorderWidth,
              step: DockLook.borderWidthStep,
              text: (v) => '${v.toStringAsFixed(1)} px',
            ),
          KitSettingsPair(
            first: lookSlider(
              label: _t('Padding', '底板内边距'),
              keyName: DockLook.paddingKey,
              value: look.padding,
              min: DockLook.minPadding,
              max: DockLook.maxPadding,
              step: DockLook.paddingStep,
              text: px,
            ),
            second: lookSlider(
              label: _t('Icon spacing', '图标间距'),
              keyName: DockLook.gapKey,
              value: look.gap,
              min: DockLook.minGap,
              max: DockLook.maxGap,
              step: DockLook.gapStep,
              text: px,
            ),
          ),
          KitSettingsSlider(
            label: _t('Distance from screen edge', '离屏幕边缘距离'),
            note: radiusLive
                ? _t(
                    'Sets floating distance from the screen edge; reset to follow the active Look.',
                    '调整程序坞离屏幕边缘的距离，还原即跟随当前外壳外观。',
                  )
                : _t(
                    'Baseline inset used when Dock is flush against the screen edge.',
                    '贴边通栏模式下的边缘基准留距。',
                  ),
            value: radiusLive
                ? (settings.floatingMarginOverride ?? look.edgeMargin)
                : settings.baseInset,
            min: radiusLive
                ? DockSettings.minOverrideMargin
                : DockSettings.minBaseInset,
            max: radiusLive
                ? DockSettings.maxOverrideMargin
                : DockSettings.maxBaseInset,
            step: radiusLive
                ? DockLook.edgeMarginStep
                : DockSettings.baseInsetStep,
            text: px,
            commitOnRelease: true,
            resetLabel: followLabel,
            onReset: (radiusLive && settings.floatingMarginOverride != null) ||
                    (!radiusLive &&
                        settings.baseInset != DockSettings.defaultBaseInset)
                ? () {
                    if (radiusLive) {
                      _controller.setFloatingMarginOverride(null);
                    } else {
                      _controller.setBaseInset(DockSettings.defaultBaseInset);
                    }
                  }
                : null,
            onChanged: (v) {
              if (radiusLive) {
                _controller.setFloatingMarginOverride(v);
              } else {
                _controller.setBaseInset(v);
              }
            },
          ),
        ],
      ),
      ),
      KitSettingsSection(
        title: _t('Icons & Magnification', '图标与悬停放大'),
        resetLabel: anyOverridden(const <String>[
          DockMetrics.iconSizeKey,
          DockMetrics.magnifyKey,
          DockMetrics.magnifyAmountKey,
          DockMetrics.highlightKey,
        ])
            ? followLabel
            : null,
        onReset: anyOverridden(const <String>[
          DockMetrics.iconSizeKey,
          DockMetrics.magnifyKey,
          DockMetrics.magnifyAmountKey,
          DockMetrics.highlightKey,
        ])
            ? () => _controller.followLook(const [
                DockMetrics.iconSizeKey,
                DockMetrics.magnifyKey,
                DockMetrics.magnifyAmountKey,
                DockMetrics.highlightKey,
              ])
            : null,
        children: <Widget>[
          KitSettingsSlider(
            label: _t('Icon size', '图标大小'),
            value: fit.iconSize,
            min: DockSettings.minIconSize,
            max: DockSettings.maxIconSize,
            step: DockSettings.iconSizeStep,
            commitOnRelease: true,
            text: px,
            resetLabel: followLabel,
            onReset: settings.chosen.contains(DockMetrics.iconSizeKey)
                ? () => _controller.followLook(const [DockMetrics.iconSizeKey])
                : null,
            onChanged: (v) => _controller.setIconSize(v),
          ),
          KitSettingsSegmentedRow<DockHoverAnimationStyle>(
            label: _t('Hover animation', '悬停动画效果'),
            expanded: true,
            note: look.shape == DockShape.bar &&
                    settings.hoverAnimationStyle ==
                        DockHoverAnimationStyle.magnify
                ? _t(
                    'An edge bar disables wave magnification; Hop/Pulse or floating capsule remain active.',
                    '贴边通栏不放大图标；可切换跳动/呼吸效果或在悬浮胶囊下启用放大。',
                  )
                : null,
            value: settings.hoverAnimationStyle,
            options: <KitSegmentOption<DockHoverAnimationStyle>>[
              KitSegmentOption<DockHoverAnimationStyle>(
                value: DockHoverAnimationStyle.magnify,
                label: _t('Magnify', '放大'),
              ),
              KitSegmentOption<DockHoverAnimationStyle>(
                value: DockHoverAnimationStyle.hop,
                label: _t('Hop', '跳动'),
              ),
              KitSegmentOption<DockHoverAnimationStyle>(
                value: DockHoverAnimationStyle.pulse,
                label: _t('Pulse', '呼吸'),
              ),
              KitSegmentOption<DockHoverAnimationStyle>(
                value: DockHoverAnimationStyle.none,
                label: _t('None', '无'),
              ),
            ],
            onChanged: (v) => _controller.setHoverAnimationStyle(v),
          ),
          KitSettingsToggle(
            label: _t('Highlight hovered icon cell', '悬停时高亮图标底色'),
            value: fit.highlight,
            onChanged: (v) =>
                _controller.setLook(DockMetrics.highlightKey, v),
          ),
          if (kitSettingsBlueprint.isSectionVisible(
            'dock',
            'waveMagnification',
          )) ...<Widget>[
          KitSettingsPair(
            first: KitSettingsSlider(
              label: _t('Magnification amount', '放大程度'),
              note: settings.hoverAnimationStyle ==
                          DockHoverAnimationStyle.magnify &&
                      fit.magnify
                  ? null
                  : _t('Magnify animation on floating Dock only.', '需选择「放大」动画。'),
              value: fit.magnifyAmount,
              min: DockSettings.minMagnificationAmount,
              max: DockSettings.maxMagnificationAmount,
              step: DockSettings.magnificationAmountStep,
              commitOnRelease: true,
              text: (v) => v == 0 ? _t('Off', '关闭') : percent(v),
              enabled: settings.hoverAnimationStyle ==
                      DockHoverAnimationStyle.magnify &&
                  fit.magnify,
              resetLabel: followLabel,
              onReset: settings.chosen.contains(DockMetrics.magnifyAmountKey)
                  ? () => _controller.followLook(const [
                      DockMetrics.magnifyAmountKey,
                    ])
                  : null,
              onChanged: (v) => _controller.setMagnificationAmount(v),
            ),
            second: KitSettingsSlider(
              label: _t('Magnification radius', '放大波及半径'),
              note: settings.hoverAnimationStyle ==
                          DockHoverAnimationStyle.magnify &&
                      fit.magnify
                  ? null
                  : _t('Magnify mode only.', '开启图标放大后可调。'),
              value: settings.magnificationRadius,
              min: DockSettings.minMagnificationRadius,
              max: DockSettings.maxMagnificationRadius,
              step: DockSettings.magnificationRadiusStep,
              commitOnRelease: true,
              text: px,
              enabled: settings.hoverAnimationStyle ==
                      DockHoverAnimationStyle.magnify &&
                  fit.magnify,
              onReset: settings.magnificationRadius !=
                      DockSettings.defaultMagnificationRadius
                  ? () => _controller.setMagnificationRadius(
                      DockSettings.defaultMagnificationRadius,
                    )
                  : null,
              onChanged: (v) => _controller.setMagnificationRadius(v),
            ),
          ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: _t('Max magnification scale', '最大放大倍率'),
              value: settings.maxScale,
              min: DockSettings.minMaxScale,
              max: DockSettings.maxMaxScale,
              step: DockSettings.maxScaleStep,
              commitOnRelease: true,
              text: (v) => '${v.toStringAsFixed(1)}×',
              enabled: settings.hoverAnimationStyle ==
                      DockHoverAnimationStyle.magnify &&
                  fit.magnify,
              onReset: settings.maxScale != DockSettings.defaultMaxScale
                  ? () => _controller.setMaxScale(DockSettings.defaultMaxScale)
                  : null,
              onChanged: (v) => _controller.setMaxScale(v),
            ),
            second: KitSettingsSlider(
              label: _t('Hover lift ratio', '悬停上浮比例'),
              value: settings.liftRatio,
              min: DockSettings.minLiftRatio,
              max: DockSettings.maxLiftRatio,
              step: DockSettings.liftRatioStep,
              commitOnRelease: true,
              text: percent,
              enabled: settings.hoverAnimationStyle ==
                      DockHoverAnimationStyle.magnify &&
                  fit.magnify,
              onReset: settings.liftRatio != DockSettings.defaultLiftRatio
                  ? () =>
                        _controller.setLiftRatio(DockSettings.defaultLiftRatio)
                  : null,
              onChanged: (v) => _controller.setLiftRatio(v),
            ),
          ),
          ],
          KitSettingsSegmentedRow<DockAppearance>(
            label: _t('Icon frame style', '图标外框风格'),
            note: _t(
              'Choose macOS squircle framing or Denial native silhouette framing for app icons.',
              '切换 macOS 圆角方框或 Denial 原生图标轮廓风格。',
            ),
            value: settings.appearance,
            options: const <KitSegmentOption<DockAppearance>>[
              KitSegmentOption<DockAppearance>(
                value: DockAppearance.macos,
                label: 'macOS',
              ),
              KitSegmentOption<DockAppearance>(
                value: DockAppearance.denial,
                label: 'Denial',
              ),
            ],
            onChanged: (v) => _controller.setAppearance(v),
          ),
          KitSettingsSegmentedRow<DockIconMode>(
            label: _t('Icon color mode', '图标色彩模式'),
            note: settings.iconMode == DockIconMode.color &&
                    effectiveIconMode != DockIconMode.color
                ? _t(
                    'Currently tinted by the active Shell Look.',
                    '当前由外壳外观接管着色效果。',
                  )
                : null,
            value: effectiveIconMode,
            options: <KitSegmentOption<DockIconMode>>[
              KitSegmentOption<DockIconMode>(
                value: DockIconMode.color,
                label: _t('Color', '彩色'),
              ),
              KitSegmentOption<DockIconMode>(
                value: DockIconMode.grayscale,
                label: _t('Grayscale', '灰度'),
              ),
              KitSegmentOption<DockIconMode>(
                value: DockIconMode.tinted,
                label: _t('Tinted', '着色'),
              ),
              KitSegmentOption<DockIconMode>(
                value: DockIconMode.glass,
                label: _t('Glass', '玻璃'),
              ),
            ],
            onChanged: (v) => _controller.setIconMode(v),
          ),
          if (effectiveIconMode != DockIconMode.color)
            KitSettingsSlider(
              label: effectiveIconMode == DockIconMode.glass
                  ? _t('Glass opacity', '玻璃不透明度')
                  : _t('Icon strength', '着色强度'),
              value: settings.iconOpacity,
              min: DockSettings.minIconOpacity,
              max: 1.0,
              step: DockSettings.iconOpacityStep,
              commitOnRelease: true,
              text: percent,
              onChanged: (v) => _controller.setIconOpacity(v),
            ),
          if (effectiveIconMode == DockIconMode.tinted)
            KitSettingsRow(
              label: _t('Tint color', '着色颜色'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  KitSettingsChip(
                    label: _t('Accent', '强调色'),
                    selected: settings.tintColor == null,
                    swatches: <Color>[activeStyle.accent(theme)],
                    onTap: () => _controller.setTintColor(null),
                  ),
                  const SizedBox(width: 8),
                  for (final hex in _DockSettingsPanelState._tintPalette)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: KitSettingsSwatch(
                        color: Color(0xff000000 | (kitParseRgb(hex) ?? 0x0a84ff)),
                        selected: settings.tintColor == hex,
                        onTap: () => _controller.setTintColor(hex),
                      ),
                    ),
                ],
              ),
            ),
          KitSettingsSegmentedRow<DockLaunchFeedback>(
            label: _t('While an app starts', '应用启动动效'),
            value: settings.launchFeedback,
            options: <KitSegmentOption<DockLaunchFeedback>>[
              KitSegmentOption<DockLaunchFeedback>(
                value: DockLaunchFeedback.hop,
                label: _t('Hop', '跳动'),
              ),
              KitSegmentOption<DockLaunchFeedback>(
                value: DockLaunchFeedback.pulse,
                label: _t('Pulse', '呼吸'),
              ),
              KitSegmentOption<DockLaunchFeedback>(
                value: DockLaunchFeedback.none,
                label: _t('None', '无'),
              ),
            ],
            onChanged: (v) => _controller.setLaunchFeedback(v),
          ),
        ],
      ),
      KitSettingsSection(
        title: _t('Running Markers & Badges', '运行标记与状态角标'),
        resetLabel: settings.chosen.contains(DockMetrics.indicatorKey)
            ? followLabel
            : null,
        onReset: settings.chosen.contains(DockMetrics.indicatorKey)
            ? () => _controller.followLook(const [DockMetrics.indicatorKey])
            : null,
        note: _t(
          'Progress bars and attention bounce use Unity LauncherEntry signals; the sound indicator checks the audio mixer.',
          '进度条与提醒跳动来自应用发布的 LauncherEntry 信号；发声标记定时查询混音器。',
        ),
        children: <Widget>[
          KitSettingsSegmentedRow<DockIndicatorStyle>(
            label: _t('Running marker', '运行标记样式'),
            expanded: true,
            value: fit.indicator,
            options: <KitSegmentOption<DockIndicatorStyle>>[
              KitSegmentOption<DockIndicatorStyle>(
                value: DockIndicatorStyle.dot,
                label: _t('Dots', '圆点'),
              ),
              KitSegmentOption<DockIndicatorStyle>(
                value: DockIndicatorStyle.line,
                label: _t('Line', '横条'),
              ),
              KitSegmentOption<DockIndicatorStyle>(
                value: DockIndicatorStyle.pill,
                label: _t('Pill', '胶囊'),
              ),
              KitSegmentOption<DockIndicatorStyle>(
                value: DockIndicatorStyle.dashes,
                label: _t('Dashes', '短线'),
              ),
              KitSegmentOption<DockIndicatorStyle>(
                value: DockIndicatorStyle.segments,
                label: _t('Segments', '分段'),
              ),
              KitSegmentOption<DockIndicatorStyle>(
                value: DockIndicatorStyle.none,
                label: _t('None', '无'),
              ),
            ],
            onChanged: (v) => _controller.setIndicatorStyle(v),
          ),
          if (fit.indicator == DockIndicatorStyle.dot)
            KitSettingsToggle(
              label: _t('Multiple dots per window', '按窗口数显示多个圆点'),
              note: _t(
                'Off by default for a single macOS running dot; turn on to show up to 3 dots by window count.',
                '默认关闭，保持原生 macOS 单圆点；开启后按打开窗口数显示 1 至 3 颗圆点。',
              ),
              value: settings.multiWindowDots,
              onChanged: (v) => _controller.setMultiWindowDots(v),
            ),
          KitSettingsSegmentedRow<DockMarkerColor>(
            label: _t('Marker color', '标记颜色'),
            value: look.markerColor,
            options: <KitSegmentOption<DockMarkerColor>>[
              KitSegmentOption<DockMarkerColor>(
                value: DockMarkerColor.auto,
                label: _t('Auto', '自动'),
              ),
              KitSegmentOption<DockMarkerColor>(
                value: DockMarkerColor.accent,
                label: _t('Accent', '强调色'),
              ),
              KitSegmentOption<DockMarkerColor>(
                value: DockMarkerColor.ink,
                label: _t('Ink', '文字色'),
              ),
            ],
            onChanged: (v) =>
                _controller.setLook(DockLook.markerColorKey, v.name),
          ),
          KitSettingsSegmentedRow<DockIndicatorPosition>(
            label: _t('Indicator position', '运行标记位置'),
            value: settings.indicatorPosition,
            options: <KitSegmentOption<DockIndicatorPosition>>[
              KitSegmentOption<DockIndicatorPosition>(
                value: DockIndicatorPosition.edge,
                label: _t('Screen edge', '贴近屏幕边'),
              ),
              KitSegmentOption<DockIndicatorPosition>(
                value: DockIndicatorPosition.underIcon,
                label: _t('Under icon', '紧贴图标'),
              ),
              KitSegmentOption<DockIndicatorPosition>(
                value: DockIndicatorPosition.opposite,
                label: _t('Opposite side', '图标对侧'),
              ),
            ],
            onChanged: (v) => _controller.setIndicatorPosition(v),
          ),
          KitSettingsSlider(
            label: _t('Indicator scale', '运行标记大小'),
            value: settings.indicatorSize,
            min: DockSettings.minIndicatorSize,
            max: DockSettings.maxIndicatorSize,
            step: DockSettings.indicatorSizeStep,
            commitOnRelease: true,
            text: percent,
            onReset: settings.indicatorSize != DockSettings.defaultIndicatorSize
                ? () => _controller.setIndicatorSize(
                    DockSettings.defaultIndicatorSize,
                  )
                : null,
            onChanged: (v) => _controller.setIndicatorSize(v),
          ),
          KitSettingsToggle(
            label: _t(
              'Highlight focused application marker',
              '突出显示当前焦点应用标记',
            ),
            value: settings.distinctFocusedIndicator,
            onChanged: (v) =>
                _controller.setDistinctFocusedIndicator(distinct: v),
          ),
          KitSettingsToggle(
            label: _t(
              'Fade pinned apps that are not running',
              '淡出未运行的固定应用',
            ),
            value: settings.dimInactivePinned,
            onChanged: (v) => _controller.setDimInactivePinned(dim: v),
          ),
          KitSettingsToggle(
            label: _t('Show notification badges', '显示通知角标'),
            value: settings.showBadges,
            onChanged: (v) => _controller.setShowBadges(show: v),
          ),
          KitSettingsToggle(
            label: _t('Show progress on icons', '在图标上显示进度条'),
            value: settings.showProgress,
            onChanged: (v) => _controller.setShowProgress(show: v),
          ),
          KitSettingsToggle(
            label: _t('Urgent application cue', '应用请求注意时提醒'),
            value: settings.showAttention,
            onChanged: (v) => _controller.setShowAttention(show: v),
          ),
          KitSettingsSegmentedRow<DockAttentionStyle>(
            label: _t('Attention cue style', '注意提醒效果'),
            enabled: settings.showAttention,
            value: settings.attentionStyle,
            options: <KitSegmentOption<DockAttentionStyle>>[
              KitSegmentOption<DockAttentionStyle>(
                value: DockAttentionStyle.bounce,
                label: _t('Bounce', '跳动'),
              ),
              KitSegmentOption<DockAttentionStyle>(
                value: DockAttentionStyle.glow,
                label: _t('Glow', '呼吸光环'),
              ),
              KitSegmentOption<DockAttentionStyle>(
                value: DockAttentionStyle.badge,
                label: _t('Badge', '角标提示'),
              ),
              KitSegmentOption<DockAttentionStyle>(
                value: DockAttentionStyle.none,
                label: _t('None', '无'),
              ),
            ],
            onChanged: (v) => _controller.setAttentionStyle(v),
          ),
          KitSettingsToggle(
            label: _t('Mark apps playing audio', '正在发声的应用显示喇叭'),
            value: settings.showAudioIndicator,
            onChanged: (v) => _controller.setShowAudioIndicator(show: v),
          ),
        ],
      ),
    ];
  }

  (String, IconData) _dockPartLabel(String id) => switch (id) {
    DockPart.launcher => (_t('Launcher', '启动台'), Icons.apps_rounded),
    DockPart.stacks => (
      _t('Folders & files', '文件夹与文件'),
      Icons.folder_outlined,
    ),
    DockPart.trash => (_t('Trash', '废纸篓'), Icons.delete_outline_rounded),
    DockPart.divider => (_t('Divider', '分隔线'), Icons.vertical_align_center),
    DockPart.spacer => (_t('Spacer', '留白'), Icons.space_bar_rounded),
    _ => (
      kitTr(context, kitParts[id]?.label ?? id),
      Icons.extension_outlined,
    ),
  };

}
