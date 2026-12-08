import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_layer.dart' show showKitDialog;
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/tile_grid.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_widget_builders.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'calendar_widget.dart';
import 'extra_popovers.dart' show CalculatorWidgetCard;
import 'linux_widgets.dart';
import 'media_lyrics_spectrum_widgets.dart';
import 'nc_parts.dart';
import 'productivity_widgets.dart';
import 'utility_widgets.dart'
    show
        AudioMixerWidgetCard,
        LauncherShortcutsWidgetCard,
        NotesScratchpadWidgetCard,
        PomodoroWidgetCard,
        ShortcutsPopover,
        ShortcutsWidgetCard,
        WallpaperQuickWidgetCard;
import 'vitals_widgets.dart' show NetworkWidgetCard, StorageWidgetCard;
import 'weather_widget.dart';
import 'widgets_clock_battery.dart';
import 'widgets_system_media.dart';
import 'widgets_timer_reminders_actions.dart';
import 'world_clock_card.dart';

export 'widgets_shared_primitives.dart'
    show widgetClockDigital, setWidgetClockDigital;

/// Maps a declarative SF-style [iconName] from `denial_shell_kit` specs into a
/// vendored [BarIcons] glyph.
IconData barIconForName(String? name, {IconData fallback = BarIcons.doc}) {
  if (name == null || name.isEmpty) return fallback;
  return switch (name) {
    'calendar' => BarIcons.calendar,
    'globe' => BarIcons.globe,
    'sun.max.fill' => BarIcons.sunMaxFill,
    'sun.max' => BarIcons.sunMax,
    'clock' => BarIcons.clock,
    'battery.full' => BarIcons.batteryFull,
    'cpu' || 'memory' => BarIcons.cpu,
    'internaldrive' || 'folder' => BarIcons.folder,
    'network' || 'wifi' => BarIcons.wifi,
    'bluetooth' => BarIcons.bluetooth,
    'play.fill' || 'play' => BarIcons.playFill,
    'speaker.wave.3' || 'speaker.wave.3.fill' => BarIcons.speaker3Fill,
    'timer' || 'stopwatch' || 'event' => BarIcons.timer,
    'checkmark' || 'checklist' => BarIcons.checkmark,
    'exposure_plus_1' => BarIcons.plus,
    'vpn_lock' => BarIcons.globe,
    'battery_charging_full' => BarIcons.batteryFull,
    'note.text' || 'doc' => BarIcons.doc,
    'square.grid' || 'square.grid.2x2' => BarIcons.squareGrid,
    'keyboard' => BarIcons.capslock,
    'photo' || 'paintbrush' || 'eyedropper' || 'colorize' =>
      BarIcons.paintbrushFill,
    'calculate' => BarIcons.grid,
    'moon.fill' || 'moon' => BarIcons.moonFill,
    'cup.and.saucer' || 'bolt' || 'bolt.circle' || 'terminal' =>
      BarIcons.boltFill,
    'circle.lefthalf.filled' => BarIcons.circleHalf,
    'camera' => BarIcons.camera,
    'doc.on.clipboard' || 'clipboard' => BarIcons.clipboard,
    'record.circle' => BarIcons.circleFill,
    'lock.rotation' || 'lock.fill' || 'lock' => BarIcons.lockFill,
    'lock.shield.fill' || 'lock.shield' => BarIcons.lockShieldFill,
    'cloud.sun.fill' || 'cloud.sun' => BarIcons.cloudSunFill,
    'rectangle.and.hand.point.up.left' ||
    'slider.horizontal.3' => BarIcons.sliderHorizontal3,
    'desktopcomputer' || 'info' || 'info.circle' => BarIcons.desktopcomputer,
    'system_update' || 'arrow.down.circle' => BarIcons.arrowDown,
    'magnifyingglass' || 'search' => BarIcons.search,
    'gearshape' || 'gear' => BarIcons.gear,
    'power' => BarIcons.power,
    _ => fallback,
  };
}

IconData widgetIconFor(String id) {
  final spec = kitWidgetRegistry.byId(id);
  final fallback = switch (id) {
    'calendar' || 'date' => BarIcons.calendar,
    'worldclock' => BarIcons.globe,
    'weather' => BarIcons.sunMaxFill,
    'clock' => BarIcons.clock,
    'battery' || 'batteries' => BarIcons.batteryFull,
    'cpu' || 'processes' => BarIcons.cpu,
    'sysinfo' => BarIcons.desktopcomputer,
    'storage' => BarIcons.folder,
    'network' || 'wifi' || 'vpn' => BarIcons.wifi,
    'bluetooth' => BarIcons.bluetooth,
    'media' => BarIcons.playFill,
    'audio' => BarIcons.speaker3Fill,
    'timer' || 'pomodoro' || 'stopwatch' || 'countdown' => BarIcons.timer,
    'reminders' || 'todo' => BarIcons.checkmark,
    'notes' => BarIcons.doc,
    'quickactions' || 'launcher' => BarIcons.squareGrid,
    'shortcuts' => BarIcons.capslock,
    'wallpaper' || 'colorpicker' => BarIcons.paintbrushFill,
    'updates' => BarIcons.arrowDown,
    'calculator' || 'tally' => BarIcons.grid,
    _ => BarIcons.doc,
  };
  return barIconForName(spec?.iconName, fallback: fallback);
}

/// The key a widget's chosen size is stored under.
String widgetSizeKey(String id) => 'w.$id';

List<TileSize> widgetSupportedTileSizes(String id) {
  final spec = kitWidgetRegistry.byId(id);
  if (spec == null) return const <TileSize>[];
  return <TileSize>[for (final s in spec.supportedSizes) TileSize(s.w, s.h)];
}

bool widgetResizable(String id) => widgetSupportedTileSizes(id).length > 1;

KitWidgetSize? resolveWidgetSize(String id, Map<String, TileSize> stored) {
  final spec = kitWidgetRegistry.byId(id);
  if (spec == null) return null;
  final saved = stored[widgetSizeKey(id)];
  if (saved == null) return spec.defaultSize;
  return spec.clampSize(saved.w, saved.h);
}

TileSize? widgetTileSize(String id, Map<String, TileSize> stored) {
  final sz = resolveWidgetSize(id, stored);
  return sz == null ? null : TileSize(sz.w, sz.h);
}

/// The colour of a widget's card when [KitWidgetStyle.color] is active; under
/// [KitWidgetStyle.glass] returns null so every widget renders with unified
/// [KitGlass] responding to all five [KitSurfaceMode]s.
Color? widgetPlate(
  String id,
  ShellThemeData theme, {
  KitWidgetStyle style = KitWidgetStyle.glass,
}) {
  if (style == KitWidgetStyle.glass) return null;
  return switch (id) {
    'calendar' || 'date' => NcLook.paper(theme),
    'worldclock' => NcLook.night,
    'weather' => const Color(0xff1e66b8),
    _ => null,
  };
}

/// Builds a widget for a grid whose cells are [cell] on a side.
/// Checks [kitWidgetBuilders] first so plugin-registered builders render
/// dynamically before falling back to built-in cards.
Widget buildBarWidget(
  String id,
  ShellServices services,
  double cell, {
  required KitWidgetSize size,
  KitWidgetStyle widgetStyle = KitWidgetStyle.glass,
  Map<String, Object?> options = const <String, Object?>{},
  ValueChanged<Map<String, Object?>>? onOptionsChanged,
  VoidCallback? onClosePanel,
}) {
  final spec = kitWidgetRegistry.byId(id);
  final resolvedOptions = spec?.resolveOptions(options) ?? options;
  final buildContext = KitWidgetBuildContext(
    id: id,
    size: size,
    cell: cell,
    options: resolvedOptions,
    onOptionsChanged: onOptionsChanged,
    onClosePanel: onClosePanel,
    services: services,
    widgetStyle: widgetStyle,
  );

  return KitWidgetView(
    id: id,
    widget: buildContext,
    fallback: (_) {
      return switch (id) {
        'calendar' => CalendarWidget(size: size, options: resolvedOptions),
        'date' => CalendarWidget(
          size: KitWidgetSize.small,
          options: resolvedOptions,
        ),
        'worldclock' => WorldClockCard(
          size: size,
          glass: widgetStyle == KitWidgetStyle.glass,
          options: resolvedOptions,
          onOptionsChanged: onOptionsChanged,
        ),
        'weather' => WeatherWidget(
          size: size,
          glass: widgetStyle == KitWidgetStyle.glass,
          options: resolvedOptions,
          onOptionsChanged: onOptionsChanged,
        ),
        'clock' => ClockWidget(
          size: size,
          rawOptions: options,
          options: resolvedOptions,
          onOptionsChanged: onOptionsChanged,
        ),
        'battery' => BatteryWidget(services: services, size: size),
        'cpu' => SystemWidget(
          services: services,
          size: size,
          options: resolvedOptions,
        ),
        'storage' => StorageWidgetCard(size: size, options: resolvedOptions),
        'network' => NetworkWidgetCard(size: size, options: resolvedOptions),
        'media' => MediaWidget(
          services: services,
          art: size == KitWidgetSize.large ? cell * 0.72 : cell - 28,
          size: size,
          options: resolvedOptions,
        ),
        'lyrics' => LyricsWidgetCard(size: size, options: resolvedOptions),
        'spectrum' => SpectrumWidgetCard(size: size, options: resolvedOptions),
        'audio' => AudioMixerWidgetCard(
          services: services,
          size: size,
          options: resolvedOptions,
        ),
        'timer' => TimerWidget(size: size, options: resolvedOptions),
        'pomodoro' => PomodoroWidgetCard(
          size: size,
          options: resolvedOptions,
          onOptionsChanged: onOptionsChanged,
        ),
        'reminders' => RemindersWidget(size: size),
        'notes' => NotesScratchpadWidgetCard(
          size: size,
          options: resolvedOptions,
          onOptionsChanged: onOptionsChanged,
        ),
        'quickactions' => QuickActionsWidget(
          size: size,
          onClosePanel: onClosePanel,
        ),
        'shortcuts' => _ShortcutsWidgetWrapper(
          size: size,
          options: resolvedOptions,
        ),
        'wallpaper' => WallpaperQuickWidgetCard(
          size: size,
          options: resolvedOptions,
          onOptionsChanged: onOptionsChanged,
          onClosePanel: onClosePanel,
        ),
        'launcher' => LauncherShortcutsWidgetCard(
          services: services,
          size: size,
          options: resolvedOptions,
          onOptionsChanged: onOptionsChanged,
          onClosePanel: onClosePanel,
        ),
        'calculator' => CalculatorWidgetCard(
          size: size,
          options: resolvedOptions,
          onOptionsChanged: onOptionsChanged,
        ),
        'colorpicker' => ColorPickerWidgetCard(
          size: size,
          options: resolvedOptions,
          onOptionsChanged: onOptionsChanged,
        ),
        'updates' => UpdatesWidgetCard(size: size, options: resolvedOptions),
        'processes' => ProcessesWidgetCard(
          size: size,
          options: resolvedOptions,
        ),
        'sysinfo' => SystemInfoWidgetCard(
          size: size,
          services: services,
          options: resolvedOptions,
        ),
        'stopwatch' => StopwatchWidgetCard(
          size: size,
          options: resolvedOptions,
        ),
        'wifi' => WifiQuickWidgetCard(
          services: services,
          size: size,
          options: resolvedOptions,
        ),
        'bluetooth' => BluetoothQuickWidgetCard(
          services: services,
          size: size,
          options: resolvedOptions,
        ),
        'todo' => TodoWidgetCard(
          size: size,
          options: resolvedOptions,
          onOptionsChanged: onOptionsChanged,
        ),
        'countdown' => CountdownWidgetCard(
          size: size,
          options: resolvedOptions,
          onOptionsChanged: onOptionsChanged,
        ),
        'vpn' => VpnStatusWidgetCard(
          size: size,
          options: resolvedOptions,
        ),
        'tally' => TallyWidgetCard(
          size: size,
          options: resolvedOptions,
          onOptionsChanged: onOptionsChanged,
        ),
        'batteries' => DeviceBatteriesWidgetCard(
          services: services,
          size: size,
          options: resolvedOptions,
        ),
        _ => const SizedBox.shrink(),
      };
    },
  );
}

class _ShortcutsWidgetWrapper extends ConsumerWidget {
  const _ShortcutsWidgetWrapper({required this.size, required this.options});

  final KitWidgetSize size;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ShortcutsWidgetCard(
    size: size,
    options: options,
    onOpenPopover: () => showKitDialog(
      ref: ref,
      width: 340,
      keyName: 'denial_topbar.shortcuts_popover',
      debugLabel: 'Shortcuts cheat-sheet',
      builder: (_, close) => ShortcutsPopover(onBack: close),
    ),
  );
}

