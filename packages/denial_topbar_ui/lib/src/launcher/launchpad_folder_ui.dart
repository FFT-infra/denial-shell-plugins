import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart' show KeyboardOnTap;
import 'package:denial_flutter_sdk/services.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'launchpad_folder_overlays.dart';
import 'launchpad_model.dart';
import 'launchpad_physics.dart';
import 'launchpad_prefs.dart';
import 'launchpad_render_cache.dart';

/// Maps pure-Dart [LaunchpadLabelWeight] preference to Flutter [FontWeight].
FontWeight launchpadFlutterFontWeight(LaunchpadLabelWeight w) => switch (w) {
  LaunchpadLabelWeight.light => FontWeight.w300,
  LaunchpadLabelWeight.regular => FontWeight.w400,
  LaunchpadLabelWeight.medium => FontWeight.w500,
  LaunchpadLabelWeight.semibold => FontWeight.w600,
  LaunchpadLabelWeight.bold => FontWeight.w700,
};

/// Calm hover-parting curve (`cubic-bezier(0.25, 1.0, 0.35, 1.0)`) used for
/// live icon parting during drag reorder across the main grid and folders.
const Curve kLaunchpadPartingCurve = Cubic(0.25, 1.0, 0.35, 1.0);

/// Damped spring curve (`damping: 0.78`, `frequency: 1.4`, ~2% gentle
/// overshoot) matching native macOS page-snap feel.
class LaunchpadSpringCurve extends Curve {
  const LaunchpadSpringCurve({this.damping = 0.78, this.frequency = 1.4});

  final double damping;
  final double frequency;

  @override
  double transformInternal(double t) =>
      launchpadSpringEaseOut(t, damping: damping, frequency: frequency);
}

/// Shared classic macOS Launchpad label style with adaptive ink and crisp
/// neutral legibility shadow computed from 64x64 wallpaper luminance.
TextStyle launchpadLabelStyle(
  BuildContext context, {
  double fontSize = 13,
  bool lightText = true,
  FontWeight fontWeight = FontWeight.w500,
  LaunchpadLabelShadow? labelShadow,
}) {
  final style = KitStyle.of(context);
  final List<Shadow>? shadows;
  if (labelShadow != null) {
    shadows = labelShadow.isVisible
        ? <Shadow>[
            Shadow(
              color: const Color(0xFF000000).withValues(
                alpha: labelShadow.opacity.clamp(0.0, 0.90),
              ),
              offset: Offset(0, labelShadow.offset),
              blurRadius: labelShadow.radius * 1.4,
            ),
          ]
        : null;
  } else {
    shadows = lightText
        ? const <Shadow>[
            Shadow(
              color: Color(0x99000000),
              offset: Offset(0, 0.8),
              blurRadius: 2.2,
            ),
          ]
        : const <Shadow>[
            Shadow(
              color: Color(0x55FFFFFF),
              offset: Offset(0, 0.8),
              blurRadius: 1.8,
            ),
          ];
  }
  return TextStyle(
    fontFamily: style.fontFamily,
    package: style.fontFamily == null ? null : style.fontPackage,
    fontFamilyFallback: const <String>[
      'Source Han Sans CN',
      'Noto Sans CJK SC',
    ],
    fontSize: fontSize,
    fontWeight: fontWeight,
    height: 1.2,
    color: lightText ? const Color(0xFFFFFFFF) : const Color(0xFF14161D),
    decoration: TextDecoration.none,
    shadows: shadows,
  );
}

/// Animated folder-creation glass backplate behind a target app icon when
/// another app is hovered onto it to create a folder: smoothly scales from
/// `0.15 -> 1.0` (`180ms` ease-out cubic) using a lightweight on-demand tween
/// so idle tiles allocate zero tickers.
class LaunchpadFolderCreationBackplate extends StatelessWidget {
  const LaunchpadFolderCreationBackplate({
    required this.active,
    required this.size,
    required this.animated,
    this.liquidGlass = true,
    this.lightText = true,
    super.key,
  });

  final bool active;
  final double size;
  final bool animated;
  final bool liquidGlass;
  final bool lightText;

  @override
  Widget build(BuildContext context) {
    if (!active) return const SizedBox.shrink();
    final metrics = launchpadFolderPreviewMetrics(size);
    final backplateSize = (metrics.plateSide * 1.14).roundToDouble();
    final radius = backplateSize * 0.25;
    final glassGradient = liquidGlass
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: lightText
                ? <Color>[
                    const Color(0xFFFFFFFF).withValues(alpha: 0.36),
                    const Color(0xFFEAF2FF).withValues(alpha: 0.20),
                    const Color(0xFFFFFFFF).withValues(alpha: 0.28),
                  ]
                : <Color>[
                    const Color(0xFFFFFFFF).withValues(alpha: 0.84),
                    const Color(0xFFF0F4FA).withValues(alpha: 0.68),
                    const Color(0xFFFFFFFF).withValues(alpha: 0.78),
                  ],
          )
        : null;

    final plate = Container(
      width: backplateSize,
      height: backplateSize,
      decoration: ShapeDecoration(
        color: liquidGlass
            ? null
            : const Color(0xFFFFFFFF).withValues(alpha: 0.28),
        gradient: glassGradient,
        shape: ContinuousCorners(
          radius: radius,
          side: BorderSide(
            color: const Color(0xFFFFFFFF).withValues(
              alpha: liquidGlass ? 0.66 : 0.50,
            ),
            width: liquidGlass ? 1.1 : 0.9,
          ),
        ),
        shadows: const <BoxShadow>[
          BoxShadow(
            color: Color(0x3D000000),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
    );

    if (!animated) return IgnorePointer(child: plate);
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.15, end: 1.0),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        child: plate,
        builder: (context, s, child) => Transform.scale(
          scale: s,
          child: Opacity(
            opacity: ((s - 0.15) / 0.85).clamp(0.0, 1.0),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Launchpad 3x3 folder icon with exact optical plate proportions backed by
/// the bounded 4 MiB [LaunchpadFolderBitmapCache] (collapses 9 nested child
/// icons into a single GPU `RawImage` quad once painted, zero idle tickers).
class LaunchpadFolderIcon extends StatefulWidget {
  const LaunchpadFolderIcon({
    required this.appIds,
    required this.services,
    required this.size,
    this.highlighted = false,
    this.liquidGlass = true,
    this.lightText = true,
    super.key,
  });

  final List<String> appIds;
  final ShellServices services;
  final double size;
  final bool highlighted;
  final bool liquidGlass;
  final bool lightText;

  @override
  State<LaunchpadFolderIcon> createState() => _LaunchpadFolderIconState();
}

class _LaunchpadFolderIconState extends State<LaunchpadFolderIcon> {
  final GlobalKey _boundaryKey = GlobalKey();
  Timer? _captureTimer;
  Timer? _verifyTimer;
  String? _scheduledKey;

  @override
  void dispose() {
    _captureTimer?.cancel();
    _verifyTimer?.cancel();
    super.dispose();
  }

  void _scheduleCapture(String cacheKey, double dpr) {
    if (_scheduledKey == cacheKey) return;
    _captureTimer?.cancel();
    _verifyTimer?.cancel();
    _scheduledKey = cacheKey;
    _captureTimer = Timer(const Duration(milliseconds: 320), () async {
      if (!mounted || widget.highlighted) return;
      final img = await LaunchpadFolderBitmapCache.captureBoundary(
        boundaryKey: _boundaryKey,
        cacheKey: cacheKey,
        pixelRatio: dpr,
      );
      if (img != null && mounted) {
        // Schedule one-time follow-up verification capture so icons that decode
        // slowly on cold boot never remain blank inside the cached bitmap.
        if (!LaunchpadFolderBitmapCache.isVerified(cacheKey)) {
          _verifyTimer = Timer(const Duration(milliseconds: 900), () {
            if (!mounted || widget.highlighted) return;
            LaunchpadFolderBitmapCache.markVerified(cacheKey);
            _scheduledKey = null;
            setState(() {});
          });
        }
        setState(() {});
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final dpr = launchpadFolderSnapshotDpr(context);
    final cacheKey = LaunchpadFolderBitmapCache.keyFor(
      topAppIds: widget.appIds,
      size: widget.size,
      liquidGlass: widget.liquidGlass,
      lightText: widget.lightText,
      pixelRatio: dpr,
    );
    final verified = LaunchpadFolderBitmapCache.isVerified(cacheKey);
    if (!widget.highlighted && verified) {
      final cached = LaunchpadFolderBitmapCache.lookup(cacheKey);
      if (cached != null) {
        return RepaintBoundary(
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: RawImage(
              image: cached,
              width: widget.size,
              height: widget.size,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.low,
            ),
          ),
        );
      }
    }
    if (!widget.highlighted) {
      final cached = LaunchpadFolderBitmapCache.lookup(cacheKey);
      if (cached != null && _scheduledKey == cacheKey) {
        return RepaintBoundary(
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: RawImage(
              image: cached,
              width: widget.size,
              height: widget.size,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.low,
            ),
          ),
        );
      }
      _scheduleCapture(cacheKey, dpr);
    }

    final m = launchpadFolderPreviewMetrics(widget.size);
    final glassGradient = widget.liquidGlass
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: widget.lightText
                ? <Color>[
                    const Color(0xFFFFFFFF).withValues(
                      alpha: widget.highlighted ? 0.42 : 0.28,
                    ),
                    const Color(0xFFE6EEFF).withValues(
                      alpha: widget.highlighted ? 0.24 : 0.14,
                    ),
                    const Color(0xFFFFFFFF).withValues(
                      alpha: widget.highlighted ? 0.32 : 0.20,
                    ),
                  ]
                : <Color>[
                    const Color(0xFFFFFFFF).withValues(
                      alpha: widget.highlighted ? 0.88 : 0.76,
                    ),
                    const Color(0xFFEEF3FA).withValues(
                      alpha: widget.highlighted ? 0.74 : 0.62,
                    ),
                    const Color(0xFFFFFFFF).withValues(
                      alpha: widget.highlighted ? 0.82 : 0.70,
                    ),
                  ],
          )
        : null;

    final plate = Container(
      width: m.plateSide,
      height: m.plateSide,
      padding: EdgeInsets.all(m.innerInset),
      decoration: ShapeDecoration(
        color: widget.liquidGlass
            ? null
            : (widget.lightText
                      ? const Color(0xFFFFFFFF)
                      : const Color(0xFFE8EDF5))
                  .withValues(alpha: widget.highlighted ? 0.36 : 0.24),
        gradient: glassGradient,
        shape: ContinuousCorners(
          radius: m.cornerRadius,
          side: BorderSide(
            color: const Color(0xFFFFFFFF).withValues(
              alpha: widget.highlighted
                  ? 0.74
                  : (widget.liquidGlass
                        ? (widget.lightText ? 0.44 : 0.82)
                        : 0.34),
            ),
            width: widget.highlighted
                ? 1.35
                : (widget.liquidGlass ? 0.85 : 0.75),
          ),
        ),
        shadows: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF000000).withValues(
              alpha: widget.lightText ? 0.22 : 0.16,
            ),
            blurRadius: widget.liquidGlass ? 11 : 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var r = 0; r < 3; r++) ...<Widget>[
              if (r > 0) SizedBox(height: m.spacing),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var c = 0; c < 3; c++) ...<Widget>[
                    if (c > 0) SizedBox(width: m.spacing),
                    SizedBox(
                      width: m.tileSize,
                      height: m.tileSize,
                      child: () {
                        final i = r * 3 + c;
                        if (i >= widget.appIds.length) {
                          return const SizedBox.shrink();
                        }
                        return widget.services.buildApplicationIcon(
                          context,
                          widget.appIds[i],
                        );
                      }(),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );

    final liveBox = SizedBox(
      width: widget.size,
      height: widget.size,
      child: Center(child: plate),
    );

    if (widget.highlighted) {
      return RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 1.0, end: 1.12),
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: liveBox,
          builder: (context, s, child) =>
              Transform.scale(scale: s, child: child),
        ),
      );
    }

    return RepaintBoundary(key: _boundaryKey, child: liveBox);
  }
}

/// Snapshot of a dissolving folder expanding its 3x3 mini-icons smoothly into
/// their new top-level grid cells while the folder glass plate shrinks away.
class LaunchpadFolderDissolveApp {
  const LaunchpadFolderDissolveApp({
    required this.appId,
    required this.iconId,
    required this.fromRect,
    required this.toRect,
  });

  final String appId;
  final String iconId;
  final Rect fromRect;
  final Rect toRect;
}

class LaunchpadFolderDissolveState {
  const LaunchpadFolderDissolveState({
    required this.folderCenter,
    required this.iconSize,
    required this.liquidGlass,
    required this.lightText,
    required this.apps,
  });

  final Offset folderCenter;
  final double iconSize;
  final bool liquidGlass;
  final bool lightText;
  final List<LaunchpadFolderDissolveApp> apps;

  Set<String> get hiddenAppKeys => <String>{
    for (final app in apps) 'app:${app.appId}',
  };
}

/// Overlay animating a folder's glass plate shrinking (`1.0 -> 0.15`) while
/// its member icons expand from their 3x3 preview slots out to full grid cells.
class LaunchpadFolderDissolveOverlay extends StatelessWidget {
  const LaunchpadFolderDissolveOverlay({
    required this.state,
    required this.animation,
    required this.services,
    super.key,
  });

  final LaunchpadFolderDissolveState state;
  final Animation<double> animation;
  final ShellServices services;

  @override
  Widget build(BuildContext context) {
    final m = launchpadFolderPreviewMetrics(state.iconSize);
    final plateBox = Container(
      width: m.plateSide,
      height: m.plateSide,
      decoration: ShapeDecoration(
        color: const Color(0xFFFFFFFF).withValues(
          alpha: state.liquidGlass ? 0.28 : 0.22,
        ),
        shape: ContinuousCorners(
          radius: m.cornerRadius,
          side: BorderSide(
            color: const Color(0xFFFFFFFF).withValues(alpha: 0.46),
            width: 0.9,
          ),
        ),
      ),
    );
    final appIcons = <Widget>[
      for (final app in state.apps)
        services.buildApplicationIcon(context, app.iconId),
    ];
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(animation.value);
          final plateScale = ui.lerpDouble(1.0, 0.15, t)!;
          final plateOpacity = (1.0 - t).clamp(0.0, 1.0);
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Positioned(
                left: state.folderCenter.dx - m.plateSide / 2,
                top: state.folderCenter.dy - m.plateSide / 2,
                child: Opacity(
                  opacity: plateOpacity,
                  child: Transform.scale(scale: plateScale, child: plateBox),
                ),
              ),
              for (var i = 0; i < state.apps.length; i++)
                () {
                  final rect = Rect.lerp(
                    state.apps[i].fromRect,
                    state.apps[i].toRect,
                    t,
                  )!;
                  return Positioned(
                    left: rect.left,
                    top: rect.top,
                    width: rect.width,
                    height: rect.height,
                    child: appIcons[i],
                  );
                }(),
            ],
          );
        },
      ),
    );
  }
}

/// 1:1 macOS Sequoia expanded folder modal overlay:
/// - Full-scale proportions: ~70% screen width x 62% screen height, 6 columns x
///   3 rows, icons at the EXACT SAME [iconSize] as the outer Launchpad grid.
/// - Clean large `32pt` editable folder title above the card (no Material
///   pencil icon, no tutorial text below card).
/// - Origin-anchored zoom open/close animation (`240ms easeOutCubic`).
/// - Continuous out-of-bounds drag handoff (`onBeginHandoffDrag`) that closes
///   the folder while keeping the dragged icon glued to the active pointer!
class LaunchpadFolderOverlay extends StatefulWidget {
  const LaunchpadFolderOverlay({
    required this.folder,
    required this.appTitles,
    required this.appIconIds,
    required this.services,
    required this.iconSize,
    required this.labelFontSize,
    required this.showLabels,
    required this.zh,
    required this.animationsEnabled,
    required this.onLaunchApp,
    required this.onRename,
    required this.onReorderApp,
    required this.onBeginHandoffDrag,
    required this.onSecondaryTapApp,
    required this.onClose,
    this.originRect,
    this.startEditingName = false,
    this.openedByKeyboard = false,
    this.highlightAppId,
    this.lightText = true,
    this.labelShadow,
    this.lockLayout = false,
    this.folderLayoutMode = LaunchpadFolderLayoutMode.paged,
    this.labelWeight = LaunchpadLabelWeight.medium,
    super.key,
  });

  final LaunchpadGridEntry folder;
  final Map<String, String> appTitles;
  final Map<String, String> appIconIds;
  final ShellServices services;
  final double iconSize;
  final double labelFontSize;
  final bool showLabels;
  final bool zh;
  final bool animationsEnabled;
  final Rect? originRect;
  final bool startEditingName;
  final bool openedByKeyboard;
  final String? highlightAppId;
  final bool lightText;
  final LaunchpadLabelShadow? labelShadow;
  final bool lockLayout;
  final LaunchpadFolderLayoutMode folderLayoutMode;
  final LaunchpadLabelWeight labelWeight;
  final ValueChanged<String> onLaunchApp;
  final ValueChanged<String> onRename;
  final void Function(int from, int to) onReorderApp;
  final void Function(String appId, Offset globalPos) onBeginHandoffDrag;
  final void Function(String appId, Offset globalPos) onSecondaryTapApp;
  final VoidCallback onClose;

  @override
  State<LaunchpadFolderOverlay> createState() => _LaunchpadFolderOverlayState();
}

class _LaunchpadFolderOverlayState extends State<LaunchpadFolderOverlay>
    with SingleTickerProviderStateMixin {
  int _cols = 6;
  int _rows = 3;
  double _cardPad = 34.0;
  int get _perPage => _cols * _rows;

  static ({
    double cardWidth,
    double cardHeight,
    int cols,
    int rows,
    double pad,
  }) _resolveFolderLayout(Size screen) {
    final maxCardW = math.max(240.0, math.min(1120.0, screen.width - 28.0));
    final minCardW = math.min(540.0, maxCardW);
    final desiredW =
        screen.width < 680.0 ? screen.width - 28.0 : screen.width * 0.70;
    final cardWidth = desiredW.clamp(minCardW, maxCardW).toDouble();

    final maxCardH = math.max(220.0, math.min(720.0, screen.height - 136.0));
    final minCardH = math.min(400.0, maxCardH);
    final cardHeight = (screen.height * 0.62)
        .clamp(minCardH, maxCardH)
        .toDouble();

    final cols = cardWidth < 380.0 ? 3 : (cardWidth < 580.0 ? 4 : 6);
    final rows = cardHeight < 340.0 ? 2 : 3;
    final pad = (cardWidth < 580.0 || cardHeight < 360.0) ? 18.0 : 34.0;
    return (
      cardWidth: cardWidth,
      cardHeight: cardHeight,
      cols: cols,
      rows: rows,
      pad: pad,
    );
  }

  late final Ticker _motionTicker;
  final ValueNotifier<double> _motionProgressNotifier = ValueNotifier<double>(
    0.0,
  );
  LaunchpadHermiteMotion _motion = LaunchpadHermiteMotion(
    start: 0.0,
    target: 1.0,
    baseDurationSeconds: kLaunchpadFolderMotionDurationMs / 1000.0,
  );
  double _motionElapsedSec = 0.0;
  bool _isOpening = true;
  bool _settledOpen = false;
  late final TextEditingController _nameCtrl = TextEditingController(
    text: widget.folder.folderName ?? '',
  );
  final FocusNode _nameFocus = FocusNode();
  final FocusNode _overlayFocus = FocusNode();
  final GlobalKey _overlayKey = GlobalKey();
  final GlobalKey _cardKey = GlobalKey();
  final PageController _folderPageCtrl = PageController();
  final ScrollController _verticalScrollCtrl = ScrollController();
  DateTime _lastWheelPage = DateTime.fromMillisecondsSinceEpoch(0);

  bool _editingName = false;
  int _folderPage = 0;
  int? _keyboardIndex;

  // Inner pointer drag state (localized ValueNotifier avoids re-blurring card).
  int? _draggingIndex;
  int? _hoverSlotIndex;
  int? _pendingHoverSlot;
  Timer? _hoverSlotTimer;
  final ValueNotifier<Offset?> _dragPointerNotifier = ValueNotifier<Offset?>(
    null,
  );
  Offset? _dragStartGlobal;
  bool _handedOff = false;

  @override
  void initState() {
    super.initState();
    _motionTicker = createTicker(_onMotionTick);
    if (widget.animationsEnabled) {
      _motionProgressNotifier.value = 0.0;
      _isOpening = true;
      _settledOpen = false;
      _motionElapsedSec = 0.0;
      _motion = LaunchpadHermiteMotion(
        start: 0.0,
        target: 1.0,
        baseDurationSeconds: kLaunchpadFolderMotionDurationMs / 1000.0,
      );
      _motionTicker.start();
    } else {
      _motionProgressNotifier.value = 1.0;
      _isOpening = true;
      _settledOpen = true;
    }
    _editingName = widget.startEditingName;

    if (widget.highlightAppId != null) {
      final hi = widget.folder.folderAppIds.indexOf(widget.highlightAppId!);
      if (hi >= 0) {
        _keyboardIndex = hi;
        _folderPage = hi ~/ _perPage;
      }
    } else if (widget.openedByKeyboard &&
        widget.folder.folderAppIds.isNotEmpty) {
      _keyboardIndex = 0;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_folderPage > 0 && _folderPageCtrl.hasClients) {
        _folderPageCtrl.jumpToPage(_folderPage);
      }
      if (_settledOpen) {
        _focusSettledTarget();
      } else {
        _overlayFocus.requestFocus();
      }
    });
  }

  void _focusSettledTarget() {
    if (!mounted) return;
    if (_editingName) {
      _nameFocus.requestFocus();
      _nameCtrl.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _nameCtrl.text.length,
      );
    } else {
      _overlayFocus.requestFocus();
    }
  }

  @override
  void didUpdateWidget(covariant LaunchpadFolderOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.folder.folderId != widget.folder.folderId ||
        (!_editingName &&
            oldWidget.folder.folderName != widget.folder.folderName)) {
      _nameCtrl.text = widget.folder.folderName ?? '';
    }
    if (widget.startEditingName && !oldWidget.startEditingName) {
      setState(() => _editingName = true);
      _nameFocus.requestFocus();
    }
  }

  @override
  void dispose() {
    _hoverSlotTimer?.cancel();
    _dragPointerNotifier.dispose();
    _motionProgressNotifier.dispose();
    _motionTicker.dispose();
    _nameCtrl.dispose();
    _nameFocus.dispose();
    _overlayFocus.dispose();
    _folderPageCtrl.dispose();
    _verticalScrollCtrl.dispose();
    super.dispose();
  }

  void _onMotionTick(Duration elapsed) {
    _motionElapsedSec = elapsed.inMicroseconds / 1000000.0;
    final next = _motion.positionAt(_motionElapsedSec);
    final finished = _motionElapsedSec >= _motion.durationSeconds;
    if (finished) {
      _motionTicker.stop();
      _motionProgressNotifier.value = _motion.target;
      if (!_isOpening) {
        if (mounted) widget.onClose();
        return;
      }
      if (!_settledOpen && mounted) {
        setState(() => _settledOpen = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (_folderPage > 0 && _folderPageCtrl.hasClients) {
            _folderPageCtrl.jumpToPage(_folderPage);
          }
          _focusSettledTarget();
        });
      }
      return;
    }
    if ((next - _motionProgressNotifier.value).abs() > 0.0005) {
      _motionProgressNotifier.value = next;
    }
  }

  void _retargetMotion({required bool opening}) {
    final curVal = _motionProgressNotifier.value;
    if (_isOpening == opening &&
        (_motionTicker.isActive ||
            (opening ? curVal >= 0.999 : curVal <= 0.001))) {
      return;
    }
    if (!opening && _editingName) _commitName();
    _isOpening = opening;
    if (!widget.animationsEnabled) {
      _motionTicker.stop();
      _motionProgressNotifier.value = opening ? 1.0 : 0.0;
      _settledOpen = opening;
      if (!opening) {
        if (mounted) widget.onClose();
      } else if (mounted) {
        setState(() {});
      }
      return;
    }
    final curPos = _motionTicker.isActive
        ? _motion.positionAt(_motionElapsedSec)
        : curVal;
    final curVel = _motionTicker.isActive
        ? _motion.velocityAt(_motionElapsedSec)
        : 0.0;
    _motion = LaunchpadHermiteMotion(
      start: curPos,
      target: opening ? 1.0 : 0.0,
      initialVelocity: curVel,
      baseDurationSeconds: kLaunchpadFolderMotionDurationMs / 1000.0,
    );
    _motionElapsedSec = 0.0;
    final wasSettled = _settledOpen;
    _settledOpen = false;
    _motionTicker.stop();
    _motionTicker.start();
    if (wasSettled && mounted) setState(() {});
  }

  Future<void> _dismissAnimated() async {
    _retargetMotion(opening: false);
  }

  void _commitName() {
    if (!_editingName) return;
    final trimmed = _nameCtrl.text.trim();
    if (trimmed.isNotEmpty && trimmed != widget.folder.folderName) {
      widget.onRename(trimmed);
    } else {
      _nameCtrl.text = widget.folder.folderName ?? '';
    }
    setState(() => _editingName = false);
    _overlayFocus.requestFocus();
  }

  void _goFolderPage(int page, int pageCount) {
    final target = page.clamp(0, math.max<int>(0, pageCount - 1)).toInt();
    if (target == _folderPage) return;
    setState(() => _folderPage = target);
    if (_folderPageCtrl.hasClients) {
      unawaited(
        _folderPageCtrl.animateToPage(
          target,
          duration: widget.animationsEnabled
              ? const Duration(milliseconds: 240)
              : Duration.zero,
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  KeyEventResult _handleKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (_editingName) {
      if (key == LogicalKeyboardKey.escape) {
        _nameCtrl.text = widget.folder.folderName ?? '';
        setState(() => _editingName = false);
        _overlayFocus.requestFocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final apps = widget.folder.folderAppIds;
    final pageCount = math.max(1, (apps.length + _perPage - 1) ~/ _perPage);

    if (key == LogicalKeyboardKey.escape) {
      unawaited(_dismissAnimated());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (_keyboardIndex != null &&
          _keyboardIndex! >= 0 &&
          _keyboardIndex! < apps.length) {
        widget.onLaunchApp(apps[_keyboardIndex!]);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    LaunchpadNavDir? dir;
    if (key == LogicalKeyboardKey.arrowRight) dir = LaunchpadNavDir.right;
    if (key == LogicalKeyboardKey.arrowLeft) dir = LaunchpadNavDir.left;
    if (key == LogicalKeyboardKey.arrowDown) dir = LaunchpadNavDir.down;
    if (key == LogicalKeyboardKey.arrowUp) dir = LaunchpadNavDir.up;
    if (dir != null && apps.isNotEmpty) {
      final next = launchpadNextFlatIndex(
        currentIndex: _keyboardIndex,
        dir: dir,
        totalItems: apps.length,
        columns: _cols,
        rows: _rows,
        currentPage: _folderPage,
      );
      if (next != null) {
        setState(() => _keyboardIndex = next);
        _goFolderPage(next ~/ _perPage, pageCount);
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Offset _toOverlayLocal(Offset globalPos) {
    final box = _overlayKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return globalPos;
    return box.globalToLocal(globalPos);
  }

  Rect? _cardLocalRect() {
    final box = _cardKey.currentContext?.findRenderObject() as RenderBox?;
    final root = _overlayKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final origin = root != null
        ? box.localToGlobal(Offset.zero, ancestor: root)
        : box.localToGlobal(Offset.zero);
    return origin & box.size;
  }

  void _onTilePointerMove(PointerMoveEvent e, int totalApps) {
    if (widget.lockLayout || _draggingIndex == null || _handedOff) return;
    final localPos = _toOverlayLocal(e.position);
    final start = _dragStartGlobal;
    final wasActive = _dragPointerNotifier.value != null;
    if (!wasActive && start != null && (localPos - start).distance < 7) {
      return;
    }
    final cardRect = _cardLocalRect();
    if (cardRect != null && !cardRect.inflate(6).contains(localPos)) {
      final appId = widget.folder.folderAppIds[_draggingIndex!];
      _hoverSlotTimer?.cancel();
      _pendingHoverSlot = null;
      _handedOff = true;
      _dragPointerNotifier.value = null;
      setState(() {
        _draggingIndex = null;
        _hoverSlotIndex = null;
      });
      KitHaptics.tick();
      widget.onBeginHandoffDrag(appId, localPos);
      return;
    }

    int? nextHover;
    if (cardRect != null) {
      final local = localPos - cardRect.topLeft;
      final pad = _cardPad;
      final innerW = cardRect.width - pad * 2;
      final innerH = cardRect.height - pad * 2;
      if (innerW > 0 && innerH > 0) {
        final col = ((local.dx - pad) / (innerW / _cols))
            .floor()
            .clamp(0, _cols - 1)
            .toInt();
        final scrollOffsetY =
            widget.folderLayoutMode == LaunchpadFolderLayoutMode.vertical &&
                _verticalScrollCtrl.hasClients
            ? _verticalScrollCtrl.offset
            : 0.0;
        final rowHeight = innerH / _rows;
        final maxRows =
            widget.folderLayoutMode == LaunchpadFolderLayoutMode.vertical
            ? math.max(1, (totalApps + _cols - 1) ~/ _cols)
            : _rows;
        final row = (((local.dy - pad) + scrollOffsetY) / rowHeight)
            .floor()
            .clamp(0, maxRows - 1)
            .toInt();
        final candidate =
            widget.folderLayoutMode == LaunchpadFolderLayoutMode.vertical
            ? row * _cols + col
            : _folderPage * _perPage + row * _cols + col;
        if (candidate < totalApps) nextHover = candidate;
      }
    }

    _dragPointerNotifier.value = localPos;
    if (!wasActive) {
      setState(() {});
    }
    if (nextHover != _hoverSlotIndex && nextHover != _pendingHoverSlot) {
      _pendingHoverSlot = nextHover;
      _hoverSlotTimer?.cancel();
      _hoverSlotTimer = Timer(
        const Duration(milliseconds: kLaunchpadHoverUpdateDelayMs),
        () {
          if (!mounted || _draggingIndex == null) return;
          setState(() {
            _hoverSlotIndex = _pendingHoverSlot;
            _pendingHoverSlot = null;
          });
        },
      );
    }
  }

  void _onTilePointerUp(int sourceIndex) {
    _hoverSlotTimer?.cancel();
    _pendingHoverSlot = null;
    final from = _draggingIndex;
    final to = _hoverSlotIndex;
    final wasDragging = _dragPointerNotifier.value != null;
    _dragPointerNotifier.value = null;
    setState(() {
      _draggingIndex = null;
      _hoverSlotIndex = null;
      _dragStartGlobal = null;
    });
    if (_handedOff) {
      _handedOff = false;
      return;
    }
    if (wasDragging && from != null && to != null && from != to) {
      KitHaptics.tick();
      widget.onReorderApp(from, to);
      return;
    }
    if (!wasDragging && !_editingName) {
      if (sourceIndex >= 0 && sourceIndex < widget.folder.folderAppIds.length) {
        widget.onLaunchApp(widget.folder.folderAppIds[sourceIndex]);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final fl = _resolveFolderLayout(screen);
    _cols = fl.cols;
    _rows = fl.rows;
    _cardPad = fl.pad;
    final cardWidth = fl.cardWidth;
    final cardHeight = fl.cardHeight;

    final apps = widget.folder.folderAppIds;
    final pageCount = math.max(1, (apps.length + _perPage - 1) ~/ _perPage);
    if (_folderPage >= pageCount) _folderPage = pageCount - 1;

    final origin = widget.originRect;
    final centerY = (screen.height / 2 + 24)
        .clamp(
          math.min(cardHeight / 2 + 64, screen.height / 2),
          math.max(cardHeight / 2 + 64, screen.height - cardHeight / 2 - 24),
        )
        .toDouble();
    final targetCenter = Offset(screen.width / 2, centerY);
    final cardRect = Rect.fromCenter(
      center: targetCenter,
      width: cardWidth,
      height: cardHeight,
    );
    final isSettledOpen = _settledOpen && _isOpening;

    final isDraggingInner =
        _draggingIndex != null && _dragPointerNotifier.value != null;
    final previewApps = (isDraggingInner &&
            _hoverSlotIndex != null &&
            _draggingIndex != _hoverSlotIndex)
        ? () {
            final list = List<String>.of(apps);
            final moved = list.removeAt(_draggingIndex!);
            list.insert(_hoverSlotIndex!.clamp(0, list.length), moved);
            return list;
          }()
        : apps;

    final draggedAppId = (isDraggingInner && _draggingIndex! < apps.length)
        ? apps[_draggingIndex!]
        : null;

    return Focus(
      key: _overlayKey,
      focusNode: _overlayFocus,
      onKeyEvent: (_, e) => _handleKey(e),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (_editingName) {
                _commitName();
              } else {
                _retargetMotion(opening: false);
              }
            },
            child: ValueListenableBuilder<double>(
              valueListenable: _motionProgressNotifier,
              builder: (_, p, _) => ColoredBox(
                color: Color.fromARGB((0x2E * p).round().clamp(0, 255), 0, 0, 0),
              ),
            ),
          ),
          if (!isSettledOpen && origin != null)
            LaunchpadFolderHermiteFlight(
              apps: apps,
              appTitles: widget.appTitles,
              appIconIds: widget.appIconIds,
              services: widget.services,
              originRect: origin,
              cardRect: cardRect,
              progressListenable: _motionProgressNotifier,
              folderPage: _folderPage,
              cols: _cols,
              rows: _rows,
              iconSize: widget.iconSize,
              cardPadding: _cardPad,
              showLabels: widget.showLabels,
              labelFontSize: widget.labelFontSize,
              lightText: widget.lightText,
              labelWeight: widget.labelWeight,
              labelShadow: widget.labelShadow,
              titleBuilder: _buildFolderTitle,
              onTapCard: () {
                if (!_isOpening) _retargetMotion(opening: true);
              },
            )
          else
            () {
              // Position title, card, and page dots at the EXACT same
              // `cardRect` coordinates as `LaunchpadFolderHermiteFlight` so
              // settling and closing produce a 0.0px vertical transition!
              final settledStack = Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  Positioned(
                    left: cardRect.left,
                    top: math.max(8.0, cardRect.top - 70),
                    width: cardRect.width,
                    child: _buildFolderTitle(context, cardWidth),
                  ),
                  Positioned.fromRect(
                    rect: cardRect,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _editingName ? _commitName : () {},
                      child: RepaintBoundary(
                        child: ClipPath(
                          clipper: ShapeBorderClipper(
                            shape: ContinuousCorners(radius: 30),
                          ),
                          child: BackdropFilter(
                            filter: ui.ImageFilter.blur(
                              sigmaX: 28,
                              sigmaY: 28,
                              tileMode: ui.TileMode.clamp,
                            ),
                            child: Container(
                              key: _cardKey,
                              width: cardWidth,
                              height: cardHeight,
                              padding: EdgeInsets.all(_cardPad),
                              decoration: ShapeDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: <Color>[
                                    const Color(0xFFFFFFFF).withValues(
                                      alpha: 0.25,
                                    ),
                                    const Color(0xFFEAF0FA).withValues(
                                      alpha: 0.15,
                                    ),
                                    const Color(0xFFFFFFFF).withValues(
                                      alpha: 0.20,
                                    ),
                                  ],
                                ),
                                shape: ContinuousCorners(
                                  radius: 30,
                                  side: BorderSide(
                                    color: const Color(0xFFFFFFFF).withValues(
                                      alpha: 0.37,
                                    ),
                                    width: 0.9,
                                  ),
                                ),
                                shadows: const <BoxShadow>[
                                  BoxShadow(
                                    color: Color(0x4D000000),
                                    blurRadius: 40,
                                    offset: Offset(0, 16),
                                  ),
                                ],
                              ),
                              child: _buildFolderCardBody(
                                context,
                                previewApps: previewApps,
                                totalApps: apps.length,
                                pageCount: pageCount,
                                draggedAppId: draggedAppId,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (widget.folderLayoutMode ==
                          LaunchpadFolderLayoutMode.paged &&
                      pageCount > 1)
                    Positioned(
                      left: cardRect.left,
                      top: cardRect.bottom + 14,
                      width: cardRect.width,
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            for (var i = 0; i < pageCount; i++)
                              GestureDetector(
                                onTap: () => _goFolderPage(i, pageCount),
                                child: SizedBox(
                                  width: 16,
                                  height: 22,
                                  child: Center(
                                    child: Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: const Color(0xFFFFFFFF)
                                            .withValues(
                                              alpha: i == _folderPage
                                                  ? 1.0
                                                  : 0.48,
                                            ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
              if (isSettledOpen) return settledStack;
              return ValueListenableBuilder<double>(
                valueListenable: _motionProgressNotifier,
                child: settledStack,
                builder: (_, p, child) => Transform.scale(
                  scale: ui.lerpDouble(0.86, 1.0, p)!,
                  child: child,
                ),
              );
            }(),
          if (draggedAppId != null)
            ValueListenableBuilder<Offset?>(
              valueListenable: _dragPointerNotifier,
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: Transform.scale(
                    scale: 1.12,
                    child: SizedBox(
                      width: widget.iconSize,
                      height: widget.iconSize,
                      child: widget.services.buildApplicationIcon(
                        context,
                        widget.appIconIds[draggedAppId] ?? draggedAppId,
                      ),
                    ),
                  ),
                ),
              ),
              builder: (context, pos, iconChild) {
                if (pos == null) return const SizedBox.shrink();
                return Positioned(
                  left: pos.dx - widget.iconSize / 2,
                  top: pos.dy - widget.iconSize / 2,
                  child: iconChild!,
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildFolderTitle(BuildContext context, double cardWidth) {
    return SizedBox(
      width: cardWidth,
      height: 52,
      child: Center(
        child: _editingName
            ? Container(
                width: math.min(340.0, math.max(180.0, cardWidth - 24.0)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFFFF).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFFFFFFFF).withValues(alpha: 0.34),
                    width: 0.85,
                  ),
                ),
                child: KeyboardOnTap(
                  focusNode: _nameFocus,
                  child: EditableText(
                    controller: _nameCtrl,
                    focusNode: _nameFocus,
                    autofocus: true,
                    textAlign: TextAlign.center,
                    style: launchpadLabelStyle(
                      context,
                      fontSize: 30,
                      lightText: widget.lightText,
                      labelShadow: widget.labelShadow,
                    ).copyWith(fontWeight: FontWeight.w400),
                    cursorColor: widget.lightText
                        ? const Color(0xFFFFFFFF)
                        : const Color(0xFF14161D),
                    backgroundCursorColor: widget.lightText
                        ? const Color(0x66FFFFFF)
                        : const Color(0x6614161D),
                    onSubmitted: (_) => _commitName(),
                    onEditingComplete: _commitName,
                  ),
                ),
              )
            : MouseRegion(
                cursor: SystemMouseCursors.text,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    setState(() => _editingName = true);
                    _nameFocus.requestFocus();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 4,
                    ),
                    child: Text(
                      widget.folder.folderName ??
                          (widget.zh ? '新建文件夹' : 'Folder'),
                      style: launchpadLabelStyle(
                        context,
                        fontSize: 32,
                        lightText: widget.lightText,
                        labelShadow: widget.labelShadow,
                      ).copyWith(fontWeight: FontWeight.w300),
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildFolderCardBody(
    BuildContext context, {
    required List<String> previewApps,
    required int totalApps,
    required int pageCount,
    required String? draggedAppId,
  }) {
    if (widget.folderLayoutMode == LaunchpadFolderLayoutMode.vertical) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final totalRows = math.max(
            _rows,
            (previewApps.length + _cols - 1) ~/ _cols,
          );
          final rowH = constraints.maxHeight / _rows;
          return SingleChildScrollView(
            controller: _verticalScrollCtrl,
            child: SizedBox(
              width: constraints.maxWidth,
              height: totalRows * rowH,
              child: _buildInnerPageGrid(
                context,
                slice: previewApps,
                pageOffset: 0,
                totalApps: totalApps,
                draggedAppId: draggedAppId,
                rowCount: totalRows,
              ),
            ),
          );
        },
      );
    }
    return Listener(
      onPointerSignal: (sig) {
        if (sig is! PointerScrollEvent || pageCount <= 1) return;
        final now = DateTime.now();
        if (now.difference(_lastWheelPage).inMilliseconds < 180) return;
        final raw = sig.scrollDelta.dx.abs() > sig.scrollDelta.dy.abs()
            ? sig.scrollDelta.dx
            : sig.scrollDelta.dy;
        if (raw.abs() < 4) return;
        _lastWheelPage = now;
        _goFolderPage(_folderPage + (raw > 0 ? 1 : -1), pageCount);
      },
      child: PageView.builder(
        controller: _folderPageCtrl,
        itemCount: pageCount,
        onPageChanged: (p) => setState(() => _folderPage = p),
        itemBuilder: (context, pIdx) {
          final start = pIdx * _perPage;
          final end = math.min(start + _perPage, previewApps.length);
          final slice = previewApps.sublist(start, end);
          return _buildInnerPageGrid(
            context,
            slice: slice,
            pageOffset: start,
            totalApps: totalApps,
            draggedAppId: draggedAppId,
          );
        },
      ),
    );
  }

  Widget _buildInnerPageGrid(
    BuildContext context, {
    required List<String> slice,
    required int pageOffset,
    required int totalApps,
    required String? draggedAppId,
    int? rowCount,
  }) {
    final effectiveRows = rowCount ?? _rows;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cellW = constraints.maxWidth / _cols;
        final cellH = constraints.maxHeight / math.max(1, effectiveRows);
        final maxIconByCell = math.max(
          28.0,
          math.min(
            cellW - 18.0,
            cellH - (widget.showLabels ? 38.0 : 16.0),
          ),
        );
        final effectiveIconSize = math.min(widget.iconSize, maxIconByCell);

        return Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            for (var i = 0; i < slice.length; i++)
              () {
                final appId = slice[i];
                final col = i % _cols;
                final row = i ~/ _cols;
                final globalIdx = pageOffset + i;
                final sourceIdx = widget.folder.folderAppIds.indexOf(appId);
                final isDragged = draggedAppId == appId;
                final isFocused = _keyboardIndex == globalIdx;

                return AnimatedPositioned(
                  key: ValueKey<String>('fapp:$appId'),
                  duration: widget.animationsEnabled
                      ? const Duration(milliseconds: kLaunchpadPartingDurationMs)
                      : Duration.zero,
                  curve: kLaunchpadPartingCurve,
                  left: col * cellW,
                  top: row * cellH,
                  width: cellW,
                  height: cellH,
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (e) {
                      if (e.buttons == 1) {
                        _handedOff = false;
                        _dragStartGlobal = _toOverlayLocal(e.position);
                        _draggingIndex = sourceIdx;
                      }
                    },
                    onPointerMove: (e) => _onTilePointerMove(e, totalApps),
                    onPointerUp: (_) => _onTilePointerUp(sourceIdx),
                    onPointerCancel: (_) {
                      _hoverSlotTimer?.cancel();
                      _pendingHoverSlot = null;
                      _dragPointerNotifier.value = null;
                      setState(() {
                        _draggingIndex = null;
                        _hoverSlotIndex = null;
                        _dragStartGlobal = null;
                      });
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onSecondaryTapDown: (d) => widget.onSecondaryTapApp(
                        appId,
                        _toOverlayLocal(d.globalPosition),
                      ),
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 110),
                        opacity: isDragged ? 0.0 : 1.0,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: ShapeDecoration(
                                color: isFocused
                                    ? const Color(0xFFFFFFFF)
                                        .withValues(alpha: 0.22)
                                    : const Color(0x00000000),
                                shape: ContinuousCorners(
                                  radius: effectiveIconSize * 0.28,
                                  side: isFocused
                                      ? BorderSide(
                                          color: const Color(0xFFFFFFFF)
                                              .withValues(alpha: 0.56),
                                          width: 1.5,
                                        )
                                      : BorderSide.none,
                                ),
                              ),
                              child: SizedBox(
                                width: effectiveIconSize,
                                height: effectiveIconSize,
                                child: widget.services.buildApplicationIcon(
                                  context,
                                  widget.appIconIds[appId] ?? appId,
                                ),
                              ),
                            ),
                            if (widget.showLabels) ...<Widget>[
                              const SizedBox(height: 6),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Text(
                                  widget.appTitles[appId] ?? appId,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: launchpadLabelStyle(
                                    context,
                                    fontSize: widget.labelFontSize,
                                    lightText: widget.lightText,
                                    fontWeight: launchpadFlutterFontWeight(
                                      widget.labelWeight,
                                    ),
                                    labelShadow: widget.labelShadow,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }(),
          ],
        );
      },
    );
  }
}
