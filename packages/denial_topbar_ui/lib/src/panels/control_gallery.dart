import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/kit_layer.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/tile_pack.dart' show TileSize;
import 'package:denial_module_engine/kit_module_runtime.dart'
    show CcTilePagePartition;
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDragPoint,
        kitModules,
        shellCrossSurfaceDragBus,
        shellSurfaceRuntime;
import 'package:denial_module_engine/kit_tiles.dart';
import 'package:flutter/gestures.dart'
    show
        LongPressGestureRecognizer,
        PanGestureRecognizer,
        PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_icons.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import 'package:denial_design/kit_typography.dart';
import '../l10n.dart';
import 'package:denial_design/mac_kit.dart';
import '../surface/cc_layout_store.dart';
import 'widgets.dart' show barIconForName;

const String controlGalleryDialogKey = 'denial_topbar.control_gallery';
const String controlGalleryInlineStateKey = 'controlGalleryOpen';

/// Renders the two-column macOS Tahoe Control Centre gallery inline inside
/// `DeclarativePanelHost`'s own popup `Stack` so sibling Control Centre tiles
/// remain 100% interactive (drag-to-reorder, resize, remove, and cross-surface
/// drop) without a second `ShellPopupHost` layer inserting an opaque barrier
/// between the gallery and the tiles.
class ControlGalleryInlineOverlay extends ConsumerWidget {
  const ControlGalleryInlineOverlay({
    required this.outputName,
    required this.surfaceId,
    required this.panelWidth,
    required this.panelSidePad,
    required this.topBarExtent,
    required this.panelOnLeft,
    required this.onCreateCustom,
    required this.onEditCustom,
    super.key,
  });

  final String outputName;
  final String surfaceId;
  final double panelWidth;
  final double panelSidePad;
  final double topBarExtent;
  final bool panelOnLeft;
  final VoidCallback onCreateCustom;
  final ValueChanged<String> onEditCustom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scene = MediaQuery.sizeOf(context);
    final sideReserve = panelWidth + panelSidePad + 20.0;
    final sideBySide = scene.width >= sideReserve + 460.0;
    final width = sideBySide
        ? math.min(680.0, math.max(460.0, scene.width - sideReserve - 36.0))
        : math.min(640.0, math.max(400.0, scene.width - 48.0));
    final topPad = math.max(44.0, topBarExtent + 16.0);
    final insetPadding = sideBySide
        ? (panelOnLeft
              ? EdgeInsets.fromLTRB(sideReserve, topPad, 24.0, 32.0)
              : EdgeInsets.fromLTRB(24.0, topPad, sideReserve, 32.0))
        : EdgeInsets.fromLTRB(16.0, topPad, 16.0, 32.0);
    final alignment = sideBySide
        ? (panelOnLeft
              ? const Alignment(0.32, 0.0)
              : const Alignment(-0.32, 0.0))
        : Alignment.center;
    final notifier = ref.read(barSettingsProvider.notifier);

    void closeInline() {
      shellSurfaceRuntime.setLocalState(
        outputName,
        surfaceId,
        controlGalleryInlineStateKey,
        false,
      );
    }

    return KitWindow(
      width: width,
      alignment: alignment,
      insetPadding: insetPadding,
      passthrough: false,
      debugLabel: 'Control gallery inline',
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: math.min(640.0, math.max(240.0, scene.height - topPad - 40.0)),
        ),
        child: ControlGallery(
          onAdd: (id) {
            final cfg = resolveActiveCcLayoutConfig();
            notifier.save((s) {
              final cur = readCcControls(s, cfg);
              if (cur.contains(id)) return s;
              return writeCcControls(s, cfg, <String>[...cur, id]);
            });
          },
          onRemove: (id) {
            final cfg = resolveActiveCcLayoutConfig();
            notifier.save((s) => removeCcTile(s, cfg, id));
          },
          onResize: (id, size) {
            final cfg = resolveActiveCcLayoutConfig();
            notifier.save(
              (s) => writeCcTileSize(s, cfg, id, TileSize(size.w, size.h)),
            );
          },
          onCreateCustom: () {
            closeInline();
            onCreateCustom();
          },
          onEditCustom: (id) {
            closeInline();
            onEditCustom(id);
          },
          onDeleteCustom: (id) {
            kitModules.remove(id);
            final cfg = resolveActiveCcLayoutConfig();
            notifier.save((s) => removeCcTile(s, cfg, id));
          },
          onClose: closeInline,
          onDone: () {
            final cfg = resolveActiveCcLayoutConfig();
            notifier.save((s) {
              final cur = readCcControls(s, cfg);
              final pruned = CcTilePagePartition.removeEmptyPages(
                cur,
                maxItemsPerPage: cfg.pageCapacity,
              );
              return pruned.length == cur.length
                  ? s
                  : writeCcControls(s, cfg, pruned);
            });
            closeInline();
            shellSurfaceRuntime.clearAllEditing();
          },
        ),
      ),
    );
  }
}

/// Opens the macOS Tahoe two-column Control Centre gallery side-by-side so
/// Control Centre remains open in Edit Mode on the right while adding,
/// removing, or resizing controls live.
void showControlGalleryDialog({
  required WidgetRef ref,
  required ValueChanged<String> onAdd,
  required ValueChanged<String> onRemove,
  required void Function(String id, KitTileSize size) onResize,
  required VoidCallback onCreateCustom,
  required ValueChanged<String> onEditCustom,
  required ValueChanged<String> onDeleteCustom,
  VoidCallback? onDone,
}) {
  final sceneW = MediaQuery.maybeSizeOf(ref.context)?.width ?? 1280.0;
  final sideBySide = sceneW >= 960;
  final width = sideBySide
      ? math.min(680.0, math.max(460.0, sceneW - 404))
      : math.min(640.0, math.max(400.0, sceneW - 48));
  showKitDialog(
    ref: ref,
    width: width,
    keyName: controlGalleryDialogKey,
    debugLabel: 'Control gallery',
    dismissOnOutsideTap: false,
    closeOpenPanel: false,
    passthrough: true,
    captureKeyboardWhenActive: false,
    alignment: sideBySide ? const Alignment(-0.32, 0.0) : Alignment.center,
    insetPadding: sideBySide
        ? const EdgeInsets.fromLTRB(24, 44, 368, 32)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
    builder: (context, close) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: math.min(640.0, MediaQuery.sizeOf(context).height - 84),
      ),
      child: ControlGallery(
        onAdd: onAdd,
        onRemove: onRemove,
        onResize: onResize,
        onCreateCustom: onCreateCustom,
        onEditCustom: onEditCustom,
        onDeleteCustom: onDeleteCustom,
        onClose: close,
        onDone: onDone == null
            ? close
            : () {
                close();
                onDone();
              },
      ),
    ),
  );
}

/// Two-column macOS Tahoe Control Centre gallery with category sidebar,
/// visual tile previews, live size switching, and one-click Add/Remove.
class ControlGallery extends ConsumerStatefulWidget {
  const ControlGallery({
    required this.onAdd,
    required this.onRemove,
    required this.onResize,
    required this.onCreateCustom,
    required this.onEditCustom,
    required this.onDeleteCustom,
    this.onClose,
    this.onDone,
    super.key,
  });

  final ValueChanged<String> onAdd;
  final ValueChanged<String> onRemove;
  final void Function(String id, KitTileSize size) onResize;
  final VoidCallback onCreateCustom;
  final ValueChanged<String> onEditCustom;
  final ValueChanged<String> onDeleteCustom;
  final VoidCallback? onClose;
  final VoidCallback? onDone;

  @override
  ConsumerState<ControlGallery> createState() => _ControlGalleryState();
}

class _ControlGalleryState extends ConsumerState<ControlGallery> {
  KitTileCategory? _category;
  final Map<String, KitTileSize> _pickedSize = <String, KitTileSize>{};
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    kitTileRegistry.addListener(_changed);
    _searchCtrl.addListener(() {
      final next = _searchCtrl.text.trim().toLowerCase();
      if (next != _query && mounted) setState(() => _query = next);
    });
  }

  @override
  void dispose() {
    kitTileRegistry.removeListener(_changed);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  static (Color colour, IconData icon) _categoryBadge(KitTileCategory? cat) =>
      switch (cat) {
        null => (const Color(0xff0a84ff), BarIcons.squareGrid),
        KitTileCategory.connectivity => (const Color(0xff0a84ff), BarIcons.wifi),
        KitTileCategory.system => (
          const Color(0xff5e5ce6),
          BarIcons.sliderHorizontal3,
        ),
        KitTileCategory.media => (const Color(0xffff2d55), BarIcons.playFill),
        KitTileCategory.utilities => (const Color(0xff30d158), BarIcons.timer),
        KitTileCategory.power => (const Color(0xffff9f0a), BarIcons.boltFill),
        KitTileCategory.custom => (
          const Color(0xffbf5af2),
          BarIcons.paintbrushFill,
        ),
      };

  static Color _tileAccent(String id, Color fallback) => switch (id) {
    'wifi' || 'bluetooth' || 'airdrop' || 'stageManager' || 'rotateLock' || 'clipboard' => macBlue,
    'focus' => macPurple,
    'recording' => macRed,
    'night' || 'caffeine' || 'power' || 'battery' || 'powermode' || 'kbdBacklight' => macOrange,
    _ => fallback,
  };

  Widget _buildSidebar(
    BuildContext context, {
    required ShellThemeData theme,
    required KitStyle style,
    required Color accent,
    required Color ink,
    required List<KitTileSpec> specs,
  }) {
    Widget sidebarRow(KitTileCategory? cat, String label, {int? count}) {
      final selected = _category == cat;
      final (badgeColour, icon) = _categoryBadge(cat);
      return Pressable(
        onTap: () => setState(() => _category = cat),
        scale: Pressable.large,
        wash: true,
        shape: BorderRadius.circular(style.corner(8)),
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(style.corner(8)),
            color: selected
                ? accent.withValues(alpha: 0.16)
                : const Color(0x00000000),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: badgeColour,
                  borderRadius: BorderRadius.circular(style.corner(6)),
                ),
                child: BarGlyph(icon, size: 11, color: const Color(0xffffffff)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.caption.copyWith(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? accent : ink,
                  ),
                ),
              ),
              if (count != null && count > 0)
                Text(
                  '$count',
                  style: BarType.caption.copyWith(
                    fontSize: 10.5,
                    color: theme.colors.textTertiary,
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Container(
      width: 174,
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.035),
        border: Border(right: BorderSide(color: theme.colors.hairline)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          KitTextField(
            controller: _searchCtrl,
            height: 30,
            leading: BarGlyph(
              BarIcons.search,
              size: 12,
              color: theme.colors.textTertiary,
            ),
            hintText: context.tr('Search controls…'),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  sidebarRow(
                    null,
                    context.tr('All Controls'),
                    count: specs.length,
                  ),
                  const SizedBox(height: 3),
                  for (final cat in KitTileCategory.values) ...<Widget>[
                    sidebarRow(
                      cat,
                      context.tr(cat.label),
                      count: specs.where((s) => s.category == cat).length,
                    ),
                    const SizedBox(height: 3),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          _galleryPillButton(
            style: style,
            theme: theme,
            accent: accent,
            ink: ink,
            label: context.tr('+ Custom Tile'),
            primary: false,
            onTap: widget.onCreateCustom,
          ),
        ],
      ),
    );
  }

  Widget _galleryPillButton({
    required KitStyle style,
    required ShellThemeData theme,
    required Color accent,
    required Color ink,
    required String label,
    required bool primary,
    required VoidCallback onTap,
  }) => Pressable(
    onTap: onTap,
    scale: Pressable.small,
    wash: true,
    shape: BorderRadius.circular(style.pill(26)),
    child: Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(style.pill(26)),
        color: primary ? accent : ink.withValues(alpha: 0.08),
      ),
      child: Text(
        label,
        style: BarType.caption.copyWith(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: primary ? style.onAccent(theme) : ink,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final ccCfg = resolveActiveCcLayoutConfig();
    final activeIds = readCcControls(settings, ccCfg).toSet();
    final storedSizes = readCcTileSizes(settings, ccCfg);
    final specs = kitTileRegistry.all;

    final filtered = <KitTileSpec>[
      for (final spec in specs)
        if ((_category == null || spec.category == _category) &&
            (_query.isEmpty ||
                spec.title.toLowerCase().contains(_query) ||
                context.tr(spec.title).toLowerCase().contains(_query) ||
                spec.description.toLowerCase().contains(_query) ||
                context.tr(spec.description).toLowerCase().contains(_query)))
          spec,
    ];

    final headerTitle = _category == null
        ? context.tr('All Controls')
        : context.tr(_category!.label);

    final rightPane = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          KitWindowHandle(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 10),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      headerTitle,
                      style: BarType.title.copyWith(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                  ),
                  if (widget.onClose != null)
                    Pressable(
                      onTap: widget.onClose,
                      scale: Pressable.small,
                      wash: true,
                      shape: style.disc(26),
                      child: Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: ink.withValues(alpha: 0.08),
                          borderRadius: style.disc(26),
                        ),
                        child: BarGlyph(BarIcons.xmark, size: 11, color: ink),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      context.tr('No matching controls.'),
                      style: BarType.caption.copyWith(
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 420 ? 2 : 1;
                        const spacing = 10.0;
                        final cardW =
                            (constraints.maxWidth - (cols - 1) * spacing) /
                            cols;
                        return Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          children: <Widget>[
                            for (final spec in filtered)
                              Builder(
                                builder: (cardCtx) {
                                  final saved = storedSizes['cc.${spec.id}'];
                                  final resolvedSize = saved != null
                                      ? spec.clampSize(saved.w, saved.h)
                                      : (_pickedSize[spec.id] ??
                                            spec.defaultSize);
                                  final tileLabel = spec.isCustom
                                      ? spec.title
                                      : cardCtx.tr(spec.title);
                                  return SizedBox(
                                    width: cardW,
                                    child: _ControlGalleryDragSource(
                                      spec: spec,
                                      label: tileLabel,
                                      size: resolvedSize,
                                      child: _ControlGalleryCard(
                                        spec: spec,
                                        added: activeIds.contains(spec.id),
                                        accent: _tileAccent(spec.id, accent),
                                        currentSize: resolvedSize,
                                        onPickSize: (sz) {
                                          setState(
                                            () => _pickedSize[spec.id] = sz,
                                          );
                                          widget.onResize(spec.id, sz);
                                        },
                                        onToggleAdd: () {
                                          if (activeIds.contains(spec.id)) {
                                            widget.onRemove(spec.id);
                                          } else {
                                            final chosen =
                                                _pickedSize[spec.id] ??
                                                spec.defaultSize;
                                            widget.onResize(spec.id, chosen);
                                            widget.onAdd(spec.id);
                                          }
                                        },
                                        onEditCustom: spec.isCustom
                                            ? () => widget.onEditCustom(spec.id)
                                            : null,
                                        onDeleteCustom: spec.isCustom
                                            ? () =>
                                                  widget.onDeleteCustom(spec.id)
                                            : null,
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        );
                      },
                    ),
                  ),
          ),
          Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: theme.colors.hairline)),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    context.tr(
                      'Add, remove or resize controls with live preview…',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.caption.copyWith(
                      fontSize: 11.5,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                if (widget.onDone != null || widget.onClose != null)
                  _galleryPillButton(
                    style: style,
                    theme: theme,
                    accent: accent,
                    ink: ink,
                    label: context.tr('Done'),
                    primary: true,
                    onTap: (widget.onDone ?? widget.onClose)!,
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildSidebar(
          context,
          theme: theme,
          style: style,
          accent: accent,
          ink: ink,
          specs: specs,
        ),
        rightPane,
      ],
    );
  }
}

class _ControlGalleryCard extends StatelessWidget {
  const _ControlGalleryCard({
    required this.spec,
    required this.added,
    required this.accent,
    required this.currentSize,
    required this.onPickSize,
    required this.onToggleAdd,
    this.onEditCustom,
    this.onDeleteCustom,
  });

  final KitTileSpec spec;
  final bool added;
  final Color accent;
  final KitTileSize currentSize;
  final ValueChanged<KitTileSize> onPickSize;
  final VoidCallback onToggleAdd;
  final VoidCallback? onEditCustom;
  final VoidCallback? onDeleteCustom;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final icon = barIconForName(spec.iconName, fallback: BarIcons.squareGrid);
    final label = spec.isCustom ? spec.title : context.tr(spec.title);
    final sizes = spec.supportedSizes.where((s) => s.w <= 2 || s == currentSize);

    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.055),
        borderRadius: BorderRadius.circular(style.corner(14)),
        border: Border.all(
          color: added
              ? accent.withValues(alpha: 0.45)
              : theme.colors.hairline,
          width: added ? 1.0 : 0.7,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _TileVisualPreview(
            spec: spec,
            label: label,
            icon: icon,
            size: currentSize,
            accent: accent,
          ),
          const SizedBox(height: 9),
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.title.copyWith(fontSize: 12.5, color: ink),
                    ),
                    if (spec.description.isNotEmpty)
                      Text(
                        spec.isCustom
                            ? spec.description
                            : context.tr(spec.description),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          fontSize: 10.5,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (onEditCustom != null)
                Pressable(
                  onTap: onEditCustom,
                  scale: Pressable.small,
                  wash: true,
                  shape: BorderRadius.circular(7),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: BarGlyph(
                      BarIcons.gear,
                      size: 12,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
              if (onDeleteCustom != null)
                Pressable(
                  onTap: onDeleteCustom,
                  scale: Pressable.small,
                  wash: true,
                  shape: BorderRadius.circular(7),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: BarGlyph(
                      BarIcons.trash,
                      size: 12,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              if (spec.supportedSizes.length > 1)
                for (final sz in sizes) ...<Widget>[
                  Pressable(
                    onTap: () => onPickSize(sz),
                    scale: Pressable.small,
                    wash: true,
                    shape: BorderRadius.circular(style.corner(6)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: currentSize == sz
                            ? accent.withValues(alpha: 0.18)
                            : ink.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(style.corner(6)),
                      ),
                      child: Text(
                        sz.gridLabel,
                        style: BarType.caption.copyWith(
                          fontSize: 10,
                          fontWeight: currentSize == sz
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: currentSize == sz
                              ? accent
                              : theme.colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
              const Spacer(),
              Pressable(
                onTap: onToggleAdd,
                scale: Pressable.small,
                wash: true,
                shape: BorderRadius.circular(style.pill(22)),
                child: Container(
                  height: 22,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: added ? const Color(0x22ff453a) : accent,
                    borderRadius: BorderRadius.circular(style.pill(22)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (added) ...<Widget>[
                        const BarGlyph(
                          BarIcons.checkmark,
                          size: 10,
                          color: Color(0xffff453a),
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        context.tr(added ? 'Remove' : 'Add'),
                        style: BarType.caption.copyWith(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: added
                              ? const Color(0xffff453a)
                              : style.onAccent(theme),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TileVisualPreview extends StatelessWidget {
  const _TileVisualPreview({
    required this.spec,
    required this.label,
    required this.icon,
    required this.size,
    required this.accent,
  });

  final KitTileSpec spec;
  final String label;
  final IconData icon;
  final KitTileSize size;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final plateColor = ink.withValues(alpha: 0.08);
    if (size == KitTileSize.s4x1) {
      return Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: plateColor,
          borderRadius: BorderRadius.circular(style.corner(14)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  label,
                  style: BarType.caption.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
                const Spacer(),
                BarGlyph(
                  BarIcons.chevronRight,
                  size: 9,
                  color: theme.colors.textTertiary,
                ),
              ],
            ),
            Row(
              children: <Widget>[
                BarGlyph(icon, size: 11, color: theme.colors.textSecondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: ink.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: 0.62,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xffffffff),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (size == KitTileSize.s2x2) {
      return Container(
        height: 52,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: plateColor,
          borderRadius: BorderRadius.circular(style.corner(16)),
        ),
        child: Row(
          children: <Widget>[
            MacDisc(icon: icon, on: true, size: 28, colour: accent),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: BarType.caption.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: ink,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (size == KitTileSize.s1x1) {
      return SizedBox(
        height: 44,
        child: Center(
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: plateColor,
              borderRadius: style.disc(42),
            ),
            child: BarGlyph(icon, size: 17, color: ink),
          ),
        ),
      );
    }

    // 2×1 capsule preview
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: plateColor,
        borderRadius: BorderRadius.circular(style.pill(44)),
      ),
      child: Row(
        children: <Widget>[
          MacDisc(icon: icon, on: true, size: 28, colour: accent),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.caption.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
                Text(
                  context.tr('On'),
                  style: BarType.caption.copyWith(
                    fontSize: 9.5,
                    color: theme.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Wraps a [ControlGallery] tile card so mouse/trackpad drag (or touch
/// long-press drag) places the control directly into a Control Centre slot.
class _ControlGalleryDragSource extends StatefulWidget {
  const _ControlGalleryDragSource({
    required this.spec,
    required this.label,
    required this.size,
    required this.child,
  });

  final KitTileSpec spec;
  final String label;
  final KitTileSize size;
  final Widget child;

  @override
  State<_ControlGalleryDragSource> createState() =>
      _ControlGalleryDragSourceState();
}

class _ControlGalleryDragSourceState extends State<_ControlGalleryDragSource> {
  Offset? _downGlobal;
  Offset? _grabOffset;
  Size? _tileSize;
  bool _started = false;

  void _captureDown(Offset globalPosition) {
    _downGlobal = globalPosition;
    _started = false;
    final ro = context.findRenderObject();
    if (ro is RenderBox && ro.hasSize) {
      final tl = ro.localToGlobal(Offset.zero);
      _tileSize = ro.size;
      _grabOffset = globalPosition - tl;
    } else {
      _tileSize = null;
      _grabOffset = null;
    }
  }

  void _begin(Offset globalPosition, {Offset? origin}) {
    _started = true;
    final o = origin ?? _downGlobal ?? globalPosition;
    shellCrossSurfaceDragBus.beginDrag(
      ShellDragPayload(
        kind: ShellDragPayloadKind.ccTile,
        id: widget.spec.id,
        sourceSurfaceId: 'control_gallery',
        label: widget.label,
        iconName: widget.spec.iconName,
        extra: <String, Object?>{
          'w': widget.size.w,
          'h': widget.size.h,
          if (_grabOffset != null) 'grabOffsetDx': _grabOffset!.dx,
          if (_grabOffset != null) 'grabOffsetDy': _grabOffset!.dy,
          if (_tileSize != null) 'sourceWidth': _tileSize!.width,
          if (_tileSize != null) 'sourceHeight': _tileSize!.height,
        },
      ),
      ShellDragPoint(globalPosition.dx, globalPosition.dy),
      origin: ShellDragPoint(o.dx, o.dy),
    );
  }

  void _updatePan(Offset globalPosition) {
    final down = _downGlobal ?? globalPosition;
    if (!_started) {
      if ((globalPosition - down).distance < 5.0) return;
      _begin(globalPosition, origin: down);
      return;
    }
    shellCrossSurfaceDragBus.updatePointer(
      ShellDragPoint(globalPosition.dx, globalPosition.dy),
    );
  }

  void _endPan() {
    final wasStarted = _started;
    _downGlobal = null;
    _started = false;
    if (wasStarted) {
      shellCrossSurfaceDragBus.endDrag(commit: true);
    }
  }

  void _cancelPan() {
    final wasStarted = _started;
    _downGlobal = null;
    _started = false;
    if (wasStarted) {
      shellCrossSurfaceDragBus.cancelDrag();
    }
  }

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: <Type, GestureRecognizerFactory>{
        PanGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
              () => PanGestureRecognizer(
                supportedDevices: const <PointerDeviceKind>{
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                  PointerDeviceKind.stylus,
                },
              ),
              (instance) {
                instance
                  ..onDown = ((d) => _captureDown(d.globalPosition))
                  ..onUpdate = ((d) => _updatePan(d.globalPosition))
                  ..onEnd = ((_) => _endPan())
                  ..onCancel = _cancelPan;
              },
            ),
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
              LongPressGestureRecognizer.new,
              (instance) {
                instance
                  ..onLongPressStart = ((d) {
                    _captureDown(d.globalPosition);
                    _begin(d.globalPosition);
                  })
                  ..onLongPressMoveUpdate = ((d) => _updatePan(d.globalPosition))
                  ..onLongPressEnd = ((_) => _endPan())
                  ..onLongPressCancel = _cancelPan;
              },
            ),
      },
      child: widget.child,
    );
  }
}
