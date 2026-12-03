import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show WifiNetwork, WifiSecurity;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_glyphs.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_typography.dart';
import '../l10n.dart';
import 'package:denial_services/wifi_hotspot_probe.dart';
import 'dialogs.dart';
import 'package:denial_design/mac_kit.dart';

/// The "Join “SSID”" / WPA password prompt.
///
/// Uses a two-column macOS Tahoe alert layout hosted in [showKitDialog] so
/// keyboard focus and `Esc` dismissal stay independent from any scrolling
/// Wi-Fi list.
class WifiJoinDialog extends ConsumerStatefulWidget {
  const WifiJoinDialog({
    required this.network,
    required this.onClose,
    super.key,
  });

  final WifiNetwork network;
  final VoidCallback onClose;

  static const double width = 480;

  @override
  ConsumerState<WifiJoinDialog> createState() => _WifiJoinDialogState();
}

class _WifiJoinDialogState extends ConsumerState<WifiJoinDialog> {
  final TextEditingController _password = TextEditingController();
  final FocusNode _focus = FocusNode();

  /// Known profiles connect with the secret already held by NetworkManager.
  late bool _useSaved = widget.network.saved;

  bool _showPassword = false;
  bool _confirmForget = false;
  String? _error;

  bool get _isHotspot => wifiHotspotStore.isHotspot(widget.network.ssid);
  bool get _requiresSecret => widget.network.security.requiresPassword;

  @override
  void initState() {
    super.initState();
    // Claim focus after the host's FocusScope claims its first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _requiresSecret && !_useSaved) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _password.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _busy => ref
      .watch(networkConnectivityProvider)
      .busyNetworks
      .contains(widget.network.identity);

  Future<void> _join() async {
    if (_busy) return;
    final password = _password.text;
    if (_requiresSecret && !_useSaved && password.isEmpty) {
      setState(() => _error = context.tr('Enter the Wi‑Fi password'));
      _focus.requestFocus();
      return;
    }
    setState(() => _error = null);
    final controller = ref.read(networkConnectivityProvider.notifier);
    await controller.connect(
      widget.network,
      password: _useSaved || password.isEmpty ? null : password,
    );
    if (!mounted) return;
    final error = ref.read(networkConnectivityProvider).error;
    if (error != null) {
      setState(() => _error = error);
      _focus.requestFocus();
      return;
    }
    widget.onClose();
  }

  Future<void> _forget() async {
    if (!_confirmForget) {
      setState(() => _confirmForget = true);
      return;
    }
    final controller = ref.read(networkConnectivityProvider.notifier);
    await controller.forget(widget.network);
    if (!mounted) return;
    final error = ref.read(networkConnectivityProvider).error;
    if (error != null) {
      setState(() {
        _confirmForget = false;
        _error = error;
      });
      return;
    }
    setState(() {
      _useSaved = false;
      _confirmForget = false;
      _error = null;
    });
    _focus.requestFocus();
  }

  String _titleFor(BuildContext context, String ssid) => switch ((
    _useSaved,
    widget.network.security,
  )) {
    (false, WifiSecurity.wpaPersonal) => context.tr(
      'The WLAN “{}” requires a WPA2 password.',
      ssid,
    ),
    (false, WifiSecurity.wpa3Personal) => context.tr(
      'The WLAN “{}” requires a WPA3 password.',
      ssid,
    ),
    (false, WifiSecurity.wep) => context.tr(
      'The WLAN “{}” requires a WEP password.',
      ssid,
    ),
    _ => context.tr('Join “{}”', ssid),
  };

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.colors.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final secondary = ink.withValues(alpha: 0.62);
    final ssid = widget.network.ssid;

    final subtitle = _busy
        ? context.tr('Joining this WLAN…')
        : (!_requiresSecret && !_useSaved
              ? context.tr('No password required for this WLAN.')
              : (_useSaved
                    ? context.tr(
                        'The saved password will be used to join this WLAN.',
                      )
                    : context.tr('Enter the password to join this WLAN.')));

    final leading = _isHotspot
        ? PersonalHotspotGlyph(size: 46, color: theme.kitAccent)
        : BarGlyph(BarIcons.wifi, size: 50, color: theme.kitAccent);

    final Widget? formBody = (_useSaved || _requiresSecret || _error != null)
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_useSaved)
                _SavedStrip(
                  ink: ink,
                  secondary: secondary,
                  busy: _busy,
                  confirmForget: _confirmForget,
                  onChange: () {
                    setState(() {
                      _useSaved = false;
                      _confirmForget = false;
                    });
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && _requiresSecret) _focus.requestFocus();
                    });
                  },
                  onForget: _forget,
                )
              else if (_requiresSecret)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      height: 30,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          context.tr('Password:'),
                          style: BarType.caption.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: ink,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          KitTextField(
                            controller: _password,
                            focusNode: _focus,
                            obscureText: !_showPassword,
                            enabled: !_busy,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _join(),
                          ),
                          const SizedBox(height: 10),
                          KitCheckbox(
                            value: _showPassword,
                            onChanged: _busy
                                ? null
                                : (next) => setState(() => _showPassword = next),
                            label: context.tr('Show password'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              if (_error != null) ...<Widget>[
                if (_useSaved || _requiresSecret) const SizedBox(height: 8),
                Text(
                  _error!,
                  style: BarType.caption.copyWith(
                    fontSize: 12,
                    color: dark
                        ? const Color(0xffff6b61)
                        : const Color(0xffd93025),
                  ),
                ),
              ],
            ],
          )
        : null;

    return MacAlertLayout(
      leading: leading,
      title: _titleFor(context, ssid),
      message: subtitle,
      body: formBody,
      actions: <Widget>[
        DialogButton(label: context.tr('Cancel'), onTap: widget.onClose),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _password,
          builder: (context, value, _) {
            final canJoin =
                !_busy &&
                (!_requiresSecret || _useSaved || value.text.isNotEmpty);
            return DialogButton(
              label: _busy ? context.tr('Joining…') : context.tr('Join'),
              primary: true,
              onTap: canJoin ? _join : null,
            );
          },
        ),
      ],
    );
  }
}

/// Known-profile strip: "✓ Password saved" on the left, Change and Forget
/// on the right, with Forget confirming once inline.
class _SavedStrip extends StatelessWidget {
  const _SavedStrip({
    required this.ink,
    required this.secondary,
    required this.busy,
    required this.confirmForget,
    required this.onChange,
    required this.onForget,
  });

  final Color ink;
  final Color secondary;
  final bool busy;
  final bool confirmForget;
  final VoidCallback onChange;
  final VoidCallback onForget;

  @override
  Widget build(BuildContext context) {
    final accent = context.shellTheme.kitAccent;
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(KitStyle.of(context).corner(10)),
        border: Border.all(color: accent.withValues(alpha: 0.32)),
      ),
      child: Row(
        children: <Widget>[
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              confirmForget
                  ? context.tr('Forget this network?')
                  : context.tr('✓  Password saved'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.caption.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: ink,
              ),
            ),
          ),
          _StripAction(
            label: confirmForget ? context.tr('Cancel') : context.tr('Change'),
            color: secondary,
            onTap: confirmForget ? onForget : onChange,
          ),
          const SizedBox(width: 12),
          _StripAction(
            label: busy
                ? '…'
                : (confirmForget
                      ? context.tr('Confirm')
                      : context.tr('Forget')),
            color: confirmForget ? const Color(0xffd93025) : secondary,
            enabled: !busy,
            onTap: onForget,
          ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }
}

class _StripAction extends StatelessWidget {
  const _StripAction({
    required this.label,
    required this.color,
    required this.onTap,
    this.enabled = true,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      disabled: !enabled,
      wash: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
        child: Text(
          label,
          style: BarType.caption.copyWith(fontSize: 11, color: color),
        ),
      ),
    );
  }
}
