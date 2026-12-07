part of 'bar_settings_panel.dart';

extension _BarItemsSettingsPage on _BarSettingsPanelState {
  static Map<String, (String, IconData)> get _statusItems =>
      _BarSettingsPanelState._statusItems;

  static bool _shown(BarSettings s, String id) => switch (id) {
    'tray' => s.showTray,
    'wifi' => s.showWifi,
    'bluetooth' => s.showBluetooth,
    'volume' => s.showVolume,
    'battery' => s.showBattery,
    'keyboard' => s.showKeyboard,
    'search' => s.showSearch,
    'clipboard' => s.showClipboard,
    'notifications' => s.showNotifications,
    'controlcenter' => s.showControlCenter,
    _ => s.showSettingsButton,
  };

  static BarSettings _show(BarSettings s, String id, bool v) => switch (id) {
    'tray' => s.copyWith(showTray: v),
    'wifi' => s.copyWith(showWifi: v),
    'bluetooth' => s.copyWith(showBluetooth: v),
    'volume' => s.copyWith(showVolume: v),
    'battery' => s.copyWith(showBattery: v),
    'keyboard' => s.copyWith(showKeyboard: v),
    'search' => s.copyWith(showSearch: v),
    'clipboard' => s.copyWith(showClipboard: v),
    'notifications' => s.copyWith(showNotifications: v),
    'controlcenter' => s.copyWith(showControlCenter: v),
    _ => s.copyWith(showSettingsButton: v),
  };

  static const List<(String, String, IconData)> _collapsibleStatusCatalog =
      <(String, String, IconData)>[
        ('status.wifi', 'Wi-Fi', BarIcons.wifi),
        ('status.bluetooth', 'Bluetooth', BarIcons.bluetooth),
        ('status.battery', 'Battery', BarIcons.batteryFull),
        ('status.volume', 'Sound', BarIcons.speaker3Fill),
        ('status.caffeine', 'Caffeine', Icons.coffee_rounded),
        ('status.clipboard', 'Clipboard History', BarIcons.clipboard),
        ('status.vitals', 'System Vitals', BarIcons.cpu),
        ('status.media', 'Now Playing', BarIcons.playFill),
        ('status.mic', 'Microphone', Icons.mic_rounded),
        ('status.keyboard', 'Keyboard layout', BarIcons.globe),
        ('status.bell', 'Notifications', BarIcons.bellFill),
        ('status.privacy', 'Privacy', BarIcons.eyeSlash),
      ];

  List<Widget> _itemsAndClock(BuildContext context, BarSettings s, _Save save) {
    final services = widget.services;
    final trayIds = services == null
        ? const <String>[]
        : ref.watch(services.trayItemIds);
    trayNames.resolve(trayIds);

    final order = <String>[
      ...<String>{...s.statusOrder, ..._statusItems.keys},
    ].where(_statusItems.containsKey).toList();
    final foldingActive =
        s.collapseItems ||
        s.trayHidden.isNotEmpty ||
        s.trayAlwaysHidden.isNotEmpty ||
        s.trayAutoHideByFreq ||
        s.trayCollapseBuiltinStatus;
    final trayCollapseModified =
        s.collapseItems ||
        s.trayFold != BarTrayFold.inline ||
        s.collapseAutoSeconds != 15 ||
        s.trayAutoHideByFreq ||
        s.trayAutoHideThreshold != 3 ||
        s.trayShowDivider ||
        s.trayHighlightHidden ||
        s.trayInlineHoverExpand ||
        !s.trayExpandOnScroll ||
        !s.trayAutoRehideOnOutsideClick ||
        s.trayCollapseBuiltinStatus ||
        !s.trayEnableAlwaysHidden ||
        s.trayDragModifier != BarTrayDragModifier.alt ||
        !s.trayShowAllOnDrag ||
        !s.trayModClickAlwaysHidden ||
        !s.trayDoubleClickAlwaysHidden ||
        s.trayHoverDelayMs != 150 ||
        s.trayDividerStyle != BarTrayDividerStyle.chevron ||
        s.trayRehideStrategy != BarTrayRehideStrategy.smart ||
        s.trayTempShowSeconds != 8 ||
        s.trayFloatingLocation != BarTrayFloatingLocation.dynamic ||
        s.trayItemSpacingOffset != 0 ||
        s.trayHideAppMenusWhenCrowded ||
        s.traySurfaceAttentionItems;
    const vitalsCatalog = <(String, String)>[
      ('cpu', 'CPU'),
      ('ram', 'Memory'),
      ('gpu', 'GPU'),
      ('temp', 'Temperature'),
      ('net', 'Network'),
    ];
    return <Widget>[
      KitSettingsAnchor(
        anchorId: 'bar.tray_studio',
        child: SettingsTrayStudioCard(
          settings: s,
          services: services,
          trayIds: trayIds,
          onSave: save,
        ),
      ),
      KitSettingsSection(
        title: context.tr('Left side'),
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('System menu'),
            value: s.hasPart(BarPart.system),
            onChanged: (v) => save((s) => s.withPart(BarPart.system, v)),
          ),
          KitSettingsToggle(
            label: context.tr('Application name'),
            value: s.hasPart(BarPart.app),
            onChanged: (v) => save((s) => s.withPart(BarPart.app, v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show app icon beside application name'),
            value: s.barShowAppIcon,
            enabled: s.hasPart(BarPart.app),
            onReset: s.barShowAppIcon
                ? () => save((s) => s.copyWith(barShowAppIcon: false))
                : null,
            onChanged: (v) => save((s) => s.copyWith(barShowAppIcon: v)),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('System Menu'),
        note: context.tr(
          'Optional shortcut rows inside the top-left System Menu.',
        ),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('System Menu icon'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    if (s.systemMenuIcon != 'auto' ||
                        s.systemMenuIconPath.isNotEmpty)
                      Pressable(
                        onTap: () => save(
                          (s) => s.copyWith(
                            systemMenuIcon: 'auto',
                            systemMenuIconPath: '',
                          ),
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
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final item in systemMenuIconCatalog)
                      _SystemIconChoiceChip(
                        meta: item,
                        selected:
                            s.systemMenuIconPath.isEmpty &&
                            s.systemMenuIcon == item.id,
                        colorful: s.systemMenuIconColorful,
                        onTap: () => save(
                          (s) => s.copyWith(
                            systemMenuIcon: item.id,
                            systemMenuIconPath: '',
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          _AboutImagePickerRow(
            label: context.tr('Custom system menu icon'),
            hint: context.tr(
              'Optional PNG/JPEG/WebP path (overrides built-in icon)',
            ),
            path: s.systemMenuIconPath,
            onChanged: (path) =>
                save((s) => s.copyWith(systemMenuIconPath: path)),
          ),
          KitSettingsToggle(
            label: context.tr('Colorful system menu icon'),
            note: context.tr(
              'Use brand or multi-color styling instead of matching the bar text color.',
            ),
            value: s.systemMenuIconColorful,
            onReset: s.systemMenuIconColorful
                ? () => save((s) => s.copyWith(systemMenuIconColorful: false))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(systemMenuIconColorful: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show Shell Settings…'),
            value: s.systemMenuShowShellSettings,
            onReset: !s.systemMenuShowShellSettings
                ? () => save(
                    (s) => s.copyWith(systemMenuShowShellSettings: true),
                  )
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(systemMenuShowShellSettings: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show Change Wallpaper…'),
            value: s.systemMenuShowWallpaper,
            onReset: s.systemMenuShowWallpaper
                ? () => save((s) => s.copyWith(systemMenuShowWallpaper: false))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(systemMenuShowWallpaper: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show Caffeine'),
            value: s.systemMenuShowCaffeine,
            onReset: s.systemMenuShowCaffeine
                ? () => save((s) => s.copyWith(systemMenuShowCaffeine: false))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(systemMenuShowCaffeine: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show Shortcuts Cheat Sheet'),
            value: s.systemMenuShowShortcuts,
            onReset: s.systemMenuShowShortcuts
                ? () => save((s) => s.copyWith(systemMenuShowShortcuts: false))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(systemMenuShowShortcuts: v)),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('About This System'),
        note: context.tr(
          'Use a photo of your hardware or a custom illustration, and choose which Fastfetch fields appear.',
        ),
        children: <Widget>[
          _AboutImagePickerRow(
            path: s.aboutImagePath,
            onChanged: (path) => save((s) => s.copyWith(aboutImagePath: path)),
          ),
          KitSettingsSegmentedRow<String>(
            label: context.tr('Image fit'),
            value: s.aboutImageFit,
            onReset: s.aboutImageFit != 'contain'
                ? () => save((s) => s.copyWith(aboutImageFit: 'contain'))
                : null,
            options: <KitSegmentOption<String>>[
              KitSegmentOption<String>(
                value: 'contain',
                label: context.tr('Contain'),
              ),
              KitSegmentOption<String>(
                value: 'cover',
                label: context.tr('Cover'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(aboutImageFit: v)),
          ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: context.tr('Image height'),
              value: s.aboutImageHeight,
              min: BarMetric.aboutImageHeightMin,
              max: BarMetric.aboutImageHeightMax,
              step: 4,
              text: (v) => '${v.round()} px',
              onReset: (s.aboutImageHeight - BarMetric.aboutImageHeight).abs() > 1
                  ? () => save(
                      (s) => s.copyWith(
                        aboutImageHeight: BarMetric.aboutImageHeight,
                      ),
                    )
                  : null,
              onChanged: (v) => save((s) => s.copyWith(aboutImageHeight: v)),
            ),
            second: KitSettingsSlider(
              label: context.tr('Corner radius'),
              value: s.aboutImageRadius,
              min: BarMetric.aboutImageRadiusMin,
              max: BarMetric.aboutImageRadiusMax,
              step: 2,
              text: (v) => '${v.round()} px',
              onReset: (s.aboutImageRadius - BarMetric.aboutImageRadius).abs() > 1
                  ? () => save(
                      (s) => s.copyWith(
                        aboutImageRadius: BarMetric.aboutImageRadius,
                      ),
                    )
                  : null,
              onChanged: (v) => save((s) => s.copyWith(aboutImageRadius: v)),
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
                        context.tr('Displayed fields'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    if (s.aboutFields.join(',') !=
                        defaultAboutFields.join(','))
                      Pressable(
                        onTap: () => save(
                          (s) => s.copyWith(aboutFields: defaultAboutFields),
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
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final (id, label) in const <(String, String)>[
                      ('chip', 'Chip'),
                      ('gpu', 'Graphics'),
                      ('memory', 'Memory'),
                      ('disk', 'Disk'),
                      ('display', 'Display'),
                      ('os', 'OS'),
                      ('kernel', 'Kernel'),
                      ('host', 'Host'),
                      ('uptime', 'Uptime'),
                      ('shell', 'Shell'),
                    ])
                      KitSettingsChip(
                        label: context.tr(label),
                        selected: s.aboutFields.contains(id),
                        onTap: () {
                          final on = s.aboutFields.contains(id);
                          if (on && s.aboutFields.length <= 1) return;
                          final nextSet = s.aboutFields.toSet();
                          if (on) {
                            nextSet.remove(id);
                          } else {
                            nextSet.add(id);
                          }
                          const allOrder = <String>[
                            'chip',
                            'gpu',
                            'memory',
                            'disk',
                            'display',
                            'os',
                            'kernel',
                            'host',
                            'uptime',
                            'shell',
                          ];
                          final ordered = <String>[
                            for (final f in allOrder)
                              if (nextSet.contains(f)) f,
                          ];
                          save((s) => s.copyWith(aboutFields: ordered));
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Window Title & Vitals'),
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('Show app icon in window title'),
            value: s.windowTitleShowIcon,
            onReset: !s.windowTitleShowIcon
                ? () => save((s) => s.copyWith(windowTitleShowIcon: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(windowTitleShowIcon: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Window title max width'),
            value: s.windowTitleMaxWidth,
            min: BarMetric.windowTitleMaxWidthMin,
            max: BarMetric.windowTitleMaxWidthMax,
            step: 10,
            text: (v) => '${v.round()} px',
            onReset: s.windowTitleMaxWidth != BarMetric.windowTitleMaxWidth
                ? () => save(
                    (s) => s.copyWith(
                      windowTitleMaxWidth: BarMetric.windowTitleMaxWidth,
                    ),
                  )
                : null,
            onChanged: (v) => save((s) => s.copyWith(windowTitleMaxWidth: v)),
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
                        context.tr('Vitals metrics'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    if (s.vitalsMetrics.join(',') !=
                        defaultVitalsMetrics.join(','))
                      Pressable(
                        onTap: () => save(
                          (s) => s.copyWith(vitalsMetrics: defaultVitalsMetrics),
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
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final (id, label) in vitalsCatalog)
                      KitSettingsChip(
                        label: context.tr(label),
                        selected: s.vitalsMetrics.contains(id),
                        onTap: () {
                          final on = s.vitalsMetrics.contains(id);
                          if (on && s.vitalsMetrics.length <= 1) return;
                          final nextSet = s.vitalsMetrics.toSet();
                          if (on) {
                            nextSet.remove(id);
                          } else {
                            nextSet.add(id);
                          }
                          final ordered = <String>[
                            for (final item in vitalsCatalog)
                              if (nextSet.contains(item.$1)) item.$1,
                          ];
                          save((s) => s.copyWith(vitalsMetrics: ordered));
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
          KitSettingsToggle(
            label: context.tr('Show icons in vitals pill'),
            value: s.vitalsShowIcons,
            onReset: !s.vitalsShowIcons
                ? () => save((s) => s.copyWith(vitalsShowIcons: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(vitalsShowIcons: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Peek mode for bar widgets'),
            note: context.tr(
              'Show compact icons at rest and smoothly reveal live readouts on hover.',
            ),
            value: s.widgetPeek,
            onReset: s.widgetPeek
                ? () => save((s) => s.copyWith(widgetPeek: false))
                : null,
            onChanged: (v) => save((s) => s.copyWith(widgetPeek: v)),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Right side'),
        note: context.tr(
          'Drag the handle to change the order in the menu bar.',
        ),
        children: <Widget>[
          _OrderList(
            ids: order,
            onReorder: (ids) => save((s) => s.copyWith(statusOrder: ids)),
            rowBuilder: (id) => (
              icon: _statusItems[id]!.$2,
              label: context.tr(_statusItems[id]!.$1),
              value: _shown(s, id),
              onChanged: (v) => save((s) => _show(s, id, v)),
              mode: id == 'volume'
                  ? (s.volumeVisibility == BarStatusVisibility.never
                        ? BarStatusVisibility.always
                        : s.volumeVisibility)
                  : id == 'keyboard'
                  ? (s.keyboardVisibility == BarStatusVisibility.never
                        ? BarStatusVisibility.whenActive
                        : s.keyboardVisibility)
                  : null,
              onModeChanged: id == 'volume'
                  ? (mode) => save((s) => s.withVolumeVisibility(mode))
                  : id == 'keyboard'
                  ? (mode) => save((s) => s.withKeyboardVisibility(mode))
                  : null,
            ),
          ),
          KitSettingsRow(
            label: context.tr('Now Playing'),
            note: context.tr(
              'Applies when the Now Playing part is placed in the menu bar.',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _StatusVisibilityChip(
                  mode: s.mediaVisibility == BarStatusVisibility.never
                      ? BarStatusVisibility.always
                      : s.mediaVisibility,
                  enabled: s.mediaVisibility != BarStatusVisibility.never,
                  onChanged: (mode) => save((s) => s.withMediaVisibility(mode)),
                ),
                const SizedBox(width: 6),
                Transform.scale(
                  scale: 0.88,
                  alignment: Alignment.centerRight,
                  child: KitSwitch(
                    value: s.mediaVisibility != BarStatusVisibility.never,
                    onChanged: (on) => save(
                      (s) => s.withMediaVisibility(
                        on
                            ? BarStatusVisibility.always
                            : BarStatusVisibility.never,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      KitSettingsAnchor(
        anchorId: 'bar.clock',
        child: _buildClockNotificationsSection(context, s, save),
      ),
      ..._buildTrayCollapseSections(
        context,
        s: s,
        save: save,
        services: services,
        trayIds: trayIds,
        foldingActive: foldingActive,
        trayCollapseModified: trayCollapseModified,
      ),
      ..._buildIndicatorsAndGesturesSections(context, s, save),
    ];
  }
}
