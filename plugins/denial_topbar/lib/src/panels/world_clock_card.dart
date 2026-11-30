import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_shell_kit/detached_run.dart';
import 'package:denial_shell_kit/kit_layer.dart';
import 'package:denial_shell_kit/kit_store.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:denial_shell_kit/kit_widgets.dart';
import 'package:flutter/material.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_icons.dart';
import '../bar_type.dart';
import '../l10n.dart';
import 'mac_kit.dart';
import 'nc_parts.dart';

/// Curated city catalog users can cycle/toggle for World Clock.
const List<(String, String)> worldClockCatalog = <(String, String)>[
  ('Cupertino', 'America/Los_Angeles'),
  ('New York', 'America/New_York'),
  ('London', 'Europe/London'),
  ('Beijing', 'Asia/Shanghai'),
  ('Tokyo', 'Asia/Tokyo'),
  ('Paris', 'Europe/Paris'),
  ('Berlin', 'Europe/Berlin'),
  ('Singapore', 'Asia/Singapore'),
  ('Sydney', 'Australia/Sydney'),
  ('Seoul', 'Asia/Seoul'),
  ('Dubai', 'Asia/Dubai'),
  ('Toronto', 'America/Toronto'),
  ('San Francisco', 'America/Los_Angeles'),
  ('Chicago', 'America/Chicago'),
  ('Hong Kong', 'Asia/Hong_Kong'),
  ('Taipei', 'Asia/Taipei'),
  ('Mumbai', 'Asia/Kolkata'),
  ('Zurich', 'Europe/Zurich'),
  ('São Paulo', 'America/Sao_Paulo'),
];

/// Parses a list of `(city, zone)` pairs from persisted JSON options.
List<(String, String)> parseWorldClockCities(Object? raw) {
  if (raw is! List) return const <(String, String)>[];
  final parsed = <(String, String)>[];
  final seen = <String>{};
  for (final entry in raw) {
    if (entry is Map && entry['c'] is String && entry['z'] is String) {
      final city = (entry['c'] as String).trim();
      final zone = (entry['z'] as String).trim();
      if (city.isNotEmpty && zone.isNotEmpty && seen.add('$city|$zone')) {
        parsed.add((city, zone));
      }
    } else if (entry is String) {
      final zone = entry.trim();
      if (zone.isEmpty) continue;
      final found = worldClockCatalog.where((e) => e.$2 == zone).firstOrNull;
      final city = found?.$1 ?? zone.split('/').last.replaceAll('_', ' ');
      if (seen.add('$city|$zone')) {
        parsed.add((city, zone));
      }
    }
  }
  return parsed;
}

/// Serializes `(city, zone)` pairs into JSON-compatible maps.
List<Map<String, String>> worldClockCitiesToJson(
  List<(String, String)> cities,
) => <Map<String, String>>[
  for (final (city, zone) in cities) <String, String>{'c': city, 'z': zone},
];

/// Persisted list of `(city, zone)` pairs shown by World Clock (supports >4 cities).
final ValueNotifier<List<(String, String)>> worldClockCities =
    ValueNotifier<List<(String, String)>>(_loadStoredWorldCities());

List<(String, String)> _loadStoredWorldCities() {
  final parsed = parseWorldClockCities(kitStore.read()['widgetWorldCities']);
  if (parsed.isNotEmpty) return List<(String, String)>.unmodifiable(parsed);
  return WorldClock.defaultCities;
}

void setWorldClockCities(List<(String, String)> next) {
  final list = next.isEmpty
      ? WorldClock.defaultCities
      : List<(String, String)>.unmodifiable(next);
  worldClockCities.value = list;
  WorldClock.invalidate();
  kitStore.put('widgetWorldCities', worldClockCitiesToJson(list));
}

/// One city's local time, read through the host's own zoneinfo.
@immutable
class WorldClock {
  const WorldClock({
    required this.city,
    required this.zone,
    required this.time,
    required this.dayDelta,
  });

  final String city;
  final String zone;
  final String time;

  /// −1 for yesterday, 1 for tomorrow, 0 for the same day.
  final int dayDelta;

  static const List<(String, String)> defaultCities = <(String, String)>[
    ('Cupertino', 'America/Los_Angeles'),
    ('New York', 'America/New_York'),
    ('London', 'Europe/London'),
    ('Beijing', 'Asia/Shanghai'),
  ];

  static List<(String, String)> get cities => worldClockCities.value;

  /// What the last read found, so a card that opens again shows its rows
  /// in its first frame.
  static List<WorldClock> last = const <WorldClock>[];
  static int _lastMinuteKey = -1;
  static String _lastCityKey = '';
  static Future<List<WorldClock>>? _inFlight;

  static void invalidate() {
    last = const <WorldClock>[];
    _lastMinuteKey = -1;
    _lastCityKey = '';
  }

  static String _keyFor(List<(String, String)> list) =>
      list.map((e) => '${e.$1}|${e.$2}').join(',');

  /// Reads all configured cities in one batched detached `sh` command (cached
  /// per wall-clock minute + city list; coalesces concurrent reads; never caches failure).
  static Future<List<WorldClock>> read(
    DateTime now, {
    List<(String, String)>? citiesOverride,
  }) {
    final list = citiesOverride != null && citiesOverride.isNotEmpty
        ? citiesOverride
        : cities;
    final cityKey = _keyFor(list);
    final minuteKey = now.millisecondsSinceEpoch ~/ 60000;
    if (last.isNotEmpty &&
        minuteKey == _lastMinuteKey &&
        cityKey == _lastCityKey) {
      return Future<List<WorldClock>>.value(last);
    }
    return _inFlight ??= _readFresh(now, minuteKey, list, cityKey).whenComplete(
      () {
        _inFlight = null;
      },
    );
  }

  static Future<List<WorldClock>> _readFresh(
    DateTime now,
    int minuteKey,
    List<(String, String)> list,
    String cityKey,
  ) async {
    final localDay = DateTime(now.year, now.month, now.day);
    final script = <String>[
      for (final (_, zone) in list)
        'TZ=${_shQuote(zone)} date "+%H:%M %Y-%m-%d" || echo ""',
    ].join('; ');
    final res = await runDetached(
      'sh',
      <String>['-c', script],
      timeout: const Duration(seconds: 3),
    );
    final clocks = <WorldClock>[];
    if (res.exitCode == 0) {
      final lines = res.stdout.split('\n');
      for (var i = 0; i < list.length && i < lines.length; i++) {
        final parts = lines[i].trim().split(' ');
        if (parts.length != 2) continue;
        final day = DateTime.tryParse(parts[1]);
        clocks.add(
          WorldClock(
            city: list[i].$1,
            zone: list[i].$2,
            time: parts[0],
            dayDelta: day == null ? 0 : day.difference(localDay).inDays,
          ),
        );
      }
    }
    if (clocks.isNotEmpty) {
      _lastMinuteKey = minuteKey;
      _lastCityKey = cityKey;
      last = clocks;
    }
    return last;
  }

  static String _shQuote(String value) =>
      "'${value.replaceAll("'", "'\\''")}'";
}

/// The World Clock widget: Small (1×1) shows the primary city dial (tap to
/// cycle when >1 city); Medium (2×1) shows up to 4 compact dials per page with
/// page cycling when >4 cities are configured; Large (2×2) shows a 2×2 grid
/// or scrollable 2-column grid when >4 cities are configured.
class WorldClockCard extends StatefulWidget {
  const WorldClockCard({
    this.size = KitWidgetSize.medium,
    this.glass = false,
    this.options = const <String, Object?>{},
    this.onOptionsChanged,
    super.key,
  });

  final KitWidgetSize size;
  final bool glass;
  final Map<String, Object?> options;
  final ValueChanged<Map<String, Object?>>? onOptionsChanged;

  @override
  State<WorldClockCard> createState() => _WorldClockCardState();
}

class _WorldClockCardState extends State<WorldClockCard> {
  List<WorldClock> _clocks = WorldClock.last;
  Timer? _tick;
  int _page = 0;

  List<(String, String)> get _configuredCities {
    final fromOpts = parseWorldClockCities(widget.options['cities']);
    return fromOpts.isNotEmpty ? fromOpts : WorldClock.cities;
  }

  @override
  void initState() {
    super.initState();
    worldClockCities.addListener(_onCitiesChanged);
    _refresh();
    // Minute resolution is enough: the dials have no second hand.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  @override
  void didUpdateWidget(covariant WorldClockCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.options['cities'] != widget.options['cities']) {
      _page = 0;
      unawaited(_refresh());
    }
  }

  @override
  void dispose() {
    worldClockCities.removeListener(_onCitiesChanged);
    _tick?.cancel();
    super.dispose();
  }

  void _onCitiesChanged() {
    _page = 0;
    if (mounted) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final clocks = await WorldClock.read(
      DateTime.now(),
      citiesOverride: _configuredCities,
    );
    if (!mounted) return;
    setState(() => _clocks = clocks);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final primary = widget.glass ? theme.colors.textPrimary : NcLook.onNight;
    final secondary = widget.glass
        ? theme.colors.textSecondary
        : NcLook.onNightDim;
    final cities = _configuredCities;
    final matchesCities =
        _clocks.length == cities.length &&
        [
          for (var i = 0; i < cities.length; i++)
            _clocks[i].city == cities[i].$1 && _clocks[i].zone == cities[i].$2,
        ].every((ok) => ok);
    if (_clocks.isEmpty || !matchesCities) {
      final now = DateTime.now();
      final placeholder = <WorldClock>[
        for (final (city, zone) in cities)
          WorldClock(
            city: city,
            zone: zone,
            time:
                '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
            dayDelta: 0,
          ),
      ];
      return Opacity(
        opacity: 0.45,
        child: _buildLayout(context, placeholder, primary, secondary),
      );
    }
    return _buildLayout(context, _clocks, primary, secondary);
  }

  Widget _buildLayout(
    BuildContext context,
    List<WorldClock> clocks,
    Color primary,
    Color secondary,
  ) {
    if (widget.size == KitWidgetSize.small) {
      final idx = _page % clocks.length;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: clocks.length > 1
            ? () => setState(() => _page = (_page + 1) % clocks.length)
            : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: _Dial(
            clock: clocks[idx],
            primary: primary,
            secondary: secondary,
            large: true,
          ),
        ),
      );
    }
    if (widget.size == KitWidgetSize.large) {
      if (clocks.length <= 4) {
        return Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: <Widget>[
              Expanded(
                child: Row(
                  children: <Widget>[
                    for (final clock in clocks.take(2))
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: _Dial(
                            clock: clock,
                            primary: primary,
                            secondary: secondary,
                            large: true,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (clocks.length > 2)
                Expanded(
                  child: Row(
                    children: <Widget>[
                      for (final clock in clocks.skip(2).take(2))
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: _Dial(
                              clock: clock,
                              primary: primary,
                              secondary: secondary,
                              large: true,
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
      return Padding(
        padding: const EdgeInsets.all(12),
        child: GridView.builder(
          padding: EdgeInsets.zero,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.05,
          ),
          itemCount: clocks.length,
          itemBuilder: (context, index) => Padding(
            padding: const EdgeInsets.all(4),
            child: _Dial(
              clock: clocks[index],
              primary: primary,
              secondary: secondary,
              large: true,
            ),
          ),
        ),
      );
    }

    // Medium (2×1): paginate in groups of 4 if >4 cities configured.
    final pages = math.max(1, (clocks.length + 3) ~/ 4);
    final curPage = _page % pages;
    final visible = clocks.skip(curPage * 4).take(4).toList(growable: false);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: pages > 1
          ? () => setState(() => _page = (curPage + 1) % pages)
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: Column(
          children: <Widget>[
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final clock in visible)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: _Dial(
                          clock: clock,
                          primary: primary,
                          secondary: secondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (pages > 1) ...<Widget>[
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  for (var p = 0; p < pages; p++)
                    Container(
                      width: p == curPage ? 10 : 4,
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2),
                        color: p == curPage
                            ? primary
                            : secondary.withValues(alpha: 0.45),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One city: its dial, its name, and the time in figures.
class _Dial extends StatelessWidget {
  const _Dial({
    required this.clock,
    required this.primary,
    required this.secondary,
    this.large = false,
  });

  final WorldClock clock;
  final Color primary;
  final Color secondary;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final parts = clock.time.split(':');
    final hour = parts.length == 2 ? int.tryParse(parts[0]) ?? 0 : 0;
    final minute = parts.length == 2 ? int.tryParse(parts[1]) ?? 0 : 0;
    final day = hour >= 6 && hour < 18;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Flexible(
          child: AspectRatio(
            aspectRatio: 1,
            child: CustomPaint(
              painter: _DialPainter(
                hour: hour,
                minute: minute,
                face: day ? NcLook.dialDay : NcLook.dialNight,
                ink: day ? NcLook.dialDayInk : NcLook.onNight,
              ),
            ),
          ),
        ),
        SizedBox(height: large ? 10 : 8),
        Text(
          context.tr(clock.city),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BarType.caption.copyWith(
            fontSize: large ? 13 : 12,
            fontWeight: FontWeight.w600,
            color: primary,
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            clock.dayDelta == 0
                ? clock.time
                : '${context.tr(clock.dayDelta < 0 ? 'Yesterday' : 'Tomorrow')} '
                      '${clock.time}',
            maxLines: 1,
            style: BarType.caption.copyWith(
              fontSize: large ? 12 : 11,
              color: secondary,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _DialPainter extends CustomPainter {
  const _DialPainter({
    required this.hour,
    required this.minute,
    required this.face,
    required this.ink,
  });

  final int hour;
  final int minute;
  final Color face;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(c, r, Paint()..color = face);
    Offset at(double turns, double length) =>
        c +
        Offset(math.sin(turns * 2 * math.pi), -math.cos(turns * 2 * math.pi)) *
            length;
    for (var i = 0; i < 12; i++) {
      final quarter = i % 3 == 0;
      canvas.drawLine(
        at(i / 12, r * (quarter ? 0.78 : 0.84)),
        at(i / 12, r * 0.91),
        Paint()
          ..color = ink.withValues(alpha: quarter ? 0.9 : 0.45)
          ..strokeWidth = quarter ? 1.6 : 1
          ..strokeCap = StrokeCap.round,
      );
    }
    void hand(double turns, double length, double width) => canvas.drawLine(
      c,
      at(turns, r * length),
      Paint()
        ..color = ink
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
    hand((hour % 12 + minute / 60) / 12, 0.46, 3);
    hand(minute / 60, 0.68, 2.2);
    canvas.drawCircle(c, 2.4, Paint()..color = _pivot);
  }

  static const Color _pivot = Color(0xffff9f0a);

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.hour != hour ||
      old.minute != minute ||
      old.face != face ||
      old.ink != ink;
}

/// Opens a multi-city picker dialog allowing any number of World Clock cities
/// (>4 supported) plus custom city/timezone entries.
void showWorldClockCityPickerDialog({
  required WidgetRef ref,
  List<(String, String)>? initialCities,
  ValueChanged<List<(String, String)>>? onSaved,
}) {
  showKitDialog(
    ref: ref,
    width: 380,
    keyName: 'denial_topbar.world_clock_picker',
    debugLabel: 'World clock cities',
    builder: (context, close) => WorldClockCityPicker(
      initialCities: initialCities ?? worldClockCities.value,
      onSave: (cities) {
        setWorldClockCities(cities);
        onSaved?.call(cities);
        close();
      },
      onClose: close,
    ),
  );
}

/// Interactive multi-select city picker for [WorldClockCard].
class WorldClockCityPicker extends StatefulWidget {
  const WorldClockCityPicker({
    required this.initialCities,
    required this.onSave,
    this.onClose,
    super.key,
  });

  final List<(String, String)> initialCities;
  final ValueChanged<List<(String, String)>> onSave;
  final VoidCallback? onClose;

  @override
  State<WorldClockCityPicker> createState() => _WorldClockCityPickerState();
}

class _WorldClockCityPickerState extends State<WorldClockCityPicker> {
  late final List<(String, String)> _selected = List<(String, String)>.of(
    widget.initialCities.isEmpty
        ? WorldClock.defaultCities
        : widget.initialCities,
  );
  final TextEditingController _cityCtrl = TextEditingController();
  final TextEditingController _zoneCtrl = TextEditingController();

  @override
  void dispose() {
    _cityCtrl.dispose();
    _zoneCtrl.dispose();
    super.dispose();
  }

  bool _contains((String, String) entry) =>
      _selected.any((e) => e.$1 == entry.$1 && e.$2 == entry.$2);

  void _toggle((String, String) entry) {
    setState(() {
      final idx = _selected.indexWhere(
        (e) => e.$1 == entry.$1 && e.$2 == entry.$2,
      );
      if (idx >= 0) {
        if (_selected.length > 1) _selected.removeAt(idx);
      } else {
        _selected.add(entry);
      }
    });
  }

  void _addCustom() {
    final city = _cityCtrl.text.trim();
    final zone = _zoneCtrl.text.trim();
    if (city.isEmpty || zone.isEmpty) return;
    if (!_contains((city, zone))) {
      setState(() => _selected.add((city, zone)));
    }
    _cityCtrl.clear();
    _zoneCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    Widget inputField(TextEditingController ctrl, String hint) => Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(style.corner(8)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: TextField(
          controller: ctrl,
          style: BarType.caption.copyWith(fontSize: 12, color: ink),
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

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 500),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    context.tr('World Clock Cities'),
                    style: BarType.title.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                ),
                Text(
                  '${_selected.length}',
                  style: BarType.caption.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: <Widget>[
                        for (final entry in worldClockCatalog)
                          Pressable(
                            onTap: () => _toggle(entry),
                            scale: Pressable.small,
                            wash: true,
                            shape: BorderRadius.circular(style.pill(26)),
                            child: Container(
                              height: 26,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              decoration: BoxDecoration(
                                color: _contains(entry)
                                    ? accent
                                    : ink.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(
                                  style.pill(26),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  if (_contains(entry)) ...<Widget>[
                                    BarGlyph(
                                      BarIcons.checkmark,
                                      size: 10,
                                      color: style.onAccent(theme),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Text(
                                    context.tr(entry.$1),
                                    style: BarType.caption.copyWith(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: _contains(entry)
                                          ? style.onAccent(theme)
                                          : ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: inputField(_cityCtrl, context.tr('City')),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: inputField(_zoneCtrl, 'Asia/Tokyo'),
                        ),
                        const SizedBox(width: 6),
                        Pressable(
                          onTap: _addCustom,
                          scale: Pressable.small,
                          wash: true,
                          shape: BorderRadius.circular(style.corner(8)),
                          child: Container(
                            height: 30,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: ink.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(
                                style.corner(8),
                              ),
                            ),
                            child: Text(
                              context.tr('Add'),
                              style: BarType.caption.copyWith(
                                fontWeight: FontWeight.w600,
                                color: ink,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                if (widget.onClose != null)
                  Pressable(
                    onTap: widget.onClose,
                    scale: Pressable.small,
                    wash: true,
                    shape: BorderRadius.circular(style.pill(28)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Text(
                        context.tr('Cancel'),
                        style: BarType.caption.copyWith(
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 8),
                Pressable(
                  onTap: () => widget.onSave(
                    List<(String, String)>.unmodifiable(_selected),
                  ),
                  scale: Pressable.small,
                  wash: true,
                  shape: BorderRadius.circular(style.pill(28)),
                  child: Container(
                    height: 28,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(style.pill(28)),
                    ),
                    child: Text(
                      context.tr('Save'),
                      style: BarType.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        color: style.onAccent(theme),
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
}
