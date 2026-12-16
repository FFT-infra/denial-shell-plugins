import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart' show KeyboardOnTap;
import 'package:denial_flutter_sdk/services.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'launchpad_model.dart';

/// Shared classic macOS Launchpad label style with adaptive ink and soft
/// legibility shadow (inspired by `LaunchNext/BackgroundLabelContrast.swift`).
TextStyle launchpadLabelStyle(
  BuildContext context, {
  double fontSize = 13,
  bool lightText = true,
}) {
  final style = KitStyle.of(context);
  return TextStyle(
    fontFamily: style.fontFamily,
    package: style.fontFamily == null ? null : style.fontPackage,
    fontFamilyFallback: const <String>[
      'Source Han Sans CN',
      'Noto Sans CJK SC',
    ],
    fontSize: fontSize,
    fontWeight: FontWeight.w500,
    height: 1.2,
    color: lightText ? const Color(0xFFFFFFFF) : const Color(0xFF14161D),
    decoration: TextDecoration.none,
    shadows: lightText
        ? const <Shadow>[
            Shadow(
              color: Color(0xB3000000),
              offset: Offset(0, 1),
              blurRadius: 3.5,
            ),
          ]
        : const <Shadow>[
            Shadow(
              color: Color(0x66FFFFFF),
              offset: Offset(0, 1),
              blurRadius: 2.5,
            ),
          ],
  );
}

/// Animated matte folder-creation backplate behind a target app icon when
/// another app is hovered onto it to create a folder: smoothly scales from
/// 0.15 -> 1.0 (1:1 `LaunchNext/CAGridView+FolderCreation.swift`).
class LaunchpadFolderCreationBackplate extends StatelessWidget {
  const LaunchpadFolderCreationBackplate({
    required this.active,
    required this.size,
    required this.animated,
    super.key,
  });

  final bool active;
  final double size;
  final bool animated;

  @override
  Widget build(BuildContext context) {
    final backplateSize = size * 1.10;
    return IgnorePointer(
      child: AnimatedScale(
        scale: active ? 1.0 : 0.15,
        duration: animated
            ? const Duration(milliseconds: 180)
            : Duration.zero,
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: active ? 1.0 : 0.0,
          duration: animated
              ? const Duration(milliseconds: 150)
              : Duration.zero,
          child: Container(
            width: backplateSize,
            height: backplateSize,
            decoration: ShapeDecoration(
              color: const Color(0xFFFFFFFF).withValues(alpha: 0.28),
              shape: ContinuousCorners(
                radius: backplateSize * 0.23,
                side: BorderSide(
                  color: const Color(0xFFFFFFFF).withValues(alpha: 0.56),
                  width: 1.1,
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
          ),
        ),
      ),
    );
  }
}

/// Classic macOS 15 Launchpad folder icon:
/// - Optically scaled to 88% of [size] so its visual mass harmonizes with
///   adjacent rounded-square app icons (1:1 `LaunchNext/CAGridView+Layout.swift`).
/// - Matte translucent frosted squircle (non-Liquid-Glass) with crisp 3x3 mini
///   icons matching `FolderPreviewLayout.swift`.
class LaunchpadFolderIcon extends StatelessWidget {
  const LaunchpadFolderIcon({
    required this.appIds,
    required this.services,
    required this.size,
    this.highlighted = false,
    super.key,
  });

  final List<String> appIds;
  final ShellServices services;
  final double size;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final plateSide = (size * 0.88).roundToDouble();
    final radius = plateSide * 0.235;
    final pad = (plateSide * 0.115).roundToDouble();
    final gap = (plateSide * 0.055).clamp(2.5, 5.5);
    final cell = ((plateSide - pad * 2 - gap * 2) / 3).floorToDouble();

    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: AnimatedScale(
          scale: highlighted ? 1.10 : 1.0,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: plateSide,
            height: plateSide,
            padding: EdgeInsets.all(pad),
            decoration: ShapeDecoration(
              color: const Color(0xFFFFFFFF).withValues(
                alpha: highlighted ? 0.36 : 0.24,
              ),
              shape: ContinuousCorners(
                radius: radius,
                side: BorderSide(
                  color: const Color(0xFFFFFFFF).withValues(
                    alpha: highlighted ? 0.68 : 0.36,
                  ),
                  width: highlighted ? 1.4 : 0.8,
                ),
              ),
              shadows: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x38000000),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                for (var r = 0; r < 3; r++) ...<Widget>[
                  if (r > 0) SizedBox(height: gap),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      for (var c = 0; c < 3; c++) ...<Widget>[
                        if (c > 0) SizedBox(width: gap),
                        SizedBox(
                          width: cell,
                          height: cell,
                          child: () {
                            final i = r * 3 + c;
                            if (i >= appIds.length) {
                              return const SizedBox.shrink();
                            }
                            return services.buildApplicationIcon(
                              context,
                              appIds[i],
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
        ),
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
    this.lockLayout = false,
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
  final bool lockLayout;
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
  static const int _cols = 6;
  static const int _rows = 3;
  static const int _perPage = _cols * _rows;

  late final AnimationController _presentCtrl;
  late final TextEditingController _nameCtrl = TextEditingController(
    text: widget.folder.folderName ?? '',
  );
  final FocusNode _nameFocus = FocusNode();
  final FocusNode _overlayFocus = FocusNode();
  final GlobalKey _overlayKey = GlobalKey();
  final GlobalKey _cardKey = GlobalKey();
  final PageController _folderPageCtrl = PageController();
  DateTime _lastWheelPage = DateTime.fromMillisecondsSinceEpoch(0);

  bool _editingName = false;
  bool _closing = false;
  int _folderPage = 0;
  int? _keyboardIndex;

  // Inner pointer drag state (supports live reorder + true continuous handoff).
  int? _draggingIndex;
  int? _hoverSlotIndex;
  Offset? _dragPointerGlobal;
  Offset? _dragStartGlobal;
  bool _handedOff = false;

  @override
  void initState() {
    super.initState();
    _presentCtrl = AnimationController(
      vsync: this,
      duration: widget.animationsEnabled
          ? const Duration(milliseconds: 240)
          : Duration.zero,
    );
    unawaited(_presentCtrl.forward());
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
      if (_editingName) {
        _nameFocus.requestFocus();
        _nameCtrl.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _nameCtrl.text.length,
        );
      } else {
        _overlayFocus.requestFocus();
      }
    });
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
    _presentCtrl.dispose();
    _nameCtrl.dispose();
    _nameFocus.dispose();
    _overlayFocus.dispose();
    _folderPageCtrl.dispose();
    super.dispose();
  }

  Future<void> _dismissAnimated() async {
    if (_closing) return;
    _closing = true;
    if (_editingName) _commitName();
    if (widget.animationsEnabled) {
      await _presentCtrl.reverse();
    }
    if (mounted) widget.onClose();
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
    if (_dragPointerGlobal == null &&
        start != null &&
        (localPos - start).distance < 7) {
      return;
    }
    final cardRect = _cardLocalRect();
    if (cardRect != null && !cardRect.inflate(6).contains(localPos)) {
      // Continuous handoff: close folder while outer Launchpad keeps dragging
      // the icon smoothly under the live cursor!
      final appId = widget.folder.folderAppIds[_draggingIndex!];
      _handedOff = true;
      setState(() {
        _draggingIndex = null;
        _hoverSlotIndex = null;
        _dragPointerGlobal = null;
      });
      KitHaptics.tick();
      widget.onBeginHandoffDrag(appId, localPos);
      return;
    }

    int? nextHover;
    if (cardRect != null) {
      final local = localPos - cardRect.topLeft;
      final pad = 34.0;
      final innerW = cardRect.width - pad * 2;
      final innerH = cardRect.height - pad * 2;
      if (innerW > 0 && innerH > 0) {
        final col = ((local.dx - pad) / (innerW / _cols))
            .floor()
            .clamp(0, _cols - 1)
            .toInt();
        final row = ((local.dy - pad) / (innerH / _rows))
            .floor()
            .clamp(0, _rows - 1)
            .toInt();
        final candidate = _folderPage * _perPage + row * _cols + col;
        if (candidate < totalApps) nextHover = candidate;
      }
    }
    setState(() {
      _dragPointerGlobal = localPos;
      _hoverSlotIndex = nextHover;
    });
  }

  void _onTilePointerUp(int sourceIndex) {
    final from = _draggingIndex;
    final to = _hoverSlotIndex;
    final wasDragging = _dragPointerGlobal != null;
    setState(() {
      _draggingIndex = null;
      _hoverSlotIndex = null;
      _dragPointerGlobal = null;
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
    final apps = widget.folder.folderAppIds;
    final pageCount = math.max(1, (apps.length + _perPage - 1) ~/ _perPage);
    if (_folderPage >= pageCount) _folderPage = pageCount - 1;
    final screen = MediaQuery.sizeOf(context);
    final cardWidth = (screen.width * 0.70)
        .clamp(
          math.min(540.0, screen.width * 0.90),
          math.min(1120.0, screen.width * 0.82),
        )
        .toDouble();
    final cardHeight = (screen.height * 0.62)
        .clamp(
          math.min(400.0, screen.height * 0.76),
          math.min(720.0, screen.height * 0.70),
        )
        .toDouble();

    final origin = widget.originRect;
    final targetCenter = Offset(screen.width / 2, screen.height / 2 + 18);
    final originDelta = origin == null
        ? Offset.zero
        : (origin.center - targetCenter);

    final previewApps = (_draggingIndex != null &&
            _hoverSlotIndex != null &&
            _dragPointerGlobal != null &&
            _draggingIndex != _hoverSlotIndex)
        ? () {
            final list = List<String>.of(apps);
            final moved = list.removeAt(_draggingIndex!);
            list.insert(_hoverSlotIndex!.clamp(0, list.length), moved);
            return list;
          }()
        : apps;

    final draggedAppId = (_draggingIndex != null &&
            _dragPointerGlobal != null &&
            _draggingIndex! < apps.length)
        ? apps[_draggingIndex!]
        : null;

    return Focus(
      key: _overlayKey,
      focusNode: _overlayFocus,
      onKeyEvent: (_, e) => _handleKey(e),
      child: AnimatedBuilder(
        animation: _presentCtrl,
        builder: (context, child) {
          final t = Curves.easeOutCubic.transform(_presentCtrl.value);
          final dx = originDelta.dx * (1 - t);
          final dy = originDelta.dy * (1 - t);
          final scale = ui.lerpDouble(0.24, 1.0, t)!;

          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (_editingName) {
                    _commitName();
                  } else {
                    unawaited(_dismissAnimated());
                  }
                },
                child: ColoredBox(
                  color: Color.fromARGB((0x38 * t).round(), 0, 0, 0),
                ),
              ),
              Center(
                child: Opacity(
                  opacity: t.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(dx, dy),
                    child: Transform.scale(scale: scale, child: child),
                  ),
                ),
              ),
              if (draggedAppId != null && _dragPointerGlobal != null)
                Positioned(
                  left: _dragPointerGlobal!.dx - widget.iconSize / 2,
                  top: _dragPointerGlobal!.dy - widget.iconSize / 2,
                  child: IgnorePointer(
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
            ],
          );
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _editingName ? _commitName : () {},
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _buildFolderTitle(context, cardWidth),
              const SizedBox(height: 22),
              ClipPath(
                clipper: ShapeBorderClipper(
                  shape: ContinuousCorners(radius: 38),
                ),
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                  child: Container(
                    key: _cardKey,
                    width: cardWidth,
                    height: cardHeight,
                    padding: const EdgeInsets.all(34),
                    decoration: ShapeDecoration(
                      color: const Color(0xFFFFFFFF).withValues(alpha: 0.17),
                      shape: ContinuousCorners(
                        radius: 38,
                        side: BorderSide(
                          color: const Color(0xFFFFFFFF).withValues(alpha: 0.28),
                          width: 0.85,
                        ),
                      ),
                      shadows: const <BoxShadow>[
                        BoxShadow(
                          color: Color(0x4D000000),
                          blurRadius: 42,
                          offset: Offset(0, 18),
                        ),
                      ],
                    ),
                    child: Listener(
                      onPointerSignal: (sig) {
                        if (sig is! PointerScrollEvent || pageCount <= 1) {
                          return;
                        }
                        final now = DateTime.now();
                        if (now.difference(_lastWheelPage).inMilliseconds <
                            180) {
                          return;
                        }
                        final raw =
                            sig.scrollDelta.dx.abs() > sig.scrollDelta.dy.abs()
                            ? sig.scrollDelta.dx
                            : sig.scrollDelta.dy;
                        if (raw.abs() < 4) return;
                        _lastWheelPage = now;
                        _goFolderPage(
                          _folderPage + (raw > 0 ? 1 : -1),
                          pageCount,
                        );
                      },
                      child: PageView.builder(
                        controller: _folderPageCtrl,
                        itemCount: pageCount,
                        onPageChanged: (p) => setState(() => _folderPage = p),
                        itemBuilder: (context, pIdx) {
                          final start = pIdx * _perPage;
                          final end = math.min(
                            start + _perPage,
                            previewApps.length,
                          );
                          final slice = previewApps.sublist(start, end);
                          return _buildInnerPageGrid(
                            context,
                            slice: slice,
                            pageOffset: start,
                            totalApps: apps.length,
                            draggedAppId: draggedAppId,
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              if (pageCount > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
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
                                  color: const Color(0xFFFFFFFF).withValues(
                                    alpha: i == _folderPage ? 0.96 : 0.42,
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
                width: 340,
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
                      ).copyWith(fontWeight: FontWeight.w300),
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildInnerPageGrid(
    BuildContext context, {
    required List<String> slice,
    required int pageOffset,
    required int totalApps,
    required String? draggedAppId,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cellW = constraints.maxWidth / _cols;
        final cellH = constraints.maxHeight / _rows;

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
                      ? const Duration(milliseconds: 200)
                      : Duration.zero,
                  curve: Curves.easeOutCubic,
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
                    onPointerCancel: (_) => setState(() {
                      _draggingIndex = null;
                      _hoverSlotIndex = null;
                      _dragPointerGlobal = null;
                      _dragStartGlobal = null;
                    }),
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
                                  radius: widget.iconSize * 0.28,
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
                                width: widget.iconSize,
                                height: widget.iconSize,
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
