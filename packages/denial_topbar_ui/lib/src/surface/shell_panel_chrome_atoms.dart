import 'dart:async';

import 'package:denial_design/kit_convex_glass.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show closeKitDialog;
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show CcTilePagePartition, KitModPanelScope;
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions, shellSurfaceRuntime;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../l10n.dart';
import '../panels/control_gallery.dart'
    show controlGalleryDialogKey, controlGalleryInlineStateKey;
import '../panels/nc_parts.dart' show NcLook, ncChipBorder, ncFloatFill;
import 'cc_layout_store.dart';

/// Floating Edit Controls footer pill (`cc.edit_footer`) matching the single-
/// pill resting state and expanded editing state (`Done`, `+ Add Controls`,
/// `Restore Default`, and reversible `Undo Restore`).
class ShellCcEditFooterAtom extends ConsumerWidget {
  const ShellCcEditFooterAtom({this.topGap = 0.0, super.key});

  final double topGap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cb = KitModPanelScope.of(context);
    final sid = cb.surfaceId ?? '';
    final out = cb.output?.name ?? '';
    final editing = sid.isNotEmpty && shellSurfaceRuntime.isEditing(out, sid);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final radius = style.pill(40);
    final zh = kitIsChinese(context);

    Widget pill(String label, VoidCallback onTap, {bool accentFill = false}) {
      final accent = style.accent(theme);
      final body = Padding(
        padding: EdgeInsets.symmetric(
          horizontal: editing ? 12 : 16,
          vertical: editing ? 6 : 7,
        ),
        child: Text(
          label,
          style: BarType.caption.copyWith(
            fontSize: editing ? 12 : 12.5,
            fontWeight: FontWeight.w600,
            color: accentFill ? style.onAccent(theme) : theme.colors.textPrimary,
          ),
        ),
      );
      return Pressable(
        onTap: onTap,
        scale: cb.floatingGlass ? 1.0 : Pressable.small,
        shape: BorderRadius.circular(radius),
        child: accentFill
            ? Container(
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(radius),
                ),
                child: body,
              )
            : cb.floatingGlass
            ? KitConvexGlassShell(
                radius: radius,
                tier: KitTier.popover,
                opticalSizeHint: 32.0,
                highContrastDarkGlass: true,
                child: body,
              )
            : Container(
                decoration: BoxDecoration(
                  color: theme.colors.textPrimary.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(radius),
                  border: style.controlLine(theme),
                ),
                child: body,
              ),
      );
    }

    Widget wrapGap(Widget child) => topGap > 0
        ? Padding(padding: EdgeInsets.only(top: topGap), child: child)
        : child;

    if (!editing) {
      return wrapGap(
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            pill(
              context.tr('Edit Controls'),
              () {
                if (sid.isEmpty) return;
                shellSurfaceRuntime.setEditing(out, sid, true);
              },
            ),
          ],
        ),
      );
    }

    return wrapGap(
      ValueListenableBuilder<int>(
      valueListenable: ccResetUndoRevision,
      builder: (ctx, _, _) {
        final cfg = resolveActiveCcLayoutConfig();
        final canUndo = canUndoCcReset(cfg.storageKey);
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            pill(
              '+ ${context.tr('Add Controls')}',
              () {
                if (sid.isNotEmpty) {
                  shellSurfaceRuntime.setLocalState(
                    out,
                    sid,
                    controlGalleryInlineStateKey,
                    true,
                  );
                  return;
                }
                unawaited(
                  shellActions.dispatch(
                    const ShellActionEnvelope(
                      id: 'dialog.open',
                      params: <String, Object?>{'kind': 'controlGallery'},
                    ),
                  ),
                );
              },
            ),
            pill(
              zh ? '还原默认' : 'Restore Default',
              () => ref
                  .read(barSettingsProvider.notifier)
                  .save((s) => resetActiveCcLayout(s, cfg)),
            ),
            if (canUndo)
              pill(
                zh ? '撤销还原' : 'Undo Restore',
                () => ref
                    .read(barSettingsProvider.notifier)
                    .save((s) => undoActiveCcReset(s, cfg)),
                accentFill: true,
              ),
            pill(
              kitTr(context, 'Done'),
              () {
                if (sid.isEmpty) return;
                ref.read(barSettingsProvider.notifier).save((s) {
                  final cur = readCcControls(s, cfg);
                  final pruned = CcTilePagePartition.removeEmptyPages(
                    cur,
                    maxItemsPerPage: cfg.pageCapacity,
                  );
                  return pruned.length == cur.length
                      ? s
                      : writeCcControls(s, cfg, pruned);
                });
                shellSurfaceRuntime.setEditing(out, sid, false);
                closeKitDialog(controlGalleryDialogKey);
              },
            ),
          ],
        );
      },
      ),
    );
  }
}

/// Notification Centre top header (`nc.header`) supporting frameless white-on-
/// wallpaper styling (`framed: false`) as well as framed panels.
class ShellNcHeaderAtom extends ConsumerWidget {
  const ShellNcHeaderAtom({this.framed = false, super.key});

  final bool framed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(desktopNotificationsProvider);
    final showDnd =
        ref.watch(barSettingsProvider).value?.ncShowDndToggle ?? true;
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = framed ? theme.colors.textPrimary : NcLook.onWallpaper;
    final shadows = framed ? null : NcLook.onWallpaperShadow;
    return Row(
      children: <Widget>[
        Text(
          context.tr('Notification Center'),
          style: BarType.title.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: ink,
            shadows: shadows,
          ),
        ),
        const Spacer(),
        if (showDnd)
          Padding(
            padding: EdgeInsets.only(right: state.history.isNotEmpty ? 6 : 0),
            child: Pressable(
              onTap: () => unawaited(
                shellActions.dispatch(
                  const ShellActionEnvelope(id: 'notifications.toggle_dnd'),
                ),
              ),
              shape: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: framed
                      ? theme.colors.textPrimary.withValues(alpha: 0.10)
                      : ncFloatFill(theme),
                  borderRadius: BorderRadius.circular(999),
                  border: ncChipBorder(context),
                ),
                child: Icon(
                  state.doNotDisturb ? KitIcons.bellSlash : KitIcons.bell,
                  size: 13,
                  color: state.doNotDisturb ? style.accent(theme) : ink,
                ),
              ),
            ),
          ),
        if (state.history.isNotEmpty)
          Pressable(
            onTap: () => unawaited(
              shellActions.dispatch(
                const ShellActionEnvelope(id: 'notifications.clear_all'),
              ),
            ),
            shape: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: framed
                    ? theme.colors.textPrimary.withValues(alpha: 0.10)
                    : ncFloatFill(theme),
                borderRadius: BorderRadius.circular(999),
                border: ncChipBorder(context),
              ),
              child: Text(
                kitTr(context, 'Clear All'),
                style: BarType.caption.copyWith(
                  fontSize: 11.5,
                  color: theme.colors.textPrimary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Notification Centre footer (`nc.footer`) with `"Edit Widgets"` / `"Done"`
/// + `"+ Widget"` pills and circular close dot, dispatching pure actions.
class ShellNcFooterAtom extends StatelessWidget {
  const ShellNcFooterAtom({this.framed = false, super.key});

  final bool framed;

  @override
  Widget build(BuildContext context) {
    final cb = KitModPanelScope.of(context);
    final sid = cb.surfaceId ?? '';
    final out = cb.output?.name ?? '';
    final editing = sid.isNotEmpty && shellSurfaceRuntime.isEditing(out, sid);
    final theme = context.shellTheme;
    final fill = framed
        ? theme.colors.textPrimary.withValues(alpha: 0.10)
        : ncFloatFill(theme);

    Widget chip(String label, VoidCallback onTap) => Pressable(
      onTap: onTap,
      scale: Pressable.small,
      shape: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(999),
          border: ncChipBorder(context),
        ),
        child: Text(
          label,
          style: BarType.caption.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: theme.colors.textPrimary,
          ),
        ),
      ),
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (editing) ...<Widget>[
          chip(
            context.tr('+ Widget'),
            () => unawaited(
              shellActions.dispatch(
                const ShellActionEnvelope(
                  id: 'dialog.open',
                  params: <String, Object?>{'kind': 'widgetGallery'},
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        chip(
          editing ? kitTr(context, 'Done') : context.tr('Edit Widgets'),
          () {
            if (sid.isEmpty) return;
            shellSurfaceRuntime.setEditing(out, sid, !editing);
          },
        ),
        const SizedBox(width: 8),
        Pressable(
          onTap: () => unawaited(
            shellActions.dispatch(
              const ShellActionEnvelope(id: 'surface.close'),
            ),
          ),
          scale: Pressable.small,
          shape: BorderRadius.circular(999),
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: fill,
              shape: BoxShape.circle,
              border: ncChipBorder(context),
            ),
            alignment: Alignment.center,
            child: BarGlyph(
              BarIcons.xmark,
              size: 11,
              color: theme.colors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
