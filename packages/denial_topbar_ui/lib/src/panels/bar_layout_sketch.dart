part of 'bar_settings_panel.dart';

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
    BarPart.fixedSpacer => 3,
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
        if (id != BarPart.spacer &&
            id != BarPart.fixedSpacer &&
            id != BarPart.gap) {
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
  const _PresetShelf({required this.settings, this.showTools = true});

  final BarSettings settings;
  final bool showTools;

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
        if (showTools)
          PresetTools(current: current, modified: modified, settings: s),
      ],
    );
  }
}

