import 'dart:math' as math;

import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_shell_kit/kit_layer.dart';
import 'package:denial_shell_kit/kit_options_ui.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:denial_shell_kit/kit_widgets.dart';
import 'package:flutter/material.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_icons.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_type.dart';
import '../l10n.dart';
import 'mac_kit.dart';
import 'weather_widget.dart' show setWidgetWeatherCity;
import 'widgets.dart';
import 'world_clock_card.dart'
    show
        parseWorldClockCities,
        showWorldClockCityPickerDialog,
        worldClockCities,
        worldClockCitiesToJson;

const String widgetGalleryDialogKey = 'denial_topbar.widget_gallery';

const List<int?> _accentChoices = <int?>[
  null,
  0x0a84ff,
  0x30d158,
  0xff9f0a,
  0xff453a,
  0xbf5af2,
  0x64d2ff,
];

const List<String?> _customIconChoices = <String?>[
  null,
  'cpu',
  'clock',
  'calendar',
  'globe',
  'sun.max.fill',
  'battery.full',
  'internaldrive',
  'network',
  'play.fill',
  'speaker.wave.3',
  'timer',
  'checkmark',
  'note.text',
  'keyboard',
  'photo',
  'colorize',
  'system_update',
  'info',
  'calculate',
  'checklist',
  'event',
  'vpn_lock',
  'exposure_plus_1',
  'battery_charging_full',
];

const List<KitPartOption> _timerOptionsSchema = <KitPartOption>[
  KitPartOption.intRange(
    key: 'defaultMinutes',
    label: 'Default duration',
    defaultValue: 5,
    min: 1,
    max: 120,
    step: 1,
    unit: 'm',
  ),
  KitPartOption.text(
    key: 'presets',
    label: 'Quick presets (minutes)',
    defaultValue: '1,5,10,15',
    placeholder: '1,5,10,15',
  ),
];

/// Opens the floating macOS-style Widget Gallery modal with search, category
/// filtering, live S/M/L previews, and full Custom Widget create/edit support.
void showWidgetGalleryDialog({
  required WidgetRef ref,
  required ShellServices services,
  required List<String> activeIds,
  required void Function(String id, KitWidgetSize size) onAdd,
  void Function(String id)? onRemoveFromGrid,
  void Function(String id, KitWidgetSize size)? onResizeActive,
  bool keepPanelOpen = false,
  KitCustomWidgetDef? editingCustom,
}) {
  final sceneW = MediaQuery.maybeSizeOf(ref.context)?.width ?? 1280.0;
  final sideBySide = keepPanelOpen && sceneW >= 960;
  final width = sideBySide
      ? math.min(680.0, math.max(460.0, sceneW - 430))
      : math.min(680.0, math.max(420.0, sceneW - 64));
  showKitDialog(
    ref: ref,
    width: width,
    keyName: widgetGalleryDialogKey,
    debugLabel: 'Widget gallery',
    closeOpenPanel: !keepPanelOpen,
    alignment: sideBySide ? const Alignment(-0.36, 0.0) : Alignment.center,
    insetPadding: sideBySide
        ? const EdgeInsets.fromLTRB(24, 44, 396, 32)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
    builder: (context, close) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: math.min(640.0, MediaQuery.sizeOf(context).height - 80),
      ),
      child: WidgetGallery(
        services: services,
        activeIds: activeIds,
        initialEdit: editingCustom,
        onAdd: (id, size) {
          onAdd(id, size);
        },
        onRemoveFromGrid: onRemoveFromGrid,
        onResizeActive: onResizeActive,
        onClose: close,
      ),
    ),
  );
}

/// Visual Widget Gallery for Notification Centre:
/// - Two-column macOS Tahoe layout (category sidebar + live preview gallery)
/// - Glass vs Color card style toggle
/// - Live S / M / L widget previews & live Add / Remove / Resize sync
/// - Full Create & Edit Custom Widget form (Command / Shortcut / Note)
class WidgetGallery extends ConsumerStatefulWidget {
  const WidgetGallery({
    required this.activeIds,
    required this.onAdd,
    this.services,
    this.initialEdit,
    this.onRemoveFromGrid,
    this.onResizeActive,
    this.onClose,
    super.key,
  });

  final ShellServices? services;
  final List<String> activeIds;
  final KitCustomWidgetDef? initialEdit;
  final void Function(String id, KitWidgetSize size) onAdd;
  final void Function(String id)? onRemoveFromGrid;
  final void Function(String id, KitWidgetSize size)? onResizeActive;
  final VoidCallback? onClose;

  @override
  ConsumerState<WidgetGallery> createState() => _WidgetGalleryState();
}

class _WidgetGalleryState extends ConsumerState<WidgetGallery> {
  late final Set<String> _activeIds = Set<String>.of(widget.activeIds);
  KitWidgetCategory? _category;
  final Map<String, KitWidgetSize> _pickedSize = <String, KitWidgetSize>{};
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String? _configuringId;

  bool _creating = false;
  String? _editingCustomId;
  KitCustomWidgetKind _newKind = KitCustomWidgetKind.command;
  KitWidgetSize _newSize = KitWidgetSize.medium;
  int? _newAccentRgb;
  String? _newIconName;
  KitCustomWidgetFormat _newFormat = KitCustomWidgetFormat.text;
  bool _newShowHeader = true;
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _subtitleCtrl = TextEditingController();
  final TextEditingController _bodyCtrl = TextEditingController();
  final TextEditingController _refreshCtrl = TextEditingController(text: '30');
  final TextEditingController _unitCtrl = TextEditingController();
  final TextEditingController _maxValueCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    ensureCustomWidgetsLoaded();
    kitWidgetRegistry.addListener(_refresh);
    _searchCtrl.addListener(() {
      final q = _searchCtrl.text.trim().toLowerCase();
      if (q != _query && mounted) setState(() => _query = q);
    });
    if (widget.initialEdit != null) {
      _beginEditCustom(widget.initialEdit!);
    }
  }

  @override
  void dispose() {
    kitWidgetRegistry.removeListener(_refresh);
    _searchCtrl.dispose();
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _bodyCtrl.dispose();
    _refreshCtrl.dispose();
    _unitCtrl.dispose();
    _maxValueCtrl.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _beginEditCustom(KitCustomWidgetDef def) {
    _editingCustomId = def.id;
    _newKind = def.kind;
    _newSize = def.defaultSize;
    _newAccentRgb = def.accentRgb;
    _newIconName = def.iconName;
    _newFormat = def.format;
    _newShowHeader = def.showHeader;
    _titleCtrl.text = def.title;
    _subtitleCtrl.text = def.subtitle;
    _bodyCtrl.text =
        def.kind == KitCustomWidgetKind.note ? def.noteText : def.command;
    _refreshCtrl.text = '${def.refreshSeconds}';
    _unitCtrl.text = def.unit;
    _maxValueCtrl.text = def.maxValue == null ? '' : '${def.maxValue}';
    _creating = true;
  }

  void _resetForm() {
    _editingCustomId = null;
    _newKind = KitCustomWidgetKind.command;
    _newSize = KitWidgetSize.medium;
    _newAccentRgb = null;
    _newIconName = null;
    _newFormat = KitCustomWidgetFormat.text;
    _newShowHeader = true;
    _titleCtrl.clear();
    _subtitleCtrl.clear();
    _bodyCtrl.clear();
    _refreshCtrl.text = '30';
    _unitCtrl.clear();
    _maxValueCtrl.clear();
  }

  void _saveCustom() {
    final title = _titleCtrl.text.trim();
    final subtitle = _subtitleCtrl.text.trim();
    final body = _bodyCtrl.text.trim();
    if (title.isEmpty) return;
    final parsedSec = int.tryParse(_refreshCtrl.text.trim()) ?? 30;
    final refresh = parsedSec == 0 ? 0 : parsedSec.clamp(5, 3600);
    final parsedMax = double.tryParse(_maxValueCtrl.text.trim());
    final maxValue = parsedMax != null && parsedMax.isFinite && parsedMax > 0
        ? parsedMax
        : null;
    final isEdit = _editingCustomId != null;
    final id = _editingCustomId ?? kitWidgetRegistry.freshCustomId(title);
    final def = KitCustomWidgetDef(
      id: id,
      title: title,
      subtitle: subtitle,
      iconName: _newIconName,
      kind: _newKind,
      command: _newKind == KitCustomWidgetKind.note ? '' : body,
      noteText: _newKind == KitCustomWidgetKind.note ? body : '',
      refreshSeconds: refresh,
      accentRgb: _newAccentRgb,
      format: _newFormat,
      showHeader: _newShowHeader,
      unit: _unitCtrl.text.trim(),
      maxValue: maxValue,
      defaultSize: _newSize,
    );
    final chosenSize = _newSize;
    kitWidgetRegistry.registerCustom(def);
    persistCustomWidgets();
    _resetForm();
    final shouldAdd = !isEdit || !_activeIds.contains(id);
    setState(() {
      _creating = false;
      if (shouldAdd) _activeIds.add(id);
    });
    if (shouldAdd) {
      widget.onAdd(id, chosenSize);
    }
  }

  void _saveWidgetOptions(String id, Map<String, Object?> next) {
    ref
        .read(barSettingsProvider.notifier)
        .save((s) => s.withWidgetOptions(id, next));
    if (id == 'weather' &&
        next['city'] is String &&
        (next['city'] as String).trim().isNotEmpty) {
      setWidgetWeatherCity(next['city'] as String);
    } else if (id == 'clock' && next['digital'] is bool) {
      setWidgetClockDigital(next['digital'] as bool);
    }
  }

  bool _canConfigure(KitWidgetSpec spec) =>
      !spec.isCustom &&
      (spec.hasOptions || spec.id == 'worldclock' || spec.id == 'timer');

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final items = <KitWidgetSpec>[
      for (final spec in kitWidgetRegistry.all)
        if ((_category == null || spec.category == _category) &&
            (_query.isEmpty ||
                spec.title.toLowerCase().contains(_query) ||
                context.tr(spec.title).toLowerCase().contains(_query) ||
                spec.description.toLowerCase().contains(_query) ||
                context.tr(spec.description).toLowerCase().contains(_query)))
          spec,
    ];

    Widget chip(String label, bool selected, VoidCallback onTap) => Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: BorderRadius.circular(style.pill(24)),
      child: Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(style.pill(24)),
          color: selected ? accent : ink.withValues(alpha: 0.08),
        ),
        child: Text(
          label,
          style: BarType.caption.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: selected ? style.onAccent(theme) : ink,
          ),
        ),
      ),
    );

    (Color, IconData) categoryBadge(KitWidgetCategory? cat) => switch (cat) {
      null => (const Color(0xff0a84ff), BarIcons.squareGrid),
      KitWidgetCategory.essentials => (
        const Color(0xffff9f0a),
        BarIcons.sunMaxFill,
      ),
      KitWidgetCategory.system => (const Color(0xff5e5ce6), BarIcons.cpu),
      KitWidgetCategory.media => (const Color(0xffff2d55), BarIcons.playFill),
      KitWidgetCategory.productivity => (
        const Color(0xff30d158),
        BarIcons.checkmark,
      ),
      KitWidgetCategory.custom => (
        const Color(0xffbf5af2),
        BarIcons.paintbrushFill,
      ),
    };

    Widget sidebarRow(KitWidgetCategory? cat, String label) {
      final selected = _category == cat;
      final (badgeColour, badgeIcon) = categoryBadge(cat);
      return Pressable(
        onTap: () => setState(() => _category = cat),
        scale: Pressable.large,
        wash: true,
        shape: BorderRadius.circular(style.corner(8)),
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(style.corner(8)),
            color: selected
                ? accent.withValues(alpha: 0.16)
                : const Color(0x00000000),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: badgeColour,
                  borderRadius: BorderRadius.circular(style.corner(6)),
                ),
                child: BarGlyph(
                  badgeIcon,
                  size: 11,
                  color: const Color(0xffffffff),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.caption.copyWith(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? accent : ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final customForm = Reveal(
      open: _creating,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: ink.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(style.corner(12)),
            border: style.controlLine(theme),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  for (final kind in KitCustomWidgetKind.values) ...<Widget>[
                    chip(
                      context.tr(switch (kind) {
                        KitCustomWidgetKind.command => 'Command',
                        KitCustomWidgetKind.shortcut => 'Shortcut',
                        KitCustomWidgetKind.note => 'Note',
                      }),
                      _newKind == kind,
                      () => setState(() => _newKind = kind),
                    ),
                    const SizedBox(width: 6),
                  ],
                  const Spacer(),
                  if (_newKind == KitCustomWidgetKind.command)
                    Text(
                      context.tr('Runs via sh -c as your user'),
                      style: BarType.caption.copyWith(
                        fontSize: 10.5,
                        color: theme.colors.textTertiary,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _field(
                      context,
                      _titleCtrl,
                      context.tr('Widget title'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _field(
                      context,
                      _subtitleCtrl,
                      context.tr('Subtitle (optional)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _field(
                      context,
                      _bodyCtrl,
                      context.tr(switch (_newKind) {
                        KitCustomWidgetKind.command =>
                          'Shell command (e.g. uptime -p)',
                        KitCustomWidgetKind.shortcut => 'Command to launch',
                        KitCustomWidgetKind.note => 'Note text',
                      }),
                    ),
                  ),
                  if (_newKind == KitCustomWidgetKind.command) ...<Widget>[
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 88,
                      child: _field(
                        context,
                        _refreshCtrl,
                        context.tr('Refresh (s)'),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final fmt in KitCustomWidgetFormat.values) ...<Widget>[
                      chip(
                        context.tr(switch (fmt) {
                          KitCustomWidgetFormat.text => 'Text',
                          KitCustomWidgetFormat.gauge => 'Gauge',
                          KitCustomWidgetFormat.badge => 'Badge',
                          KitCustomWidgetFormat.progress => 'Progress',
                        }),
                        _newFormat == fmt,
                        () => setState(() => _newFormat = fmt),
                      ),
                      const SizedBox(width: 5),
                    ],
                    const SizedBox(width: 6),
                    chip(
                      context.tr('Show Header'),
                      _newShowHeader,
                      () => setState(() => _newShowHeader = !_newShowHeader),
                    ),
                  ],
                ),
              ),
              if (_newKind == KitCustomWidgetKind.command ||
                  _newFormat != KitCustomWidgetFormat.text) ...<Widget>[
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _field(context, _unitCtrl, context.tr('Unit')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _field(
                        context,
                        _maxValueCtrl,
                        context.tr('Max Value'),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final iconName in _customIconChoices) ...<Widget>[
                      Pressable(
                        onTap: () => setState(() => _newIconName = iconName),
                        scale: Pressable.small,
                        wash: true,
                        shape: BorderRadius.circular(style.corner(8)),
                        child: Container(
                          width: 26,
                          height: 24,
                          margin: const EdgeInsets.only(right: 4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              style.corner(8),
                            ),
                            color: _newIconName == iconName
                                ? accent
                                : ink.withValues(alpha: 0.07),
                          ),
                          child: iconName == null
                              ? Text(
                                  context.tr('Auto'),
                                  style: BarType.caption.copyWith(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w600,
                                    color: _newIconName == iconName
                                        ? style.onAccent(theme)
                                        : ink,
                                  ),
                                )
                              : BarGlyph(
                                  barIconForName(iconName),
                                  size: 12,
                                  color: _newIconName == iconName
                                      ? style.onAccent(theme)
                                      : ink,
                                ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  for (final s in KitWidgetSize.values) ...<Widget>[
                    chip(
                      s.gridLabel,
                      _newSize == s,
                      () => setState(() => _newSize = s),
                    ),
                    const SizedBox(width: 4),
                  ],
                  const SizedBox(width: 8),
                  for (final rgb in _accentChoices) ...<Widget>[
                    Pressable(
                      onTap: () => setState(() => _newAccentRgb = rgb),
                      shape: style.disc(18),
                      child: Container(
                        width: 18,
                        height: 18,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(
                          borderRadius: style.disc(18),
                          color: rgb == null
                              ? ink.withValues(alpha: 0.14)
                              : Color(0xff000000 | rgb),
                          border: Border.all(
                            color: _newAccentRgb == rgb
                                ? ink
                                : const Color(0x00000000),
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  chip(
                    context.tr(_editingCustomId == null ? 'Create' : 'Save'),
                    true,
                    _saveCustom,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    final galleryList = items.isEmpty
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Text(
                context.tr('No matching widgets.'),
                style: BarType.caption.copyWith(
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
          )
        : Column(
            children: <Widget>[
              for (final spec in items) ...<Widget>[
                _GalleryItem(
                  spec: spec,
                  services: widget.services,
                  options: settings.widgetOptionsFor(spec.id),
                  onOptionsChanged: (next) => _saveWidgetOptions(spec.id, next),
                  added: _activeIds.contains(spec.id),
                  configuring: _configuringId == spec.id,
                  picked: _pickedSize[spec.id] ?? spec.defaultSize,
                  onPickSize: (sz) {
                    setState(() => _pickedSize[spec.id] = sz);
                    if (_activeIds.contains(spec.id)) {
                      widget.onResizeActive?.call(spec.id, sz);
                    }
                  },
                  onToggleAdd: () {
                    final isAdded = _activeIds.contains(spec.id);
                    if (isAdded && widget.onRemoveFromGrid != null) {
                      setState(() => _activeIds.remove(spec.id));
                      widget.onRemoveFromGrid!(spec.id);
                    } else if (!isAdded) {
                      setState(() => _activeIds.add(spec.id));
                      widget.onAdd(
                        spec.id,
                        _pickedSize[spec.id] ?? spec.defaultSize,
                      );
                    }
                  },
                  onConfigure: _canConfigure(spec)
                      ? () => setState(
                          () => _configuringId = _configuringId == spec.id
                              ? null
                              : spec.id,
                        )
                      : null,
                  onEditCustom: spec.custom != null
                      ? () => setState(() => _beginEditCustom(spec.custom!))
                      : null,
                  onDeleteCustom: spec.isCustom
                      ? () {
                          setState(() => _activeIds.remove(spec.id));
                          widget.onRemoveFromGrid?.call(spec.id);
                          kitWidgetRegistry.removeCustom(spec.id);
                          persistCustomWidgets();
                        }
                      : null,
                ),
                if (_configuringId == spec.id)
                  _WidgetConfigPanel(
                    spec: spec,
                    options: settings.widgetOptionsFor(spec.id),
                    onChanged: (next) => _saveWidgetOptions(spec.id, next),
                    onReset: () => _saveWidgetOptions(
                      spec.id,
                      const <String, Object?>{},
                    ),
                    onPickWorldCities: () {
                      final opts = settings.widgetOptionsFor('worldclock');
                      final cur = parseWorldClockCities(opts['cities']);
                      showWorldClockCityPickerDialog(
                        ref: ref,
                        initialCities: cur.isNotEmpty
                            ? cur
                            : worldClockCities.value,
                        onSaved: (cities) => _saveWidgetOptions(
                          'worldclock',
                          <String, Object?>{
                            ...opts,
                            'cities': worldClockCitiesToJson(cities),
                          },
                        ),
                      );
                    },
                  ),
              ],
            ],
          );

    final styleSwitch = ValueListenableBuilder<KitWidgetStyle?>(
      valueListenable: kitWidgetStyle,
      builder: (context, override, _) {
        final wStyle = override ?? KitStyle.of(context).widgetStyle;
        return Row(
          children: <Widget>[
            Expanded(
              child: chip(
                context.tr('Glass'),
                wStyle == KitWidgetStyle.glass,
                () => kitWidgetStyle.value = KitWidgetStyle.glass,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: chip(
                context.tr('Color'),
                wStyle == KitWidgetStyle.color,
                () => kitWidgetStyle.value = KitWidgetStyle.color,
              ),
            ),
          ],
        );
      },
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 520) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Widget Gallery'),
                        style: BarType.title.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                    ),
                    chip(
                      context.tr(_creating ? 'Close Form' : '+ Custom'),
                      _creating,
                      () => setState(() {
                        if (_creating) {
                          _creating = false;
                          _resetForm();
                        } else {
                          _resetForm();
                          _creating = true;
                        }
                      }),
                    ),
                    if (widget.onClose != null) ...<Widget>[
                      const SizedBox(width: 8),
                      Pressable(
                        onTap: widget.onClose,
                        scale: Pressable.small,
                        wash: true,
                        shape: style.disc(26),
                        child: Container(
                          width: 26,
                          height: 26,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: ink.withValues(alpha: 0.08),
                            borderRadius: style.disc(26),
                          ),
                          child: BarGlyph(BarIcons.xmark, size: 11, color: ink),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                _field(context, _searchCtrl, context.tr('Search widgets…')),
                const SizedBox(height: 8),
                styleSwitch,
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      chip(
                        context.tr('All'),
                        _category == null,
                        () => setState(() => _category = null),
                      ),
                      for (final cat in KitWidgetCategory.values) ...<Widget>[
                        const SizedBox(width: 6),
                        chip(
                          context.tr(cat.label),
                          _category == cat,
                          () => setState(() => _category = cat),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: <Widget>[customForm, galleryList],
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        final sidebar = Container(
          width: 172,
          decoration: BoxDecoration(
            color: ink.withValues(alpha: 0.035),
            border: Border(right: BorderSide(color: theme.colors.hairline)),
          ),
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _field(context, _searchCtrl, context.tr('Search widgets…')),
              const SizedBox(height: 12),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      sidebarRow(null, context.tr('All')),
                      const SizedBox(height: 3),
                      for (final cat in KitWidgetCategory.values) ...<Widget>[
                        sidebarRow(cat, context.tr(cat.label)),
                        const SizedBox(height: 3),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              chip(
                context.tr(_creating ? 'Close Form' : '+ Custom'),
                _creating,
                () => setState(() {
                  if (_creating) {
                    _creating = false;
                    _resetForm();
                  } else {
                    _resetForm();
                    _creating = true;
                  }
                }),
              ),
              const SizedBox(height: 8),
              styleSwitch,
            ],
          ),
        );

        final rightPane = Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 10),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        _category == null
                            ? context.tr('Widget Gallery')
                            : context.tr(_category!.label),
                        style: BarType.title.copyWith(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                    ),
                    if (widget.onClose != null)
                      Pressable(
                        onTap: widget.onClose,
                        scale: Pressable.small,
                        wash: true,
                        shape: style.disc(26),
                        child: Container(
                          width: 26,
                          height: 26,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: ink.withValues(alpha: 0.08),
                            borderRadius: style.disc(26),
                          ),
                          child: BarGlyph(BarIcons.xmark, size: 11, color: ink),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                  child: Column(children: <Widget>[customForm, galleryList]),
                ),
              ),
              Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: theme.colors.hairline)),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr(
                          'Click to add, resize, or remove widgets live…',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          fontSize: 11.5,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (widget.onClose != null)
                      chip(context.tr('Done'), true, widget.onClose!),
                  ],
                ),
              ),
            ],
          ),
        );

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[sidebar, rightPane],
        );
      },
    );
  }

  Widget _field(
    BuildContext context,
    TextEditingController ctrl,
    String hint,
  ) {
    final theme = context.shellTheme;
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: theme.colors.textPrimary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(KitStyle.of(context).corner(8)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: TextField(
          controller: ctrl,
          style: BarType.caption.copyWith(
            fontSize: 12,
            color: theme.colors.textPrimary,
          ),
          decoration: InputDecoration(
            isDense: true,
            border: InputBorder.none,
            hintText: hint,
            hintStyle: BarType.caption.copyWith(
              fontSize: 12,
              color: theme.colors.textTertiary,
            ),
          ),
        ),
      ),
    );
  }
}

class _WidgetConfigPanel extends StatelessWidget {
  const _WidgetConfigPanel({
    required this.spec,
    required this.options,
    required this.onChanged,
    required this.onReset,
    required this.onPickWorldCities,
  });

  final KitWidgetSpec spec;
  final Map<String, Object?> options;
  final ValueChanged<Map<String, Object?>> onChanged;
  final VoidCallback onReset;
  final VoidCallback onPickWorldCities;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    if (spec.id == 'worldclock') {
      final parsed = parseWorldClockCities(options['cities']);
      final active = parsed.isNotEmpty ? parsed : worldClockCities.value;
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: ink.withValues(alpha: 0.045),
          borderRadius: BorderRadius.circular(style.corner(12)),
          border: style.controlLine(theme),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    context.tr('World Clock Cities'),
                    style: BarType.title.copyWith(
                      fontSize: 12.5,
                      color: ink,
                    ),
                  ),
                  Text(
                    active.map((e) => context.tr(e.$1)).join(', '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.caption.copyWith(
                      fontSize: 11,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Pressable(
              onTap: onPickWorldCities,
              scale: Pressable.small,
              wash: true,
              shape: BorderRadius.circular(style.pill(26)),
              child: Container(
                height: 26,
                padding: const EdgeInsets.symmetric(horizontal: 11),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(style.pill(26)),
                ),
                child: Text(
                  context.tr('Configure'),
                  style: BarType.caption.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: style.onAccent(theme),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final schema = spec.optionsSchema.isNotEmpty
        ? spec.optionsSchema
        : (spec.id == 'timer' ? _timerOptionsSchema : const <KitPartOption>[]);
    if (schema.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: KitOptionsEditor(
        title: context.tr('Options'),
        schema: schema,
        defaults: spec.defaultOptions,
        values: options,
        onChanged: onChanged,
        onReset: options.isNotEmpty ? onReset : null,
      ),
    );
  }
}

class _GalleryItem extends StatelessWidget {
  const _GalleryItem({
    required this.spec,
    required this.added,
    required this.picked,
    required this.onPickSize,
    required this.onToggleAdd,
    this.services,
    this.options = const <String, Object?>{},
    this.onOptionsChanged,
    this.configuring = false,
    this.onConfigure,
    this.onEditCustom,
    this.onDeleteCustom,
  });

  final KitWidgetSpec spec;
  final ShellServices? services;
  final Map<String, Object?> options;
  final ValueChanged<Map<String, Object?>>? onOptionsChanged;
  final bool added;
  final bool configuring;
  final KitWidgetSize picked;
  final ValueChanged<KitWidgetSize> onPickSize;
  final VoidCallback onToggleAdd;
  final VoidCallback? onConfigure;
  final VoidCallback? onEditCustom;
  final VoidCallback? onDeleteCustom;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final wStyle = KitStyle.of(context).widgetStyle;
    final showLivePreview = services != null;
    final previewW = picked.w == 2 ? 148.0 : 76.0;
    final previewH = picked.h == 2 ? 112.0 : 76.0;
    final fullW = picked.w == 2 ? 344.0 : 166.0;
    final fullH = picked.h == 2 ? 344.0 : 166.0;
    final plate = widgetPlate(spec.id, theme, style: wStyle);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.055),
        borderRadius: BorderRadius.circular(style.corner(12)),
        border: style.controlLine(theme),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          if (showLivePreview) ...<Widget>[
            Container(
              width: previewW,
              height: previewH,
              decoration: BoxDecoration(
                color: plate ?? theme.colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(style.corner(12)),
                border: Border.all(color: theme.colors.hairline, width: 0.8),
              ),
              clipBehavior: Clip.antiAlias,
              child: IgnorePointer(
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: SizedBox(
                    width: fullW,
                    height: fullH,
                    child: buildBarWidget(
                      spec.id,
                      services!,
                      166,
                      size: picked,
                      widgetStyle: wStyle,
                      options: options,
                      onOptionsChanged: onOptionsChanged,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(style.corner(7)),
                      ),
                      child: BarGlyph(
                        barIconForName(
                          spec.iconName,
                          fallback: widgetIconFor(spec.id),
                        ),
                        size: 13,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            spec.isCustom
                                ? spec.title
                                : context.tr(spec.title),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BarType.title.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: ink,
                            ),
                          ),
                          if (spec.description.isNotEmpty)
                            Text(
                              spec.isCustom
                                  ? spec.description
                                  : context.tr(spec.description),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BarType.caption.copyWith(
                                fontSize: 11,
                                color: theme.colors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    if (spec.supportedSizes.length > 1)
                      for (final sz in spec.supportedSizes) ...<Widget>[
                        Pressable(
                          onTap: () => onPickSize(sz),
                          scale: Pressable.small,
                          wash: true,
                          shape: BorderRadius.circular(style.corner(7)),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: picked == sz
                                  ? accent.withValues(alpha: 0.2)
                                  : ink.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(
                                style.corner(7),
                              ),
                              border: picked == sz
                                  ? Border.all(
                                      color: accent.withValues(alpha: 0.6),
                                      width: 0.8,
                                    )
                                  : null,
                            ),
                            child: Text(
                              '${context.tr(sz.label)} ${sz.gridLabel}',
                              style: BarType.caption.copyWith(
                                fontSize: 10.5,
                                fontWeight: picked == sz
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: picked == sz
                                    ? accent
                                    : theme.colors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                    const Spacer(),
                    if (onConfigure != null) ...<Widget>[
                      Pressable(
                        onTap: onConfigure,
                        scale: Pressable.small,
                        wash: true,
                        shape: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: configuring
                              ? BoxDecoration(
                                  color: accent.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(8),
                                )
                              : null,
                          child: BarGlyph(
                            BarIcons.sliderHorizontal3,
                            size: 12,
                            color: configuring
                                ? accent
                                : theme.colors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                    ],
                    if (onEditCustom != null) ...<Widget>[
                      Pressable(
                        onTap: onEditCustom,
                        scale: Pressable.small,
                        wash: true,
                        shape: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.all(5),
                          child: BarGlyph(
                            BarIcons.gear,
                            size: 12,
                            color: theme.colors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                    ],
                    if (onDeleteCustom != null) ...<Widget>[
                      Pressable(
                        onTap: onDeleteCustom,
                        scale: Pressable.small,
                        wash: true,
                        shape: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.all(5),
                          child: BarGlyph(
                            BarIcons.trash,
                            size: 12,
                            color: theme.colors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Pressable(
                      onTap: onToggleAdd,
                      scale: Pressable.small,
                      wash: true,
                      shape: BorderRadius.circular(style.pill(24)),
                      child: Container(
                        height: 24,
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: added ? const Color(0x22ff453a) : accent,
                          borderRadius: BorderRadius.circular(style.pill(24)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (added) ...<Widget>[
                              const BarGlyph(
                                BarIcons.checkmark,
                                size: 10,
                                color: Color(0xffff453a),
                              ),
                              const SizedBox(width: 4),
                            ],
                            Text(
                              context.tr(added ? 'Remove' : 'Add'),
                              style: BarType.caption.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: added
                                    ? const Color(0xffff453a)
                                    : style.onAccent(theme),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
