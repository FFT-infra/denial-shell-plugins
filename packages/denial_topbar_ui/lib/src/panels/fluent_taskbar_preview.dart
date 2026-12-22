import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_layer.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const String kFluentTaskbarPreviewLayerKey = 'fluent_taskbar_preview';

/// Closes any currently visible Windows 11 taskbar hover preview overlay.
///
/// Safe to call from `State.dispose()` without touching a `WidgetRef`.
void closeFluentTaskbarPreview([WidgetRef? ref]) {
  forceCloseKitLayer(kFluentTaskbarPreviewLayerKey);
}

/// Opens a passthrough Windows 11 live hover window preview strip above
/// [anchorRect] for all open windows matching [appId].
void showFluentTaskbarPreview({
  required WidgetRef ref,
  required ShellServices services,
  required String appId,
  required Rect anchorRect,
  required ValueChanged<bool> onHoverChanged,
  int? monitorId,
}) {
  showKitLayer(
    ref: ref,
    keyName: kFluentTaskbarPreviewLayerKey,
    debugLabel: 'Windows Taskbar Preview ($appId)',
    monitorId: monitorId,
    passthrough: true,
    dismissOnOutsideTap: true,
    keyboardPolicy: ShellKeyboardPolicy.none,
    open: KitMotion.menuOpen,
    close: KitMotion.menuExit,
    near: anchorRect.center,
    builder: (context, close) => _FluentTaskbarPreviewStrip(
      services: services,
      appId: appId,
      screenAnchor: anchorRect,
      monitorId: monitorId,
      onHoverChanged: onHoverChanged,
      onClose: close,
    ),
  );
}

class _FluentTaskbarPreviewStrip extends ConsumerStatefulWidget {
  const _FluentTaskbarPreviewStrip({
    required this.services,
    required this.appId,
    required this.screenAnchor,
    required this.onHoverChanged,
    required this.onClose,
    this.monitorId,
  });

  final ShellServices services;
  final String appId;
  final Rect screenAnchor;
  final int? monitorId;
  final ValueChanged<bool> onHoverChanged;
  final VoidCallback onClose;

  @override
  ConsumerState<_FluentTaskbarPreviewStrip> createState() =>
      _FluentTaskbarPreviewStripState();
}

class _FluentTaskbarPreviewStripState
    extends ConsumerState<_FluentTaskbarPreviewStrip> {
  static const double _cardWidth = 204;
  static const double _cardHeight = 148;
  static const double _cardGap = 8;
  static const double _pad = 8;
  static const double _gapAboveTaskbar = 8;
  static const double _edgeMargin = 8;

  int? _hoveredWindowId;
  VoidCallback? _releaseEmphasis;
  bool _autoCloseScheduled = false;

  @override
  void dispose() {
    _clearEmphasis();
    // The strip can be replaced by `showKitLayer` before this state disposes;
    // release the hover bridge so the taskbar never believes the pointer is
    // still inside a preview that no longer exists.
    widget.onHoverChanged(false);
    super.dispose();
  }

  void _clearEmphasis() {
    final release = _releaseEmphasis;
    _releaseEmphasis = null;
    _hoveredWindowId = null;
    release?.call();
  }

  void _emphasize(int windowId, int monitorId) {
    if (_hoveredWindowId == windowId && _releaseEmphasis != null) return;
    _clearEmphasis();
    _hoveredWindowId = windowId;
    _releaseEmphasis = widget.services.emphasizeWindow(
      windowId,
      monitorId: monitorId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final shellState = ref.watch(shellControllerProvider);
    final appKey = widget.appId.trim().toLowerCase();
    final windows = <DenialWindow>[
      for (final w in shellState.openAppWindows)
        if (w.isUserApp && w.appId.trim().toLowerCase() == appKey) w,
    ];

    if (windows.isEmpty) {
      if (!_autoCloseScheduled) {
        _autoCloseScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onClose();
        });
      }
      return const SizedBox.shrink();
    }

    final scene = MediaQuery.sizeOf(context);
    final anchor = KitLayerSpace.rectIn(context, widget.screenAnchor);
    final activeId = shellState.foregroundWindow?.objectId;
    final resolvedMonitorId =
        widget.monitorId ??
        ref.read(displayLayoutProvider)?.mainOutput?.monitorId ??
        0;

    final maxPanelWidth = math.max(
      _cardWidth + _pad * 2,
      scene.width - _edgeMargin * 2,
    );
    final idealWidth =
        windows.length * _cardWidth +
        math.max(0, windows.length - 1) * _cardGap +
        _pad * 2;
    final panelWidth = math.min(idealWidth, maxPanelWidth);
    final panelHeight = _cardHeight + _pad * 2;

    final left = (anchor.center.dx - panelWidth / 2)
        .clamp(
          _edgeMargin,
          math.max(_edgeMargin, scene.width - panelWidth - _edgeMargin),
        )
        .toDouble();
    final top = (anchor.top - _gapAboveTaskbar - panelHeight)
        .clamp(
          _edgeMargin,
          math.max(_edgeMargin, scene.height - panelHeight - _edgeMargin),
        )
        .toDouble();
    final bridgeTop = top + panelHeight;
    final bridgeHeight = (anchor.top - bridgeTop).clamp(0.0, 20.0).toDouble();

    final anim = KitLayer.of(context).animation;
    final progress = CurvedAnimation(
      parent: anim,
      curve: const Cubic(0.1, 0.9, 0.2, 1.0),
    );

    // One input region covers the card strip and the 8px gap above the
    // taskbar, so moving the pointer from an app button into the preview never
    // trips the strip's exit handler and schedules a close mid-travel.
    // Wrap Positioned in a Stack because showKitLayer mounts its builder
    // directly inside the output viewport rather than a Stack.
    return Stack(
      children: <Widget>[
        Positioned(
          left: left,
          top: top,
          width: panelWidth,
          height: panelHeight + bridgeHeight,
          child: ShellInputRegion(
            debugLabel: 'Windows Taskbar preview strip',
            child: MouseRegion(
              onEnter: (_) => widget.onHoverChanged(true),
              onExit: (_) {
                _clearEmphasis();
                widget.onHoverChanged(false);
              },
              child: AnimatedBuilder(
                animation: progress,
                builder: (context, child) {
                  final t = progress.value;
                  return Transform.translate(
                    offset: Offset(0, (1.0 - t) * 12.0),
                    child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
                  );
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    KitCard(
                      radius: 8,
                      tier: KitTier.popover,
                      elevation: 0.9,
                      child: Padding(
                        padding: const EdgeInsets.all(_pad),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              for (var i = 0; i < windows.length; i++) ...<Widget>[
                                if (i > 0) const SizedBox(width: _cardGap),
                                _FluentWindowPreviewCard(
                                  window: windows[i],
                                  appId: widget.appId,
                                  services: widget.services,
                                  active: windows[i].objectId == activeId,
                                  hovered:
                                      _hoveredWindowId == windows[i].objectId,
                                  width: _cardWidth,
                                  height: _cardHeight,
                                  onHover: (entering) {
                                    if (entering) {
                                      setState(() {
                                        _emphasize(
                                          windows[i].objectId,
                                          resolvedMonitorId,
                                        );
                                      });
                                    } else if (_hoveredWindowId ==
                                        windows[i].objectId) {
                                      setState(_clearEmphasis);
                                    }
                                  },
                                  onActivate: () {
                                    _clearEmphasis();
                                    widget.services.activateWindow(
                                      windows[i].objectId,
                                    );
                                    widget.onClose();
                                  },
                                  onCloseWindow: () {
                                    if (_hoveredWindowId ==
                                        windows[i].objectId) {
                                      _clearEmphasis();
                                    }
                                    ref
                                        .read(denialBridgeProvider)
                                        .closeWindow(windows[i]);
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (bridgeHeight > 0)
                      SizedBox(
                        height: bridgeHeight,
                        child: const ColoredBox(color: Color(0x00000000)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FluentWindowPreviewCard extends StatefulWidget {
  const _FluentWindowPreviewCard({
    required this.window,
    required this.appId,
    required this.services,
    required this.active,
    required this.hovered,
    required this.width,
    required this.height,
    required this.onHover,
    required this.onActivate,
    required this.onCloseWindow,
  });

  final DenialWindow window;
  final String appId;
  final ShellServices services;
  final bool active;
  final bool hovered;
  final double width;
  final double height;
  final ValueChanged<bool> onHover;
  final VoidCallback onActivate;
  final VoidCallback onCloseWindow;

  @override
  State<_FluentWindowPreviewCard> createState() =>
      _FluentWindowPreviewCardState();
}

class _FluentWindowPreviewCardState extends State<_FluentWindowPreviewCard> {
  bool _closeHovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final accent = KitStyle.of(context).accent(theme);
    final title = widget.window.title.trim().isNotEmpty
        ? widget.window.title.trim()
        : widget.appId;

    return MouseRegion(
      onEnter: (_) => widget.onHover(true),
      onExit: (_) => widget.onHover(false),
      child: Pressable(
        onTap: widget.onActivate,
        scale: 0.985,
        wash: true,
        shape: BorderRadius.circular(8),
        semanticLabel: title,
        child: Container(
          width: widget.width,
          height: widget.height,
          padding: const EdgeInsets.fromLTRB(8, 6, 6, 8),
          decoration: BoxDecoration(
            color: widget.hovered
                ? ink.withValues(alpha: dark ? 0.11 : 0.07)
                : ink.withValues(alpha: dark ? 0.04 : 0.025),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: widget.active || widget.hovered
                  ? accent.withValues(alpha: widget.hovered ? 0.78 : 0.45)
                  : ink.withValues(alpha: dark ? 0.10 : 0.08),
              width: widget.hovered ? 1.2 : 0.8,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                height: 24,
                child: Row(
                  children: <Widget>[
                    SizedBox.square(
                      dimension: 14,
                      child: widget.services.buildApplicationIcon(
                        context,
                        widget.appId,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KitTypography.caption.copyWith(
                          fontSize: 11.5,
                          fontWeight: widget.active
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Semantics(
                      button: true,
                      label: 'Close $title',
                      child: MouseRegion(
                        onEnter: (_) => setState(() => _closeHovered = true),
                        onExit: (_) => setState(() => _closeHovered = false),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onCloseWindow,
                          child: Container(
                            width: 24,
                            height: 22,
                            decoration: BoxDecoration(
                              color: _closeHovered
                                  ? const Color(0xFFC42B1C)
                                  : const Color(0x00000000),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Center(
                              child: Icon(
                                KitIcons.xmark,
                                size: 11,
                                color: _closeHovered
                                    ? const Color(0xFFFFFFFF)
                                    : ink.withValues(alpha: 0.78),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: ColoredBox(
                    color: ink.withValues(alpha: dark ? 0.10 : 0.06),
                    child: widget.services.buildWindowPreview(
                      context,
                      widget.window.objectId,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
