import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_icons.dart' show BarGlyph, BarIcons, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_layer.dart' show closeKitPanel;
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_flutter_sdk/models.dart' show DenialWindow;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show SessionPowerAction, sessionPowerProvider, shellControllerProvider;
import 'package:denial_services/clipboard_history.dart'
    show preferredClipboardImageMime;
import 'package:denial_services/clipboard_watch.dart'
    show barClipboardProvider, clipboardEntryDataProvider;
import 'package:denial_services/detached_run.dart'
    show spawnDetachedFireAndForget;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dux_theme.dart';

// ── 1. PowerMenuContent (1:1 from Modules/PowerMenu/PowerMenuContent.qml) ────

class _PowerActionEntry {
  const _PowerActionEntry({
    required this.id,
    required this.label,
    required this.zhLabel,
    required this.icon,
    required this.needsHold,
    this.dangerous = false,
  });

  final String id;
  final String label;
  final String zhLabel;
  final IconData icon;
  final bool needsHold;
  final bool dangerous;
}

const List<_PowerActionEntry> _kDuxPowerActions = <_PowerActionEntry>[
  _PowerActionEntry(
    id: 'lock',
    label: 'Lock',
    zhLabel: '锁定',
    icon: KitIcons.lock,
    needsHold: false,
  ),
  _PowerActionEntry(
    id: 'suspend',
    label: 'Suspend',
    zhLabel: '休眠',
    icon: BarIcons.moon,
    needsHold: true,
  ),
  _PowerActionEntry(
    id: 'logout',
    label: 'Logout',
    zhLabel: '注销',
    icon: KitIcons.arrowUp,
    needsHold: true,
  ),
  _PowerActionEntry(
    id: 'reboot',
    label: 'Reboot',
    zhLabel: '重启',
    icon: KitIcons.arrowClockwise,
    needsHold: true,
  ),
  _PowerActionEntry(
    id: 'poweroff',
    label: 'Power Off',
    zhLabel: '关机',
    icon: BarIcons.power,
    needsHold: true,
    dangerous: true,
  ),
  _PowerActionEntry(
    id: 'cancel',
    label: 'Close',
    zhLabel: '取消',
    icon: KitIcons.xmark,
    needsHold: false,
  ),
];

/// 1:1 translation of `Modules/PowerMenu/PowerMenuContent.qml`:
/// 3×2 grid with keyboard arrow navigation and hold-to-confirm progress fill
/// (`holdProgress`) for destructive actions (`poweroff`, `reboot`, `logout`, `suspend`).
class DuxPowerMenuPopout extends ConsumerStatefulWidget {
  const DuxPowerMenuPopout({required this.services, super.key});

  final ShellServices services;

  @override
  ConsumerState<DuxPowerMenuPopout> createState() => _DuxPowerMenuPopoutState();
}

class _DuxPowerMenuPopoutState extends ConsumerState<DuxPowerMenuPopout> {
  static const int _holdMs = 850;
  int _selectedIndex = 0;
  String _holdId = '';
  double _holdProgress = 0.0;
  bool _showHoldHint = false;
  Timer? _holdTimer;
  Timer? _hintTimer;

  @override
  void dispose() {
    _holdTimer?.cancel();
    _hintTimer?.cancel();
    super.dispose();
  }

  void _startHold(_PowerActionEntry entry) {
    if (!entry.needsHold) {
      _execute(entry.id);
      return;
    }
    _holdTimer?.cancel();
    setState(() {
      _holdId = entry.id;
      _holdProgress = 0.02;
      _showHoldHint = false;
    });
    const tick = Duration(milliseconds: 20);
    _holdTimer = Timer.periodic(tick, (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final next = (_holdProgress + tick.inMilliseconds / _holdMs).clamp(0.0, 1.0);
      setState(() => _holdProgress = next);
      if (next >= 1.0) {
        timer.cancel();
        final id = _holdId;
        _holdId = '';
        _holdProgress = 0.0;
        _execute(id);
      }
    });
  }

  void _cancelHold() {
    if (_holdId.isEmpty) return;
    final releasedEarly = _holdProgress > 0 && _holdProgress < 1.0;
    _holdTimer?.cancel();
    setState(() {
      _holdId = '';
      _holdProgress = 0.0;
      if (releasedEarly) _showHoldHint = true;
    });
    if (releasedEarly) {
      _hintTimer?.cancel();
      _hintTimer = Timer(const Duration(milliseconds: 1800), () {
        if (mounted) setState(() => _showHoldHint = false);
      });
    }
  }

  void _execute(String id) {
    closeKitPanel();
    if (id == 'cancel') return;
    final power = ref.read(sessionPowerProvider.notifier);
    final action = switch (id) {
      'lock' => SessionPowerAction.lock,
      'suspend' => SessionPowerAction.suspend,
      'logout' => SessionPowerAction.logout,
      'reboot' => SessionPowerAction.reboot,
      'poweroff' => SessionPowerAction.powerOff,
      _ => null,
    };
    if (action != null) {
      unawaited(power.request(action));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);

    return Focus(
      autofocus: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent) {
          if (event.logicalKey == LogicalKeyboardKey.escape) {
            closeKitPanel();
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
            setState(() => _selectedIndex = (_selectedIndex + 1) % _kDuxPowerActions.length);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
            setState(() => _selectedIndex = (_selectedIndex + _kDuxPowerActions.length - 1) % _kDuxPowerActions.length);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
            setState(() => _selectedIndex = (_selectedIndex + 3) % _kDuxPowerActions.length);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
            setState(() => _selectedIndex = (_selectedIndex + _kDuxPowerActions.length - 3) % _kDuxPowerActions.length);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.enter ||
              event.logicalKey == LogicalKeyboardKey.space) {
            if (_holdId.isEmpty) _startHold(_kDuxPowerActions[_selectedIndex]);
            return KeyEventResult.handled;
          }
        } else if (event is KeyUpEvent &&
            (event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.space)) {
          _cancelHold();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: DuxPopoutSurface(
        radius: 18,
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                BarGlyph(BarIcons.power, size: 15, color: c.primary),
                const SizedBox(width: 8),
                Text(
                  zh ? '电源与会话' : 'Power Menu',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: c.text,
                    decoration: TextDecoration.none,
                  ),
                ),
                const Spacer(),
                Text(
                  _showHoldHint
                      ? (zh ? '请长按以确认操作' : 'Hold to confirm')
                      : (zh ? '长按危险项确认' : 'Hold destructive actions'),
                  style: TextStyle(
                    fontSize: 11,
                    color: _showHoldHint ? c.warning : c.textMuted,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            GridView.count(
              shrinkWrap: true,
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.25,
              physics: const NeverScrollableScrollPhysics(),
              children: <Widget>[
                for (var i = 0; i < _kDuxPowerActions.length; i++)
                  _buildTile(c, zh, i, _kDuxPowerActions[i]),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTile(
    DuxThemeColors c,
    bool zh,
    int index,
    _PowerActionEntry entry,
  ) {
    final holding = _holdId == entry.id;
    final selected = _selectedIndex == index;
    final accent = entry.dangerous ? c.danger : c.primary;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) {
        setState(() => _selectedIndex = index);
        _startHold(entry);
      },
      onTapUp: (_) => _cancelHold(),
      onTapCancel: _cancelHold,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Container(
              decoration: BoxDecoration(
                color: c.popoutCardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: holding || selected
                      ? accent.withValues(alpha: 0.7)
                      : c.popoutBorder,
                  width: holding ? 1.5 : 1.0,
                ),
              ),
            ),
            if (holding)
              Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: _holdProgress,
                  heightFactor: 1.0,
                  child: ColoredBox(color: accent.withValues(alpha: 0.34)),
                ),
              ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                BarGlyph(entry.icon, size: 19, color: holding ? accent : c.text),
                const SizedBox(height: 6),
                Text(
                  zh ? entry.zhLabel : entry.label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: c.text,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── 2. FocusedWindowContextMenu (1:1 from FocusedWindowContextMenu.qml) ──────

class DuxFocusedWindowPopout extends ConsumerWidget {
  const DuxFocusedWindowPopout({
    required this.services,
    required this.window,
    super.key,
  });

  final ShellServices services;
  final DenialWindow? window;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final win = window;

    return DuxPopoutSurface(
      radius: 16,
      padding: const EdgeInsets.all(14),
      child: win == null
          ? Text(
              zh ? '当前无聚焦窗口' : 'No focused window',
              style: TextStyle(
                fontSize: 12.5,
                color: c.textMuted,
                decoration: TextDecoration.none,
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  win.title.isNotEmpty ? win.title : win.appId,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: c.text,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'App ID: ${win.appId.isEmpty ? "unknown" : win.appId}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: c.textMuted,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 12),
                _actionRow(
                  c,
                  icon: KitIcons.doc,
                  label: zh ? '复制 App ID' : 'Copy App ID',
                  onTap: () {
                    unawaited(Clipboard.setData(ClipboardData(text: win.appId)));
                    closeKitPanel();
                  },
                ),
                const SizedBox(height: 6),
                _actionRow(
                  c,
                  icon: KitIcons.doc,
                  label: zh ? '复制窗口标题' : 'Copy Window Title',
                  onTap: () {
                    unawaited(Clipboard.setData(ClipboardData(text: win.title)));
                    closeKitPanel();
                  },
                ),
                const SizedBox(height: 6),
                _actionRow(
                  c,
                  icon: KitIcons.minus,
                  label: zh ? '最小化窗口' : 'Minimize Window',
                  onTap: () {
                    services.minimizeWindow(win.windowId);
                    closeKitPanel();
                  },
                ),
                const SizedBox(height: 6),
                _actionRow(
                  c,
                  icon: KitIcons.xmark,
                  label: zh ? '关闭窗口' : 'Close Window',
                  danger: true,
                  onTap: () {
                    ref.read(shellControllerProvider.notifier).closeWindow(win);
                    closeKitPanel();
                  },
                ),
              ],
            ),
    );
  }

  Widget _actionRow(
    DuxThemeColors c, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool danger = false,
  }) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: c.popoutCardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: danger ? c.danger.withValues(alpha: 0.35) : c.popoutBorder,
        ),
      ),
      child: Row(
        children: <Widget>[
          BarGlyph(icon, size: 14, color: danger ? c.danger : c.text),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: danger ? c.danger : c.text,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    ),
  );
}

// ── 3. Notepad (1:1 from Modules/Notepad/{NotepadTabs,NotepadTextEditor}.qml) ─

class DuxNotepadPopout extends StatefulWidget {
  const DuxNotepadPopout({super.key});

  @override
  State<DuxNotepadPopout> createState() => _DuxNotepadPopoutState();
}

class _DuxNotepadPopoutState extends State<DuxNotepadPopout> {
  static const String _storeKey = 'duxNotepadTabs';
  late List<Map<String, String>> _tabs;
  int _activeIndex = 0;
  double _fontSize = 12.5;
  String? _savedPathHint;
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  Future<void> _exportNote() async {
    final home = Platform.environment['HOME'] ?? '/tmp';
    final dir = Directory('$home/Documents');
    try {
      if (!await dir.exists()) await dir.create(recursive: true);
      final title = (_tabs[_activeIndex]['title'] ?? 'note')
          .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final file = File('${dir.path}/dux_$title.md');
      await file.writeAsString(_controller.text);
      if (mounted) setState(() => _savedPathHint = '~/Documents/dux_$title.md');
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    final raw = kitStore.read()[_storeKey];
    _tabs = <Map<String, String>>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          _tabs.add(<String, String>{
            'title': item['title']?.toString() ?? 'Note',
            'body': item['body']?.toString() ?? '',
          });
        }
      }
    }
    if (_tabs.isEmpty) {
      _tabs.add(<String, String>{'title': 'Note 1', 'body': ''});
    }
    _controller = TextEditingController(text: _tabs[0]['body'] ?? '');
    _focusNode = FocusNode();
    _controller.addListener(_onEdited);
  }

  void _onEdited() {
    if (_activeIndex < 0 || _activeIndex >= _tabs.length) return;
    _tabs[_activeIndex]['body'] = _controller.text;
    kitStore.put(_storeKey, _tabs);
  }

  void _selectTab(int idx) {
    if (idx < 0 || idx >= _tabs.length) return;
    setState(() {
      _activeIndex = idx;
      _controller.text = _tabs[idx]['body'] ?? '';
    });
  }

  void _addTab() {
    setState(() {
      _tabs.add(<String, String>{
        'title': 'Note ${_tabs.length + 1}',
        'body': '',
      });
      _activeIndex = _tabs.length - 1;
      _controller.text = '';
    });
    kitStore.put(_storeKey, _tabs);
  }

  void _closeTab(int idx) {
    if (_tabs.length <= 1) return;
    setState(() {
      _tabs.removeAt(idx);
      _activeIndex = _activeIndex.clamp(0, _tabs.length - 1);
      _controller.text = _tabs[_activeIndex]['body'] ?? '';
    });
    kitStore.put(_storeKey, _tabs);
  }

  @override
  void dispose() {
    _controller.removeListener(_onEdited);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);

    return DuxPopoutSurface(
      height: 300,
      radius: 18,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (var i = 0; i < _tabs.length; i++) ...<Widget>[
                        GestureDetector(
                          onTap: () => _selectTab(i),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: i == _activeIndex
                                  ? c.primary.withValues(alpha: 0.22)
                                  : c.popoutCardBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: i == _activeIndex
                                    ? c.primary.withValues(alpha: 0.6)
                                    : c.popoutBorder,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  _tabs[i]['title'] ?? 'Note',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: i == _activeIndex
                                        ? c.primary
                                        : c.text,
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                                if (_tabs.length > 1) ...<Widget>[
                                  const SizedBox(width: 6),
                                  GestureDetector(
                                    onTap: () => _closeTab(i),
                                    child: BarGlyph(
                                      KitIcons.xmark,
                                      size: 10,
                                      color: c.textMuted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              ),
              GestureDetector(
                onTap: _addTab,
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: c.popoutCardBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: c.popoutBorder),
                  ),
                  child: Center(
                    child: BarGlyph(KitIcons.plus, size: 13, color: c.primary),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.popoutCardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.popoutBorder),
              ),
              child: Stack(
                children: <Widget>[
                  if (_controller.text.isEmpty)
                    Text(
                      zh ? '在这里记录临时便签，自动保存...' : 'Quick notes (auto-saved)...',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: c.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  EditableText(
                    controller: _controller,
                    focusNode: _focusNode,
                    maxLines: null,
                    expands: true,
                    style: TextStyle(
                      fontSize: _fontSize,
                      height: 1.45,
                      color: c.text,
                    ),
                    cursorColor: c.primary,
                    backgroundCursorColor: c.textMuted,
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Text(
                _savedPathHint != null
                    ? (zh ? '已保存 $_savedPathHint' : 'Saved $_savedPathHint')
                    : (zh
                          ? '${_controller.text.length} 字符  ${_controller.text.isEmpty ? 0 : _controller.text.split('\n').length} 行'
                          : '${_controller.text.length} chars  ${_controller.text.isEmpty ? 0 : _controller.text.split('\n').length} lines'),
                style: TextStyle(
                  fontSize: 10.5,
                  color: _savedPathHint != null ? c.primary : c.textMuted,
                  decoration: TextDecoration.none,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => setState(
                  () => _fontSize = (_fontSize - 1.0).clamp(10.5, 18.0),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Text(
                    'A-',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: c.textMuted,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
              GestureDetector(
                onTap: () => setState(
                  () => _fontSize = (_fontSize + 1.0).clamp(10.5, 18.0),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Text(
                    'A+',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: c.textMuted,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: () => unawaited(_exportNote()),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: c.popoutCardBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: c.popoutBorder),
                  ),
                  child: Text(
                    zh ? '导出' : 'Save',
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
        ],
      ),
    );
  }
}

// ── 4. ProcessList (1:1 from Modules/ProcessList/) ───────────────────────────

class _ProcEntry {
  const _ProcEntry({
    required this.pid,
    required this.name,
    required this.rssMb,
    required this.cpuTicks,
    required this.cpuPercent,
  });

  final int pid;
  final String name;
  final double rssMb;
  final int cpuTicks;
  final double cpuPercent;
}

class DuxProcessListPopout extends StatefulWidget {
  const DuxProcessListPopout({this.initialSort = 'cpu', super.key});

  final String initialSort;

  @override
  State<DuxProcessListPopout> createState() => _DuxProcessListPopoutState();
}

class _DuxProcessListPopoutState extends State<DuxProcessListPopout> {
  late String _sortBy;
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  List<_ProcEntry> _entries = const <_ProcEntry>[];
  Map<int, int> _prevProcTicks = const <int, int>{};
  int _prevTotalCpu = 0;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _sortBy = widget.initialSort;
    _refresh();
    _refreshTimer = Timer.periodic(
      const Duration(milliseconds: 1500),
      (_) => _refresh(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  int _readTotalCpuTicks() {
    try {
      final line = File('/proc/stat').readAsLinesSync().first;
      final parts = line.trim().split(RegExp(r'\s+')).skip(1);
      var sum = 0;
      for (final p in parts) {
        sum += int.tryParse(p) ?? 0;
      }
      return sum;
    } on Object {
      return 0;
    }
  }

  void _refresh() {
    final totalNow = _readTotalCpuTicks();
    final deltaTotal =
        (_prevTotalCpu > 0 && totalNow > _prevTotalCpu) ? totalNow - _prevTotalCpu : 0;
    final nextTicks = <int, int>{};
    final found = <_ProcEntry>[];
    final query = _searchCtrl.text.trim().toLowerCase();
    final cores = Platform.numberOfProcessors;

    try {
      final proc = Directory('/proc');
      if (proc.existsSync()) {
        for (final entity in proc.listSync(followLinks: false)) {
          if (entity is! Directory) continue;
          final base = entity.path.split('/').last;
          final pid = int.tryParse(base);
          if (pid == null) continue;
          try {
            final stat = File('${entity.path}/stat').readAsStringSync();
            final lp = stat.indexOf('(');
            final rp = stat.lastIndexOf(')');
            if (lp < 0 || rp <= lp) continue;
            final name = stat.substring(lp + 1, rp);
            final rest = stat.substring(rp + 2).trim().split(RegExp(r'\s+'));
            if (rest.length < 22) continue;
            final utime = int.tryParse(rest[11]) ?? 0;
            final stime = int.tryParse(rest[12]) ?? 0;
            final ticks = utime + stime;
            nextTicks[pid] = ticks;
            final prev = _prevProcTicks[pid];
            final pct = (deltaTotal > 0 && prev != null && ticks >= prev)
                ? ((ticks - prev) / deltaTotal) * 100.0 * cores
                : 0.0;
            if (query.isNotEmpty &&
                !name.toLowerCase().contains(query) &&
                !'$pid'.contains(query)) {
              continue;
            }
            final rssPages = int.tryParse(rest[21]) ?? 0;
            found.add(
              _ProcEntry(
                pid: pid,
                name: name,
                rssMb: rssPages * 4.0 / 1024.0,
                cpuTicks: ticks,
                cpuPercent: pct,
              ),
            );
          } on Object {
            continue;
          }
        }
      }
    } on Object {
      // Non-Linux host fallback.
    }

    _prevTotalCpu = totalNow;
    _prevProcTicks = nextTicks;

    found.sort((a, b) => switch (_sortBy) {
      'memory' => b.rssMb.compareTo(a.rssMb),
      'pid' => b.pid.compareTo(a.pid),
      'name' => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      _ => b.cpuPercent != a.cpuPercent
          ? b.cpuPercent.compareTo(a.cpuPercent)
          : b.rssMb.compareTo(a.rssMb),
    });

    if (mounted) {
      setState(() => _entries = found.take(12).toList(growable: false));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);

    return DuxPopoutSurface(
      radius: 18,
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(BarIcons.cpu, size: 15, color: c.primary),
              const SizedBox(width: 8),
              Text(
                zh ? '进程监控' : 'Processes',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
              const Spacer(),
              _sortChip(c, 'cpu', 'CPU%'),
              const SizedBox(width: 4),
              _sortChip(c, 'memory', 'RAM'),
              const SizedBox(width: 4),
              _sortChip(c, 'pid', 'PID'),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: c.popoutCardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.popoutBorder),
            ),
            child: Row(
              children: <Widget>[
                BarGlyph(BarIcons.search, size: 12, color: c.textMuted),
                const SizedBox(width: 7),
                Expanded(
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: <Widget>[
                      if (_searchCtrl.text.isEmpty)
                        Text(
                          zh ? '筛选进程名或 PID...' : 'Filter process or PID...',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: c.textMuted,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      EditableText(
                        controller: _searchCtrl,
                        focusNode: _searchFocus,
                        style: TextStyle(fontSize: 11.5, color: c.text),
                        cursorColor: c.primary,
                        backgroundCursorColor: c.popoutCardBg,
                        onChanged: (_) => _refresh(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          for (final p in _entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: c.popoutCardBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: c.text,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      child: Text(
                        '${p.cpuPercent.toStringAsFixed(1)}%',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: p.cpuPercent >= 25 ? c.warning : c.primary,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 52,
                      child: Text(
                        '${p.rssMb.toStringAsFixed(0)} MB',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 11,
                          color: c.textMuted,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () {
                        unawaited(
                          spawnDetachedFireAndForget(
                            'kill',
                            <String>['-TERM', '${p.pid}'],
                          ),
                        );
                        _refresh();
                      },
                      onSecondaryTap: () {
                        unawaited(
                          spawnDetachedFireAndForget(
                            'kill',
                            <String>['-KILL', '${p.pid}'],
                          ),
                        );
                        _refresh();
                      },
                      child: BarGlyph(KitIcons.xmark, size: 11, color: c.danger),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sortChip(DuxThemeColors c, String key, String label) {
    final active = _sortBy == key;
    return GestureDetector(
      onTap: () {
        setState(() => _sortBy = key);
        _refresh();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: active ? c.primary.withValues(alpha: 0.22) : c.popoutCardBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? c.primary.withValues(alpha: 0.6) : c.popoutBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: active ? c.primary : c.textMuted,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}

// ── 5. Standalone Dux Clipboard Popout ───────────────────────────────────────

class DuxClipboardPopout extends ConsumerStatefulWidget {
  const DuxClipboardPopout({super.key});

  @override
  ConsumerState<DuxClipboardPopout> createState() => _DuxClipboardPopoutState();
}

class _DuxClipboardPopoutState extends ConsumerState<DuxClipboardPopout> {
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final TextEditingController _editCtrl = TextEditingController();
  final FocusNode _editFocus = FocusNode();
  int? _editingId;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _editCtrl.dispose();
    _editFocus.dispose();
    super.dispose();
  }

  void _startEdit(int id, String initialText) {
    _editCtrl.text = initialText;
    setState(() => _editingId = id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editFocus.requestFocus();
    });
  }

  Future<void> _saveEdit() async {
    final text = _editCtrl.text;
    if (text.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: text));
    }
    if (mounted) setState(() => _editingId = null);
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final state = ref.watch(barClipboardProvider);
    final ctrl = ref.read(barClipboardProvider.notifier);
    final query = _searchCtrl.text.trim().toLowerCase();
    final filtered = state.entries.where((e) {
      if (query.isEmpty) return true;
      return e.preview.toLowerCase().contains(query) ||
          e.sourceAppId.toLowerCase().contains(query);
    }).toList();

    return DuxPopoutSurface(
      radius: 18,
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(KitIcons.clipboard, size: 15, color: c.primary),
              const SizedBox(width: 8),
              Text(
                zh ? '剪贴板历史' : 'Clipboard',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
              const Spacer(),
              if (state.entries.isNotEmpty)
                GestureDetector(
                  onTap: () => unawaited(ctrl.clear()),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(
                      zh ? '清空' : 'Clear',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: c.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: c.popoutCardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.popoutBorder),
            ),
            child: Row(
              children: <Widget>[
                BarGlyph(BarIcons.search, size: 12, color: c.textMuted),
                const SizedBox(width: 7),
                Expanded(
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: <Widget>[
                      if (_searchCtrl.text.isEmpty)
                        Text(
                          zh ? '搜索剪贴板记录...' : 'Search clipboard...',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: c.textMuted,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      EditableText(
                        controller: _searchCtrl,
                        focusNode: _searchFocus,
                        style: TextStyle(fontSize: 11.5, color: c.text),
                        cursorColor: c.primary,
                        backgroundCursorColor: c.popoutCardBg,
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: DuxBarMetrics.defaultSpatialCurve,
            alignment: Alignment.topCenter,
            child: _editingId == null
                ? const SizedBox.shrink()
                : _buildInlineEditor(c, zh),
          ),
          const SizedBox(height: 8),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: Text(
                  zh ? '暂无剪贴板记录' : 'Clipboard history is empty',
                  style: TextStyle(
                    fontSize: 12,
                    color: c.textMuted,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (final entry in filtered.take(15))
                      _buildEntryRow(c, zh, ctrl, entry),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInlineEditor(DuxThemeColors c, bool zh) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: c.popoutCardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.primary.withValues(alpha: 0.55)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              zh ? '编辑剪贴板文本' : 'Edit Clipboard Entry',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: c.primary,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48, maxHeight: 110),
              child: SingleChildScrollView(
                child: EditableText(
                  controller: _editCtrl,
                  focusNode: _editFocus,
                  maxLines: null,
                  style: TextStyle(fontSize: 12, color: c.text, height: 1.35),
                  cursorColor: c.primary,
                  backgroundCursorColor: c.popoutCardBg,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                GestureDetector(
                  onTap: () => setState(() => _editingId = null),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Text(
                      zh ? '取消' : 'Cancel',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: c.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () => unawaited(_saveEdit()),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: c.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      zh ? '保存并复制' : 'Save & Copy',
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
          ],
        ),
      ),
    );
  }

  Widget _buildEntryRow(
    DuxThemeColors c,
    bool zh,
    dynamic ctrl,
    dynamic entry,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: GestureDetector(
        onTap: () async {
          if (await ctrl.activate(entry.id) as bool) {
            closeKitPanel();
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: (entry.active as bool)
                ? c.primary.withValues(alpha: 0.16)
                : c.popoutCardBg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: (entry.active as bool)
                  ? c.primary.withValues(alpha: 0.55)
                  : c.popoutBorder,
            ),
          ),
          child: Row(
            children: <Widget>[
              if (entry.isImage as bool) ...<Widget>[
                _DuxClipboardImageThumb(entry: entry),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      (entry.preview as String).trim().isNotEmpty
                          ? (entry.preview as String).trim()
                          : ((entry.isImage as bool)
                                ? (zh ? '[图片]' : '[Image]')
                                : '(empty)'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: c.text,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    if ((entry.sourceAppId as String).isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        entry.sourceAppId as String,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: c.textMuted,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (!(entry.isImage as bool))
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _startEdit(
                    entry.id as int,
                    entry.preview as String,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: BarGlyph(
                      KitIcons.sliderHorizontal3,
                      size: 11.5,
                      color: _editingId == (entry.id as int)
                          ? c.primary
                          : c.textMuted,
                    ),
                  ),
                ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => unawaited(ctrl.togglePinned(entry) as Future<void>),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: BarGlyph(
                    KitIcons.lockFill,
                    size: 11.5,
                    color: (entry.pinned as bool) ? c.primary : c.textMuted,
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => unawaited(ctrl.delete(entry.id) as Future<void>),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: BarGlyph(
                    KitIcons.xmark,
                    size: 10.5,
                    color: c.danger,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DuxClipboardImageThumb extends ConsumerWidget {
  const _DuxClipboardImageThumb({required this.entry});

  final dynamic entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(context);
    final mime = preferredClipboardImageMime(entry.mimeTypes as List<String>);
    final bytes = mime == null
        ? null
        : ref
              .watch(
                clipboardEntryDataProvider((
                  itemId: entry.id as int,
                  mimeType: mime,
                )),
              )
              .value
              ?.bytes;

    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: c.popoutBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.popoutBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: bytes != null
          ? Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true)
          : Center(
              child: BarGlyph(
                KitIcons.paintbrushFill,
                size: 14,
                color: c.textMuted,
              ),
            ),
    );
  }
}
