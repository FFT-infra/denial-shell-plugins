import 'dart:async';

import 'package:denial_flutter_sdk/models.dart' show DisplayOutput;
import 'package:denial_flutter_sdk/panels.dart' show PanelEdge;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show
        BluetoothDeviceInfo,
        BluetoothPairingRequest,
        NetworkConnectivityStatus,
        WifiNetwork;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show KitModPanelScope;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_glyphs.dart';
import 'package:denial_design/kit_icons.dart';
import '../bar_panel.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart' show BarMetric;
import '../bar_tokens.dart';
import 'package:denial_design/kit_typography.dart';
import '../l10n.dart';
import '../shell_power_profiles.dart';
import 'package:denial_services/signal.dart';
import 'package:denial_services/system_launchers.dart' show launchExternalUri;
import 'package:denial_services/wifi_hotspot_probe.dart';
import '../surface/display_brightness_helper.dart';
import 'caffeine_popover.dart';
import 'dialogs.dart';
import 'extra_popovers.dart';
import 'night_light_popover_section.dart';

export 'package:denial_services/audio_level_provider.dart'
    show audioLevelStateProvider;
import 'sound_app_mixer_section.dart';
import 'sound_input_section.dart';
import 'package:denial_design/mac_kit.dart';
import 'utility_widgets.dart';
import 'vitals_widgets.dart';
import 'vpn_popover_section.dart';

export 'sound_app_mixer_section.dart' show outputDeviceIcon, outputDeviceLabel;
export 'tray_flyout.dart' show TrayPopover, TrayStatusItemBuilder;

const double popoverWidth = 300;

class _Popover extends StatelessWidget {
  const _Popover({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final style = KitStyle.of(context);
    final density = style.density.clamp(0.75, 1.35);
    final padX = (style.chrome.popoverPadding ?? 10.0) * density;
    final padTop = (style.chrome.popoverPadding != null ? 12.0 : 10.0) * density;
    final padBottom = (style.chrome.popoverPadding != null ? 10.0 : 8.0) * density;
    return Padding(
      padding: EdgeInsets.fromLTRB(padX, padTop, padX, padBottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class _Scroll extends StatelessWidget {
  const _Scroll({required this.children, this.maxHeight = 260});

  final List<Widget> children;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Text(
        text,
        style: BarType.menuRow.copyWith(
          color: context.shellTheme.colors.textTertiary,
        ),
      ),
    );
  }
}

/// Wi-Fi: the switch, the networks this machine knows, the rest folded behind
/// "Other Networks", and the door to settings.
class WifiPopover extends ConsumerStatefulWidget {
  const WifiPopover({
    required this.onJoin,
    required this.onSettings,
    this.onBack,
    this.showHeader = true,
    this.showNetworks = true,
    this.showFooter = true,
    this.embedded = false,
    super.key,
  });

  final ValueChanged<WifiNetwork> onJoin;
  final VoidCallback onSettings;
  final VoidCallback? onBack;
  final bool showHeader;
  final bool showNetworks;
  final bool showFooter;
  final bool embedded;

  @override
  ConsumerState<WifiPopover> createState() => _WifiPopoverState();
}

class _WifiPopoverState extends ConsumerState<WifiPopover> {
  bool _others = false;
  Timer? _scanDelay;
  bool _wasScanning = false;
  String? _lastConnectedSsid;

  static String? _connectedSsidOf(dynamic snapshot) {
    for (final WifiNetwork network in snapshot.networks as List<WifiNetwork>) {
      if (network.connected && network.ssid.isNotEmpty) return network.ssid;
    }
    return null;
  }

  void _onHotspotChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    if (!widget.showNetworks) return;
    wifiHotspotStore.addListener(_onHotspotChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final connected = _connectedSsidOf(
        ref.read(networkConnectivityProvider).snapshot,
      );
      _lastConnectedSsid = connected;
      unawaited(wifiHotspotStore.refresh(connectedSsid: connected));
    });
    // Wait until the popover open spring/fade settles before triggering a
    // NetworkManager scan so the panel never hitches mid-entry.
    _scanDelay = Timer(const Duration(milliseconds: 260), () {
      if (!mounted) return;
      ref.read(networkConnectivityProvider.notifier).scan();
    });
  }

  @override
  void dispose() {
    if (widget.showNetworks) {
      wifiHotspotStore.removeListener(_onHotspotChanged);
    }
    _scanDelay?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final state = ref.watch(networkConnectivityProvider);
    final controller = ref.read(networkConnectivityProvider.notifier);
    final showDetails =
        ref.watch(barSettingsProvider).value?.popoverNetworkDetails ?? false;
    final connectedSsid = _connectedSsidOf(state.snapshot);
    final scanCompleted = _wasScanning && !state.scanning;
    final connectionChanged = connectedSsid != _lastConnectedSsid;
    _wasScanning = state.scanning;
    _lastConnectedSsid = connectedSsid;
    if (scanCompleted || connectionChanged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(wifiHotspotStore.refresh(connectedSsid: connectedSsid));
      });
    }
    final on = state.snapshot.wirelessEnabled;
    final signInUri =
        state.snapshot.status == NetworkConnectivityStatus.captivePortal
        ? state.snapshot.signInUri?.trim()
        : null;
    final hasCaptivePortal = signInUri != null && signInUri.isNotEmpty;
    final networks = state.snapshot.networks
        .where((network) => network.ssid.isNotEmpty)
        .toList();
    bool isKnown(WifiNetwork network) =>
        network.connected || (network.saved && network.available);
    bool isHotspot(WifiNetwork network) =>
        (network.connected || network.available) &&
        wifiHotspotStore.isHotspot(network.ssid);
    final hotspots = networks.where(isHotspot).toList()
      ..sort((a, b) {
        if (a.connected != b.connected) return a.connected ? -1 : 1;
        if (a.saved != b.saved) return a.saved ? -1 : 1;
        return b.strength.compareTo(a.strength);
      });
    final known = networks
        .where((network) => isKnown(network) && !isHotspot(network))
        .toList();
    final others = networks
        .where(
          (network) =>
              !isKnown(network) && !isHotspot(network) && network.available,
        )
        .toList();

    Widget row(WifiNetwork network, {bool hotspot = false}) {
      final busy = state.busyNetworks.contains(network.identity);
      final band = network.frequency >= 5925
          ? '6 GHz'
          : network.frequency >= 4900
          ? '5 GHz'
          : network.frequency > 0
          ? '2.4 GHz'
          : '';
      final meta = <String>[
        if (network.connected) context.tr('Connected'),
        if (network.strength > 0) '${network.strength}%',
        if (band.isNotEmpty) band,
      ].join(', ');
      final row = MacRow(
        leading: MacDisc(
          icon: BarIcons.wifi,
          on: network.connected,
          size: 30,
          onGlassCard: KitModPanelScope.of(context).floatingGlass,
          glyphBuilder: (color) => hotspot
              ? PersonalHotspotGlyph(size: 13, color: color)
              : WifiGlyph(
                  size: 13,
                  color: color,
                  strength: wifiSignalArcs(network.strength),
                ),
        ),
        title: network.ssid,
        detail: busy
            ? context.tr('Connecting…')
            : (showDetails && meta.isNotEmpty ? meta : null),
        trailing: network.security.requiresPassword
            ? BarGlyph(
                BarIcons.lockFill,
                size: 13,
                color: theme.colors.textSecondary,
              )
            : null,
        onTap: busy
            ? null
            : () {
                if (network.connected) {
                  controller.disconnect(network);
                } else if (network.saved ||
                    !network.security.requiresPassword) {
                  controller.connect(network);
                } else {
                  widget.onJoin(network);
                }
              },
      );
      // Long-press (touch) or right-click (pointer) opens the network profile
      // sheet for Forget / password edits and Personal Hotspot toggling.
      return GestureDetector(
        onLongPress: busy ? null : () => widget.onJoin(network),
        onSecondaryTap: busy ? null : () => widget.onJoin(network),
        child: row,
      );
    }

    // Keep a fixed 22x22 trailing slot on the first visible section so toggling
    // `scanning` never changes the section height or jolts AnimatedSize.
    final Widget spinnerSlot = SizedBox(
      width: 22,
      height: 22,
      child: state.scanning
          ? const Center(
              child: SizedBox(width: 12, height: 12, child: _Spinner()),
            )
          : null,
    );

    final children = <Widget>[
      if (widget.showHeader)
        MacHeader(
          title: 'Wi-Fi',
          onBack: widget.onBack,
          trailing: MacSwitch(
            value: on,
            busy: state.radioChanging,
            onChanged: controller.setWirelessEnabled,
          ),
        ),
      if (widget.showNetworks)
        Reveal(
          open: on,
          child: AnimatedSize(
            duration: KitMotion.duration(context, KitMotion.reveal),
            curve: KitMotion.outCubic,
            alignment: Alignment.topCenter,
            clipBehavior: Clip.none,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const MacDivider(),
                if (hasCaptivePortal) ...<Widget>[
                  MacRow(
                    leading: MacDisc(
                      icon: BarIcons.globe,
                      on: true,
                      colour: theme.kitAccent,
                      onGlassCard: KitModPanelScope.of(context).floatingGlass,
                    ),
                    title: context.tr('Sign In to Network'),
                    detail: context.tr('Captive portal requires sign-in'),
                    trailing: BarGlyph(
                      BarIcons.chevronRight,
                      size: 12,
                      color: theme.colors.textSecondary,
                    ),
                    onTap: () => unawaited(launchExternalUri(signInUri)),
                  ),
                  const MacDivider(),
                ],
                if (hotspots.isNotEmpty) ...<Widget>[
                  MacSection(
                    context.tr('Personal Hotspot'),
                    trailing: spinnerSlot,
                  ),
                  for (final network in hotspots) row(network, hotspot: true),
                  const MacDivider(),
                ],
                MacSection(
                  context.tr(known.isEmpty ? 'Networks' : 'Known Networks'),
                  trailing: hotspots.isEmpty ? spinnerSlot : null,
                ),
                if (known.isNotEmpty) ...<Widget>[
                  for (final network in known)
                    if (network.connected)
                      _WifiConnectedHeroCard(
                        network: network,
                        busy: state.busyNetworks.contains(network.identity),
                        showDetails: showDetails,
                        onDisconnect: () => controller.disconnect(network),
                        onDetails: () => widget.onJoin(network),
                      )
                    else
                      row(network),
                  const MacDivider(),
                ],
                MacRow(
                  title: context.tr('Other Networks'),
                  height: 32,
                  onTap: () => setState(() => _others = !_others),
                  trailing: AnimatedRotation(
                    duration: KitMotion.duration(
                      context,
                      KitMotion.enterLarge,
                    ),
                    curve: KitMotion.outCubic,
                    turns: _others ? 0.25 : 0,
                    child: BarGlyph(
                      BarIcons.chevronRight,
                      size: 12,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
                Reveal(
                  open: _others,
                  child: others.isEmpty
                      ? _Note(
                          context.tr(
                            state.scanning
                                ? 'Looking for networks…'
                                : 'No other networks',
                          ),
                        )
                      : _Scroll(
                          maxHeight: 228,
                          children: <Widget>[
                            for (final network in others) row(network),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      if (widget.showNetworks) const VpnQuickSection(),
      if (widget.showFooter) ...<Widget>[
        const MacDivider(),
        MacRow(
          title: context.tr('Wi-Fi Settings…'),
          height: 32,
          onTap: widget.onSettings,
        ),
      ],
    ];
    if (widget.embedded) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    return SingleChildScrollView(child: _Popover(children: children));
  }
}

class _WifiConnectedHeroCard extends StatefulWidget {
  const _WifiConnectedHeroCard({
    required this.network,
    required this.busy,
    required this.showDetails,
    required this.onDisconnect,
    required this.onDetails,
  });

  final WifiNetwork network;
  final bool busy;
  final bool showDetails;
  final VoidCallback onDisconnect;
  final VoidCallback onDetails;

  @override
  State<_WifiConnectedHeroCard> createState() => _WifiConnectedHeroCardState();
}

class _WifiConnectedHeroCardState extends State<_WifiConnectedHeroCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final onCcGlass = KitModPanelScope.of(context).floatingGlass;
    final band = widget.network.frequency >= 5925
        ? '6 GHz'
        : widget.network.frequency >= 4900
        ? '5 GHz'
        : widget.network.frequency > 0
        ? '2.4 GHz'
        : '';
    final detailParts = <String>[
      context.tr('Connected'),
      if (widget.network.strength > 0) '${widget.network.strength}%',
      if (band.isNotEmpty) band,
    ];
    final pillFill = onCcGlass
        ? const Color(0xffffffff).withValues(alpha: _hovered ? 0.28 : 0.18)
        : theme.colors.textPrimary.withValues(
            alpha: _hovered ? (dark ? 0.16 : 0.08) : (dark ? 0.10 : 0.04),
          );

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onLongPress: widget.busy ? null : widget.onDetails,
        onSecondaryTap: widget.busy ? null : widget.onDetails,
        child: Pressable(
          onTap: widget.busy ? null : widget.onDisconnect,
          scale: Pressable.small,
          wash: false,
          shape: BorderRadius.circular(style.corner(14)),
          child: AnimatedContainer(
            duration: KitMotion.duration(context, KitMotion.wash),
            margin: const EdgeInsets.symmetric(vertical: 2),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: pillFill,
              borderRadius: BorderRadius.circular(style.corner(14)),
            ),
            child: Row(
              children: <Widget>[
                MacDisc(
                  icon: BarIcons.wifi,
                  on: true,
                  size: 32,
                  onGlassCard: onCcGlass,
                  glyphBuilder: (color) => WifiGlyph(
                    size: 14,
                    color: color,
                    strength: wifiSignalArcs(widget.network.strength),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        widget.network.ssid,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.title.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: theme.colors.textPrimary,
                        ),
                      ),
                      if (widget.busy || widget.showDetails) ...<Widget>[
                        const SizedBox(height: 1),
                        Text(
                          widget.busy
                              ? context.tr('Connecting…')
                              : detailParts.join(', '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BarType.caption.copyWith(
                            fontSize: 11,
                            color: theme.colors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (widget.network.security.requiresPassword) ...<Widget>[
                  const SizedBox(width: 8),
                  BarGlyph(
                    BarIcons.lockFill,
                    size: 14,
                    color: theme.colors.textPrimary.withValues(alpha: 0.92),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

IconData _bluetoothIcon(BluetoothDeviceInfo device) {
  final icon = device.icon.toLowerCase();
  if (icon.contains('head') || icon.contains('audio')) {
    return BarIcons.headphones;
  }
  if (icon.contains('keyboard')) return Icons.keyboard_rounded;
  if (icon.contains('mouse')) return Icons.mouse_rounded;
  if (icon.contains('gaming') || icon.contains('joypad')) {
    return Icons.sports_esports_rounded;
  }
  if (icon.contains('computer')) return BarIcons.desktopcomputer;
  return BarIcons.bluetooth;
}

class BluetoothPopover extends ConsumerStatefulWidget {
  const BluetoothPopover({
    required this.onSettings,
    this.onBack,
    this.showHeader = true,
    this.showDevices = true,
    this.showFooter = true,
    this.embedded = false,
    super.key,
  });

  final VoidCallback onSettings;
  final VoidCallback? onBack;
  final bool showHeader;
  final bool showDevices;
  final bool showFooter;
  final bool embedded;

  @override
  ConsumerState<BluetoothPopover> createState() => _BluetoothPopoverState();
}

class _BluetoothPopoverState extends ConsumerState<BluetoothPopover> {
  /// The scan runs while the popover is up and is stopped on the way out:
  /// BlueZ keeps the radio advertising for its full window otherwise, and a
  /// scan left running is how a battery dies.
  ///
  /// The controller is captured eagerly in `initState` so `dispose()` never
  /// evaluates `ref.read(...)` lazily during unmount (even when closed < 260 ms).
  late final BluetoothController _bluetooth;
  bool _startedScan = false;
  Timer? _scanDelay;

  @override
  void initState() {
    super.initState();
    _bluetooth = ref.read(bluetoothProvider.notifier);
    if (!widget.showDevices) return;
    final state = ref.read(bluetoothProvider);
    if (state.available && state.powered) {
      _startedScan = true;
      // Start scanning after the open animation settles so BlueZ discovery
      // updates never cause a mid-entry layout hitch.
      _scanDelay = Timer(const Duration(milliseconds: 260), () {
        if (!mounted) return;
        _bluetooth.scan();
      });
    }
  }

  @override
  void dispose() {
    _scanDelay?.cancel();
    if (_startedScan) _bluetooth.stopScan();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(bluetoothProvider);
    final controller = ref.read(bluetoothProvider.notifier);
    final on = state.available && state.powered;
    final known =
        state.devices
            .where((device) => device.name.isNotEmpty && device.paired)
            .toList()
          ..sort((a, b) {
            if (a.connected != b.connected) return a.connected ? -1 : 1;
            return a.name.toLowerCase().compareTo(b.name.toLowerCase());
          });
    // What the scan turned up that is not paired yet. A blocked device stays
    // out of the list; it is one the user asked the system to ignore.
    final found =
        state.devices
            .where(
              (device) =>
                  device.name.isNotEmpty &&
                  !device.paired &&
                  !device.blocked &&
                  device.connected == false,
            )
            .toList()
          ..sort((a, b) {
            final left = a.signalStrength ?? -127;
            final right = b.signalStrength ?? -127;
            return right.compareTo(left);
          });
    final upowerBatteries = ref.watch(
      upowerProvider.select((s) => s.snapshot?.batteries ?? const []),
    );
    int? peripheralBattery(String deviceName) {
      final needle = deviceName.trim().toLowerCase();
      if (needle.isEmpty) return null;
      for (final b in upowerBatteries) {
        final hay = b.displayName.toLowerCase();
        if (hay.isNotEmpty &&
            (hay.contains(needle) || needle.contains(hay)) &&
            b.percentage != null) {
          return b.percentage!.round();
        }
      }
      return null;
    }

    final showDetails =
        ref.watch(barSettingsProvider).value?.popoverNetworkDetails ?? false;
    final theme = context.shellTheme;

    Widget row(BluetoothDeviceInfo device, {required bool paired}) {
      final busy = state.busyDevices.contains(device.objectPath);
      final bat = device.connected ? peripheralBattery(device.name) : null;
      final batIcon = bat == null
          ? null
          : (bat >= 80
                ? BarIcons.batteryFull
                : (bat >= 30 ? BarIcons.battery75 : BarIcons.batteryEmpty));
      final row = MacRow(
        leading: MacDisc(
          icon: _bluetoothIcon(device),
          on: device.connected,
          size: 30,
          onGlassCard: KitModPanelScope.of(context).floatingGlass,
        ),
        title: device.name,
        detail: busy
            ? context.tr(paired ? 'Connecting…' : 'Pairing…')
            : (showDetails && device.connected
                  ? context.tr('Connected')
                  : null),
        trailing: bat != null && batIcon != null
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    '$bat%',
                    style: BarType.caption.copyWith(
                      color: theme.colors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  BarGlyph(
                    batIcon,
                    size: 16,
                    color: theme.colors.textSecondary,
                  ),
                ],
              )
            : null,
        // Both kinds connect on a tap; an unpaired one is paired and trusted
        // first by the same call.
        onTap: busy ? null : () => controller.toggleConnection(device),
      );
      // A paired device can be forgotten where it is listed: hold it on a
      // touch screen, right-click it with a pointer. A device that is only
      // nearby cannot.
      if (!paired) return row;
      return GestureDetector(
        onLongPress: busy ? null : () => _forgetDevice(context, ref, device),
        onSecondaryTap: busy ? null : () => _forgetDevice(context, ref, device),
        child: row,
      );
    }

    final children = <Widget>[
      if (widget.showHeader)
        MacHeader(
          title: context.tr('Bluetooth'),
          onBack: widget.onBack,
          trailing: MacSwitch(
            value: on,
            busy: state.powerChanging,
            onChanged: state.available ? (_) => controller.togglePower() : null,
          ),
        ),
      if (widget.showDevices) ...<Widget>[
        Reveal(
          open: on,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const MacDivider(),
              MacSection(context.tr(known.isEmpty ? 'Devices' : 'My Devices')),
              if (known.isEmpty)
                _Note(context.tr('No paired devices'))
              else
                _Scroll(
                  maxHeight: 168,
                  children: <Widget>[
                    for (final device in known) row(device, paired: true),
                  ],
                ),
              const MacDivider(),
              MacRow(
                title: context.tr(
                  state.scanning ? 'Scanning…' : 'Nearby Devices',
                ),
                height: 32,
                trailing: state.scanning
                    ? const SizedBox(width: 13, height: 13, child: _Spinner())
                    : BarGlyph(
                        BarIcons.arrowClockwise,
                        size: 12,
                        color: context.shellTheme.colors.textSecondary,
                      ),
                onTap: state.scanning ? null : controller.scan,
              ),
              Reveal(
                open: found.isNotEmpty || state.scanning || _startedScan,
                child: found.isEmpty
                    ? _Note(context.tr('Looking for devices…'))
                    : _Scroll(
                        maxHeight: 168,
                        children: <Widget>[
                          for (final device in found)
                            row(device, paired: false),
                        ],
                      ),
              ),
            ],
          ),
        ),
        if (on && state.pairingRequest != null)
          _PairingPrompt(
            request: state.pairingRequest!,
            onRespond: controller.respondToPairing,
          ),
      ],
      if (widget.showFooter) ...<Widget>[
        const MacDivider(),
        MacRow(
          title: context.tr('Bluetooth Settings…'),
          height: 32,
          onTap: widget.onSettings,
        ),
      ],
    ];
    if (widget.embedded) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    return SingleChildScrollView(child: _Popover(children: children));
  }
}

/// BlueZ's question, asked in place: a confirmation or authorization needs a
/// yes; a passkey may want the number checked, or typed when this side is the
/// keyboard.
class _PairingPrompt extends StatefulWidget {
  const _PairingPrompt({required this.request, required this.onRespond});

  final BluetoothPairingRequest request;
  final void Function({required bool accepted, String? response}) onRespond;

  @override
  State<_PairingPrompt> createState() => _PairingPromptState();
}

class _PairingPromptState extends State<_PairingPrompt> {
  final TextEditingController _typed = TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _typed.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _accept() {
    final text = _typed.text.trim();
    widget.onRespond(accepted: true, response: text.isEmpty ? null : text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final request = widget.request;
    final wantsText = request.kind.needsTextInput;
    final showsNumber =
        request.passkey != null || (request.pinCode?.isNotEmpty ?? false);
    final number = request.pinCode?.isNotEmpty ?? false
        ? request.pinCode!
        : request.passkey?.toString().padLeft(6, '0');
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            context.tr('Pair with “{}”?', request.deviceName),
            style: BarType.title.copyWith(color: theme.colors.textPrimary),
          ),
          if (showsNumber && number != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                context.tr(
                  'Check that the device shows this number: {}',
                  number,
                ),
                style: BarType.caption.copyWith(
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
          if (showsNumber && number != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                number,
                style: BarType.display.copyWith(
                  fontSize: 26,
                  letterSpacing: 6,
                  color: theme.colors.textPrimary,
                ),
              ),
            ),
          if (wantsText)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: KitTextField(
                controller: _typed,
                focusNode: _focus,
                height: 34,
                keyboardType: TextInputType.number,
                hintText: context.tr('Code from the device'),
                onSubmitted: (_) => _accept(),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                DialogButton(
                  label: context.tr('Cancel'),
                  onTap: () => widget.onRespond(accepted: false),
                ),
                const SizedBox(width: 8),
                DialogButton(
                  label: context.tr(wantsText ? 'OK' : 'Pair'),
                  primary: true,
                  onTap: _accept,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks before forgetting a device, the way the reference does: the title
/// names it, the body says what it costs, and Forget is the second button.
void _forgetDevice(
  BuildContext context,
  WidgetRef ref,
  BluetoothDeviceInfo device,
) {
  final controller = ref.read(bluetoothProvider.notifier);
  showKitDialog(
    ref: ref,
    width: 320,
    builder: (context, close) {
      final theme = context.shellTheme;
      final accent = KitStyle.of(context).accent(theme);
      return ConfirmDialog(
        mark: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: accent.withValues(alpha: 0.14),
          ),
          child: Center(
            child: BarGlyph(BarIcons.bluetooth, size: 24, color: accent),
          ),
        ),
        title: context.tr('Forget “{}”?', device.name),
        detail: context.tr('The device will need to be paired again to be used.'),
        action: context.tr('Forget Device'),
        onClose: close,
        onConfirm: () => controller.remove(device),
      );
    },
  );
}

/// A small ring that turns while a scan runs. Its period follows the shell's
/// speed like every other loop.
class _Spinner extends StatefulWidget {
  const _Spinner();

  @override
  State<_Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<_Spinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: KitMotion.now.scaled(KitMotion.spin),
  )..repeat();

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return RotationTransition(
      turns: _turn,
      child: CustomPaint(painter: _RingPainter(theme.colors.textSecondary)),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.colour);

  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..color = colour.withValues(alpha: 0.75);
    canvas.drawArc(rect.deflate(1), 0, 4.4, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) => oldDelegate.colour != colour;
}

/// Sound: the output level, output devices, and per-app mute/volume sliders.
class SoundPopover extends ConsumerWidget {
  const SoundPopover({
    required this.services,
    required this.onSettings,
    this.onBack,
    this.showMaster = true,
    this.showOutputs = true,
    this.showStreams = true,
    this.showFooter = true,
    this.embedded = false,
    super.key,
  });

  final ShellServices services;
  final VoidCallback onSettings;
  final VoidCallback? onBack;
  final bool showMaster;
  final bool showOutputs;
  final bool showStreams;
  final bool showFooter;
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref
        .watch(audioDevicesProvider)
        .devices
        .where((device) => device.available || device.active)
        .toList();
    final streams = ref.watch(appAudioProvider).streams;
    final children = <Widget>[
      if (showMaster) ...<Widget>[
        MacHeader(
          title: context.tr('Sound'),
          onBack: onBack,
          trailing: SoundMasterHeaderTrailing(services: services),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: SoundMasterSlider(services: services),
        ),
      ],
      if (showOutputs) ...<Widget>[
        const MacDivider(),
        MacSection(context.tr('Output')),
        if (devices.isEmpty)
          _Note(context.tr('No output devices'))
        else
          _Scroll(
            maxHeight: 200,
            children: <Widget>[
              for (final device in devices)
                MacRow(
                  leading: MacDisc(
                    icon: outputDeviceIcon(device),
                    on: device.active,
                    onGlassCard: KitModPanelScope.of(context).floatingGlass,
                  ),
                  title: outputDeviceLabel(device).isEmpty
                      ? (device.description.isEmpty
                            ? device.name
                            : device.description)
                      : outputDeviceLabel(device),
                  onTap: device.active
                      ? null
                      : () => ref
                            .read(audioDevicesProvider.notifier)
                            .select(device.name),
                ),
            ],
          ),
      ],
      if (showOutputs) const SoundInputSection(),
      if (showStreams && streams.isNotEmpty) ...<Widget>[
        const MacDivider(),
        MacSection(context.tr('Applications')),
        SoundAppMixerSection(
          services: services,
          devices: devices,
          streams: streams,
          maxHeight: 190,
        ),
      ],
      if (showFooter) ...<Widget>[
        const MacDivider(),
        MacRow(
          title: context.tr('Sound Settings…'),
          height: 32,
          onTap: onSettings,
        ),
      ],
    ];
    if (embedded) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    return SingleChildScrollView(child: _Popover(children: children));
  }
}

/// Display detail popover: brightness percentage, per-display sliders when
/// multiple outputs report backlight levels, Night Light, and collapsible
/// Display & Input quick configuration.
class DisplayPopover extends ConsumerStatefulWidget {
  const DisplayPopover({
    required this.output,
    required this.onSettings,
    this.onBack,
    this.showBrightness = true,
    this.showControls = true,
    this.showFooter = true,
    this.embedded = false,
    super.key,
  });

  final DisplayOutput output;
  final VoidCallback onSettings;
  final VoidCallback? onBack;
  final bool showBrightness;
  final bool showControls;
  final bool showFooter;
  final bool embedded;

  @override
  ConsumerState<DisplayPopover> createState() => _DisplayPopoverState();
}

class _DisplayPopoverState extends ConsumerState<DisplayPopover> {
  bool _showDisplayAndInput = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final layout = ref.watch(displayLayoutProvider);
    final outputs = layout?.outputs ?? <DisplayOutput>[widget.output];
    final mainBrightness = watchEffectiveDisplayBrightness(ref, widget.output);
    final mainLevel = mainBrightness.level;
    final hasLightSensor = ref.watch(lightSensorPresentProvider).value ?? false;
    final children = <Widget>[
      if (widget.showBrightness) ...<Widget>[
        MacHeader(
          title: context.tr('Display'),
          onBack: widget.onBack,
          trailing: mainLevel != null
              ? Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text(
                    mainBrightness.isSoftwareDimming
                        ? '${(mainLevel * 100).round()}% (${context.tr('Software')})'
                        : '${(mainLevel * 100).round()}%',
                    style: BarType.caption.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: theme.colors.textSecondary,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                )
              : null,
        ),
        if (outputs.length <= 1)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: MacSlider(
              value: mainLevel ?? 0,
              enabled: mainLevel != null,
              leading: BarIcons.sunMax,
              trailing: BarIcons.sunMaxFill,
              onChanged: mainBrightness.setLevel,
              onChangeEnd: mainBrightness.commitLevel,
            ),
          )
        else ...<Widget>[
          MacSection(context.tr('Displays')),
          for (final item in outputs)
            Builder(
              builder: (context) {
                final itemBrightness = watchEffectiveDisplayBrightness(
                  ref,
                  item,
                );
                final itemLevel = itemBrightness.level;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(6, 2, 4, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              itemBrightness.isSoftwareDimming
                                  ? '${item.name} (${context.tr('Software')})'
                                  : item.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BarType.caption.copyWith(
                                color: theme.colors.textPrimary,
                              ),
                            ),
                          ),
                          if (itemLevel != null)
                            Text(
                              '${(itemLevel * 100).round()}%',
                              style: BarType.caption.copyWith(
                                fontSize: 11,
                                color: theme.colors.textSecondary,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                        ],
                      ),
                      MacSlider(
                        height: 15,
                        value: itemLevel ?? 0,
                        enabled: itemLevel != null,
                        leading: BarIcons.sunMax,
                        trailing: BarIcons.sunMaxFill,
                        onChanged: itemBrightness.setLevel,
                        onChangeEnd: itemBrightness.commitLevel,
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ],
      if (widget.showControls) ...<Widget>[
        const MacDivider(),
        if (hasLightSensor)
          Builder(
            builder: (context) {
              final autoBright = ref.watch(
                shellSettingsProvider.select(
                  (s) => s.display.automaticBrightness,
                ),
              );
              return MacRow(
                leading: MacDisc(
                  icon: BarIcons.sunMaxFill,
                  on: autoBright,
                  colour: theme.kitAccent,
                  onGlassCard: KitModPanelScope.of(context).floatingGlass,
                ),
                title: context.tr('Auto-Brightness'),
                detail: context.tr(autoBright ? 'On' : 'Off'),
                trailing: ExcludeFocus(
                  child: MacSwitch(
                    value: autoBright,
                    onChanged: (next) => ref
                        .read(shellSettingsProvider.notifier)
                        .setAutomaticBrightness(next),
                  ),
                ),
                onTap: () => ref
                    .read(shellSettingsProvider.notifier)
                    .setAutomaticBrightness(!autoBright),
              );
            },
          ),
        Builder(
          builder: (context) {
            final dark = ref.watch(
              shellSettingsProvider.select(kitSystemIsDark),
            );
            return MacRow(
              leading: MacDisc(
                icon: BarIcons.circleHalf,
                on: dark,
                colour: const Color(0xff636366),
                onGlassCard: KitModPanelScope.of(context).floatingGlass,
              ),
              title: context.tr('Dark Mode'),
              detail: context.tr(dark ? 'On' : 'Off'),
              trailing: ExcludeFocus(
                child: MacSwitch(
                  value: dark,
                  onChanged: (next) => setKitSystemDarkMode(ref, next),
                ),
              ),
              onTap: () => setKitSystemDarkMode(ref, !dark),
            );
          },
        ),
        const NightLightDisplaySection(),
        const MacDivider(),
        MacRow(
          title: context.tr('Display & Input'),
          height: 32,
          trailing: BarGlyph(
            _showDisplayAndInput ? BarIcons.chevronUp : BarIcons.chevronDown,
            size: 12,
            color: theme.colors.textSecondary,
          ),
          onTap: () =>
              setState(() => _showDisplayAndInput = !_showDisplayAndInput),
        ),
        Reveal(
          open: _showDisplayAndInput,
          child: const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 4),
            child: DisplayOutputsQuickSection(compact: true),
          ),
        ),
      ],
      if (widget.showFooter) ...<Widget>[
        const MacDivider(),
        MacRow(
          title: context.tr('Display Settings…'),
          height: 32,
          onTap: widget.onSettings,
        ),
      ],
    ];
    if (widget.embedded) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    return SingleChildScrollView(child: _Popover(children: children));
  }
}

class BatteryPopover extends ConsumerWidget {
  const BatteryPopover({
    required this.services,
    required this.onSettings,
    this.onBack,
    this.showSummary = true,
    this.showProfiles = true,
    this.showHealth = true,
    this.showFooter = true,
    this.embedded = false,
    super.key,
  });

  final ShellServices services;
  final VoidCallback onSettings;
  final VoidCallback? onBack;
  final bool showSummary;
  final bool showProfiles;
  final bool showHealth;
  final bool showFooter;
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final battery = ref.watch(services.battery);
    final upower = ref.watch(upowerProvider);
    final power = ref.watch(desktopPowerModesProvider);
    final onAc =
        battery.charging || battery.held || upower.snapshot?.onBattery == false;
    final powerSourceLabel = battery.held && !battery.charging
        ? 'Power Source: Power Adapter (Not Charging)'
        : onAc
        ? 'Power Source: Power Adapter'
        : 'Power Source: Battery';
    final children = <Widget>[
      if (showSummary) ...<Widget>[
        MacHeader(
          title: context.tr('Battery'),
          onBack: onBack,
          trailing: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Text(
              battery.capacity == null ? '' : '${battery.capacity}%',
              style: BarType.title.copyWith(
                fontSize: 14,
                color: theme.colors.textSecondary,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
          child: Text(
            context.tr(powerSourceLabel),
            style: BarType.caption.copyWith(
              fontSize: 12,
              color: theme.colors.textSecondary,
            ),
          ),
        ),
      ],
      if (showProfiles && power.systemAvailable) ...<Widget>[
        const MacDivider(),
        MacSection(context.tr('Energy Mode')),
        for (final (profile, label, icon) in filterOfferedPowerProfiles(
          const <(String, String, IconData)>[
            ('power-save', 'Low Power', BarIcons.batteryEmpty),
            ('balanced', 'Automatic', BarIcons.battery75),
            ('performance', 'High Power', BarIcons.boltFill),
          ],
          (entry) => entry.$1,
          ref.watch(availablePowerProfilesProvider).asData?.value ??
              const <String>[],
        ))
          MacRow(
            leading: MacDisc(
              icon: icon,
              on: power.systemProfile == profile,
              onGlassCard: KitModPanelScope.of(context).floatingGlass,
            ),
            title: context.tr(label),
            onTap: () => ref
                .read(desktopPowerModesProvider.notifier)
                .selectSystemProfile(profile),
          ),
      ],
      if (showHealth) ...<Widget>[
        const MacDivider(),
        const BatteryHealthDetails(compact: true),
      ],
      if (showFooter) ...<Widget>[
        const MacDivider(),
        MacRow(
          title: context.tr('Battery Settings…'),
          height: 32,
          onTap: onSettings,
        ),
      ],
    ];
    if (embedded) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    return SingleChildScrollView(child: _Popover(children: children));
  }
}

/// Rich clipboard history popover backed by Denial SDK's native clipboard
/// history service, respecting the configured clipboard limit.
class ClipboardPopover extends ConsumerWidget {
  const ClipboardPopover({
    required this.onClose,
    this.maxItems,
    this.onBack,
    super.key,
  });

  final VoidCallback onClose;
  final int? maxItems;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final limit =
        maxItems ??
        ref.watch(barSettingsProvider).value?.clipboardLimit ??
        BarMetric.clipboardLimit;
    return ClipboardRichPopover(
      maxItems: limit,
      onBack: onBack,
      onClose: onClose,
    );
  }
}

/// Opens [CaffeinePopover] anchored to [anchor] via [showBarPanel].
void showCaffeinePopover({
  required WidgetRef ref,
  required GlobalKey anchor,
  PanelEdge side = PanelEdge.top,
  double barHeight = BarTokens.height,
  BarPanelAnchor placement = BarPanelAnchor.statusFlip,
  VoidCallback? onBack,
}) {
  showBarPanel(
    ref: ref,
    panelId: 'caffeine',
    anchor: anchor,
    side: side,
    barHeight: barHeight,
    width: popoverWidth,
    placement: placement,
    builder: (_, close) => CaffeinePopover(onBack: onBack, onClose: close),
  );
}

/// Opens [SystemVitalsPopover] anchored to [anchor] via [showBarPanel].
void showSystemVitalsPopover({
  required WidgetRef ref,
  required GlobalKey anchor,
  required ShellServices services,
  PanelEdge side = PanelEdge.top,
  double barHeight = BarTokens.height,
  BarPanelAnchor placement = BarPanelAnchor.statusFlip,
  VoidCallback? onOpenSettings,
  VoidCallback? onBack,
}) {
  showBarPanel(
    ref: ref,
    panelId: 'vitals',
    anchor: anchor,
    side: side,
    barHeight: barHeight,
    width: 320,
    placement: placement,
    builder: (_, close) => SystemVitalsPopover(
      services: services,
      onBack: onBack,
      onOpenSettings: onOpenSettings == null
          ? null
          : () {
              close();
              onOpenSettings();
            },
    ),
  );
}

/// Opens [PowerModePopover] anchored to [anchor] via [showBarPanel].
void showPowerModePopover({
  required WidgetRef ref,
  required GlobalKey anchor,
  PanelEdge side = PanelEdge.top,
  double barHeight = BarTokens.height,
  BarPanelAnchor placement = BarPanelAnchor.statusFlip,
  VoidCallback? onBack,
}) {
  showBarPanel(
    ref: ref,
    panelId: 'powermode',
    anchor: anchor,
    side: side,
    barHeight: barHeight,
    width: popoverWidth,
    placement: placement,
    builder: (_, _) => PowerModePopover(onBack: onBack),
  );
}

/// Opens [ShortcutsPopover] anchored to [anchor] via [showBarPanel].
void showShortcutsPopover({
  required WidgetRef ref,
  required GlobalKey anchor,
  PanelEdge side = PanelEdge.top,
  double barHeight = BarTokens.height,
  BarPanelAnchor placement = BarPanelAnchor.statusFlip,
  VoidCallback? onBack,
}) {
  showBarPanel(
    ref: ref,
    panelId: 'shortcuts',
    anchor: anchor,
    side: side,
    barHeight: barHeight,
    width: 340,
    placement: placement,
    builder: (_, _) => ShortcutsPopover(onBack: onBack),
  );
}

/// Opens [ClipboardPopover] anchored to [anchor] via [showBarPanel].
void showClipboardPopover({
  required WidgetRef ref,
  required GlobalKey anchor,
  PanelEdge side = PanelEdge.top,
  double barHeight = BarTokens.height,
  BarPanelAnchor placement = BarPanelAnchor.statusFlip,
  int? maxItems,
  VoidCallback? onBack,
}) {
  showBarPanel(
    ref: ref,
    panelId: 'clipboard',
    anchor: anchor,
    side: side,
    barHeight: barHeight,
    width: 320,
    placement: placement,
    builder: (_, close) => ClipboardPopover(
      maxItems: maxItems,
      onBack: onBack,
      onClose: close,
    ),
  );
}

