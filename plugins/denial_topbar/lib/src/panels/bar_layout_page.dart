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
    case BarPart.separator:
      return ('Separator', BarIcons.minus);
    case BarPart.gap:
      return ('Gap', BarIcons.ellipsis);
  }
  final customModule = kitCustomBarModules.byId(id);
  if (customModule != null) {
    return (
      customModule.label,
      customModule.iconName != null
          ? _iconForPartName(customModule.iconName)
          : BarIcons.capsuleFill,
    );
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
const List<String> _dockZoneNames = <String>['Before', 'After'];
const List<String> _dockZoneKeys = <String>['leading', 'trailing'];

/// The layout & style page: bar position & auto-hide, zone part drag board,
/// shape, measures, and cross-plugin shared Dock parts.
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

  (int, int)? _dockPicked;
  int _dockTarget = 1;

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
      } else {
        _dockPicked = (zone, at);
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
      if (landed != null) {
        if (group == 0) {
          _picked = landed;
        } else {
          _dockPicked = landed;
        }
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
    if (kitCustomBarModules.all.isEmpty &&
        widget.settings.customBarModules.isNotEmpty) {
      kitCustomBarModules.loadJson(
        widget.settings.customBarModules,
        notify: false,
      );
    }
    kitDock.addListener(_shellChanged);
    kitBarMode.addListener(_shellChanged);
    kitParts.addListener(_shellChanged);
    kitCustomBarModules.addListener(_shellChanged);
    kitPreset.addListener(_shellChanged);
    kitPresets.addListener(_shellChanged);
  }

  @override
  void didUpdateWidget(covariant _LayoutPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.zones != widget.settings.zones) {
      _pruneChipKeys(barZones: widget.settings.zones);
    }
    if (oldWidget.settings.customBarModules !=
        widget.settings.customBarModules) {
      kitCustomBarModules.loadJson(
        widget.settings.customBarModules,
        notify: false,
      );
    }
  }

  @override
  void dispose() {
    kitDock.removeListener(_shellChanged);
    kitBarMode.removeListener(_shellChanged);
    kitParts.removeListener(_shellChanged);
    kitCustomBarModules.removeListener(_shellChanged);
    kitPreset.removeListener(_shellChanged);
    kitPresets.removeListener(_shellChanged);
    _chipKeys.clear();
    super.dispose();
  }

  List<List<String>>? get _dockZones {
    final layout = kitDock.layout;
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
    kitDock.apply(
      <String, Object?>{_dockZoneKeys[0]: zones[0], _dockZoneKeys[1]: zones[1]},
    );
  }

  void _dockMove(int by) {
    final picked = _dockPicked;
    final zones = _dockZones;
    if (picked == null || zones == null) return;
    final (zone, at) = picked;
    if (at >= zones[zone].length) return;
    final to = at + by;
    if (to >= 0 && to < zones[zone].length) {
      zones[zone].insert(to, zones[zone].removeAt(at));
      setState(() => _dockPicked = (zone, to));
    } else {
      final target = zone + by;
      if (target < 0 || target > 1) return;
      final id = zones[zone].removeAt(at);
      final place = by > 0 ? 0 : zones[target].length;
      zones[target].insert(place, id);
      setState(() => _dockPicked = (target, place));
    }
    _setDockZones(zones);
  }

  void _dockRemove() {
    final picked = _dockPicked;
    final zones = _dockZones;
    if (picked == null || zones == null) return;
    if (picked.$2 >= zones[picked.$1].length) return;
    zones[picked.$1].removeAt(picked.$2);
    setState(() => _dockPicked = null);
    _setDockZones(zones);
  }

  void _dockAdd(String id) {
    final zones = _dockZones;
    if (zones == null) return;
    if (kitParts[id]?.single ?? true) {
      for (final zone in zones) {
        zone.remove(id);
      }
    }
    zones[_dockTarget].add(id);
    setState(() => _dockPicked = (_dockTarget, zones[_dockTarget].length - 1));
    _setDockZones(zones);
    if (kitBarModeInForce == KitBarMode.shown &&
        !BarPart.repeats(id) &&
        _s.zones.contains(id)) {
      setState(() => _picked = null);
      _setZones(_s.zones.without(id));
    }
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
      setState(() => _dockPicked = null);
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

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final s = _s;
    final save = widget.save;
    final zones = s.zones;
    final strip = s.shape == BarShape.strip;
    final plated = s.ground != BarGround.none;

    var picked = _picked;
    if (picked != null && picked.$2 >= zones.zone(picked.$1).length) {
      picked = null;
    }
    final pickedId = picked == null ? null : zones.zone(picked.$1)[picked.$2];
    final pickedPart = pickedId == null ? null : kitParts[pickedId];

    final dockLayout = kitDock.layout;
    final dockZones = _dockZones;
    var dockPicked = _dockPicked;
    if (dockPicked != null &&
        (dockZones == null ||
            dockPicked.$2 >= dockZones[dockPicked.$1].length)) {
      dockPicked = null;
    }
    final dockPickedId = dockPicked == null || dockZones == null
        ? null
        : dockZones[dockPicked.$1][dockPicked.$2];
    final dockPalette = <String>[
      if (dockZones != null)
        for (final id in kitParts.idsFor(KitHostKind.dock))
          if (!(kitParts[id]?.single ?? true) ||
              !dockZones.any((zone) => zone.contains(id)))
            id,
    ];

    final candidateIds = <String>[
      ...BarPart.all,
      for (final part in kitParts.partsFor(KitHostKind.bar))
        if (!BarPart.all.contains(part.id)) part.id,
      for (final raw in s.customBarModules)
        if (KitCustomBarModuleDef.fromJson(raw) case final def?)
          if (!BarPart.all.contains(def.id)) def.id,
      for (final def in kitCustomBarModules.all)
        if (!BarPart.all.contains(def.id)) def.id,
    ];
    final seenCandidates = <String>{};
    final uniqueCandidates = <String>[
      for (final id in candidateIds)
        if (seenCandidates.add(id)) id,
    ];
    final palette = <String>[
      for (final id in uniqueCandidates)
        if (id != BarPart.gap &&
            (() {
              final reg = kitParts[id];
              final single = reg != null ? reg.single : !BarPart.repeats(id);
              return !single ||
                  !zones.contains(id) ||
                  (id == BarPart.island && !s.islandEnabled);
            })())
          id,
    ];

    Widget choice<T>(
      String label,
      T value,
      List<(T, String)> options,
      ValueChanged<T> set, {
      bool enabled = true,
      String? why,
    }) => KitSettingsFieldCell(
      label: label,
      meta: !enabled ? why : null,
      enabled: enabled,
      child: KitSegmentedControl<T>(
        value: value,
        enabled: enabled,
        options: <KitSegmentOption<T>>[
          for (final (option, text) in options)
            KitSegmentOption<T>(value: option, label: text),
        ],
        onChanged: set,
      ),
    );

    final shapeModified =
        s.shape != BarSettings.defaults.shape ||
        s.cap != BarSettings.defaults.cap ||
        s.partPill != BarSettings.defaults.partPill ||
        s.barHeight != null ||
        s.ground != BarSettings.defaults.ground ||
        s.groundTint != BarSettings.defaults.groundTint ||
        s.groundOpacity != BarSettings.defaults.groundOpacity ||
        s.cornerRadius != BarSettings.defaults.cornerRadius ||
        s.borderWidth != BarSettings.defaults.borderWidth ||
        s.borderColour != BarSettings.defaults.borderColour;

    final measuresModified =
        s.textScale != BarSettings.defaults.textScale ||
        s.partGap != BarSettings.defaults.partGap ||
        s.edgeMargin != BarSettings.defaults.edgeMargin ||
        s.endInset != null ||
        s.contentPadding != BarSettings.defaults.contentPadding ||
        s.concaveEdge != BarSettings.defaults.concaveEdge ||
        s.barCompactMode != BarSettings.defaults.barCompactMode;

    final positionModified =
        s.barSide != BarSide.auto ||
        s.barAutoHideMode != BarAutoHideMode.never ||
        s.barRevealDelayMs != BarMetric.barRevealDelayMs ||
        s.barHideDelayMs != BarMetric.barHideDelayMs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsSection(
          title: context.tr('Position & Visibility'),
          resetLabel: positionModified ? context.tr('Reset') : null,
          onReset: positionModified
              ? () => save(
                  (s) => s.copyWith(
                    barSide: BarSide.auto,
                    barAutoHideMode: BarAutoHideMode.never,
                    autoHideDelayMs: barAutoHideDelayDefault,
                    barRevealDelayMs: BarMetric.barRevealDelayMs,
                    barHideDelayMs: BarMetric.barHideDelayMs,
                  ),
                )
              : null,
          note: context.tr(
            'The bar slides away and returns when the pointer or a finger touches its strip at the screen edge. Windows keep that strip free.',
          ),
          children: <Widget>[
            KitSettingsSegmentedRow<BarSide>(
              label: context.tr('Screen edge'),
              value: s.barSide,
              options: <KitSegmentOption<BarSide>>[
                KitSegmentOption<BarSide>(
                  value: BarSide.auto,
                  label: context.tr('Auto'),
                ),
                KitSegmentOption<BarSide>(
                  value: BarSide.top,
                  label: context.tr('Top'),
                ),
                KitSegmentOption<BarSide>(
                  value: BarSide.bottom,
                  label: context.tr('Bottom'),
                ),
                KitSegmentOption<BarSide>(
                  value: BarSide.left,
                  label: context.tr('Left'),
                ),
                KitSegmentOption<BarSide>(
                  value: BarSide.right,
                  label: context.tr('Right'),
                ),
              ],
              onChanged: (side) => save((s) => s.copyWith(barSide: side)),
            ),
            KitSettingsSegmentedRow<BarAutoHideMode>(
              label: context.tr('Auto-hide mode'),
              expanded: true,
              value: s.barAutoHideMode,
              options: <KitSegmentOption<BarAutoHideMode>>[
                KitSegmentOption<BarAutoHideMode>(
                  value: BarAutoHideMode.never,
                  label: context.tr('Never'),
                ),
                KitSegmentOption<BarAutoHideMode>(
                  value: BarAutoHideMode.always,
                  label: context.tr('Always'),
                ),
                KitSegmentOption<BarAutoHideMode>(
                  value: BarAutoHideMode.dodgeActive,
                  label: context.tr('Dodge active'),
                ),
                KitSegmentOption<BarAutoHideMode>(
                  value: BarAutoHideMode.dodgeMaximized,
                  label: context.tr('Dodge maximized'),
                ),
                KitSegmentOption<BarAutoHideMode>(
                  value: BarAutoHideMode.dodgeAll,
                  label: context.tr('Dodge all'),
                ),
              ],
              onChanged: (mode) =>
                  save((s) => s.copyWith(barAutoHideMode: mode)),
            ),
            KitSettingsPair(
              first: KitSettingsSlider(
                label: context.tr('Reveal delay'),
                enabled: s.autoHide,
                note: s.autoHide
                    ? null
                    : context.tr('Enable an auto-hide mode above first.'),
                value: s.barRevealDelayMs.toDouble(),
                min: BarMetric.barRevealDelayMsMin.toDouble(),
                max: BarMetric.barRevealDelayMsMax.toDouble(),
                step: 20,
                text: (v) => v.round() == 0
                    ? context.tr('None')
                    : context.tr('{} ms', v.round()),
                onChanged: (v) => save(
                  (s) => s.copyWith(
                    barRevealDelayMs: v.round(),
                    autoHideDelayMs: clampAutoHideDelay(v),
                  ),
                ),
              ),
              second: KitSettingsSlider(
                label: context.tr('Hide delay'),
                enabled: s.autoHide,
                note: s.autoHide
                    ? null
                    : context.tr('Enable an auto-hide mode above first.'),
                value: s.barHideDelayMs.toDouble(),
                min: BarMetric.barHideDelayMsMin.toDouble(),
                max: BarMetric.barHideDelayMsMax.toDouble(),
                step: 50,
                text: (v) => context.tr('{} ms', v.round()),
                onChanged: (v) =>
                    save((s) => s.copyWith(barHideDelayMs: v.round())),
              ),
            ),
          ],
        ),
        Stack(
          key: _groupKeys[0],
          clipBehavior: Clip.none,
          children: <Widget>[
            KitSettingsSection(
              title: context.tr('Parts'),
              note: context.tr(
                'Drag a part to where it should sit; by touch, press and hold it first. Or pick a part, then move it along the bar with the arrows; at the end of a zone it goes on into the next. With pointed ends, a separator starts a new segment.',
              ),
              children: <Widget>[
                for (var zone = 0; zone < BarZones.count; zone++)
                  Padding(
                    key: _rowKeys[0][zone],
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(
                          width: 56,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Text(
                              context.tr(_zoneNames[zone]),
                              style: KitSettingsType.caption(context),
                            ),
                          ),
                        ),
                        Expanded(
                          child: zones.zone(zone).isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 5),
                                  child: Text(
                                    context.tr('Empty'),
                                    style: KitSettingsType.note(context),
                                  ),
                                )
                              : Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: <Widget>[
                                    for (
                                      var at = 0;
                                      at < zones.zone(zone).length;
                                      at++
                                    )
                                      _carried(
                                        0,
                                        zone,
                                        at,
                                        _PartChip(
                                          id: zones.zone(zone)[at],
                                          selected: picked == (zone, at),
                                          dimmed:
                                              zones.zone(zone)[at] ==
                                                  BarPart.island &&
                                              !s.islandEnabled,
                                          onTap: () => setState(
                                            () => _picked = picked == (zone, at)
                                                ? null
                                                : (zone, at),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                        ),
                      ],
                    ),
                  ),
                KitSettingsRow(
                  label: pickedId == null
                      ? context.tr('No part picked')
                      : context.tr(_partInfo(pickedId).$1),
                  enabled: pickedId != null,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      _SmallIconButton(
                        icon: Icons.chevron_left_rounded,
                        onTap: () => _move(-1),
                      ),
                      const SizedBox(width: 6),
                      _SmallIconButton(
                        icon: Icons.chevron_right_rounded,
                        onTap: () => _move(1),
                      ),
                      const SizedBox(width: 6),
                      KitSettingsButton(
                        label: context.tr('Remove'),
                        danger: true,
                        onTap: _remove,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              context.tr('Add to'),
                              style: KitSettingsType.rowLabel(context),
                            ),
                          ),
                          KitSegmentedControl<int>(
                            value: _target,
                            options: <KitSegmentOption<int>>[
                              for (var zone = 0; zone < BarZones.count; zone++)
                                KitSegmentOption<int>(
                                  value: zone,
                                  label: context.tr(_zoneNames[zone]),
                                ),
                            ],
                            onChanged: (zone) => setState(() => _target = zone),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          for (final id in palette)
                            _PartChip(id: id, add: true, onTap: () => _add(id)),
                        ],
                      ),
                    ],
                  ),
                ),
                if (s.explicitZones != null)
                  KitSettingsRow(
                    label: context.tr('Follow the switches on the other pages'),
                    trailing: KitSettingsButton(
                      label: context.tr('Reset'),
                      onTap: () {
                        setState(() => _picked = null);
                        save((s) => s.copyWith(zones: null));
                      },
                    ),
                  ),
              ],
            ),
            ..._dragLayer(0, theme),
          ],
        ),
        if (pickedId != null && pickedPart != null && pickedPart.hasOptions)
          KitOptionsEditor(
            title: context.tr(
              'Part options: {}',
              context.tr(_partInfo(pickedId).$1),
            ),
            note: pickedPart.description.isEmpty
                ? null
                : context.tr(pickedPart.description),
            schema: pickedPart.optionsSchema,
            defaults: pickedPart.defaultOptions,
            values: s.partOptionsFor(pickedId),
            onReset: s.partOptionsFor(pickedId).isNotEmpty
                ? () => save(
                    (cur) => cur.withPartOptions(
                      pickedId,
                      const <String, Object?>{},
                    ),
                  )
                : null,
            onChanged: (next) => save(
              (cur) => cur.withPartOptions(
                pickedId,
                _compactPartOptions(pickedPart, next),
              ),
            ),
          ),
        if (pickedId != null &&
            pickedId != BarPart.spacer &&
            pickedId != BarPart.gap &&
            pickedId != BarPart.separator)
          KitPartGesturesEditor(
            partLabel: context.tr(_partInfo(pickedId).$1),
            gestures: KitPartGestures.fromJson(
              s.partOptionsFor(pickedId)['gestures'],
            ),
            onChanged: (nextGestures) => save((cur) {
              final nextMap = Map<String, Object?>.of(
                cur.partOptionsFor(pickedId),
              );
              if (nextGestures.hasAny) {
                nextMap['gestures'] = nextGestures.toJson();
              } else {
                nextMap.remove('gestures');
              }
              return cur.withPartOptions(pickedId, nextMap);
            }),
          ),
        KitMonitorOverridesEditor(
          surface: 'bar',
          outputs: <({String name, bool isMain})>[
            for (final out
                in ref.watch(displayLayoutProvider)?.outputs ?? const [])
              if (!out.inputOnly)
                (
                  name: out.name,
                  isMain:
                      ref.read(displayLayoutProvider)?.mainOutput?.monitorId ==
                      out.monitorId,
                ),
          ],
        ),
        const KitContextMenuActionsEditor(surface: 'bar'),
        KitSettingsSection(
          title: context.tr('Shape'),
          onReset: shapeModified
              ? () => save(
                  (s) => s.copyWith(
                    shape: BarSettings.defaults.shape,
                    cap: BarSettings.defaults.cap,
                    partPill: BarSettings.defaults.partPill,
                    barHeight: null,
                    ground: BarSettings.defaults.ground,
                    groundTint: BarSettings.defaults.groundTint,
                    groundOpacity: BarSettings.defaults.groundOpacity,
                    cornerRadius: BarSettings.defaults.cornerRadius,
                    borderWidth: BarSettings.defaults.borderWidth,
                    borderColour: BarSettings.defaults.borderColour,
                  ),
                )
              : null,
          children: <Widget>[
            KitSettingsPair(
              first: choice<BarShape>(
                context.tr('Shape'),
                s.shape,
                <(BarShape, String)>[
                  (BarShape.strip, context.tr('Strip')),
                  (BarShape.floating, context.tr('Floating')),
                  (BarShape.islands, context.tr('Islands')),
                ],
                (v) => save((s) => s.copyWith(shape: v)),
              ),
              second: choice<BarCap>(
                context.tr('Ends'),
                s.cap,
                <(BarCap, String)>[
                  (BarCap.round, context.tr('Round')),
                  (BarCap.square, context.tr('Square')),
                  (BarCap.arrow, context.tr('Pointed')),
                ],
                (v) => save((s) => s.copyWith(cap: v)),
                enabled: !strip,
                why: context.tr('Floating shapes only'),
              ),
            ),
            KitSettingsPair(
              first: choice<BarPartPill>(
                context.tr('Part pills'),
                s.partPill,
                <(BarPartPill, String)>[
                  (BarPartPill.none, context.tr('None')),
                  (BarPartPill.uniform, context.tr('Uniform')),
                  (BarPartPill.tinted, context.tr('Tinted')),
                  (BarPartPill.split, context.tr('Split')),
                ],
                (v) => save((s) => s.copyWith(partPill: v)),
              ),
              second: KitSettingsSlider(
                label: context.tr('Bar height'),
                value: s.barHeight ?? 28,
                min: BarMetric.barHeightMin,
                max: BarMetric.barHeightMax,
                step: 1,
                text: (v) =>
                    s.barHeight == null ? context.tr('Auto') : '${v.round()} px',
                resetLabel: context.tr('Auto'),
                onReset: s.barHeight != null
                    ? () => save((s) => s.copyWith(barHeight: null))
                    : null,
                onChanged: (v) => save((s) => s.copyWith(barHeight: v)),
              ),
            ),
            KitSettingsPair(
              first: choice<BarGround>(
                context.tr('Background'),
                s.ground,
                <(BarGround, String)>[
                  (BarGround.none, context.tr('None')),
                  (BarGround.plate, context.tr('Plate')),
                  (BarGround.glass, context.tr('Glass')),
                ],
                (v) => save((s) => s.copyWith(ground: v)),
              ),
              second: choice<BarInkMode>(
                context.tr('Bar foreground'),
                s.inkMode,
                <(BarInkMode, String)>[
                  (BarInkMode.auto, context.tr('Auto')),
                  (BarInkMode.light, context.tr('Light')),
                  (BarInkMode.dark, context.tr('Dark')),
                ],
                (v) => save((s) => s.copyWith(inkMode: v)),
              ),
            ),
            KitSettingsPair(
              first: choice<BarGroundTint>(
                context.tr('Colour from'),
                s.groundTint,
                <(BarGroundTint, String)>[
                  (BarGroundTint.wallpaper, context.tr('Wallpaper')),
                  (BarGroundTint.panel, context.tr('Theme')),
                  (BarGroundTint.accent, context.tr('Accent')),
                ],
                (v) => save((s) => s.copyWith(groundTint: v)),
                enabled: plated,
                why: context.tr('Needs a background'),
              ),
              second: KitSettingsSlider(
                label: context.tr('Background opacity'),
                value: s.groundOpacity,
                min: BarMetric.opacityMin,
                max: BarMetric.opacityMax,
                step: 0.05,
                text: _percent,
                enabled: plated,
                note: plated ? null : context.tr('Needs a background'),
                onChanged: (v) => save((s) => s.copyWith(groundOpacity: v)),
              ),
            ),
            KitSettingsSlider(
              label: context.tr('Corner radius'),
              value: s.cornerRadius,
              min: BarMetric.cornerRadiusMin,
              max: BarMetric.cornerRadiusMax,
              enabled: !strip && s.cap == BarCap.round,
              note: !strip && s.cap == BarCap.round
                  ? null
                  : (strip
                        ? context.tr('Floating shapes only')
                        : context.tr('Round ends only')),
              onChanged: (v) => save((s) => s.copyWith(cornerRadius: v)),
            ),
            KitSettingsPair(
              first: KitSettingsSlider(
                label: context.tr('Border width'),
                value: s.borderWidth,
                min: BarMetric.borderWidthMin,
                max: BarMetric.borderWidthMax,
                step: 0.2,
                enabled: plated,
                note: plated ? null : context.tr('Needs a background'),
                onChanged: (v) => save((s) => s.copyWith(borderWidth: v)),
              ),
              second: choice<BarBorderColour>(
                context.tr('Border colour'),
                s.borderColour,
                <(BarBorderColour, String)>[
                  (BarBorderColour.ink, context.tr('Ink')),
                  (BarBorderColour.accent, context.tr('Accent')),
                ],
                (v) => save((s) => s.copyWith(borderColour: v)),
                enabled: plated && s.borderWidth > 0,
                why: plated
                    ? context.tr('Needs a border')
                    : context.tr('Needs a background'),
              ),
            ),
          ],
        ),
        KitSettingsSection(
          title: context.tr('Measures'),
          onReset: measuresModified
              ? () => save(
                  (s) => s.copyWith(
                    textScale: BarSettings.defaults.textScale,
                    partGap: BarSettings.defaults.partGap,
                    edgeMargin: BarSettings.defaults.edgeMargin,
                    endInset: null,
                    contentPadding: BarSettings.defaults.contentPadding,
                    concaveEdge: BarSettings.defaults.concaveEdge,
                    barCompactMode: BarSettings.defaults.barCompactMode,
                  ),
                )
              : null,
          children: <Widget>[
            KitSettingsPair(
              first: KitSettingsSlider(
                label: context.tr('Text size'),
                value: s.textScale,
                min: BarMetric.textScaleMin,
                max: BarMetric.textScaleMax,
                step: 0.05,
                text: _percent,
                onChanged: (v) => save((s) => s.copyWith(textScale: v)),
              ),
              second: KitSettingsSlider(
                label: context.tr('Space between parts'),
                value: s.partGap,
                min: BarMetric.partGapMin,
                max: BarMetric.partGapMax,
                onChanged: (v) => save((s) => s.copyWith(partGap: v)),
              ),
            ),
            KitSettingsPair(
              first: KitSettingsSlider(
                label: context.tr('Gap to the screen edge'),
                value: s.edgeMargin,
                min: BarMetric.edgeMarginMin,
                max: BarMetric.edgeMarginMax,
                enabled: !strip,
                note: strip ? context.tr('Floating shapes only') : null,
                onChanged: (v) => save((s) => s.copyWith(edgeMargin: v)),
              ),
              second: KitSettingsSlider(
                label: context.tr('Inset at both ends'),
                value: s.endInset ??
                    (strip ? BarTokens.insetLeft : BarTokens.insetFloating),
                min: BarMetric.endInsetMin,
                max: BarMetric.endInsetMax,
                onChanged: (v) => save((s) => s.copyWith(endInset: v)),
              ),
            ),
            KitSettingsSlider(
              label: context.tr('Padding inside the background'),
              value: s.contentPadding,
              min: BarMetric.contentPaddingMin,
              max: BarMetric.contentPaddingMax,
              onChanged: (v) => save((s) => s.copyWith(contentPadding: v)),
            ),
            KitSettingsToggle(
              label: context.tr('Compact bar spacing'),
              note: context.tr(
                'Tighter horizontal padding and spacing across bar pills.',
              ),
              value: s.barCompactMode,
              onChanged: (v) => save((s) => s.copyWith(barCompactMode: v)),
            ),
            KitSettingsToggle(
              label: context.tr('Concave bar corners'),
              value: s.concaveEdge,
              enabled: strip && plated,
              note: strip && plated
                  ? null
                  : context.tr('Strip with a background only'),
              onChanged: (v) => save((s) => s.copyWith(concaveEdge: v)),
            ),
          ],
        ),
        _CustomBarModulesSection(settings: s, save: save),
        if (dockZones != null && dockLayout != null)
          Stack(
            key: _groupKeys[1],
            clipBehavior: Clip.none,
            children: <Widget>[
              KitSettingsSection(
                title: context.tr('Dock parts'),
                note: context.tr(
                  'What sits before and after the applications. Parts of the bar placed here open their panels from the Dock. A part sits in one place: added here it leaves the bar, and added to the bar it leaves the Dock.',
                ),
                children: <Widget>[
                  for (var zone = 0; zone < 2; zone++)
                    Padding(
                      key: _rowKeys[1][zone],
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          SizedBox(
                            width: 56,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Text(
                                context.tr(_dockZoneNames[zone]),
                                style: KitSettingsType.caption(context),
                              ),
                            ),
                          ),
                          Expanded(
                            child: dockZones[zone].isEmpty
                                ? Padding(
                                    padding: const EdgeInsets.only(top: 5),
                                    child: Text(
                                      context.tr('Empty'),
                                      style: KitSettingsType.note(context),
                                    ),
                                  )
                                : Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: <Widget>[
                                      for (
                                        var at = 0;
                                        at < dockZones[zone].length;
                                        at++
                                      )
                                        _carried(
                                          1,
                                          zone,
                                          at,
                                          _PartChip(
                                            id: dockZones[zone][at],
                                            selected: dockPicked == (zone, at),
                                            dimmed:
                                                kitParts[dockZones[zone][at]] ==
                                                null,
                                            onTap: () => setState(
                                              () => _dockPicked =
                                                  dockPicked == (zone, at)
                                                  ? null
                                                  : (zone, at),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                          ),
                        ],
                      ),
                    ),
                  KitSettingsRow(
                    label: dockPickedId == null
                        ? context.tr('No part picked')
                        : context.tr(_partInfo(dockPickedId).$1),
                    enabled: dockPickedId != null,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _SmallIconButton(
                          icon: Icons.chevron_left_rounded,
                          onTap: () => _dockMove(-1),
                        ),
                        const SizedBox(width: 6),
                        _SmallIconButton(
                          icon: Icons.chevron_right_rounded,
                          onTap: () => _dockMove(1),
                        ),
                        const SizedBox(width: 6),
                        KitSettingsButton(
                          label: context.tr('Remove'),
                          danger: true,
                          onTap: _dockRemove,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                context.tr('Add to'),
                                style: KitSettingsType.rowLabel(context),
                              ),
                            ),
                            KitSegmentedControl<int>(
                              value: _dockTarget,
                              options: <KitSegmentOption<int>>[
                                for (var zone = 0; zone < 2; zone++)
                                  KitSegmentOption<int>(
                                    value: zone,
                                    label: context.tr(_dockZoneNames[zone]),
                                  ),
                              ],
                              onChanged: (zone) =>
                                  setState(() => _dockTarget = zone),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            for (final id in dockPalette)
                              _PartChip(
                                id: id,
                                add: true,
                                onTap: () => _dockAdd(id),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              ..._dragLayer(1, theme),
            ],
          ),
      ],
    );
  }
}

String _percent(double value) => '${(value * 100).round()}%';

class _SmallIconButton extends StatelessWidget {
  const _SmallIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(style.corner(8));
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: radius,
      child: Container(
        width: 32,
        height: 30,
        decoration: BoxDecoration(
          color: ink.withValues(alpha: dark ? 0.08 : 0.06),
          borderRadius: radius,
          border: Border.all(
            color: ink.withValues(alpha: dark ? 0.10 : 0.11),
          ),
        ),
        child: Icon(icon, size: 16, color: ink),
      ),
    );
  }
}

class _PartChip extends StatelessWidget {
  const _PartChip({
    required this.id,
    required this.onTap,
    this.selected = false,
    this.dimmed = false,
    this.add = false,
  });

  final String id;
  final VoidCallback onTap;
  final bool selected;
  final bool dimmed;
  final bool add;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final (label, icon) = _partInfo(id);
    final ink = selected ? style.onAccent(theme) : theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(style.corner(7));
    return Pressable(
      onTap: onTap,
      scale: 0.96,
      wash: !selected,
      shape: radius,
      child: AnimatedContainer(
        duration: KitMotion.duration(context, KitMotion.turn),
        curve: KitMotion.outCubic,
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: selected
              ? style.accent(theme)
              : theme.colors.textPrimary.withValues(
                  alpha: add ? (dark ? 0.05 : 0.04) : (dark ? 0.11 : 0.08),
                ),
          borderRadius: radius,
          border: Border.all(
            color: selected
                ? style.accent(theme)
                : theme.colors.textPrimary.withValues(
                    alpha: add ? (dark ? 0.12 : 0.14) : (dark ? 0.08 : 0.09),
                  ),
          ),
        ),
        child: Opacity(
          opacity: dimmed ? 0.45 : 1,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              BarGlyph(add ? BarIcons.plus : icon, size: 11, color: ink),
              const SizedBox(width: 5),
              Text(
                context.tr(label),
                maxLines: 1,
                style: KitSettingsType.button(
                  context,
                  color: ink,
                  weight: selected ? FontWeight.w600 : FontWeight.w400,
                ).copyWith(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PresetCard extends StatelessWidget {
  const _PresetCard({
    required this.preset,
    required this.selected,
    required this.modified,
    required this.onTap,
  });

  final ShellPreset preset;
  final bool selected;
  final bool modified;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final look = KitStyle.byId(preset.look);
    final ink = theme.colors.textPrimary;
    return Pressable(
      onTap: onTap,
      scale: Pressable.large,
      wash: !selected,
      shape: BorderRadius.circular(style.corner(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AnimatedContainer(
            duration: KitMotion.duration(context, KitMotion.turn),
            curve: KitMotion.outCubic,
            height: 58,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(style.corner(10)),
              border: Border.all(
                width: 2,
                color: selected
                    ? style.accent(theme)
                    : ink.withValues(alpha: 0),
              ),
            ),
            child: Builder(
              builder: (context) {
                final own = look.themed(theme);
                return CustomPaint(
                  painter: _BarSketch(
                    settings: BarSettings.defaults.withLayout(preset.bar),
                    look: look,
                    ink: own.colors.textPrimary,
                    surface: own.colors.surfaceContainer,
                    background: own.colors.background,
                    accent: look.accent(own),
                    corner: style.corner(6),
                    barMode: preset.barMode,
                    dock: preset.dock,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 5),
          Text(
            preset.group == ShellPresetGroup.user
                ? preset.label
                : context.tr(preset.label),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: KitSettingsType.caption(
              context,
              color: selected ? ink : theme.colors.textSecondary,
            ).copyWith(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
          if (modified)
            Text(
              context.tr('Modified'),
              textAlign: TextAlign.center,
              maxLines: 1,
              style: KitSettingsType.note(
                context,
                color: style.accent(theme),
              ).copyWith(fontSize: 10),
            ),
        ],
      ),
    );
  }
}

/// Miniature preview of a preset's bar (horizontal OR vertical left/right),
/// dock, and Control Centre panel in the preset's own palette and corners.
class _BarSketch extends CustomPainter {
  const _BarSketch({
    required this.settings,
    required this.look,
    required this.ink,
    required this.surface,
    required this.background,
    required this.accent,
    required this.corner,
    this.barMode = 'shown',
    this.dock = const <String, Object?>{},
  });

  final BarSettings settings;
  final KitStyle look;
  final Color ink;
  final Color surface;
  final Color background;
  final Color accent;
  final double corner;
  final String barMode;
  final Map<String, Object?> dock;

  static const double _dockHeight = 9;
  static const double _app = 5;
  static const double _bar = 10;
  static const double _gap = 2;

  static double _mark(String id) => switch (id) {
    BarPart.workspaces => 12,
    BarPart.app => 9,
    BarPart.windowTitle => 11,
    BarPart.taskbar => 12,
    BarPart.clock => 10,
    BarPart.status => 14,
    BarPart.vitals => 8,
    BarPart.media => 10,
    BarPart.spectrum => 9,
    BarPart.island => 14,
    BarPart.spacer => 5,
    BarPart.separator || BarPart.gap => 1,
    _ => 4,
  };

  static double _run(List<String> ids) => ids.isEmpty
      ? 0
      : ids.fold<double>(0, (sum, id) => sum + _mark(id)) +
            _gap * (ids.length - 1);

  @override
  void paint(Canvas canvas, Size size) {
    final s = settings;
    final cardRect = Offset.zero & size;
    final hasPalette = look.look.palette != null;
    canvas.drawRRect(
      RRect.fromRectAndRadius(cardRect, Radius.circular(corner)),
      Paint()
        ..color = hasPalette
            ? background.withValues(alpha: 0.80)
            : ink.withValues(alpha: 0.08),
    );
    canvas.clipRRect(
      RRect.fromRectAndRadius(cardRect, Radius.circular(corner)),
    );

    final shown = barMode == 'shown';
    final verticalLeft = shown && s.barSide == BarSide.left;
    final verticalRight = shown && s.barSide == BarSide.right;
    final strip = s.shape == BarShape.strip;
    final top = strip ? 0.0 : 3.0;
    final side = strip ? 0.0 : 4.0;
    final middle = top + _bar / 2;
    final arrow = s.cap == BarCap.arrow && !strip;
    final radius = strip || s.cap == BarCap.square
        ? 0.0
        : math.min(_bar / 2, s.cornerRadius * 0.36);
    final depth = barArrowDepth(_bar);
    final plate = s.ground == BarGround.none
        ? null
        : ink.withValues(alpha: 0.14 + 0.30 * s.groundOpacity);
    final alternate = accent.withValues(alpha: 0.75);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = s.borderColour == BarBorderColour.accent
          ? accent
          : ink.withValues(alpha: 0.35);

    if (verticalLeft || verticalRight) {
      const vWidth = 10.0;
      final vx = verticalLeft ? 0.0 : size.width - vWidth;
      final vRect = Rect.fromLTWH(vx, 0, vWidth, size.height);
      if (plate != null) {
        canvas.drawRect(vRect, Paint()..color = plate);
      }
      // Draw mini vertical dots/clock/status marks inside the vertical bar.
      final cx = vx + vWidth / 2;
      for (var i = 0; i < 3; i++) {
        canvas.drawCircle(
          Offset(cx, 7 + i * 6.5),
          i == 0 ? 2.2 : 1.5,
          Paint()..color = i == 0 ? accent : ink.withValues(alpha: 0.55),
        );
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx, size.height - 9),
            width: 4,
            height: 9,
          ),
          Radius.circular(2 * look.cornerScale),
        ),
        Paint()..color = ink.withValues(alpha: 0.65),
      );
      // Side panel next to the vertical bar.
      final panelLeft = verticalLeft ? vWidth + 4 : 5.0;
      final panel = Rect.fromLTRB(
        panelLeft,
        6,
        panelLeft + 34,
        size.height - 6,
      );
      _drawMiniPanel(canvas, panel, hasPalette);
      return;
    }

    void block(Rect rect, {BarSegmentEdges? edges, Color? fill}) {
      final colour = fill ?? plate;
      if (colour == null) return;
      final Path path;
      if (edges == null) {
        path = Path()
          ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
      } else {
        final points = barSegmentOutline(
          width: rect.width,
          height: rect.height,
          depth: depth,
          left: edges.left,
          right: edges.right,
        );
        path = Path()
          ..moveTo(rect.left + points.first.x, rect.top + points.first.y);
        for (final point in points.skip(1)) {
          path.lineTo(rect.left + point.x, rect.top + point.y);
        }
        path.close();
      }
      canvas.drawPath(path, Paint()..color = colour);
      if (s.borderWidth > 0) canvas.drawPath(path, line);
    }

    void marks(List<String> ids, double x) {
      for (final id in ids) {
        final width = _mark(id);
        if (id != BarPart.spacer && id != BarPart.gap) {
          final island = id == BarPart.island;
          final height = island ? 6.0 : (id == BarPart.separator ? 6.0 : 3.0);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x, middle - height / 2, width, height),
              Radius.circular(island ? 3 : 1.5 * look.cornerScale),
            ),
            Paint()
              ..color = island
                  ? const Color(0xff000000)
                  : ink.withValues(alpha: id == BarPart.separator ? 0.3 : 0.7),
          );
        }
        x += width + _gap;
      }
    }

    if (shown) {
      final zones = s.zones;
      final centre = s.showsIsland
          ? const <String>[BarPart.island]
          : <String>[
              for (final id in zones.center)
                if (id != BarPart.island) id,
            ];
      if (s.shape == BarShape.islands) {
        for (var zone = 0; zone < BarZones.count; zone++) {
          final ids = zone == 1 ? centre : zones.zone(zone);
          if (zone == 1 && s.showsIsland) {
            marks(ids, (size.width - _run(ids)) / 2);
            continue;
          }
          final runs = arrow
              ? BarZones.segments(ids)
              : <List<String>>[
                  if (ids.isNotEmpty) ids,
                ];
          if (runs.isEmpty) continue;
          final edges = arrow ? barZoneEdges(zone, runs.length) : null;
          double inset(int index, bool left) => edges == null
              ? 3
              : 2 +
                    barEdgeInset(
                      left ? edges[index].left : edges[index].right,
                      depth,
                    );
          final widths = <double>[
            for (var index = 0; index < runs.length; index++)
              _run(runs[index]) + inset(index, true) + inset(index, false),
          ];
          final total = widths.fold<double>(0, (sum, width) => sum + width);
          var x = switch (zone) {
            0 => side,
            1 => (size.width - total) / 2,
            _ => size.width - side - total,
          };
          for (var index = 0; index < runs.length; index++) {
            block(
              Rect.fromLTWH(x, top, widths[index], _bar),
              edges: edges?[index],
              fill: index.isOdd && plate != null ? alternate : null,
            );
            marks(runs[index], x + inset(index, true));
            x += widths[index];
          }
        }
      } else {
        block(
          Rect.fromLTWH(side, top, size.width - side * 2, _bar),
          edges: arrow ? const (left: BarEdge.point, right: BarEdge.point) : null,
        );
        final pad = side + (arrow ? depth : 0) + 3;
        marks(zones.start, pad);
        marks(centre, (size.width - _run(centre)) / 2);
        marks(zones.end, size.width - pad - _run(zones.end));
      }
    } else if (barMode == 'islandOnly') {
      marks(const <String>[
        BarPart.island,
      ], (size.width - _mark(BarPart.island)) / 2);
    }

    var dockTop = size.height;
    if (!shown) {
      List<String> ids(Object? value) => <String>[
        if (value is List)
          for (final id in value)
            if (id is String) id,
      ];
      double wide(String id) => BarPart.known(id) ? _mark(id) : 4;
      double run(List<String> parts) => parts.isEmpty
          ? 0
          : parts.fold<double>(0, (sum, id) => sum + wide(id)) +
                _gap * (parts.length - 1);
      final leading = ids(dock['leading']);
      final trailing = ids(dock['trailing']);
      const apps = 4;
      const appsRun = apps * _app + (apps - 1) * _gap;
      final edge = dock['shape'] == 'bar';
      final content =
          run(leading) +
          appsRun +
          run(trailing) +
          (leading.isEmpty ? 0 : 4) +
          (trailing.isEmpty ? 0 : 4);
      final body = edge
          ? Rect.fromLTWH(0, size.height - _dockHeight, size.width, _dockHeight)
          : Rect.fromCenter(
              center: Offset(size.width / 2, size.height - 3 - _dockHeight / 2),
              width: math.min(size.width - 8, content + 8),
              height: _dockHeight,
            );
      dockTop = body.top;
      final outline = RRect.fromRectAndRadius(
        body,
        Radius.circular(edge ? 0 : _dockHeight / 2 * look.cornerScale),
      );
      canvas.drawRRect(outline, Paint()..color = ink.withValues(alpha: 0.26));
      final centreY = body.center.dy;
      void parts(List<String> list, double x) {
        for (final id in list) {
          final width = wide(id);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x, centreY - 1.5, width, 3),
              Radius.circular(1.5 * look.cornerScale),
            ),
            Paint()..color = ink.withValues(alpha: 0.7),
          );
          x += width + _gap;
        }
      }

      void icons(double x) {
        for (var index = 0; index < apps; index++) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x, centreY - _app / 2, _app, _app),
              Radius.circular(1.5 * look.cornerScale),
            ),
            Paint()..color = index == 0 ? accent : ink.withValues(alpha: 0.5),
          );
          x += _app + _gap;
        }
      }

      final left = body.left + 4;
      final right = body.right - 4;
      if (edge) {
        parts(leading, left);
        parts(trailing, right - run(trailing));
        icons(
          dock['align'] == 'start'
              ? left + run(leading) + (leading.isEmpty ? 0 : 4)
              : (size.width - appsRun) / 2,
        );
      } else {
        var x = body.center.dx - content / 2;
        parts(leading, x);
        x += run(leading) + (leading.isEmpty ? 0 : 4);
        icons(x);
        x += appsRun + (trailing.isEmpty ? 0 : 4);
        parts(trailing, x);
      }
    }

    final panel = shown
        ? Rect.fromLTRB(
            size.width - 36,
            top + _bar + 4,
            size.width - 5,
            size.height - 5,
          )
        : Rect.fromLTRB(size.width - 36, 5, size.width - 5, dockTop - 3);
    _drawMiniPanel(canvas, panel, hasPalette);
  }

  void _drawMiniPanel(Canvas canvas, Rect panel, bool hasPalette) {
    final shape = RRect.fromRectAndRadius(
      panel,
      Radius.circular(5 * look.cornerScale),
    );
    canvas.drawRRect(
      shape,
      Paint()
        ..color = hasPalette
            ? surface.withValues(alpha: look.opaque ? 0.94 : 0.75)
            : ink.withValues(alpha: look.opaque ? 0.22 : 0.13),
    );
    final pillRect = Rect.fromLTWH(
      panel.left + 4,
      panel.top + 4,
      (panel.width - 8) * 0.58,
      5,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        pillRect,
        Radius.circular(2.5 * look.cornerScale),
      ),
      Paint()..color = accent,
    );
    final pillRect2 = Rect.fromLTWH(
      panel.left + 4,
      panel.top + 11.5,
      panel.width - 8,
      3.5,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        pillRect2,
        Radius.circular(1.75 * look.cornerScale),
      ),
      Paint()..color = ink.withValues(alpha: 0.22),
    );
    canvas.drawRRect(
      shape.deflate(look.borderFromAccent ? 0.75 : 0.3),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = look.borderFromAccent ? 1.5 : 0.6
        ..color = look.borderFromAccent ? accent : ink.withValues(alpha: 0.25),
    );
  }

  @override
  bool shouldRepaint(_BarSketch old) =>
      old.settings.shape != settings.shape ||
      old.settings.cap != settings.cap ||
      old.settings.barSide != settings.barSide ||
      old.settings.ground != settings.ground ||
      old.settings.groundOpacity != settings.groundOpacity ||
      old.settings.groundTint != settings.groundTint ||
      old.settings.borderWidth != settings.borderWidth ||
      old.settings.partPill != settings.partPill ||
      old.settings.concaveEdge != settings.concaveEdge ||
      old.settings.islandNotch != settings.islandNotch ||
      old.settings.workspaceStyle != settings.workspaceStyle ||
      old.settings.zones != settings.zones ||
      old.look != look ||
      old.ink != ink ||
      old.surface != surface ||
      old.background != background ||
      old.accent != accent ||
      old.corner != corner ||
      old.barMode != barMode ||
      old.dock != dock;
}

class _PresetShelf extends ConsumerWidget {
  const _PresetShelf({required this.settings});

  final BarSettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = settings;
    var current = ShellPreset.byId(kitPreset.value);
    var modified = shellPresetModified(current, s);
    if (modified) {
      for (final preset in ShellPreset.everything) {
        if (shellPresetModified(preset, s)) continue;
        current = preset;
        modified = false;
        break;
      }
    }
    final rawMemory = kitStore.read()['presets'];
    final memory = rawMemory is Map ? rawMemory : const <Object?, Object?>{};
    bool hasMemory(String id) {
      final entry = memory[id];
      return entry is Map && entry.isNotEmpty;
    }
    return KitSettingsSection(
      title: context.tr('Presets'),
      note: context.tr(
        'A preset sets the look and layout of the bar and the Dock. Each preset remembers your edits; use Reset preset above to restore its defaults.',
      ),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: LayoutBuilder(
            builder: (context, constraints) {
              const gap = 10.0;
              final cols = constraints.maxWidth >= 540 ? 4 : 3;
              final width = (constraints.maxWidth - gap * (cols - 1)) / cols;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final (group, title)
                      in const <(ShellPresetGroup, String)>[
                        (ShellPresetGroup.builtin, 'Built-in'),
                        (ShellPresetGroup.reference, 'Reference styles'),
                        (ShellPresetGroup.user, 'Mine'),
                      ])
                    if (ShellPreset.inGroup(group).isNotEmpty) ...<Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
                        child: Text(
                          context.tr(title),
                          style: KitSettingsType.sectionTitle(context).copyWith(
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                      Wrap(
                        spacing: gap,
                        runSpacing: 10,
                        children: <Widget>[
                          for (final preset in ShellPreset.inGroup(group))
                            SizedBox(
                              width: width,
                              child: _PresetCard(
                                preset: preset,
                                selected: preset.id == current.id,
                                modified: preset.id == current.id
                                    ? modified
                                    : hasMemory(preset.id),
                                onTap: () {
                                  if (preset.id != current.id) {
                                    applyShellPreset(ref, preset);
                                  }
                                },
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],
                ],
              );
            },
          ),
        ),
        PresetTools(current: current, modified: modified, settings: s),
      ],
    );
  }
}

class _CustomBarModulesSection extends StatefulWidget {
  const _CustomBarModulesSection({required this.settings, required this.save});

  final BarSettings settings;
  final _Save save;

  @override
  State<_CustomBarModulesSection> createState() =>
      _CustomBarModulesSectionState();
}

class _CustomBarModulesSectionState extends State<_CustomBarModulesSection> {
  static const List<(String, String, IconData)> _iconChoices =
      <(String, String, IconData)>[
        ('terminal', 'Terminal', Icons.terminal_rounded),
        ('bolt', 'Bolt', BarIcons.boltFill),
        ('sun', 'Weather', BarIcons.sunMaxFill),
        ('clock', 'Clock', BarIcons.clock),
        ('folder', 'Folder', BarIcons.folder),
        ('globe', 'Network', BarIcons.globe),
        ('play', 'Media', BarIcons.playFill),
        ('gear', 'Settings', BarIcons.gear),
      ];

  static const List<int?> _accentChoices = <int?>[
    null,
    0x0a84ff,
    0x30d158,
    0xff9f0a,
    0xff453a,
    0xbf5af2,
    0x64d2ff,
  ];

  bool _editing = false;
  String? _editingId;
  String _iconName = 'terminal';
  KitCustomModuleFormat _format = KitCustomModuleFormat.plain;
  int _intervalSeconds = 5;
  bool _showIcon = true;
  bool _hideWhenEmpty = false;
  int? _accentRgb;

  final TextEditingController _labelCtrl = TextEditingController();
  final TextEditingController _commandCtrl = TextEditingController();
  final TextEditingController _prefixCtrl = TextEditingController();
  final TextEditingController _suffixCtrl = TextEditingController();
  final TextEditingController _onClickCtrl = TextEditingController();
  final TextEditingController _onMiddleCtrl = TextEditingController();
  final TextEditingController _onRightCtrl = TextEditingController();
  final TextEditingController _onScrollUpCtrl = TextEditingController();
  final TextEditingController _onScrollDownCtrl = TextEditingController();

  @override
  void dispose() {
    _labelCtrl.dispose();
    _commandCtrl.dispose();
    _prefixCtrl.dispose();
    _suffixCtrl.dispose();
    _onClickCtrl.dispose();
    _onMiddleCtrl.dispose();
    _onRightCtrl.dispose();
    _onScrollUpCtrl.dispose();
    _onScrollDownCtrl.dispose();
    super.dispose();
  }

  List<KitCustomBarModuleDef> get _defs => <KitCustomBarModuleDef>[
    for (final raw in widget.settings.customBarModules)
      ?KitCustomBarModuleDef.fromJson(raw),
  ];

  void _openCreate() {
    setState(() {
      _editing = true;
      _editingId = null;
      _iconName = 'terminal';
      _format = KitCustomModuleFormat.plain;
      _intervalSeconds = 5;
      _showIcon = true;
      _hideWhenEmpty = false;
      _accentRgb = null;
      _labelCtrl.clear();
      _commandCtrl.clear();
      _prefixCtrl.clear();
      _suffixCtrl.clear();
      _onClickCtrl.clear();
      _onMiddleCtrl.clear();
      _onRightCtrl.clear();
      _onScrollUpCtrl.clear();
      _onScrollDownCtrl.clear();
    });
  }

  void _openEdit(KitCustomBarModuleDef def) {
    setState(() {
      _editing = true;
      _editingId = def.id;
      _iconName = def.iconName ?? 'terminal';
      _format = def.format;
      _intervalSeconds = def.intervalSeconds;
      _showIcon = def.showIcon;
      _hideWhenEmpty = def.hideWhenEmpty;
      _accentRgb = def.accentRgb;
      _labelCtrl.text = def.label;
      _commandCtrl.text = def.command;
      _prefixCtrl.text = def.prefix;
      _suffixCtrl.text = def.suffix;
      _onClickCtrl.text = def.onClickCommand;
      _onMiddleCtrl.text = def.onMiddleClickCommand;
      _onRightCtrl.text = def.onRightClickCommand;
      _onScrollUpCtrl.text = def.onScrollUpCommand;
      _onScrollDownCtrl.text = def.onScrollDownCommand;
    });
  }

  void _saveModule() {
    final label = _labelCtrl.text.trim();
    if (label.isEmpty) return;
    final id = _editingId ?? kitCustomBarModules.freshId(label);
    final def = KitCustomBarModuleDef(
      id: id,
      label: label,
      iconName: _iconName,
      command: _commandCtrl.text.trim(),
      intervalSeconds: _intervalSeconds,
      format: _format,
      prefix: _prefixCtrl.text,
      suffix: _suffixCtrl.text,
      onClickCommand: _onClickCtrl.text.trim(),
      onMiddleClickCommand: _onMiddleCtrl.text.trim(),
      onRightClickCommand: _onRightCtrl.text.trim(),
      onScrollUpCommand: _onScrollUpCtrl.text.trim(),
      onScrollDownCommand: _onScrollDownCtrl.text.trim(),
      accentRgb: _accentRgb,
      showIcon: _showIcon,
      hideWhenEmpty: _hideWhenEmpty,
    );
    kitCustomBarModules.register(def);
    widget.save((s) {
      final updated = s.withCustomBarModule(def.toJson());
      final zones = updated.zones;
      return zones.contains(id)
          ? updated
          : updated.copyWith(zones: zones.inserted(2, id, 0));
    });
    setState(() {
      _editing = false;
      _editingId = null;
    });
  }

  void _deleteModule(String id) {
    kitCustomBarModules.remove(id);
    widget.save((s) {
      final updated = s.withoutCustomBarModule(id);
      return updated.explicitZones != null
          ? updated.copyWith(zones: updated.explicitZones!.without(id))
          : updated;
    });
    if (_editingId == id) {
      setState(() {
        _editing = false;
        _editingId = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final defs = _defs;
    return KitSettingsSection(
      title: context.tr('Custom Bar Modules'),
      note: context.tr(
        'Run custom shell scripts or Waybar JSON commands as live menu bar pills (`custom.*`).',
      ),
      trailing: KitSettingsButton(
        label: _editing
            ? context.tr('Cancel')
            : context.tr('+ Add Custom Module'),
        onTap: () => _editing
            ? setState(() {
                _editing = false;
                _editingId = null;
              })
            : _openCreate(),
      ),
      children: <Widget>[
        if (defs.isEmpty && !_editing)
          KitSettingsRow(
            label: context.tr('No custom bar modules yet'),
            note: context.tr(
              'Tap “+ Add Custom Module” to create a plain-text or Waybar JSON script pill.',
            ),
            trailing: const SizedBox.shrink(),
          ),
        for (final def in defs)
          KitSettingsRow(
            leading: Icon(
              _iconForPartName(def.iconName),
              size: 16,
              color: def.accentRgb != null
                  ? Color(0xff000000 | def.accentRgb!)
                  : theme.colors.textSecondary,
            ),
            label: def.label,
            note:
                '${def.id} · ${def.format == KitCustomModuleFormat.waybarJson ? 'Waybar JSON' : context.tr('Plain text')}${def.command.isNotEmpty ? ' · ${def.command}' : ''}',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KitSettingsButton(
                  label: context.tr('Edit'),
                  onTap: () => _openEdit(def),
                ),
                const SizedBox(width: 6),
                KitSettingsButton(
                  label: context.tr('Remove'),
                  danger: true,
                  onTap: () => _deleteModule(def.id),
                ),
              ],
            ),
          ),
        if (_editing)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Output format'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    KitSegmentedControl<KitCustomModuleFormat>(
                      value: _format,
                      options: <KitSegmentOption<KitCustomModuleFormat>>[
                        KitSegmentOption<KitCustomModuleFormat>(
                          value: KitCustomModuleFormat.plain,
                          label: context.tr('Plain text'),
                        ),
                        const KitSegmentOption<KitCustomModuleFormat>(
                          value: KitCustomModuleFormat.waybarJson,
                          label: 'Waybar JSON',
                        ),
                      ],
                      onChanged: (v) => setState(() => _format = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                KitSettingsTextField(
                  controller: _labelCtrl,
                  hint: context.tr('Module label'),
                  autofocus: false,
                  maxLength: 32,
                  onSubmitted: _saveModule,
                ),
                const SizedBox(height: 8),
                KitSettingsTextField(
                  controller: _commandCtrl,
                  hint: _format == KitCustomModuleFormat.waybarJson
                      ? context.tr(
                          'Waybar JSON command (outputs {"text": ...})',
                        )
                      : context.tr('Shell command (e.g. uname -r)'),
                  autofocus: false,
                  maxLength: 200,
                  onSubmitted: _saveModule,
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: KitSettingsTextField(
                        controller: _prefixCtrl,
                        hint: context.tr('Prefix (optional)'),
                        autofocus: false,
                        maxLength: 24,
                        onSubmitted: _saveModule,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: KitSettingsTextField(
                        controller: _suffixCtrl,
                        hint: context.tr('Suffix (optional)'),
                        autofocus: false,
                        maxLength: 24,
                        onSubmitted: _saveModule,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Refresh interval (seconds)'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    KitSettingsStepper(
                      value: _intervalSeconds,
                      min: 0,
                      max: 3600,
                      onChanged: (v) => setState(() => _intervalSeconds = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Show icon'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    KitSwitch(
                      value: _showIcon,
                      onChanged: (v) => setState(() => _showIcon = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Hide when output is empty'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    KitSwitch(
                      value: _hideWhenEmpty,
                      onChanged: (v) => setState(() => _hideWhenEmpty = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                KitSettingsTextField(
                  controller: _onClickCtrl,
                  hint: context.tr('On click command (optional)'),
                  autofocus: false,
                  maxLength: 160,
                  onSubmitted: _saveModule,
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: KitSettingsTextField(
                        controller: _onMiddleCtrl,
                        hint: context.tr('Middle-click command'),
                        autofocus: false,
                        maxLength: 160,
                        onSubmitted: _saveModule,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: KitSettingsTextField(
                        controller: _onRightCtrl,
                        hint: context.tr('Right-click command'),
                        autofocus: false,
                        maxLength: 160,
                        onSubmitted: _saveModule,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: KitSettingsTextField(
                        controller: _onScrollUpCtrl,
                        hint: context.tr('Scroll up command'),
                        autofocus: false,
                        maxLength: 160,
                        onSubmitted: _saveModule,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: KitSettingsTextField(
                        controller: _onScrollDownCtrl,
                        hint: context.tr('Scroll down command'),
                        autofocus: false,
                        maxLength: 160,
                        onSubmitted: _saveModule,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final (name, label, icon) in _iconChoices)
                      KitSettingsChip(
                        label: context.tr(label),
                        icon: icon,
                        selected: _iconName == name,
                        onTap: () => setState(() => _iconName = name),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      context.tr('Accent colour'),
                      style: KitSettingsType.caption(context),
                    ),
                    for (final rgb in _accentChoices)
                      KitSettingsSwatch(
                        color: rgb == null
                            ? KitStyle.of(context).accent(theme)
                            : Color(0xff000000 | rgb),
                        selected: _accentRgb == rgb,
                        onTap: () => setState(() => _accentRgb = rgb),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    KitSettingsButton(
                      label: context.tr('Cancel'),
                      onTap: () => setState(() {
                        _editing = false;
                        _editingId = null;
                      }),
                    ),
                    const SizedBox(width: 8),
                    KitSettingsButton(
                      label: context.tr('Save'),
                      primary: true,
                      onTap: _saveModule,
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}
