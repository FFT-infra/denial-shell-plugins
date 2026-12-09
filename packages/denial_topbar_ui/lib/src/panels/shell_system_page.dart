import 'dart:async';

import 'package:denial_design/kit_controls.dart' show KitSwitch;
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_services/keyboard_ime_probe.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/vpn_service.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'shell_automation_page.dart';
import 'system_hero_cards.dart';

bool _systemHubRegistered = false;

/// Registers canonical Hub 6 (`shell.system` - "System & Shortcuts" /
/// "系统与快捷") under the `system` sidebar group.
void registerShellSystemPage() {
  if (_systemHubRegistered) return;
  _systemHubRegistered = true;
  kitSettingsPages.register(<KitSettingsPage>[
    KitSettingsPage(
      id: 'system',
      groupId: 'tools',
      order: 200,
      icon: KitIcons.boltFill,
      colour: const Color(0xffff9f0a),
      title: (context) => kitIsChinese(context) ? '启动器与系统' : 'Launcher & System',
      group: (context) => kitIsChinese(context) ? '工具与扩展' : 'Tools & Extensions',
      subtitle: (context) => kitIsChinese(context)
          ? '管理护眼夜览、语言偏好、网络与输入法状态、截屏与快捷动作。'
          : 'Configure Night Light, language, network & input indicators, capture tools, and shortcuts.',
      keywords: const <String>[
        'system',
        'night light',
        'kelvin',
        'gamma',
        'contrast',
        'lut',
        'schedule',
        'vpn',
        'tailscale',
        'wireguard',
        'keyboard',
        'ime',
        'fcitx5',
        'ibus',
        'capslock',
        'numlock',
        'automation',
        'actions',
        'context menu',
        'hooks',
        'ipc',
        'socket',
        '系统',
        '护眼',
        '夜览',
        '色温',
        '伽马',
        '对比度',
        '定时',
        '网络',
        '输入法',
        '大写锁',
        '自动化',
        '右键菜单',
        '事件钩子',
      ],
      searchItems: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: 'Night Light, Kelvin, Gamma & Contrast',
          zhLabel: '护眼夜览、色温、伽马与对比度',
          section: 'Display & Night Light',
          zhSection: '护眼与显示',
          tabId: 'display',
          focusId: 'system.night_light',
          keywords: <String>['night light', 'kelvin', 'gamma', 'contrast', 'lut', '夜览', '色温'],
        ),
        KitSettingsSearchItem(
          label: 'Night Light Schedule',
          zhLabel: '护眼夜览定时计划',
          section: 'Display & Night Light',
          zhSection: '护眼与显示',
          tabId: 'display',
          focusId: 'system.night_light',
          keywords: <String>['schedule', 'sunset', 'sunrise', '定时', '计划'],
        ),
        KitSettingsSearchItem(
          label: 'VPN, Tailscale & WireGuard Tunnels',
          zhLabel: 'VPN、Tailscale 与 WireGuard 隧道',
          section: 'Network & Input',
          zhSection: '网络与输入法',
          tabId: 'network',
          focusId: 'system.vpn_ime',
          keywords: <String>['vpn', 'tailscale', 'wireguard', 'networkmanager', '隧道'],
        ),
        KitSettingsSearchItem(
          label: 'Input Method (Fcitx5 / IBus) & Lock LEDs',
          zhLabel: '输入法 (Fcitx5 / IBus) 与大小写锁定指示',
          section: 'Network & Input',
          zhSection: '网络与输入法',
          tabId: 'network',
          focusId: 'system.vpn_ime',
          keywords: <String>['fcitx5', 'ibus', 'capslock', 'numlock', 'osd', '输入法', '大写'],
        ),
        KitSettingsSearchItem(
          label: 'Top Bar & Dock Right-Click Menus',
          zhLabel: '状态栏与程序坞右键快捷菜单',
          section: 'Menus & Shortcuts',
          zhSection: '右键菜单与快捷键',
          tabId: 'automation',
          focusId: 'system.shortcuts',
          keywords: <String>['context menu', 'right click', 'bar', 'dock', '右键菜单'],
        ),
        KitSettingsSearchItem(
          label: 'Shell Event Automation Hooks & IPC',
          zhLabel: '系统事件自动化钩子与本地 IPC',
          section: 'Actions, Hooks & IPC',
          zhSection: '动作、钩子与 IPC',
          tabId: 'automation',
          keywords: <String>['hooks', 'events', 'battery', 'ac', 'ipc', 'socket', '钩子'],
        ),
      ],
      builder: (_) => const ShellSystemHubPage(),
    ),
  ]);
}

/// Canonical Hub 6 (`shell.system`) with 3 sub-tabs:
/// 1. `display` — Night Light toggle, Kelvin/Gamma/Contrast LUT, and schedule
/// 2. `network` — Live VPN/Tailscale/WireGuard + Fcitx5/IBus IME & LEDs
/// 3. `automation` — Single canonical home for Context Menus, Event Hooks & IPC
class ShellSystemHubPage extends StatefulWidget {
  const ShellSystemHubPage({super.key});

  @override
  State<ShellSystemHubPage> createState() => _ShellSystemHubPageState();
}

class _ShellSystemHubPageState extends State<ShellSystemHubPage> {
  static const List<String> _validTabs = <String>[
    'display',
    'network',
    'automation',
  ];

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsSubTabs<String>(
          active: _tab,
          onChanged: (next) => setState(() => _tab = next),
          tabs: <KitSettingsSubTab<String>>[
            KitSettingsSubTab<String>(
              id: 'display',
              label: zh ? '护眼与显示' : 'Display & Night Light',
              icon: Icons.wb_sunny_outlined,
            ),
            KitSettingsSubTab<String>(
              id: 'network',
              label: zh ? '网络与输入法' : 'Network & Input',
              icon: Icons.vpn_lock_outlined,
            ),
            KitSettingsSubTab<String>(
              id: 'automation',
              label: zh ? '右键菜单与快捷键' : 'Menus & Shortcuts',
              icon: Icons.bolt_rounded,
            ),
          ],
        ),
        Expanded(
          child: switch (_tab) {
            'display' => const _DisplayNightLightTab(),
            'network' => const _NetworkInputTab(),
            _ => const ShellAutomationTab(),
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
        const KitSchemaSectionView(sectionId: 'system'),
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
          title: zh ? '护眼夜览与 3D LUT 校色' : 'Night Light & 3D LUT Calibration',
          note: zh
              ? '通过合成器桌面 3D LUT 实时调节色温、伽马与对比度，参数持久化至本地并在切换开关时原子应用。'
              : 'Applies a compositor 3D .cube LUT for color temperature, gamma, and contrast with persisted settings and atomic rollback.',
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
            KitSettingsToggle(
              label: zh ? '开启护眼夜览' : 'Enable Night Light',
              note: on
                  ? (zh
                        ? '已启用 (${k.round()} K, 伽马 ${g.toStringAsFixed(2)}, 对比度 ${c.toStringAsFixed(2)})'
                        : 'Active (${k.round()} K, gamma ${g.toStringAsFixed(2)}, contrast ${c.toStringAsFixed(2)})')
                  : (zh ? '当前未开启' : 'Currently off'),
              value: on,
              onChanged: (v) => unawaited(NightLight.setConfig(isEnabled: v)),
            ),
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
              label: zh ? '色温 (Kelvin)' : 'Color Temperature (Kelvin)',
              value: k,
              min: 1500,
              max: 6500,
              step: 50,
              minLabel: zh ? '暖黄 1500K' : 'Warm 1500K',
              maxLabel: zh ? '自然 6500K' : 'Daylight 6500K',
              text: (v) => '${v.round()} K',
              onReset: (k - 4200.0).abs() > 25
                  ? () => unawaited(NightLight.setConfig(nextKelvin: 4200.0))
                  : null,
              onChanged: (v) => unawaited(NightLight.setConfig(nextKelvin: v)),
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
          ],
        ),
      ],
    );
  }
}
