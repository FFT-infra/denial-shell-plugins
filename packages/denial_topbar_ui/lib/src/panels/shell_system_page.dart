import 'dart:async';

import 'package:denial_design/kit_controls.dart'
    show KitSegmentOption, KitSwitch;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_services/keyboard_ime_probe.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/shell_ui_sounds.dart';
import 'package:denial_services/vpn_service.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../surface/shell_ime_candidate_overlay.dart'
    show kitImeCustomPanelEnabled, setKitImeCustomPanelEnabled;
import '../surface/shell_ime_switch_hud.dart'
    show
        ImeSwitchHudStyle,
        formatMacImeBadge,
        formatMacImeGlyph,
        formatMacImeLabel,
        isBaseImeHudTakenOverByPack,
        kitImeSwitchHudStyle,
        setKitImeSwitchHudStyle,
        showMacImeSwitchHud;
import '../surface/window_switcher_overlay.dart'
    show
        WindowSwitcherGroupOverride,
        WindowSwitcherStyleOverride,
        isBaseWindowSwitcherTakenOverByPack,
        kitWindowSwitcherGroup,
        kitWindowSwitcherStyle,
        setKitWindowSwitcherGroup,
        setKitWindowSwitcherStyle;
import 'system_hero_cards.dart';

/// Canonical Hub 6 (`shell.system`) with 2 sub-tabs:
/// 1. `display` — Night Light toggle, Kelvin/Gamma/Contrast LUT, and schedule
/// 2. `network` — Live VPN/Tailscale/WireGuard + Fcitx5/IBus IME & LEDs
///
/// Automation (context menus, event hooks, IPC) lives in the Advanced page.
class ShellSystemHubPage extends StatefulWidget {
  const ShellSystemHubPage({super.key});

  @override
  State<ShellSystemHubPage> createState() => _ShellSystemHubPageState();
}

class _ShellSystemHubPageState extends State<ShellSystemHubPage> {
  static const List<String> _validTabs = <String>['display', 'network'];

  late String _tab = _initialTab();
  int _lastNonce = kitSettingsRoute.value?.nonce ?? -1;

  static String _initialTab() {
    final active = kitSettingsActiveTab('system');
    return active != null && _validTabs.contains(active) ? active : 'display';
  }

  @override
  void initState() {
    super.initState();
    kitSettingsRoute.addListener(_onRouteChanged);
  }

  @override
  void dispose() {
    kitSettingsRoute.removeListener(_onRouteChanged);
    super.dispose();
  }

  void _onRouteChanged() {
    final route = kitSettingsRoute.value;
    if (route == null ||
        route.pageId != 'system' ||
        route.nonce == _lastNonce) {
      return;
    }
    _lastNonce = route.nonce;
    if (route.tabId != null && _validTabs.contains(route.tabId) && mounted) {
      setState(() => _tab = route.tabId!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final activeTab = _tab == 'network' ? 'network' : 'display';
    return KitSettingsScrollView(
      children: <Widget>[
        KitSettingsPageTabs(
          activeId: activeTab,
          onSelected: (next) => setState(() => _tab = next),
          tabs: <KitSettingsPageTab>[
            KitSettingsPageTab(
              id: 'display',
              label: zh ? '夜览与色彩' : 'Night Light & Color',
              icon: Icons.wb_sunny_outlined,
            ),
            KitSettingsPageTab(
              id: 'network',
              label: zh ? '音效、网络与输入' : 'Sound, Network & Input',
              icon: Icons.tune_rounded,
            ),
          ],
        ),
        if (activeTab == 'display') ...<Widget>[
          const KitSettingsEmbeddedScope(child: _DisplayNightLightTab()),
          const KitSchemaSectionView(sectionId: 'system'),
        ] else ...<Widget>[
          _buildUiSoundsSection(context, zh),
          const _NetworkInputTab(),
        ],
      ],
    );
  }

  Widget _buildUiSoundsSection(BuildContext context, bool zh) {
    final enabled = kitStore.read()['uiSoundsEnabled'] != false;
    ShellUiSounds.enabled = enabled;
    return KitSettingsSection(
      title: zh ? '系统反馈微音效' : 'System Sound Effects',
      note: zh
          ? '播放 macOS 风格轻提示音（音量刻度提示音、截屏快门、清倒废纸篓）；按住 Shift 调音量自动静音。'
          : 'Plays subtle macOS-style feedback sounds for volume ticks (muted while holding Shift), screenshots, and emptying Trash.',
      children: <Widget>[
        KitSettingsToggle(
          label: zh ? '启用系统反馈微音效' : 'Play user interface sound effects',
          value: enabled,
          onChanged: (v) {
            ShellUiSounds.enabled = v;
            kitStore.put('uiSoundsEnabled', v);
            setState(() {});
            if (v) {
              ShellUiSounds.play(
                ShellSoundCue.volumePop,
                minInterval: Duration.zero,
              );
            }
          },
        ),
      ],
    );
  }
}

class _DisplayNightLightTab extends StatefulWidget {
  const _DisplayNightLightTab();

  @override
  State<_DisplayNightLightTab> createState() => _DisplayNightLightTabState();
}

class _DisplayNightLightTabState extends State<_DisplayNightLightTab> {
  NightLightDiagnostic _diagnostic = NightLight.diagnostic;
  bool _checkingDiag = false;

  @override
  void initState() {
    super.initState();
    NightLight.ensureHydrated();
    unawaited(NightLight.sync());
    unawaited(_recheckAvailability());
    NightLight.enabled.addListener(_changed);
    NightLight.kelvin.addListener(_changed);
    NightLight.gamma.addListener(_changed);
    NightLight.contrast.addListener(_changed);
    NightLight.schedule.addListener(_changed);
  }

  Future<void> _recheckAvailability() async {
    if (_checkingDiag) return;
    if (mounted) setState(() => _checkingDiag = true);
    try {
      final diag = await NightLight.checkAvailability();
      if (!mounted) return;
      setState(() {
        _diagnostic = diag;
        _checkingDiag = false;
      });
    } on Object {
      if (mounted) setState(() => _checkingDiag = false);
    }
  }

  @override
  void dispose() {
    NightLight.enabled.removeListener(_changed);
    NightLight.kelvin.removeListener(_changed);
    NightLight.gamma.removeListener(_changed);
    NightLight.contrast.removeListener(_changed);
    NightLight.schedule.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) {
      setState(() {
        _diagnostic = NightLight.diagnostic;
      });
    }
  }

  String _hhmm(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final on = NightLight.enabled.value;
    final k = NightLight.kelvin.value;
    final g = NightLight.gamma.value;
    final c = NightLight.contrast.value;
    final sched = NightLight.schedule.value;
    final customized =
        (k - 4200.0).abs() > 25 || (g - 1.0).abs() > 0.02 || (c - 1.0).abs() > 0.02;

    return KitSettingsScrollView(
      children: <Widget>[
        KitSettingsAnchor(
          anchorId: 'system.night_light',
          child: NightLightSpectrumHeroCard(
            enabled: on,
            kelvin: k,
            schedule: sched,
            diagnostic: _diagnostic,
            checking: _checkingDiag,
            onRecheck: () => unawaited(_recheckAvailability()),
            onToggle: (v) => unawaited(NightLight.setConfig(isEnabled: v)),
            onKelvinChanged: (v) =>
                unawaited(NightLight.setConfig(nextKelvin: v)),
          ),
        ),
        KitSettingsSection(
          title: zh ? '3D LUT 校色微调' : '3D LUT Calibration',
          note: zh
              ? '在上方色温之外微调伽马与对比度，与夜览一起原子应用并持久化；全输出级调色与 .cube 配置在「桌面与窗口」页。'
              : 'Fine-tunes gamma and contrast alongside Night Light and persists atomically; output-wide grading and .cube LUTs live under Desktop & Windows.',
          onReset: customized
              ? () => unawaited(
                  NightLight.setConfig(
                    nextKelvin: 4200.0,
                    nextGamma: 1.0,
                    nextContrast: 1.0,
                  ),
                )
              : null,
          children: <Widget>[
            KitSettingsActionRow(
              label: zh ? '合成器夜览后端检测' : 'Compositor Backend Check',
              icon: Icons.monitor_heart_rounded,
              note: _diagnostic.checked && !_diagnostic.available
                  ? (zh ? _diagnostic.zhReason : _diagnostic.reason)
                  : (zh
                        ? '通过 denialctl 检测当前合成器 3D LUT 支持状态'
                        : 'Verifies denialctl 3D LUT support on this compositor'),
              trailingText: _checkingDiag
                  ? (zh ? '检测中...' : 'Checking...')
                  : (_diagnostic.checked
                        ? (_diagnostic.available
                              ? (zh ? '可用 / 重新检测' : 'Ready / Re-check')
                              : (zh ? '不可用 / 重新检测' : 'Unavailable / Re-check'))
                        : (zh ? '立即检测' : 'Re-check')),
              onTap: () => unawaited(_recheckAvailability()),
            ),
            KitSettingsSlider(
              label: zh ? '伽马校正 (Gamma)' : 'Gamma',
              value: g,
              min: 0.5,
              max: 2.0,
              step: 0.05,
              text: (v) => v.toStringAsFixed(2),
              onReset: (g - 1.0).abs() > 0.02
                  ? () => unawaited(NightLight.setConfig(nextGamma: 1.0))
                  : null,
              onChanged: (v) => unawaited(NightLight.setConfig(nextGamma: v)),
            ),
            KitSettingsSlider(
              label: zh ? '对比度 (Contrast)' : 'Contrast',
              value: c,
              min: 0.5,
              max: 1.5,
              step: 0.05,
              text: (v) => v.toStringAsFixed(2),
              onReset: (c - 1.0).abs() > 0.02
                  ? () => unawaited(NightLight.setConfig(nextContrast: 1.0))
                  : null,
              onChanged: (v) => unawaited(NightLight.setConfig(nextContrast: v)),
            ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '定时计划' : 'Night Light Schedule',
          note: zh
              ? '设置每晚自动开启与清晨关闭的时间窗口（当前窗口：${_hhmm(sched.startHour, sched.startMinute)} - ${_hhmm(sched.endHour, sched.endMinute)}）。'
              : 'Configure automatic evening start and morning end window (${_hhmm(sched.startHour, sched.startMinute)} - ${_hhmm(sched.endHour, sched.endMinute)}).',
          onReset: sched != const NightLightSchedule()
              ? () => unawaited(
                  NightLight.setConfig(nextSchedule: const NightLightSchedule()),
                )
              : null,
          children: <Widget>[
            KitSettingsToggle(
              label: zh ? '启用定时切换' : 'Enable schedule',
              value: sched.enabled,
              onChanged: (v) => unawaited(
                NightLight.setConfig(nextSchedule: sched.copyWith(enabled: v)),
              ),
            ),
            if (sched.enabled) ...<Widget>[
              KitSettingsPair(
                first: KitSettingsRow(
                  label: zh ? '开始小时' : 'Start hour',
                  trailing: KitSettingsStepper(
                    value: sched.startHour,
                    min: 0,
                    max: 23,
                    onChanged: (h) => unawaited(
                      NightLight.setConfig(
                        nextSchedule: sched.copyWith(startHour: h),
                      ),
                    ),
                  ),
                ),
                second: KitSettingsRow(
                  label: zh ? '开始分钟' : 'Start minute',
                  trailing: KitSettingsStepper(
                    value: sched.startMinute,
                    min: 0,
                    max: 59,
                    onChanged: (m) => unawaited(
                      NightLight.setConfig(
                        nextSchedule: sched.copyWith(startMinute: m),
                      ),
                    ),
                  ),
                ),
              ),
              KitSettingsPair(
                first: KitSettingsRow(
                  label: zh ? '结束小时' : 'End hour',
                  trailing: KitSettingsStepper(
                    value: sched.endHour,
                    min: 0,
                    max: 23,
                    onChanged: (h) => unawaited(
                      NightLight.setConfig(
                        nextSchedule: sched.copyWith(endHour: h),
                      ),
                    ),
                  ),
                ),
                second: KitSettingsRow(
                  label: zh ? '结束分钟' : 'End minute',
                  trailing: KitSettingsStepper(
                    value: sched.endMinute,
                    min: 0,
                    max: 59,
                    onChanged: (m) => unawaited(
                      NightLight.setConfig(
                        nextSchedule: sched.copyWith(endMinute: m),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _NetworkInputTab extends StatefulWidget {
  const _NetworkInputTab();

  @override
  State<_NetworkInputTab> createState() => _NetworkInputTabState();
}

class _NetworkInputTabState extends State<_NetworkInputTab> {
  VpnSnapshot _vpn = const VpnSnapshot();
  KeyboardImeStatus _ime = const KeyboardImeStatus();
  bool _loadingVpn = true;
  bool _loadingIme = true;
  bool _togglingIme = false;
  final Set<String> _busyVpnKeys = <String>{};
  String? _vpnError;
  bool _ledOsdEnabled = kitStore.read()['keyboardLedOsd'] != false;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshVpn());
    unawaited(_refreshIme());
  }

  Future<void> _refreshVpn() async {
    if (mounted) setState(() => _loadingVpn = true);
    final next = await probeVpnStatus();
    if (!mounted) return;
    setState(() {
      _vpn = next;
      _loadingVpn = false;
    });
  }

  Future<void> _refreshIme() async {
    if (mounted) setState(() => _loadingIme = true);
    final next = await probeKeyboardIme();
    if (!mounted) return;
    setState(() {
      _ime = next;
      _loadingIme = false;
    });
  }

  Future<void> _toggleVpn(VpnConnectionInfo conn) async {
    final key = '${conn.kind}:${conn.name}';
    if (_busyVpnKeys.contains(key)) return;
    setState(() {
      _busyVpnKeys.add(key);
      _vpnError = null;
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
    final zh = kitIsChinese(context);
    setState(() {
      _busyVpnKeys.remove(key);
      _vpn = next;
      if (!ok) {
        _vpnError = conn.active
            ? (zh ? '断开 ${conn.name} 失败' : 'Failed to disconnect ${conn.name}')
            : (zh ? '连接 ${conn.name} 失败' : 'Failed to connect ${conn.name}');
      }
    });
  }

  Future<void> _toggleIm() async {
    if (_togglingIme) return;
    setState(() => _togglingIme = true);
    await toggleInputMethod();
    await _refreshIme();
    if (mounted) setState(() => _togglingIme = false);
  }

  String _kindLabel(String kind) => switch (kind) {
    'tailscale' => 'Tailscale',
    'wireguard' => 'WireGuard',
    _ => 'VPN',
  };

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final backendLabel = switch (_ime.imeBackend) {
      'fcitx5' => 'Fcitx5',
      'ibus' => 'IBus',
      _ => zh ? '未检测到输入法框架' : 'No IME detected',
    };
    final imStateText = _ime.imeAvailable
        ? (_ime.imActive
              ? (zh
                    ? '已激活 (${_ime.imName.isEmpty ? backendLabel : _ime.imName})'
                    : 'Active (${_ime.imName.isEmpty ? backendLabel : _ime.imName})')
              : (zh
                    ? '英文直通 (${_ime.imName.isEmpty ? backendLabel : _ime.imName})'
                    : 'Direct Latin (${_ime.imName.isEmpty ? backendLabel : _ime.imName})'))
        : backendLabel;

    return KitSettingsScrollView(
      children: <Widget>[
        KitSettingsAnchor(
          anchorId: 'system.vpn_ime',
          child: VpnImeLiveHeroCapsule(
            vpn: _vpn,
            ime: _ime,
            loadingVpn: _loadingVpn,
            togglingIme: _togglingIme,
            onRefreshVpn: () => unawaited(_refreshVpn()),
            onToggleIme: () => unawaited(_toggleIm()),
          ),
        ),
        KitSettingsSection(
          title: zh
              ? 'VPN、Tailscale 与 WireGuard'
              : 'VPN, Tailscale & WireGuard',
          note: zh
              ? '按需探测 NetworkManager VPN、Tailscale 与 WireGuard 接口，空闲时零后台轮询。'
              : 'Probes NetworkManager VPN, Tailscale, and WireGuard tunnels on demand with zero idle polling.',
          trailing: KitSettingsButton(
            label: _loadingVpn ? (zh ? '检测中…' : 'Checking…') : (zh ? '刷新' : 'Refresh'),
            icon: Icons.refresh_rounded,
            onTap: _loadingVpn ? null : _refreshVpn,
          ),
          children: <Widget>[
            if (_vpn.connections.isEmpty && !_loadingVpn)
              KitSettingsRow(
                label: zh ? '未发现隧道配置' : 'No VPN profiles detected',
                note: zh
                    ? '请先在 NetworkManager、Tailscale 或 wg-quick 中配置连接。'
                    : 'Configure a NetworkManager VPN, Tailscale node, or WireGuard profile first.',
                trailing: Text(
                  zh ? '离线' : 'None',
                  style: KitSettingsType.caption(context),
                ),
              )
            else
              for (final conn in _vpn.connections)
                Builder(
                  builder: (context) {
                    final key = '${conn.kind}:${conn.name}';
                    final busy = _busyVpnKeys.contains(key);
                    final detailParts = <String>[
                      _kindLabel(conn.kind),
                      if (conn.detail.isNotEmpty) conn.detail,
                    ];
                    return KitSettingsRow(
                      label: conn.name,
                      note: busy
                          ? (zh
                                ? (conn.active ? '正在断开…' : '正在连接…')
                                : (conn.active ? 'Disconnecting…' : 'Connecting…'))
                          : detailParts.join(' - '),
                      trailing: KitSwitch(
                        value: conn.active,
                        onChanged: busy
                            ? null
                            : (_) => unawaited(_toggleVpn(conn)),
                      ),
                    );
                  },
                ),
            if (_vpnError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: Text(
                  _vpnError!,
                  style: KitSettingsType.note(
                    context,
                    color: const Color(0xffff453a),
                  ),
                ),
              ),
          ],
        ),
        KitSettingsSection(
          title: zh
              ? '输入法与键盘锁定状态 (Fcitx5 / IBus)'
              : 'Input Method (Fcitx5 / IBus) & Keyboard LEDs',
          note: zh
              ? '实时读取 Fcitx5 / IBus 输入法状态与 /sys/class/leds 大小写/数字锁定指示灯。'
              : 'Reads live Fcitx5 / IBus input method status and sysfs Caps/Num Lock LED state.',
          trailing: KitSettingsButton(
            label: _loadingIme ? (zh ? '检测中…' : 'Checking…') : (zh ? '刷新' : 'Refresh'),
            icon: Icons.refresh_rounded,
            onTap: _loadingIme ? null : _refreshIme,
          ),
          children: <Widget>[
            KitSettingsRow(
              label: zh ? '当前输入法框架' : 'Active IME Backend',
              note: imStateText,
              trailing: KitSettingsButton(
                label: _togglingIme
                    ? (zh ? '切换中…' : 'Switching…')
                    : (zh ? '快速切换输入法' : 'Toggle Input Method'),
                icon: Icons.translate_rounded,
                onTap: (!_ime.imeAvailable || _togglingIme) ? null : _toggleIm,
              ),
            ),
            KitSettingsPair(
              first: KitSettingsRow(
                label: zh ? '大写锁定 (Caps Lock)' : 'Caps Lock LED',
                trailing: Text(
                  _ime.capsLock ? (zh ? '开启' : 'ON') : (zh ? '关闭' : 'OFF'),
                  style: KitSettingsType.value(
                    context,
                    color: _ime.capsLock ? const Color(0xff30d158) : null,
                  ),
                ),
              ),
              second: KitSettingsRow(
                label: zh ? '数字键盘 (Num Lock)' : 'Num Lock LED',
                trailing: Text(
                  _ime.numLock ? (zh ? '开启' : 'ON') : (zh ? '关闭' : 'OFF'),
                  style: KitSettingsType.value(
                    context,
                    color: _ime.numLock ? const Color(0xff30d158) : null,
                  ),
                ),
              ),
            ),
            KitSettingsToggle(
              label: zh
                  ? '切换大写锁定 / 输入法时显示屏幕提示 (OSD)'
                  : 'Show on-screen indicator (OSD) on Caps Lock / IME change',
              value: _ledOsdEnabled,
              onChanged: (v) {
                setState(() => _ledOsdEnabled = v);
                kitStore.put('keyboardLedOsd', v);
              },
            ),
            if (isBaseImeHudTakenOverByPack())
              KitSettingsRow(
                label: zh ? '输入法切换提示样式' : 'IME Switch Indicator Style',
                note: zh
                    ? '当前桌面包已通过 imeHud 槽位原生接管输入法切换提示。'
                    : 'Managed natively by the active desktop pack via the imeHud slot.',
                trailing: Text(
                  zh ? '桌面包接管' : 'Pack Managed',
                  style: KitSettingsType.value(context),
                ),
              )
            else
              ValueListenableBuilder<ImeSwitchHudStyle>(
                valueListenable: kitImeSwitchHudStyle,
                builder: (context, hudStyle, _) =>
                    KitSettingsSegmentedRow<ImeSwitchHudStyle>(
                      label: zh ? '输入法切换提示样式' : 'IME Switch Indicator Style',
                      note: zh
                          ? '支持 macOS 原生紧凑胶囊、Control+Space 列表切换器、居中大卡片或关闭；选择后即时预览。'
                          : 'Choose between macOS compact capsule, Control+Space source switcher, centered card, or off; previews immediately.',
                      value: hudStyle,
                      options: <KitSegmentOption<ImeSwitchHudStyle>>[
                        for (final opt in ImeSwitchHudStyle.values)
                          KitSegmentOption<ImeSwitchHudStyle>(
                            value: opt,
                            label: opt.label(zh: zh),
                          ),
                      ],
                      onChanged: (next) {
                        setKitImeSwitchHudStyle(next);
                        if (next != ImeSwitchHudStyle.off) {
                          final sample = <String, Object?>{
                            'imActive': _ime.imActive,
                            'imName': _ime.imName.isNotEmpty
                                ? _ime.imName
                                : 'pinyin',
                            'layout': 'us',
                          };
                          showMacImeSwitchHud(
                            badge: formatMacImeBadge(sample),
                            glyph: formatMacImeGlyph(sample),
                            label: formatMacImeLabel(sample, zh: zh),
                            imActive: _ime.imActive,
                            styleOverride: next,
                            forcePreview: true,
                            hold: const Duration(milliseconds: 1600),
                          );
                        }
                      },
                    ),
              ),
            ValueListenableBuilder<bool>(
              valueListenable: kitImeCustomPanelEnabled,
              builder: (context, customIme, _) => KitSettingsToggle(
                label: zh
                    ? '使用 Shell 预设皮肤渲染输入法候选框'
                    : 'Render IME candidate panel with Shell theme',
                note: zh
                    ? '默认关闭，保持系统自带候选框；开启后改由 Denial 原生输入法流驱动并跟随当前预设换肤。'
                    : 'Off by default to keep the native candidate UI; when enabled, follows the active Shell preset.',
                value: customIme,
                onChanged: setKitImeCustomPanelEnabled,
              ),
            ),
            if (isBaseWindowSwitcherTakenOverByPack())
              KitSettingsRow(
                label: zh ? '应用切换器样式 (Cmd+Tab)' : 'App Switcher Style',
                note: zh
                    ? '当前桌面包已通过 windowSwitcher 槽位原生接管应用切换器。'
                    : 'Managed natively by the active desktop pack via the windowSwitcher slot.',
                trailing: Text(
                  zh ? '桌面包接管' : 'Pack Managed',
                  style: KitSettingsType.value(context),
                ),
              )
            else ...<Widget>[
              ValueListenableBuilder<WindowSwitcherStyleOverride>(
                valueListenable: kitWindowSwitcherStyle,
                builder: (context, swStyle, _) =>
                    KitSettingsSegmentedRow<WindowSwitcherStyleOverride>(
                      label: zh ? '应用切换器样式 (Cmd+Tab)' : 'App Switcher Style',
                      note: zh
                          ? '默认跟随当前预设（macOS 药丸图标条 / Windows 11 卡片 / 紧凑列表），可按喜好自由覆盖。'
                          : 'Follows the active preset by default, or override with macOS Icon Bar, Win11 Cards, or Compact List.',
                      value: swStyle,
                      options: <KitSegmentOption<WindowSwitcherStyleOverride>>[
                        for (final opt in WindowSwitcherStyleOverride.values)
                          KitSegmentOption<WindowSwitcherStyleOverride>(
                            value: opt,
                            label: opt.label(zh: zh),
                          ),
                      ],
                      onChanged: setKitWindowSwitcherStyle,
                    ),
              ),
              ValueListenableBuilder<WindowSwitcherGroupOverride>(
                valueListenable: kitWindowSwitcherGroup,
                builder: (context, swGroup, _) =>
                    KitSettingsSegmentedRow<WindowSwitcherGroupOverride>(
                      label: zh ? '切换器窗口聚合' : 'Switcher Window Grouping',
                      note: zh
                          ? 'macOS 风格默认按应用聚合为单个图标；Windows 11 卡片默认列出全部窗口。'
                          : 'macOS style groups windows by app by default; Win11 cards list every window.',
                      value: swGroup,
                      options: <KitSegmentOption<WindowSwitcherGroupOverride>>[
                        for (final opt in WindowSwitcherGroupOverride.values)
                          KitSegmentOption<WindowSwitcherGroupOverride>(
                            value: opt,
                            label: opt.label(zh: zh),
                          ),
                      ],
                      onChanged: setKitWindowSwitcherGroup,
                    ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
