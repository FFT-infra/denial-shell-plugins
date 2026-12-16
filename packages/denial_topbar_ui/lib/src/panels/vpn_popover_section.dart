import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show KitModPanelScope;
import 'package:denial_services/vpn_service.dart';
import 'package:flutter/widgets.dart';

import '../l10n.dart';

/// Live VPN, Tailscale, and WireGuard section embedded in the Control Center
/// Network / Wi-Fi subpage. Zero idle polling: probes only while mounted.
class VpnQuickSection extends StatefulWidget {
  const VpnQuickSection({super.key});

  @override
  State<VpnQuickSection> createState() => _VpnQuickSectionState();
}

class _VpnQuickSectionState extends State<VpnQuickSection> {
  VpnSnapshot _snap = const VpnSnapshot();
  bool _loading = true;
  final Set<String> _busyKeys = <String>{};
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    if (mounted && _snap.connections.isEmpty) {
      setState(() => _loading = true);
    }
    final next = await probeVpnStatus();
    if (!mounted) return;
    setState(() {
      _snap = next;
      _loading = false;
    });
  }

  Future<void> _toggleConnection(VpnConnectionInfo conn) async {
    final key = '${conn.kind}:${conn.name}';
    if (_busyKeys.contains(key)) return;
    setState(() {
      _busyKeys.add(key);
      _error = null;
    });
    final ok = conn.active
        ? await disconnectVpnProfile(
            name: conn.name,
            kind: conn.kind,
            managedByNm: conn.managedByNm,
          )
        : await connectVpnProfile(
            name: conn.name,
            kind: conn.kind,
            managedByNm: conn.managedByNm,
          );
    if (!mounted) return;
    final next = await probeVpnStatus();
    if (!mounted) return;
    setState(() {
      _busyKeys.remove(key);
      _snap = next;
      if (!ok) {
        _error = conn.active
            ? 'Failed to disconnect ${conn.name}'
            : 'Failed to connect ${conn.name}';
      }
    });
  }

  String _kindLabel(String kind) => switch (kind) {
    'tailscale' => 'Tailscale',
    'wireguard' => 'WireGuard',
    _ => 'VPN',
  };

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final statusBadge = _snap.connected
        ? context.tr('Connected')
        : (_loading
              ? context.tr('Checking…')
              : (_snap.connections.isEmpty
                    ? context.tr('No VPN profiles')
                    : context.tr('Disconnected')));

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const MacDivider(),
        MacSection(
          'VPN',
          trailing: Pressable(
            onTap: _loading ? null : () => unawaited(_refresh()),
            wash: true,
            shape: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    statusBadge,
                    style: BarType.caption.copyWith(
                      fontSize: 10.5,
                      color: _snap.connected
                          ? macGreen
                          : theme.colors.textTertiary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  BarGlyph(
                    BarIcons.arrowClockwise,
                    size: 11,
                    color: theme.colors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_snap.connections.isEmpty && !_loading)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
            child: Text(
              context.tr('No NetworkManager, Tailscale, or WireGuard tunnels'),
              style: BarType.caption.copyWith(
                fontSize: 11,
                color: theme.colors.textTertiary,
              ),
            ),
          )
        else
          for (final conn in _snap.connections) ...<Widget>[
            Builder(
              builder: (context) {
                final key = '${conn.kind}:${conn.name}';
                final busy = _busyKeys.contains(key);
                final detailParts = <String>[
                  _kindLabel(conn.kind),
                  if (conn.detail.isNotEmpty) conn.detail,
                ];
                return MacRow(
                  leading: MacDisc(
                    icon: BarIcons.lockShieldFill,
                    on: conn.active,
                    colour: macGreen,
                    size: 28,
                    onGlassCard: KitModPanelScope.of(context).floatingGlass,
                  ),
                  title: conn.name,
                  detail: busy
                      ? context.tr(
                          conn.active ? 'Disconnecting…' : 'Connecting…',
                        )
                      : detailParts.join(' - '),
                  trailing: ExcludeFocus(
                    child: MacSwitch(
                      value: conn.active,
                      busy: busy,
                      onChanged: (_) => unawaited(_toggleConnection(conn)),
                    ),
                  ),
                  onTap: busy ? null : () => unawaited(_toggleConnection(conn)),
                );
              },
            ),
          ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
            child: Text(
              _error!,
              style: BarType.caption.copyWith(
                fontSize: 10.5,
                color: const Color(0xffff453a),
              ),
            ),
          ),
      ],
    );
  }
}
