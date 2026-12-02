part of 'bar_settings_panel.dart';

/// Visual thumbnail tile representing one [KitStyle] look.
class _LookCard extends StatelessWidget {
  const _LookCard({
    required this.look,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final KitStyle look;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  static const double width = 108;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final own = look.themed(theme);
    final ink = own.colors.textPrimary;
    final accent = look.accent(own);
    final corner = look.corner(9).clamp(0.0, 14.0);
    return Pressable(
      onTap: onTap,
      scale: 0.97,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AnimatedContainer(
              duration: KitMotion.duration(context, KitMotion.fade),
              height: 52,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(style.corner(11)),
                border: Border.all(
                  width: 2,
                  color: selected
                      ? style.accent(theme)
                      : theme.colors.textPrimary.withValues(alpha: 0),
                ),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9),
                decoration: BoxDecoration(
                  color: own.colors.panelBackground.withValues(
                    alpha: look.opaque ? 1 : 0.78,
                  ),
                  borderRadius: BorderRadius.circular(corner),
                  border: Border.all(
                    width: look.borderWidth.clamp(0.5, 2.0),
                    color: look.border(own),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Text(
                      'Aa',
                      style: TextStyle(
                        fontFamily: look.fontFamily,
                        package: look.fontPackage,
                        fontSize: 15,
                        fontWeight: look.weight(FontWeight.w600),
                        color: ink,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 24,
                      height: 12,
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(look.pill(12)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KitSettingsType.caption(
                context,
                color: selected
                    ? theme.colors.textPrimary
                    : theme.colors.textSecondary,
              ).copyWith(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

typedef _OrderRow = ({
  IconData icon,
  String label,
  bool value,
  ValueChanged<bool> onChanged,
  BarStatusVisibility? mode,
  ValueChanged<BarStatusVisibility>? onModeChanged,
});

/// Inline macOS Tahoe-style visibility mode selector (`Always show ↕` /
/// `When active ↕`) placed directly on dynamic status rows in Menu Bar Settings.
class _StatusVisibilityChip extends StatelessWidget {
  const _StatusVisibilityChip({
    required this.mode,
    required this.enabled,
    required this.onChanged,
  });

  final BarStatusVisibility mode;
  final bool enabled;
  final ValueChanged<BarStatusVisibility> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final effective = mode == BarStatusVisibility.whenActive
        ? BarStatusVisibility.whenActive
        : BarStatusVisibility.always;
    final label = context.tr(
      effective == BarStatusVisibility.whenActive ? 'When active' : 'Always show',
    );
    final next = effective == BarStatusVisibility.whenActive
        ? BarStatusVisibility.always
        : BarStatusVisibility.whenActive;
    final fg = enabled
        ? theme.colors.textSecondary
        : theme.colors.textTertiary.withValues(alpha: 0.6);

    return Pressable(
      onTap: enabled ? () => onChanged(next) : null,
      disabled: !enabled,
      wash: enabled,
      scale: Pressable.large,
      shape: BorderRadius.circular(style.corner(6)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              maxLines: 1,
              style: KitSettingsType.caption(context, color: fg).copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.unfold_more_rounded, size: 14, color: fg),
          ],
        ),
      ),
    );
  }
}

/// Drag-reorderable list of status items using canonical [KitSwitch].
class _OrderList extends StatefulWidget {
  const _OrderList({
    required this.ids,
    required this.onReorder,
    required this.rowBuilder,
  });

  final List<String> ids;
  final ValueChanged<List<String>> onReorder;
  final _OrderRow Function(String id) rowBuilder;

  @override
  State<_OrderList> createState() => _OrderListState();
}

class _OrderListState extends State<_OrderList> {
  static const double _h = 44;
  List<String>? _order;
  String? _dragId;
  double _dragTop = 0;

  void _move(double dy) {
    final order = _order!;
    _dragTop = (_dragTop + dy).clamp(0.0, (order.length - 1) * _h);
    final from = order.indexOf(_dragId!);
    final to = ((_dragTop + _h / 2) / _h).floor().clamp(0, order.length - 1);
    if (to != from) {
      order
        ..removeAt(from)
        ..insert(to, _dragId!);
    }
    setState(() {});
  }

  void _end() {
    final order = _order;
    setState(() {
      _order = null;
      _dragId = null;
    });
    if (order != null) widget.onReorder(order);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final order = _order ?? widget.ids;

    Widget row(String id) {
      final data = widget.rowBuilder(id);
      final dragging = id == _dragId;
      return AnimatedPositioned(
        key: ValueKey<String>(id),
        duration: dragging
            ? Duration.zero
            : KitMotion.duration(context, KitMotion.enterLarge),
        curve: KitMotion.outCubic,
        left: 0,
        right: 0,
        top: dragging ? _dragTop : order.indexOf(id) * _h,
        height: _h,
        child: AnimatedContainer(
          duration: KitMotion.duration(context, KitMotion.ease),
          decoration: BoxDecoration(
            color: dragging
                ? Color.alphaBlend(
                    ink.withValues(alpha: 0.12),
                    theme.colors.surfaceContainer,
                  )
                : ink.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(style.corner(9)),
            boxShadow: dragging
                ? style.cast(const <BoxShadow>[
                    BoxShadow(color: Color(0x44000000), blurRadius: 12),
                  ])
                : null,
          ),
          padding: const EdgeInsets.only(left: 14, right: 6),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 20,
                child: BarGlyph(data.icon, size: 14, color: ink),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  data.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitSettingsType.rowLabel(context),
                ),
              ),
              if (data.mode != null && data.onModeChanged != null) ...<Widget>[
                _StatusVisibilityChip(
                  mode: data.mode!,
                  enabled: data.value,
                  onChanged: data.onModeChanged!,
                ),
                const SizedBox(width: 6),
              ],
              Transform.scale(
                scale: 0.88,
                alignment: Alignment.centerRight,
                child: KitSwitch(value: data.value, onChanged: data.onChanged),
              ),
              MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: (_) => setState(() {
                    _order = List<String>.of(widget.ids);
                    _dragId = id;
                    _dragTop = widget.ids.indexOf(id) * _h;
                  }),
                  onVerticalDragUpdate: (d) => _move(d.delta.dy),
                  onVerticalDragEnd: (_) => _end(),
                  onVerticalDragCancel: _end,
                  child: SizedBox(
                    width: 36,
                    height: _h,
                    child: Center(
                      child: Icon(
                        Icons.drag_handle_rounded,
                        size: 16,
                        color: theme.colors.textTertiary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: order.length * _h,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          for (final id in order)
            if (id != _dragId) row(id),
          if (_dragId != null) row(_dragId!),
        ],
      ),
    );
  }
}

class _InlineTextSettingRow extends StatefulWidget {
  const _InlineTextSettingRow({
    required this.label,
    required this.value,
    required this.hint,
    required this.onChanged,
    this.note,
    this.enabled = true,
    this.maxLength = 40,
  });

  final String label;
  final String value;
  final String hint;
  final String? note;
  final bool enabled;
  final int maxLength;
  final ValueChanged<String> onChanged;

  @override
  State<_InlineTextSettingRow> createState() => _InlineTextSettingRowState();
}

class _InlineTextSettingRowState extends State<_InlineTextSettingRow> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );
  bool _suppress = false;
  late String _lastEmitted = widget.value;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant _InlineTextSettingRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value &&
        widget.value != _lastEmitted &&
        widget.value != _controller.text) {
      _suppress = true;
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
      _lastEmitted = widget.value;
      _suppress = false;
    }
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onTextChanged)
      ..dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (_suppress) return;
    final next = _controller.text;
    _lastEmitted = next;
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return KitSettingsRow(
      label: widget.label,
      note: widget.note,
      enabled: widget.enabled,
      onReset: widget.enabled && widget.value.isNotEmpty
          ? () {
              _suppress = true;
              _controller.clear();
              _lastEmitted = '';
              _suppress = false;
              widget.onChanged('');
            }
          : null,
      trailing: SizedBox(
        width: 190,
        child: KitSettingsTextField(
          controller: _controller,
          hint: widget.hint,
          autofocus: false,
          maxLength: widget.maxLength,
          onSubmitted: () => widget.onChanged(_controller.text),
        ),
      ),
    );
  }
}

class _CustomTilesSection extends StatefulWidget {
  const _CustomTilesSection({required this.settings, required this.save});

  final BarSettings settings;
  final _Save save;

  @override
  State<_CustomTilesSection> createState() => _CustomTilesSectionState();
}

class _CustomTilesSectionState extends State<_CustomTilesSection> {
  static const List<(String, String, IconData)> _iconChoices =
      <(String, String, IconData)>[
        ('terminal', 'Terminal', Icons.terminal_rounded),
        ('bolt', 'Bolt', BarIcons.boltFill),
        ('play.fill', 'Media', BarIcons.playFill),
        ('folder', 'Folder', BarIcons.folder),
        ('globe', 'Network', BarIcons.globe),
        ('gearshape', 'Settings', BarIcons.gear),
        ('camera', 'Camera', BarIcons.camera),
        ('cup.and.saucer', 'Caffeine', Icons.coffee_rounded),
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

  bool _editingForm = false;
  String? _editingId;
  KitCustomTileKind _kind = KitCustomTileKind.command;
  String _iconName = 'terminal';
  bool _isToggle = false;
  KitTileSize _defaultSize = KitTileSize.s2x1;
  int? _accentRgb;

  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _subtitleCtrl = TextEditingController();
  final TextEditingController _commandCtrl = TextEditingController();
  final TextEditingController _offCommandCtrl = TextEditingController();
  final TextEditingController _statusCommandCtrl = TextEditingController();

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _commandCtrl.dispose();
    _offCommandCtrl.dispose();
    _statusCommandCtrl.dispose();
    super.dispose();
  }

  List<KitCustomTileDef> get _defs => <KitCustomTileDef>[
    for (final raw in widget.settings.ccCustomTiles)
      ?KitCustomTileDef.fromJson(raw),
  ];

  void _openCreate() {
    setState(() {
      _editingForm = true;
      _editingId = null;
      _kind = KitCustomTileKind.command;
      _iconName = 'terminal';
      _isToggle = false;
      _defaultSize = KitTileSize.s2x1;
      _accentRgb = null;
      _titleCtrl.clear();
      _subtitleCtrl.clear();
      _commandCtrl.clear();
      _offCommandCtrl.clear();
      _statusCommandCtrl.clear();
    });
  }

  void _openEdit(KitCustomTileDef def) {
    setState(() {
      _editingForm = true;
      _editingId = def.id;
      _kind = def.kind;
      _iconName = def.iconName ?? 'terminal';
      _isToggle = def.isToggle;
      _defaultSize = def.defaultSize;
      _accentRgb = def.accentRgb;
      _titleCtrl.text = def.title;
      _subtitleCtrl.text = def.subtitle;
      _commandCtrl.text = def.command;
      _offCommandCtrl.text = def.offCommand;
      _statusCommandCtrl.text = def.statusCommand;
    });
  }

  void _saveTile() {
    final title = _titleCtrl.text.trim();
    final command = _commandCtrl.text.trim();
    if (title.isEmpty || command.isEmpty) return;

    final existing = _defs;
    final id = _editingId ?? kitTileRegistry.freshCustomId(title);
    final def = KitCustomTileDef(
      id: id,
      title: title,
      kind: _kind,
      subtitle: _subtitleCtrl.text.trim(),
      iconName: _iconName,
      command: command,
      offCommand: _kind == KitCustomTileKind.command && _isToggle
          ? _offCommandCtrl.text.trim()
          : '',
      statusCommand: _kind == KitCustomTileKind.command && _isToggle
          ? _statusCommandCtrl.text.trim()
          : '',
      isToggle: _kind == KitCustomTileKind.command && _isToggle,
      accentRgb: _accentRgb,
      defaultSize: _defaultSize,
    );
    kitTileRegistry.registerCustom(def);

    final updatedDefs = <KitCustomTileDef>[
      for (final item in existing)
        if (item.id == id) def else item,
      if (!existing.any((item) => item.id == id)) def,
    ];
    widget.save((s) {
      final controls = s.controls.contains(id)
          ? s.controls
          : <String>[...s.controls, id];
      return s.copyWith(
        ccCustomTiles: <Map<String, Object?>>[
          for (final item in updatedDefs) item.toJson(),
        ],
        controls: controls,
      );
    });
    setState(() {
      _editingForm = false;
      _editingId = null;
    });
  }

  void _deleteTile(String id) {
    kitTileRegistry.removeCustom(id);
    final remaining = _defs.where((d) => d.id != id).toList();
    widget.save(
      (s) => s.copyWith(
        ccCustomTiles: <Map<String, Object?>>[
          for (final item in remaining) item.toJson(),
        ],
        controls: s.controls.where((c) => c != id).toList(),
      ),
    );
    if (_editingId == id) {
      setState(() {
        _editingForm = false;
        _editingId = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final defs = _defs;
    return KitSettingsSection(
      title: context.tr('Control Center Custom Tiles'),
      note: context.tr(
        'Create custom shell-command toggles or app shortcut tiles shown in Control Centre.',
      ),
      trailing: KitSettingsButton(
        label: _editingForm
            ? context.tr('Cancel')
            : context.tr('+ Add Custom Tile'),
        onTap: () => _editingForm
            ? setState(() {
                _editingForm = false;
                _editingId = null;
              })
            : _openCreate(),
      ),
      children: <Widget>[
        if (defs.isEmpty && !_editingForm)
          KitSettingsRow(
            label: context.tr('No custom tiles yet'),
            note: context.tr(
              'Tap “+ Add Custom Tile” to run a command or launch a shortcut from Control Centre.',
            ),
            trailing: const SizedBox.shrink(),
          ),
        for (final def in defs)
          KitSettingsRow(
            leading: Icon(
              _iconForTileName(def.iconName),
              size: 16,
              color: def.accentRgb != null
                  ? Color(0xff000000 | def.accentRgb!)
                  : theme.colors.textSecondary,
            ),
            label: def.title,
            note: def.subtitle.isNotEmpty ? def.subtitle : def.command,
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
                  onTap: () => _deleteTile(def.id),
                ),
              ],
            ),
          ),
        if (_editingForm)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Tile type'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    KitSegmentedControl<KitCustomTileKind>(
                      value: _kind,
                      options: <KitSegmentOption<KitCustomTileKind>>[
                        KitSegmentOption<KitCustomTileKind>(
                          value: KitCustomTileKind.command,
                          label: context.tr('Command'),
                        ),
                        KitSegmentOption<KitCustomTileKind>(
                          value: KitCustomTileKind.shortcut,
                          label: context.tr('Shortcut'),
                        ),
                      ],
                      onChanged: (v) => setState(() => _kind = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                KitSettingsTextField(
                  controller: _titleCtrl,
                  hint: context.tr('Tile title'),
                  autofocus: false,
                  maxLength: 32,
                  onSubmitted: _saveTile,
                ),
                const SizedBox(height: 8),
                KitSettingsTextField(
                  controller: _subtitleCtrl,
                  hint: context.tr('Subtitle (optional)'),
                  autofocus: false,
                  maxLength: 48,
                  onSubmitted: _saveTile,
                ),
                const SizedBox(height: 8),
                KitSettingsTextField(
                  controller: _commandCtrl,
                  hint: _kind == KitCustomTileKind.command
                      ? context.tr('Shell command (e.g. warp-cli connect)')
                      : context.tr('Command to launch'),
                  autofocus: false,
                  maxLength: 160,
                  onSubmitted: _saveTile,
                ),
                if (_kind == KitCustomTileKind.command) ...<Widget>[
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          context.tr('Toggleable state'),
                          style: KitSettingsType.rowLabel(context),
                        ),
                      ),
                      KitSwitch(
                        value: _isToggle,
                        onChanged: (v) => setState(() => _isToggle = v),
                      ),
                    ],
                  ),
                  if (_isToggle) ...<Widget>[
                    const SizedBox(height: 8),
                    KitSettingsTextField(
                      controller: _offCommandCtrl,
                      hint: context.tr('Off command (optional)'),
                      autofocus: false,
                      maxLength: 160,
                      onSubmitted: _saveTile,
                    ),
                    const SizedBox(height: 8),
                    KitSettingsTextField(
                      controller: _statusCommandCtrl,
                      hint: context.tr('Status check command (exit 0 = active)'),
                      autofocus: false,
                      maxLength: 160,
                      onSubmitted: _saveTile,
                    ),
                  ],
                ],
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Default size'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    KitSegmentedControl<KitTileSize>(
                      value: _defaultSize,
                      options: const <KitSegmentOption<KitTileSize>>[
                        KitSegmentOption<KitTileSize>(
                          value: KitTileSize.s1x1,
                          label: '1×1',
                        ),
                        KitSegmentOption<KitTileSize>(
                          value: KitTileSize.s2x1,
                          label: '2×1',
                        ),
                      ],
                      onChanged: (v) => setState(() => _defaultSize = v),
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
                        _editingForm = false;
                        _editingId = null;
                      }),
                    ),
                    const SizedBox(width: 8),
                    KitSettingsButton(
                      label: context.tr('Save'),
                      primary: true,
                      onTap: _saveTile,
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  static IconData _iconForTileName(String? name) => switch (name) {
    'bolt' => BarIcons.boltFill,
    'play.fill' => BarIcons.playFill,
    'folder' => BarIcons.folder,
    'globe' => BarIcons.globe,
    'gearshape' => BarIcons.gear,
    'camera' => BarIcons.camera,
    'cup.and.saucer' => Icons.coffee_rounded,
    _ => Icons.terminal_rounded,
  };
}

class _QuickActionsCustomSection extends StatefulWidget {
  const _QuickActionsCustomSection({required this.settings, required this.save});

  final BarSettings settings;
  final _Save save;

  @override
  State<_QuickActionsCustomSection> createState() =>
      _QuickActionsCustomSectionState();
}

class _QuickActionsCustomSectionState
    extends State<_QuickActionsCustomSection> {
  static const List<(String, String, IconData)> _iconChoices =
      <(String, String, IconData)>[
        ('terminal', 'Terminal', Icons.terminal_rounded),
        ('bolt', 'Bolt', BarIcons.boltFill),
        ('folder', 'Folder', BarIcons.folder),
        ('globe', 'Network', BarIcons.globe),
        ('gearshape', 'Settings', BarIcons.gear),
        ('camera', 'Camera', BarIcons.camera),
        ('play.fill', 'Media', BarIcons.playFill),
      ];

  bool _editing = false;
  String? _editingId;
  String _iconName = 'terminal';
  final TextEditingController _labelCtrl = TextEditingController();
  final TextEditingController _commandCtrl = TextEditingController();

  @override
  void dispose() {
    _labelCtrl.dispose();
    _commandCtrl.dispose();
    super.dispose();
  }

  void _openCreate() {
    setState(() {
      _editing = true;
      _editingId = null;
      _iconName = 'terminal';
      _labelCtrl.clear();
      _commandCtrl.clear();
    });
  }

  void _openEdit(Map<String, Object?> item) {
    setState(() {
      _editing = true;
      _editingId = item['id'] as String?;
      _iconName = (item['iconName'] as String?) ?? 'terminal';
      _labelCtrl.text = (item['label'] as String?) ?? '';
      _commandCtrl.text = (item['command'] as String?) ?? '';
    });
  }

  String _freshActionId(String label) {
    final slug = label
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final base = slug.isEmpty ? 'action' : slug;
    final taken = <String>{
      for (final entry in widget.settings.quickActionsCustom)
        if (entry['id'] is String) entry['id'] as String,
    };
    var candidate = 'qa_$base';
    var n = 2;
    while (taken.contains(candidate)) {
      candidate = 'qa_${base}_$n';
      n++;
    }
    return candidate;
  }

  void _saveAction() {
    final label = _labelCtrl.text.trim();
    final command = _commandCtrl.text.trim();
    if (label.isEmpty || command.isEmpty) return;
    final id = _editingId ?? _freshActionId(label);
    widget.save(
      (s) => s.withQuickActionCustom(<String, Object?>{
        'id': id,
        'label': label,
        'iconName': _iconName,
        'command': command,
      }),
    );
    setState(() {
      _editing = false;
      _editingId = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final actions = widget.settings.quickActionsCustom;
    final theme = context.shellTheme;
    return KitSettingsSection(
      title: context.tr('Quick Actions Widget Shortcuts'),
      note: context.tr(
        'Custom command buttons displayed inside the Quick Actions Notification Center widget.',
      ),
      trailing: KitSettingsButton(
        label: _editing ? context.tr('Cancel') : context.tr('+ Add Action'),
        onTap: () => _editing
            ? setState(() {
                _editing = false;
                _editingId = null;
              })
            : _openCreate(),
      ),
      children: <Widget>[
        if (actions.isEmpty && !_editing)
          KitSettingsRow(
            label: context.tr('Using default Quick Actions'),
            note: context.tr(
              'Tap “+ Add Action” to define custom command shortcuts.',
            ),
            trailing: const SizedBox.shrink(),
          ),
        for (final item in actions)
          if (item['id'] is String && item['label'] is String)
            KitSettingsRow(
              leading: Icon(
                _CustomTilesSectionState._iconForTileName(
                  item['iconName'] as String?,
                ),
                size: 16,
                color: theme.colors.textSecondary,
              ),
              label: item['label'] as String,
              note: item['command'] as String?,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  KitSettingsButton(
                    label: context.tr('Edit'),
                    onTap: () => _openEdit(item),
                  ),
                  const SizedBox(width: 6),
                  KitSettingsButton(
                    label: context.tr('Remove'),
                    danger: true,
                    onTap: () => widget.save(
                      (s) => s.withoutQuickActionCustom(item['id'] as String),
                    ),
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
                KitSettingsTextField(
                  controller: _labelCtrl,
                  hint: context.tr('Action label'),
                  autofocus: false,
                  maxLength: 28,
                  onSubmitted: _saveAction,
                ),
                const SizedBox(height: 8),
                KitSettingsTextField(
                  controller: _commandCtrl,
                  hint: context.tr('Command to launch'),
                  autofocus: false,
                  maxLength: 160,
                  onSubmitted: _saveAction,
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
                      onTap: _saveAction,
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

class _AboutImagePickerRow extends StatefulWidget {
  const _AboutImagePickerRow({
    required this.path,
    required this.onChanged,
    this.label,
    this.hint,
  });

  final String path;
  final ValueChanged<String> onChanged;
  final String? label;
  final String? hint;

  @override
  State<_AboutImagePickerRow> createState() => _AboutImagePickerRowState();
}

class _AboutImagePickerRowState extends State<_AboutImagePickerRow> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.path,
  );
  bool _picking = false;

  @override
  void didUpdateWidget(covariant _AboutImagePickerRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.path != oldWidget.path && _controller.text != widget.path) {
      _controller.text = widget.path;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      String chosen = '';
      final zenity = await runDetached('zenity', const <String>[
        '--file-selection',
        '--file-filter=Images | *.png *.jpg *.jpeg *.webp *.gif',
      ]);
      if (zenity.exitCode == 0 && zenity.stdout.trim().isNotEmpty) {
        chosen = zenity.stdout.trim().split('\n').first.trim();
      } else {
        final kdialog = await runDetached('kdialog', const <String>[
          '--getopenfilename',
          '.',
          'Images (*.png *.jpg *.jpeg *.webp *.gif)',
        ]);
        if (kdialog.exitCode == 0 && kdialog.stdout.trim().isNotEmpty) {
          chosen = kdialog.stdout.trim().split('\n').first.trim();
        }
      }
      if (chosen.isNotEmpty && mounted) {
        _controller.text = chosen;
        widget.onChanged(chosen);
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            widget.label ?? context.tr('Custom device artwork'),
            style: KitSettingsType.rowLabel(context),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: KitSettingsTextField(
                  controller: _controller,
                  autofocus: false,
                  maxLength: 512,
                  hint:
                      widget.hint ??
                      context.tr(
                        'Optional PNG/JPEG/WebP path (leave blank for built-in artwork)',
                      ),
                  onSubmitted: () => widget.onChanged(_controller.text.trim()),
                ),
              ),
              const SizedBox(width: 8),
              KitSettingsButton(
                label: context.tr('Choose Image…'),
                onTap: _picking ? null : _pickFile,
              ),
              if (widget.path.isNotEmpty) ...<Widget>[
                const SizedBox(width: 6),
                KitSettingsButton(
                  label: context.tr('Reset'),
                  onTap: () {
                    _controller.clear();
                    widget.onChanged('');
                  },
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _SystemIconChoiceChip extends StatelessWidget {
  const _SystemIconChoiceChip({
    required this.meta,
    required this.selected,
    required this.colorful,
    required this.onTap,
  });

  final SystemMenuIconMeta meta;
  final bool selected;
  final bool colorful;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final fg = selected ? style.onAccent(theme) : theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    final shape = BorderRadius.circular(style.corner(8));
    return Pressable(
      onTap: onTap,
      scale: 0.96,
      wash: true,
      darken: selected,
      shape: shape,
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected
              ? accent
              : theme.colors.textPrimary.withValues(
                  alpha: dark ? 0.08 : 0.05,
                ),
          borderRadius: shape,
          border: Border.all(
            color: selected
                ? accent
                : theme.colors.textPrimary.withValues(alpha: 0.12),
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SystemMenuGlyph(
              iconId: meta.id,
              size: 14,
              ink: fg,
              colorful: colorful,
            ),
            const SizedBox(width: 6),
            Text(
              context.tr(meta.label),
              style: KitSettingsType.button(context, color: fg),
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive multi-surface Liquid Glass preview card showing live refraction
/// & frost differences across Dock, Menu, and Popover surfaces simultaneously.
class _LiquidGlassPreviewCard extends StatelessWidget {
  const _LiquidGlassPreviewCard({
    required this.frost,
    required this.useSystemGlass,
  });

  final double frost;
  final bool useSystemGlass;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final dockMat = kitMaterialOf(context, KitTier.dock);
    final menuMat = kitMaterialOf(context, KitTier.menu);
    final popoverMat = kitMaterialOf(context, KitTier.popover);
    final ink = dark ? const Color(0xffffffff) : const Color(0xff141820);
    final softInk = ink.withValues(alpha: 0.65);

    Widget caption(String text) => Text(
      text,
      style: KitSettingsType.caption(context).copyWith(
        fontSize: 10,
        fontWeight: FontWeight.w600,
        color: const Color(0xffffffff),
        shadows: const <Shadow>[
          Shadow(color: Color(0x88000000), blurRadius: 4),
        ],
      ),
    );

    Widget appDot(Color c) => Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(4),
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 126,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              // Scenic sky + foliage + sunlit architectural backdrop so both
              // clear refraction and frosted legibility are immediately legible.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Color(0xff5fa8e8),
                      Color(0xff9ad0f5),
                      Color(0xff4f8f54),
                      Color(0xff2d5a34),
                    ],
                    stops: <double>[0.0, 0.42, 0.72, 1.0],
                  ),
                ),
              ),
              Positioned(
                right: -24,
                top: -12,
                child: Container(
                  width: 150,
                  height: 92,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(46),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[Color(0xfff5f3ec), Color(0xffcfd7df)],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                top: 12,
                bottom: 24,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // 1. Popover surface (Control Centre / Wi-Fi pill)
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          caption(context.tr('Popovers & Control Centre')),
                          const SizedBox(height: 5),
                          Expanded(
                            child: KitGlass(
                              material: popoverMat,
                              tier: KitTier.popover,
                              radius: 14,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: Row(
                                  children: <Widget>[
                                    Icon(BarIcons.wifi, size: 14, color: ink),
                                    const SizedBox(width: 6),
                                    Icon(
                                      BarIcons.bluetooth,
                                      size: 14,
                                      color: ink,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        context.tr('Search'),
                                        overflow: TextOverflow.ellipsis,
                                        style: KitSettingsType.note(
                                          context,
                                        ).copyWith(color: softInk),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // 2. Context Menu surface (calmer, higher legibility frost)
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          caption(context.tr('Context Menus')),
                          const SizedBox(height: 5),
                          Expanded(
                            child: KitGlass(
                              material: menuMat,
                              tier: KitTier.menu,
                              radius: 12,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 6,
                                ),
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceEvenly,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Container(
                                      height: 6,
                                      width: 48,
                                      decoration: BoxDecoration(
                                        color: ink.withValues(alpha: 0.72),
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                    Container(
                                      height: 6,
                                      width: 34,
                                      decoration: BoxDecoration(
                                        color: ink.withValues(alpha: 0.42),
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // 3. Dock surface (sculpted liquid capsule)
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          caption(context.tr('Dock')),
                          const SizedBox(height: 5),
                          Expanded(
                            child: Center(
                              child: SizedBox(
                                height: 30,
                                child: KitGlass(
                                  material: dockMat,
                                  tier: KitTier.dock,
                                  radius: 15,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        appDot(const Color(0xff007aff)),
                                        const SizedBox(width: 5),
                                        appDot(const Color(0xff30d158)),
                                        const SizedBox(width: 5),
                                        appDot(const Color(0xffff9f0a)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 6,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    caption(
                      useSystemGlass
                          ? context.tr('Follow system')
                          : frost <= 0.25
                          ? context.tr('Clear glass')
                          : frost >= 0.75
                          ? context.tr('Tinted')
                          : context.tr('Balanced'),
                    ),
                    if (kitGlassSurfaces.hasAnyOverrides)
                      caption(context.tr('Custom')),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared chip-selector row with per-row Reset link for open/popover animations.
Widget _motionChipRow<M>(
  BuildContext context, {
  required String label,
  required M value,
  required M defaultValue,
  required List<M> values,
  required String Function(M) labelFor,
  required ValueChanged<M> onSelected,
}) => Padding(
  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Row(
        children: <Widget>[
          Expanded(
            child: Text(label, style: KitSettingsType.rowLabel(context)),
          ),
          if (value != defaultValue)
            Pressable(
              onTap: () => onSelected(defaultValue),
              scale: 0.96,
              child: Text(
                context.tr('Reset'),
                style: KitSettingsType.caption(
                  context,
                  color: KitStyle.of(context).accent(context.shellTheme),
                ).copyWith(fontWeight: FontWeight.w500),
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: <Widget>[
          for (final motion in values)
            KitSettingsChip(
              label: labelFor(motion),
              selected: value == motion,
              onTap: () => onSelected(motion),
            ),
        ],
      ),
    ],
  ),
);
