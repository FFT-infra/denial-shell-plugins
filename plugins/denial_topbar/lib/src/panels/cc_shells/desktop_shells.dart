part of '../control_center_shells.dart';

/// Desktop-oriented Control Centres: GNOME Adwaita, Windows 11 Fluent, KDE Plasma Breeze, and Cutefish.
extension _DesktopShells on _ShellControlCenterViewState {
  // ── 1. GNOME Adwaita Quick Settings ───────────────────────────────────────

  Widget _buildGnome(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final s = _readState(context, ref);
    final settings = _ccSettings(ref);
    final caf = ref.watch(caffeineProvider);
    final customTiles = _customTiles(settings);
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final plate = theme.colors.surfaceContainerHigh;

    Widget circleBtn(
      IconData icon,
      String tip,
      VoidCallback onTap, {
      bool active = false,
    }) => Tooltip(
      message: tip,
      child: Pressable(
        onTap: onTap,
        shape: BorderRadius.circular(18),
        child: Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? accent : plate,
            borderRadius: BorderRadius.circular(17),
          ),
          child: BarGlyph(
            icon,
            size: 15,
            color: active ? onAccent : theme.colors.textPrimary,
          ),
        ),
      ),
    );

    Widget pillToggle({
      required IconData icon,
      required String title,
      String? subtitle,
      required bool on,
      required VoidCallback onToggle,
      VoidCallback? onDetail,
    }) {
      final fg = on ? onAccent : theme.colors.textPrimary;
      final sub = on ? onAccent.withValues(alpha: 0.78) : theme.colors.textSecondary;
      return Container(
        height: 46,
        decoration: BoxDecoration(
          color: on ? accent : plate,
          borderRadius: BorderRadius.circular(23),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Pressable(
                onTap: onToggle,
                shape: BorderRadius.horizontal(
                  left: const Radius.circular(23),
                  right: onDetail == null ? const Radius.circular(23) : Radius.zero,
                ),
                child: Padding(
                  padding: const EdgeInsets.only(left: 12, right: 6),
                  child: Row(
                    children: <Widget>[
                      BarGlyph(icon, size: 16, color: fg),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BarType.title.copyWith(
                                fontSize: 12.5,
                                color: fg,
                              ),
                            ),
                            if (subtitle != null && subtitle.isNotEmpty)
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BarType.caption.copyWith(
                                  fontSize: 10.5,
                                  color: sub,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (onDetail != null) ...<Widget>[
              Container(
                width: 1,
                height: 22,
                color: fg.withValues(alpha: 0.18),
              ),
              Pressable(
                onTap: onDetail,
                shape: const BorderRadius.horizontal(
                  right: Radius.circular(23),
                ),
                child: SizedBox(
                  width: 30,
                  height: 46,
                  child: Center(
                    child: BarGlyph(BarIcons.chevronRight, size: 11, color: fg),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Top utility row: battery pill + circular screenshot / settings / lock / power
          Row(
            children: <Widget>[
              if (s.batteryPercent != null)
                Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: plate,
                    borderRadius: BorderRadius.circular(17),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      BarGlyph(
                        s.charging ? BarIcons.boltFill : BarIcons.battery75,
                        size: 14,
                        color: theme.colors.textPrimary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${s.batteryPercent}%',
                        style: BarType.title.copyWith(
                          fontSize: 12.5,
                          color: theme.colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              const Spacer(),
              circleBtn(BarIcons.camera, context.tr('Screenshot'), () => _screenshot(ref)),
              const SizedBox(width: 8),
              circleBtn(BarIcons.gear, context.tr('Settings'), onSettings),
              const SizedBox(width: 8),
              circleBtn(BarIcons.lockFill, context.tr('Lock Screen'), () => _lock(ref)),
              const SizedBox(width: 8),
              circleBtn(
                BarIcons.power,
                context.tr('Power Off / Log Out'),
                () => _mutate(() => _gnomePowerOpen = !_gnomePowerOpen),
                active: _gnomePowerOpen,
              ),
            ],
          ),
          Reveal(
            open: _gnomePowerOpen,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: plate,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (final item in <(IconData, String, VoidCallback)>[
                      (
                        BarIcons.moonFill,
                        context.tr('Sleep'),
                        () {
                          onClose();
                          unawaited(
                            ref
                                .read(sessionPowerProvider.notifier)
                                .request(SessionPowerAction.suspend),
                          );
                        },
                      ),
                      (
                        BarIcons.arrowClockwise,
                        context.tr('Restart'),
                        () {
                          onClose();
                          onConfirmPower(SessionPowerAction.reboot);
                        },
                      ),
                      (
                        BarIcons.power,
                        context.tr('Shut Down'),
                        () {
                          onClose();
                          onConfirmPower(SessionPowerAction.powerOff);
                        },
                      ),
                      (
                        BarIcons.lockFill,
                        context.tr('Log Out'),
                        () {
                          onClose();
                          onConfirmPower(SessionPowerAction.logout);
                        },
                      ),
                    ])
                      Pressable(
                        onTap: item.$3,
                        shape: BorderRadius.circular(10),
                        wash: true,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: Row(
                            children: <Widget>[
                              BarGlyph(
                                item.$1,
                                size: 14,
                                color: theme.colors.textPrimary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  item.$2,
                                  style: BarType.menuRow.copyWith(
                                    color: theme.colors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Sliders: Volume (tap icon to mute) & Brightness
          if (_hasControl(settings, 'sound')) ...<Widget>[
            KeyedSubtree(
              key: _keyFor('sound'),
              child: _SliderRow(
                icon: s.volume <= 0.001
                    ? BarIcons.speakerSlashFill
                    : BarIcons.speaker3Fill,
                value: s.volume,
                enabled: s.audible,
                onIconTap: s.audible ? () => _toggleMute(s.volume) : null,
                onChangeStart: services.beginVolumeInteraction,
                onChanged: services.setVolume,
                onChangeEnd: services.commitVolume,
                onDetail: () => onOpenPage('sound'),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (_hasControl(settings, 'display')) ...<Widget>[
            KeyedSubtree(
              key: _keyFor('display'),
              child: _SliderRow(
                icon: BarIcons.sunMaxFill,
                value: s.brightness ?? 0.5,
                enabled: s.brightness != null,
                onChanged: (v) => _setBrightness(ref, v),
                onChangeEnd: (v) => _setBrightness(ref, v, commit: true),
                onDetail: () => onOpenPage('display'),
              ),
            ),
            const SizedBox(height: 14),
          ],
          // 2-column Adwaita pill toggles (respects settings.controls)
          ..._chunkedGrid(
            <Widget>[
              if (_hasControl(settings, 'wifi'))
                KeyedSubtree(
                  key: _keyFor('wifi'),
                  child: pillToggle(
                    icon: s.wifiOn ? BarIcons.wifi : BarIcons.wifiSlash,
                    title: 'Wi-Fi',
                    subtitle: s.wifiLabel,
                    on: s.wifiOn,
                    onToggle: () => _toggleWifi(ref, s.wifiOn),
                    onDetail: () => _mutate(
                      () => _gnomeInlineMenu =
                          _gnomeInlineMenu == 'wifi' ? null : 'wifi',
                    ),
                  ),
                ),
              if (_hasControl(settings, 'bluetooth'))
                KeyedSubtree(
                  key: _keyFor('bluetooth'),
                  child: pillToggle(
                    icon: BarIcons.bluetooth,
                    title: context.tr('Bluetooth'),
                    subtitle: s.btLabel,
                    on: s.btOn,
                    onToggle: () => _toggleBt(ref, s.btAvailable),
                    onDetail: () => _mutate(
                      () => _gnomeInlineMenu =
                          _gnomeInlineMenu == 'bluetooth' ? null : 'bluetooth',
                    ),
                  ),
                ),
              if (_hasControl(settings, 'powermode'))
                pillToggle(
                  icon: BarIcons.bolt,
                  title: context.tr('Power Mode'),
                  subtitle: _ShellControlCenterViewState._powerLabel(
                    context,
                    s.powerProfile,
                  ),
                  on: s.powerAvailable && s.powerProfile != PowerProfile.balanced,
                  onToggle: () => _cyclePower(ref, s),
                ),
              if (_hasControl(settings, 'night'))
                ValueListenableBuilder<bool>(
                  valueListenable: NightLight.enabled,
                  builder: (context, night, _) => pillToggle(
                    icon: night ? BarIcons.sunMaxFill : BarIcons.sunMax,
                    title: context.tr('Night Light'),
                    on: night,
                    onToggle: NightLight.toggle,
                  ),
                ),
              if (_hasControl(settings, 'dark'))
                pillToggle(
                  icon: BarIcons.circleHalf,
                  title: context.tr('Dark Mode'),
                  on: s.dark,
                  onToggle: () => _toggleDark(ref, s.dark),
                ),
              if (_hasControl(settings, 'focus'))
                pillToggle(
                  icon: BarIcons.moonFill,
                  title: context.tr('Focus'),
                  on: s.focus,
                  onToggle: () => _toggleDnd(ref),
                ),
              if (_hasControl(settings, 'caffeine'))
                pillToggle(
                  icon: BarIcons.boltFill,
                  title: context.tr('Caffeine'),
                  subtitle: caf.active
                      ? (caf.isTimed
                            ? caf.formattedRemaining
                            : context.tr('Keep Awake'))
                      : context.tr('Off'),
                  on: caf.active,
                  onToggle: () => _toggleCaffeine(ref),
                ),
            ],
            columns: 2,
            hGap: 10,
            vGap: 10,
          ),
          Reveal(
            open: _gnomeInlineMenu == 'wifi' || _gnomeInlineMenu == 'bluetooth',
            child: _GnomeInlineQuickMenu(
              kind: _gnomeInlineMenu,
              onOpenPage: onOpenPage,
              onJoinNetwork: onJoinNetwork,
            ),
          ),
          if (customTiles.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            _ShellCustomTilesStrip(
              tiles: customTiles,
              radius: 23,
              cardBg: plate,
              borderColor: theme.colors.hairline.withValues(alpha: 0.35),
              onClose: onClose,
            ),
          ],
        ],
      ),
    );
  }

  // ── 2. Windows 11 Fluent Quick Settings ───────────────────────────────────

  Widget _buildWindows(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final s = _readState(context, ref);
    final settings = _ccSettings(ref);
    final caf = ref.watch(caffeineProvider);
    final customTiles = _customTiles(settings);
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final tileBg = theme.colors.surfaceContainerHigh;
    final border = theme.colors.hairline;

    Widget tile({
      required IconData icon,
      required String label,
      required bool on,
      required VoidCallback onToggle,
      VoidCallback? onDetail,
    }) {
      final fg = on ? onAccent : theme.colors.textPrimary;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            height: 46,
            decoration: BoxDecoration(
              color: on ? accent : tileBg,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: on ? accent : border,
                width: 0.8,
              ),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Pressable(
                    onTap: onToggle,
                    shape: BorderRadius.horizontal(
                      left: const Radius.circular(5),
                      right: onDetail == null ? const Radius.circular(5) : Radius.zero,
                    ),
                    child: Center(child: BarGlyph(icon, size: 17, color: fg)),
                  ),
                ),
                if (onDetail != null) ...<Widget>[
                  Container(width: 1, height: 24, color: fg.withValues(alpha: 0.2)),
                  Pressable(
                    onTap: onDetail,
                    shape: const BorderRadius.horizontal(
                      right: Radius.circular(5),
                    ),
                    child: SizedBox(
                      width: 28,
                      height: 46,
                      child: Center(
                        child: BarGlyph(BarIcons.chevronRight, size: 10, color: fg),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: BarType.caption.copyWith(
              fontSize: 11,
              color: theme.colors.textPrimary,
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ..._chunkedGrid(
                <Widget>[
                  if (_hasControl(settings, 'wifi'))
                    tile(
                      icon: s.wifiOn ? BarIcons.wifi : BarIcons.wifiSlash,
                      label: 'Wi-Fi',
                      on: s.wifiOn,
                      onToggle: () => _toggleWifi(ref, s.wifiOn),
                      onDetail: () => onOpenPage('wifi'),
                    ),
                  if (_hasControl(settings, 'bluetooth'))
                    tile(
                      icon: BarIcons.bluetooth,
                      label: context.tr('Bluetooth'),
                      on: s.btOn,
                      onToggle: () => _toggleBt(ref, s.btAvailable),
                      onDetail: () => onOpenPage('bluetooth'),
                    ),
                  if (_hasControl(settings, 'focus'))
                    tile(
                      icon: BarIcons.moonFill,
                      label: context.tr('Focus'),
                      on: s.focus,
                      onToggle: () => _toggleDnd(ref),
                    ),
                  if (_hasControl(settings, 'powermode'))
                    tile(
                      icon: BarIcons.bolt,
                      label: context.tr('Power Mode'),
                      on: s.powerAvailable &&
                          s.powerProfile != PowerProfile.balanced,
                      onToggle: () => _cyclePower(ref, s),
                    ),
                  if (_hasControl(settings, 'night'))
                    ValueListenableBuilder<bool>(
                      valueListenable: NightLight.enabled,
                      builder: (context, night, _) => tile(
                        icon: night ? BarIcons.sunMaxFill : BarIcons.sunMax,
                        label: context.tr('Night Light'),
                        on: night,
                        onToggle: NightLight.toggle,
                      ),
                    ),
                  if (_hasControl(settings, 'dark'))
                    tile(
                      icon: BarIcons.circleHalf,
                      label: context.tr('Dark Mode'),
                      on: s.dark,
                      onToggle: () => _toggleDark(ref, s.dark),
                    ),
                  if (_hasControl(settings, 'caffeine'))
                    tile(
                      icon: BarIcons.boltFill,
                      label: caf.active && caf.isTimed
                          ? caf.formattedRemaining
                          : context.tr('Caffeine'),
                      on: caf.active,
                      onToggle: () => _toggleCaffeine(ref),
                    ),
                ],
                columns: 3,
                hGap: 10,
                vGap: 12,
              ),
              if (customTiles.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                _ShellCustomTilesStrip(
                  tiles: customTiles,
                  radius: 5,
                  cardBg: tileBg,
                  borderColor: border,
                  onClose: onClose,
                ),
              ],
              if (_hasControl(settings, 'display')) ...<Widget>[
                const SizedBox(height: 16),
                KeyedSubtree(
                  key: _keyFor('display'),
                  child: _SliderRow(
                    icon: BarIcons.sunMaxFill,
                    value: s.brightness ?? 0.5,
                    enabled: s.brightness != null,
                    onChanged: (v) => _setBrightness(ref, v),
                    onChangeEnd: (v) => _setBrightness(ref, v, commit: true),
                    onDetail: () => onOpenPage('display'),
                  ),
                ),
              ],
              if (_hasControl(settings, 'sound')) ...<Widget>[
                const SizedBox(height: 10),
                KeyedSubtree(
                  key: _keyFor('sound'),
                  child: _SliderRow(
                    icon: s.volume <= 0.001
                        ? BarIcons.speakerSlashFill
                        : BarIcons.speaker3Fill,
                    value: s.volume,
                    enabled: s.audible,
                    onIconTap: s.audible ? () => _toggleMute(s.volume) : null,
                    onChangeStart: services.beginVolumeInteraction,
                    onChanged: services.setVolume,
                    onChangeEnd: services.commitVolume,
                    detailIcon: BarIcons.headphones,
                    onDetail: () => onOpenPage('sound'),
                  ),
                ),
              ],
            ],
          ),
        ),
        // Bottom Fluent bar (battery on left, Settings gear on right — real Win11 has no Lock here)
        Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: theme.colors.surfaceContainerLow.withValues(alpha: 0.65),
            border: Border(top: BorderSide(color: border, width: 0.8)),
          ),
          child: Row(
            children: <Widget>[
              if (s.batteryPercent != null) ...<Widget>[
                BarGlyph(
                  s.charging ? BarIcons.boltFill : BarIcons.battery75,
                  size: 14,
                  color: theme.colors.textPrimary,
                ),
                const SizedBox(width: 6),
                Text(
                  '${s.batteryPercent}%',
                  style: BarType.caption.copyWith(
                    fontSize: 12,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ],
              const Spacer(),
              Pressable(
                onTap: onSettings,
                shape: BorderRadius.circular(4),
                wash: true,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: BarGlyph(
                    BarIcons.gear,
                    size: 14,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── 6. KDE Plasma 6 Breeze PlasmoidHeading Flyout ─────────────────────────

  Widget _buildPlasma(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final s = _readState(context, ref);
    final settings = _ccSettings(ref);
    final caf = ref.watch(caffeineProvider);
    final customTiles = _customTiles(settings);
    final accent = style.accent(theme);
    final border = theme.colors.hairline;

    Widget headToolBtn(IconData icon, String tip, VoidCallback onTap) => Tooltip(
      message: tip,
      child: Pressable(
        onTap: onTap,
        shape: BorderRadius.circular(5),
        wash: true,
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          child: BarGlyph(icon, size: 13.5, color: theme.colors.textSecondary),
        ),
      ),
    );

    Widget appletCell({
      required IconData icon,
      required String title,
      required String state,
      required bool on,
      required VoidCallback onToggle,
      VoidCallback? onDetail,
      String? keyId,
    }) {
      final cell = GestureDetector(
        onSecondaryTap: onDetail,
        child: Pressable(
          onTap: onToggle,
          shape: BorderRadius.circular(5),
          child: Container(
            height: 66,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
            decoration: BoxDecoration(
              color: on
                  ? accent.withValues(alpha: 0.16)
                  : theme.colors.surfaceContainerHigh.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: on ? accent : border.withValues(alpha: 0.6),
                width: 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    BarGlyph(
                      icon,
                      size: 17,
                      color: on ? accent : theme.colors.textPrimary,
                    ),
                    if (onDetail != null) ...<Widget>[
                      const SizedBox(width: 2),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onDetail,
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: BarGlyph(
                            BarIcons.chevronRight,
                            size: 9,
                            color: theme.colors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: BarType.caption.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                  ),
                ),
                Text(
                  state,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: BarType.caption.copyWith(
                    fontSize: 9.5,
                    color: on ? accent : theme.colors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return keyId == null ? cell : KeyedSubtree(key: _keyFor(keyId), child: cell);
    }

    final muted = s.volume <= 0.001;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Plasma 6 `PlasmoidHeading`: Status and Notifications title + toolbuttons
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 8),
          decoration: BoxDecoration(
            color: theme.colors.surfaceContainerLow.withValues(alpha: 0.72),
            border: Border(bottom: BorderSide(color: border, width: 1)),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  context.tr('Status and Notifications'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              headToolBtn(BarIcons.gear, context.tr('Settings'), onSettings),
              headToolBtn(BarIcons.lockFill, context.tr('Lock Screen'), () => _lock(ref)),
              headToolBtn(BarIcons.power, context.tr('Shut Down'), () {
                onClose();
                onConfirmPower(SessionPowerAction.powerOff);
              }),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Top quick sliders (`Sound` & `Display`)
              if (_hasControl(settings, 'sound')) ...<Widget>[
                KeyedSubtree(
                  key: _keyFor('sound'),
                  child: _SliderRow(
                    icon: muted ? BarIcons.speakerSlashFill : BarIcons.speaker3Fill,
                    value: s.volume,
                    enabled: s.audible,
                    showPercent: true,
                    onIconTap: s.audible ? () => _toggleMute(s.volume) : null,
                    onChangeStart: services.beginVolumeInteraction,
                    onChanged: services.setVolume,
                    onChangeEnd: services.commitVolume,
                    onDetail: () => onOpenPage('sound'),
                  ),
                ),
                const SizedBox(height: 6),
              ],
              if (_hasControl(settings, 'display')) ...<Widget>[
                KeyedSubtree(
                  key: _keyFor('display'),
                  child: _SliderRow(
                    icon: BarIcons.sunMaxFill,
                    value: s.brightness ?? 0.5,
                    enabled: s.brightness != null,
                    showPercent: true,
                    onChanged: (v) => _setBrightness(ref, v),
                    onChangeEnd: (v) => _setBrightness(ref, v, commit: true),
                    onDetail: () => onOpenPage('display'),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Container(height: 1, color: border),
              const SizedBox(height: 10),
              // 4-column Breeze System Tray Applet Grid
              ..._chunkedGrid(
                <Widget>[
                  if (_hasControl(settings, 'wifi'))
                    appletCell(
                      keyId: 'wifi',
                      icon: s.wifiOn ? BarIcons.wifi : BarIcons.wifiSlash,
                      title: 'Wi-Fi',
                      state: s.wifiLabel,
                      on: s.wifiOn,
                      onToggle: () => _toggleWifi(ref, s.wifiOn),
                      onDetail: () => onOpenPage('wifi'),
                    ),
                  if (_hasControl(settings, 'bluetooth'))
                    appletCell(
                      keyId: 'bluetooth',
                      icon: BarIcons.bluetooth,
                      title: context.tr('Bluetooth'),
                      state: s.btLabel,
                      on: s.btOn,
                      onToggle: () => _toggleBt(ref, s.btAvailable),
                      onDetail: () => onOpenPage('bluetooth'),
                    ),
                  if (_hasControl(settings, 'sound'))
                    appletCell(
                      icon: muted ? BarIcons.speakerSlashFill : BarIcons.speaker3Fill,
                      title: context.tr('Sound'),
                      state: s.audible ? '${(s.volume * 100).round()}%' : '--',
                      on: s.audible && !muted,
                      onToggle: () {
                        if (s.audible) _toggleMute(s.volume);
                      },
                      onDetail: () => onOpenPage('sound'),
                    ),
                  if (_hasControl(settings, 'display'))
                    appletCell(
                      icon: BarIcons.display,
                      title: context.tr('Display'),
                      state: s.brightness != null
                          ? '${(s.brightness! * 100).round()}%'
                          : '--',
                      on: s.brightness != null,
                      onToggle: () => onOpenPage('display'),
                      onDetail: () => onOpenPage('display'),
                    ),
                  if (_hasControl(settings, 'powermode'))
                    appletCell(
                      icon: BarIcons.bolt,
                      title: context.tr('Power Mode'),
                      state: _ShellControlCenterViewState._powerLabel(
                        context,
                        s.powerProfile,
                      ),
                      on: s.powerAvailable &&
                          s.powerProfile != PowerProfile.balanced,
                      onToggle: () => _cyclePower(ref, s),
                    ),
                  if (_hasControl(settings, 'night'))
                    ValueListenableBuilder<bool>(
                      valueListenable: NightLight.enabled,
                      builder: (context, night, _) => appletCell(
                        icon: BarIcons.sunMaxFill,
                        title: context.tr('Night Light'),
                        state: context.tr(night ? 'On' : 'Off'),
                        on: night,
                        onToggle: NightLight.toggle,
                      ),
                    ),
                  if (_hasControl(settings, 'focus'))
                    appletCell(
                      icon: BarIcons.moonFill,
                      title: context.tr('Do Not Disturb'),
                      state: context.tr(s.focus ? 'On' : 'Off'),
                      on: s.focus,
                      onToggle: () => _toggleDnd(ref),
                    ),
                  if (_hasControl(settings, 'dark'))
                    appletCell(
                      icon: BarIcons.circleHalf,
                      title: context.tr('Dark Mode'),
                      state: context.tr(s.dark ? 'On' : 'Off'),
                      on: s.dark,
                      onToggle: () => _toggleDark(ref, s.dark),
                    ),
                  if (_hasControl(settings, 'caffeine'))
                    appletCell(
                      icon: BarIcons.boltFill,
                      title: context.tr('Caffeine'),
                      state: caf.active
                          ? (caf.isTimed
                                ? caf.formattedRemaining
                                : context.tr('Keep Awake'))
                          : context.tr('Off'),
                      on: caf.active,
                      onToggle: () => _toggleCaffeine(ref),
                    ),
                ],
                columns: 4,
                hGap: 6,
                vGap: 6,
              ),
              if (customTiles.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                _ShellCustomTilesStrip(
                  tiles: customTiles,
                  radius: 5,
                  cardBg: theme.colors.surfaceContainerHigh.withValues(alpha: 0.72),
                  borderColor: border.withValues(alpha: 0.6),
                  onClose: onClose,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ── 7. Cutefish Control Center ───────────────────────────────────────────

  Widget _buildCutefish(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final s = _readState(context, ref);
    final settings = _ccSettings(ref);
    final caf = ref.watch(caffeineProvider);
    final customTiles = _customTiles(settings);
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final cardBg = theme.colors.surfaceContainerHigh.withValues(alpha: 0.72);
    final r = style.corner(14);
    final now = DateTime.now();
    final dateStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    Widget cardItem({
      required IconData icon,
      required String label,
      required bool on,
      required VoidCallback onTap,
      VoidCallback? onLongPress,
    }) {
      return GestureDetector(
        onSecondaryTap: onLongPress,
        onLongPress: onLongPress,
        child: Pressable(
          onTap: onTap,
          scale: Pressable.small,
          shape: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: on
                        ? accent
                        : theme.colors.textPrimary.withValues(alpha: 0.09),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: BarGlyph(
                      icon,
                      size: 18,
                      color: on ? onAccent : theme.colors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: BarType.caption.copyWith(
                    fontSize: 11,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget sliderCard({
      required IconData icon,
      required double value,
      required bool enabled,
      VoidCallback? onChangeStart,
      required ValueChanged<double> onChanged,
      ValueChanged<double>? onChangeEnd,
      VoidCallback? onDetail,
    }) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(r),
        ),
        child: _SliderRow(
          icon: icon,
          value: value,
          enabled: enabled,
          onChangeStart: onChangeStart,
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
          onDetail: onDetail,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                context.tr('Control Centre'),
                style: BarType.title.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: theme.colors.textPrimary,
                ),
              ),
              const Spacer(),
              Pressable(
                onTap: onSettings,
                scale: Pressable.small,
                wash: true,
                shape: style.disc(30),
                child: SizedBox(
                  width: 30,
                  height: 30,
                  child: Center(
                    child: BarGlyph(
                      BarIcons.gear,
                      size: 15,
                      color: theme.colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 4-column Cutefish CardItem grid inside a single inner frosted plate
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(r),
            ),
            child: Column(
              children: _chunkedGrid(
                <Widget>[
                  if (_hasControl(settings, 'wifi'))
                    cardItem(
                      icon: s.wifiOn ? BarIcons.wifi : BarIcons.wifiSlash,
                      label: 'Wi-Fi',
                      on: s.wifiOn,
                      onTap: () => _toggleWifi(ref, s.wifiOn),
                      onLongPress: () => onOpenPage('wifi'),
                    ),
                  if (_hasControl(settings, 'bluetooth'))
                    cardItem(
                      icon: BarIcons.bluetooth,
                      label: context.tr('Bluetooth'),
                      on: s.btOn,
                      onTap: () => _toggleBt(ref, s.btAvailable),
                      onLongPress: () => onOpenPage('bluetooth'),
                    ),
                  if (_hasControl(settings, 'dark'))
                    cardItem(
                      icon: BarIcons.circleHalf,
                      label: context.tr('Dark Mode'),
                      on: s.dark,
                      onTap: () => _toggleDark(ref, s.dark),
                    ),
                  if (_hasControl(settings, 'focus'))
                    cardItem(
                      icon: BarIcons.moonFill,
                      label: context.tr('Do Not Disturb'),
                      on: s.focus,
                      onTap: () => _toggleDnd(ref),
                    ),
                  if (_hasControl(settings, 'screenshot'))
                    cardItem(
                      icon: BarIcons.camera,
                      label: context.tr('Screenshot'),
                      on: false,
                      onTap: () => _screenshot(ref),
                    ),
                  if (_hasControl(settings, 'night'))
                    ValueListenableBuilder<bool>(
                      valueListenable: NightLight.enabled,
                      builder: (context, night, _) => cardItem(
                        icon: BarIcons.sunMaxFill,
                        label: context.tr('Night Light'),
                        on: night,
                        onTap: NightLight.toggle,
                      ),
                    ),
                  if (_hasControl(settings, 'powermode'))
                    cardItem(
                      icon: BarIcons.bolt,
                      label: _ShellControlCenterViewState._powerLabel(
                        context,
                        s.powerProfile,
                      ),
                      on: s.powerAvailable &&
                          s.powerProfile != PowerProfile.balanced,
                      onTap: () => _cyclePower(ref, s),
                    ),
                  if (_hasControl(settings, 'caffeine'))
                    cardItem(
                      icon: BarIcons.boltFill,
                      label: caf.active && caf.isTimed
                          ? caf.formattedRemaining
                          : context.tr('Caffeine'),
                      on: caf.active,
                      onTap: () => _toggleCaffeine(ref),
                    ),
                  cardItem(
                    icon: BarIcons.lockFill,
                    label: context.tr('Lock Screen'),
                    on: false,
                    onTap: () => _lock(ref),
                  ),
                ],
                columns: 4,
                hGap: 0,
                vGap: 4,
              ),
            ),
          ),
          if (customTiles.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            _ShellCustomTilesStrip(
              tiles: customTiles,
              radius: r,
              cardBg: cardBg,
              borderColor: theme.colors.hairline.withValues(alpha: 0.35),
              onClose: onClose,
            ),
          ],
          if (_hasControl(settings, 'media')) ...<Widget>[
            const SizedBox(height: 10),
            _DrawerMediaStrip(services: services, radius: r, padBg: cardBg),
          ],
          if (_hasControl(settings, 'display')) ...<Widget>[
            const SizedBox(height: 10),
            sliderCard(
              icon: BarIcons.sunMaxFill,
              value: s.brightness ?? 0.5,
              enabled: s.brightness != null,
              onChanged: (v) => _setBrightness(ref, v),
              onChangeEnd: (v) => _setBrightness(ref, v, commit: true),
              onDetail: () => onOpenPage('display'),
            ),
          ],
          if (_hasControl(settings, 'sound')) ...<Widget>[
            const SizedBox(height: 8),
            sliderCard(
              icon: s.volume <= 0.001
                  ? BarIcons.speakerSlashFill
                  : BarIcons.speaker3Fill,
              value: s.volume,
              enabled: s.audible,
              onChangeStart: services.beginVolumeInteraction,
              onChanged: services.setVolume,
              onChangeEnd: services.commitVolume,
              onDetail: () => onOpenPage('sound'),
            ),
          ],
          const SizedBox(height: 10),
          // Footer: Date on left, Battery percentage on right
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: <Widget>[
                Text(
                  dateStr,
                  style: BarType.caption.copyWith(
                    fontSize: 12,
                    color: theme.colors.textSecondary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                const Spacer(),
                if (s.batteryPercent != null) ...<Widget>[
                  BarGlyph(
                    s.charging ? BarIcons.boltFill : BarIcons.battery75,
                    size: 14,
                    color: s.charging ? accent : theme.colors.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${s.batteryPercent}%',
                    style: BarType.caption.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: theme.colors.textPrimary,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Inline GNOME Adwaita `QuickToggleMenu` network/device accordion inside Quick
/// Settings (`gnome-shell/js/ui/quickSettings.js`).
class _GnomeInlineQuickMenu extends ConsumerWidget {
  const _GnomeInlineQuickMenu({
    required this.kind,
    required this.onOpenPage,
    required this.onJoinNetwork,
  });

  final String? kind;
  final ValueChanged<String> onOpenPage;
  final ValueChanged<WifiNetwork>? onJoinNetwork;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (kind == null) return const SizedBox.shrink();
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final bg = theme.colors.surfaceContainerHigh;
    final border = theme.colors.hairline;

    if (kind == 'wifi') {
      final state = ref.watch(networkConnectivityProvider);
      final controller = ref.read(networkConnectivityProvider.notifier);
      final nets = state.snapshot.networks
          .where((n) => n.ssid.isNotEmpty)
          .take(4)
          .toList();
      return _cardShell(
        context: context,
        theme: theme,
        bg: bg,
        border: border,
        title: 'Wi-Fi',
        actionLabel: context.tr('All Networks'),
        onAction: () => onOpenPage('wifi'),
        children: <Widget>[
          if (!state.snapshot.wirelessEnabled)
            _emptyLine(theme, context.tr('Off'))
          else if (nets.isEmpty)
            _emptyLine(theme, context.tr('No networks found'))
          else
            for (final n in nets)
              _rowBtn(
                theme: theme,
                icon: BarIcons.wifi,
                label: n.ssid,
                trailing: n.connected
                    ? BarGlyph(BarIcons.checkmark, size: 13, color: accent)
                    : null,
                onTap: () {
                  if (n.connected) {
                    controller.disconnect(n);
                  } else if (n.saved || !n.security.requiresPassword) {
                    controller.connect(n);
                  } else {
                    (onJoinNetwork ?? (_) => onOpenPage('wifi'))(n);
                  }
                },
              ),
        ],
      );
    }

    final bt = ref.watch(bluetoothProvider);
    final controller = ref.read(bluetoothProvider.notifier);
    final paired =
        bt.devices.where((d) => d.name.isNotEmpty && d.paired).take(4).toList();
    return _cardShell(
      context: context,
      theme: theme,
      bg: bg,
      border: border,
      title: context.tr('Bluetooth'),
      actionLabel: context.tr('Bluetooth Settings'),
      onAction: () => onOpenPage('bluetooth'),
      children: <Widget>[
        if (!bt.available || !bt.powered)
          _emptyLine(theme, context.tr('Off'))
        else if (paired.isEmpty)
          _emptyLine(theme, context.tr('No paired devices'))
        else
          for (final d in paired)
            _rowBtn(
              theme: theme,
              icon: BarIcons.bluetooth,
              label: d.name,
              trailing: d.connected
                  ? BarGlyph(BarIcons.checkmark, size: 13, color: accent)
                  : null,
              onTap: () => controller.toggleConnection(d),
            ),
      ],
    );
  }

  Widget _emptyLine(ShellThemeData theme, String label) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    child: Text(
      label,
      style: BarType.caption.copyWith(color: theme.colors.textSecondary),
    ),
  );

  Widget _rowBtn({
    required ShellThemeData theme,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Widget? trailing,
  }) => Pressable(
    onTap: onTap,
    shape: BorderRadius.circular(10),
    wash: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(
        children: <Widget>[
          BarGlyph(icon, size: 14, color: theme.colors.textPrimary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.menuRow.copyWith(
                fontSize: 12,
                color: theme.colors.textPrimary,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    ),
  );

  Widget _cardShell({
    required BuildContext context,
    required ShellThemeData theme,
    required Color bg,
    required Color border,
    required String title,
    required String actionLabel,
    required VoidCallback onAction,
    required List<Widget> children,
  }) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border.withValues(alpha: 0.45), width: 0.8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    style: BarType.title.copyWith(
                      fontSize: 12,
                      color: theme.colors.textPrimary,
                    ),
                  ),
                ),
                Pressable(
                  onTap: onAction,
                  shape: BorderRadius.circular(8),
                  wash: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Text(
                      actionLabel,
                      style: BarType.caption.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: KitStyle.of(context).accent(theme),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(height: 1, color: border.withValues(alpha: 0.4)),
          const SizedBox(height: 4),
          ...children,
        ],
      ),
    ),
  );
}
