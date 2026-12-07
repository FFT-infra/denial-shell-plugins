import 'dart:math' as math;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_desktop_widgets.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_options_ui.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n.dart';
import '../panels/weather_widget.dart' show setWidgetWeatherCity;
import 'shell_desktop_widgets_store.dart';

const String desktopWidgetInlineEditorLayerKey =
    'desktop-widget-inline-editor';

/// Opens an anchored floating inline configuration popover for desktop widget
/// [widgetId] on the display containing [anchorScreenRect].
void showDesktopWidgetInlineEditor({
  required WidgetRef ref,
  required String widgetId,
  required Rect anchorScreenRect,
  List<String> availableOutputs = const <String>[],
}) {
  final cleanId = normalizeDesktopWidgetId(widgetId);
  if (cleanId.isEmpty) return;
  activeDesktopInlineEditorId.value = cleanId;
  showKitLayer(
    ref: ref,
    keyName: desktopWidgetInlineEditorLayerKey,
    debugLabel: 'Desktop Widget Inline Editor',
    near: anchorScreenRect.center,
    dismissOnOutsideTap: true,
    passthrough: false,
    trackDialog: true,
    builder: (context, close) {
      final localAnchor = KitLayerSpace.rectIn(context, anchorScreenRect);
      final screen = MediaQuery.sizeOf(context);
      const popW = 336.0;
      const margin = 16.0;
      final maxH = math.max(240.0, screen.height - margin * 2);
      final rightRoom = screen.width - margin - (localAnchor.right + 12);
      final leftRoom = localAnchor.left - 12 - margin;
      final placeRight = rightRoom >= popW || rightRoom >= leftRoom;
      final left = placeRight
          ? (localAnchor.right + 12)
                .clamp(margin, math.max(margin, screen.width - margin - popW))
                .toDouble()
          : (localAnchor.left - 12 - popW)
                .clamp(margin, math.max(margin, screen.width - margin - popW))
                .toDouble();
      final top = localAnchor.top
          .clamp(margin, math.max(margin, screen.height - margin - 420))
          .toDouble();

      void dismiss() {
        if (activeDesktopInlineEditorId.value == cleanId) {
          activeDesktopInlineEditorId.value = null;
        }
        close();
      }

      return Stack(
        children: <Widget>[
          Positioned(
            left: left,
            top: top,
            width: popW,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxH),
              child: DesktopWidgetInlineEditor(
                widgetId: cleanId,
                availableOutputs: availableOutputs,
                onClose: dismiss,
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// Anchored inline settings editor for legacy desktop widgets, sticky notes,
/// and all `KitWidgetRegistry` / QuickJS widgets.
class DesktopWidgetInlineEditor extends StatefulWidget {
  const DesktopWidgetInlineEditor({
    required this.widgetId,
    required this.availableOutputs,
    required this.onClose,
    super.key,
  });

  final String widgetId;
  final List<String> availableOutputs;
  final VoidCallback onClose;

  @override
  State<DesktopWidgetInlineEditor> createState() =>
      _DesktopWidgetInlineEditorState();
}

class _DesktopWidgetInlineEditorState extends State<DesktopWidgetInlineEditor> {
  static const List<({String? hex, String label, String zhLabel, Color color})>
  _noteSwatches = <({String? hex, String label, String zhLabel, Color color})>[
    (hex: null, label: 'Default', zhLabel: '默认', color: Color(0xff8e8e93)),
    (hex: '#ffd60a', label: 'Amber', zhLabel: '琥珀', color: Color(0xffffd60a)),
    (hex: '#30d158', label: 'Mint', zhLabel: '薄荷', color: Color(0xff30d158)),
    (hex: '#0a84ff', label: 'Sky', zhLabel: '晴蓝', color: Color(0xff0a84ff)),
    (hex: '#bf5af2', label: 'Lavender', zhLabel: '紫罗兰', color: Color(0xffbf5af2)),
    (hex: '#ff375f', label: 'Rose', zhLabel: '玫红', color: Color(0xffff375f)),
  ];

  late final TextEditingController _titleCtrl = TextEditingController();
  late final TextEditingController _noteCtrl = TextEditingController();
  late final TextEditingController _cityCtrl = TextEditingController();
  String _seededId = '';

  @override
  void initState() {
    super.initState();
    kitDesktopEditMode.addListener(_onEditModeChanged);
  }

  @override
  void dispose() {
    kitDesktopEditMode.removeListener(_onEditModeChanged);
    _titleCtrl.dispose();
    _noteCtrl.dispose();
    _cityCtrl.dispose();
    super.dispose();
  }

  void _onEditModeChanged() {
    if (!kitDesktopEditMode.value && mounted) {
      widget.onClose();
    }
  }

  void _syncControllers(KitDesktopWidgetItem item) {
    if (_seededId == item.id) return;
    _seededId = item.id;
    _titleCtrl.text = item.title;
    _noteCtrl.text = item.effectiveNoteText;
    _cityCtrl.text =
        item.options['weatherCity']?.toString() ??
        item.options['city']?.toString() ??
        '';
  }

  void _updateOptions(KitDesktopWidgetItem item, Map<String, Object?> patch) {
    updateUserDesktopWidget(item.id, (cur) {
      final merged = <String, Object?>{...cur.options, ...patch};
      return cur.copyWith(options: merged);
    });
  }

  void _applySizePreset(KitDesktopWidgetItem item, String preset) {
    final normalized = KitDesktopWidgetItem.normalizeSizePreset(preset);
    final updated =
        updateUserDesktopWidget(
          item.id,
          (cur) => cur.copyWith(sizePreset: normalized),
        ) ??
        item.copyWith(sizePreset: normalized);
    final dims = desktopWidgetDefaultDimensions(updated);
    final bucket = updated.outputName.isNotEmpty ? updated.outputName : '*';
    final curGeo = readDesktopSurfaceGeo(bucket, updated.surfaceId);
    saveDesktopSurfaceGeo(
      bucket,
      updated.surfaceId,
      xNorm: curGeo?.xNorm ?? 0.14,
      yNorm: curGeo?.yNorm ?? 0.16,
      width: dims.width,
      height: dims.height,
      rotationDeg: updated.normalizedRotationDeg,
      zOrder: updated.zOrder,
    );
  }

  void _applyRotation(KitDesktopWidgetItem item, double degrees) {
    final norm = KitDesktopWidgetItem.normalizeRotationDeg(degrees);
    updateUserDesktopWidget(item.id, (cur) => cur.copyWith(rotationDeg: norm));
    final bucket = item.outputName.isNotEmpty ? item.outputName : '*';
    final curGeo = readDesktopSurfaceGeo(bucket, item.surfaceId);
    if (curGeo != null) {
      saveDesktopSurfaceGeo(
        bucket,
        item.surfaceId,
        xNorm: curGeo.xNorm ?? 0.14,
        yNorm: curGeo.yNorm ?? 0.16,
        width: curGeo.width ?? desktopWidgetDefaultDimensions(item).width,
        height: curGeo.height,
        rotationDeg: norm,
        zOrder: item.zOrder,
      );
    } else {
      notifyDesktopSurfaceGeoChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);

    return ValueListenableBuilder<List<KitDesktopWidgetItem>>(
      valueListenable: userDesktopWidgets,
      builder: (context, items, _) {
        final item = items.where((w) => w.id == widget.widgetId).firstOrNull;
        if (item == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) widget.onClose();
          });
          return const SizedBox.shrink();
        }
        _syncControllers(item);
        final regSpec = item.widgetId.isNotEmpty
            ? kitWidgetRegistry.byId(item.widgetId)
            : null;
        final headerTitle = item.title.isNotEmpty
            ? item.title
            : (regSpec?.title ?? (zh ? item.kind.zhLabel : item.kind.label));

        return GlassCard(
          radius: 18,
          tier: KitTier.popover,
          minOpacity: theme.brightness == Brightness.dark ? 0.74 : 0.86,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      kitIconForName(regSpec?.iconName ?? item.kind.iconName),
                      size: 16,
                      color: accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        headerTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KitSettingsType.sectionTitle(context),
                      ),
                    ),
                    Pressable(
                      onTap: widget.onClose,
                      wash: true,
                      shape: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          KitIcons.xmark,
                          size: 12,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildKindSpecificSection(context, item, regSpec, zh),
                const SizedBox(height: 10),
                _buildCommonControls(context, item, zh, accent),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildKindSpecificSection(
    BuildContext context,
    KitDesktopWidgetItem item,
    KitWidgetSpec? regSpec,
    bool zh,
  ) {
    if (item.widgetId.isNotEmpty && regSpec != null) {
      if (regSpec.optionsSchema.isEmpty) {
        return Text(
          regSpec.description.isNotEmpty
              ? context.tr(regSpec.description)
              : (zh ? '该小组件无需额外参数。' : 'No custom options for this widget.'),
          style: KitSettingsType.note(context),
        );
      }
      return KitOptionsEditor(
        title: zh ? '组件参数' : 'Widget Options',
        schema: regSpec.optionsSchema,
        defaults: regSpec.defaultOptions,
        values: item.options,
        onChanged: (next) => updateUserDesktopWidget(
          item.id,
          (cur) => cur.copyWith(options: next),
        ),
        onReset: item.options.isNotEmpty
            ? () => updateUserDesktopWidget(
                item.id,
                (cur) => cur.copyWith(options: regSpec.defaultOptions),
              )
            : null,
      );
    }

    switch (item.kind) {
      case KitDesktopWidgetKind.note:
        return _buildNoteEditor(context, item, zh);
      case KitDesktopWidgetKind.clock:
        return _buildClockEditor(context, item, zh);
      case KitDesktopWidgetKind.weather:
        return _buildWeatherEditor(context, item, zh);
      case KitDesktopWidgetKind.media:
      case KitDesktopWidgetKind.system:
        return Text(
          zh
              ? '使用下方通用布局控制调整尺寸、旋转角度、层级与所在屏幕。'
              : 'Use the layout controls below to adjust size, rotation, z-order, or target display.',
          style: KitSettingsType.note(context),
        );
    }
  }

  Widget _buildNoteEditor(
    BuildContext context,
    KitDesktopWidgetItem item,
    bool zh,
  ) {
    final fontSize = ((item.options['noteFontSize'] as num?)?.toDouble() ?? 12.5)
        .clamp(11.0, 24.0)
        .toDouble();
    final activeHex = item.options['noteColor']?.toString();
    final theme = context.shellTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(zh ? '便签标题' : 'Title', style: KitSettingsType.caption(context)),
        const SizedBox(height: 4),
        KitTextField(
          controller: _titleCtrl,
          hintText: zh ? '输入标题' : 'Note title',
          onChanged: (v) => updateUserDesktopWidget(
            item.id,
            (cur) => cur.copyWith(title: v),
          ),
        ),
        const SizedBox(height: 8),
        Text(zh ? '便签内容' : 'Note Body', style: KitSettingsType.caption(context)),
        const SizedBox(height: 4),
        KitTextField(
          controller: _noteCtrl,
          height: 82,
          maxLines: 5,
          minLines: 3,
          hintText: zh ? '写点什么...' : 'Write your quick note...',
          onChanged: (v) => updateUserDesktopWidget(
            item.id,
            (cur) => cur.copyWith(noteText: v),
          ),
        ),
        const SizedBox(height: 8),
        KitSettingsSlider(
          label: zh ? '文字字号' : 'Font Size',
          value: fontSize,
          min: 11.0,
          max: 24.0,
          step: 0.5,
          text: (v) => '${v.toStringAsFixed(v % 1 == 0 ? 0 : 1)} px',
          onChanged: (v) =>
              _updateOptions(item, <String, Object?>{'noteFontSize': v}),
        ),
        const SizedBox(height: 6),
        Text(zh ? '卡片色卡' : 'Card Tint', style: KitSettingsType.caption(context)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: <Widget>[
            for (final sw in _noteSwatches)
              Pressable(
                onTap: () => _updateOptions(item, <String, Object?>{
                  'noteColor': sw.hex,
                }),
                scale: 0.94,
                shape: BorderRadius.circular(14),
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: sw.color.withValues(alpha: sw.hex == null ? 0.3 : 0.9),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: activeHex == sw.hex
                          ? theme.colors.textPrimary
                          : theme.colors.textPrimary.withValues(alpha: 0.2),
                      width: activeHex == sw.hex ? 2.2 : 1.0,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildClockEditor(
    BuildContext context,
    KitDesktopWidgetItem item,
    bool zh,
  ) {
    final is24h = item.options['clock24h'] != false;
    final showSeconds = item.options['clockShowSeconds'] == true;
    final showDate = item.options['clockShowDate'] != false;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsToggle(
          label: zh ? '24 小时制' : '24-Hour Clock',
          value: is24h,
          onChanged: (v) => _updateOptions(item, <String, Object?>{'clock24h': v}),
        ),
        KitSettingsToggle(
          label: zh ? '显示秒数' : 'Show Seconds',
          value: showSeconds,
          onChanged: (v) =>
              _updateOptions(item, <String, Object?>{'clockShowSeconds': v}),
        ),
        KitSettingsToggle(
          label: zh ? '显示日期' : 'Show Date',
          value: showDate,
          onChanged: (v) =>
              _updateOptions(item, <String, Object?>{'clockShowDate': v}),
        ),
      ],
    );
  }

  Widget _buildWeatherEditor(
    BuildContext context,
    KitDesktopWidgetItem item,
    bool zh,
  ) {
    final unit =
        (item.options['weatherUnit'] ?? item.options['unit'])?.toString() == 'f'
        ? 'f'
        : 'c';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(zh ? '城市' : 'City', style: KitSettingsType.caption(context)),
        const SizedBox(height: 4),
        KitTextField(
          controller: _cityCtrl,
          hintText: 'Beijing',
          onChanged: (v) {
            final clean = v.trim();
            _updateOptions(item, <String, Object?>{'weatherCity': clean});
            if (clean.isNotEmpty) setWidgetWeatherCity(clean);
          },
        ),
        const SizedBox(height: 6),
        KitSettingsSegmentedRow<String>(
          label: zh ? '温度单位' : 'Unit',
          expanded: true,
          value: unit,
          options: const <KitSegmentOption<String>>[
            KitSegmentOption(value: 'c', label: '°C'),
            KitSegmentOption(value: 'f', label: '°F'),
          ],
          onChanged: (v) =>
              _updateOptions(item, <String, Object?>{'weatherUnit': v}),
        ),
      ],
    );
  }

  Widget _buildCommonControls(
    BuildContext context,
    KitDesktopWidgetItem item,
    bool zh,
    Color accent,
  ) {
    final rot = item.normalizedRotationDeg;
    final displays = widget.availableOutputs;
    final effectiveOut = item.outputName.isNotEmpty
        ? item.outputName
        : (displays.isNotEmpty ? displays.first : '');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsSegmentedRow<String>(
          label: zh ? '尺寸档位' : 'Size',
          expanded: true,
          value: item.normalizedSizePreset,
          options: const <KitSegmentOption<String>>[
            KitSegmentOption(value: 'S', label: 'S'),
            KitSegmentOption(value: 'M', label: 'M'),
            KitSegmentOption(value: 'L', label: 'L'),
          ],
          onChanged: (preset) => _applySizePreset(item, preset),
        ),
        KitSettingsSlider(
          label: zh ? '旋转角度' : 'Rotation',
          value: rot,
          min: 0.0,
          max: 359.0,
          step: 1.0,
          text: (v) => '${v.round()}°',
          onReset: rot != 0.0 ? () => _applyRotation(item, 0.0) : null,
          onChanged: (v) => _applyRotation(item, v),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            KitSettingsButton(
              label: zh ? '置顶' : 'Front',
              icon: Icons.vertical_align_top_rounded,
              onTap: () => bringDesktopWidgetToFront(item.id),
            ),
            KitSettingsButton(
              label: zh ? '置底' : 'Back',
              icon: Icons.vertical_align_bottom_rounded,
              onTap: () => sendDesktopWidgetToBack(item.id),
            ),
            KitSettingsButton(
              label: zh ? '复制' : 'Duplicate',
              icon: Icons.copy_rounded,
              onTap: () => duplicateDesktopWidgets(<String>[item.id]),
            ),
            KitSettingsButton(
              label: zh ? '删除' : 'Delete',
              icon: KitIcons.trash,
              danger: true,
              onTap: () {
                removeUserDesktopWidget(item.id);
                widget.onClose();
              },
            ),
          ],
        ),
        if (displays.length > 1) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            zh ? '移动到屏幕' : 'Move to Display',
            style: KitSettingsType.caption(context),
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final out in displays)
                KitSettingsChip(
                  label: out,
                  selected: effectiveOut == out,
                  onTap: () {
                    if (item.outputName != out) {
                      moveDesktopWidgetToOutput(item.id, out);
                    }
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }
}
