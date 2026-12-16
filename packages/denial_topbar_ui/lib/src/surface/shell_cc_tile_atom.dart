import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_design/tile_pack.dart' show TileSize;
import 'package:denial_flutter_sdk/models.dart' show DisplayOutput;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show PowerProfile, systemActionsServiceProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show
        CcTileOptionSchemaCatalog,
        CcTileVisualSkin,
        KitModPanelScope,
        KitModTileGridScope;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_tile_builders.dart';
import 'package:denial_module_engine/kit_tiles.dart';
import 'package:denial_services/caffeine.dart';
import 'package:denial_services/clipboard_watch.dart' show barClipboardProvider;
import 'package:denial_services/kit_requests.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/screen_tools.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart'
    show BarCcSliderReading, BarSettings, BarSettingsOps;
import '../island/island_timer.dart';
import '../l10n.dart';
import '../panels/cc_macos_extra_tiles.dart';
import '../panels/cc_media_tile.dart';
import '../panels/cc_subpages.dart' show TimerWatch;
import '../panels/cc_tile_primitives.dart';
import '../panels/focus_subpage.dart' show focusTimer;
import '../shell_power_profiles.dart';
import '../panels/media_atoms.dart' show MediaWaveformAtom;
import '../panels/popovers.dart' show outputDeviceIcon;
import '../panels/vitals_atoms.dart'
    show ShellVitalsBarsAtom, ShellVitalsGraphAtom, ShellVitalsRingsAtom;
import '../panels/weather_forecast_views.dart' show weatherIconAndLabelForWmo;
import '../panels/weather_widget.dart' show cachedWeatherSummary;
import 'cc_tile_skin.dart';
import 'shell_bar_status_atoms.dart' show ShellBusTopicView;

export 'shell_panel_chrome_atoms.dart';

/// Measures [ctx]'s global bounding box into [shellSurfaceRuntime] for
/// `tileMorph` subpage transitions and dispatches `surface.push_subpage`.
void pushShellSubpageFromTile(
  BuildContext ctx,
  String subpageId, {
  double? cornerRadius,
}) {
  final cb = KitModPanelScope.of(ctx);
  final sid = cb.surfaceId ?? '';
  final out = cb.output?.name ?? '';
  if (sid.isEmpty) return;
  final box = ctx.findRenderObject() as RenderBox?;
  if (box != null && box.hasSize) {
    final topLeft = box.localToGlobal(Offset.zero);
    final bottomRight = box.localToGlobal(box.size.bottomRight(Offset.zero));
    final globalRect = Rect.fromPoints(topLeft, bottomRight);
    final style = KitStyle.of(ctx);
    final shortEdge = globalRect.width < globalRect.height
        ? globalRect.width
        : globalRect.height;
    shellSurfaceRuntime.setSubpageAnchor(
      out,
      sid,
      left: globalRect.left,
      top: globalRect.top,
      width: globalRect.width,
      height: globalRect.height,
      radius: cornerRadius == null
          ? style.pill(shortEdge)
          : style.corner(cornerRadius),
    );
  }
  unawaited(
    shellActions.dispatch(
      ShellActionEnvelope(
        id: 'surface.push_subpage',
        params: <String, Object?>{'subpageId': subpageId},
        target: ShellActionTarget(
          surfaceId: sid,
          outputName: out.isEmpty ? null : out,
        ),
      ),
    ),
  );
}

void _closeAndRun(VoidCallback fn) {
  unawaited(
    shellActions.dispatch(const ShellActionEnvelope(id: 'surface.close')),
  );
  fn();
}

typedef _FitTileFn =
    Widget Function({
      required IconData icon,
      required bool on,
      required VoidCallback? onToggle,
      VoidCallback? onOpen,
      String? title,
      String? detail,
      Color colour,
      bool stateless,
      bool ticking,
    });

/// Renders any Control Centre tile ID (`wifi`, `bluetooth`, `focus`, `dark`,
/// `night`, `nightlight`, `screenshot`, `power`, `recording`, `media`,
/// `display`, `sound`, `battery`, `timer`, `lock`, `desktop`, `session`,
/// `tray`, `search`, `settings`, `caffeine`, `powermode`, `colorpicker`,
/// `clipboard`, `wallpaper`, `rotateLock`, `input`, `shortcuts`, `vitals`,
/// `vpn`, `weather`, or custom `kitTileBuilders` modules) adapting cleanly to
/// [size], persisted per-tile `optionsSchema`, and active [CcTileVisualSkin].
class ShellCcTileAtom extends ConsumerWidget {
  const ShellCcTileAtom({
    required this.tileId,
    required this.size,
    required this.services,
    this.trayFolded = const <String>[],
    super.key,
  });

  final String tileId;
  final TileSize size;
  final ShellServices services;
  final List<String> trayFolded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final skin = resolveActiveCcTileSkin(context);
    final cb = KitModPanelScope.of(context);
    final output = cb.output ?? ref.watch(displayLayoutProvider)?.mainOutput;
    final settings = ref.watch(barSettingsProvider).value;
    final canonicalId = CcTileOptionSchemaCatalog.canonicalTileId(tileId);
    final regSpec = kitTileRegistry.byId(tileId) ?? kitTileRegistry.byId(canonicalId);
    final tileOpts = CcTileOptionSchemaCatalog.resolve(
      tileId,
      settings?.partOptionsFor('cc.tile.$tileId'),
    );
    final sliderMode = settings?.ccSliderReading ?? BarCcSliderReading.followLook;
    final bool? baseReading = switch (sliderMode) {
      BarCcSliderReading.always => true,
      BarCcSliderReading.hidden => false,
      _ => null,
    };
    final bool onlyWhileDragging =
        sliderMode == BarCcSliderReading.whileDragging;
    final label = regSpec != null && regSpec.isCustom
        ? regSpec.title
        : context.tr(regSpec?.title ?? tileId);
    final gridCols = KitModTileGridScope.maybeOf(context)?.config.columns ?? 4;
    final wide = size.w > 1 || (skin != CcTileVisualSkin.liquidGlass && gridCols <= 2);
    final isSquare = size.w == 2 && size.h == 2;
    final showDetailOpt = tileOpts['showDetail'] != false;

    Widget fit({
      required IconData icon,
      required bool on,
      required VoidCallback? onToggle,
      VoidCallback? onOpen,
      String? title,
      String? detail,
      Color colour = macBlue,
      bool stateless = false,
      bool ticking = false,
    }) {
      final resolvedDetail = !showDetailOpt
          ? ''
          : (detail ?? (stateless ? '' : context.tr(on ? 'On' : 'Off')));
      if (skin != CcTileVisualSkin.liquidGlass) {
        return CcSkinnedControlTile(
          skin: skin,
          icon: icon,
          on: on,
          title: title ?? label,
          detail: resolvedDetail,
          wide: wide,
          isSquare2x2: isSquare,
          onToggle: onToggle,
          onOpen: onOpen,
          colour: colour,
          stateless: stateless,
        );
      }
      if (!wide) {
        return CcRoundTile(
          icon: icon,
          on: on,
          colour: colour,
          stateless: stateless,
          onTap: onToggle ?? onOpen,
        );
      }
      return CcCapsuleTile(
        icon: icon,
        on: on,
        colour: colour,
        title: title ?? label,
        detail: resolvedDetail,
        ticking: ticking,
        onToggle: onToggle,
        onOpen: onOpen,
      );
    }

    switch (canonicalId) {
      case 'wifi':
        return _buildWifi(context, ref, fit, tileOpts);
      case 'bluetooth':
        return _buildBluetooth(context, ref, fit, tileOpts);
      case 'media':
        if (size.h == 1) {
          final playback = ref.watch(services.media).value;
          final cmds = ref.watch(services.mediaCommands);
          final playing = playback?.playing ?? false;
          final title = playback?.title ?? '';
          return fit(
            icon: playing ? BarIcons.pauseFill : BarIcons.playFill,
            on: playing,
            colour: macRed,
            title: title.isNotEmpty ? title : context.tr('Now Playing'),
            detail: playback?.artistLabel ?? context.tr(playing ? 'Playing' : 'Paused'),
            onToggle: (playback?.available ?? false) ? cmds.playPause : () => pushShellSubpageFromTile(context, 'media'),
            onOpen: () => pushShellSubpageFromTile(context, 'media'),
          );
        }
        if (tileOpts['visualStyle'] == 'waveform') {
          return _buildMediaWaveformTile(context, tileOpts);
        }
        return CcMediaTile(
          services: services,
          showAlbumArt: tileOpts['showAlbumArt'] != false,
          showPlayerSwitch: tileOpts['showPlayerSwitch'] != false,
          onOpen: () => pushShellSubpageFromTile(context, 'media', cornerRadius: 28),
        );
      case 'media_waveform':
        return _buildMediaWaveformTile(context, tileOpts);
      case 'focus':
        return _buildFocus(context, ref, fit, tileOpts);
      case 'dark':
        final dark = ref.watch(shellSettingsProvider.select(kitSystemIsDark));
        return fit(
          icon: BarIcons.circleHalf,
          on: dark,
          colour: const Color(0xff636366),
          onToggle: () => setKitSystemDarkMode(ref, !dark),
        );
      case 'night':
        return ValueListenableBuilder<bool>(
          valueListenable: NightLight.enabled,
          builder: (ctx, night, _) => fit(
            icon: night ? BarIcons.sunMaxFill : BarIcons.sunMax,
            on: night,
            colour: macOrange,
            detail: night ? '${tileOpts['warmthKelvin'] ?? 4000}K' : ctx.tr('Off'),
            onToggle: NightLight.toggle,
          ),
        );
      case 'display':
        return _buildDisplay(context, ref, output, baseReading, onlyWhileDragging, tileOpts);
      case 'sound':
        return _buildSound(context, ref, cb.floatingGlass, baseReading, onlyWhileDragging, tileOpts);
      case 'kbdBacklight':
        return CcKbdBacklightTile(
          alwaysShowReading: baseReading,
          onlyWhileDragging: onlyWhileDragging,
          showPct: tileOpts['showPercentage'] != false,
        );
      case 'stageManager':
        return CcStageManagerTile(fit: fit);
      case 'airdrop':
        return CcAirDropTile(fit: fit, services: services);
      case 'power':
      case 'powermode':
        return _buildPower(context, ref, canonicalId, fit);
      case 'battery':
        return _buildBattery(context, ref, fit, tileOpts);
      case 'vpn':
        return _buildVpn(context, fit, tileOpts);
      case 'weather':
        return _buildWeather(context, fit, tileOpts);
      case 'vitals':
        return _buildVitals(context, ref, fit, tileOpts);
      case 'vitals_graph':
        return _buildVitalsCard(
          context,
          ShellVitalsGraphAtom(
            services: services,
            compact: size.w <= 2,
            showTemp: tileOpts['showTemp'] != false,
            height: size.w <= 2 ? 48 : 62,
          ),
        );
      case 'vitals_bars':
        return _buildVitalsCard(
          context,
          ShellVitalsBarsAtom(
            services: services,
            compact: size.h <= 1 || size.w <= 2,
          ),
        );
      case 'vitals_rings':
        return _buildVitalsCard(
          context,
          ShellVitalsRingsAtom(
            services: services,
            compact: size.w <= 2,
          ),
        );
      default:
        return _buildMiscTile(context, ref, fit, canonicalId, label, isSquare, output, settings, regSpec, tileOpts);
    }
  }

  Widget _buildWifi(BuildContext context, WidgetRef ref, _FitTileFn fit, Map<String, Object?> opts) {
    final on = ref.watch(networkConnectivityProvider.select((s) => s.snapshot.wirelessEnabled));
    final wifi = ref.watch(services.connectedWifi);
    final showSsid = opts['showSsid'] != false;
    final showSpeed = opts['showSpeed'] == true;
    final openOnTap = opts['tapAction'] == 'subpage';
    final detail = !on
        ? context.tr('Off')
        : (!showSsid || (wifi?.ssid.isEmpty ?? true))
        ? context.tr('On')
        : (showSpeed ? '${wifi!.ssid} (Wi-Fi)' : wifi!.ssid);
    return fit(
      icon: on ? BarIcons.wifi : BarIcons.wifiSlash,
      on: on,
      title: 'Wi-Fi',
      detail: detail,
      onToggle: openOnTap
          ? () => pushShellSubpageFromTile(context, 'wifi')
          : () => ref.read(networkConnectivityProvider.notifier).setWirelessEnabled(!on),
      onOpen: () => pushShellSubpageFromTile(context, 'wifi'),
    );
  }

  Widget _buildBluetooth(BuildContext context, WidgetRef ref, _FitTileFn fit, Map<String, Object?> opts) {
    final bt = ref.watch(
      bluetoothProvider.select((b) {
        final names = <String>[for (final d in b.devices) if (d.connected) d.name];
        return (available: b.available, powered: b.powered, connected: names.join(', '), count: names.length);
      }),
    );
    final on = bt.available && bt.powered;
    final showName = opts['showDeviceName'] != false;
    final detail = !bt.available
        ? context.tr('Unavailable')
        : !on
        ? context.tr('Off')
        : bt.count == 0
        ? context.tr('On')
        : (showName ? bt.connected : '${bt.count} connected');
    return fit(
      icon: BarIcons.bluetooth,
      on: on,
      title: context.tr('Bluetooth'),
      detail: detail,
      onToggle: bt.available ? () => ref.read(bluetoothProvider.notifier).togglePower() : null,
      onOpen: () => pushShellSubpageFromTile(context, 'bluetooth'),
    );
  }

  Widget _buildFocus(BuildContext context, WidgetRef ref, _FitTileFn fit, Map<String, Object?> opts) {
    final focus = ref.watch(desktopNotificationsProvider.select((s) => s.doNotDisturb));
    return ListenableBuilder(
      listenable: focusTimer,
      builder: (ctx, _) => fit(
        icon: BarIcons.moonFill,
        on: focus,
        colour: macPurple,
        title: context.tr('Focus'),
        detail: !focus
            ? context.tr('Off')
            : (focusTimer.active ? focusTimer.formattedRemaining() : context.tr('On')),
        onToggle: () {
          if (focus) focusTimer.cancel();
          ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb();
        },
        onOpen: () => pushShellSubpageFromTile(ctx, 'focus'),
      ),
    );
  }

  Widget _buildDisplay(
    BuildContext context,
    WidgetRef ref,
    DisplayOutput? output,
    bool? baseReading,
    bool onlyWhileDragging,
    Map<String, Object?> opts,
  ) {
    final level = output == null
        ? null
        : ref.watch(displayBrightnessProvider.select((s) => s.levels[output.monitorId]));
    final brightness = ref.read(displayBrightnessProvider.notifier);
    final showPct = opts['showPercentage'] != false;
    final reading = !showPct || level == null ? null : '${(level * 100).round()}%';
    return CcSliderTile(
      label: context.tr('Display'),
      reading: reading,
      alwaysShowReading: showPct ? baseReading : false,
      onlyWhileDragging: onlyWhileDragging,
      value: level ?? 0,
      enabled: output != null && level != null,
      leading: BarIcons.sunMax,
      trailing: BarIcons.sunMaxFill,
      onOpen: opts['nightlightQuickToggle'] == true
          ? NightLight.toggle
          : () => pushShellSubpageFromTile(context, 'display', cornerRadius: CcTileMetrics.sliderRadius),
      onChanged: (v) {
        if (output != null) brightness.setLevel(output, v);
      },
      onChangeEnd: (v) {
        if (output != null) brightness.commitLevel(output, v);
      },
    );
  }

  Widget _buildSound(
    BuildContext context,
    WidgetRef ref,
    bool floatingGlass,
    bool? baseReading,
    bool onlyWhileDragging,
    Map<String, Object?> opts,
  ) {
    final volume = ref.watch(services.volume);
    final audible = ref.watch(services.volumeAvailable);
    final headphones = ref.watch(
      audioDevicesProvider.select((s) {
        final active = s.activeDevice;
        return active != null && outputDeviceIcon(active) == BarIcons.headphones;
      }),
    );
    final style = KitStyle.of(context);
    final whiteDisc = floatingGlass;
    final showPct = opts['showPercentage'] != false;
    final showOutIcon = opts['showOutputIcon'] != false;
    return CcSliderTile(
      label: context.tr('Sound'),
      reading: showPct && audible ? '${(volume * 100).round()}%' : null,
      alwaysShowReading: showPct ? baseReading : false,
      onlyWhileDragging: onlyWhileDragging,
      value: volume,
      enabled: audible,
      leading: volume <= 0.001
          ? BarIcons.speakerSlashFill
          : (headphones && showOutIcon ? BarIcons.headphones : BarIcons.speaker1Fill),
      trailingWidget: Pressable(
        onTap: () => pushShellSubpageFromTile(context, 'sound', cornerRadius: CcTileMetrics.sliderRadius),
        focusable: false,
        scale: Pressable.small,
        wash: true,
        darken: true,
        shape: style.disc(30),
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            borderRadius: style.disc(30),
            color: whiteDisc
                ? const Color(0xffffffff)
                : context.shellTheme.colors.textPrimary.withValues(alpha: 0.14),
          ),
          child: BarGlyph(
            headphones ? BarIcons.headphones : BarIcons.speaker3Fill,
            size: 15,
            color: whiteDisc ? style.accent(context.shellTheme) : context.shellTheme.colors.textPrimary,
          ),
        ),
      ),
      onOpen: () => pushShellSubpageFromTile(context, 'sound', cornerRadius: CcTileMetrics.sliderRadius),
      onChangeStart: services.beginVolumeInteraction,
      onChanged: services.setVolume,
      onChangeEnd: services.commitVolume,
    );
  }

  Widget _buildPower(BuildContext context, WidgetRef ref, String id, _FitTileFn fit) {
    final power = ref.watch(desktopPowerModesProvider);
    final available =
        ref.watch(availablePowerProfilesProvider).asData?.value ??
        const <String>[];
    final profile = power.systemProfile;
    final saving = profile == PowerProfile.powerSave;
    final fast = profile == PowerProfile.performance;
    final detail = !power.systemAvailable
        ? context.tr('Unavailable')
        : switch (profile) {
            PowerProfile.powerSave => context.tr('Low Power'),
            PowerProfile.performance => context.tr('Performance'),
            _ => context.tr('Balanced'),
          };
    return fit(
      icon: fast ? BarIcons.boltFill : BarIcons.bolt,
      on: power.systemAvailable && (saving || fast),
      colour: saving ? (id == 'powermode' ? macGreen : macYellow) : (id == 'powermode' ? macOrange : macBlue),
      title: id == 'powermode' ? context.tr('Power Profile') : context.tr('Power Mode'),
      detail: detail,
      onToggle: power.systemAvailable
          ? () => unawaited(
              ref
                  .read(desktopPowerModesProvider.notifier)
                  .selectSystemProfile(
                    nextAvailablePowerProfile(profile, available),
                  ),
            )
          : null,
      onOpen: id == 'powermode' ? () => pushShellSubpageFromTile(context, 'powermode') : null,
    );
  }

  Widget _buildBattery(BuildContext context, WidgetRef ref, _FitTileFn fit, Map<String, Object?> opts) {
    final battery = ref.watch(services.battery);
    final plugged = battery.charging || ref.watch(upowerProvider.select((s) => s.snapshot?.onBattery == false));
    final cap = battery.capacity ?? 0;
    final detail = plugged ? '$cap%, ${context.tr('Charging')}' : '$cap%';
    return fit(
      icon: plugged ? BarIcons.boltFill : BarIcons.batteryFull,
      on: plugged,
      colour: macGreen,
      title: context.tr('Battery'),
      detail: detail,
      onToggle: () => pushShellSubpageFromTile(context, 'battery'),
      onOpen: () => pushShellSubpageFromTile(context, 'battery'),
    );
  }

  Widget _buildVpn(BuildContext context, _FitTileFn fit, Map<String, Object?> opts) {
    final showName = opts['showProfileName'] != false;
    return ShellBusTopicView(
      topics: const <String>['vpn'],
      builder: (ctx, snap) {
        final vpn = (snap['vpn'] as Map?)?.cast<String, Object?>() ?? const <String, Object?>{};
        final connected = vpn['connected'] == true;
        final activeName = (vpn['activeName']?.toString() ?? '').trim();
        return fit(
          icon: BarIcons.lockShieldFill,
          on: connected,
          title: 'VPN',
          detail: !connected
              ? ctx.tr('Off')
              : (showName && activeName.isNotEmpty ? activeName : ctx.tr('Connected')),
          onToggle: () => unawaited(shellActions.dispatch(const ShellActionEnvelope(id: 'vpn.toggle'))),
        );
      },
    );
  }

  Widget _buildWeather(BuildContext context, _FitTileFn fit, Map<String, Object?> opts) {
    final f = opts['weatherUnit'] == 'f';
    final cityOpt = (opts['weatherCity']?.toString() ?? '').trim();
    return ShellBusTopicView(
      topics: const <String>['weather'],
      builder: (ctx, snap) {
        final busW = (snap['weather'] as Map?)?.cast<String, Object?>();
        final cached = cachedWeatherSummary;
        final wmo = (busW?['wmoCode'] as num?)?.toInt();
        final rawTempC = (busW?['tempC'] as num?)?.toDouble() ?? cached?.tempC.toDouble();
        final cond = busW != null && wmo != null
            ? weatherIconAndLabelForWmo(wmo).$2
            : (cached?.condition ?? '');
        final icon = busW != null && wmo != null
            ? weatherIconAndLabelForWmo(wmo).$1
            : (cached?.icon ?? BarIcons.cloudSunFill);
        final tempStr = rawTempC == null
            ? '--'
            : '${f ? ((rawTempC * 9 / 5) + 32).round() : rawTempC.round()}${f ? '°F' : '°'}';
        final labelCity = cityOpt.isNotEmpty
            ? cityOpt
            : (busW?['city']?.toString() ?? cached?.city ?? ctx.tr('Weather'));
        final detail = cond.isNotEmpty ? '$tempStr $cond' : tempStr;
        return fit(
          icon: icon,
          on: rawTempC != null,
          colour: macOrange,
          title: labelCity,
          detail: detail,
          onToggle: () => unawaited(shellActions.dispatch(const ShellActionEnvelope(id: 'weather.refresh'))),
        );
      },
    );
  }

  Widget _buildMediaWaveformTile(
    BuildContext context,
    Map<String, Object?> opts,
  ) {
    final radius = KitStyle.of(context).corner(22);
    return CcTileSurface(
      radius: radius,
      child: Pressable(
        onTap: () => pushShellSubpageFromTile(context, 'media', cornerRadius: 22),
        scale: Pressable.small,
        wash: false,
        shape: BorderRadius.circular(radius),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Center(
            child: MediaWaveformAtom(
              services: services,
              compact: size.w <= 2 || size.h <= 1,
              options: <String, Object?>{
                'showWaveform': opts['showWaveform'] != false && size.h >= 2,
                'showProgressRing': opts['showProgressRing'] != false,
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVitalsCard(BuildContext context, Widget child) {
    final radius = KitStyle.of(context).corner(22);
    return CcTileSurface(
      radius: radius,
      child: Pressable(
        onTap: () => pushShellSubpageFromTile(context, 'vitals', cornerRadius: 22),
        scale: Pressable.small,
        wash: true,
        shape: BorderRadius.circular(radius),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Center(child: child),
        ),
      ),
    );
  }

  Widget _buildVitals(BuildContext context, WidgetRef ref, _FitTileFn fit, Map<String, Object?> opts) {
    final visual = (opts['visualStyle']?.toString() ?? 'auto').trim();
    if (visual == 'graph' || (visual == 'auto' && size.w >= 4 && size.h >= 2)) {
      return _buildVitalsCard(
        context,
        ShellVitalsGraphAtom(
          services: services,
          compact: size.w <= 2,
          showTemp: true,
          height: size.w <= 2 ? 48 : 62,
        ),
      );
    }
    if (visual == 'bars') {
      return _buildVitalsCard(
        context,
        ShellVitalsBarsAtom(
          services: services,
          compact: size.h <= 1 || size.w <= 2,
        ),
      );
    }
    if (visual == 'rings' || (visual == 'auto' && size.w >= 2 && size.h >= 2)) {
      return _buildVitalsCard(
        context,
        ShellVitalsRingsAtom(
          services: services,
          compact: size.w <= 2,
        ),
      );
    }
    final cpu = ref.watch(services.cpu).current;
    final showPct = opts['showPercentage'] != false;
    return fit(
      icon: BarIcons.cpu,
      on: (cpu ?? 0) > 0.8,
      colour: (cpu ?? 0) > 0.8 ? macRed : macBlue,
      title: context.tr('System Vitals'),
      detail: !showPct || cpu == null ? context.tr('Monitor') : 'CPU ${(cpu * 100).round()}%',
      onToggle: () => pushShellSubpageFromTile(context, 'vitals'),
      onOpen: () => pushShellSubpageFromTile(context, 'vitals'),
    );
  }

  Widget _buildMiscTile(
    BuildContext context,
    WidgetRef ref,
    _FitTileFn fit,
    String canonicalId,
    String label,
    bool isSquare,
    DisplayOutput? output,
    BarSettings? settings,
    KitTileSpec? regSpec,
    Map<String, Object?> opts,
  ) {
    final customKey = kitTileBuilders.contains(tileId)
        ? tileId
        : (kitTileBuilders.contains(canonicalId) ? canonicalId : null);
    if (customKey != null) {
      final tileSize =
          KitTileSize.fromDims(size.w, size.h) ??
          regSpec?.defaultSize ??
          KitTileSize.s2x1;
      return CcTileSurface(
        radius: KitStyle.of(context).corner(22),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child:
              kitTileBuilders.build(
                context,
                customKey,
                KitTileBuildContext(
                  id: customKey,
                  size: tileSize,
                  onClosePanel: () => unawaited(
                    shellActions.dispatch(
                      const ShellActionEnvelope(id: 'surface.close'),
                    ),
                  ),
                ),
              ) ??
              const SizedBox.shrink(),
        ),
      );
    }
    switch (canonicalId) {
      case 'screenshot':
        return fit(
          icon: BarIcons.camera,
          on: false,
          stateless: true,
          onToggle: () => _closeAndRun(() {
            ScreenTools.watchCompositorScreenshot();
            ref.read(systemActionsServiceProvider).takeScreenshot();
          }),
        );
      case 'recording':
        final rec = ref.watch(screenRecordingProvider.select((s) => (recording: s.recording, available: s.available)));
        return fit(icon: BarIcons.circleFill, on: rec.recording, colour: macRed, title: context.tr('Screen Recording'), detail: !rec.available ? context.tr('Unavailable') : context.tr(rec.recording ? 'On' : 'Off'), onToggle: rec.available ? () => _closeAndRun(() => ref.read(screenRecordingProvider.notifier).toggle()) : null);
      case 'timer':
        final mins = (opts['defaultMinutes'] as num?)?.round() ?? 5;
        return TimerWatch(builder: (ctx, now) => fit(icon: BarIcons.timer, on: islandTimer.active, colour: macOrange, title: context.tr('Timer'), detail: islandTimer.active ? clockSpan(islandTimer.remaining(now)) : ctx.tr('Off'), ticking: islandTimer.active, onToggle: () => islandTimer.active ? islandTimer.cancel() : islandTimer.start(Duration(minutes: mins.clamp(1, 60)), now), onOpen: () => pushShellSubpageFromTile(ctx, 'timer')));
      case 'lock':
        return fit(icon: BarIcons.lockFill, on: false, stateless: true, onToggle: () => _closeAndRun(() => ref.read(sessionPowerProvider.notifier).request(SessionPowerAction.lock)));
      case 'desktop':
        final active = ref.watch(services.desktopVisible);
        if (isSquare && resolveActiveCcTileSkin(context) == CcTileVisualSkin.liquidGlass) {
          return CcLargeActionTile(icon: BarIcons.desktopcomputer, label: label, on: active, onTap: () => _closeAndRun(services.toggleDesktop));
        }
        return fit(icon: BarIcons.desktopcomputer, on: active, onToggle: () => _closeAndRun(services.toggleDesktop));
      case 'session':
        return const CcPowerRow();
      case 'tray':
        return settings == null || trayFolded.isEmpty ? const SizedBox.shrink() : CcTrayShelf(services: services, settings: settings, itemIds: trayFolded);
      case 'search':
        return fit(icon: BarIcons.search, on: false, stateless: true, onToggle: () => _closeAndRun(() => KitRequests.triggerSearch(fallback: services.toggleLauncher, monitorId: output?.monitorId)));
      case 'settings':
        return fit(icon: BarIcons.gear, on: false, stateless: true, onToggle: () => _closeAndRun(() => unawaited(shellActions.dispatch(const ShellActionEnvelope(id: 'dialog.open', params: <String, Object?>{'kind': 'settings'})))));
      case 'caffeine':
        final caf = ref.watch(caffeineProvider);
        return fit(icon: BarIcons.boltFill, on: caf.active, colour: macOrange, title: context.tr('Caffeine'), detail: caf.active ? (caf.isTimed ? caf.formattedRemaining : context.tr('Keep Awake')) : context.tr('Off'), ticking: caf.isTimed, onToggle: caf.busy ? null : () => unawaited(ref.read(caffeineProvider.notifier).toggle()), onOpen: () => pushShellSubpageFromTile(context, 'caffeine'));
      case 'airplane':
        final air = ref.watch(airplaneModeProvider);
        return fit(
          icon: KitIcons.airplane,
          on: air.enabled,
          colour: macOrange,
          title: context.tr('Airplane Mode'),
          detail: context.tr(air.enabled ? 'On' : 'Off'),
          onToggle: air.busy
              ? null
              : () => unawaited(ref.read(airplaneModeProvider.notifier).toggle()),
        );
      case 'colorpicker':
        return fit(icon: BarIcons.paintbrushFill, on: false, stateless: true, onToggle: () => _closeAndRun(() => unawaited(ScreenTools.pickColor())));
      case 'clipboard':
        final count = ref.watch(barClipboardProvider.select((s) => s.entries.length));
        return fit(icon: BarIcons.clipboard, on: false, title: context.tr('Clipboard'), detail: count > 0 ? '$count' : context.tr('Empty'), onToggle: () => pushShellSubpageFromTile(context, 'clipboard'), onOpen: () => pushShellSubpageFromTile(context, 'clipboard'));
      case 'wallpaper':
        return fit(icon: BarIcons.rectangleStack, on: false, stateless: true, onToggle: () => _closeAndRun(() => unawaited(ref.read(denialBridgeProvider).openWallpaperSelector())));
      case 'rotateLock':
        final rot = ref.watch(rotationLockProvider);
        return fit(icon: BarIcons.lockFill, on: rot.locked, onToggle: rot.supported && !rot.busy ? () => unawaited(ref.read(rotationLockProvider.notifier).toggle()) : null);
      case 'input':
        final input = ref.watch(inputDeviceCapabilitiesProvider);
        final caps = input.capabilities;
        final detail = !caps.hasTouchpad ? context.tr('Unavailable') : '${caps.tapToClickEnabled ? context.tr('Tap') : context.tr('Click')} / ${caps.naturalScrollEnabled ? context.tr('Natural') : context.tr('Standard')}';
        return fit(icon: BarIcons.sliderHorizontal3, on: caps.hasTouchpad && (caps.tapToClickEnabled || caps.naturalScrollEnabled), title: context.tr('Touchpad'), detail: detail, onToggle: caps.hasTouchpad && !input.busy ? () => ref.read(inputDeviceCapabilitiesProvider.notifier).setTapToClick(!caps.tapToClickEnabled) : null, onOpen: () => pushShellSubpageFromTile(context, 'input'));
      case 'shortcuts':
        return fit(icon: BarIcons.capslock, on: false, title: context.tr('Shortcuts'), detail: context.tr('Cheat Sheet'), onToggle: () => pushShellSubpageFromTile(context, 'shortcuts'), onOpen: () => pushShellSubpageFromTile(context, 'shortcuts'));
    }
    return const SizedBox.shrink();
  }
}
