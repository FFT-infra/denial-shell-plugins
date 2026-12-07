import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_design/tile_pack.dart' show TileSize;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show PowerProfile, systemActionsServiceProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show KitModPanelScope;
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
import '../bar_settings.dart' show BarCcSliderReading;
import '../island/island_timer.dart';
import '../l10n.dart';
import '../panels/cc_media_tile.dart';
import '../panels/cc_subpages.dart' show TimerWatch;
import '../panels/cc_tile_primitives.dart';
import '../panels/focus_subpage.dart' show focusTimer;
import '../panels/popovers.dart' show outputDeviceIcon;

export 'shell_panel_chrome_atoms.dart';

/// Measures [ctx]'s global bounding box into [shellSurfaceRuntime] for
/// `tileMorph` subpage transitions and dispatches `surface.push_subpage`.
void pushShellSubpageFromTile(
  BuildContext ctx,
  String subpageId, {
  double cornerRadius = 24,
}) {
  final cb = KitModPanelScope.of(ctx);
  final sid = cb.surfaceId ?? '';
  final out = cb.output?.name ?? '';
  if (sid.isEmpty) return;
  final box = ctx.findRenderObject() as RenderBox?;
  if (box != null && box.hasSize) {
    final topLeft = box.localToGlobal(Offset.zero);
    shellSurfaceRuntime.setSubpageAnchor(
      out,
      sid,
      left: topLeft.dx,
      top: topLeft.dy,
      width: box.size.width,
      height: box.size.height,
      radius: KitStyle.of(ctx).corner(cornerRadius),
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

/// Renders any Control Centre tile ID (`wifi`, `bluetooth`, `focus`, `dark`,
/// `night`, `screenshot`, `power`, `recording`, `media`, `display`, `sound`,
/// `battery`, `timer`, `lock`, `desktop`, `session`, `tray`, `search`,
/// `settings`, `caffeine`, `powermode`, `colorpicker`, `clipboard`,
/// `wallpaper`, `rotateLock`, `input`, `shortcuts`, `vitals`, or custom
/// `kitTileBuilders` modules) adapting cleanly to [size].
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
    final cb = KitModPanelScope.of(context);
    final output = cb.output ?? ref.watch(displayLayoutProvider)?.mainOutput;
    final settings = ref.watch(barSettingsProvider).value;
    final regSpec = kitTileRegistry.byId(tileId);
    final sliderMode = settings?.ccSliderReading ?? BarCcSliderReading.followLook;
    final bool? alwaysReading = switch (sliderMode) {
      BarCcSliderReading.always => true,
      BarCcSliderReading.hidden => false,
      _ => null,
    };
    final bool onlyWhileDragging =
        sliderMode == BarCcSliderReading.whileDragging;
    final label = regSpec != null && regSpec.isCustom
        ? regSpec.title
        : context.tr(regSpec?.title ?? tileId);
    final wide = size.w > 1;
    final isSquare = size.w == 2 && size.h == 2;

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
        detail:
            detail ??
            (stateless ? '' : context.tr(on ? 'On' : 'Off')),
        ticking: ticking,
        onToggle: onToggle,
        onOpen: onOpen,
      );
    }

    switch (tileId) {
      case 'wifi':
        final on = ref.watch(
          networkConnectivityProvider.select((s) => s.snapshot.wirelessEnabled),
        );
        final wifi = ref.watch(services.connectedWifi);
        return fit(
          icon: on ? BarIcons.wifi : BarIcons.wifiSlash,
          on: on,
          title: 'Wi-Fi',
          detail: !on
              ? context.tr('Off')
              : (wifi?.ssid ?? context.tr('Not Connected')),
          onToggle: () => ref
              .read(networkConnectivityProvider.notifier)
              .setWirelessEnabled(!on),
          onOpen: () => pushShellSubpageFromTile(context, 'wifi'),
        );

      case 'bluetooth':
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
        final on = bt.available && bt.powered;
        return fit(
          icon: BarIcons.bluetooth,
          on: on,
          title: context.tr('Bluetooth'),
          detail: !bt.available
              ? context.tr('Unavailable')
              : !on
              ? context.tr('Off')
              : bt.connected.isEmpty
              ? context.tr('On')
              : bt.connected,
          onToggle: bt.available
              ? () => ref.read(bluetoothProvider.notifier).togglePower()
              : null,
          onOpen: () => pushShellSubpageFromTile(context, 'bluetooth'),
        );

      case 'media':
        return CcMediaTile(
          services: services,
          onOpen: () => pushShellSubpageFromTile(
            context,
            'media',
            cornerRadius: 26,
          ),
        );

      case 'focus':
        final focus = ref.watch(
          desktopNotificationsProvider.select((s) => s.doNotDisturb),
        );
        return ListenableBuilder(
          listenable: focusTimer,
          builder: (ctx, _) => fit(
            icon: BarIcons.moonFill,
            on: focus,
            colour: macPurple,
            title: context.tr('Focus'),
            detail: !focus
                ? context.tr('Off')
                : (focusTimer.active
                      ? focusTimer.formattedRemaining()
                      : context.tr('On')),
            onToggle: () {
              if (focus) focusTimer.cancel();
              ref
                  .read(desktopNotificationsProvider.notifier)
                  .toggleDoNotDisturb();
            },
            onOpen: () => pushShellSubpageFromTile(ctx, 'focus'),
          ),
        );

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
            onToggle: NightLight.toggle,
          ),
        );

      case 'screenshot':
        return fit(
          icon: BarIcons.camera,
          on: false,
          stateless: true,
          onToggle: () => _closeAndRun(
            () => ref.read(systemActionsServiceProvider).takeScreenshot(),
          ),
        );

      case 'power':
        final power = ref.watch(
          desktopPowerModesProvider.select(
            (p) => (available: p.systemAvailable, profile: p.systemProfile),
          ),
        );
        final saving = power.profile == PowerProfile.powerSave;
        final fast = power.profile == PowerProfile.performance;
        return fit(
          icon: fast ? BarIcons.boltFill : BarIcons.bolt,
          on: power.available && (saving || fast),
          colour: saving ? macYellow : macBlue,
          onToggle: power.available
              ? () => ref
                    .read(desktopPowerModesProvider.notifier)
                    .selectSystemProfile(PowerProfile.next(power.profile))
              : null,
        );

      case 'recording':
        final rec = ref.watch(
          screenRecordingProvider.select(
            (s) => (recording: s.recording, available: s.available),
          ),
        );
        return fit(
          icon: BarIcons.circleFill,
          on: rec.recording,
          colour: macRed,
          title: context.tr('Screen Recording'),
          detail: !rec.available
              ? context.tr('Unavailable')
              : context.tr(rec.recording ? 'On' : 'Off'),
          onToggle: rec.available
              ? () => _closeAndRun(
                  () => ref.read(screenRecordingProvider.notifier).toggle(),
                )
              : null,
        );

      case 'display':
        final level = output == null
            ? null
            : ref.watch(
                displayBrightnessProvider.select(
                  (s) => s.levels[output.monitorId],
                ),
              );
        final brightness = ref.read(displayBrightnessProvider.notifier);
        return CcSliderTile(
          label: context.tr('Display'),
          reading: level == null ? null : '${(level * 100).round()}%',
          alwaysShowReading: alwaysReading,
          onlyWhileDragging: onlyWhileDragging,
          value: level ?? 0,
          enabled: output != null && level != null,
          leading: BarIcons.sunMax,
          trailing: BarIcons.sunMaxFill,
          onOpen: () => pushShellSubpageFromTile(
            context,
            'display',
            cornerRadius: CcTileMetrics.sliderRadius,
          ),
          onChanged: (v) {
            if (output != null) brightness.setLevel(output, v);
          },
          onChangeEnd: (v) {
            if (output != null) brightness.commitLevel(output, v);
          },
        );

      case 'sound':
        final volume = ref.watch(services.volume);
        final audible = ref.watch(services.volumeAvailable);
        final headphones = ref.watch(
          audioDevicesProvider.select((s) {
            final active = s.activeDevice;
            return active != null &&
                outputDeviceIcon(active) == BarIcons.headphones;
          }),
        );
        final style = KitStyle.of(context);
        final whiteDisc = headphones && cb.floatingGlass;
        return CcSliderTile(
          label: context.tr('Sound'),
          reading: audible ? '${(volume * 100).round()}%' : null,
          alwaysShowReading: alwaysReading,
          onlyWhileDragging: onlyWhileDragging,
          value: volume,
          enabled: audible,
          leading: volume <= 0.001
              ? BarIcons.speakerSlashFill
              : (headphones ? BarIcons.headphones : BarIcons.speaker1Fill),
          trailingWidget: Pressable(
            onTap: () => pushShellSubpageFromTile(
              context,
              'sound',
              cornerRadius: CcTileMetrics.sliderRadius,
            ),
            focusable: false,
            scale: Pressable.small,
            wash: true,
            darken: true,
            shape: style.disc(26),
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                borderRadius: style.disc(26),
                color: whiteDisc
                    ? const Color(0xffffffff)
                    : context.shellTheme.colors.textPrimary.withValues(
                        alpha: 0.14,
                      ),
              ),
              child: BarGlyph(
                BarIcons.speaker3Fill,
                size: 13.5,
                color: whiteDisc
                    ? style.accent(context.shellTheme)
                    : context.shellTheme.colors.textPrimary,
              ),
            ),
          ),
          onOpen: () => pushShellSubpageFromTile(
            context,
            'sound',
            cornerRadius: CcTileMetrics.sliderRadius,
          ),
          onChangeStart: services.beginVolumeInteraction,
          onChanged: services.setVolume,
          onChangeEnd: services.commitVolume,
        );

      case 'battery':
        final battery = ref.watch(services.battery);
        final plugged =
            battery.charging ||
            ref.watch(
              upowerProvider.select((s) => s.snapshot?.onBattery == false),
            );
        return fit(
          icon: plugged ? BarIcons.boltFill : BarIcons.batteryFull,
          on: plugged,
          colour: macGreen,
          title: context.tr('Battery'),
          detail: plugged
              ? '${battery.capacity ?? 0}%, ${context.tr('Charging')}'
              : '${battery.capacity ?? 0}%',
          onToggle: () => pushShellSubpageFromTile(context, 'battery'),
          onOpen: () => pushShellSubpageFromTile(context, 'battery'),
        );

      case 'timer':
        return TimerWatch(
          builder: (ctx, now) => fit(
            icon: BarIcons.timer,
            on: islandTimer.active,
            colour: macOrange,
            title: context.tr('Timer'),
            detail: islandTimer.active
                ? clockSpan(islandTimer.remaining(now))
                : context.tr('Off'),
            ticking: islandTimer.active,
            onToggle: () => islandTimer.active
                ? islandTimer.cancel()
                : islandTimer.start(const Duration(minutes: 5), now),
            onOpen: () => pushShellSubpageFromTile(ctx, 'timer'),
          ),
        );

      case 'lock':
        return fit(
          icon: BarIcons.lockFill,
          on: false,
          stateless: true,
          onToggle: () => _closeAndRun(
            () => ref
                .read(sessionPowerProvider.notifier)
                .request(SessionPowerAction.lock),
          ),
        );

      case 'desktop':
        final active = ref.watch(services.desktopVisible);
        if (isSquare) {
          return CcLargeActionTile(
            icon: BarIcons.desktopcomputer,
            label: label,
            on: active,
            onTap: () => _closeAndRun(services.toggleDesktop),
          );
        }
        return fit(
          icon: BarIcons.desktopcomputer,
          on: active,
          onToggle: () => _closeAndRun(services.toggleDesktop),
        );

      case 'session':
        return const CcPowerRow();

      case 'tray':
        if (settings == null || trayFolded.isEmpty) {
          return const SizedBox.shrink();
        }
        return CcTrayShelf(
          services: services,
          settings: settings,
          itemIds: trayFolded,
        );

      case 'search':
        return fit(
          icon: BarIcons.search,
          on: false,
          stateless: true,
          onToggle: () => _closeAndRun(
            () => KitRequests.triggerSearch(
              fallback: services.toggleLauncher,
              monitorId: output?.monitorId,
            ),
          ),
        );

      case 'settings':
        return fit(
          icon: BarIcons.gear,
          on: false,
          stateless: true,
          onToggle: () => _closeAndRun(
            () => unawaited(
              shellActions.dispatch(
                const ShellActionEnvelope(
                  id: 'dialog.open',
                  params: <String, Object?>{'kind': 'settings'},
                ),
              ),
            ),
          ),
        );

      case 'caffeine':
        final caf = ref.watch(caffeineProvider);
        return fit(
          icon: BarIcons.boltFill,
          on: caf.active,
          colour: macOrange,
          title: context.tr('Caffeine'),
          detail: caf.active
              ? (caf.isTimed
                    ? caf.formattedRemaining
                    : context.tr('Keep Awake'))
              : context.tr('Off'),
          ticking: caf.isTimed,
          onToggle: caf.busy
              ? null
              : () => unawaited(ref.read(caffeineProvider.notifier).toggle()),
          onOpen: () => pushShellSubpageFromTile(context, 'caffeine'),
        );

      case 'powermode':
        final power = ref.watch(desktopPowerModesProvider);
        final profile = power.systemProfile;
        final detail = !power.systemAvailable
            ? context.tr('Unavailable')
            : switch (profile) {
                PowerProfile.powerSave => context.tr('Low Power'),
                PowerProfile.performance => context.tr('Performance'),
                _ => context.tr('Balanced'),
              };
        return fit(
          icon: profile == PowerProfile.performance
              ? BarIcons.boltFill
              : BarIcons.bolt,
          on: power.systemAvailable && profile != PowerProfile.balanced,
          colour: profile == PowerProfile.powerSave ? macGreen : macOrange,
          title: context.tr('Power Profile'),
          detail: detail,
          onToggle: power.systemAvailable
              ? () => unawaited(
                  ref
                      .read(desktopPowerModesProvider.notifier)
                      .selectSystemProfile(PowerProfile.next(profile)),
                )
              : null,
          onOpen: () => pushShellSubpageFromTile(context, 'powermode'),
        );

      case 'colorpicker':
        return fit(
          icon: BarIcons.paintbrushFill,
          on: false,
          stateless: true,
          onToggle: () => _closeAndRun(() => unawaited(ScreenTools.pickColor())),
        );

      case 'clipboard':
        final count = ref.watch(
          barClipboardProvider.select((s) => s.entries.length),
        );
        return fit(
          icon: BarIcons.clipboard,
          on: false,
          title: context.tr('Clipboard'),
          detail: count > 0 ? '$count' : context.tr('Empty'),
          onToggle: () => pushShellSubpageFromTile(context, 'clipboard'),
          onOpen: () => pushShellSubpageFromTile(context, 'clipboard'),
        );

      case 'wallpaper':
        return fit(
          icon: BarIcons.rectangleStack,
          on: false,
          stateless: true,
          onToggle: () => _closeAndRun(
            () => unawaited(
              ref.read(denialBridgeProvider).openWallpaperSelector(),
            ),
          ),
        );

      case 'rotateLock':
        final rot = ref.watch(rotationLockProvider);
        return fit(
          icon: BarIcons.lockFill,
          on: rot.locked,
          onToggle: rot.supported && !rot.busy
              ? () =>
                    unawaited(ref.read(rotationLockProvider.notifier).toggle())
              : null,
        );

      case 'input':
        final input = ref.watch(inputDeviceCapabilitiesProvider);
        final caps = input.capabilities;
        final detail = !caps.hasTouchpad
            ? context.tr('Unavailable')
            : '${caps.tapToClickEnabled ? context.tr('Tap') : context.tr('Click')} / ${caps.naturalScrollEnabled ? context.tr('Natural') : context.tr('Standard')}';
        return fit(
          icon: BarIcons.sliderHorizontal3,
          on:
              caps.hasTouchpad &&
              (caps.tapToClickEnabled || caps.naturalScrollEnabled),
          title: context.tr('Touchpad'),
          detail: detail,
          onToggle: caps.hasTouchpad && !input.busy
              ? () => ref
                    .read(inputDeviceCapabilitiesProvider.notifier)
                    .setTapToClick(!caps.tapToClickEnabled)
              : null,
          onOpen: () => pushShellSubpageFromTile(context, 'input'),
        );

      case 'shortcuts':
        return fit(
          icon: BarIcons.capslock,
          on: false,
          title: context.tr('Shortcuts'),
          detail: context.tr('Cheat Sheet'),
          onToggle: () => pushShellSubpageFromTile(context, 'shortcuts'),
          onOpen: () => pushShellSubpageFromTile(context, 'shortcuts'),
        );

      case 'vitals':
        final cpu = ref.watch(services.cpu).current;
        return fit(
          icon: BarIcons.cpu,
          on: (cpu ?? 0) > 0.8,
          colour: (cpu ?? 0) > 0.8 ? macRed : macBlue,
          title: context.tr('System Vitals'),
          detail: cpu == null
              ? context.tr('Monitor')
              : 'CPU ${(cpu * 100).round()}%',
          onToggle: () => pushShellSubpageFromTile(context, 'vitals'),
          onOpen: () => pushShellSubpageFromTile(context, 'vitals'),
        );
    }

    if (kitTileBuilders.contains(tileId)) {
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
                tileId,
                KitTileBuildContext(
                  id: tileId,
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
    return const SizedBox.shrink();
  }
}
