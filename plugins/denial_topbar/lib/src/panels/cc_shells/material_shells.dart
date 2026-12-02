part of '../control_center_shells.dart';

/// Material & Drawer Control Centres: Material 3, Noctalia, Caelestia, and Ax-Shell.
extension _MaterialShells on _ShellControlCenterViewState {
  // ── 4. Material 3 Control Center ─────────────────────────────────────────

  Widget _buildMaterial(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final s = _readState(context, ref);
    final settings = _ccSettings(ref);
    final caf = ref.watch(caffeineProvider);
    final customTiles = _customTiles(settings);
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final cardBg = theme.colors.surfaceContainerHigh;
    final dark = theme.brightness == Brightness.dark;

    Widget m3CircleBtn(IconData icon, String tip, VoidCallback onTap) => Tooltip(
      message: tip,
      child: Pressable(
        onTap: onTap,
        shape: BorderRadius.circular(17),
        child: Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(17),
          ),
          child: BarGlyph(icon, size: 15, color: theme.colors.textPrimary),
        ),
      ),
    );

    Widget sliderBox({
      required String keyId,
      required IconData icon,
      required double value,
      required bool enabled,
      required ValueChanged<double> onChanged,
      VoidCallback? onChangeStart,
      ValueChanged<double>? onChangeEnd,
      VoidCallback? onIconTap,
    }) => Expanded(
      child: KeyedSubtree(
        key: _keyFor(keyId),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: <Widget>[
              Pressable(
                onTap: onIconTap,
                shape: BorderRadius.circular(16),
                child: Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: BarGlyph(
                    icon,
                    size: 14,
                    color: enabled ? accent : theme.colors.textTertiary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: MacSlider(
                  value: value,
                  enabled: enabled,
                  height: 22,
                  onChangeStart: onChangeStart,
                  onChanged: onChanged,
                  onChangeEnd: onChangeEnd,
                ),
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );

    // Expandable M3 tile: dark card body in both states; only the 36px
    // left icon circle fills with `#d0bcff` accent when active.
    Widget dmsTile({
      required IconData icon,
      required String title,
      required String subtitle,
      required bool on,
      required VoidCallback onToggle,
      VoidCallback? onDetail,
      String? keyId,
    }) {
      final circleBg = on
          ? accent
          : theme.colors.textPrimary.withValues(alpha: dark ? 0.10 : 0.08);
      final circleFg = on ? onAccent : theme.colors.textPrimary;
      final card = Container(
        height: 58,
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Pressable(
                onTap: onToggle,
                shape: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.only(left: 10, right: 4),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: circleBg,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        alignment: Alignment.center,
                        child: BarGlyph(icon, size: 16, color: circleFg),
                      ),
                      const SizedBox(width: 10),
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
                                color: theme.colors.textPrimary,
                              ),
                            ),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BarType.caption.copyWith(
                                fontSize: 10.5,
                                color: theme.colors.textSecondary,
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
            if (onDetail != null)
              Pressable(
                onTap: onDetail,
                shape: const BorderRadius.horizontal(
                  right: Radius.circular(18),
                ),
                child: SizedBox(
                  width: 28,
                  height: 58,
                  child: Center(
                    child: BarGlyph(
                      BarIcons.chevronRight,
                      size: 11,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
      return keyId == null ? card : KeyedSubtree(key: _keyFor(keyId), child: card);
    }

    Widget compactPill(IconData icon, String label, bool on, VoidCallback onTap) =>
        Tooltip(
          message: label,
          child: Pressable(
            onTap: onTap,
            shape: BorderRadius.circular(18),
            child: Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: on ? accent : cardBg,
                borderRadius: BorderRadius.circular(17),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  BarGlyph(
                    icon,
                    size: 13.5,
                    color: on ? onAccent : theme.colors.textPrimary,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.caption.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: on ? onAccent : theme.colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Row 1: Header (avatar + user@host + OS/uptime meta + 3 circle buttons)
          Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(18),
                ),
                alignment: Alignment.center,
                child: BarGlyph(BarIcons.person, size: 17, color: onAccent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      _ShellControlCenterViewState._userHost,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.title.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: theme.colors.textPrimary,
                      ),
                    ),
                    Text(
                      'DenialOS · ${_ShellControlCenterViewState._powerLabel(context, s.powerProfile)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.caption.copyWith(
                        fontSize: 10.5,
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              m3CircleBtn(BarIcons.gear, context.tr('Settings'), onSettings),
              const SizedBox(width: 6),
              m3CircleBtn(BarIcons.lockFill, context.tr('Lock Screen'), () => _lock(ref)),
              const SizedBox(width: 6),
              m3CircleBtn(BarIcons.power, context.tr('Shut Down'), () {
                onClose();
                onConfirmPower(SessionPowerAction.powerOff);
              }),
            ],
          ),
          if (_hasControl(settings, 'display') ||
              _hasControl(settings, 'sound')) ...<Widget>[
            const SizedBox(height: 12),
            // Row 2: Side-by-Side Expressive Sliders (`Sun + Brightness` | `Speaker + Volume`)
            Row(
              children: <Widget>[
                if (_hasControl(settings, 'display'))
                  sliderBox(
                    keyId: 'display',
                    icon: BarIcons.sunMaxFill,
                    value: s.brightness ?? 0.5,
                    enabled: s.brightness != null,
                    onIconTap: () => onOpenPage('display'),
                    onChanged: (v) => _setBrightness(ref, v),
                    onChangeEnd: (v) => _setBrightness(ref, v, commit: true),
                  ),
                if (_hasControl(settings, 'display') &&
                    _hasControl(settings, 'sound'))
                  const SizedBox(width: 8),
                if (_hasControl(settings, 'sound'))
                  sliderBox(
                    keyId: 'sound',
                    icon: s.volume <= 0.001
                        ? BarIcons.speakerSlashFill
                        : BarIcons.speaker3Fill,
                    value: s.volume,
                    enabled: s.audible,
                    onIconTap: s.audible ? () => _toggleMute(s.volume) : null,
                    onChangeStart: services.beginVolumeInteraction,
                    onChanged: services.setVolume,
                    onChangeEnd: services.commitVolume,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          // Rows 3–4: 2-col Expandable M3 Tiles
          ..._chunkedGrid(
            <Widget>[
              if (_hasControl(settings, 'wifi'))
                dmsTile(
                  keyId: 'wifi',
                  icon: s.wifiOn ? BarIcons.wifi : BarIcons.wifiSlash,
                  title: 'Wi-Fi',
                  subtitle: s.wifiLabel,
                  on: s.wifiOn,
                  onToggle: () => _toggleWifi(ref, s.wifiOn),
                  onDetail: () => onOpenPage('wifi'),
                ),
              if (_hasControl(settings, 'bluetooth'))
                dmsTile(
                  keyId: 'bluetooth',
                  icon: BarIcons.bluetooth,
                  title: context.tr('Bluetooth'),
                  subtitle: s.btLabel,
                  on: s.btOn,
                  onToggle: () => _toggleBt(ref, s.btAvailable),
                  onDetail: () => onOpenPage('bluetooth'),
                ),
              if (_hasControl(settings, 'sound'))
                dmsTile(
                  icon: s.volume <= 0.001
                      ? BarIcons.speakerSlashFill
                      : BarIcons.speaker3Fill,
                  title: context.tr('Sound'),
                  subtitle: s.audible ? '${(s.volume * 100).round()}%' : '--',
                  on: s.audible && s.volume > 0.001,
                  onToggle: () {
                    if (s.audible) _toggleMute(s.volume);
                  },
                  onDetail: () => onOpenPage('sound'),
                ),
              if (_hasControl(settings, 'display'))
                dmsTile(
                  icon: BarIcons.display,
                  title: context.tr('Display'),
                  subtitle: s.brightness != null
                      ? '${(s.brightness! * 100).round()}%'
                      : '--',
                  on: s.brightness != null,
                  onToggle: () => onOpenPage('display'),
                  onDetail: () => onOpenPage('display'),
                ),
            ],
            columns: 2,
            hGap: 8,
            vGap: 8,
          ),
          // Row 5: compact accent pill toggles
          ...() {
            final pills = <Widget>[
              if (_hasControl(settings, 'dark'))
                compactPill(
                  BarIcons.circleHalf,
                  context.tr('Dark Mode'),
                  s.dark,
                  () => _toggleDark(ref, s.dark),
                ),
              if (_hasControl(settings, 'focus'))
                compactPill(
                  BarIcons.moonFill,
                  context.tr('Focus'),
                  s.focus,
                  () => _toggleDnd(ref),
                ),
              if (_hasControl(settings, 'night'))
                ValueListenableBuilder<bool>(
                  valueListenable: NightLight.enabled,
                  builder: (context, night, _) => compactPill(
                    BarIcons.sunMaxFill,
                    context.tr('Night Light'),
                    night,
                    NightLight.toggle,
                  ),
                ),
              if (_hasControl(settings, 'caffeine'))
                compactPill(
                  BarIcons.boltFill,
                  caf.active && caf.isTimed
                      ? caf.formattedRemaining
                      : context.tr('Caffeine'),
                  caf.active,
                  () => _toggleCaffeine(ref),
                ),
              if (_hasControl(settings, 'screenshot'))
                compactPill(
                  BarIcons.camera,
                  context.tr('Screenshot'),
                  false,
                  () => _screenshot(ref),
                ),
            ];
            if (pills.isEmpty) return const <Widget>[];
            return <Widget>[
              const SizedBox(height: 10),
              ..._chunkedGrid(
                pills,
                columns: math.min(4, pills.length),
                hGap: 6,
                vGap: 6,
              ),
            ];
          }(),
          if (customTiles.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            _ShellCustomTilesStrip(
              tiles: customTiles,
              radius: 18,
              cardBg: cardBg,
              borderColor: theme.colors.hairline.withValues(alpha: 0.35),
              onClose: onClose,
            ),
          ],
          const SizedBox(height: 10),
          // Row 6: Footer (`Power Mode` + `Battery %` + `Settings`)
          Row(
            children: <Widget>[
              if (_hasControl(settings, 'powermode')) ...<Widget>[
                Pressable(
                  onTap: () => _cyclePower(ref, s),
                  shape: BorderRadius.circular(14),
                  child: Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        BarGlyph(BarIcons.bolt, size: 12.5, color: accent),
                        const SizedBox(width: 5),
                        Text(
                          _ShellControlCenterViewState._powerLabel(
                            context,
                            s.powerProfile,
                          ),
                          style: BarType.caption.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: theme.colors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              if (s.batteryPercent != null)
                Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      BarGlyph(
                        s.charging ? BarIcons.boltFill : BarIcons.battery75,
                        size: 12.5,
                        color: theme.colors.textPrimary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${s.batteryPercent}%',
                        style: BarType.caption.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: theme.colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              const Spacer(),
              m3CircleBtn(BarIcons.gear, context.tr('Settings'), onSettings),
            ],
          ),
        ],
      ),
    );
  }

  // ── 8. Noctalia Sidebar + Bento Home ─────────────────────────────────────

  Widget _buildNoctalia(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final s = _readState(context, ref);
    final settings = _ccSettings(ref);
    final caf = ref.watch(caffeineProvider);
    final customTiles = _customTiles(settings);
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final r = style.corner(14);
    final cardBg = theme.colors.surfaceContainerHigh;

    Widget railBtn(IconData icon, VoidCallback? onTap, {bool active = false}) =>
        Pressable(
          onTap: onTap,
          scale: Pressable.small,
          shape: BorderRadius.circular(10),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: active ? accent : const Color(0x00000000),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: BarGlyph(
                icon,
                size: 15,
                color: active ? onAccent : theme.colors.textSecondary,
              ),
            ),
          ),
        );

    Widget shortcutTile(
      IconData icon,
      String label,
      bool on,
      VoidCallback onTap, {
      VoidCallback? onDetail,
    }) => GestureDetector(
      onSecondaryTap: onDetail,
      child: Pressable(
        onTap: onTap,
        scale: Pressable.small,
        shape: BorderRadius.circular(r),
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          decoration: BoxDecoration(
            color: on ? accent : cardBg,
            borderRadius: BorderRadius.circular(r),
            border: Border.all(
              color: on
                  ? accent
                  : theme.colors.hairline.withValues(alpha: 0.45),
              width: 0.8,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              BarGlyph(
                icon,
                size: 16,
                color: on ? onAccent : theme.colors.textPrimary,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BarType.caption.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: on ? onAccent : theme.colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final userName = _ShellControlCenterViewState._userHost.split('@').first;

    Widget headerBtn(IconData icon, VoidCallback onTap) => Pressable(
      onTap: onTap,
      scale: Pressable.small,
      shape: BorderRadius.circular(9),
      child: Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: theme.colors.hairline.withValues(alpha: 0.5),
            width: 0.8,
          ),
        ),
        child: BarGlyph(icon, size: 13, color: theme.colors.textPrimary),
      ),
    );

    Widget noctaliaPane() {
      if (_noctaliaTab == 1) {
        return WifiPopover(
          onJoin: onJoinNetwork ?? (_) => onOpenPage('wifi'),
          onSettings: () => openSettingsPage(KitSystemSettingsPages.wifi),
          onBack: () => _mutate(() => _noctaliaTab = 0),
        );
      }
      if (_noctaliaTab == 2) {
        return BluetoothPopover(
          onSettings: () => openSettingsPage(KitSystemSettingsPages.bluetooth),
          onBack: () => _mutate(() => _noctaliaTab = 0),
        );
      }
      if (_noctaliaTab == 3) {
        return SoundPopover(
          services: services,
          onSettings: () => openSettingsPage(KitSystemSettingsPages.sound),
          onBack: () => _mutate(() => _noctaliaTab = 0),
        );
      }
      if (_noctaliaTab == 4) {
        return DisplayPopover(
          output: output,
          onSettings: () => openSettingsPage(KitSystemSettingsPages.displays),
          onBack: () => _mutate(() => _noctaliaTab = 0),
        );
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Home header (`Home` + Settings, Power, Close)
          Row(
            children: <Widget>[
              Text(
                context.tr('Home'),
                style: BarType.title.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
              const Spacer(),
              headerBtn(BarIcons.gear, onSettings),
              const SizedBox(width: 5),
              headerBtn(BarIcons.power, () {
                onClose();
                onConfirmPower(SessionPowerAction.powerOff);
              }),
              const SizedBox(width: 5),
              headerBtn(BarIcons.xmark, onClose),
            ],
          ),
          const SizedBox(height: 8),
          // Profile Hero Banner Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[accent.withValues(alpha: 0.22), cardBg],
              ),
              borderRadius: BorderRadius.circular(r),
              border: Border.all(
                color: theme.colors.hairline.withValues(alpha: 0.45),
                width: 0.8,
              ),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent.withValues(alpha: 0.18),
                    border: Border.all(color: accent, width: 2),
                  ),
                  alignment: Alignment.center,
                  child: BarGlyph(BarIcons.person, size: 20, color: accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.title.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: theme.colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        _ShellControlCenterViewState._userHost,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          fontSize: 10.5,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        s.batteryPercent != null
                            ? '${s.batteryPercent}%${s.charging ? ' · +' : ''} · ${_ShellControlCenterViewState._powerLabel(context, s.powerProfile)}'
                            : _ShellControlCenterViewState._powerLabel(
                                context,
                                s.powerProfile,
                              ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          fontSize: 10,
                          color: theme.colors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // Height-balanced 2-col Bento: Left (Media + Clock & Weather) | Right (2×3 tiles)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (_hasControl(settings, 'media')) ...<Widget>[
                      _DrawerMediaStrip(
                        services: services,
                        radius: r,
                        padBg: cardBg,
                        compact: true,
                      ),
                      const SizedBox(height: 8),
                    ],
                    Consumer(
                      builder: (context, innerRef, _) {
                        final (h, m, y, mo, d) = innerRef.watch(
                          clockProvider.select((async) {
                            final t = async.value ?? DateTime.now();
                            return (t.hour, t.minute, t.year, t.month, t.day);
                          }),
                        );
                        final hh = h.toString().padLeft(2, '0');
                        final mm = m.toString().padLeft(2, '0');
                        final date = DateTime(y, mo, d);
                        final w = _weather;
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(r),
                            border: Border.all(
                              color: theme.colors.hairline.withValues(
                                alpha: 0.45,
                              ),
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            children: <Widget>[
                              Text(
                                '$hh:$mm',
                                style: BarType.title.copyWith(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                  fontFeatures: const <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Text(
                                      calendarDayLabel(context, date),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: BarType.caption.copyWith(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: theme.colors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      w == null
                                          ? _ShellControlCenterViewState
                                                ._userHost
                                          : '${w.city} · ${w.tempC}°C',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: BarType.caption.copyWith(
                                        fontSize: 10,
                                        color: theme.colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: Column(
                  children: _chunkedGrid(
                    <Widget>[
                      if (_hasControl(settings, 'wifi'))
                        shortcutTile(
                          s.wifiOn ? BarIcons.wifi : BarIcons.wifiSlash,
                          'Wi-Fi',
                          s.wifiOn,
                          () => _toggleWifi(ref, s.wifiOn),
                          onDetail: () => _mutate(() => _noctaliaTab = 1),
                        ),
                      if (_hasControl(settings, 'bluetooth'))
                        shortcutTile(
                          BarIcons.bluetooth,
                          context.tr('Bluetooth'),
                          s.btOn,
                          () => _toggleBt(ref, s.btAvailable),
                          onDetail: () => _mutate(() => _noctaliaTab = 2),
                        ),
                      if (_hasControl(settings, 'focus'))
                        shortcutTile(
                          BarIcons.moonFill,
                          context.tr('Focus'),
                          s.focus,
                          () => _toggleDnd(ref),
                        ),
                      if (_hasControl(settings, 'night'))
                        ValueListenableBuilder<bool>(
                          valueListenable: NightLight.enabled,
                          builder: (context, night, _) => shortcutTile(
                            BarIcons.sunMaxFill,
                            context.tr('Night Light'),
                            night,
                            NightLight.toggle,
                          ),
                        ),
                      if (_hasControl(settings, 'dark'))
                        shortcutTile(
                          BarIcons.circleHalf,
                          context.tr('Dark Mode'),
                          s.dark,
                          () => _toggleDark(ref, s.dark),
                        ),
                      if (_hasControl(settings, 'powermode'))
                        shortcutTile(
                          BarIcons.bolt,
                          _ShellControlCenterViewState._powerLabel(
                            context,
                            s.powerProfile,
                          ),
                          s.powerAvailable &&
                              s.powerProfile != PowerProfile.balanced,
                          () => _cyclePower(ref, s),
                        ),
                      if (_hasControl(settings, 'caffeine'))
                        shortcutTile(
                          BarIcons.boltFill,
                          caf.active && caf.isTimed
                              ? caf.formattedRemaining
                              : context.tr('Caffeine'),
                          caf.active,
                          () => _toggleCaffeine(ref),
                        ),
                    ],
                    columns: 2,
                    hGap: 6,
                    vGap: 6,
                  ),
                ),
              ),
            ],
          ),
          if (customTiles.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            _ShellCustomTilesStrip(
              tiles: customTiles,
              radius: r,
              cardBg: cardBg,
              borderColor: theme.colors.hairline.withValues(alpha: 0.35),
              onClose: onClose,
            ),
          ],
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Interactive left vertical icon rail (`0: Home .. 4: Display`)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(r),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                railBtn(
                  BarIcons.squareGrid,
                  () => _mutate(() => _noctaliaTab = 0),
                  active: _noctaliaTab == 0,
                ),
                const SizedBox(height: 6),
                railBtn(
                  BarIcons.wifi,
                  () => _mutate(() => _noctaliaTab = 1),
                  active: _noctaliaTab == 1,
                ),
                const SizedBox(height: 6),
                railBtn(
                  BarIcons.bluetooth,
                  () => _mutate(() => _noctaliaTab = 2),
                  active: _noctaliaTab == 2,
                ),
                const SizedBox(height: 6),
                railBtn(
                  BarIcons.speaker3Fill,
                  () => _mutate(() => _noctaliaTab = 3),
                  active: _noctaliaTab == 3,
                ),
                const SizedBox(height: 6),
                railBtn(
                  BarIcons.sunMaxFill,
                  () => _mutate(() => _noctaliaTab = 4),
                  active: _noctaliaTab == 4,
                ),
                const SizedBox(height: 12),
                railBtn(BarIcons.gear, onSettings),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: noctaliaPane()),
        ],
      ),
    );
  }

  // ── 9. Caelestia Utilities Drawer ────────────────────────────────────────

  Widget _buildCaelestia(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final s = _readState(context, ref);
    final settings = _ccSettings(ref);
    final caf = ref.watch(caffeineProvider);
    final customTiles = _customTiles(settings);
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final r = style.corner(18);
    final padBg = theme.colors.surfaceContainerHigh;

    Widget pillToggle(
      IconData icon,
      bool on,
      VoidCallback onTap, {
      VoidCallback? onDetail,
      String? tooltip,
    }) {
      final btn = GestureDetector(
        onSecondaryTap: onDetail,
        child: Pressable(
          onTap: onTap,
          scale: Pressable.small,
          shape: BorderRadius.circular(20),
          child: Container(
            height: 40,
            decoration: BoxDecoration(
              color: on ? accent : padBg,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Center(
              child: BarGlyph(
                icon,
                size: 16,
                color: on ? onAccent : theme.colors.textPrimary,
              ),
            ),
          ),
        ),
      );
      return tooltip == null ? btn : Tooltip(message: tooltip, child: btn);
    }

    Widget tabItem(int index, IconData icon, String label) {
      final selected = _caelestiaTab == index;
      return Expanded(
        child: Pressable(
          onTap: () => _mutate(() => _caelestiaTab = index),
          scale: Pressable.small,
          shape: BorderRadius.circular(10),
          child: Container(
            height: 36,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected ? accent : const Color(0x00000000),
                  width: 2.5,
                ),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                BarGlyph(
                  icon,
                  size: 13,
                  color: selected ? accent : theme.colors.textSecondary,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.caption.copyWith(
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? accent : theme.colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget perfMeter(String label, double ratio) {
      final pct = (ratio.clamp(0.0, 1.0) * 100).round();
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: padBg,
          borderRadius: BorderRadius.circular(r),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  label,
                  style: BarType.caption.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                  ),
                ),
                const Spacer(),
                Text(
                  '$pct%',
                  style: BarType.caption.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            Container(
              height: 8,
              decoration: BoxDecoration(
                color: theme.colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(4),
              ),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: ratio.clamp(0.04, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final w = _weather;

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Caelestia 4-Tab Header with `#ffb0ca` underline
          Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: theme.colors.hairline, width: 1),
              ),
            ),
            child: Row(
              children: <Widget>[
                tabItem(0, BarIcons.squareGrid, context.tr('Dashboard')),
                tabItem(1, BarIcons.playFill, context.tr('Media')),
                tabItem(2, BarIcons.bolt, context.tr('Performance')),
                tabItem(3, BarIcons.sunMaxFill, context.tr('Weather')),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_caelestiaTab == 1) ...<Widget>[
            if (_hasControl(settings, 'media')) ...<Widget>[
              _DrawerMediaStrip(services: services, radius: r, padBg: padBg),
              const SizedBox(height: 10),
            ],
            if (_hasControl(settings, 'sound') ||
                _hasControl(settings, 'display'))
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: padBg,
                  borderRadius: BorderRadius.circular(r),
                ),
                child: Column(
                  children: <Widget>[
                    if (_hasControl(settings, 'sound'))
                      _SliderRow(
                        icon: s.volume <= 0.001
                            ? BarIcons.speakerSlashFill
                            : BarIcons.speaker3Fill,
                        value: s.volume,
                        enabled: s.audible,
                        height: 24,
                        onChangeStart: services.beginVolumeInteraction,
                        onChanged: services.setVolume,
                        onChangeEnd: services.commitVolume,
                        onDetail: () => onOpenPage('sound'),
                      ),
                    if (_hasControl(settings, 'sound') &&
                        _hasControl(settings, 'display'))
                      const SizedBox(height: 8),
                    if (_hasControl(settings, 'display'))
                      _SliderRow(
                        icon: BarIcons.sunMaxFill,
                        value: s.brightness ?? 0.5,
                        enabled: s.brightness != null,
                        height: 24,
                        onChanged: (v) => _setBrightness(ref, v),
                        onChangeEnd: (v) => _setBrightness(ref, v, commit: true),
                        onDetail: () => onOpenPage('display'),
                      ),
                  ],
                ),
              ),
          ] else if (_caelestiaTab == 2) ...<Widget>[
            perfMeter('CPU', _cpuLoad),
            const SizedBox(height: 8),
            perfMeter('RAM', _ramLoad),
            if (s.batteryPercent != null) ...<Widget>[
              const SizedBox(height: 8),
              perfMeter(context.tr('Battery'), s.batteryPercent! / 100.0),
            ],
            const SizedBox(height: 10),
            Pressable(
              onTap: () => _cyclePower(ref, s),
              shape: BorderRadius.circular(r),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: padBg,
                  borderRadius: BorderRadius.circular(r),
                ),
                child: Row(
                  children: <Widget>[
                    BarGlyph(BarIcons.bolt, size: 14, color: accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr('Power Mode'),
                        style: BarType.caption.copyWith(
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ),
                    Text(
                      _ShellControlCenterViewState._powerLabel(context, s.powerProfile),
                      style: BarType.title.copyWith(
                        fontSize: 12,
                        color: theme.colors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else if (_caelestiaTab == 3) ...<Widget>[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: padBg,
                borderRadius: BorderRadius.circular(r),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      BarGlyph(w?.icon ?? BarIcons.sunMax, size: 28, color: accent),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              w?.city ?? context.tr('Weather'),
                              style: BarType.title.copyWith(
                                fontSize: 14,
                                color: theme.colors.textPrimary,
                              ),
                            ),
                            Text(
                              w == null
                                  ? context.tr('Offline')
                                  : '${context.tr(w.condition)} · H:${w.highC}° L:${w.lowC}°',
                              style: BarType.caption.copyWith(
                                color: theme.colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        w == null ? '--°' : '${w.tempC}°C',
                        style: BarType.title.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                  if (w != null) ...<Widget>[
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Text(
                          '${context.tr('Humidity')}: ${w.humidity}%',
                          style: BarType.caption.copyWith(
                            color: theme.colors.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Text(
                          '${context.tr('Wind')}: ${w.windKmh} km/h',
                          style: BarType.caption.copyWith(
                            color: theme.colors.textSecondary,
                          ),
                        ),
                        const Spacer(),
                        Pressable(
                          onTap: () => _loadWeather(force: true),
                          shape: BorderRadius.circular(10),
                          wash: true,
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: BarGlyph(
                              BarIcons.arrowClockwise,
                              size: 13,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ] else ...<Widget>[
            // Tab 0 (Dashboard Bento): Weather mini + User/Session; DateTime + Calendar
            Row(
              children: <Widget>[
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: padBg,
                      borderRadius: BorderRadius.circular(r),
                    ),
                    child: Row(
                      children: <Widget>[
                        BarGlyph(w?.icon ?? BarIcons.sunMax, size: 22, color: accent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                w == null ? '--°C' : '${w.tempC}°C',
                                style: BarType.title.copyWith(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: theme.colors.textPrimary,
                                ),
                              ),
                              Text(
                                w?.city ?? context.tr('Weather'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BarType.caption.copyWith(
                                  fontSize: 10.5,
                                  color: theme.colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: padBg,
                      borderRadius: BorderRadius.circular(r),
                    ),
                    child: Row(
                      children: <Widget>[
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: accent,
                            borderRadius: BorderRadius.circular(15),
                          ),
                          alignment: Alignment.center,
                          child: BarGlyph(BarIcons.person, size: 14, color: onAccent),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _ShellControlCenterViewState._userHost.split('@').first,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BarType.title.copyWith(
                              fontSize: 12,
                              color: theme.colors.textPrimary,
                            ),
                          ),
                        ),
                        Pressable(
                          onTap: () => _lock(ref),
                          shape: BorderRadius.circular(10),
                          wash: true,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: BarGlyph(
                              BarIcons.lockFill,
                              size: 13,
                              color: theme.colors.textSecondary,
                            ),
                          ),
                        ),
                        Pressable(
                          onTap: () {
                            onClose();
                            onConfirmPower(SessionPowerAction.powerOff);
                          },
                          shape: BorderRadius.circular(10),
                          wash: true,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: BarGlyph(
                              BarIcons.power,
                              size: 13,
                              color: theme.colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  flex: 2,
                  child: Consumer(
                    builder: (context, innerRef, _) {
                      final (h, m, y, mo, d) = innerRef.watch(
                        clockProvider.select((async) {
                          final t = async.value ?? DateTime.now();
                          return (t.hour, t.minute, t.year, t.month, t.day);
                        }),
                      );
                      final hh = h.toString().padLeft(2, '0');
                      final mm = m.toString().padLeft(2, '0');
                      final date = DateTime(y, mo, d);
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: padBg,
                          borderRadius: BorderRadius.circular(r),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '$hh:$mm',
                              style: BarType.title.copyWith(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: accent,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              calendarDayLabel(context, date),
                              style: BarType.caption.copyWith(
                                fontSize: 11,
                                color: theme.colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: padBg,
                      borderRadius: BorderRadius.circular(r),
                    ),
                    child: const CompactMonthCalendar(),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          // Signature Caelestia M3 pill toggle button row
          () {
            final pills = <Widget>[
              if (_hasControl(settings, 'wifi'))
                pillToggle(
                  s.wifiOn ? BarIcons.wifi : BarIcons.wifiSlash,
                  s.wifiOn,
                  () => _toggleWifi(ref, s.wifiOn),
                  onDetail: () => onOpenPage('wifi'),
                  tooltip: 'Wi-Fi',
                ),
              if (_hasControl(settings, 'bluetooth'))
                pillToggle(
                  BarIcons.bluetooth,
                  s.btOn,
                  () => _toggleBt(ref, s.btAvailable),
                  onDetail: () => onOpenPage('bluetooth'),
                  tooltip: context.tr('Bluetooth'),
                ),
              if (_hasControl(settings, 'focus'))
                pillToggle(
                  BarIcons.moonFill,
                  s.focus,
                  () => _toggleDnd(ref),
                  tooltip: context.tr('Focus'),
                ),
              if (_hasControl(settings, 'night'))
                ValueListenableBuilder<bool>(
                  valueListenable: NightLight.enabled,
                  builder: (context, night, _) => pillToggle(
                    BarIcons.sunMaxFill,
                    night,
                    NightLight.toggle,
                    tooltip: context.tr('Night Light'),
                  ),
                ),
              if (_hasControl(settings, 'dark'))
                pillToggle(
                  BarIcons.circleHalf,
                  s.dark,
                  () => _toggleDark(ref, s.dark),
                  tooltip: context.tr('Dark Mode'),
                ),
              if (_hasControl(settings, 'caffeine'))
                pillToggle(
                  BarIcons.boltFill,
                  caf.active,
                  () => _toggleCaffeine(ref),
                  tooltip: caf.active && caf.isTimed
                      ? caf.formattedRemaining
                      : context.tr('Caffeine'),
                ),
              if (_hasControl(settings, 'powermode'))
                pillToggle(
                  BarIcons.bolt,
                  s.powerAvailable && s.powerProfile != PowerProfile.balanced,
                  () => _cyclePower(ref, s),
                  tooltip: _ShellControlCenterViewState._powerLabel(
                    context,
                    s.powerProfile,
                  ),
                ),
              if (_hasControl(settings, 'screenshot'))
                pillToggle(
                  BarIcons.camera,
                  false,
                  () => _screenshot(ref),
                  tooltip: context.tr('Screenshot'),
                ),
            ];
            if (pills.isEmpty) return const SizedBox.shrink();
            return Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: theme.colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: _chunkedGrid(
                  pills,
                  columns: math.min(6, pills.length),
                  hGap: 6,
                  vGap: 6,
                ),
              ),
            );
          }(),
          if (customTiles.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            _ShellCustomTilesStrip(
              tiles: customTiles,
              radius: r,
              cardBg: padBg,
              borderColor: theme.colors.hairline.withValues(alpha: 0.35),
              onClose: onClose,
            ),
          ],
        ],
      ),
    );
  }

  // ── 10. Ax-Shell Notch Dashboard ─────────────────────────────────────────

  Widget _buildAxShell(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final s = _readState(context, ref);
    final settings = _ccSettings(ref);
    final caf = ref.watch(caffeineProvider);
    final customTiles = _customTiles(settings);
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final r = style.corner(14);
    final dark = theme.brightness == Brightness.dark;
    final padBg = dark ? const Color(0xff141418) : theme.colors.surfaceContainerHigh;

    Widget splitBtn({
      required IconData icon,
      required String title,
      required bool on,
      required VoidCallback onToggle,
      VoidCallback? onDetail,
    }) {
      final fg = on ? onAccent : theme.colors.textPrimary;
      return Container(
        height: 46,
        decoration: BoxDecoration(
          color: on ? accent : padBg,
          borderRadius: BorderRadius.circular(r),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Pressable(
                onTap: onToggle,
                shape: BorderRadius.circular(r),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  child: Row(
                    children: <Widget>[
                      BarGlyph(icon, size: 15, color: fg),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BarType.title.copyWith(fontSize: 12, color: fg),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (onDetail != null)
              Pressable(
                onTap: onDetail,
                shape: BorderRadius.horizontal(right: Radius.circular(r)),
                child: SizedBox(
                  width: 26,
                  height: 46,
                  child: Center(
                    child: BarGlyph(BarIcons.chevronRight, size: 11, color: fg),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    Widget axTabBtn(int index, String label) {
      final selected = _axTab == index;
      return Expanded(
        child: Pressable(
          onTap: () => _mutate(() => _axTab = index),
          scale: Pressable.small,
          shape: BorderRadius.circular(14),
          child: Container(
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? accent : const Color(0x00000000),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.caption.copyWith(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? onAccent : theme.colors.textSecondary,
              ),
            ),
          ),
        ),
      );
    }

    Widget axSessionBtn(IconData icon, String label, VoidCallback onTap) =>
        Pressable(
          onTap: onTap,
          shape: BorderRadius.circular(14),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: padBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: <Widget>[
                BarGlyph(icon, size: 15, color: accent),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: BarType.title.copyWith(
                    fontSize: 12.5,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        );

    final w = _weather;

    return Container(
      color: dark ? const Color(0xff000000) : const Color(0x00000000),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Ax-Shell top notch strip (`Widgets` | `Controls` | `Mixer` | `Session` + close)
          Row(
            children: <Widget>[
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: padBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: <Widget>[
                      axTabBtn(0, context.tr('Widgets')),
                      axTabBtn(1, context.tr('Controls')),
                      axTabBtn(2, context.tr('Mixer')),
                      axTabBtn(3, context.tr('Session')),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Pressable(
                onTap: onClose,
                scale: Pressable.small,
                shape: BorderRadius.circular(13),
                child: Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xfff38ba8),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const BarGlyph(
                    BarIcons.xmark,
                    size: 11,
                    color: Color(0xff000000),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_axTab == 0) ...<Widget>[
            if (_hasControl(settings, 'media')) ...<Widget>[
              _DrawerMediaStrip(services: services, radius: r, padBg: padBg),
              const SizedBox(height: 10),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  flex: 3,
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: padBg,
                      borderRadius: BorderRadius.circular(r),
                    ),
                    child: const CompactMonthCalendar(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: padBg,
                          borderRadius: BorderRadius.circular(r),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                BarGlyph(
                                  w?.icon ?? BarIcons.sunMax,
                                  size: 16,
                                  color: accent,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  w == null ? '--°C' : '${w.tempC}°C',
                                  style: BarType.title.copyWith(
                                    fontSize: 14,
                                    color: theme.colors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              w?.city ?? context.tr('Weather'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BarType.caption.copyWith(
                                fontSize: 10.5,
                                color: theme.colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: padBg,
                          borderRadius: BorderRadius.circular(r),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'CPU ${(_cpuLoad * 100).round()}%',
                              style: BarType.caption.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: accent,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'RAM ${(_ramLoad * 100).round()}%',
                              style: BarType.caption.copyWith(
                                fontSize: 11,
                                color: theme.colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_hasControl(settings, 'wifi') ||
                _hasControl(settings, 'bluetooth')) ...<Widget>[
              const SizedBox(height: 10),
              ..._chunkedGrid(
                <Widget>[
                  if (_hasControl(settings, 'wifi'))
                    splitBtn(
                      icon: s.wifiOn ? BarIcons.wifi : BarIcons.wifiSlash,
                      title: s.wifiLabel,
                      on: s.wifiOn,
                      onToggle: () => _toggleWifi(ref, s.wifiOn),
                      onDetail: () => onOpenPage('wifi'),
                    ),
                  if (_hasControl(settings, 'bluetooth'))
                    splitBtn(
                      icon: BarIcons.bluetooth,
                      title: context.tr('Bluetooth'),
                      on: s.btOn,
                      onToggle: () => _toggleBt(ref, s.btAvailable),
                      onDetail: () => onOpenPage('bluetooth'),
                    ),
                ],
                columns: 2,
                hGap: 8,
                vGap: 8,
              ),
            ],
            if (customTiles.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              _ShellCustomTilesStrip(
                tiles: customTiles,
                radius: r,
                cardBg: padBg,
                borderColor: theme.colors.hairline.withValues(alpha: 0.45),
                onClose: onClose,
              ),
            ],
          ] else if (_axTab == 1) ...<Widget>[
            ..._chunkedGrid(
              <Widget>[
                if (_hasControl(settings, 'wifi'))
                  splitBtn(
                    icon: s.wifiOn ? BarIcons.wifi : BarIcons.wifiSlash,
                    title: s.wifiLabel,
                    on: s.wifiOn,
                    onToggle: () => _toggleWifi(ref, s.wifiOn),
                    onDetail: () => onOpenPage('wifi'),
                  ),
                if (_hasControl(settings, 'bluetooth'))
                  splitBtn(
                    icon: BarIcons.bluetooth,
                    title: context.tr('Bluetooth'),
                    on: s.btOn,
                    onToggle: () => _toggleBt(ref, s.btAvailable),
                    onDetail: () => onOpenPage('bluetooth'),
                  ),
                if (_hasControl(settings, 'focus'))
                  splitBtn(
                    icon: BarIcons.moonFill,
                    title: context.tr('Do Not Disturb'),
                    on: s.focus,
                    onToggle: () => _toggleDnd(ref),
                  ),
                if (_hasControl(settings, 'night'))
                  ValueListenableBuilder<bool>(
                    valueListenable: NightLight.enabled,
                    builder: (context, night, _) => splitBtn(
                      icon: BarIcons.sunMaxFill,
                      title: context.tr('Night Light'),
                      on: night,
                      onToggle: NightLight.toggle,
                    ),
                  ),
                if (_hasControl(settings, 'dark'))
                  splitBtn(
                    icon: BarIcons.circleHalf,
                    title: context.tr('Dark Mode'),
                    on: s.dark,
                    onToggle: () => _toggleDark(ref, s.dark),
                  ),
                if (_hasControl(settings, 'caffeine'))
                  splitBtn(
                    icon: BarIcons.boltFill,
                    title: caf.active && caf.isTimed
                        ? caf.formattedRemaining
                        : context.tr('Caffeine'),
                    on: caf.active,
                    onToggle: () => _toggleCaffeine(ref),
                  ),
                if (_hasControl(settings, 'powermode'))
                  splitBtn(
                    icon: BarIcons.bolt,
                    title: _ShellControlCenterViewState._powerLabel(
                      context,
                      s.powerProfile,
                    ),
                    on: s.powerAvailable &&
                        s.powerProfile != PowerProfile.balanced,
                    onToggle: () => _cyclePower(ref, s),
                  ),
                if (_hasControl(settings, 'screenshot'))
                  splitBtn(
                    icon: BarIcons.camera,
                    title: context.tr('Screenshot'),
                    on: false,
                    onToggle: () => _screenshot(ref),
                  ),
              ],
              columns: 2,
              hGap: 8,
              vGap: 8,
            ),
            if (_hasControl(settings, 'display')) ...<Widget>[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: padBg,
                  borderRadius: BorderRadius.circular(r),
                ),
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
            if (customTiles.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              _ShellCustomTilesStrip(
                tiles: customTiles,
                radius: r,
                cardBg: padBg,
                borderColor: theme.colors.hairline.withValues(alpha: 0.45),
                onClose: onClose,
              ),
            ],
          ] else if (_axTab == 2) ...<Widget>[
            if (_hasControl(settings, 'sound') ||
                _hasControl(settings, 'display'))
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: padBg,
                  borderRadius: BorderRadius.circular(r),
                ),
                child: Column(
                  children: <Widget>[
                    if (_hasControl(settings, 'sound'))
                      _SliderRow(
                        icon: s.volume <= 0.001
                            ? BarIcons.speakerSlashFill
                            : BarIcons.speaker3Fill,
                        value: s.volume,
                        enabled: s.audible,
                        showPercent: true,
                        onIconTap:
                            s.audible ? () => _toggleMute(s.volume) : null,
                        onChangeStart: services.beginVolumeInteraction,
                        onChanged: services.setVolume,
                        onChangeEnd: services.commitVolume,
                        onDetail: () => onOpenPage('sound'),
                      ),
                    if (_hasControl(settings, 'sound') &&
                        _hasControl(settings, 'display'))
                      const SizedBox(height: 10),
                    if (_hasControl(settings, 'display'))
                      _SliderRow(
                        icon: BarIcons.sunMaxFill,
                        value: s.brightness ?? 0.5,
                        enabled: s.brightness != null,
                        showPercent: true,
                        onChanged: (v) => _setBrightness(ref, v),
                        onChangeEnd: (v) => _setBrightness(ref, v, commit: true),
                        onDetail: () => onOpenPage('display'),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            splitBtn(
              icon: BarIcons.speaker3Fill,
              title: context.tr('Sound Settings…'),
              on: false,
              onToggle: () => onOpenPage('sound'),
            ),
          ] else ...<Widget>[
            axSessionBtn(BarIcons.lockFill, context.tr('Lock Screen'), () => _lock(ref)),
            const SizedBox(height: 8),
            axSessionBtn(BarIcons.moonFill, context.tr('Sleep'), () {
              onClose();
              unawaited(
                ref
                    .read(sessionPowerProvider.notifier)
                    .request(SessionPowerAction.suspend),
              );
            }),
            const SizedBox(height: 8),
            axSessionBtn(BarIcons.arrowUp, context.tr('Log Out'), () {
              onClose();
              onConfirmPower(SessionPowerAction.logout);
            }),
            const SizedBox(height: 8),
            axSessionBtn(BarIcons.arrowClockwise, context.tr('Restart'), () {
              onClose();
              onConfirmPower(SessionPowerAction.reboot);
            }),
            const SizedBox(height: 8),
            axSessionBtn(BarIcons.power, context.tr('Shut Down'), () {
              onClose();
              onConfirmPower(SessionPowerAction.powerOff);
            }),
          ],
        ],
      ),
    );
  }
}
