part of 'bar_surface.dart';

/// What the bar's parts do when they are pressed: the panels, menus and
/// dialogs they open, and the anchors those hang from. A bar has them, and
/// so has a part drawn on its own in another plugin's host, so both open the
/// same things from wherever they stand.
mixin _BarActions<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  final GlobalKey _systemKey = GlobalKey();
  final GlobalKey _workspacesKey = GlobalKey();
  final GlobalKey _windowTitleKey = GlobalKey();
  final GlobalKey _clockKey = GlobalKey();
  final GlobalKey _caffeineKey = GlobalKey();
  final GlobalKey _vitalsKey = GlobalKey();
  final GlobalKey _wifiKey = GlobalKey();
  final GlobalKey _volumeKey = GlobalKey();
  final GlobalKey _clipboardKey = GlobalKey();
  final GlobalKey _bluetoothKey = GlobalKey();
  final GlobalKey _batteryKey = GlobalKey();
  final GlobalKey _notificationsKey = GlobalKey();
  final GlobalKey _controlCenterKey = GlobalKey();
  final GlobalKey _settingsKey = GlobalKey();
  final GlobalKey _trayKey = GlobalKey();

  ShellServices get _services;
  ShellSurfaceEnvironment get _environment;
  int get _monitorId;

  _ActiveBarApp? _activeBarApp({required bool watch}) =>
      _resolveActiveBarApp(ref, _services, _monitorId, watch: watch);

  /// The screen edge of the host the parts are drawn in.
  PanelEdge get _side;

  /// How far that host reaches in from its edge; panels open beyond it.
  double get _bodyHeight;

  bool get _horizontal => _side.isHorizontal;

  String? get _openPanelId => kitOpenPanel.value;

  void _openPanel(
    String id,
    GlobalKey anchor,
    Widget Function(BuildContext context, VoidCallback close) builder, {
    double width = BarTokens.panelMaxWidth,
    PanelEdge? side,
    bool glass = true,
    bool frameless = false,
    double? gap,
    BarPanelAnchor placement = BarPanelAnchor.dropdown,
    Color? fill,
    double? radius,
    double alignOffset = 0,
    bool? fadeOnly,
    Size? beadOverride,
    bool? cornerOriginOverride,
    Duration? openDuration,
    Duration? closeDuration,
    double settleDrop = 6,
  }) {
    final dockTaskbarFallback =
        kitBarModeInForce == KitBarMode.hidden && kitSceneRect(anchor) == null;
    showBarPanel(
      ref: ref,
      panelId: id,
      anchor: anchor,
      width: width,
      side: side ?? (dockTaskbarFallback ? PanelEdge.bottom : _side),
      glass: glass,
      frameless: frameless,
      gap: gap,
      placement: placement,
      fill: fill,
      radius: radius,
      barHeight: dockTaskbarFallback ? 56.0 : _bodyHeight,
      alignOffset: alignOffset,
      fadeOnly: fadeOnly,
      beadOverride: beadOverride,
      cornerOriginOverride: cornerOriginOverride,
      openDuration: openDuration,
      closeDuration: closeDuration,
      settleDrop: settleDrop,
      builder: builder,
    );
  }

  /// Shows the "Join “SSID”" dialog for a secured network with no saved
  /// profile.
  ///
  /// The reference closes the Wi-Fi list before opening it, because the dialog
  /// is a system modal that has to own the keyboard; the list would otherwise
  /// keep focus. `showKitDialog` puts the card on its own surface for the same
  /// reason.
  void _openWifiJoin(WifiNetwork network) {
    showKitDialog(
      ref: ref,
      width: WifiJoinDialog.width,
      builder: (_, close) => WifiJoinDialog(network: network, onClose: close),
    );
  }

  /// Opens the shell's settings window at one of the bar's pages.
  void _openBarSettings({int page = 0, String? pageId}) => showKitSettings(
    ref: ref,
    page: pageId ??
        barSettingsPageIds[page.clamp(0, barSettingsPageIds.length - 1)],
  );

  void _openSettingsPage([String? page]) {
    ref
        .read(denialBridgeProvider)
        .launchApplication(kitSystemSettingsCommand(page: page));
  }

  void _openAbout() {
    showKitDialog(
      ref: ref,
      width: AboutSystemDialog.width,
      builder: (context, close) => AboutSystemDialog(
        onMoreInfo: () => _openSettingsPage(KitSystemSettingsPages.about),
        onClose: close,
      ),
    );
  }

  void _openForceQuit() {
    showKitDialog(
      ref: ref,
      width: ForceQuitDialog.width,
      builder: (context, close) =>
          ForceQuitDialog(services: _services, onClose: close),
    );
  }

  void _confirmPower(SessionPowerAction action) {
    final (title, label) = switch (action) {
      SessionPowerAction.reboot => (
        'Are you sure you want to restart now?',
        'Restart',
      ),
      SessionPowerAction.logout => (
        'Are you sure you want to log out now?',
        'Log Out',
      ),
      _ => ('Are you sure you want to shut down now?', 'Shut Down'),
    };
    final power = ref.read(sessionPowerProvider.notifier);
    final barSettings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    showKitDialog(
      ref: ref,
      width: ConfirmDialog.width,
      builder: (context, close) => ConfirmDialog(
        mark: SystemMenuGlyph(
          iconId: barSettings.systemMenuIcon,
          ink: context.shellTheme.colors.textPrimary,
          colorful: barSettings.systemMenuIconColorful,
          customImagePath: barSettings.systemMenuIconPath,
          size: 52,
        ),
        title: context.tr(title),
        detail: context.tr('Open windows will be closed.'),
        action: context.tr(label),
        onClose: close,
        onConfirm: () async {
          await power.request(action);
          await power.confirm();
        },
      ),
    );
  }

  void _openSystemMenu() {
    final active = _activeBarApp(watch: false);
    final frontName = active == null
        ? null
        : _TopBarSurfaceState._appNameForId(
            ref.read(_services.applications),
            active.appId,
          );
    showBarMenu(
      ref: ref,
      panelId: 'system',
      anchor: _systemKey,
      vertical: !_horizontal,
      fromRight: _side == PanelEdge.right,
      flushWithoutLeading: true,
      watchEntries: (context, menuRef) => systemMenuEntries(
        context,
        menuRef,
        services: _services,
        frontAppName: frontName,
        onAbout: _openAbout,
        onBarSettings: _openBarSettings,
        onForceQuit: _openForceQuit,
        onForceQuitFront: active == null
            ? null
            : () => closeApplication(ref, active.appId),
        onConfirm: _confirmPower,
        onCaffeine: () => showCaffeinePopover(
          ref: ref,
          anchor: _systemKey,
          side: _side,
          barHeight: _bodyHeight,
          placement: BarPanelAnchor.dropdown,
        ),
        onShortcuts: () => showShortcutsPopover(
          ref: ref,
          anchor: _systemKey,
          side: _side,
          barHeight: _bodyHeight,
          placement: BarPanelAnchor.dropdown,
        ),
      ),
    );
  }

  Widget _controlCenterBody(VoidCallback close) {
    return ControlCenterPanel(
      onClose: close,
      services: _services,
      output: _environment.output,
      onSettings: () => _openSettingsApp(close),
      onSettingsPage: (page) => _openSettingsApp(close, page),
      onJoinNetwork: (network) {
        close();
        _openWifiJoin(network);
      },
      onConfirmPower: _confirmPower,
    );
  }

  void _openNotificationCenter(
    String id, {
    required bool merged,
    GlobalKey? anchorOverride,
  }) {
    final anchorKey =
        anchorOverride ?? (id == 'notifications' ? _notificationsKey : _clockKey);
    final dockTaskbarFallback =
        kitBarModeInForce == KitBarMode.hidden &&
        kitSceneRect(anchorKey) == null;
    showNotificationCenter(
      ref: ref,
      services: _services,
      side: dockTaskbarFallback ? PanelEdge.bottom : _side,
      barHeight: dockTaskbarFallback ? 56.0 : _bodyHeight,
      panelId: id,
      // A look that hangs the centre under its item hangs it from this one,
      // away from the edge the host is on.
      anchor: anchorKey,
      notifications: merged || id == 'notifications',
      widgets: id == 'clock',
    );
  }

  void _openSettingsApp(VoidCallback close, [String? page]) {
    close();
    _openSettingsPage(page);
  }

  /// Whether [key]'s item sits in the half of the bar nearer the screen's
  /// trailing side, where a sheet may keep to the screen's edge.
  bool _nearTrailingSide(GlobalKey key) {
    if (!_horizontal) return true;
    final rect = kitSceneRect(key);
    final bar = context.findRenderObject();
    if (rect == null || bar is! RenderBox || !bar.hasSize) return true;
    return rect.center.dx >= kitScreenRect(bar).center.dx;
  }

  /// Derives effective [BarSettings] for [BarWorkspaces] from per-part options.
  BarSettings _workspaceSettings(
    BarSettings settings,
    Map<String, Object?> options,
  ) {
    if (options.isEmpty) return settings;
    final styleOpt = options['style'];
    final indicatorStyle = styleOpt is String && styleOpt != 'inherit'
        ? WorkspaceLabelStyle.parse(
            styleOpt,
            fallback: settings.workspaceIndicatorStyle,
          )
        : null;
    return settings.copyWith(
      workspaceIndicatorStyle: indicatorStyle,
      workspaceShowEmpty: options['showEmpty'] is bool
          ? options['showEmpty'] as bool
          : null,
      workspaceShowWindowDots: options['showWindowDots'] is bool
          ? options['showWindowDots'] as bool
          : null,
      workspaceScroll: options['scrollSwitch'] is bool
          ? options['scrollSwitch'] as bool
          : null,
    );
  }

  /// Resolves formatted clock text & flags from `KitPartContext.options`
  /// layered over [BarSettings].
  ({String time, String date, bool showDate, bool needsSeconds}) _clockParts(
    BuildContext context, {
    required BarSettings settings,
    required DateTime now,
    Map<String, Object?> options = const <String, Object?>{},
  }) {
    final format24h = options['format24h'] is bool
        ? options['format24h'] as bool
        : settings.clockFormat24h;
    final showSeconds = options['showSeconds'] is bool
        ? options['showSeconds'] as bool
        : settings.clockShowSeconds;
    final showWeekday = options['showWeekday'] is bool
        ? options['showWeekday'] as bool
        : settings.clockShowWeekday;
    final showDate = options['showDate'] is bool
        ? options['showDate'] as bool
        : settings.clockShowDate;
    final rawCustom = options['customFormat'];
    final customFormat = rawCustom is String
        ? rawCustom.trim()
        : (settings.clockCustomFormat ?? '');

    if (customFormat.isNotEmpty) {
      return (
        time: _formatCustomClock(context, now, customFormat),
        date: '',
        showDate: false,
        needsSeconds: _customFormatNeedsSeconds(customFormat),
      );
    }

    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');
    final String time;
    if (format24h) {
      final hh = now.hour.toString().padLeft(2, '0');
      time = showSeconds ? '$hh:$mm:$ss' : '$hh:$mm';
    } else {
      final h12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
      final period = now.hour < 12 ? 'AM' : 'PM';
      time = showSeconds ? '$h12:$mm:$ss $period' : '$h12:$mm $period';
    }
    final date = _dateLabel(
      context,
      settings,
      now,
      showWeekday: showWeekday,
    );
    return (
      time: time,
      date: date,
      showDate: showDate,
      needsSeconds: showSeconds,
    );
  }

  static bool _customFormatNeedsSeconds(String pattern) {
    var i = 0;
    var inQuotes = false;
    while (i < pattern.length) {
      final ch = pattern[i];
      if (ch == '\'') {
        inQuotes = !inQuotes;
      } else if (!inQuotes && ch == 's') {
        return true;
      }
      i++;
    }
    return false;
  }

  static String _formatCustomClock(
    BuildContext context,
    DateTime now,
    String pattern,
  ) {
    final l10n = context.l10n;
    final fullWeekday = localizedWeekday(l10n, now.weekday);
    final shortWeekday = abbreviateWeekday(fullWeekday);
    final fullMonth = localizedMonth(l10n, now.month);
    final shortMonth = abbreviateMonth(fullMonth, now.month);
    final h12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final out = StringBuffer();
    var i = 0;
    var inQuotes = false;
    while (i < pattern.length) {
      final ch = pattern[i];
      if (ch == '\'') {
        if (i + 1 < pattern.length && pattern[i + 1] == '\'') {
          out.write('\'');
          i += 2;
          continue;
        }
        inQuotes = !inQuotes;
        i++;
        continue;
      }
      if (inQuotes) {
        out.write(ch);
        i++;
        continue;
      }
      var end = i + 1;
      while (end < pattern.length && pattern[end] == ch) {
        end++;
      }
      final run = end - i;
      switch (ch) {
        case 'y':
          out.write(
            run == 2
                ? (now.year % 100).toString().padLeft(2, '0')
                : now.year.toString().padLeft(4, '0'),
          );
        case 'M':
          out.write(switch (run) {
            1 => '${now.month}',
            2 => now.month.toString().padLeft(2, '0'),
            3 => shortMonth,
            _ => fullMonth,
          });
        case 'd':
          out.write(
            run == 1 ? '${now.day}' : now.day.toString().padLeft(2, '0'),
          );
        case 'E':
          out.write(run >= 4 ? fullWeekday : shortWeekday);
        case 'H':
          out.write(
            run == 1 ? '${now.hour}' : now.hour.toString().padLeft(2, '0'),
          );
        case 'h':
          out.write(run == 1 ? '$h12' : h12.toString().padLeft(2, '0'));
        case 'm':
          out.write(
            run == 1 ? '${now.minute}' : now.minute.toString().padLeft(2, '0'),
          );
        case 's':
          out.write(
            run == 1 ? '${now.second}' : now.second.toString().padLeft(2, '0'),
          );
        case 'a':
          out.write(now.hour < 12 ? 'AM' : 'PM');
        default:
          out.write(pattern.substring(i, end));
      }
      i = end;
    }
    return out.toString();
  }

  String _dateLabel(
    BuildContext context,
    BarSettings settings,
    DateTime now, {
    bool? showWeekday,
  }) => clockDateLabel(
    weekday: (showWeekday ?? settings.clockShowWeekday)
        ? localizedWeekday(context.l10n, now.weekday)
        : '',
    month: localizedMonth(context.l10n, now.month),
    day: now.day,
    monthNumber: now.month,
  ).trim();

  void _openClock(BarSettings settings) => _openNotificationCenter(
    'clock',
    merged: settings.mergedNotificationCenter,
  );

  /// Derives effective [BarSettings] for tray & status clusters from per-part options.
  BarSettings _statusSettings(
    BarSettings settings,
    Map<String, Object?> options,
  ) {
    if (options.isEmpty) return settings;
    final foldRaw = options['trayFold'];
    return settings.copyWith(
      trayColour: options['colour'] is bool
          ? options['colour'] as bool
          : null,
      collapseItems: options['collapse'] is bool
          ? options['collapse'] as bool
          : null,
      trayFold: foldRaw is String
          ? BarTrayFold.parse(foldRaw, fallback: settings.trayFoldInForce)
          : null,
      trayShowDivider: options['showDivider'] is bool
          ? options['showDivider'] as bool
          : null,
      trayHighlightHidden: options['highlightHidden'] is bool
          ? options['highlightHidden'] as bool
          : null,
    );
  }

  GlobalKey _trayAnchorFor(GlobalKey key, {GlobalKey? morphFallback}) {
    if (kitSceneRect(key) != null) return key;
    if (morphFallback != null && kitSceneRect(morphFallback) != null) {
      return morphFallback;
    }
    if (kitSceneRect(_trayKey) != null) return _trayKey;
    return _controlCenterKey;
  }

  void _openWifi([GlobalKey? anchor]) {
    final pack = PresetPopoverPacks.resolve(
      KitPopoverKind.wifi,
      kitStyle.value.archetype,
    );
    _openPanel(
      'wifi',
      anchor ?? _trayAnchorFor(_wifiKey),
      (_, close) => DeclarativeDetailPopover(
        kind: KitPopoverKind.wifi,
        onSettings: () => _openSettingsApp(close, KitSystemSettingsPages.wifi),
        onSettingsPage: (page) =>
            _openSettingsApp(close, page ?? KitSystemSettingsPages.wifi),
        onJoinNetwork: (network) {
          close();
          _openWifiJoin(network);
        },
        onClose: close,
      ),
      width: pack.width,
      placement: BarPanelAnchor.centred,
    );
  }

  void _openBluetooth([GlobalKey? anchor]) {
    final pack = PresetPopoverPacks.resolve(
      KitPopoverKind.bluetooth,
      kitStyle.value.archetype,
    );
    _openPanel(
      'bluetooth',
      anchor ?? _trayAnchorFor(_bluetoothKey),
      (_, close) => DeclarativeDetailPopover(
        kind: KitPopoverKind.bluetooth,
        onSettings: () =>
            _openSettingsApp(close, KitSystemSettingsPages.bluetooth),
        onSettingsPage: (page) =>
            _openSettingsApp(close, page ?? KitSystemSettingsPages.bluetooth),
        onClose: close,
      ),
      width: pack.width,
      placement: BarPanelAnchor.centred,
    );
  }

  void _openVolume([GlobalKey? anchor]) {
    final pack = PresetPopoverPacks.resolve(
      KitPopoverKind.audio,
      kitStyle.value.archetype,
    );
    _openPanel(
      'volume',
      anchor ??
          _trayAnchorFor(_volumeKey, morphFallback: _controlCenterKey),
      (_, close) => DeclarativeDetailPopover(
        kind: KitPopoverKind.audio,
        onSettings: () => _openSettingsApp(close, KitSystemSettingsPages.sound),
        onSettingsPage: (page) =>
            _openSettingsApp(close, page ?? KitSystemSettingsPages.sound),
        onClose: close,
      ),
      width: pack.width,
      placement: BarPanelAnchor.centred,
    );
  }

  void _openBattery([GlobalKey? anchor]) {
    final pack = PresetPopoverPacks.resolve(
      KitPopoverKind.battery,
      kitStyle.value.archetype,
    );
    _openPanel(
      'battery',
      anchor ?? _trayAnchorFor(_batteryKey),
      (_, close) => DeclarativeDetailPopover(
        kind: KitPopoverKind.battery,
        onSettings: () =>
            _openSettingsApp(close, KitSystemSettingsPages.battery),
        onSettingsPage: (page) =>
            _openSettingsApp(close, page ?? KitSystemSettingsPages.battery),
        onClose: close,
      ),
      width: pack.width,
      placement: BarPanelAnchor.centred,
    );
  }

  void _openTraySearch(BarSettings settings) {
    final motion = traySearchMotion(reduced: KitMotion.reduced(context));
    _openPanel(
      'tray-search',
      _trayKey,
      (_, close) => TraySearchPanel(
        services: _services,
        settings: settings,
        onClose: close,
        onActivateStatus: (k) => _activateCollapsedStatus(k, settings),
        onOpenSettings: () => _openBarSettings(pageId: 'bar.items'),
      ),
      width: 340,
      placement: BarPanelAnchor.sceneCenter,
      fadeOnly: motion.fadeOnly,
      beadOverride: motion.beadX != null && motion.beadY != null
          ? Size(motion.beadX!, motion.beadY!)
          : null,
      openDuration: Duration(milliseconds: motion.openMs),
      closeDuration: Duration(milliseconds: motion.closeMs),
      settleDrop: motion.settleDrop,
    );
  }

  void _openClipboard([GlobalKey? anchor]) => _openPanel(
    'clipboard',
    anchor ?? _trayAnchorFor(_clipboardKey),
    (_, close) => ClipboardPopover(onClose: close),
    width: popoverWidth,
    placement: BarPanelAnchor.centred,
  );

  void _activateCollapsedStatus(String statusKey, BarSettings settings) {
    switch (statusKey) {
      case 'status.wifi':
        _openWifi(_trayKey);
      case 'status.bluetooth':
        _openBluetooth(_trayKey);
      case 'status.volume':
        _openVolume(_trayKey);
      case 'status.battery':
        _openBattery(_trayKey);
      case 'status.clipboard':
        _openClipboard(_trayKey);
      case 'status.notifications':
        _openNotificationCenter(
          'notifications',
          merged: false,
          anchorOverride: _trayKey,
        );
      case 'status.caffeine':
        showCaffeinePopover(
          ref: ref,
          anchor: _trayKey,
          side: _side,
          barHeight: _bodyHeight,
        );
      case 'status.vitals':
        showSystemVitalsPopover(
          ref: ref,
          anchor: _trayKey,
          services: _services,
          side: _side,
          barHeight: _bodyHeight,
          onOpenSettings: () {
            closeKitPanel();
            _openBarSettings(pageId: 'bar.items');
          },
        );
      case 'status.search':
        KitRequests.triggerSearch(
          fallback: _services.toggleLauncher,
          monitorId: _environment.output.monitorId,
        );
      case 'status.keyboard':
        ref.read(denialBridgeProvider).nextKeyboardLayout();
      case 'status.settings':
        _openBarSettings();
      default:
        _openBarSettings(pageId: 'bar.items');
    }
  }

  /// The status items in [ink], each opening its own panel.
  BarStatusCluster _statusFor({
    required BarSettings settings,
    required Color ink,
    required double crossExtent,
    required double spacing,
    bool? horizontal,
  }) {
    return BarStatusCluster(
      services: _services,
      settings: settings,
      openPanel: _openPanelId,
      ink: ink,
      monitorId: _environment.output.monitorId,
      horizontal: horizontal ?? _horizontal,
      crossExtent: crossExtent,
      spacing: spacing,
      wifiKey: _wifiKey,
      volumeKey: _volumeKey,
      batteryKey: _batteryKey,
      bluetoothKey: _bluetoothKey,
      notificationsKey: _notificationsKey,
      controlCenterKey: _controlCenterKey,
      settingsKey: _settingsKey,
      trayKey: _trayKey,
      onTraySettings: () => _openBarSettings(pageId: 'bar.items'),
      onTray: () {
        final trayIds = ref.read(_services.trayItemIds);
        trayNames.resolve(trayIds);
        final poolKeys = <String>[
          for (final id in trayIds) trayNames.of(id).key,
          if (settings.trayCollapseBuiltinStatus)
            for (final id in settings.statusOrder)
              if (id != 'tray' &&
                  id != 'controlcenter' &&
                  !isTrayNonCollapsibleKey('status.$id'))
                'status.$id',
        ];
        final part = settings.partitionTrayItems(
          poolKeys,
          usageCounts: trayUsage.counts,
        );
        final count = part.hidden.length + part.alwaysHidden.length;
        final fold = settings.trayFoldInForce;
        final capsule = fold == BarTrayFold.floatingBar;
        final drawer = fold == BarTrayFold.labeledDrawer;
        final density = KitStyle.of(context).density.clamp(0.75, 1.35);
        final tileSize = 34.0 * density.clamp(0.85, 1.2);
        final cols = count.clamp(1, 4);
        final alwaysWidthBoost =
            (part.alwaysHidden.isNotEmpty ? 46.0 : 0.0) * density;
        final width = drawer
            ? (340.0 * density).clamp(280.0, 460.0)
            : capsule
            ? (count == 0
                  ? 220.0
                  : math.min(
                      680.0,
                      math.max(
                        186.0,
                        count * 30.0 * density +
                            math.max(0, count - 1) * 4.0 * density +
                            106.0 * density +
                            alwaysWidthBoost,
                      ),
                    ))
            : count == 0
            ? 196.0
            : math.max(
                156.0,
                cols * tileSize +
                    math.max(0, cols - 1) * 6.0 * density +
                    16.0 * density +
                    4.0,
              );
        var shelfOffset = 0.0;
        if (capsule && _horizontal) {
          final anchorRect = kitSceneRect(_trayKey);
          final sceneWidth = MediaQuery.sizeOf(context).width;
          if (settings.trayFloatingLocation ==
              BarTrayFloatingLocation.mousePointer) {
            final pointer = TrayFoldBus.lastPointerGlobal.value;
            if (pointer != null && anchorRect != null) {
              final halfW = width / 2;
              final rawCenter = pointer.dx;
              final minCenter =
                  settings.islandEnabled && anchorRect.center.dx > sceneWidth / 2
                  ? sceneWidth / 2 + 120 + halfW
                  : halfW + 8;
              final clampedMin = math.min(minCenter, sceneWidth - halfW - 8);
              final clampedMax = math.max(clampedMin, sceneWidth - halfW - 8);
              final desiredCenter = rawCenter.clamp(clampedMin, clampedMax);
              shelfOffset = desiredCenter - anchorRect.center.dx;
            }
          } else if (settings.trayFloatingLocation ==
                  BarTrayFloatingLocation.dynamic &&
              anchorRect != null &&
              settings.islandEnabled &&
              anchorRect.center.dx > sceneWidth / 2) {
            final islandRight = sceneWidth / 2 + 110;
            final desiredLeft = anchorRect.center.dx - width / 2;
            if (desiredLeft < islandRight) {
              final maxShift = math.max(
                0.0,
                sceneWidth - 8 - (anchorRect.center.dx + width / 2),
              );
              shelfOffset = math.min(islandRight - desiredLeft, maxShift);
            }
          }
        }
        final motion = trayPanelMotionFor(
          fold,
          reduced: KitMotion.reduced(context),
        );
        _openPanel(
          'tray',
          _trayKey,
          (_, close) => TrayPopover(
            services: _services,
            settings: settings,
            onClose: close,
            onActivateStatus: (statusKey) =>
                _activateCollapsedStatus(statusKey, settings),
            onOpenSettings: () => _openBarSettings(pageId: 'bar.items'),
          ),
          width: width,
          radius: capsule ? 22 : null,
          placement: BarPanelAnchor.centred,
          alignOffset: shelfOffset,
          fadeOnly: motion.fadeOnly,
          beadOverride: motion.beadX != null && motion.beadY != null
              ? Size(motion.beadX!, motion.beadY!)
              : null,
          openDuration: Duration(milliseconds: motion.openMs),
          closeDuration: Duration(milliseconds: motion.closeMs),
          settleDrop: motion.settleDrop,
        );
      },
      onWifi: () => _openWifi(_wifiKey),
      onBluetooth: () => _openBluetooth(_bluetoothKey),
      onVolume: () => _openVolume(),
      onBattery: () => _openBattery(_batteryKey),
      onSearch: () => KitRequests.triggerSearch(
        fallback: _services.toggleLauncher,
        monitorId: _environment.output.monitorId,
      ),
      clipboardKey: _clipboardKey,
      onClipboard: () => _openClipboard(_clipboardKey),
      onNotifications: () =>
          _openNotificationCenter('notifications', merged: false),
      onControlCenter: () {
        registerCoreShellManifests();
        registerShellAtoms(_services);
        final manifestSurface = shellManifestRegistry.resolveSurfaceForSlot(
          kitPreset.value,
          'primaryPanel',
        );
        if (manifestSurface != null) {
          if (kitOpenPanel.value == manifestSurface.id) {
            closeKitPanel();
            return;
          }
          showDeclarativePanelSurface(
            ref: ref,
            surface: manifestSurface,
            services: _services,
            output: _environment.output,
            barSide: _side,
            barExtent: _bodyHeight,
            anchorKey: _controlCenterKey,
            onSettings: () {
              closeKitPanel();
              _openSettingsPage(null);
            },
            onSettingsPage: (page) {
              closeKitPanel();
              _openSettingsPage(page);
            },
            onConfirmPower: _confirmPower,
            onJoinNetwork: (network) {
              closeKitPanel();
              _openWifiJoin(network);
            },
          );
          return;
        }
        final style = kitStyle.value;
        final archetype = style.archetype;
        final panelStyle = style.panelStyle;
        final isTaskbarDenial =
            kitBarModeInForce == KitBarMode.hidden &&
            archetype == KitShellArchetype.denial;
        final floating =
            !isTaskbarDenial && archetype.usesFloatingControlCenter(panelStyle);
        final attached = panelStyle == KitPanelStyle.attached;
        final (
          bool fadeOnly,
          Size? beadOverride,
          bool? cornerOriginOverride,
          Duration openDuration,
          Duration closeDuration,
          double settleDrop,
        ) = switch (settings.ccOpenMotion) {
          BarCcOpenMotion.dissolve => (
            true,
            null,
            null,
            const Duration(milliseconds: 160),
            const Duration(milliseconds: 120),
            5.0,
          ),
          BarCcOpenMotion.softBloom => (
            false,
            const Size.square(0.975),
            false,
            const Duration(milliseconds: 175),
            const Duration(milliseconds: 125),
            3.0,
          ),
          BarCcOpenMotion.cascade => (
            true,
            null,
            null,
            const Duration(milliseconds: 165),
            const Duration(milliseconds: 115),
            0.0,
          ),
          BarCcOpenMotion.spring => (
            false,
            const Size.square(0.92),
            true,
            const Duration(milliseconds: 165),
            const Duration(milliseconds: 125),
            6.0,
          ),
          BarCcOpenMotion.instant => (
            true,
            null,
            null,
            Duration.zero,
            Duration.zero,
            0.0,
          ),
        };
        final ccPlacement = style.ccPlacement;
        final isCenteredCc = ccPlacement == KitCcPlacement.centered;
        _openPanel(
          'controlcenter',
          _controlCenterKey,
          (_, close) => _controlCenterBody(close),
          width: style.controlCenterWidth,
          frameless: floating,
          fadeOnly: fadeOnly,
          beadOverride: beadOverride,
          cornerOriginOverride: cornerOriginOverride,
          openDuration: openDuration,
          closeDuration: closeDuration,
          settleDrop: settleDrop,
          gap: isCenteredCc
              ? -2
              : attached
              ? 0
              : null,
          // The sheet keeps its place at the screen's trailing side while its
          // item is on that side, and hangs under the item anywhere else.
          placement: isCenteredCc
              ? BarPanelAnchor.sceneCenter
              : isTaskbarDenial
              ? BarPanelAnchor.trailing
              : ccPlacement == KitCcPlacement.trigger
              ? BarPanelAnchor.centred
              : _nearTrailingSide(_controlCenterKey)
              ? BarPanelAnchor.trailing
              : BarPanelAnchor.centred,
        );
      },
      onSettings: _openBarSettings,
    );
  }
}

/// One of the bar's parts drawn where there is no bar: in the dock, or in
/// any host of another plugin. It keeps its own anchors and opens its panels
/// away from the edge its host says it is on.
class _HostedBarPart extends ConsumerStatefulWidget {
  const _HostedBarPart({
    required this.id,
    required this.part,
    required this.services,
    required this.environment,
    super.key,
  });

  final String id;
  final KitPartContext part;
  final ShellServices services;
  final ShellSurfaceEnvironment environment;

  @override
  ConsumerState<_HostedBarPart> createState() => _HostedBarPartState();
}

class _HostedBarPartState extends ConsumerState<_HostedBarPart>
    with _BarActions<_HostedBarPart> {
  @override
  void initState() {
    super.initState();
    kitOpenPanel.addListener(_panelChanged);
  }

  @override
  void dispose() {
    kitOpenPanel.removeListener(_panelChanged);
    super.dispose();
  }

  void _panelChanged() {
    if (mounted) setState(() {});
  }

  @override
  ShellServices get _services => widget.services;

  @override
  ShellSurfaceEnvironment get _environment => widget.environment;

  @override
  int get _monitorId => widget.part.monitorId ?? _environment.output.monitorId;

  @override
  PanelEdge get _side => switch (widget.part.edge) {
    KitEdge.bottom => PanelEdge.bottom,
    KitEdge.left => PanelEdge.left,
    KitEdge.right => PanelEdge.right,
    KitEdge.top => PanelEdge.top,
  };

  @override
  double get _bodyHeight => widget.part.panelExtent;

  @override
  Widget build(BuildContext context) {
    final part = widget.part;
    final id = widget.id;
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final ink = part.ink;
    final tile = part.density == KitDensity.tile;
    // A row of status items keeps the bar's own height inside a taller cell;
    // down a side dock each item takes the dock's width.
    final cross = _horizontal
        ? math.min(part.crossExtent, BarTokens.height)
        : part.crossExtent;
    final monitorId = _monitorId;

    if (id == BarPart.system) {
      return BarSystemMenu(
        key: _systemKey,
        glyph: SystemMenuGlyph(
          iconId: settings.systemMenuIcon,
          ink: ink,
          colorful: settings.systemMenuIconColorful,
          customImagePath: settings.systemMenuIconPath,
        ),
        open: _openPanelId == 'system',
        ink: ink,
        onToggle: _openSystemMenu,
        onOpenLauncher: _services.toggleLauncher,
      );
    }
    if (id == BarPart.workspaces) {
      return BarWorkspaces(
        services: _services,
        monitorId: monitorId,
        ink: ink,
        settings: _workspaceSettings(settings, part.options),
        vertical: !_horizontal,
        side: _side,
        barHeight: _bodyHeight,
      );
    }
    if (id == BarPart.clock) {
      return _BarClockPart(
        clockKey: _clockKey,
        services: _services,
        settings: settings,
        options: part.options,
        ink: ink,
        vertical: !_horizontal,
        crossExtent: cross,
        tile: tile && _horizontal && part.crossExtent >= 34,
        tileHeight: math.min(part.crossExtent, 44),
        open: _openPanelId == 'clock',
        onTap: () => _openClock(settings),
        resolveParts: (ctx, now) => _clockParts(
          ctx,
          settings: settings,
          now: now,
          options: part.options,
        ),
      );
    }
    if (id == BarPart.privacy) {
      return BarPrivacyPill(
        ink: ink,
        alwaysShow: part.options['alwaysShowDot'] == true,
        horizontal: _horizontal,
        crossExtent: cross,
      );
    }
    if (id == BarPart.caffeine) {
      return BarCaffeinePill(
        key: _caffeineKey,
        ink: ink,
        open: _openPanelId == 'caffeine',
        horizontal: _horizontal,
        crossExtent: cross,
        showCountdown: part.options['showCountdown'] is bool
            ? part.options['showCountdown'] as bool
            : true,
        onTap: () => showCaffeinePopover(
          ref: ref,
          anchor: _caffeineKey,
          side: _side,
          barHeight: _bodyHeight,
        ),
        onToggle: () => unawaited(ref.read(caffeineProvider.notifier).toggle()),
      );
    }
    if (id == BarPart.vitals) {
      return BarVitalsPill(
        key: _vitalsKey,
        services: _services,
        settings: settings,
        ink: ink,
        open: _openPanelId == 'vitals',
        horizontal: _horizontal,
        crossExtent: cross,
        metrics: part.options['metrics'] is List
            ? (part.options['metrics'] as List).whereType<String>().toList()
            : null,
        showIcons: part.options['showIcons'] is bool
            ? part.options['showIcons'] as bool
            : null,
        onTap: () => showSystemVitalsPopover(
          ref: ref,
          anchor: _vitalsKey,
          services: _services,
          side: _side,
          barHeight: _bodyHeight,
          onOpenSettings: () {
            closeKitPanel();
            _openBarSettings(pageId: 'bar.items');
          },
        ),
      );
    }
    if (id == BarPart.media) {
      return BarMediaPill(
        services: _services,
        ink: ink,
        horizontal: _horizontal,
        crossExtent: cross,
        maxWidth: (part.options['maxWidth'] as num?)?.toDouble() ?? 170,
        showArtist: part.options['showArtist'] is bool
            ? part.options['showArtist'] as bool
            : false,
        scrollSeek: part.options['scrollSeek'] is bool
            ? part.options['scrollSeek'] as bool
            : true,
      );
    }
    if (id == BarPart.clipboard) {
      return BarClipboardPill(
        key: _clipboardKey,
        ink: ink,
        open: _openPanelId == 'clipboard',
        horizontal: _horizontal,
        crossExtent: cross,
        showCount: part.options['showCount'] is bool
            ? part.options['showCount'] as bool
            : true,
        onTap: () => showClipboardPopover(
          ref: ref,
          anchor: _clipboardKey,
          side: _side,
          barHeight: _bodyHeight,
          maxItems: settings.clipboardLimit,
        ),
      );
    }
    final statusSpacing =
        id == BarPart.status && part.options['compact'] == true
        ? 2.0
        : (id == BarPart.status
              ? ((part.options['spacing'] as num?)
                        ?.toDouble()
                        .clamp(0.0, 16.0) ??
                    settings.partGap)
              : settings.partGap);
    final statusSettings =
        (id == BarPart.status || id == BarPart.statusItem('tray'))
        ? _statusSettings(settings, part.options)
        : settings;
    final status = _statusFor(
      settings: statusSettings,
      ink: ink,
      crossExtent: cross,
      spacing: statusSpacing,
    );
    if (id == BarPart.status) {
      return status.view(
        ink: ink,
        omit: <String>{
          for (final item in barStatusItems)
            if (part.siblings.contains(BarPart.statusItem(item))) item,
        },
      );
    }
    for (final item in barStatusItems) {
      if (id == BarPart.statusItem(item)) {
        return status.view(ink: ink, only: item);
      }
    }
    return const SizedBox.shrink();
  }
}

/// The clock in a cell as tall as a dock's icons: the time over the date.
class _TileClock extends StatelessWidget {
  const _TileClock({
    required this.time,
    required this.date,
    required this.ink,
    required this.height,
    required this.open,
    required this.onTap,
    super.key,
  });

  final String time;
  final String date;
  final Color ink;
  final double height;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = BarType.clock.copyWith(color: ink, height: 1.15);
    return BarButton(
      onTap: onTap,
      open: open,
      ink: ink,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: BarTokens.clockPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Text(time, maxLines: 1, style: style),
          if (date.isNotEmpty)
            Text(
              date,
              maxLines: 1,
              style: style.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w400,
                color: ink.withValues(alpha: 0.72),
              ),
            ),
        ],
      ),
    );
  }
}

/// Draws part [id] outside a bar, or nothing when the host did not hand
/// over what the part needs to reach the system.
Widget _hostedBarPart(String id, KitPartContext part) {
  final services = part.services;
  final environment = part.environment;
  if (services == null || environment == null) return const SizedBox.shrink();
  return _HostedBarPart(
    key: ValueKey<String>('denial_topbar.hosted.$id'),
    id: id,
    part: part,
    services: services,
    environment: environment,
  );
}
