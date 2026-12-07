import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_springs.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_settings.dart';
import 'l10n.dart';
import 'workspace_overview_layout.dart';

abstract final class OverviewTuning {
  static const double minimisedRow = 62;
  static const String panelId = 'spaces';
}

OverviewBarEdge overviewBarEdge(PanelEdge side) => switch (side) {
  PanelEdge.bottom => OverviewBarEdge.bottom,
  PanelEdge.left => OverviewBarEdge.left,
  PanelEdge.right => OverviewBarEdge.right,
  PanelEdge.top || PanelEdge.hidden => OverviewBarEdge.top,
};

OverviewCardSizePreset overviewCardPreset(BarOverviewCardSize size) =>
    switch (size) {
      BarOverviewCardSize.compact => OverviewCardSizePreset.compact,
      BarOverviewCardSize.standard => OverviewCardSizePreset.standard,
      BarOverviewCardSize.large => OverviewCardSizePreset.large,
    };

double workspaceOverviewAspect(Rect? bounds, Size scene) {
  final size = bounds?.size ?? scene;
  return size.height > 0 ? size.width / size.height : 16 / 9;
}

OvRect workspaceOvRect(Rect r) => OvRect(r.left, r.top, r.width, r.height);

/// Whether the host has something to draw for [window]. Where it has not,
/// it would draw a bare icon; the overview draws its own stand-in instead.
bool workspaceHasSurface(DenialWindow window) =>
    !window.isLocalFlutter &&
    !window.presentationCoordinateRect.size.isEmpty &&
    window.mainVisibleSurfaceIds.isNotEmpty;

/// Wallpaper descriptor resolved for one output.
typedef WorkspaceOutputWallpaper = ({
  WallpaperResource resource,
  Alignment alignment,
  double darkness,
});

WorkspaceOutputWallpaper resolveWorkspaceOutputWallpaper(
  WidgetRef ref,
  int monitorId,
) {
  final assignment = ref.watch(
    wallpaperControllerProvider.select((state) => state.assignment),
  );
  final outputs = ref.watch(displayLayoutProvider)?.outputs;
  String? outputName;
  if (outputs != null) {
    for (final output in outputs) {
      if (output.monitorId == monitorId) {
        outputName = output.name;
        break;
      }
    }
  }
  final resource = outputName != null
      ? assignment.forOutput(outputName)
      : assignment.all;
  final spanAlign = outputName != null
      ? assignment.alignmentForOutput(outputName)
      : assignment.spanAlignment;
  final darkness = outputName != null
      ? assignment.darknessForOutput(outputName)
      : assignment.allDarkness;
  return (
    resource: resource,
    alignment: Alignment(spanAlign.x, spanAlign.y),
    darkness: darkness,
  );
}

class WorkspaceCardWallpaper extends StatelessWidget {
  const WorkspaceCardWallpaper({
    required this.wallpaper,
    required this.width,
    required this.height,
    super.key,
  });

  final WorkspaceOutputWallpaper wallpaper;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final targetW = math.max(64.0, width * 2);
    final targetH = math.max(40.0, height * 2);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Image(
          image: wallpaperImageProvider(
            wallpaper.resource,
            targetPixelSize: Size(targetW, targetH),
          ),
          fit: BoxFit.cover,
          alignment: wallpaper.alignment,
          filterQuality: FilterQuality.low,
          gaplessPlayback: true,
          errorBuilder: (context, error, stack) => const SizedBox.shrink(),
        ),
        ColoredBox(
          color: const Color(0xff000000).withValues(
            alpha: (0.18 + wallpaper.darkness * 0.45).clamp(0.18, 0.72),
          ),
        ),
      ],
    );
  }
}

/// Minimised windows, side by side under the cards.
class WorkspaceMinimisedRow extends StatelessWidget {
  const WorkspaceMinimisedRow({
    required this.windows,
    required this.ink,
    required this.item,
    super.key,
  });

  final List<DenialWindow> windows;
  final Color ink;
  final Widget Function(DenialWindow window, Size size) item;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        return Row(
          children: <Widget>[
            BarGlyph(
              BarIcons.minus,
              size: 12,
              color: ink.withValues(alpha: 0.45),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final window in windows) ...<Widget>[
                      item(window, Size(_width(window, height), height)),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  static double _width(DenialWindow window, double height) {
    final size = window.presentationCoordinateRect.size;
    final ratio = size.isEmpty ? 1.5 : size.width / size.height;
    return (height * ratio).clamp(height, height * 2.2).toDouble();
  }
}

/// Grows its child in when it is new and shrinks it out when it leaves.
class WorkspacePopAnimation extends StatefulWidget {
  const WorkspacePopAnimation({
    required this.appear,
    required this.leaving,
    required this.child,
    super.key,
  });

  /// Whether to grow in; the windows a panel opens with are simply there.
  final bool appear;
  final bool leaving;
  final Widget child;

  @override
  State<WorkspacePopAnimation> createState() => _WorkspacePopAnimationState();
}

class _WorkspacePopAnimationState extends State<WorkspacePopAnimation>
    with SingleTickerProviderStateMixin {
  late final KitSpring _shown = KitSpring(
    widget.appear && !widget.leaving ? 0 : 1,
    kitStyle.value.panelGrow,
  );
  late final KitSprings _springs = KitSprings(this, <KitSpring>[_shown]);

  @override
  void initState() {
    super.initState();
    _head();
  }

  @override
  void didUpdateWidget(WorkspacePopAnimation old) {
    super.didUpdateWidget(old);
    if (old.leaving != widget.leaving) _head();
  }

  void _head() {
    final style = kitStyle.value;
    _shown
      ..tune(widget.leaving ? style.panelShrink : style.panelGrow)
      ..target = widget.leaving ? 0 : 1;
    if (_shown.value == _shown.target) return;
    _springs.kick(reduceMotion: KitMotion.now.reduced);
  }

  @override
  void dispose() {
    _springs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: widget.leaving,
      child: AnimatedBuilder(
        animation: _springs,
        builder: (context, child) {
          final v = _shown.value;
          if (v >= 1 && !_springs.moving) return child!;
          return Opacity(
            opacity: v.clamp(0.0, 1.0).toDouble(),
            child: Transform.scale(scale: 0.6 + 0.4 * v, child: child),
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// A window drawn without its picture: a block in its place and shape, with
/// the application's icon and, where there is room, its title.
class WorkspaceWindowBlock extends StatelessWidget {
  const WorkspaceWindowBlock({
    required this.services,
    required this.window,
    required this.radius,
    this.lifted = false,
    this.mark = true,
    this.showBlockTitle = true,
    this.child,
    super.key,
  });

  final ShellServices services;
  final DenialWindow window;
  final double radius;
  final bool lifted;

  /// Whether the icon and title are drawn.
  final bool mark;
  final bool showBlockTitle;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final urgent = window.wantsAttention;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          ink.withValues(alpha: 0.14),
          theme.colors.surfaceContainer,
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: urgent
              ? const Color(0xFFFF8C00)
              : ink.withValues(alpha: 0.18),
          width: urgent ? 1.5 : 0.6,
        ),
        boxShadow: lifted && style.shadow > 0
            ? <BoxShadow>[
                BoxShadow(
                  color: theme.colors.shadow.withValues(
                    alpha: 0.4 * style.shadow,
                  ),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final h = constraints.maxHeight;
            final icon = math.min(30.0, math.min(w, h) * 0.5);
            final titled =
                showBlockTitle && w >= 72 && h >= 58 && window.title.isNotEmpty;
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (mark)
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      SizedBox.square(
                        dimension: icon,
                        child: services.buildApplicationIcon(
                          context,
                          window.appId,
                        ),
                      ),
                      if (titled)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
                          child: Text(
                            window.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BarType.caption.copyWith(
                              fontSize: 10,
                              color: theme.colors.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ?child,
                if (urgent)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: IgnorePointer(
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFF8C00),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One window inside a card: its picture or stand-in, its title and a close
/// button under the pointer, and the gestures that raise, close or move it.
class WorkspaceWindowThumb extends StatefulWidget {
  const WorkspaceWindowThumb({
    required this.services,
    required this.window,
    required this.live,
    required this.standIn,
    required this.faded,
    required this.focused,
    required this.radius,
    required this.middleClickCloses,
    required this.showWindowTitles,
    required this.onTap,
    required this.onClose,
    required this.onSecondaryTap,
    required this.onDragStart,
    required this.onDragMove,
    required this.onDragEnd,
    required this.onDragCancel,
    super.key,
  });

  final ShellServices services;
  final DenialWindow window;
  final bool live;
  final bool standIn;
  final bool faded;
  final bool focused;
  final double radius;
  final bool middleClickCloses;
  final BarOverviewWindowTitles showWindowTitles;
  final VoidCallback onTap;
  final VoidCallback onClose;
  final ValueChanged<Offset> onSecondaryTap;
  final ValueChanged<Offset>? onDragStart;
  final ValueChanged<Offset> onDragMove;
  final VoidCallback onDragEnd;
  final VoidCallback onDragCancel;

  @override
  State<WorkspaceWindowThumb> createState() => _WorkspaceWindowThumbState();
}

class _WorkspaceWindowThumbState extends State<WorkspaceWindowThumb> {
  bool _hovered = false;
  bool _byPan = false;
  bool _byHold = false;

  static const Set<PointerDeviceKind> _pointers = <PointerDeviceKind>{
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };

  @override
  Widget build(BuildContext context) {
    final start = widget.onDragStart;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Listener(
        onPointerDown: (event) {
          if (widget.middleClickCloses &&
              event.buttons == kMiddleMouseButton) {
            widget.onClose();
          }
        },
        child: GestureDetector(
          onTap: widget.onTap,
          onSecondaryTapUp: (details) =>
              widget.onSecondaryTap(details.globalPosition),
          onLongPressStart: start == null
              ? null
              : (details) {
                  _byHold = true;
                  start(details.globalPosition);
                },
          onLongPressMoveUpdate: start == null
              ? null
              : (details) => widget.onDragMove(details.globalPosition),
          onLongPressEnd: start == null
              ? null
              : (_) {
                  _byHold = false;
                  widget.onDragEnd();
                },
          onLongPressCancel: start == null
              ? null
              : () {
                  if (!_byHold) return;
                  _byHold = false;
                  widget.onDragCancel();
                },
          child: GestureDetector(
            supportedDevices: _pointers,
            onPanStart: start == null
                ? null
                : (details) {
                    if (_byHold) return;
                    _byPan = true;
                    start(details.globalPosition);
                  },
            onPanUpdate: start == null
                ? null
                : (details) {
                    if (_byPan) widget.onDragMove(details.globalPosition);
                  },
            onPanEnd: start == null
                ? null
                : (_) {
                    if (!_byPan) return;
                    _byPan = false;
                    widget.onDragEnd();
                  },
            onPanCancel: start == null
                ? null
                : () {
                    if (!_byPan) return;
                    _byPan = false;
                    widget.onDragCancel();
                  },
            child: AnimatedOpacity(
              opacity: widget.faded ? 0.3 : 1,
              duration: KitMotion.duration(context, KitMotion.fade),
              child: _buildThumbBody(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildThumbBody(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final window = widget.window;
    final title = window.title.isEmpty ? window.appId : window.title;
    final lit = _hovered || widget.focused;
    return WorkspaceWindowBlock(
      services: widget.services,
      window: window,
      radius: widget.radius,
      mark: widget.standIn,
      showBlockTitle: widget.showWindowTitles != BarOverviewWindowTitles.never,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          final canShowClose = w >= 24 && h >= 20;
          final canShowTitle = w >= 42 && h >= 22;
          final showTitleBar = switch (widget.showWindowTitles) {
            BarOverviewWindowTitles.always => canShowTitle,
            BarOverviewWindowTitles.hover => lit && canShowTitle,
            BarOverviewWindowTitles.never => false,
          };
          final showFloatingClose =
              widget.showWindowTitles == BarOverviewWindowTitles.never &&
              lit &&
              canShowClose;
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (widget.live)
                widget.services.buildWindowPreview(context, window.objectId),
              if (canShowTitle)
                _buildTitleBar(
                  context,
                  theme: theme,
                  style: style,
                  title: title,
                  showTitleBar: showTitleBar,
                  canShowClose: canShowClose,
                  lit: lit,
                ),
              if (!canShowTitle && lit && canShowClose || showFloatingClose)
                _buildFloatingClose(context, theme: theme, style: style),
              if (lit)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(widget.radius),
                        border: Border.all(
                          color: style
                              .accent(theme)
                              .withValues(alpha: widget.focused ? 1.0 : 0.9),
                          width: widget.focused ? 2.0 : 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTitleBar(
    BuildContext context, {
    required ShellThemeData theme,
    required KitStyle style,
    required String title,
    required bool showTitleBar,
    required bool canShowClose,
    required bool lit,
  }) {
    return Positioned(
      left: 0,
      top: 0,
      right: 0,
      child: AnimatedOpacity(
        opacity: showTitleBar ? 1 : 0,
        duration: KitMotion.duration(context, KitMotion.fade),
        child: IgnorePointer(
          ignoring: !showTitleBar,
          child: Container(
            height: 19,
            padding: const EdgeInsets.only(left: 5),
            color: theme.colors.panelBackground.withValues(alpha: 0.86),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.caption.copyWith(
                      fontSize: 9.5,
                      color: theme.colors.textPrimary,
                    ),
                  ),
                ),
                if (canShowClose &&
                    (lit ||
                        widget.showWindowTitles ==
                            BarOverviewWindowTitles.always))
                  Pressable(
                    scale: Pressable.small,
                    wash: true,
                    shape: style.disc(19),
                    onTap: widget.onClose,
                    child: SizedBox.square(
                      dimension: 19,
                      child: Center(
                        child: BarGlyph(
                          BarIcons.xmark,
                          size: 9,
                          color: theme.colors.textPrimary,
                          semanticLabel: context.tr('Close Window'),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingClose(
    BuildContext context, {
    required ShellThemeData theme,
    required KitStyle style,
  }) {
    return Positioned(
      top: 2,
      right: 2,
      child: Pressable(
        scale: Pressable.small,
        wash: true,
        shape: style.disc(18),
        onTap: widget.onClose,
        child: Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: theme.colors.panelBackground.withValues(alpha: 0.88),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: BarGlyph(
              BarIcons.xmark,
              size: 9,
              color: theme.colors.textPrimary,
              semanticLabel: context.tr('Close Window'),
            ),
          ),
        ),
      ),
    );
  }
}
