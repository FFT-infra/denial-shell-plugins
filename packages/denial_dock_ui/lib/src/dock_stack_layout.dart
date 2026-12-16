import 'dart:math' as math;

import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/default_file_manager.dart';
import 'package:flutter/material.dart' show Colors, Icons;
import 'package:flutter/widgets.dart';

import 'dock_look_style.dart';
import 'dock_settings.dart' show DockPosition, DockStackMode;
import 'dock_stack_fan.dart';
import 'dock_stack_files.dart';
import 'dock_stack_grid.dart';
import 'dock_stack_style.dart';
import 'dock_stack_thumbs.dart';

class DockStackLayout {
  const DockStackLayout.fan(
    this.rows,
    this.fan, {
    this.iconLeading = false,
    this.rises = false,
  }) : grid = const <DockGridCell>[],
       columns = 1,
       width = 0,
       height = 0,
       contentHeight = 0,
       scrolls = false,
       isFan = true,
       isList = false,
       origin = Offset.zero;

  const DockStackLayout.list(
    this.rows, {
    required this.width,
    required this.height,
    required this.contentHeight,
    required this.scrolls,
    required this.origin,
  }) : fan = const <DockFanRow>[],
       grid = const <DockGridCell>[],
       columns = 1,
       isFan = false,
       isList = true,
       iconLeading = false,
       rises = false;

  const DockStackLayout.grid(
    this.rows, {
    required this.grid,
    required this.columns,
    required this.width,
    required this.height,
    required this.contentHeight,
    required this.scrolls,
    required this.origin,
  }) : fan = const <DockFanRow>[],
       isFan = false,
       isList = false,
       iconLeading = false,
       rises = false;

  final List<DockStackRow> rows;
  final List<DockFanRow> fan;
  final List<DockGridCell> grid;
  final int columns;
  final double width;
  final double height;
  final double contentHeight;
  final bool scrolls;
  final bool isFan;

  /// The file list: rows stacked vertically in one panel, the way Finder's
  /// List view opens a stack.
  final bool isList;

  /// The grid panel's top-left corner in scene coordinates.
  final Offset origin;

  /// True when a fan leans left, so each row draws its preview before its
  /// label: the picture stays on the outside of the arc.
  final bool iconLeading;

  /// True for a fan that climbs away from a bottom dock, whose first row is
  /// its lowest. A side dock's column reads downward instead.
  final bool rises;

  int? hitTest(Offset point, double scroll) => isFan
      ? DockStackFan.hitTest(fan, point.dx, point.dy, hitSlop: 3.0)
      : isList
      ? null
      : DockStackGrid.hitTest(
          grid,
          point.dx - origin.dx,
          point.dy - origin.dy,
          scroll: scroll,
          width: width,
          height: height,
        );
}

class DockStackRow {
  DockStackRow._({
    required this.entry,
    required this.moreLabel,
    required this.thumbnail,
    required this.fittedLabel,
    required this.pillWidth,
  });

  DockStackRow.entry(DockStackEntry this.entry)
    : moreLabel = '',
      thumbnail = _previewOf(entry),
      fittedLabel = entry.name,
      pillWidth = null;

  /// The row that opens the folder in the file manager; it has no file of
  /// its own and draws a round arrow where a preview would be.
  const DockStackRow.open(
    this.moreLabel, {
    String? fittedLabel,
    this.pillWidth,
  }) : entry = null,
       thumbnail = null,
       fittedLabel = fittedLabel ?? moreLabel;

  final DockStackEntry? entry;

  /// The picture to draw, resolved once when the row is built: the layout is
  /// rebuilt on every hover, and a lookup stats the file.
  final String? thumbnail;

  final String moreLabel;

  /// Pre-measured single-line text and pill width so animation frames never
  /// invoke `TextPainter` or `IntrinsicWidth`.
  final String fittedLabel;
  final double? pillWidth;

  String get label => entry?.name ?? moreLabel;

  DockStackRow withFitted({
    required String fittedLabel,
    required double pillWidth,
  }) => DockStackRow._(
    entry: entry,
    moreLabel: moreLabel,
    thumbnail: thumbnail,
    fittedLabel: fittedLabel,
    pillWidth: pillWidth,
  );

  static String? _previewOf(DockStackEntry? entry) =>
      entry == null ? null : DockStackThumbs.preview(entry.path);
}

/// The name plates of a fan: dark and translucent with white ink in every
/// theme. A fan floats over whatever window is behind it with no blur of its
/// own, so a plate that followed a light theme would wash out over a bright
/// wallpaper.
const Color dockStackPlateFill = Color(0xB81C1C1E);
const Color dockStackPlateInk = Color(0xFFFFFFFF);

TextStyle dockStackPlateStyle(ShellThemeData theme) =>
    theme.text.systemBarCaption.inLook.copyWith(
      color: dockStackPlateInk,
      fontSize: 13,
      letterSpacing: -0.1,
      fontWeight: FontWeight.w500,
    );

TextStyle dockStackGridCaptionStyle(ShellThemeData theme) =>
    theme.text.systemBarCaption.inLook.copyWith(
      color: theme.colors.textPrimary,
      fontSize: 11.2,
      fontWeight: FontWeight.w500,
      height: 1.15,
    );

/// A plate under the pointer or the keyboard, [hover] of the way there.
/// macOS 27 uses Liquid Glass pills responding to `kitGlassFrost` (`0.0 / 0.5 /
/// 1.0`) and system Light/Dark appearance without blue selection borders on
/// mouse hover.
({
  Color fill,
  Color openDiscFill,
  Color ink,
  Color edge,
  Color outerEdge,
  Color sheen,
  double frost,
})
dockStackPlateColours(
  BuildContext context,
  ShellThemeData theme,
  double hover,
) {
  final style = KitStyle.of(context);
  final mac = style.archetype == KitShellArchetype.macos;
  final dark = theme.brightness == Brightness.dark;
  final frost = kitEffectiveGlassFrost(KitTier.dock);
  final palette = DockStackPalette.of(dark: dark, frost: frost);
  final baseFill = mac
      ? palette.pillFill
      : theme
            .panelColor(theme.colors.surfaceContainerHigh)
            .withValues(alpha: 0.88);
  final baseOpenDiscFill = mac ? palette.openDiscFill : baseFill;
  final baseInk = mac ? palette.pillInk : theme.colors.textPrimary;
  final baseEdge = mac ? palette.pillEdge : theme.colors.hairline;
  final baseOuterEdge = mac ? palette.pillOuterEdge : theme.colors.hairlineSoft;
  Color brighten(Color c) => Color.alphaBlend(
    Colors.white.withValues(alpha: dark ? 0.14 : 0.28),
    c.withValues(alpha: math.min(0.95, c.a + 0.10)),
  );
  final hotEdge = Color.alphaBlend(
    Colors.white.withValues(alpha: dark ? 0.22 : 0.34),
    baseEdge,
  );
  return (
    fill: Color.lerp(baseFill, brighten(baseFill), hover)!,
    openDiscFill: Color.lerp(
      baseOpenDiscFill,
      brighten(baseOpenDiscFill),
      hover,
    )!,
    ink: baseInk,
    edge: Color.lerp(baseEdge, hotEdge, hover)!,
    outerEdge: baseOuterEdge,
    sheen: mac ? palette.pillSheenTop : const Color(0x00000000),
    frost: frost,
  );
}

List<BoxShadow> dockStackPlateShadow(
  ShellThemeData theme, {
  double opacity = 1.0,
}) {
  final dark = theme.brightness == Brightness.dark;
  return kitStyle.value.cast(<BoxShadow>[
    BoxShadow(
      color: theme.colors.shadow.withValues(
        alpha: (dark ? 0.16 : 0.07) * opacity,
      ),
      blurRadius: 3.5,
      offset: const Offset(0, 1.5),
    ),
    BoxShadow(
      color: theme.colors.shadow.withValues(
        alpha: (dark ? 0.30 : 0.14) * opacity,
      ),
      blurRadius: 14,
      offset: const Offset(0, 4.0),
    ),
  ]);
}

/// Deep two-layer macOS 27 elevation shadow for Fan preview cards, document
/// sheets, and blue folders (contact + ~24pt downward ambient falloff).
///
/// [fanFactor] (`0..1`) smoothly tightens the elevated Fan shadow into the
/// grounded `DockStackIcon` contact shadow as cover cards land in the Dock.
List<BoxShadow> dockStackCardShadow(
  ShellThemeData theme, {
  double opacity = 1.0,
  double fanFactor = 1.0,
}) {
  final dark = theme.brightness == Brightness.dark;
  final f = fanFactor.clamp(0.0, 1.0);
  final contactAlpha =
      ((dark ? 0.44 : 0.26) + ((dark ? 0.34 : 0.22) - (dark ? 0.44 : 0.26)) * f) *
      opacity;
  return kitStyle.value.cast(<BoxShadow>[
    BoxShadow(
      color: theme.colors.shadow.withValues(alpha: contactAlpha),
      blurRadius: 6.5 + (4.5 - 6.5) * f,
      offset: Offset(0, 2.2 + (2.0 - 2.2) * f),
    ),
    if (f > 0.01)
      BoxShadow(
        color: theme.colors.shadow.withValues(
          alpha: (dark ? 0.48 : 0.34) * f * opacity,
        ),
        blurRadius: 6.0 + 12.0 * f,
        offset: Offset(0, 2.0 + 7.0 * f),
      ),
  ]);
}

/// A muted colour per file family, so a fan of mixed files reads at a glance
/// instead of as a column of identical grey glyphs.
Color stackFileColor(String extension) {
  switch (extension) {
    case 'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' || 'bmp' || 'svg':
      return const Color(0xFF4E9A6B);
    case 'mp4' || 'mov' || 'm4v' || 'webm' || 'mkv' || 'avi':
      return const Color(0xFF7C6BC4);
    case 'mp3' || 'flac' || 'wav' || 'ogg' || 'm4a' || 'opus':
      return const Color(0xFFC2668A);
    case 'pdf':
      return const Color(0xFFC4553F);
    case 'zip' || 'tar' || 'gz' || 'xz' || 'zst' || '7z' || 'rar':
      return const Color(0xFFC08A3E);
    case 'dart' || 'rs' || 'c' || 'h' || 'cpp' || 'py' || 'js' || 'ts':
      return const Color(0xFF4A82C0);
    default:
      return const Color(0xFF8A8F98);
  }
}

/// A type icon for a file, chosen from its extension. The shell exposes no
/// MIME lookup, so the common families are mapped here and everything else
/// falls back to a generic document.
IconData stackFileIcon(String extension) {
  switch (extension) {
    case 'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' || 'bmp' || 'svg':
      return Icons.image_outlined;
    case 'mp4' || 'mov' || 'm4v' || 'webm' || 'mkv' || 'avi':
      return Icons.movie_outlined;
    case 'mp3' || 'flac' || 'wav' || 'ogg' || 'm4a' || 'opus':
      return Icons.audiotrack_outlined;
    case 'pdf':
      return Icons.picture_as_pdf_outlined;
    case 'zip' || 'tar' || 'gz' || 'xz' || 'zst' || '7z' || 'rar':
      return Icons.folder_zip_outlined;
    case 'dart' || 'rs' || 'c' || 'h' || 'cpp' || 'py' || 'js' || 'ts':
      return Icons.code;
    case 'txt' || 'md' || 'org':
      return Icons.description_outlined;
    case 'desktop' || 'appimage' || 'exe':
      return Icons.terminal;
    default:
      return Icons.insert_drive_file_outlined;
  }
}

({String text, double pillWidth}) fitDockStackLabelAndWidth(
  String label,
  TextStyle style,
  double maxWidth,
) {
  double measure(String s) {
    final p = TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final w = p.width;
    p.dispose();
    return w;
  }

  final fullW = measure(label);
  if (fullW <= maxWidth) {
    return (
      text: label,
      pillWidth: DockStackFan.pillWidth(fullW.ceilToDouble() + 0.5),
    );
  }
  final runes = label.runes.length;
  var lo = 5;
  var hi = runes;
  var best = DockStackFan.middleEllipsize(label, 5);
  var bestW = measure(best);
  while (lo <= hi) {
    final mid = (lo + hi) >> 1;
    final candidate = DockStackFan.middleEllipsize(label, mid);
    final w = measure(candidate);
    if (w <= maxWidth) {
      best = candidate;
      bestW = w;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return (
    text: best,
    pillWidth: DockStackFan.pillWidth(
      math.min(maxWidth, bestW).ceilToDouble() + 0.5,
    ),
  );
}

/// Computes fan, side-column, list, grid, or empty-message geometry for
/// `DockStackView`.
abstract final class DockStackLayoutSolver {
  static const double gridHeaderHeight = 32.0;
  static const double gridFooterHeight = 36.0;

  static String openLabel(bool zh) =>
      DefaultFileManager.current.openLabel(zh: zh);

  static String moreLabel(bool zh, int count) =>
      DefaultFileManager.current.moreLabel(zh: zh, count: count);

  static String showLabel(bool zh) =>
      DefaultFileManager.current.showLabel(zh: zh);

  static double? sideEdge(DockPosition position, Rect anchor) =>
      switch (position) {
        DockPosition.bottom || DockPosition.top => null,
        DockPosition.left => anchor.right + DockStackFan.gap,
        DockPosition.right => anchor.left - DockStackFan.gap,
      };

  static ({double top, double bottom}) room({
    required DockPosition position,
    required Rect anchor,
    required Rect bounds,
    required Rect? workArea,
    required bool searchShown,
  }) {
    const searchHeight = 38.0;
    final top = position == DockPosition.top
        ? anchor.bottom + DockStackFan.gap
        : (workArea?.top ?? bounds.top);
    return (
      top: top + 8 + (searchShown ? searchHeight : 0),
      bottom: position == DockPosition.bottom
          ? anchor.top - DockStackFan.gap
          : bounds.bottom - 8,
    );
  }

  static DockStackLayout compute(
    BuildContext context, {
    required List<DockStackEntry> activeEntries,
    required List<DockStackEntry> visibleEntries,
    required String? activeTitle,
    required bool drilled,
    required Rect anchor,
    required Rect bounds,
    required Rect? workArea,
    required DockPosition position,
    required DockStackMode mode,
    required bool zh,
    required int maxFanItems,
    required int maxGridColumns,
    required bool searchShown,
  }) {
    final theme = context.shellTheme;
    final style = dockStackPlateStyle(theme);
    final r = room(
      position: position,
      anchor: anchor,
      bounds: bounds,
      workArea: workArea,
      searchShown: searchShown,
    );
    final spec = _SolveSpec(
      anchor: anchor,
      bounds: bounds,
      position: position,
      room: r,
      zh: zh,
      maxFanItems: maxFanItems,
      maxGridColumns: maxGridColumns,
    );
    if (visibleEntries.isEmpty) {
      if (drilled || mode == DockStackMode.grid) {
        return _gridLayout(
          theme,
          const <DockStackEntry>[],
          spec,
          drilled: drilled,
          hasTitle: activeTitle != null && activeTitle.isNotEmpty,
        );
      }
      if (mode == DockStackMode.list) {
        return _listLayout(
          const <DockStackEntry>[],
          activeTitle: activeTitle,
          spec: spec,
        );
      }
      return _messageLayout(
        style,
        activeEntries.isEmpty
            ? (zh ? '文件夹是空的' : 'Empty folder')
            : (zh ? '没有匹配的项目' : 'No matches'),
        spec,
      );
    }
    if (mode == DockStackMode.list) {
      return _listLayout(visibleEntries, activeTitle: activeTitle, spec: spec);
    }
    if (!drilled && mode != DockStackMode.grid) {
      final fan = _fanLayout(
        style,
        visibleEntries,
        spec,
        truncate: mode == DockStackMode.fan,
      );
      if (fan != null) return fan;
    }
    return _gridLayout(
      theme,
      visibleEntries,
      spec,
      drilled: drilled,
      hasTitle: activeTitle != null && activeTitle.isNotEmpty,
    );
  }

  static (List<DockStackRow>, List<double>) _fitRows(
    List<DockStackRow> rows,
    TextStyle style,
    double maxLabel,
  ) {
    final fittedRows = <DockStackRow>[];
    final rowWidths = <double>[];
    for (final row in rows) {
      final fitted = fitDockStackLabelAndWidth(row.label, style, maxLabel);
      fittedRows.add(
        row.withFitted(fittedLabel: fitted.text, pillWidth: fitted.pillWidth),
      );
      rowWidths.add(
        fitted.pillWidth + DockStackFan.thumbGap + DockStackFan.thumbSize,
      );
    }
    return (fittedRows, rowWidths);
  }

  static DockStackLayout? _fanLayout(
    TextStyle style,
    List<DockStackEntry> entries,
    _SolveSpec spec, {
    required bool truncate,
  }) {
    final side = sideEdge(spec.position, spec.anchor);
    if (side != null) {
      if (!truncate) return null;
      return _sideLayout(style, entries, side, spec, truncate: truncate);
    }
    final openText = openLabel(spec.zh);
    final maxLabel = _maxLabelWidthFor(spec.anchor.center.dx, null, spec.bounds);
    final widths = <double>[
      for (final entry in entries)
        _rowWidth(entry.name, style, maxWidth: maxLabel),
      _rowWidth(openText, style, maxWidth: maxLabel),
    ];
    if (!truncate &&
        !DockStackFan.fits(
          files: entries.length,
          bottom: spec.room.bottom,
          top: spec.room.top,
          widths: widths,
          maxRows: spec.maxFanItems,
        )) {
      return null;
    }
    final slots = DockStackFan.fitRows(
      bottom: spec.room.bottom,
      top: spec.room.top,
      widths: widths,
      maxRows: spec.maxFanItems,
    );
    final overflows = slots < entries.length + 1;
    final shown = overflows ? math.max(0, slots - 1) : entries.length;
    final rows = <DockStackRow>[
      for (var i = 0; i < shown; i++) DockStackRow.entry(entries[i]),
      DockStackRow.open(
        overflows ? moreLabel(spec.zh, entries.length - shown) : openText,
      ),
    ];
    final reach = math.min(
      DockStackFan.shiftMax,
      DockStackFan.shift * math.pow(rows.length - 1, DockStackFan.shiftPower),
    );
    final lean = DockStackFan.leanFor(
      anchorX: spec.anchor.center.dx,
      left: spec.bounds.left + 8,
      right: spec.bounds.right - 8,
      reach: reach,
    );
    final leanMaxLabel = _maxLabelWidthFor(
      spec.anchor.center.dx,
      lean,
      spec.bounds,
    );
    final (fittedRows, rowWidths) = _fitRows(rows, style, leanMaxLabel);
    final downward = spec.position == DockPosition.top;
    final geometry = _clampFan(
      DockStackFan.layout(
        widths: rowWidths,
        anchorX: spec.anchor.center.dx,
        bottom: spec.room.bottom,
        top: spec.room.top,
        downward: downward,
        lean: lean,
      ),
      spec.bounds,
    );
    return DockStackLayout.fan(
      fittedRows,
      geometry,
      iconLeading: lean == DockFanLean.left,
      rises: !downward,
    );
  }

  static DockStackLayout? _sideLayout(
    TextStyle style,
    List<DockStackEntry> entries,
    double edge,
    _SolveSpec spec, {
    required bool truncate,
  }) {
    final roomSpan = spec.room.bottom - spec.room.top;
    final slots = math.min(
      math.max(1, spec.maxFanItems),
      math.max(1, (roomSpan / DockStackFan.rowStep).floor()),
    );
    if (!truncate && slots < entries.length + 1) return null;
    final overflows = slots < entries.length + 1;
    final shown = overflows ? math.max(0, slots - 1) : entries.length;
    final rows = <DockStackRow>[
      DockStackRow.open(
        overflows
            ? moreLabel(spec.zh, entries.length - shown)
            : openLabel(spec.zh),
      ),
      for (var i = 0; i < shown; i++) DockStackRow.entry(entries[i]),
    ];
    final maxSideLabel = math.max(
      140.0,
      math.min(
        DockStackFan.labelMaxWidth * 1.6,
        spec.bounds.width -
            DockStackFan.thumbSize -
            DockStackFan.thumbGap -
            DockStackFan.padX * 2 -
            80,
      ),
    );
    final (fittedRows, rowWidths) = _fitRows(rows, style, maxSideLabel);
    final widest = rowWidths.reduce(math.max);
    final toRight = spec.position == DockPosition.left;
    final anchorEdge = toRight
        ? edge
        : math.max(spec.bounds.left + 8, edge - widest);
    final geometry = DockStackFan.layoutSide(
      widths: rowWidths,
      anchorY: spec.anchor.center.dy,
      edgeX: anchorEdge,
      toRight: toRight,
    );
    return DockStackLayout.fan(fittedRows, geometry, iconLeading: !toRight);
  }

  static DockStackLayout _listLayout(
    List<DockStackEntry> entries, {
    required String? activeTitle,
    required _SolveSpec spec,
  }) {
    const rowHeight = 30.0;
    const pad = 6.0;
    final width = math.min(280.0, math.max(180.0, spec.bounds.width - 32));
    final roomSpan = spec.room.bottom - spec.room.top;
    final header = activeTitle == null ? 0.0 : 28.0;
    const footer = 42.0;
    final bodyRows = math.max(1, entries.length);
    final content = bodyRows * rowHeight + pad * 2 + header + footer;
    final height = math.min(content, roomSpan);
    final left = (spec.anchor.center.dx - width / 2)
        .clamp(
          spec.bounds.left + 16,
          math.max(spec.bounds.left + 16, spec.bounds.right - width - 16),
        )
        .toDouble();
    final top = spec.position == DockPosition.top
        ? spec.room.top
        : spec.room.bottom - height;
    return DockStackLayout.list(
      <DockStackRow>[for (final entry in entries) DockStackRow.entry(entry)],
      width: width,
      height: height,
      contentHeight: content,
      scrolls: content > height,
      origin: Offset(left, top),
    );
  }

  static DockStackLayout _gridLayout(
    ShellThemeData theme,
    List<DockStackEntry> entries,
    _SolveSpec spec, {
    required bool drilled,
    required bool hasTitle,
  }) {
    final header = (drilled || hasTitle) ? gridHeaderHeight : 0.0;
    const footer = gridFooterHeight;
    final captionStyle = dockStackGridCaptionStyle(theme);
    final rows = <DockStackRow>[
      for (final entry in entries)
        DockStackRow.entry(entry).withFitted(
          fittedLabel: fitDockStackLabelAndWidth(
            entry.name,
            captionStyle,
            84,
          ).text,
          pillWidth: 84,
        ),
    ];
    final grid = DockStackGrid.layout(
      count: math.max(1, rows.length),
      width: spec.bounds.width - 32,
      maxHeight: math.max(
        110.0,
        spec.room.bottom - spec.room.top - header - footer,
      ),
      maxColumns: spec.maxGridColumns,
    );
    final panelWidth = math.max(grid.width, 224.0);
    final dx = (panelWidth - grid.width) / 2;
    final cells = rows.isEmpty
        ? const <DockGridCell>[]
        : dx <= 0.01
        ? grid.cells
        : <DockGridCell>[
            for (final c in grid.cells)
              DockGridCell(
                index: c.index,
                left: c.left + dx,
                top: c.top,
                size: c.size,
              ),
          ];
    final side = sideEdge(spec.position, spec.anchor);
    final left = (side != null
            ? (side + (spec.position == DockPosition.left ? 0.0 : -panelWidth))
            : spec.anchor.center.dx - panelWidth / 2)
        .clamp(
          spec.bounds.left + 16,
          math.max(
            spec.bounds.left + 16,
            spec.bounds.right - panelWidth - 16,
          ),
        )
        .toDouble();
    final gridTop = side != null
        ? (spec.anchor.center.dy - grid.height / 2)
              .clamp(
                spec.room.top + header,
                math.max(
                  spec.room.top + header,
                  spec.room.bottom - grid.height - footer,
                ),
              )
              .toDouble()
        : spec.position == DockPosition.top
        ? spec.room.top + header
        : spec.room.bottom - grid.height - footer;
    return DockStackLayout.grid(
      rows,
      grid: cells,
      columns: grid.columns,
      width: panelWidth,
      height: grid.height,
      contentHeight: grid.contentHeight,
      scrolls: grid.scrolls,
      origin: Offset(left, gridTop),
    );
  }

  static DockStackLayout _messageLayout(
    TextStyle style,
    String label,
    _SolveSpec spec,
  ) {
    final topDock = spec.position == DockPosition.top;
    final fitted = fitDockStackLabelAndWidth(
      label,
      style,
      DockStackFan.labelMaxWidth,
    );
    final geometry = _clampFan(
      DockStackFan.layout(
        widths: <double>[
          fitted.pillWidth + DockStackFan.thumbGap + DockStackFan.thumbSize,
        ],
        anchorX: spec.anchor.center.dx,
        bottom: spec.room.bottom,
        top: topDock ? spec.room.top : null,
        downward: topDock,
      ),
      spec.bounds,
    );
    return DockStackLayout.fan(
      <DockStackRow>[
        DockStackRow.open(
          label,
          fittedLabel: fitted.text,
          pillWidth: fitted.pillWidth,
        ),
      ],
      geometry,
      rises: !topDock,
    );
  }

  static List<DockFanRow> _clampFan(List<DockFanRow> rows, Rect bounds) {
    final box = DockStackFan.bounds(rows);
    final shift = box.left < bounds.left + 8
        ? bounds.left + 8 - box.left
        : box.right > bounds.right - 8
        ? bounds.right - 8 - box.right
        : 0.0;
    if (shift == 0) return rows;
    return <DockFanRow>[
      for (final row in rows)
        DockFanRow(
          index: row.index,
          left: row.left + shift,
          top: row.top,
          width: row.width,
          height: row.height,
          angle: row.angle,
          iconX: row.iconX + shift,
          iconY: row.iconY,
          iconLeading: row.iconLeading,
        ),
    ];
  }

  static double _maxLabelWidthFor(
    double anchorX,
    DockFanLean? lean,
    Rect bounds,
  ) {
    final available = switch (lean) {
      DockFanLean.right => anchorX - bounds.left,
      DockFanLean.left => bounds.right - anchorX,
      null => math.max(anchorX - bounds.left, bounds.right - anchorX),
    };
    final free =
        available -
        DockStackFan.thumbSize -
        DockStackFan.padX * 2 -
        DockStackFan.thumbGap -
        28;
    return DockStackFan.maxLabelFor(availableWidth: free);
  }

  static double _rowWidth(
    String label,
    TextStyle style, {
    double maxWidth = DockStackFan.labelMaxWidth,
  }) => DockStackFan.rowWidth(_measure(label, style, maxWidth: maxWidth));

  static double _measure(
    String text,
    TextStyle style, {
    double maxWidth = DockStackFan.labelMaxWidth,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    final width = painter.width;
    painter.dispose();
    return width;
  }
}

class _SolveSpec {
  const _SolveSpec({
    required this.anchor,
    required this.bounds,
    required this.position,
    required this.room,
    required this.zh,
    required this.maxFanItems,
    required this.maxGridColumns,
  });

  final Rect anchor;
  final Rect bounds;
  final DockPosition position;
  final ({double top, double bottom}) room;
  final bool zh;
  final int maxFanItems;
  final int maxGridColumns;
}
