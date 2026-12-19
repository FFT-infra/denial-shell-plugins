import 'dart:async';

import 'kit_requests.dart';
import 'shell_action_envelope.dart';

/// Broad functional grouping for unified shell actions shared across Bar,
/// Dock, Island, hotcorners, and IPC commands.
enum KitActionCategory { panel, workspace, system, dock, custom }

/// Declarative specification of one shell action in [KitActionRegistry].
class KitActionSpec {
  const KitActionSpec({
    required this.id,
    required this.category,
    required this.labelEn,
    required this.labelZh,
    this.requestName,
    this.iconName,
    this.requiresArg = false,
    this.defaultShortcut,
  });

  /// Canonical dot-separated identifier (e.g. `panel.control_center`).
  final String id;
  final KitActionCategory category;
  final String labelEn;
  final String labelZh;

  /// Optional [KitRequests] name dispatched automatically when no local
  /// [KitActionHandler] is registered for [id].
  final String? requestName;

  /// Optional SF-like icon identifier shared with `KitPart` / `barIconForName`.
  final String? iconName;

  /// Whether this action expects an argument string (e.g. a shell command).
  final bool requiresArg;

  /// Optional default shortcut string (e.g. `Super+M`) contributed by a pack
  /// or built-in action specification.
  final String? defaultShortcut;

  /// Localized display label for UI surfaces and action pickers.
  String label({required bool chinese}) => chinese ? labelZh : labelEn;
}

/// Parses an optional `Label::shell command` custom menu argument and expands
/// `{appId}`, `{appName}`, and `{launchId}` placeholders when provided.
({String label, String command}) parseKitContextMenuCommand(
  String raw, {
  String appId = '',
  String appName = '',
  String launchId = '',
}) {
  final trimmed = raw.trim();
  final sep = trimmed.indexOf('::');
  final hasLabel = sep > 0 && sep + 2 < trimmed.length;
  final label = hasLabel ? trimmed.substring(0, sep).trim() : trimmed;
  var cmd = hasLabel ? trimmed.substring(sep + 2).trim() : trimmed;
  if (appId.isNotEmpty || appName.isNotEmpty || launchId.isNotEmpty) {
    cmd = cmd
        .replaceAll('{appId}', appId)
        .replaceAll('{appName}', appName)
        .replaceAll('{launchId}', launchId);
  }
  return (label: label, command: cmd);
}

/// Builds a shell command + environment pair for a custom context-menu item so
/// untrusted `.desktop` metadata (`appId`, `appName`, `launchId`) is passed via
/// environment variables (`DENIAL_APP_ID`, `DENIAL_APP_NAME`,
/// `DENIAL_LAUNCH_ID`) instead of raw string interpolation into `sh -c`.
({String label, String command, Map<String, String> environment})
buildKitContextMenuShellCommand(
  String raw, {
  String appId = '',
  String appName = '',
  String launchId = '',
}) {
  final trimmed = raw.trim();
  final sep = trimmed.indexOf('::');
  final hasLabel = sep > 0 && sep + 2 < trimmed.length;
  final label = hasLabel ? trimmed.substring(0, sep).trim() : trimmed;
  var cmd = hasLabel ? trimmed.substring(sep + 2).trim() : trimmed;

  final env = <String, String>{};
  if (appId.isNotEmpty || appName.isNotEmpty || launchId.isNotEmpty) {
    env['DENIAL_APP_ID'] = appId;
    env['DENIAL_APP_NAME'] = appName;
    env['DENIAL_LAUNCH_ID'] = launchId;
    cmd = _substituteShellVar(cmd, '{appId}', 'DENIAL_APP_ID');
    cmd = _substituteShellVar(cmd, '{appName}', 'DENIAL_APP_NAME');
    cmd = _substituteShellVar(cmd, '{launchId}', 'DENIAL_LAUNCH_ID');
  }
  return (label: label, command: cmd, environment: env);
}

String _substituteShellVar(String input, String token, String envVar) {
  if (!input.contains(token)) return input;
  final out = StringBuffer();
  var inSingle = false;
  var inDouble = false;
  var escaped = false;
  var i = 0;
  while (i < input.length) {
    if (!escaped &&
        i + token.length <= input.length &&
        input.startsWith(token, i)) {
      if (inSingle) {
        // Close single quote, splice double-quoted env expansion, reopen.
        out.write('\'"\$$envVar"\'');
      } else if (inDouble) {
        out.write('\$$envVar');
      } else {
        out.write('"\$$envVar"');
      }
      i += token.length;
      continue;
    }
    final ch = input[i];
    out.write(ch);
    if (escaped) {
      escaped = false;
    } else if (ch == r'\' && !inSingle) {
      escaped = true;
    } else if (ch == "'" && !inDouble) {
      inSingle = !inSingle;
    } else if (ch == '"' && !inSingle) {
      inDouble = !inDouble;
    }
    i++;
  }
  return out.toString();
}

/// Serializable binding of a [KitActionSpec] id and optional argument, suitable
/// for per-widget mouse/wheel gestures, shortcuts, and event hooks.
class KitActionBinding {
  const KitActionBinding({required this.actionId, this.arg});

  static const KitActionBinding none = KitActionBinding(actionId: '');

  final String actionId;
  final String? arg;

  bool get isNone => actionId.trim().isEmpty;

  Map<String, Object?> toJson() => <String, Object?>{
    'actionId': actionId,
    if (arg != null && arg!.isNotEmpty) 'arg': arg,
  };

  static KitActionBinding fromJson(Object? raw) {
    if (raw is! Map) return none;
    final id = raw['actionId'];
    if (id is! String || id.trim().isEmpty) return none;
    final arg = raw['arg'];
    return KitActionBinding(
      actionId: id.trim(),
      arg: arg is String && arg.isNotEmpty ? arg : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is KitActionBinding &&
      other.actionId == actionId &&
      other.arg == arg;

  @override
  int get hashCode => Object.hash(actionId, arg);

  @override
  String toString() =>
      isNone ? 'KitActionBinding.none' : 'KitActionBinding($actionId, $arg)';
}

/// Per-widget mouse & scroll gesture bindings serialized inside `partOptions`
/// under the `'gestures'` key (Noctalia-inspired widget action map).
class KitPartGestures {
  const KitPartGestures({
    this.onTap = KitActionBinding.none,
    this.onDoubleClick = KitActionBinding.none,
    this.onMiddleClick = KitActionBinding.none,
    this.onRightClick = KitActionBinding.none,
    this.onScrollUp = KitActionBinding.none,
    this.onScrollDown = KitActionBinding.none,
  });

  static const KitPartGestures empty = KitPartGestures();

  final KitActionBinding onTap;
  final KitActionBinding onDoubleClick;
  final KitActionBinding onMiddleClick;
  final KitActionBinding onRightClick;
  final KitActionBinding onScrollUp;
  final KitActionBinding onScrollDown;

  bool get hasAny =>
      !onTap.isNone ||
      !onDoubleClick.isNone ||
      !onMiddleClick.isNone ||
      !onRightClick.isNone ||
      !onScrollUp.isNone ||
      !onScrollDown.isNone;

  KitPartGestures copyWith({
    KitActionBinding? onTap,
    KitActionBinding? onDoubleClick,
    KitActionBinding? onMiddleClick,
    KitActionBinding? onRightClick,
    KitActionBinding? onScrollUp,
    KitActionBinding? onScrollDown,
  }) => KitPartGestures(
    onTap: onTap ?? this.onTap,
    onDoubleClick: onDoubleClick ?? this.onDoubleClick,
    onMiddleClick: onMiddleClick ?? this.onMiddleClick,
    onRightClick: onRightClick ?? this.onRightClick,
    onScrollUp: onScrollUp ?? this.onScrollUp,
    onScrollDown: onScrollDown ?? this.onScrollDown,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    if (!onTap.isNone) 'onTap': onTap.toJson(),
    if (!onDoubleClick.isNone) 'onDoubleClick': onDoubleClick.toJson(),
    if (!onMiddleClick.isNone) 'onMiddleClick': onMiddleClick.toJson(),
    if (!onRightClick.isNone) 'onRightClick': onRightClick.toJson(),
    if (!onScrollUp.isNone) 'onScrollUp': onScrollUp.toJson(),
    if (!onScrollDown.isNone) 'onScrollDown': onScrollDown.toJson(),
  };

  static KitPartGestures fromJson(Object? raw) {
    if (raw is! Map) return empty;
    return KitPartGestures(
      onTap: KitActionBinding.fromJson(raw['onTap']),
      onDoubleClick: KitActionBinding.fromJson(raw['onDoubleClick']),
      onMiddleClick: KitActionBinding.fromJson(raw['onMiddleClick']),
      onRightClick: KitActionBinding.fromJson(raw['onRightClick']),
      onScrollUp: KitActionBinding.fromJson(raw['onScrollUp']),
      onScrollDown: KitActionBinding.fromJson(raw['onScrollDown']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is KitPartGestures &&
      other.onTap == onTap &&
      other.onDoubleClick == onDoubleClick &&
      other.onMiddleClick == onMiddleClick &&
      other.onRightClick == onRightClick &&
      other.onScrollUp == onScrollUp &&
      other.onScrollDown == onScrollDown;

  @override
  int get hashCode => Object.hash(
    onTap,
    onDoubleClick,
    onMiddleClick,
    onRightClick,
    onScrollUp,
    onScrollDown,
  );
}

/// Handler signature for direct or custom action execution.
typedef KitActionHandler = FutureOr<bool> Function(String? arg, {int? monitorId});

/// Unified registry mapping canonical action IDs to direct handlers or
/// cross-plugin [KitRequests] dispatches, kept pure Dart for easy unit testing.
class KitActionRegistry {
  KitActionRegistry({Iterable<KitActionSpec> specs = const <KitActionSpec>[]}) {
    for (final spec in specs) {
      registerSpec(spec);
    }
  }

  /// Creates a registry pre-populated with all built-in Denial shell actions.
  factory KitActionRegistry.withBuiltins() => KitActionRegistry(
    specs: const <KitActionSpec>[
      KitActionSpec(
        id: 'panel.control_center',
        category: KitActionCategory.panel,
        labelEn: 'Control Centre',
        labelZh: '控制中心',
        requestName: KitRequests.controlCentre,
        iconName: 'switch.2',
      ),
      KitActionSpec(
        id: 'panel.notifications',
        category: KitActionCategory.panel,
        labelEn: 'Notification Centre',
        labelZh: '通知中心',
        requestName: KitRequests.notificationCentre,
        iconName: 'bell.fill',
      ),
      KitActionSpec(
        id: 'panel.settings',
        category: KitActionCategory.panel,
        labelEn: 'Desktop Settings',
        labelZh: '桌面设置',
        requestName: KitRequests.settings,
        iconName: 'gearshape',
      ),
      KitActionSpec(
        id: 'panel.about',
        category: KitActionCategory.panel,
        labelEn: 'About This System',
        labelZh: '关于本机',
        requestName: KitRequests.about,
        iconName: 'info.circle',
      ),
      KitActionSpec(
        id: 'panel.clipboard',
        category: KitActionCategory.panel,
        labelEn: 'Clipboard History',
        labelZh: '剪贴板历史',
        requestName: KitRequests.clipboard,
        iconName: 'doc.on.clipboard',
      ),
      KitActionSpec(
        id: 'panel.widgets',
        category: KitActionCategory.panel,
        labelEn: 'Edit Widgets',
        labelZh: '编辑小组件',
        requestName: KitRequests.widgetGallery,
        iconName: 'square.grid.2x2',
      ),
      KitActionSpec(
        id: 'panel.search',
        category: KitActionCategory.panel,
        labelEn: 'Search / Launcher',
        labelZh: '搜索 / 启动器',
        requestName: KitRequests.search,
        iconName: 'magnifyingglass',
      ),
      KitActionSpec(
        id: 'omni_launcher.toggle',
        category: KitActionCategory.panel,
        labelEn: 'Toggle Omni Launcher',
        labelZh: '打开/关闭全域启动器',
        requestName: KitRequests.search,
        iconName: 'magnifyingglass',
      ),
      KitActionSpec(
        id: 'launchpad.toggle',
        category: KitActionCategory.panel,
        labelEn: 'Toggle Launchpad',
        labelZh: '打开/关闭启动台',
        iconName: 'square.grid.3x3',
      ),
      KitActionSpec(
        id: 'stage_manager.toggle',
        category: KitActionCategory.workspace,
        labelEn: 'Toggle Stage Manager',
        labelZh: '开关台前调度',
        iconName: 'sidebar.left',
      ),
      KitActionSpec(
        id: 'desktop.reveal',
        category: KitActionCategory.workspace,
        labelEn: 'Show Desktop',
        labelZh: '显示桌面',
        iconName: 'macwindow',
      ),
      KitActionSpec(
        id: 'desktop_icons.toggle',
        category: KitActionCategory.workspace,
        labelEn: 'Toggle Desktop File Icons',
        labelZh: '显示/隐藏桌面文件图标',
        iconName: 'square.grid.2x2',
      ),
      KitActionSpec(
        id: 'workspace.overview',
        category: KitActionCategory.workspace,
        labelEn: 'Workspace Overview',
        labelZh: '工作区概览',
        requestName: KitRequests.workspaceOverview,
        iconName: 'rectangle.stack',
      ),
      KitActionSpec(
        id: 'workspace.next',
        category: KitActionCategory.workspace,
        labelEn: 'Next Workspace',
        labelZh: '下一个工作区',
        requestName: KitRequests.nextWorkspace,
        iconName: 'chevron.right',
      ),
      KitActionSpec(
        id: 'workspace.prev',
        category: KitActionCategory.workspace,
        labelEn: 'Previous Workspace',
        labelZh: '上一个工作区',
        requestName: KitRequests.prevWorkspace,
        iconName: 'chevron.left',
      ),
      KitActionSpec(
        id: 'workspace.switch',
        category: KitActionCategory.workspace,
        labelEn: 'Switch Workspace',
        labelZh: '切换工作区',
        iconName: 'rectangle.3.group',
        requiresArg: true,
      ),
      KitActionSpec(
        id: 'system.wifi_toggle',
        category: KitActionCategory.system,
        labelEn: 'Toggle Wi-Fi',
        labelZh: '开关 Wi-Fi',
        iconName: 'wifi',
      ),
      KitActionSpec(
        id: 'system.bluetooth_toggle',
        category: KitActionCategory.system,
        labelEn: 'Toggle Bluetooth',
        labelZh: '开关蓝牙',
        iconName: 'bluetooth',
      ),
      KitActionSpec(
        id: 'system.caffeine',
        category: KitActionCategory.system,
        labelEn: 'Toggle Caffeine',
        labelZh: '切换防休眠',
        requestName: KitRequests.caffeine,
        iconName: 'cup.and.saucer',
      ),
      KitActionSpec(
        id: 'system.dnd',
        category: KitActionCategory.system,
        labelEn: 'Toggle Do Not Disturb',
        labelZh: '切换勿扰模式',
        requestName: KitRequests.dnd,
        iconName: 'moon',
      ),
      KitActionSpec(
        id: 'system.toggle_island',
        category: KitActionCategory.system,
        labelEn: 'Toggle Dynamic Island',
        labelZh: '切换灵动岛',
        requestName: KitRequests.toggleIsland,
        iconName: 'capsule',
      ),
      KitActionSpec(
        id: 'system.toggle_bar_autohide',
        category: KitActionCategory.system,
        labelEn: 'Toggle Bar Auto-hide',
        labelZh: '切换顶栏自动隐藏',
        requestName: KitRequests.toggleBarAutoHide,
        iconName: 'menubar.rectangle',
      ),
      KitActionSpec(
        id: 'system.toggle_tray_fold',
        category: KitActionCategory.system,
        labelEn: 'Toggle Tray Fold',
        labelZh: '切换托盘收纳',
        requestName: KitRequests.toggleTrayFold,
        iconName: 'chevron.down',
      ),
      KitActionSpec(
        id: 'system.toggle_tray_always_hidden',
        category: KitActionCategory.system,
        labelEn: 'Toggle Always-Hidden Tray Items',
        labelZh: '切换始终隐藏托盘项',
        requestName: KitRequests.toggleTrayAlwaysHidden,
        iconName: 'eye.slash',
      ),
      KitActionSpec(
        id: 'system.edit_mode',
        category: KitActionCategory.system,
        labelEn: 'Edit Desktop Layout',
        labelZh: '编辑桌面布局',
        requestName: KitRequests.editDesktopMode,
        iconName: 'slider.horizontal.3',
      ),
      KitActionSpec(
        id: 'system.power_profile',
        category: KitActionCategory.system,
        labelEn: 'Set Power Profile',
        labelZh: '设置电源模式',
        iconName: 'bolt.circle',
        requiresArg: true,
      ),
      KitActionSpec(
        id: 'system.power_performance',
        category: KitActionCategory.system,
        labelEn: 'High Power Mode',
        labelZh: '高性能模式',
        iconName: 'flame',
      ),
      KitActionSpec(
        id: 'system.power_balanced',
        category: KitActionCategory.system,
        labelEn: 'Balanced Power Mode',
        labelZh: '平衡电源模式',
        iconName: 'gauge',
      ),
      KitActionSpec(
        id: 'system.power_saver',
        category: KitActionCategory.system,
        labelEn: 'Low Power Mode',
        labelZh: '省电模式',
        iconName: 'leaf',
      ),
      KitActionSpec(
        id: 'system.dark_mode',
        category: KitActionCategory.system,
        labelEn: 'Toggle Dark Mode',
        labelZh: '切换深色模式',
        iconName: 'circle.lefthalf.filled',
      ),
      KitActionSpec(
        id: 'system.night_light',
        category: KitActionCategory.system,
        labelEn: 'Toggle Night Light',
        labelZh: '切换夜览模式',
        iconName: 'sun.max',
      ),
      KitActionSpec(
        id: 'system.lock',
        category: KitActionCategory.system,
        labelEn: 'Lock Screen',
        labelZh: '锁定屏幕',
        iconName: 'lock',
      ),
      KitActionSpec(
        id: 'system.volume_up',
        category: KitActionCategory.system,
        labelEn: 'Volume Up',
        labelZh: '调高音量',
        iconName: 'speaker.wave.2',
      ),
      KitActionSpec(
        id: 'system.volume_down',
        category: KitActionCategory.system,
        labelEn: 'Volume Down',
        labelZh: '调低音量',
        iconName: 'speaker.wave.1',
      ),
      KitActionSpec(
        id: 'system.volume_mute',
        category: KitActionCategory.system,
        labelEn: 'Toggle Mute',
        labelZh: '切换静音',
        iconName: 'speaker.slash',
      ),
      KitActionSpec(
        id: 'system.volume_adjust',
        category: KitActionCategory.system,
        labelEn: 'Adjust Volume (+/-)',
        labelZh: '增减系统音量',
        iconName: 'speaker.wave.2',
        requiresArg: true,
      ),
      KitActionSpec(
        id: 'system.volume_set',
        category: KitActionCategory.system,
        labelEn: 'Set Volume (%)',
        labelZh: '设置系统音量',
        iconName: 'speaker.wave.3',
        requiresArg: true,
      ),
      KitActionSpec(
        id: 'system.brightness_adjust',
        category: KitActionCategory.system,
        labelEn: 'Adjust Brightness (+/-)',
        labelZh: '增减屏幕亮度',
        iconName: 'sun.max',
        requiresArg: true,
      ),
      KitActionSpec(
        id: 'system.brightness_set',
        category: KitActionCategory.system,
        labelEn: 'Set Brightness (%)',
        labelZh: '设置屏幕亮度',
        iconName: 'sun.max.fill',
        requiresArg: true,
      ),
      KitActionSpec(
        id: 'capture.region',
        category: KitActionCategory.system,
        labelEn: 'Screenshot: Region',
        labelZh: '区域截图',
        iconName: 'camera',
      ),
      KitActionSpec(
        id: 'capture.full',
        category: KitActionCategory.system,
        labelEn: 'Screenshot: Full Screen',
        labelZh: '全屏截图',
        iconName: 'camera.fill',
      ),
      KitActionSpec(
        id: 'capture.color_picker',
        category: KitActionCategory.system,
        labelEn: 'Color Picker',
        labelZh: '屏幕取色器',
        iconName: 'eyedropper',
      ),
      KitActionSpec(
        id: 'media.play_pause',
        category: KitActionCategory.system,
        labelEn: 'Play / Pause Media',
        labelZh: '播放 / 暂停媒体',
        iconName: 'playpause',
      ),
      KitActionSpec(
        id: 'media.next',
        category: KitActionCategory.system,
        labelEn: 'Next Track',
        labelZh: '下一曲',
        iconName: 'forward.end',
      ),
      KitActionSpec(
        id: 'media.prev',
        category: KitActionCategory.system,
        labelEn: 'Previous Track',
        labelZh: '上一曲',
        iconName: 'backward.end',
      ),
      KitActionSpec(
        id: 'dock.toggle_visibility',
        category: KitActionCategory.dock,
        labelEn: 'Toggle Dock Visibility',
        labelZh: '切换程序坞显示方式',
        requestName: KitRequests.toggleDockVisibility,
        iconName: 'dock.rectangle',
      ),
      KitActionSpec(
        id: 'dock.toggle_autohide',
        category: KitActionCategory.dock,
        labelEn: 'Toggle Dock Auto-hide',
        labelZh: '切换程序坞自动隐藏',
        requestName: KitRequests.toggleDockAutoHide,
        iconName: 'dock.arrow.down.rectangle',
      ),
      KitActionSpec(
        id: 'dock.open_menu',
        category: KitActionCategory.dock,
        labelEn: 'Open Dock Menu',
        labelZh: '打开程序坞菜单',
        requestName: KitRequests.openDockMenu,
        iconName: 'list.bullet',
      ),
      KitActionSpec(
        id: 'dock.toggle_magnify',
        category: KitActionCategory.dock,
        labelEn: 'Toggle Dock Magnification',
        labelZh: '切换程序坞放大',
        requestName: KitRequests.toggleDockMagnify,
        iconName: 'plus.magnifyingglass',
      ),
      KitActionSpec(
        id: 'dock.toggle_pin',
        category: KitActionCategory.dock,
        labelEn: 'Pin / Unpin App on Dock',
        labelZh: '固定或取消固定到程序坞',
        iconName: 'pin',
        requiresArg: true,
      ),
      KitActionSpec(
        id: 'shell.preset',
        category: KitActionCategory.system,
        labelEn: 'Switch Shell Preset',
        labelZh: '切换外壳预设',
        iconName: 'sparkles',
        requiresArg: true,
      ),
      KitActionSpec(
        id: 'custom.command',
        category: KitActionCategory.custom,
        labelEn: 'Run Command',
        labelZh: '运行命令',
        iconName: 'terminal',
        requiresArg: true,
      ),
    ],
  );

  /// Maps legacy camelCase declarative module action ids to canonical
  /// dot-separated [KitActionSpec.id] values.
  static const Map<String, String> legacyAliases = <String, String>{
    'toggleDnd': 'system.dnd',
    'toggleWifi': 'system.wifi_toggle',
    'toggleBluetooth': 'system.bluetooth_toggle',
    'toggleCaffeine': 'system.caffeine',
    'toggleDarkMode': 'system.dark_mode',
    'toggleNightLight': 'system.night_light',
    'adjustVolume': 'system.volume_adjust',
    'setVolume': 'system.volume_set',
    'adjustBrightness': 'system.brightness_adjust',
    'setBrightness': 'system.brightness_set',
    'switchWorkspace': 'workspace.switch',
    'switchPreset': 'shell.preset',
    'mediaPlayPause': 'media.play_pause',
    'mediaNext': 'media.next',
    'mediaPrevious': 'media.prev',
    'screenshotRegion': 'capture.region',
    'screenshotFull': 'capture.full',
    'pickColor': 'capture.color_picker',
    'toggleControlCenter': 'panel.control_center',
    'toggleNotificationCenter': 'panel.notifications',
    'openSettings': 'panel.settings',
  };

  /// Returns the canonical action id for [id], resolving any legacy alias.
  static String normalizeId(String id) {
    final trimmed = id.trim();
    return legacyAliases[trimmed] ?? trimmed;
  }

  final Map<String, KitActionSpec> _specs = <String, KitActionSpec>{};
  final Map<String, KitActionHandler> _handlers = <String, KitActionHandler>{};
  final List<void Function()> _listeners = <void Function()>[];

  List<KitActionSpec> get specs => List<KitActionSpec>.unmodifiable(_specs.values);

  /// Registered action specs declaring a non-empty [KitActionSpec.defaultShortcut].
  List<KitActionSpec> get shortcutSpecs => List<KitActionSpec>.unmodifiable(
    _specs.values.where((spec) => (spec.defaultShortcut ?? '').trim().isNotEmpty),
  );

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  KitActionSpec? byId(String id) => _specs[normalizeId(id)];

  List<KitActionSpec> byCategory(KitActionCategory category) =>
      _specs.values.where((spec) => spec.category == category).toList();

  void registerSpec(KitActionSpec spec) {
    _specs[spec.id] = spec;
    _notify();
  }

  void unregisterSpec(String id) {
    if (_specs.remove(normalizeId(id)) != null) {
      _notify();
    }
  }

  void registerHandler(String id, KitActionHandler handler) {
    _handlers[normalizeId(id)] = handler;
  }

  /// Removes the handler for [id]. When [handler] is provided, removes it only
  /// if it matches the currently registered handler so late cleanups do not
  /// clobber newer registrations.
  void unregisterHandler(String id, [KitActionHandler? handler]) {
    final canonical = normalizeId(id);
    if (handler == null || identical(_handlers[canonical], handler)) {
      _handlers.remove(canonical);
    }
  }

  bool hasHandler(String id) => _handlers.containsKey(normalizeId(id));

  /// Executes [id] using only handlers/requests local to this registry
  /// (without delegating back to [shellActions], preventing recursive loops).
  Future<bool> invokeDirect(String id, {String? arg, int? monitorId}) async {
    final canonical = normalizeId(id);
    if (canonical.isEmpty) return false;
    final handler = _handlers[canonical];
    if (handler != null) {
      return await handler(arg, monitorId: monitorId);
    }
    final spec = _specs[canonical];
    final requestName = spec?.requestName;
    if (requestName != null && requestName.isNotEmpty) {
      KitRequests.send(requestName, monitorId: monitorId);
      return true;
    }
    return false;
  }

  /// Executes [id] using any registered local handler first, then checking the
  /// unified [shellActions] dispatcher (for the global [kitActions] singleton),
  /// and finally falling back to broadcasting its mapped [KitRequests] request.
  Future<bool> invoke(String id, {String? arg, int? monitorId}) async {
    final canonical = normalizeId(id);
    if (canonical.isEmpty) return false;
    final handler = _handlers[canonical];
    if (handler != null) {
      return await handler(arg, monitorId: monitorId);
    }
    if (identical(this, kitActions)) {
      final rawLine = arg == null || arg.trim().isEmpty
          ? canonical
          : '$canonical $arg';
      final env =
          ShellActionEnvelope.parseIpcCommand(rawLine) ??
          ShellActionEnvelope(id: canonical);
      final targetEnv = monitorId != null
          ? env.withDefaultTarget(ShellActionTarget(monitorId: monitorId))
          : env;
      if (shellActions.hasHandler(targetEnv.id)) {
        final res = await shellActions.dispatch(
          targetEnv,
          allowLegacyFallback: false,
        );
        return res.isOk;
      }
    }
    final spec = _specs[canonical];
    final requestName = spec?.requestName;
    if (requestName != null && requestName.isNotEmpty) {
      KitRequests.send(requestName, monitorId: monitorId);
      return true;
    }
    return false;
  }

  Future<bool> invokeBinding(KitActionBinding binding, {int? monitorId}) =>
      binding.isNone
          ? Future<bool>.value(false)
          : invoke(binding.actionId, arg: binding.arg, monitorId: monitorId);

  /// Parses an IPC command line into a [ShellActionEnvelope], supporting both
  /// plain arguments and JSON parameter objects (`action <id> {"k":v}`).
  ShellActionEnvelope? parseEnvelopeCommand(String raw) =>
      ShellActionEnvelope.parseIpcCommand(raw);

  /// Parses an IPC command line such as `action panel.control_center` or
  /// `custom.command notify-send hi` into a [KitActionBinding].
  KitActionBinding? parseCommand(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed == 'action') return null;
    if (trimmed.startsWith('action ')) {
      trimmed = trimmed.substring(7).trimLeft();
    } else if (trimmed.startsWith('action\t')) {
      trimmed = trimmed.substring(7).trimLeft();
    }
    if (trimmed.isEmpty) return null;
    final splitAt = trimmed.indexOf(RegExp(r'\s'));
    if (splitAt < 0) {
      return KitActionBinding(actionId: trimmed);
    }
    final id = trimmed.substring(0, splitAt).trim();
    final arg = trimmed.substring(splitAt + 1).trim();
    if (id.isEmpty) return null;
    return KitActionBinding(actionId: id, arg: arg.isEmpty ? null : arg);
  }
}

/// Global action registry instance shared across loaded shell plugins.
final KitActionRegistry kitActions = KitActionRegistry.withBuiltins();
