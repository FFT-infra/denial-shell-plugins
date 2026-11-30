import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show PowerProfile, WifiNetwork, systemActionsServiceProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_shell_kit/detached_run.dart';
import 'package:denial_shell_kit/kit_requests.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:denial_shell_kit/kit_tiles.dart';
import 'package:flutter/material.dart' show Tooltip;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_icons.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_type.dart';
import '../caffeine.dart';
import '../l10n.dart';
import '../media_art.dart';
import '../night_light.dart';
import 'calendar_widget.dart' show CompactMonthCalendar, calendarDayLabel;
import 'mac_kit.dart';
import 'popovers.dart'
    show BluetoothPopover, DisplayPopover, SoundPopover, WifiPopover;
import 'weather_widget.dart'
    show WeatherSummary, cachedWeatherSummary, fetchWeatherSummary;
import 'widgets.dart' show barIconForName;

part 'cc_shells/desktop_shells.dart';
part 'cc_shells/hypr_shells.dart';
part 'cc_shells/material_shells.dart';

/// Builds a preset-authentic Control Centre / Quick Settings home layout for
/// non-macOS shell archetypes (`cutefish`, `gnome`, `windows`, `hyprpanel`,
/// `material`, `omarchy`, `cosmic`, `plasma`, `noctalia`, `caelestia`,
/// `axshell`).
///
/// Every interactive control connects to live Denial system providers and
/// drills into the shared detail pages (`wifi`, `bluetooth`, `display`,
/// `sound`) via [onOpenPage].
class ShellControlCenterView extends ConsumerStatefulWidget {
  const ShellControlCenterView({
    required this.archetype,
    required this.services,
    required this.output,
    required this.onOpenPage,
    required this.onSettings,
    required this.onConfirmPower,
    required this.onClose,
    this.onJoinNetwork,
    this.tileKeys,
    super.key,
  });

  final KitShellArchetype archetype;
  final ShellServices services;
  final DisplayOutput output;
  final Map<String, GlobalKey>? tileKeys;
  final ValueChanged<String> onOpenPage;
  final ValueChanged<WifiNetwork>? onJoinNetwork;
  final VoidCallback onSettings;
  final ValueChanged<SessionPowerAction> onConfirmPower;
  final VoidCallback onClose;

  @override
  ConsumerState<ShellControlCenterView> createState() =>
      _ShellControlCenterViewState();
}

class _ShellControlCenterViewState
    extends ConsumerState<ShellControlCenterView> {
  bool _gnomePowerOpen = false;
  String? _gnomeInlineMenu; // 'wifi', 'bluetooth', or null
  int _noctaliaTab = 0; // 0 Home, 1 Wi-Fi, 2 Bluetooth, 3 Sound, 4 Display
  int _caelestiaTab = 0; // 0 Dashboard, 1 Media, 2 Performance, 3 Weather
  int _axTab = 0; // 0 Widgets, 1 Controls, 2 Mixer, 3 Session
  WeatherSummary? _weather;
  double _preMuteVol = 0.5;
  double _cpuLoad = 0.0;
  double _ramLoad = 0.0;
  int _prevCpuTotal = 0;
  int _prevCpuIdle = 0;
  Timer? _statsTimer;

  KitShellArchetype get archetype => widget.archetype;
  ShellServices get services => widget.services;
  DisplayOutput get output => widget.output;
  ValueChanged<String> get onOpenPage => widget.onOpenPage;
  ValueChanged<WifiNetwork>? get onJoinNetwork => widget.onJoinNetwork;
  VoidCallback get onSettings => widget.onSettings;
  ValueChanged<SessionPowerAction> get onConfirmPower => widget.onConfirmPower;
  VoidCallback get onClose => widget.onClose;

  GlobalKey? _keyFor(String id) =>
      widget.tileKeys?.putIfAbsent(id, GlobalKey.new);

  static final RegExp _ws = RegExp(r'\s+');
  static final String _userHost = _resolveUserHost();

  static String _resolveUserHost() {
    final user = Platform.environment['USER'] ?? 'user';
    final host = Platform.localHostname;
    return host.isEmpty ? user : '$user@$host';
  }

  bool _sampling = false;

  void _syncStatsTimer() {
    if (archetype.ccNeedsStatsTimer) {
      if (_statsTimer == null) {
        unawaited(_sampleStats());
        _statsTimer = Timer.periodic(
          const Duration(seconds: 2),
          (_) => unawaited(_sampleStats()),
        );
      }
    } else {
      _statsTimer?.cancel();
      _statsTimer = null;
    }
  }

  void _loadWeather({bool force = false}) {
    if (archetype.ccNeedsWeather) {
      _weather ??= cachedWeatherSummary;
      unawaited(
        fetchWeatherSummary(force: force).then((w) {
          if (mounted && w != null) setState(() => _weather = w);
        }),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _syncStatsTimer();
    _loadWeather();
  }

  @override
  void didUpdateWidget(covariant ShellControlCenterView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.archetype != widget.archetype) {
      _syncStatsTimer();
      _loadWeather();
    }
  }

  @override
  void dispose() {
    _statsTimer?.cancel();
    super.dispose();
  }

  Future<void> _sampleStats() async {
    if (_sampling) return;
    _sampling = true;
    try {
      final stat = await File('/proc/stat').readAsString();
      final line = stat.split('\n').first.trim().split(_ws);
      if (line.length >= 5) {
        final nums = <int>[
          for (var i = 1; i < line.length; i++) int.tryParse(line[i]) ?? 0,
        ];
        final idle = (nums.length > 3 ? nums[3] : 0) +
            (nums.length > 4 ? nums[4] : 0);
        final total = nums.fold<int>(0, (a, b) => a + b);
        if (_prevCpuTotal > 0 && total > _prevCpuTotal) {
          final dt = total - _prevCpuTotal;
          final di = idle - _prevCpuIdle;
          _cpuLoad = ((dt - di) / dt).clamp(0.0, 1.0);
        }
        _prevCpuTotal = total;
        _prevCpuIdle = idle;
      }
      final mem = await File('/proc/meminfo').readAsString();
      var memTotal = 0;
      var memAvail = 0;
      for (final row in mem.split('\n')) {
        if (row.startsWith('MemTotal:')) {
          memTotal = int.tryParse(row.split(_ws)[1]) ?? 0;
        } else if (row.startsWith('MemAvailable:')) {
          memAvail = int.tryParse(row.split(_ws)[1]) ?? 0;
        }
      }
      if (memTotal > 0) {
        _ramLoad = ((memTotal - memAvail) / memTotal).clamp(0.0, 1.0);
      }
      if (mounted) setState(() {});
    } catch (_) {
    } finally {
      _sampling = false;
    }
  }

  void _toggleMute(double current) {
    services.beginVolumeInteraction();
    if (current > 0.001) {
      _preMuteVol = current;
      services.setVolume(0);
      services.commitVolume(0);
    } else {
      final next = _preMuteVol > 0.05 ? _preMuteVol : 0.5;
      services.setVolume(next);
      services.commitVolume(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = switch (archetype) {
      KitShellArchetype.cutefish => _buildCutefish(context, ref),
      KitShellArchetype.gnome => _buildGnome(context, ref),
      KitShellArchetype.windows => _buildWindows(context, ref),
      KitShellArchetype.hyprpanel => _buildHyprPanel(context, ref),
      KitShellArchetype.material => _buildMaterial(context, ref),
      KitShellArchetype.omarchy => _buildOmarchy(context, ref),
      KitShellArchetype.cosmic => _buildCosmic(context, ref),
      KitShellArchetype.plasma => _buildPlasma(context, ref),
      KitShellArchetype.noctalia => _buildNoctalia(context, ref),
      KitShellArchetype.caelestia => _buildCaelestia(context, ref),
      KitShellArchetype.axshell => _buildAxShell(context, ref),
      _ => const SizedBox.shrink(),
    };
    return SingleChildScrollView(child: child);
  }

  _ShellLiveState _readState(BuildContext context, WidgetRef ref) {
    final wifiOn = ref.watch(
      networkConnectivityProvider.select(
        (state) => state.snapshot.wirelessEnabled,
      ),
    );
    final wifi = ref.watch(services.connectedWifi);
    final bt = ref.watch(
      bluetoothProvider.select((b) {
        final names = <String>[
          for (final d in b.devices)
            if (d.connected) d.name,
        ];
        return (
          available: b.available,
          powered: b.powered,
          connected: names.join(', '),
        );
      }),
    );
    final btOn = bt.available && bt.powered;
    final btConnected = bt.connected.isEmpty
        ? const <String>[]
        : bt.connected.split(', ');
    final focus = ref.watch(
      desktopNotificationsProvider.select((state) => state.doNotDisturb),
    );
    final dark = ref.watch(shellSettingsProvider.select(kitSystemIsDark));
    final power = ref.watch(desktopPowerModesProvider);
    final battery = ref.watch(services.battery);
    final plugged = ref.watch(
      upowerProvider.select((state) => state.snapshot?.onBattery == false),
    );
    final volume = ref.watch(services.volume);
    final audible = ref.watch(services.volumeAvailable);
    final brightness = ref.watch(
      displayBrightnessProvider.select((s) => s.levels[output.monitorId]),
    );
    return _ShellLiveState(
      wifiOn: wifiOn,
      wifiLabel: !wifiOn
          ? context.tr('Off')
          : (wifi?.ssid ?? context.tr('Not Connected')),
      btAvailable: bt.available,
      btOn: btOn,
      btLabel: !bt.available
          ? context.tr('Unavailable')
          : !btOn
          ? context.tr('Off')
          : btConnected.isEmpty
          ? context.tr('On')
          : btConnected.first,
      focus: focus,
      dark: dark,
      powerAvailable: power.systemAvailable,
      powerProfile: power.systemProfile,
      batteryPercent: battery.capacity,
      charging: battery.charging || plugged,
      volume: volume,
      audible: audible,
      brightness: brightness,
    );
  }

  void _toggleWifi(WidgetRef ref, bool on) => ref
      .read(networkConnectivityProvider.notifier)
      .setWirelessEnabled(!on);

  void _toggleBt(WidgetRef ref, bool available) {
    if (available) ref.read(bluetoothProvider.notifier).togglePower();
  }

  void _toggleDnd(WidgetRef ref) =>
      ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb();

  void _toggleDark(WidgetRef ref, bool dark) =>
      setKitSystemDarkMode(ref, !dark);

  void _cyclePower(WidgetRef ref, _ShellLiveState s) {
    if (!s.powerAvailable) return;
    ref
        .read(desktopPowerModesProvider.notifier)
        .selectSystemProfile(PowerProfile.next(s.powerProfile));
  }

  void _setBrightness(WidgetRef ref, double v, {bool commit = false}) {
    final ctrl = ref.read(displayBrightnessProvider.notifier);
    ctrl.setLevel(output, v);
    if (commit) ctrl.commitLevel(output, v);
  }

  void _lock(WidgetRef ref) {
    onClose();
    unawaited(
      ref.read(sessionPowerProvider.notifier).request(SessionPowerAction.lock),
    );
  }

  void _screenshot(WidgetRef ref) {
    onClose();
    ref.read(systemActionsServiceProvider).takeScreenshot();
  }

  void _mutate(VoidCallback fn) => setState(fn);

  static String _powerLabel(BuildContext context, String profile) =>
      switch (profile) {
        PowerProfile.powerSave => context.tr('Low Power'),
        PowerProfile.performance => context.tr('High Power'),
        _ => context.tr('Balanced'),
      };

  BarSettings _ccSettings(WidgetRef ref) =>
      ref.watch(barSettingsProvider).value ?? BarSettings.defaults;

  static bool _isDefaultControls(List<String> controls) {
    if (controls.length != defaultControls.length) return false;
    for (var i = 0; i < controls.length; i++) {
      if (controls[i] != defaultControls[i]) return false;
    }
    return true;
  }

  bool _hasControl(BarSettings settings, String id) {
    final controls = settings.controls;
    if (id == 'night' || id == 'nightlight') {
      return controls.contains('night') || controls.contains('nightlight');
    }
    if (id == 'powermode') {
      return controls.contains('powermode') || controls.contains('power');
    }
    if (id == 'caffeine') {
      return controls.contains('caffeine') || _isDefaultControls(controls);
    }
    return controls.contains(id);
  }

  List<KitCustomTileDef> _customTiles(BarSettings settings) => <KitCustomTileDef>[
    for (final raw in settings.ccCustomTiles) ?KitCustomTileDef.fromJson(raw),
  ];

  void _toggleCaffeine(WidgetRef ref) =>
      unawaited(ref.read(caffeineProvider.notifier).toggle());

  List<Widget> _chunkedGrid(
    List<Widget> items, {
    required int columns,
    double hGap = 8,
    double vGap = 8,
  }) {
    if (items.isEmpty) return const <Widget>[];
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += columns) {
      if (rows.isNotEmpty) rows.add(SizedBox(height: vGap));
      final rowChildren = <Widget>[];
      for (var c = 0; c < columns; c++) {
        if (c > 0) rowChildren.add(SizedBox(width: hGap));
        final idx = i + c;
        rowChildren.add(
          Expanded(
            child: idx < items.length ? items[idx] : const SizedBox.shrink(),
          ),
        );
      }
      rows.add(Row(children: rowChildren));
    }
    return rows;
  }
}

/// Archetype-styled strip of user-defined custom Control Centre command/shortcut
/// tiles (`BarSettings.ccCustomTiles`).
class _ShellCustomTilesStrip extends StatelessWidget {
  const _ShellCustomTilesStrip({
    required this.tiles,
    required this.radius,
    required this.cardBg,
    required this.borderColor,
    required this.onClose,
    this.square = false,
  });

  final List<KitCustomTileDef> tiles;
  final double radius;
  final Color cardBg;
  final Color borderColor;
  final VoidCallback onClose;
  final bool square;

  @override
  Widget build(BuildContext context) {
    if (tiles.isEmpty) return const SizedBox.shrink();
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += 2) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 6));
      rows.add(
        Row(
          children: <Widget>[
            Expanded(
              child: _ShellCustomTileChip(
                def: tiles[i],
                radius: radius,
                cardBg: cardBg,
                borderColor: borderColor,
                onClose: onClose,
                square: square,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: i + 1 < tiles.length
                  ? _ShellCustomTileChip(
                      def: tiles[i + 1],
                      radius: radius,
                      cardBg: cardBg,
                      borderColor: borderColor,
                      onClose: onClose,
                      square: square,
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

class _ShellCustomTileChip extends StatefulWidget {
  const _ShellCustomTileChip({
    required this.def,
    required this.radius,
    required this.cardBg,
    required this.borderColor,
    required this.onClose,
    required this.square,
  });

  final KitCustomTileDef def;
  final double radius;
  final Color cardBg;
  final Color borderColor;
  final VoidCallback onClose;
  final bool square;

  @override
  State<_ShellCustomTileChip> createState() => _ShellCustomTileChipState();
}

class _ShellCustomTileChipState extends State<_ShellCustomTileChip> {
  bool _on = false;
  String _detail = '';
  bool _running = false;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _syncPolling();
  }

  @override
  void didUpdateWidget(covariant _ShellCustomTileChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.def.statusCommand != widget.def.statusCommand ||
        oldWidget.def.id != widget.def.id) {
      _syncPolling();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  void _syncPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    if (widget.def.kind == KitCustomTileKind.command &&
        widget.def.statusCommand.trim().isNotEmpty) {
      unawaited(_pollStatus());
      _pollTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => unawaited(_pollStatus()),
      );
    }
  }

  Future<void> _pollStatus() async {
    final cmd = widget.def.statusCommand.trim();
    if (cmd.isEmpty) return;
    final res = await runDetached(
      'sh',
      <String>['-c', cmd],
      timeout: const Duration(seconds: 2),
      maxOutputBytes: 4096,
    );
    if (!mounted) return;
    final line = res.stdout
        .split('\n')
        .map((e) => e.trim())
        .firstWhere((e) => e.isNotEmpty, orElse: () => '');
    setState(() {
      _on = res.exitCode == 0;
      _detail = line;
    });
  }

  Future<void> _activate() async {
    if (_running) return;
    final def = widget.def;
    if (def.kind == KitCustomTileKind.shortcut) {
      if (def.command.trim().isEmpty) return;
      await spawnDetachedFireAndForget('sh', <String>['-c', def.command]);
      widget.onClose();
      return;
    }
    final cmd = def.isToggle && _on && def.offCommand.trim().isNotEmpty
        ? def.offCommand
        : def.command;
    if (cmd.trim().isEmpty) return;
    if (def.isToggle || def.statusCommand.trim().isNotEmpty) {
      setState(() => _running = true);
      await runDetached(
        'sh',
        <String>['-c', cmd],
        timeout: const Duration(seconds: 4),
        maxOutputBytes: 4096,
      );
      if (!mounted) return;
      setState(() {
        _running = false;
        if (def.statusCommand.trim().isEmpty && def.isToggle) {
          _on = !_on;
        }
      });
      if (def.statusCommand.trim().isNotEmpty) {
        await _pollStatus();
      }
    } else {
      await spawnDetachedFireAndForget('sh', <String>['-c', cmd]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final def = widget.def;
    final accent = def.accentRgb != null
        ? Color(0xff000000 | def.accentRgb!)
        : style.accent(theme);
    final onAccent = style.onAccent(theme);
    final isStateful = def.isToggle || def.statusCommand.trim().isNotEmpty;
    final active = isStateful && _on;
    final fg = active ? onAccent : theme.colors.textPrimary;
    final sub = active
        ? onAccent.withValues(alpha: 0.78)
        : theme.colors.textSecondary;
    final icon = barIconForName(
      def.iconName,
      fallback: def.kind == KitCustomTileKind.shortcut
          ? BarIcons.playFill
          : BarIcons.boltFill,
    );
    final detail = _detail.isNotEmpty ? _detail : def.subtitle;
    final r = widget.square ? BorderRadius.zero : BorderRadius.circular(widget.radius);

    return Pressable(
      onTap: _running ? null : () => unawaited(_activate()),
      shape: r,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: active ? accent : widget.cardBg,
          borderRadius: r,
          border: Border.all(
            color: active ? accent : widget.borderColor,
            width: 0.8,
          ),
        ),
        child: Row(
          children: <Widget>[
            BarGlyph(icon, size: 14, color: active ? fg : accent),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    def.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.title.copyWith(fontSize: 11.5, color: fg),
                  ),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.caption.copyWith(fontSize: 10, color: sub),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerMediaStrip extends ConsumerWidget {
  const _DrawerMediaStrip({
    required this.services,
    required this.radius,
    required this.padBg,
    this.compact = false,
  });

  final ShellServices services;
  final double radius;
  final Color padBg;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final playback = ref.watch(services.media).value;
    final commands = ref.watch(services.mediaCommands);
    final hasTrack = playback != null && playback.title.trim().isNotEmpty;
    final playing = playback?.playing ?? false;
    final accent = style.accent(theme);
    final artSize = compact ? 32.0 : 38.0;
    final artFallback = Container(
      width: artSize,
      height: artSize,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(style.corner(8)),
      ),
      child: Center(
        child: BarGlyph(BarIcons.playFill, size: 15, color: accent),
      ),
    );

    Widget btn(IconData icon, VoidCallback? onTap, {bool primary = false}) =>
        Pressable(
          onTap: onTap,
          scale: Pressable.small,
          wash: !primary,
          shape: style.disc(26),
          child: Container(
            width: 26,
            height: 26,
            decoration: primary
                ? BoxDecoration(
                    color: accent,
                    borderRadius: style.disc(26),
                  )
                : null,
            child: Center(
              child: BarGlyph(
                icon,
                size: primary ? 11 : 12,
                color: primary
                    ? style.onAccent(theme)
                    : theme.colors.textPrimary.withValues(
                        alpha: onTap == null ? 0.35 : 0.85,
                      ),
              ),
            ),
          ),
        );

    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 12, vertical: 9),
      decoration: BoxDecoration(
        color: padBg,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Row(
        children: <Widget>[
          if (hasTrack && playback.artUrl.trim().isNotEmpty)
            MediaArtwork(
              url: playback.artUrl,
              size: artSize,
              radius: style.corner(8),
              fallback: artFallback,
            )
          else
            artFallback,
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  hasTrack ? playback.title : context.tr('Not Playing'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(
                    fontSize: 12,
                    color: theme.colors.textPrimary,
                  ),
                ),
                if (hasTrack && playback.artistLabel.trim().isNotEmpty)
                  Text(
                    playback.artistLabel,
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
          const SizedBox(width: 4),
          if (!compact) ...<Widget>[
            btn(
              BarIcons.backward,
              playback?.canGoPrevious == true ? commands.previous : null,
            ),
            const SizedBox(width: 2),
          ],
          btn(
            playing ? BarIcons.pauseFill : BarIcons.playFill,
            playback?.available == true ? commands.playPause : null,
            primary: hasTrack,
          ),
          if (!compact) ...<Widget>[
            const SizedBox(width: 2),
            btn(
              BarIcons.forward,
              playback?.canGoNext == true ? commands.next : null,
            ),
          ],
        ],
      ),
    );
  }
}

class _ShellLiveState {
  const _ShellLiveState({
    required this.wifiOn,
    required this.wifiLabel,
    required this.btAvailable,
    required this.btOn,
    required this.btLabel,
    required this.focus,
    required this.dark,
    required this.powerAvailable,
    required this.powerProfile,
    required this.batteryPercent,
    required this.charging,
    required this.volume,
    required this.audible,
    required this.brightness,
  });

  final bool wifiOn;
  final String wifiLabel;
  final bool btAvailable;
  final bool btOn;
  final String btLabel;
  final bool focus;
  final bool dark;
  final bool powerAvailable;
  final String powerProfile;
  final int? batteryPercent;
  final bool charging;
  final double volume;
  final bool audible;
  final double? brightness;
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.icon,
    required this.value,
    required this.enabled,
    required this.onChanged,
    this.onIconTap,
    this.onChangeStart,
    this.onChangeEnd,
    this.onDetail,
    this.detailIcon = BarIcons.chevronRight,
    this.height = 20,
    this.showPercent = false,
  });

  final IconData icon;
  final double value;
  final bool enabled;
  final VoidCallback? onIconTap;
  final VoidCallback? onChangeStart;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;
  final VoidCallback? onDetail;
  final IconData detailIcon;
  final double height;
  final bool showPercent;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final iconWidget = SizedBox(
      width: 24,
      height: 24,
      child: Center(
        child: BarGlyph(
          icon,
          size: 15,
          color: enabled
              ? theme.colors.textPrimary
              : theme.colors.textTertiary,
        ),
      ),
    );
    return Row(
      children: <Widget>[
        onIconTap != null
            ? Pressable(
                onTap: onIconTap,
                shape: BorderRadius.circular(12),
                wash: true,
                child: iconWidget,
              )
            : iconWidget,
        const SizedBox(width: 6),
        Expanded(
          child: MacSlider(
            value: value,
            enabled: enabled,
            height: height,
            onChangeStart: onChangeStart,
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ),
        if (showPercent) ...<Widget>[
          const SizedBox(width: 6),
          SizedBox(
            width: 34,
            child: Text(
              '${(value * 100).round()}%',
              textAlign: TextAlign.right,
              style: BarType.caption.copyWith(
                fontSize: 11,
                color: theme.colors.textSecondary,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
        if (onDetail != null) ...<Widget>[
          const SizedBox(width: 4),
          Pressable(
            onTap: onDetail,
            shape: BorderRadius.circular(12),
            wash: true,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: BarGlyph(
                detailIcon,
                size: 11,
                color: theme.colors.textSecondary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _CompactPowerFooter extends StatelessWidget {
  const _CompactPowerFooter({
    required this.batteryPercent,
    required this.charging,
    required this.radius,
    required this.onSettings,
    required this.onLock,
    required this.onReboot,
    required this.onShutdown,
  });

  final int? batteryPercent;
  final bool charging;
  final double radius;
  final VoidCallback onSettings;
  final VoidCallback onLock;
  final VoidCallback onReboot;
  final VoidCallback onShutdown;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final bg = theme.colors.surfaceContainerHigh;
    final fg = theme.colors.textPrimary;

    Widget iconBtn(IconData icon, VoidCallback onTap) => Pressable(
      onTap: onTap,
      shape: BorderRadius.circular(radius),
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: BarGlyph(icon, size: 14, color: fg),
      ),
    );

    return Row(
      children: <Widget>[
        if (batteryPercent != null)
          Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(radius),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                BarGlyph(
                  charging ? BarIcons.boltFill : BarIcons.battery75,
                  size: 13,
                  color: fg,
                ),
                const SizedBox(width: 5),
                Text(
                  '$batteryPercent%',
                  style: BarType.caption.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        const Spacer(),
        iconBtn(BarIcons.gear, onSettings),
        const SizedBox(width: 6),
        iconBtn(BarIcons.lockFill, onLock),
        const SizedBox(width: 6),
        iconBtn(BarIcons.arrowClockwise, onReboot),
        const SizedBox(width: 6),
        iconBtn(BarIcons.power, onShutdown),
      ],
    );
  }
}
