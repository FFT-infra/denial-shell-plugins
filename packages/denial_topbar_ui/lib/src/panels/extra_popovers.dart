import 'dart:async';

import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:material_ui/material_ui.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellDragPayload, ShellDragPayloadKind;
import 'package:denial_services/calculator_eval.dart';
import 'package:denial_services/clipboard_history.dart';
import 'package:denial_services/clipboard_watch.dart';
import '../l10n.dart';
import '../shell_power_profiles.dart';
import '../surface/shell_drag_handle.dart'
    show ShellDragHandle, ShellDragYieldScope;
import 'package:denial_design/mac_kit.dart';

export 'package:denial_services/calculator_eval.dart';

enum _ClipboardFilter { all, pinned, images }

/// Full-featured clipboard manager popover powered by [barClipboardProvider]
/// (Denial SDK native clipboard history): live search, All/Pinned/Images
/// filters, pause/resume toggle, pin/unpin, delete/clear, inline image MIME
/// previews via [clipboardEntryDataProvider], and compositor drag-out.
class ClipboardRichPopover extends ConsumerStatefulWidget {
  const ClipboardRichPopover({
    this.maxItems = 30,
    this.onBack,
    this.onClose,
    this.embedded = false,
    super.key,
  });

  final int maxItems;
  final VoidCallback? onBack;
  final VoidCallback? onClose;
  final bool embedded;

  @override
  ConsumerState<ClipboardRichPopover> createState() =>
      _ClipboardRichPopoverState();
}

class _ClipboardRichPopoverState extends ConsumerState<ClipboardRichPopover> {
  final TextEditingController _search = TextEditingController();
  _ClipboardFilter _filter = _ClipboardFilter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final state = ref.watch(barClipboardProvider);
    final controller = ref.read(barClipboardProvider.notifier);

    final baseEntries = state.limitedEntries(widget.maxItems);
    final filtered = switch (_filter) {
      _ClipboardFilter.all => baseEntries,
      _ClipboardFilter.pinned =>
        baseEntries.where((e) => e.pinned).toList(growable: false),
      _ClipboardFilter.images =>
        baseEntries.where((e) => e.isImage).toList(growable: false),
    };

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
          MacHeader(
            title: context.tr('Clipboard History'),
            onBack: widget.onBack,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _SmallCircleButton(
                  icon: state.paused ? BarIcons.playFill : BarIcons.pauseFill,
                  color: state.paused ? macOrange : theme.colors.textSecondary,
                  onTap: () => unawaited(controller.togglePaused()),
                ),
                if (state.unpinnedEntries.isNotEmpty) ...<Widget>[
                  const SizedBox(width: 4),
                  Pressable(
                    onTap: state.clearing
                        ? null
                        : () => unawaited(controller.clear()),
                    scale: Pressable.small,
                    wash: true,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Text(
                        context.tr('Clear'),
                        style: BarType.caption.copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
            child: KitTextField(
              controller: _search,
              height: 30,
              hintText: context.tr('Search clipboard…'),
              leading: BarGlyph(
                BarIcons.search,
                size: 13,
                color: theme.colors.textTertiary,
              ),
              trailing: (_search.text.isNotEmpty || state.query.isNotEmpty)
                  ? _SmallCircleButton(
                      icon: BarIcons.xmark,
                      color: theme.colors.textTertiary,
                      onTap: () {
                        _search.clear();
                        controller.setQuery('');
                      },
                    )
                  : null,
              onChanged: controller.setQuery,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
            child: Row(
              children: <Widget>[
                for (final (tab, label) in <( _ClipboardFilter, String)>[
                  (_ClipboardFilter.all, context.tr('All')),
                  (_ClipboardFilter.pinned, context.tr('Pinned')),
                  (_ClipboardFilter.images, context.tr('Images')),
                ]) ...<Widget>[
                  if (tab != _ClipboardFilter.all) const SizedBox(width: 6),
                  Expanded(
                    child: _ChipButton(
                      label: label,
                      selected: _filter == tab,
                      color: accent,
                      onTap: () => setState(() => _filter = tab),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (state.paused)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              child: Text(
                context.tr('Capture paused'),
                style: BarType.caption.copyWith(
                  fontSize: 11,
                  color: macOrange,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (!state.available)
            Padding(
              padding: const EdgeInsets.all(10),
              child: Text(
                context.tr('Clipboard service is unavailable.'),
                style: BarType.menuRow.copyWith(
                  color: theme.colors.textTertiary,
                ),
              ),
            )
          else if (state.locked)
            Padding(
              padding: const EdgeInsets.all(10),
              child: Text(
                context.tr('Clipboard history is locked.'),
                style: BarType.menuRow.copyWith(
                  color: theme.colors.textTertiary,
                ),
              ),
            )
          else if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                state.loading
                    ? context.tr('Loading…')
                    : context.tr('No clipboard entries'),
                style: BarType.menuRow.copyWith(
                  color: theme.colors.textTertiary,
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final entry = filtered[index];
                  return _ClipboardEntryTile(
                    entry: entry,
                    busy: state.isBusy(entry.id),
                    onActivate: () async {
                      if (await controller.activate(entry.id)) {
                        widget.onClose?.call();
                      }
                    },
                    onTogglePinned: () =>
                        unawaited(controller.togglePinned(entry)),
                    onDelete: () => unawaited(controller.delete(entry.id)),
                  );
                },
              ),
            ),
          if (state.totalBytes > 0) ...<Widget>[
            const MacDivider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: Text(
                '${filtered.length} / ${clipboardByteSizeLabel(state.totalBytes)}',
                style: BarType.caption.copyWith(
                  fontSize: 10.5,
                  color: theme.colors.textTertiary,
                ),
              ),
            ),
          ],
      ],
    );
    final padded = widget.embedded
        ? Padding(padding: const EdgeInsets.only(bottom: 2), child: body)
        : Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
            child: body,
          );
    return ShellDragYieldScope(
      surfaceId: 'clipboard.popover',
      onDropDismiss: widget.onClose,
      child: padded,
    );
  }
}

class _ClipboardEntryTile extends ConsumerWidget {
  const _ClipboardEntryTile({
    required this.entry,
    required this.busy,
    required this.onActivate,
    required this.onTogglePinned,
    required this.onDelete,
  });

  final ClipboardHistoryEntry entry;
  final bool busy;
  final VoidCallback onActivate;
  final VoidCallback onTogglePinned;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final imageMime = entry.isImage
        ? preferredClipboardImageMime(entry.mimeTypes)
        : null;
    final imageAsync = imageMime != null
        ? ref.watch(
            clipboardEntryDataProvider((
              itemId: entry.id,
              mimeType: imageMime,
            )),
          )
        : null;
    final imageBytes = imageAsync?.value?.bytes;

    final metaParts = <String>[
      if (entry.sourceAppId.isNotEmpty) entry.sourceAppId,
      clipboardMimeLabel(
        entry.mimeTypes,
        isImage: entry.isImage,
        width: entry.width,
        height: entry.height,
      ),
      clipboardByteSizeLabel(entry.byteLength),
    ];

    return ShellDragHandle(
      payloadBuilder: () => ShellDragPayload(
        kind: entry.isImage
            ? ShellDragPayloadKind.file
            : ShellDragPayloadKind.text,
        id: 'clipboard:${entry.id}',
        sourceSurfaceId: 'clipboard.popover',
        label: entry.isImage
            ? (entry.preview.isNotEmpty ? entry.preview : 'Image')
            : clipboardPreview(entry.preview, length: 64),
        iconName: entry.isImage ? 'photo' : 'clipboard',
        extra: <String, Object?>{
          'clipboardEntryId': entry.id,
          if (!entry.isImage && entry.preview.isNotEmpty) 'text': entry.preview,
          if (imageBytes != null) 'imageBytes': imageBytes,
        },
      ),
      child: Pressable(
        onTap: busy ? null : onActivate,
        scale: Pressable.large,
        wash: true,
        shape: BorderRadius.circular(style.corner(10)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(style.corner(10)),
            color: entry.active
                ? accent.withValues(alpha: 0.12)
                : theme.colors.textPrimary.withValues(alpha: 0.04),
          ),
          child: Row(
            children: <Widget>[
              if (entry.isImage) ...<Widget>[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(style.corner(6)),
                    color: theme.colors.textPrimary.withValues(alpha: 0.08),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: imageBytes != null
                      ? Image.memory(
                          imageBytes,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        )
                      : Center(
                          child: BarGlyph(
                            BarIcons.rectangleStack,
                            size: 16,
                            color: theme.colors.textSecondary,
                          ),
                        ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      entry.isImage
                          ? (entry.preview.isNotEmpty
                                ? entry.preview
                                : context.tr('Image'))
                          : clipboardPreview(entry.preview, length: 90),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.menuRow.copyWith(
                        fontSize: 12.5,
                        color: theme.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      metaParts.join(' / '),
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
              const SizedBox(width: 4),
              _SmallCircleButton(
                icon: entry.pinned ? BarIcons.lockFill : BarIcons.lock,
                color: entry.pinned ? accent : theme.colors.textTertiary,
                onTap: busy ? null : onTogglePinned,
              ),
              const SizedBox(width: 2),
              _SmallCircleButton(
                icon: BarIcons.xmark,
                color: theme.colors.textTertiary,
                onTap: busy ? null : onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Power & thermal profile switcher powered by [desktopPowerModesProvider]
/// and [lactServiceProvider].
class PowerModePopover extends ConsumerStatefulWidget {
  const PowerModePopover({this.onBack, super.key});

  final VoidCallback? onBack;

  @override
  ConsumerState<PowerModePopover> createState() => _PowerModePopoverState();
}

class _PowerModePopoverState extends ConsumerState<PowerModePopover> {
  LactAmdPerformanceSnapshot? _lactSnapshot;
  bool _lactBusy = false;
  String? _lactError;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshAll());
  }

  Future<void> _refreshAll() async {
    unawaited(ref.read(desktopPowerModesProvider.notifier).refresh());
    try {
      final snap = await ref
          .read(lactServiceProvider)
          .readAmdPerformancePreset();
      if (mounted) {
        setState(() {
          _lactSnapshot = snap;
          _lactError = null;
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _lactError = error.toString());
      }
    }
  }

  Future<void> _selectLactPreset(String preset) async {
    if (_lactBusy) return;
    setState(() {
      _lactBusy = true;
      _lactError = null;
    });
    try {
      await ref.read(lactServiceProvider).applyAmdPerformancePreset(preset);
      final snap = await ref
          .read(lactServiceProvider)
          .readAmdPerformancePreset();
      if (mounted) {
        setState(() {
          _lactSnapshot = snap;
          _lactBusy = false;
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _lactBusy = false;
          _lactError = error.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final state = ref.watch(desktopPowerModesProvider);
    final controller = ref.read(desktopPowerModesProvider.notifier);
    final gpuAvailable = state.gpuAvailable || (_lactSnapshot?.available ?? false);
    final gpuPreset = _lactSnapshot?.preset ?? state.gpuPerformancePreset;
    final errorText = state.error ?? _lactError;

    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            MacHeader(
              title: context.tr('Power Mode'),
              onBack: widget.onBack,
              trailing: _SmallCircleButton(
                icon: BarIcons.arrowClockwise,
                color: theme.colors.textSecondary,
                onTap: () => unawaited(_refreshAll()),
              ),
            ),
            if (state.systemAvailable) ...<Widget>[
              MacSection(context.tr('System Profile')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Builder(
                  builder: (context) {
                    final available =
                        ref
                            .watch(availablePowerProfilesProvider)
                            .asData
                            ?.value ??
                        const <String>[];
                    final offered = filterOfferedPowerProfiles(
                      <(String, String, Color)>[
                        (
                          PowerProfile.powerSave,
                          context.tr('Low Power'),
                          macGreen,
                        ),
                        (
                          PowerProfile.balanced,
                          context.tr('Balanced'),
                          accent,
                        ),
                        (
                          PowerProfile.performance,
                          context.tr('Performance'),
                          macOrange,
                        ),
                      ],
                      (entry) => entry.$1,
                      available,
                    );
                    return Row(
                      children: <Widget>[
                        for (var i = 0; i < offered.length; i++) ...<Widget>[
                          if (i > 0) const SizedBox(width: 6),
                          Expanded(
                            child: _ChipButton(
                              label: offered[i].$2,
                              selected: state.systemProfile == offered[i].$1,
                              color: offered[i].$3,
                              onTap: state.systemChanging
                                  ? null
                                  : () => unawaited(
                                      controller.selectSystemProfile(
                                        offered[i].$1,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ],
            if (state.pboAvailable) ...<Widget>[
              const MacDivider(),
              MacSection(context.tr('CPU PBO Profile')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: <Widget>[
                    for (final (profile, label, color) in <(String, String, Color)>[
                      (DesktopPboProfile.silent, context.tr('Silent'), macGreen),
                      (DesktopPboProfile.balanced, context.tr('Balanced'), accent),
                      (DesktopPboProfile.performance, context.tr('Turbo'), macRed),
                    ]) ...<Widget>[
                      if (profile != DesktopPboProfile.silent)
                        const SizedBox(width: 6),
                      Expanded(
                        child: _ChipButton(
                          label: label,
                          selected: state.pboProfile == profile,
                          color: color,
                          onTap: state.pboChanging
                              ? null
                              : () => unawaited(
                                  controller.selectPboProfile(profile),
                                ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (gpuAvailable) ...<Widget>[
              const MacDivider(),
              MacSection(context.tr('GPU Performance')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: <Widget>[
                    for (final (preset, label, color) in <(String, String, Color)>[
                      (LactPerformancePreset.low, context.tr('Low'), macGreen),
                      (LactPerformancePreset.automatic, context.tr('Auto'), accent),
                      (LactPerformancePreset.high, context.tr('High'), macOrange),
                    ]) ...<Widget>[
                      if (preset != LactPerformancePreset.low)
                        const SizedBox(width: 6),
                      Expanded(
                        child: _ChipButton(
                          label: label,
                          selected: gpuPreset == preset,
                          color: color,
                          onTap: state.gpuChanging || _lactBusy
                              ? null
                              : () {
                                  if (state.gpuAvailable) {
                                    unawaited(
                                      controller.selectGpuPerformancePreset(
                                        preset,
                                      ),
                                    );
                                  } else {
                                    unawaited(_selectLactPreset(preset));
                                  }
                                },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (!state.systemAvailable &&
                !state.pboAvailable &&
                !gpuAvailable)
              Padding(
                padding: const EdgeInsets.all(10),
                child: Text(
                  state.refreshing
                      ? context.tr('Reading power profiles…')
                      : context.tr('No power profile backend available.'),
                  style: BarType.caption.copyWith(
                    color: theme.colors.textTertiary,
                  ),
                ),
              ),
            if (errorText != null && errorText.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  errorText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.caption.copyWith(color: macRed),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Inline quick-calculator widget card with live expression evaluation, copy,
/// persisted history (`options['history']`), and full keypad on L size.
class CalculatorWidgetCard extends StatefulWidget {
  const CalculatorWidgetCard({
    required this.size,
    this.options = const <String, Object?>{},
    this.onOptionsChanged,
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;
  final ValueChanged<Map<String, Object?>>? onOptionsChanged;

  @override
  State<CalculatorWidgetCard> createState() => _CalculatorWidgetCardState();
}

class _CalculatorWidgetCardState extends State<CalculatorWidgetCard> {
  late final TextEditingController _expr = TextEditingController(
    text: _readExpr(widget.options),
  );
  final FocusNode _focus = FocusNode();

  static String _readExpr(Map<String, Object?> options) =>
      options['expr'] is String ? options['expr'] as String : '';

  List<String> get _history {
    final raw = widget.options['history'];
    if (raw is! List) return const <String>[];
    return raw.whereType<String>().toList(growable: false);
  }

  @override
  void didUpdateWidget(covariant CalculatorWidgetCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final incoming = _readExpr(widget.options);
    if (!_focus.hasFocus && incoming != _expr.text) {
      _expr.text = incoming;
    }
  }

  @override
  void dispose() {
    _expr.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _persist({String? expr, List<String>? history}) {
    widget.onOptionsChanged?.call(<String, Object?>{
      ...widget.options,
      'expr': ?expr,
      'history': ?history,
    });
  }

  void _setExpression(String value) {
    _expr.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _persist(expr: value);
    setState(() {});
  }

  void _appendToken(String token) {
    _setExpression('${_expr.text}$token');
  }

  void _backspace() {
    final text = _expr.text;
    if (text.isEmpty) return;
    _setExpression(text.substring(0, text.length - 1));
  }

  void _commit() {
    final exprText = _expr.text.trim();
    if (exprText.isEmpty) return;
    final result = evaluateMathExpression(exprText);
    if (result == null) return;
    final formatted = formatMathResult(result);
    final entry = '$exprText = $formatted';
    final nextHistory = <String>[
      entry,
      ..._history.where((item) => item != entry),
    ].take(12).toList(growable: false);
    _expr.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
    _persist(expr: formatted, history: nextHistory);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final evaluated = evaluateMathExpression(_expr.text);
    final resultText = evaluated == null ? '' : formatMathResult(evaluated);

    if (widget.size == KitWidgetSize.small) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    context.tr('Calculator'),
                    style: BarType.caption.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
                if (resultText.isNotEmpty)
                  _SmallCircleButton(
                    icon: BarIcons.clipboard,
                    color: theme.colors.textSecondary,
                    onTap: () => unawaited(
                      Clipboard.setData(ClipboardData(text: resultText)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Material(
              type: MaterialType.transparency,
              child: TextField(
                controller: _expr,
                focusNode: _focus,
                onChanged: (v) {
                  _persist(expr: v);
                  setState(() {});
                },
                onSubmitted: (_) => _commit(),
                style: BarType.menuRow.copyWith(
                  fontSize: 12.5,
                  color: theme.colors.textPrimary,
                ),
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: '2+2',
                  hintStyle: BarType.menuRow.copyWith(
                    color: theme.colors.textTertiary,
                  ),
                ),
              ),
            ),
            const Spacer(),
            Text(
              resultText.isEmpty ? '—' : '= $resultText',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.display.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w600,
                color: resultText.isEmpty ? theme.colors.textTertiary : accent,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
          ],
        ),
      );
    }

    const keys = <List<String>>[
      <String>['C', '(', ')', '⌫'],
      <String>['7', '8', '9', '/'],
      <String>['4', '5', '6', '*'],
      <String>['1', '2', '3', '-'],
      <String>['0', '.', '=', '+'],
    ];

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Material(
                  type: MaterialType.transparency,
                  child: TextField(
                    controller: _expr,
                    focusNode: _focus,
                    onChanged: (v) {
                      _persist(expr: v);
                      setState(() {});
                    },
                    onSubmitted: (_) => _commit(),
                    style: BarType.title.copyWith(
                      fontSize: 14,
                      color: theme.colors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: context.tr('Enter expression…'),
                      hintStyle: BarType.menuRow.copyWith(
                        color: theme.colors.textTertiary,
                      ),
                    ),
                  ),
                ),
              ),
              if (resultText.isNotEmpty)
                _SmallCircleButton(
                  icon: BarIcons.clipboard,
                  color: theme.colors.textSecondary,
                  onTap: () => unawaited(
                    Clipboard.setData(ClipboardData(text: resultText)),
                  ),
                ),
              if (_expr.text.isNotEmpty) ...<Widget>[
                const SizedBox(width: 4),
                _SmallCircleButton(
                  icon: BarIcons.xmark,
                  color: theme.colors.textTertiary,
                  onTap: () => _setExpression(''),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  resultText.isEmpty ? '—' : '= $resultText',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.display.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: resultText.isEmpty
                        ? theme.colors.textTertiary
                        : accent,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
              if (widget.size == KitWidgetSize.medium && resultText.isNotEmpty)
                _ChipButton(
                  label: '=',
                  selected: true,
                  color: accent,
                  onTap: _commit,
                ),
            ],
          ),
          if (widget.size == KitWidgetSize.medium) ...<Widget>[
            const Spacer(),
            if (_history.isNotEmpty)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final item in _history.take(4)) ...<Widget>[
                      _ChipButton(
                        label: item,
                        selected: false,
                        color: accent,
                        onTap: () {
                          final eq = item.indexOf('=');
                          _setExpression(
                            eq > 0 ? item.substring(0, eq).trim() : item,
                          );
                        },
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              )
            else
              Text(
                'sqrt, sin, cos, ln, log, pi, ^',
                style: BarType.caption.copyWith(
                  fontSize: 10.5,
                  color: theme.colors.textTertiary,
                ),
              ),
          ] else ...<Widget>[
            if (_history.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              SizedBox(
                height: 24,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _history.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final item = _history[index];
                    return _ChipButton(
                      label: item,
                      selected: false,
                      color: accent,
                      onTap: () {
                        final eq = item.indexOf('=');
                        _setExpression(
                          eq > 0 ? item.substring(0, eq).trim() : item,
                        );
                      },
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 8),
            Expanded(
              child: Column(
                children: <Widget>[
                  for (final row in keys)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: <Widget>[
                            for (var c = 0; c < row.length; c++) ...<Widget>[
                              if (c > 0) const SizedBox(width: 4),
                              Expanded(
                                child: _KeypadButton(
                                  label: row[c],
                                  isAccent: row[c] == '=',
                                  isOperator: const <String>{
                                    '/',
                                    '*',
                                    '-',
                                    '+',
                                    'C',
                                    '⌫',
                                  }.contains(row[c]),
                                  accent: accent,
                                  onTap: () => switch (row[c]) {
                                    'C' => _setExpression(''),
                                    '⌫' => _backspace(),
                                    '=' => _commit(),
                                    final token => _appendToken(token),
                                  },
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _KeypadButton extends StatelessWidget {
  const _KeypadButton({
    required this.label,
    required this.isAccent,
    required this.isOperator,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool isAccent;
  final bool isOperator;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: BorderRadius.circular(style.corner(8)),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(style.corner(8)),
          color: isAccent
              ? accent
              : isOperator
              ? accent.withValues(alpha: 0.14)
              : theme.colors.textPrimary.withValues(alpha: 0.08),
        ),
        child: Text(
          label,
          style: BarType.title.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isAccent
                ? style.onAccent(theme)
                : isOperator
                ? accent
                : theme.colors.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _SmallCircleButton extends StatelessWidget {
  const _SmallCircleButton({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: KitStyle.of(context).disc(22),
      child: SizedBox(
        width: 22,
        height: 22,
        child: Center(child: BarGlyph(icon, size: 12, color: color)),
      ),
    );
  }
}

class _ChipButton extends StatelessWidget {
  const _ChipButton({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: BorderRadius.circular(style.corner(8)),
      child: Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(style.corner(8)),
          color: selected
              ? color
              : theme.colors.textPrimary.withValues(alpha: 0.08),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BarType.caption.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: selected ? style.onAccent(theme) : theme.colors.textPrimary,
          ),
        ),
      ),
    );
  }
}
