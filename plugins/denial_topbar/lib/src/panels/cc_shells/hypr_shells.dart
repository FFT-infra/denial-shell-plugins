part of '../control_center_shells.dart';

/// Tiling / Wayland-bar Control Centres: HyprPanel, Omarchy, and COSMIC.
extension _HyprShells on _ShellControlCenterViewState {
  // ── 3. HyprPanel Catppuccin Dashboard ────────────────────────────────────────

  Widget _buildHyprPanel(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final s = _readState(context, ref);
    final settings = _ccSettings(ref);
    final caf = ref.watch(caffeineProvider);
    final customTiles = _customTiles(settings);
    final dark = theme.brightness == Brightness.dark;
    final cardBg = theme.colors.surfaceContainerHigh;
    final border = theme.colors.hairline;

    // Catppuccin Mocha / Latte module accent hues
    final cMauve = dark ? const Color(0xffcba6f7) : const Color(0xff8839ef);
    final cLav = dark ? const Color(0xffb4befe) : const Color(0xff7287fd);
    final cSky = dark ? const Color(0xff89dceb) : const Color(0xff04a5e5);
    final cPeach = dark ? const Color(0xfffab387) : const Color(0xfffe640b);
    final cRed = dark ? const Color(0xfff38ba8) : const Color(0xffd20f39);
    final cFlamingo = dark ? const Color(0xffeba0ac) : const Color(0xffe64553);
    final cGreen = dark ? const Color(0xffa6e3a1) : const Color(0xff40a02b);
    final cYellow = dark ? const Color(0xfff9e2af) : const Color(0xffdf8e1d);
    final onTint = dark ? const Color(0xff1e1e2e) : const Color(0xffffffff);
    final home = Platform.environment['HOME'] ?? '/';

    Widget powerColBtn(IconData icon, String tip, Color tint, VoidCallback onTap) =>
        Tooltip(
          message: tip,
          child: Pressable(
            onTap: onTap,
            shape: BorderRadius.circular(6),
            child: Container(
              width: 32,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(6),
              ),
              child: BarGlyph(icon, size: 12, color: onTint),
            ),
          ),
        );

    Widget shortcutSq(
      IconData icon,
      String tip,
      VoidCallback onTap, {
      String? keyId,
    }) {
      final btn = Tooltip(
        message: tip,
        child: Pressable(
          onTap: onTap,
          shape: BorderRadius.circular(7),
          child: Container(
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: cLav,
              borderRadius: BorderRadius.circular(7),
            ),
            child: BarGlyph(icon, size: 15.5, color: onTint),
          ),
        ),
      );
      return keyId == null ? btn : KeyedSubtree(key: _keyFor(keyId), child: btn);
    }

    Widget toggleChip(
      IconData icon,
      String tip,
      Color tint,
      bool on,
      VoidCallback onTap,
    ) => Tooltip(
      message: tip,
      child: Pressable(
        onTap: onTap,
        shape: BorderRadius.circular(7),
        child: Container(
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? tint : cardBg,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: on ? tint : border, width: 0.8),
          ),
          child: BarGlyph(
            icon,
            size: 15,
            color: on ? onTint : theme.colors.textPrimary,
          ),
        ),
      ),
    );

    Widget dirTile(String label, String subDir, Color tint) => Expanded(
      child: Pressable(
        onTap: () {
          final target = subDir.isEmpty ? home : '$home/$subDir';
          onClose();
          unawaited(
            spawnDetachedFireAndForget('xdg-open', <String>[target]),
          );
        },
        shape: BorderRadius.circular(6),
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: tint.withValues(alpha: dark ? 0.14 : 0.10),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: tint.withValues(alpha: 0.32), width: 0.8),
          ),
          child: Row(
            children: <Widget>[
              BarGlyph(BarIcons.folder, size: 13, color: tint),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.caption.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    Widget statBar(String label, double ratio, Color tint, {String? valueText}) {
      final pct = (ratio.clamp(0.0, 1.0) * 100).round();
      return Row(
        children: <Widget>[
          SizedBox(
            width: 34,
            child: Text(
              label,
              style: BarType.caption.copyWith(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: tint,
              ),
            ),
          ),
          Expanded(
            child: Container(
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
                    color: tint,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 34,
            child: Text(
              valueText ?? '$pct%',
              textAlign: TextAlign.right,
              style: BarType.caption.copyWith(
                fontSize: 10.5,
                color: theme.colors.textSecondary,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Card 1: Profile + Vertical 4-color Catppuccin Power Column
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border, width: 0.8),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 54,
                  height: 96,
                  decoration: BoxDecoration(
                    color: cLav.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: cLav.withValues(alpha: 0.5), width: 1),
                  ),
                  alignment: Alignment.center,
                  child: BarGlyph(BarIcons.person, size: 26, color: cLav),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _ShellControlCenterViewState._userHost,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.title.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: theme.colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        s.batteryPercent != null
                            ? '${s.batteryPercent}% · ${_ShellControlCenterViewState._powerLabel(context, s.powerProfile)}'
                            : _ShellControlCenterViewState._powerLabel(context, s.powerProfile),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          fontSize: 11,
                          color: cMauve,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        s.wifiLabel,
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
                const SizedBox(width: 8),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    powerColBtn(BarIcons.power, context.tr('Shut Down'), cRed, () {
                      onClose();
                      onConfirmPower(SessionPowerAction.powerOff);
                    }),
                    const SizedBox(height: 3),
                    powerColBtn(
                      BarIcons.arrowClockwise,
                      context.tr('Restart'),
                      cPeach,
                      () {
                        onClose();
                        onConfirmPower(SessionPowerAction.reboot);
                      },
                    ),
                    const SizedBox(height: 3),
                    powerColBtn(
                      BarIcons.arrowUp,
                      context.tr('Log Out'),
                      cGreen,
                      () {
                        onClose();
                        onConfirmPower(SessionPowerAction.logout);
                      },
                    ),
                    const SizedBox(height: 3),
                    powerColBtn(BarIcons.lockFill, context.tr('Lock Screen'), cSky, () => _lock(ref)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // Card 2: Dual 2×2 Lavender Shortcuts (`Shortcuts.tsx`)
          Row(
            children: <Widget>[
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: border, width: 0.8),
                  ),
                  child: Column(
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: shortcutSq(BarIcons.gear, context.tr('Settings'), onSettings),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: shortcutSq(BarIcons.search, context.tr('Search'), () {
                              onClose();
                              KitRequests.triggerSearch(
                                fallback: services.toggleLauncher,
                                monitorId: output.monitorId,
                              );
                            }),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: shortcutSq(
                              BarIcons.camera,
                              context.tr('Screenshot'),
                              () => _screenshot(ref),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: shortcutSq(
                              BarIcons.sunMaxFill,
                              context.tr('Night Light'),
                              NightLight.toggle,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: border, width: 0.8),
                  ),
                  child: Column(
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: shortcutSq(
                              s.wifiOn ? BarIcons.wifi : BarIcons.wifiSlash,
                              'Wi-Fi',
                              () => onOpenPage('wifi'),
                              keyId: 'wifi',
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: shortcutSq(
                              BarIcons.bluetooth,
                              context.tr('Bluetooth'),
                              () => onOpenPage('bluetooth'),
                              keyId: 'bluetooth',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: shortcutSq(
                              BarIcons.speaker3Fill,
                              context.tr('Sound'),
                              () => onOpenPage('sound'),
                              keyId: 'sound',
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: shortcutSq(
                              BarIcons.display,
                              context.tr('Display'),
                              () => onOpenPage('display'),
                              keyId: 'display',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Card 3: Pastel Controls (`Controls.tsx`) respecting settings.controls
          ...() {
            final chips = <Widget>[
              if (_hasControl(settings, 'wifi'))
                toggleChip(
                  s.wifiOn ? BarIcons.wifi : BarIcons.wifiSlash,
                  'Wi-Fi',
                  cMauve,
                  s.wifiOn,
                  () => _toggleWifi(ref, s.wifiOn),
                ),
              if (_hasControl(settings, 'bluetooth'))
                toggleChip(
                  BarIcons.bluetooth,
                  context.tr('Bluetooth'),
                  cSky,
                  s.btOn,
                  () => _toggleBt(ref, s.btAvailable),
                ),
              if (_hasControl(settings, 'focus'))
                toggleChip(
                  BarIcons.bellSlash,
                  context.tr('Do Not Disturb'),
                  cYellow,
                  s.focus,
                  () => _toggleDnd(ref),
                ),
              if (_hasControl(settings, 'sound'))
                toggleChip(
                  BarIcons.speakerSlashFill,
                  context.tr('Mute'),
                  cFlamingo,
                  s.volume <= 0.001,
                  () {
                    if (s.audible) _toggleMute(s.volume);
                  },
                ),
              if (_hasControl(settings, 'dark'))
                toggleChip(
                  BarIcons.circleHalf,
                  context.tr('Dark Mode'),
                  cGreen,
                  s.dark,
                  () => _toggleDark(ref, s.dark),
                ),
              if (_hasControl(settings, 'caffeine'))
                toggleChip(
                  BarIcons.boltFill,
                  caf.active && caf.isTimed
                      ? '${context.tr('Caffeine')} (${caf.formattedRemaining})'
                      : context.tr('Caffeine'),
                  cPeach,
                  caf.active,
                  () => _toggleCaffeine(ref),
                ),
              if (_hasControl(settings, 'powermode'))
                toggleChip(
                  BarIcons.bolt,
                  '${context.tr('Power Mode')}: ${_ShellControlCenterViewState._powerLabel(context, s.powerProfile)}',
                  cLav,
                  s.powerAvailable && s.powerProfile != PowerProfile.balanced,
                  () => _cyclePower(ref, s),
                ),
            ];
            if (chips.isEmpty) return const <Widget>[];
            return <Widget>[
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: border, width: 0.8),
                ),
                child: Row(
                  children: <Widget>[
                    for (var i = 0; i < chips.length; i++) ...<Widget>[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(child: chips[i]),
                    ],
                  ],
                ),
              ),
            ];
          }(),
          if (customTiles.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            _ShellCustomTilesStrip(
              tiles: customTiles,
              radius: 7,
              cardBg: cardBg,
              borderColor: border,
              onClose: onClose,
            ),
          ],
          const SizedBox(height: 8),
          // Card 4: Directories 2×3 Grid (`Directories.tsx`)
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border, width: 0.8),
            ),
            child: Column(
              children: <Widget>[
                Row(
                  children: <Widget>[
                    dirTile(context.tr('Downloads'), 'Downloads', cMauve),
                    const SizedBox(width: 6),
                    dirTile(context.tr('Documents'), 'Documents', cSky),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    dirTile(context.tr('Videos'), 'Videos', cPeach),
                    const SizedBox(width: 6),
                    dirTile(context.tr('Pictures'), 'Pictures', cGreen),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    dirTile(context.tr('Desktop'), 'Desktop', cYellow),
                    const SizedBox(width: 6),
                    dirTile(context.tr('Home'), '', cRed),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // Card 5: Catppuccin StatBars (`CPU`, `RAM`, `BAT`)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border, width: 0.8),
            ),
            child: Column(
              children: <Widget>[
                statBar('CPU', _cpuLoad, cRed),
                const SizedBox(height: 7),
                statBar('RAM', _ramLoad, cYellow),
                if (s.batteryPercent != null) ...<Widget>[
                  const SizedBox(height: 7),
                  statBar('BAT', s.batteryPercent! / 100.0, cGreen),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── 5a. Omarchy PopupCard Panel (flat 0-radius monospace hero + framed toggles)

  Widget _buildOmarchy(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final s = _readState(context, ref);
    final settings = _ccSettings(ref);
    final caf = ref.watch(caffeineProvider);
    final customTiles = _customTiles(settings);
    final fg = theme.colors.textPrimary;
    final dim = theme.colors.textSecondary;
    // Border and control tokens:
    // normal-fill-alpha = 0.04, normal-border-alpha = 0.4,
    // selected-color = foreground, selected-fill-alpha = 0.18, selected-border-width = 0.
    // Accent (#7aa2f7) is reserved for the 2px outer Hyprland active-border;
    // interior controls stay restrained monochrome Tokyo Night foreground tones.
    final idleFill = fg.withValues(alpha: 0.04);
    final selectedFill = fg.withValues(alpha: 0.14);
    final idleBorder = fg.withValues(alpha: 0.36);
    final sepColor = fg.withValues(alpha: 0.14);
    final urgentRed = const Color(0xfff7768e); // accent alert red

    Widget separator() => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Container(height: 1, color: sepColor),
    );

    Widget sectionHeader(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text.toUpperCase(),
        style: BarType.caption.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: dim,
        ),
      ),
    );

    // Frameless-until-selected toggle row with
    // bold title, optional dim description, and `ToggleSwitch` (via MacSwitch).
    Widget toggleRow({
      required IconData icon,
      required String label,
      String detail = '',
      required bool on,
      required VoidCallback onToggle,
      VoidCallback? onDetail,
      String? keyId,
    }) {
      final row = Container(
        height: 36,
        decoration: BoxDecoration(
          color: on ? selectedFill : const Color(0x00000000),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Pressable(
                onTap: onDetail ?? onToggle,
                shape: BorderRadius.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: <Widget>[
                      BarGlyph(icon, size: 14, color: on ? fg : dim),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BarType.menuRow.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: fg,
                          ),
                        ),
                      ),
                      if (detail.isNotEmpty) ...<Widget>[
                        const SizedBox(width: 6),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 90),
                          child: Text(
                            detail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BarType.caption.copyWith(
                              fontSize: 10.5,
                              color: dim,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: MacSwitch(value: on, onChanged: (_) => onToggle()),
            ),
            if (onDetail != null)
              Pressable(
                onTap: onDetail,
                shape: BorderRadius.zero,
                child: SizedBox(
                  width: 24,
                  height: 36,
                  child: Center(
                    child: BarGlyph(BarIcons.chevronRight, size: 10, color: dim),
                  ),
                ),
              ),
          ],
        ),
      );
      return keyId == null ? row : KeyedSubtree(key: _keyFor(keyId), child: row);
    }

    final powerText = _ShellControlCenterViewState._powerLabel(
      context,
      s.powerProfile,
    );
    final metaLine = s.batteryPercent != null
        ? '${s.batteryPercent}%${s.charging ? ' · +' : ''} · $powerText'
        : powerText;

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Frameless panel hero: big icon + bold title + uppercase dim
          // meta + bordered `detailPill` on the right.
          Row(
            children: <Widget>[
              BarGlyph(BarIcons.desktopcomputer, size: 22, color: fg),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      _ShellControlCenterViewState._userHost,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.title.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      metaLine.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.caption.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: dim,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (_hasControl(settings, 'powermode')) ...<Widget>[
                const SizedBox(width: 8),
                Pressable(
                  onTap: () => _cyclePower(ref, s),
                  shape: BorderRadius.zero,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x00000000),
                      border: Border.all(color: idleBorder, width: 1),
                    ),
                    child: Text(
                      powerText,
                      style: BarType.caption.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: dim,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          separator(),
          sectionHeader(context.tr('System')),
          if (_hasControl(settings, 'wifi')) ...<Widget>[
            toggleRow(
              keyId: 'wifi',
              icon: s.wifiOn ? BarIcons.wifi : BarIcons.wifiSlash,
              label: 'Wi-Fi',
              detail: s.wifiLabel,
              on: s.wifiOn,
              onToggle: () => _toggleWifi(ref, s.wifiOn),
              onDetail: () => onOpenPage('wifi'),
            ),
            const SizedBox(height: 2),
          ],
          if (_hasControl(settings, 'bluetooth')) ...<Widget>[
            toggleRow(
              keyId: 'bluetooth',
              icon: BarIcons.bluetooth,
              label: context.tr('Bluetooth'),
              detail: s.btLabel,
              on: s.btOn,
              onToggle: () => _toggleBt(ref, s.btAvailable),
              onDetail: () => onOpenPage('bluetooth'),
            ),
            const SizedBox(height: 2),
          ],
          if (_hasControl(settings, 'focus')) ...<Widget>[
            toggleRow(
              icon: BarIcons.moonFill,
              label: context.tr('Do Not Disturb'),
              on: s.focus,
              onToggle: () => _toggleDnd(ref),
            ),
            const SizedBox(height: 2),
          ],
          if (_hasControl(settings, 'night')) ...<Widget>[
            ValueListenableBuilder<bool>(
              valueListenable: NightLight.enabled,
              builder: (context, night, _) => toggleRow(
                icon: BarIcons.sunMaxFill,
                label: context.tr('Night Light'),
                on: night,
                onToggle: NightLight.toggle,
              ),
            ),
            const SizedBox(height: 2),
          ],
          if (_hasControl(settings, 'dark')) ...<Widget>[
            toggleRow(
              icon: BarIcons.circleHalf,
              label: context.tr('Dark Mode'),
              on: s.dark,
              onToggle: () => _toggleDark(ref, s.dark),
            ),
            const SizedBox(height: 2),
          ],
          if (_hasControl(settings, 'caffeine'))
            toggleRow(
              icon: BarIcons.boltFill,
              label: context.tr('Caffeine'),
              detail: caf.active
                  ? (caf.isTimed
                        ? caf.formattedRemaining
                        : context.tr('Keep Awake'))
                  : '',
              on: caf.active,
              onToggle: () => _toggleCaffeine(ref),
            ),
          if (customTiles.isNotEmpty) ...<Widget>[
            separator(),
            _ShellCustomTilesStrip(
              tiles: customTiles,
              radius: 0,
              cardBg: idleFill,
              borderColor: idleBorder,
              onClose: onClose,
              square: true,
            ),
          ],
          if (_hasControl(settings, 'sound') ||
              _hasControl(settings, 'display')) ...<Widget>[
            separator(),
            sectionHeader('${context.tr('Sound')} · ${context.tr('Display')}'),
            if (_hasControl(settings, 'sound'))
              KeyedSubtree(
                key: _keyFor('sound'),
                child: _SliderRow(
                  icon: s.volume <= 0.001
                      ? BarIcons.speakerSlashFill
                      : BarIcons.speaker3Fill,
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
            if (_hasControl(settings, 'sound') &&
                _hasControl(settings, 'display'))
              const SizedBox(height: 4),
            if (_hasControl(settings, 'display'))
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
          ],
          separator(),
          // Restrained action row: normal fill 4% + 1px border,
          // subtle Tokyo Night red glyph on Off (no solid blue block).
          Row(
            children: <Widget>[
              for (final item in <(IconData, String, VoidCallback, bool)>[
                (BarIcons.gear, context.tr('Settings'), onSettings, false),
                (BarIcons.lock, context.tr('Lock'), () => _lock(ref), false),
                (
                  BarIcons.arrowClockwise,
                  context.tr('Restart'),
                  () {
                    onClose();
                    onConfirmPower(SessionPowerAction.reboot);
                  },
                  false,
                ),
                (
                  BarIcons.power,
                  context.tr('Off'),
                  () {
                    onClose();
                    onConfirmPower(SessionPowerAction.powerOff);
                  },
                  true,
                ),
              ]) ...<Widget>[
                Expanded(
                  child: Pressable(
                    onTap: item.$3,
                    shape: BorderRadius.zero,
                    child: Container(
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: idleFill,
                        border: Border.all(color: idleBorder, width: 1),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          BarGlyph(
                            item.$1,
                            size: 11,
                            color: item.$4 ? urgentRed : fg,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              item.$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BarType.caption.copyWith(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: item.$4 ? urgentRed : fg,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (!item.$4) const SizedBox(width: 6),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ── 5b. COSMIC libcosmic Rounded Applet Menu (`cosmic-applets`) ───────────

  Widget _buildCosmic(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final s = _readState(context, ref);
    final settings = _ccSettings(ref);
    final caf = ref.watch(caffeineProvider);
    final customTiles = _customTiles(settings);
    final accent = style.accent(theme);
    final cardBg = theme.colors.surfaceContainerHigh;
    final border = theme.colors.hairline;

    Widget cosmicSwitchRow({
      required IconData icon,
      required String title,
      String? subtitle,
      required bool on,
      required VoidCallback onToggle,
      VoidCallback? onDetail,
      String? keyId,
    }) {
      final row = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(
          children: <Widget>[
            BarGlyph(
              icon,
              size: 16,
              color: on ? accent : theme.colors.textSecondary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Pressable(
                onTap: onDetail ?? onToggle,
                shape: BorderRadius.circular(6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.menuRow.copyWith(
                        color: theme.colors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (subtitle != null && subtitle.isNotEmpty)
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
            ),
            if (onDetail != null) ...<Widget>[
              Pressable(
                onTap: onDetail,
                shape: BorderRadius.circular(8),
                wash: true,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: BarGlyph(
                    BarIcons.chevronRight,
                    size: 11,
                    color: theme.colors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            MacSwitch(value: on, onChanged: (_) => onToggle()),
          ],
        ),
      );
      return keyId == null ? row : KeyedSubtree(key: _keyFor(keyId), child: row);
    }

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // libcosmic padded_control grouped switch rows (8px container radius)
          ...() {
            final switchRows = <Widget>[
              if (_hasControl(settings, 'wifi'))
                cosmicSwitchRow(
                  keyId: 'wifi',
                  icon: s.wifiOn ? BarIcons.wifi : BarIcons.wifiSlash,
                  title: 'Wi-Fi',
                  subtitle: s.wifiLabel,
                  on: s.wifiOn,
                  onToggle: () => _toggleWifi(ref, s.wifiOn),
                  onDetail: () => onOpenPage('wifi'),
                ),
              if (_hasControl(settings, 'bluetooth'))
                cosmicSwitchRow(
                  keyId: 'bluetooth',
                  icon: BarIcons.bluetooth,
                  title: context.tr('Bluetooth'),
                  subtitle: s.btLabel,
                  on: s.btOn,
                  onToggle: () => _toggleBt(ref, s.btAvailable),
                  onDetail: () => onOpenPage('bluetooth'),
                ),
              if (_hasControl(settings, 'focus'))
                cosmicSwitchRow(
                  icon: BarIcons.moonFill,
                  title: context.tr('Do Not Disturb'),
                  on: s.focus,
                  onToggle: () => _toggleDnd(ref),
                ),
              if (_hasControl(settings, 'night'))
                ValueListenableBuilder<bool>(
                  valueListenable: NightLight.enabled,
                  builder: (context, night, _) => cosmicSwitchRow(
                    icon: BarIcons.sunMaxFill,
                    title: context.tr('Night Light'),
                    on: night,
                    onToggle: NightLight.toggle,
                  ),
                ),
              if (_hasControl(settings, 'dark'))
                cosmicSwitchRow(
                  icon: BarIcons.circleHalf,
                  title: context.tr('Dark Mode'),
                  on: s.dark,
                  onToggle: () => _toggleDark(ref, s.dark),
                ),
              if (_hasControl(settings, 'caffeine'))
                cosmicSwitchRow(
                  icon: BarIcons.boltFill,
                  title: context.tr('Caffeine'),
                  subtitle: caf.active
                      ? (caf.isTimed
                            ? caf.formattedRemaining
                            : context.tr('Keep Awake'))
                      : null,
                  on: caf.active,
                  onToggle: () => _toggleCaffeine(ref),
                ),
              if (_hasControl(settings, 'powermode'))
                cosmicSwitchRow(
                  icon: BarIcons.bolt,
                  title: context.tr('Power Mode'),
                  subtitle: _ShellControlCenterViewState._powerLabel(
                    context,
                    s.powerProfile,
                  ),
                  on: s.powerAvailable && s.powerProfile != PowerProfile.balanced,
                  onToggle: () => _cyclePower(ref, s),
                ),
            ];
            if (switchRows.isEmpty) return const <Widget>[];
            return <Widget>[
              Container(
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: border, width: 1),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (var i = 0; i < switchRows.length; i++) ...<Widget>[
                      if (i > 0) Container(height: 1, color: border),
                      switchRows[i],
                    ],
                  ],
                ),
              ),
            ];
          }(),
          if (customTiles.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            _ShellCustomTilesStrip(
              tiles: customTiles,
              radius: 8,
              cardBg: cardBg,
              borderColor: border,
              onClose: onClose,
            ),
          ],
          if (_hasControl(settings, 'sound') ||
              _hasControl(settings, 'display')) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: border, width: 1),
              ),
              child: Column(
                children: <Widget>[
                  if (_hasControl(settings, 'sound'))
                    KeyedSubtree(
                      key: _keyFor('sound'),
                      child: _SliderRow(
                        icon: s.volume <= 0.001
                            ? BarIcons.speakerSlashFill
                            : BarIcons.speaker3Fill,
                        value: s.volume,
                        enabled: s.audible,
                        showPercent: true,
                        onIconTap: s.audible
                            ? () => _toggleMute(s.volume)
                            : null,
                        onChangeStart: services.beginVolumeInteraction,
                        onChanged: services.setVolume,
                        onChangeEnd: services.commitVolume,
                        onDetail: () => onOpenPage('sound'),
                      ),
                    ),
                  if (_hasControl(settings, 'sound') &&
                      _hasControl(settings, 'display'))
                    const SizedBox(height: 8),
                  if (_hasControl(settings, 'display'))
                    KeyedSubtree(
                      key: _keyFor('display'),
                      child: _SliderRow(
                        icon: BarIcons.sunMaxFill,
                        value: s.brightness ?? 0.5,
                        enabled: s.brightness != null,
                        showPercent: true,
                        onChanged: (v) => _setBrightness(ref, v),
                        onChangeEnd: (v) =>
                            _setBrightness(ref, v, commit: true),
                        onDetail: () => onOpenPage('display'),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          _CompactPowerFooter(
            batteryPercent: s.batteryPercent,
            charging: s.charging,
            radius: 8,
            onSettings: onSettings,
            onLock: () => _lock(ref),
            onReboot: () {
              onClose();
              onConfirmPower(SessionPowerAction.reboot);
            },
            onShutdown: () {
              onClose();
              onConfirmPower(SessionPowerAction.powerOff);
            },
          ),
        ],
      ),
    );
  }
}
