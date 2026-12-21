import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_services/detached_run.dart' show runDetached;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';

import 'dux_qr_code.dart';
import 'dux_theme.dart';

/// Inline Wi-Fi password connect form (`Modules/Network/WifiConnectForm.qml`)
/// using async `nmcli dev wifi connect` with zero blocking UI I/O.
class DuxWifiConnectForm extends StatefulWidget {
  const DuxWifiConnectForm({
    required this.ssid,
    required this.onDone,
    super.key,
  });

  final String ssid;
  final VoidCallback onDone;

  @override
  State<DuxWifiConnectForm> createState() => _DuxWifiConnectFormState();
}

class _DuxWifiConnectFormState extends State<DuxWifiConnectForm> {
  final TextEditingController _passCtrl = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _passCtrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final pass = _passCtrl.text;
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await runDetached(
      'nmcli',
      <String>[
        'dev',
        'wifi',
        'connect',
        widget.ssid,
        if (pass.isNotEmpty) ...<String>['password', pass],
      ],
      timeout: const Duration(seconds: 15),
    );
    if (!mounted) return;
    if (res.exitCode == 0) {
      widget.onDone();
    } else {
      setState(() {
        _busy = false;
        _error = res.stdout.trim().isNotEmpty
            ? res.stdout.trim()
            : 'Connection failed';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.popoutBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.primary.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            zh ? '输入 ${widget.ssid} 的密码' : 'Password for ${widget.ssid}',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: c.text,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: c.popoutCardBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: c.popoutBorder),
                  ),
                  alignment: Alignment.centerLeft,
                  child: EditableText(
                    controller: _passCtrl,
                    focusNode: _focus,
                    obscureText: true,
                    style: TextStyle(fontSize: 12, color: c.text),
                    cursorColor: c.primary,
                    backgroundCursorColor: c.textMuted,
                    onSubmitted: (_) => unawaited(_connect()),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: _busy ? null : () => unawaited(_connect()),
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _busy ? '...' : (zh ? '连接' : 'Join'),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: c.onPrimary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              _error!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                color: c.danger,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Inline Wi-Fi share card & visual matrix (`Modules/Network/WifiQRCodeDialog.qml`)
/// reading saved SSID credentials via `nmcli -s -g 802-11-wireless-security.psk`.
class DuxWifiShareCard extends StatefulWidget {
  const DuxWifiShareCard({required this.ssid, super.key});

  final String ssid;

  @override
  State<DuxWifiShareCard> createState() => _DuxWifiShareCardState();
}

class _DuxWifiShareCardState extends State<DuxWifiShareCard> {
  String _psk = '';
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPsk());
  }

  Future<void> _loadPsk() async {
    final res = await runDetached(
      'nmcli',
      <String>[
        '-s',
        '-g',
        '802-11-wireless-security.psk',
        'connection',
        'show',
        widget.ssid,
      ],
      timeout: const Duration(seconds: 3),
    );
    if (mounted && res.exitCode == 0) {
      setState(() => _psk = res.stdout.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final payload = 'WIFI:T:WPA;S:${widget.ssid};P:$_psk;;';

    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.popoutBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.popoutBorder),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 84,
            height: 84,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: CustomPaint(painter: DuxQrCodePainter(payload)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  widget.ssid,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: c.text,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _psk.isNotEmpty
                      ? (zh ? '密码: $_psk' : 'Key: $_psk')
                      : (zh ? '开放网络或需要管理员权限' : 'Open or protected key'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: c.textMuted,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: () {
                    unawaited(Clipboard.setData(ClipboardData(text: payload)));
                    setState(() => _copied = true);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: c.primary.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _copied
                          ? (zh ? '已复制分享串' : 'Copied')
                          : (zh ? '复制 Wi-Fi 配置' : 'Copy Wi-Fi URI'),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: c.primary,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bluetooth audio profile / codec switcher
/// (`Modules/ControlCenter/Details/BluetoothCodecSelector.qml`) +
/// Audio Output Port selector (`AudioPortSelector.qml`) via async `pactl`.
class DuxPactlCardProfiles extends StatefulWidget {
  const DuxPactlCardProfiles({
    required this.bluetoothOnly,
    super.key,
  });

  final bool bluetoothOnly;

  @override
  State<DuxPactlCardProfiles> createState() => _DuxPactlCardProfilesState();
}

class _DuxPactlCardProfilesState extends State<DuxPactlCardProfiles> {
  String? _cardName;
  String? _activeProfile;
  List<({String id, String label})> _profiles = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_probe());
  }

  Future<void> _probe() async {
    final res = await runDetached(
      'pactl',
      const <String>['list', 'cards'],
      timeout: const Duration(seconds: 3),
      maxOutputBytes: 65536,
    );
    if (!mounted) return;
    if (res.exitCode != 0) {
      setState(() => _loading = false);
      return;
    }
    String? curCard;
    String? activeProf;
    var inProfiles = false;
    final foundProfiles = <({String id, String label})>[];
    String? targetCard;

    for (final rawLine in res.stdout.split('\n')) {
      final line = rawLine.trim();
      if (line.startsWith('Name:')) {
        if (targetCard != null && foundProfiles.isNotEmpty) break;
        curCard = line.substring(5).trim();
        final matches = widget.bluetoothOnly
            ? curCard.startsWith('bluez_card.')
            : !curCard.startsWith('bluez_card.');
        targetCard = matches ? curCard : null;
        foundProfiles.clear();
        activeProf = null;
        inProfiles = false;
      } else if (targetCard != null) {
        if (line == 'Profiles:') {
          inProfiles = true;
        } else if (line.startsWith('Active Profile:')) {
          inProfiles = false;
          activeProf = line.substring('Active Profile:'.length).trim();
        } else if (inProfiles && line.contains(': ')) {
          final sep = line.indexOf(': ');
          final id = line.substring(0, sep).trim();
          var label = line.substring(sep + 2).trim();
          final paren = label.indexOf('(');
          if (paren > 0) label = label.substring(0, paren).trim();
          if (id != 'off' && !line.contains('available: no')) {
            foundProfiles.add((id: id, label: label));
          }
        }
      }
    }

    setState(() {
      _cardName = targetCard;
      _activeProfile = activeProf;
      _profiles = foundProfiles.take(6).toList(growable: false);
      _loading = false;
    });
  }

  Future<void> _select(String profileId) async {
    final card = _cardName;
    if (card == null) return;
    await runDetached(
      'pactl',
      <String>['set-card-profile', card, profileId],
      timeout: const Duration(seconds: 3),
    );
    await _probe();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _profiles.isEmpty) return const SizedBox.shrink();
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(KitIcons.gear, size: 12, color: c.textMuted),
              const SizedBox(width: 5),
              Text(
                widget.bluetoothOnly
                    ? (zh ? '蓝牙音频编码 / 配置文件' : 'Bluetooth Codec / Profile')
                    : (zh ? '声卡输出配置' : 'Audio Card Profile'),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: c.textMuted,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: <Widget>[
              for (final p in _profiles)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: p.id == _activeProfile
                      ? null
                      : () => unawaited(_select(p.id)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: p.id == _activeProfile ? c.primary : c.popoutBg,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: p.id == _activeProfile
                            ? c.primary
                            : c.popoutBorder,
                      ),
                    ),
                    child: Text(
                      p.label,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: p.id == _activeProfile ? c.onPrimary : c.text,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
