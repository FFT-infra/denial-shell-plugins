import 'package:denial_design/kit_desktop_widgets.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:flutter/widgets.dart';

import '../panels/widgets.dart' show buildBarWidget;
import 'shell_desktop_widgets_store.dart';

Color? _parseNoteTint(Object? raw) {
  if (raw is int) return Color(raw);
  if (raw is String) {
    final s = raw.trim();
    if (s.startsWith('#') && (s.length == 7 || s.length == 9)) {
      final hex = s.substring(1);
      final parsed = int.tryParse(hex, radix: 16);
      if (parsed != null) {
        return Color(s.length == 7 ? (0xff000000 | parsed) : parsed);
      }
    }
  }
  return null;
}

/// Live-editable sticky note atom for `KitDesktopWidgetKind.note`.
class ShellDesktopNoteAtom extends StatelessWidget {
  const ShellDesktopNoteAtom({required this.options, super.key});

  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context) {
    final itemId = options['itemId']?.toString() ?? '';
    return ValueListenableBuilder<List<KitDesktopWidgetItem>>(
      valueListenable: userDesktopWidgets,
      builder: (context, items, _) {
        final item = items.where((w) => w.id == itemId).firstOrNull;
        final zh = kitIsChinese(context);
        final theme = context.shellTheme;
        final style = KitStyle.of(context);
        final accent = style.accent(theme);
        final liveOpts = item?.options ?? options;
        final tint = _parseNoteTint(liveOpts['noteColor']);
        final fontSize =
            ((liveOpts['noteFontSize'] as num?)?.toDouble() ?? 12.5).clamp(
              11.0,
              24.0,
            );
        final title = (item?.title ?? options['title']?.toString() ?? '').trim();
        final displayTitle = title.isNotEmpty
            ? title
            : (zh ? '便签' : 'Quick Note');
        final rawBody =
            item?.effectiveNoteText ?? options['noteText']?.toString() ?? '';
        final displayBody = rawBody.isNotEmpty
            ? rawBody
            : (zh
                  ? '桌面编辑模式已就绪。\n双击小组件或点击设置按钮可直接编辑内容、字体大小与色卡。'
                  : 'Desktop Edit Mode ready.\nDouble-click or tap Edit to customize text, font size, and tint.');
        final stripeColor = tint ?? accent;

        return Container(
          padding: EdgeInsets.all(style.chrome.macWidgetGrid ? 16 : 14),
          decoration: tint != null
              ? BoxDecoration(
                  color: tint.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(
                    style.corner(style.chrome.macWidgetGrid ? 28 : 18),
                  ),
                )
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 4,
                    height: 14,
                    decoration: BoxDecoration(
                      color: stripeColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Icon(KitIcons.clipboard, size: 13.5, color: stripeColor),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.title.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: theme.colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                displayBody,
                maxLines: 12,
                overflow: TextOverflow.ellipsis,
                style: KitTypography.caption.copyWith(
                  fontSize: fontSize,
                  height: 1.4,
                  color: theme.colors.textSecondary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Renders any [KitWidgetRegistry] built-in or plugin custom widget on the
/// desktop canvas, keeping options synchronized with [userDesktopWidgets].
class ShellDesktopRegistryWidgetAtom extends StatelessWidget {
  const ShellDesktopRegistryWidgetAtom({
    required this.services,
    required this.options,
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  KitWidgetSize _resolveSize(KitWidgetSpec? spec, String preset) {
    final supported = spec?.supportedSizes ?? KitWidgetSize.values;
    final want = switch (preset.toUpperCase()) {
      'S' => KitWidgetSize.small,
      'L' => KitWidgetSize.large,
      _ => KitWidgetSize.medium,
    };
    if (supported.contains(want)) return want;
    if (want == KitWidgetSize.small) return supported.first;
    if (want == KitWidgetSize.large) return supported.last;
    return spec?.defaultSize ?? supported.first;
  }

  @override
  Widget build(BuildContext context) {
    final itemId = options['itemId']?.toString() ?? '';
    final fallbackWidgetId = options['widgetId']?.toString() ?? 'clock';
    final fallbackPreset = options['sizePreset']?.toString() ?? 'M';

    return ValueListenableBuilder<List<KitDesktopWidgetItem>>(
      valueListenable: userDesktopWidgets,
      builder: (context, items, _) {
        final item = items.where((w) => w.id == itemId).firstOrNull;
        final widgetId = (item?.widgetId.isNotEmpty ?? false)
            ? item!.widgetId
            : fallbackWidgetId;
        final sizePreset = item?.normalizedSizePreset ?? fallbackPreset;
        final spec = kitWidgetRegistry.byId(widgetId);
        final kitSize = _resolveSize(spec, sizePreset);
        final liveOpts = item?.options ??
            (options['options'] is Map
                ? Map<String, Object?>.from(options['options'] as Map)
                : const <String, Object?>{});
        final style = KitStyle.of(context);

        return LayoutBuilder(
          builder: (context, constraints) {
            final maxW = constraints.hasBoundedWidth && constraints.maxWidth > 0
                ? constraints.maxWidth
                : (kitSize.w == 1 ? 184.0 : 332.0);
            final maxH =
                constraints.hasBoundedHeight && constraints.maxHeight > 0
                ? constraints.maxHeight
                : (kitSize.h == 1 ? 178.0 : 324.0);
            final cell = kitSize.w == 1 ? maxW : (maxW - 12) * 0.5;
            return SizedBox(
              width: maxW,
              height: maxH,
              child: buildBarWidget(
                widgetId,
                services,
                cell,
                size: kitSize,
                widgetStyle: style.widgetStyle,
                options: liveOpts,
                onOptionsChanged: itemId.isEmpty
                    ? null
                    : (next) => updateUserDesktopWidget(
                        itemId,
                        (cur) => cur.copyWith(options: next),
                      ),
              ),
            );
          },
        );
      },
    );
  }
}
