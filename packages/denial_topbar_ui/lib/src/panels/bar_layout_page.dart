part of 'bar_settings_panel.dart';

/// Maps symbolic `KitPart.iconName` identifiers to Flutter [IconData].
IconData _iconForPartName(String? name) => switch (name?.toLowerCase()) {
  'macwindow' || 'window' => BarIcons.macwindow,
  'rectangle.stack' || 'taskbar' => BarIcons.rectangleStack,
  'eye.slash' || 'privacy' || 'mic' => BarIcons.eyeSlash,
  'cup.and.saucer' || 'caffeine' => Icons.coffee_rounded,
  'cpu' || 'vitals' => BarIcons.cpu,
  'play.fill' || 'play' || 'media' => BarIcons.playFill,
  'waveform' || 'spectrum' => Icons.graphic_eq_rounded,
  'doc.on.clipboard' || 'clipboard' => BarIcons.clipboard,
  'clock' || 'time' => BarIcons.clock,
  'wifi' => BarIcons.wifi,
  'bluetooth' => BarIcons.bluetooth,
  'speaker.wave.3.fill' || 'volume' || 'speaker' || 'audio' =>
    BarIcons.speaker3Fill,
  'battery.full' || 'battery' => BarIcons.batteryFull,
  'globe' || 'network' => BarIcons.globe,
  'magnifyingglass' || 'search' => BarIcons.search,
  'bell.fill' || 'bell' || 'notifications' => BarIcons.bellFill,
  'gearshape' || 'gear' || 'settings' => BarIcons.gear,
  'folder' || 'storage' => BarIcons.folder,
  'trash' => BarIcons.trash,
  'terminal' => Icons.terminal_rounded,
  'bolt' || 'power' => BarIcons.boltFill,
  'sun' || 'brightness' || 'weather' => BarIcons.sunMaxFill,
  'moon' => BarIcons.moonFill,
  'calendar' => BarIcons.calendar,
  'display' || 'monitor' => BarIcons.display,
  'paintbrush' || 'color' => BarIcons.paintbrushFill,
  'lock' => BarIcons.lockFill,
  'doc' || 'note' => BarIcons.doc,
  'camera' => BarIcons.camera,
  'timer' || 'stopwatch' => BarIcons.timer,
  _ => BarIcons.squareGrid,
};

/// What the settings call each part, and the glyph beside the name.
(String, IconData) _partInfo(String id) {
  final item = BarPart.statusItemOf(id);
  if (item != null) {
    return _BarSettingsPanelState._statusItems[item] ??
        (item, BarIcons.circleFill);
  }
  switch (id) {
    case 'dock.launcher':
      return ('Launcher', BarIcons.grid);
    case 'dock.stacks':
      return ('Folders and files', BarIcons.folder);
    case 'dock.trash':
      return ('Trash', BarIcons.trash);
    case 'dock.divider':
      return ('Separator', BarIcons.minus);
    case BarPart.system:
      return ('System menu', BarIcons.circleFill);
    case BarPart.workspaces:
      return ('Workspaces', BarIcons.squareGrid);
    case BarPart.app:
      return ('Application name', BarIcons.macwindow);
    case BarPart.windowTitle:
      return ('Window Title', BarIcons.macwindow);
    case BarPart.taskbar:
      return ('Taskbar', BarIcons.rectangleStack);
    case BarPart.island:
      return ('Dynamic Island', BarIcons.capsuleFill);
    case BarPart.clock:
      return ('Clock', BarIcons.clock);
    case BarPart.privacy:
      return ('Privacy', BarIcons.eyeSlash);
    case BarPart.caffeine:
      return ('Caffeine', Icons.coffee_rounded);
    case BarPart.vitals:
      return ('System Vitals', BarIcons.cpu);
    case BarPart.media:
      return ('Now Playing', BarIcons.playFill);
    case BarPart.spectrum:
      return ('Audio Spectrum', Icons.graphic_eq_rounded);
    case BarPart.clipboard:
      return ('Clipboard', BarIcons.clipboard);
    case BarPart.status:
      return ('Status items', BarIcons.rectangle3);
    case BarPart.spacer:
      return ('Flexible space', BarIcons.resize);
    case BarPart.fixedSpacer:
      return ('Fixed space', BarIcons.resize);
    case BarPart.separator:
      return ('Separator', BarIcons.minus);
    case BarPart.gap:
      return ('Gap', BarIcons.ellipsis);
  }
  final registered = kitParts[id];
  if (registered != null) {
    final label = (registered.label?.trim().isNotEmpty ?? false)
        ? registered.label!.trim()
        : id;
    return (label, _iconForPartName(registered.iconName));
  }
  return (id, BarIcons.squareGrid);
}

const List<String> _zoneNames = <String>['Start', 'Centre', 'End'];
const List<String> _dockZoneKeys = <String>['leading', 'trailing'];

/// The layout & style page: bar position & auto-hide, zone part drag board,
/// shape, and measures (Dock zones now live cleanly inside `shell.dock#content`).
class _LayoutPage extends ConsumerStatefulWidget {
  const _LayoutPage({required this.settings, required this.save});

  final BarSettings settings;
  final _Save save;

  @override
  ConsumerState<_LayoutPage> createState() => _LayoutPageState();
}

class _LayoutPageState extends ConsumerState<_LayoutPage> {
  (int, int)? _picked;
  int _target = 2;

  final List<GlobalKey> _groupKeys = <GlobalKey>[GlobalKey(), GlobalKey()];
  final List<List<GlobalKey>> _rowKeys = <List<GlobalKey>>[
    <GlobalKey>[for (var zone = 0; zone < BarZones.count; zone++) GlobalKey()],
    <GlobalKey>[GlobalKey(), GlobalKey()],
  ];
  final Map<(int, int, int), GlobalKey> _chipKeys =
      <(int, int, int), GlobalKey>{};

  int _dragGroup = 0;
  (int, int)? _dragged;
  Rect _dragBox = Rect.zero;
  Offset _dragFrom = Offset.zero;
  Offset _dragBy = Offset.zero;
  (int, int)? _drop;
  Rect? _caret;

  BarSettings get _s => widget.settings;

  GlobalKey _chipKey(int group, int zone, int at) =>
      _chipKeys.putIfAbsent((group, zone, at), GlobalKey.new);

  void _pruneChipKeys({BarZones? barZones, List<List<String>>? dockZones}) {
    final active = <(int, int, int)>{};
    final bar = barZones ?? _s.zones;
    final barLists = <List<String>>[bar.start, bar.center, bar.end];
    for (var z = 0; z < barLists.length; z++) {
      for (var i = 0; i < barLists[z].length; i++) {
        active.add((0, z, i));
      }
    }
    final dock = dockZones ?? _dockZones;
    if (dock != null) {
      for (var z = 0; z < dock.length; z++) {
        for (var i = 0; i < dock[z].length; i++) {
          active.add((1, z, i));
        }
      }
    }
    _chipKeys.removeWhere((k, _) => !active.contains(k));
  }

  List<List<String>>? _zonesOf(int group) => group == 0
      ? <List<String>>[_s.zones.start, _s.zones.center, _s.zones.end]
      : _dockZones;

  Rect? _boxOf(int group, GlobalKey key) {
    final frame = _groupKeys[group].currentContext?.findRenderObject();
    final box = key.currentContext?.findRenderObject();
    if (frame is! RenderBox || box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero, ancestor: frame) & box.size;
  }

  void _dragStart(int group, int zone, int at, Offset global) {
    final box = _boxOf(group, _chipKey(group, zone, at));
    if (box == null) return;
    setState(() {
      if (group == 0) {
        _picked = (zone, at);
      }
      _dragGroup = group;
      _dragged = (zone, at);
      _dragBox = box;
      _dragFrom = global;
      _dragBy = Offset.zero;
      _drop = null;
      _caret = null;
    });
  }

  void _dragMove(Offset global) {
    final dragged = _dragged;
    final group = _dragGroup;
    final frame = _groupKeys[group].currentContext?.findRenderObject();
    if (dragged == null || frame is! RenderBox) return;
    final zones = _zonesOf(group);
    if (zones == null || dragged.$2 >= zones[dragged.$1].length) {
      return _dragEnd(false);
    }
    final at = frame.globalToLocal(global);
    final rows = <Rect>[
      for (final key in _rowKeys[group]) _boxOf(group, key) ?? Rect.zero,
    ];
    final island = group == 0 && zones[dragged.$1][dragged.$2] == BarPart.island;
    final zone = island
        ? 1
        : PartDrop.zone(<(double, double)>[
            for (final row in rows) (row.top, row.bottom),
          ], at.dy);
    final chips = <Rect>[
      for (var i = 0; i < zones[zone].length; i++)
        _boxOf(group, _chipKey(group, zone, i)) ?? Rect.zero,
    ];
    final slot = PartDrop.slot(
      <PartBox>[
        for (final chip in chips)
          (
            left: chip.left,
            top: chip.top,
            right: chip.right,
            bottom: chip.bottom,
          ),
      ],
      at.dx,
      at.dy,
    );
    final Rect caret;
    if (chips.isEmpty) {
      caret = Rect.fromLTWH(rows[zone].left + 64, rows[zone].top + 8, 2, 26);
    } else if (slot < chips.length) {
      caret = Rect.fromLTWH(
        chips[slot].left - 4,
        chips[slot].top,
        2,
        chips[slot].height,
      );
    } else {
      caret = Rect.fromLTWH(
        chips.last.right + 2,
        chips.last.top,
        2,
        chips.last.height,
      );
    }
    setState(() {
      _dragBy = global - _dragFrom;
      _drop = (zone, slot);
      _caret = caret;
    });
  }

  void _dragEnd(bool land) {
    final dragged = _dragged;
    final drop = _drop;
    if (dragged == null) return;
    final group = _dragGroup;
    (int, int)? landed;
    VoidCallback? store;
    if (land && drop != null) {
      if (group == 0) {
        final zones = _s.zones;
        final (moved, zone, at) = PartDrop.moved(
          zones,
          dragged.$1,
          dragged.$2,
          drop.$1,
          drop.$2,
        );
        landed = (zone, at);
        if (moved != zones) store = () => _setZones(moved);
      } else {
        final zones = _dockZones;
        if (zones != null) {
          final (moved, zone, at) = PartDrop.movedIn(
            zones,
            dragged.$1,
            dragged.$2,
            drop.$1,
            drop.$2,
          );
          landed = (zone, at);
          if ((zone, at) != dragged) store = () => _setDockZones(moved);
        }
      }
    }
    setState(() {
      if (landed != null && group == 0) {
        _picked = landed;
      }
      _dragged = null;
      _drop = null;
      _caret = null;
    });
    store?.call();
  }

  Widget _carried(int group, int zone, int at, Widget chip) => GestureDetector(
    supportedDevices: const <PointerDeviceKind>{PointerDeviceKind.mouse},
    onPanStart: (d) => _dragStart(group, zone, at, d.globalPosition),
    onPanUpdate: (d) => _dragMove(d.globalPosition),
    onPanEnd: (_) => _dragEnd(true),
    onPanCancel: () => _dragEnd(false),
    child: GestureDetector(
      supportedDevices: const <PointerDeviceKind>{
        PointerDeviceKind.touch,
        PointerDeviceKind.stylus,
      },
      onLongPressStart: (d) => _dragStart(group, zone, at, d.globalPosition),
      onLongPressMoveUpdate: (d) => _dragMove(d.globalPosition),
      onLongPressEnd: (_) => _dragEnd(true),
      onLongPressCancel: () => _dragEnd(false),
      child: KeyedSubtree(
        key: _chipKey(group, zone, at),
        child: AnimatedOpacity(
          duration: KitMotion.duration(context, KitMotion.fill),
          opacity: _dragGroup == group && _dragged == (zone, at) ? 0.35 : 1,
          child: chip,
        ),
      ),
    ),
  );

  List<Widget> _dragLayer(int group, ShellThemeData theme) {
    final dragged = _dragged;
    final zones = _zonesOf(group);
    if (dragged == null ||
        _dragGroup != group ||
        zones == null ||
        dragged.$2 >= zones[dragged.$1].length) {
      return const <Widget>[];
    }
    final caret = _caret;
    return <Widget>[
      if (caret != null)
        Positioned.fromRect(
          rect: caret,
          child: IgnorePointer(
            child: ColoredBox(color: KitStyle.of(context).accent(theme)),
          ),
        ),
      Positioned(
        left: _dragBox.left + _dragBy.dx,
        top: _dragBox.top + _dragBy.dy,
        child: IgnorePointer(
          child: _PartChip(
            id: zones[dragged.$1][dragged.$2],
            selected: true,
            onTap: () {},
          ),
        ),
      ),
    ];
  }

  void _shellChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellSurfaceRuntime.dockRuntime().addListener(_shellChanged);
    shellSurfaceRuntime.barModeState.addListener(_shellChanged);
    kitParts.addListener(_shellChanged);
    kitPreset.addListener(_shellChanged);
    kitPresets.addListener(_shellChanged);
  }

  @override
  void didUpdateWidget(covariant _LayoutPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.zones != widget.settings.zones) {
      _pruneChipKeys(barZones: widget.settings.zones);
    }
  }

  @override
  void dispose() {
    shellSurfaceRuntime.dockRuntime().removeListener(_shellChanged);
    shellSurfaceRuntime.barModeState.removeListener(_shellChanged);
    kitParts.removeListener(_shellChanged);
    kitPreset.removeListener(_shellChanged);
    kitPresets.removeListener(_shellChanged);
    _chipKeys.clear();
    super.dispose();
  }

  List<List<String>>? get _dockZones {
    final layout = shellSurfaceRuntime.dockRuntime().layout;
    if (layout == null) return null;
    return <List<String>>[
      for (final key in _dockZoneKeys)
        <String>[
          for (final id in layout[key] as List? ?? const <Object?>[])
            if (id is String) id,
        ],
    ];
  }

  void _setDockZones(List<List<String>> zones) {
    _pruneChipKeys(dockZones: zones);
    shellSurfaceRuntime.dockRuntime().apply(
      <String, Object?>{_dockZoneKeys[0]: zones[0], _dockZoneKeys[1]: zones[1]},
    );
  }

  void _setZones(BarZones zones, {bool island = false}) {
    _pruneChipKeys(barZones: zones);
    final hasIsland = zones.contains(BarPart.island);
    widget.save(
      (s) => s.copyWith(
        zones: zones,
        islandEnabled: island ? true : (!hasIsland ? false : null),
      ),
    );
  }

  void _move(int by) {
    final picked = _picked;
    if (picked == null) return;
    final zones = _s.zones;
    final (zone, at) = picked;
    final inside = at + by >= 0 && at + by < zones.zone(zone).length;
    final (next, toZone, toAt) = inside
        ? zones.shifted(zone, at, by)
        : zones.carried(zone, at, by);
    if (next == zones) return;
    setState(() => _picked = (toZone, toAt));
    _setZones(next);
  }

  void _remove() {
    final picked = _picked;
    if (picked == null) return;
    setState(() => _picked = null);
    final next = _s.zones.removedAt(picked.$1, picked.$2);
    _setZones(next);
  }

  void _add(String id) {
    final reg = kitParts[id];
    if (!BarPart.known(id) && reg != null) {
      BarPart.registerPart(id, repeatable: !reg.single);
    }
    final zone = id == BarPart.island ? 1 : _target;
    final next = _s.zones.inserted(zone, id);
    setState(() => _picked = (zone, next.zone(zone).lastIndexOf(id)));
    _setZones(next, island: id == BarPart.island);
    final dock = _dockZones;
    final repeatable = reg != null ? !reg.single : BarPart.repeats(id);
    if (dock != null &&
        !repeatable &&
        dock.any((zone) => zone.contains(id))) {
      for (final zone in dock) {
        zone.remove(id);
      }
      _setDockZones(dock);
    }
  }

  static Map<String, Object?> _compactPartOptions(
    KitPart part,
    Map<String, Object?> next,
  ) {
    final defaults = part.resolveOptions();
    final overrides = <String, Object?>{};
    for (final entry in next.entries) {
      if (!_optionValuesMatch(entry.value, defaults[entry.key])) {
        overrides[entry.key] = entry.value;
      }
    }
    return overrides;
  }

  static bool _optionValuesMatch(Object? a, Object? b) {
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (a[i] != b[i]) return false;
      }
      return true;
    }
    return a == b;
  }

  void _refresh(VoidCallback fn) => setState(fn);

  @override
  Widget build(BuildContext context) => _buildLayoutBody(context);
}
