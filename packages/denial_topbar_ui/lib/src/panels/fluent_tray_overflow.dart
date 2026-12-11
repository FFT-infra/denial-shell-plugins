/// Authentic Windows 11 23H2/24H2 floating system tray overflow grid flyout
/// anchored directly above the taskbar `^` chevron.
library;

import 'dart:math' as math;

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const String kFluentTrayOverflowPanelId = 'windows.tray_overflow';

/// Toggles the Windows 11 floating tray overflow icon grid above [anchorKey].
void toggleFluentTrayOverflow({
  required WidgetRef ref,
  required ShellServices services,
  required GlobalKey anchorKey,
  int? monitorId,
}) {
  if (kitOpenPanel.value == kFluentTrayOverflowPanelId) {
    closeKitPanel();
    return;
  }
  final anchor = kitSceneRect(anchorKey);
  if (anchor == null || anchor.isEmpty) return;

  showKitLayer(
    ref: ref,
    keyName: kitPanelKey,
    panelId: kFluentTrayOverflowPanelId,
    monitorId: monitorId,
    debugLabel: 'Windows Tray Overflow',
    dismissOnOutsideTap: true,
    open: KitMotion.menuOpen,
    close: KitMotion.menuExit,
    near: anchor.center,
    builder: (context, close) => _FluentTrayOverflowFlyout(
      services: services,
      screenAnchor: anchor,
    ),
  );
}

class _FluentTrayOverflowFlyout extends ConsumerWidget {
  const _FluentTrayOverflowFlyout({
    required this.services,
    required this.screenAnchor,
  });

  final ShellServices services;
  final Rect screenAnchor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final zh = kitIsChinese(context);
    final trayIds = ref.watch(services.trayItemIds);
    final scene = MediaQuery.sizeOf(context);
    final anchor = KitLayerSpace.rectIn(context, screenAnchor);
    final anim = KitLayer.of(context).animation;

    final cols = trayIds.length <= 3 ? math.max(1, trayIds.length) : 4;
    const cell = 40.0;
    const gap = 4.0;
    const pad = 8.0;
    final rows = trayIds.isEmpty ? 1 : ((trayIds.length + cols - 1) ~/ cols);
    final panelWidth = trayIds.isEmpty
        ? 168.0
        : (cols * cell + math.max(0, cols - 1) * gap + pad * 2);
    final panelHeight = trayIds.isEmpty
        ? 56.0
        : (rows * cell + math.max(0, rows - 1) * gap + pad * 2);

    final left = (anchor.center.dx - panelWidth / 2)
        .clamp(8.0, math.max(8.0, scene.width - panelWidth - 8.0))
        .toDouble();
    final top = (anchor.top - 10.0 - panelHeight)
        .clamp(8.0, math.max(8.0, scene.height - panelHeight - 8.0))
        .toDouble();

    final progress = CurvedAnimation(
      parent: anim,
      curve: const Cubic(0.1, 0.9, 0.2, 1.0),
    );

    return Stack(
      children: <Widget>[
        Positioned(
          left: left,
          top: top,
          width: panelWidth,
          child: AnimatedBuilder(
            animation: progress,
            builder: (context, child) {
              final t = progress.value;
              return Transform.translate(
                offset: Offset(0, (1.0 - t) * 14.0),
                child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
              );
            },
            child: KitCard(
              radius: 8,
              tier: KitTier.popover,
              elevation: 0.9,
              child: Padding(
                padding: const EdgeInsets.all(pad),
                child: trayIds.isEmpty
                    ? Center(
                        child: Text(
                          zh ? '暂无隐藏图标' : 'No hidden icons',
                          style: KitTypography.caption.copyWith(
                            fontSize: 12,
                            color: theme.colors.textSecondary,
                          ),
                        ),
                      )
                    : Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: <Widget>[
                          for (final id in trayIds)
                            _FluentTrayCell(
                              services: services,
                              itemId: id,
                              dark: dark,
                              ink: ink,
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

class _FluentTrayCell extends StatefulWidget {
  const _FluentTrayCell({
    required this.services,
    required this.itemId,
    required this.dark,
    required this.ink,
  });

  final ShellServices services;
  final String itemId;
  final bool dark;
  final Color ink;

  @override
  State<_FluentTrayCell> createState() => _FluentTrayCellState();
}

class _FluentTrayCellState extends State<_FluentTrayCell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: _hovered
              ? (widget.dark
                    ? const Color(0xFFFFFFFF).withValues(alpha: 0.09)
                    : const Color(0xFF000000).withValues(alpha: 0.06))
              : null,
          borderRadius: BorderRadius.circular(5),
        ),
        alignment: Alignment.center,
        child: widget.services.buildSystemTray(
          context,
          horizontal: true,
          foregroundColor: widget.ink,
          itemIds: <String>[widget.itemId],
        ),
      ),
    );
  }
}
