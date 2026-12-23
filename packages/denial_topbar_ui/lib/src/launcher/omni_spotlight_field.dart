import 'dart:async';

import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart' show KeyboardOnTap;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart' show TapDragUpDetails;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../surface/declarative_panel_geometry.dart'
    show DeclarativePanelDragZone, DeclarativePanelGeometryController;
import 'omni_quick_look_engine.dart' show isSingleSpaceInsertion;

/// Authentic macOS 26 Spotlight query field:
/// - Bare [EditableText] wrapped in [DefaultTextEditingShortcuts] and pointer
///   selection gestures so it never requires a Material ancestor.
/// - Reports a lowered caret / marked-text rect to `SystemChannels.textInput`
///   each frame while focused so system IME candidate panels always open below
///   the 56px glass capsule rather than overlapping it.
/// - Paints a crisp Top Hit inline ghost autocomplete suffix immediately after
///   the typed text when the caret sits at the end of the query.
class OmniSpotlightField extends StatefulWidget {
  const OmniSpotlightField({
    required this.controller,
    required this.focusNode,
    required this.placeholder,
    required this.ghostCompletion,
    this.ghostActionHint = '',
    required this.onKey,
    required this.onSubmit,
    required this.rowHeight,
    this.onInterceptPlainSpace,
    this.dragController,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final String ghostCompletion;
  final String ghostActionHint;
  final FocusOnKeyEventCallback onKey;
  final VoidCallback onSubmit;
  final double rowHeight;
  final bool Function()? onInterceptPlainSpace;
  final DeclarativePanelGeometryController? dragController;

  @override
  State<OmniSpotlightField> createState() => _OmniSpotlightFieldState();
}

class _OmniSpotlightFieldState extends State<OmniSpotlightField>
    implements TextSelectionGestureDetectorBuilderDelegate {
  late final List<TextInputFormatter> _formatters = <TextInputFormatter>[
    FilteringTextInputFormatter.deny(RegExp(r'[\u0000-\u001F\u007F]')),
    TextInputFormatter.withFunction((oldValue, newValue) {
      final oldComposing =
          oldValue.composing.isValid && !oldValue.composing.isCollapsed;
      final newComposing =
          newValue.composing.isValid && !newValue.composing.isCollapsed;
      if (oldComposing || newComposing) return newValue;
      final intercept = widget.onInterceptPlainSpace;
      if (intercept != null &&
          newValue.selection.isCollapsed &&
          isSingleSpaceInsertion(
            oldValue.text,
            newValue.text,
            newValue.selection.extentOffset,
          ) &&
          intercept()) {
        return oldValue;
      }
      return newValue;
    }),
  ];

  static const double _candidateGap = 6.0;

  @override
  final GlobalKey<EditableTextState> editableTextKey =
      GlobalKey<EditableTextState>();

  @override
  bool get forcePressEnabled => false;

  @override
  bool get selectionEnabled => true;

  late final _SpotlightFieldGestures _gestures = _SpotlightFieldGestures(
    delegate: this,
  );

  bool _tracking = false;
  Rect? _lastCaretRect;
  Rect? _lastMarkedRect;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocusChanged);
    _track();
  }

  @override
  void didUpdateWidget(covariant OmniSpotlightField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_onFocusChanged);
      widget.focusNode.addListener(_onFocusChanged);
      _lastCaretRect = null;
      _lastMarkedRect = null;
      _track();
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChanged);
    super.dispose();
  }

  void _onFocusChanged() {
    _lastCaretRect = null;
    _lastMarkedRect = null;
    _track();
  }

  void _track() {
    if (_tracking || !widget.focusNode.hasFocus) return;
    _tracking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tracking = false;
      if (!mounted || !widget.focusNode.hasFocus) return;
      scheduleMicrotask(_reportCaret);
      _track();
    });
  }

  static Map<String, double> _wire(Rect rect) => <String, double>{
    'width': rect.width,
    'height': rect.height,
    'x': rect.left,
    'y': rect.top,
  };

  void _reportCaret() {
    if (!mounted || !widget.focusNode.hasFocus) return;
    final render = editableTextKey.currentState?.renderEditable;
    if (render == null || !render.attached || !render.hasSize) return;
    final reach = (widget.rowHeight - render.size.height) / 2 + _candidateGap;
    if (reach <= 0) return;
    Rect lower(Rect rect) =>
        Rect.fromLTRB(rect.left, rect.top, rect.right, rect.bottom + reach);
    final value = widget.controller.value;
    final selection = value.selection;
    if (selection.isValid) {
      final rect = lower(render.getLocalRectForCaret(selection.extent));
      if (rect != _lastCaretRect) {
        _lastCaretRect = rect;
        unawaited(
          SystemChannels.textInput.invokeMethod<void>(
            'TextInput.setCaretRect',
            _wire(rect),
          ),
        );
      }
    }
    final composing = value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      final marked = render.getRectForComposingRange(composing);
      if (marked != null) {
        final rect = lower(marked);
        if (rect != _lastMarkedRect) {
          _lastMarkedRect = rect;
          unawaited(
            SystemChannels.textInput.invokeMethod<void>(
              'TextInput.setMarkedTextRect',
              _wire(rect),
            ),
          );
        }
      }
    } else {
      _lastMarkedRect = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final queryStyle = TextStyle(
      fontFamily: style.fontFamily,
      package: style.fontFamily == null ? null : style.fontPackage,
      fontFamilyFallback: const <String>[
        'Source Han Sans CN',
        'Noto Sans CJK SC',
      ],
      fontSize: 25,
      fontWeight: FontWeight.w400,
      height: 1.2,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
      color: theme.colors.textPrimary,
      decoration: TextDecoration.none,
    );

    return DefaultTextEditingShortcuts(
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: widget.onKey,
        child: Stack(
          alignment: Alignment.centerLeft,
          children: <Widget>[
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: widget.controller,
              builder: (context, value, _) {
                if (value.text.isEmpty) {
                  return IgnorePointer(
                    child: Text(
                      widget.placeholder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: queryStyle.copyWith(
                        color: theme.colors.textTertiary,
                      ),
                    ),
                  );
                }
                final ghost = widget.ghostCompletion;
                final actionHint = widget.ghostActionHint;
                final caretAtEnd =
                    value.selection.isCollapsed &&
                    value.selection.extentOffset == value.text.length &&
                    (!value.composing.isValid || value.composing.isCollapsed);
                final pillText = ghost.isNotEmpty
                    ? (actionHint.isNotEmpty ? '$ghost — $actionHint' : ghost)
                    : (actionHint.isNotEmpty ? '— $actionHint' : '');
                if (pillText.isEmpty || !caretAtEnd) {
                  return const SizedBox.shrink();
                }
                final dark = theme.brightness == Brightness.dark;
                final flush = ghost.isNotEmpty;
                return IgnorePointer(
                  child: RichText(
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    text: TextSpan(
                      style: queryStyle,
                      children: <InlineSpan>[
                        TextSpan(
                          text: value.text,
                          style: queryStyle.copyWith(
                            color: const Color(0x00000000),
                          ),
                        ),
                        if (!flush) const TextSpan(text: ' '),
                        WidgetSpan(
                          alignment: PlaceholderAlignment.baseline,
                          baseline: TextBaseline.alphabetic,
                          child: Container(
                            padding: EdgeInsets.fromLTRB(
                              flush ? 1.5 : 6,
                              1,
                              7,
                              1,
                            ),
                            decoration: BoxDecoration(
                              color: (dark
                                      ? const Color(0xFFFFFFFF)
                                      : const Color(0xFF000000))
                                  .withValues(alpha: dark ? 0.16 : 0.10),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              pillText,
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                              style: queryStyle.copyWith(
                                color: theme.colors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            MouseRegion(
              cursor: SystemMouseCursors.text,
              child: KeyboardOnTap(
                focusNode: widget.focusNode,
                child: _gestures.buildGestureDetector(
                  behavior: HitTestBehavior.translucent,
                  child: EditableText(
                    key: editableTextKey,
                    controller: widget.controller,
                    focusNode: widget.focusNode,
                    autofocus: true,
                    maxLines: 1,
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.search,
                    autocorrect: false,
                    enableSuggestions: false,
                    rendererIgnoresPointer: true,
                    onEditingComplete: () {},
                    onSubmitted: (_) => widget.onSubmit(),
                    onTapOutside: (_) {},
                    style: queryStyle,
                    cursorColor: accent,
                    backgroundCursorColor: theme.colors.textTertiary,
                    selectionColor: accent.withValues(alpha: 0.30),
                    inputFormatters: _formatters,
                  ),
                ),
              ),
            ),
            if (widget.dragController != null)
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: widget.controller,
                builder: (context, value, _) {
                  final textW = _measureQueryWidth(
                    value.text,
                    queryStyle,
                    Directionality.of(context),
                    MediaQuery.textScalerOf(context),
                  );
                  final dragLeft = value.text.isEmpty ? 0.0 : textW + 24.0;
                  return Positioned(
                    left: dragLeft,
                    right: 0,
                    top: 0,
                    bottom: 0,
                    child: DeclarativePanelDragZone(
                      controller: widget.dragController,
                      cursor: value.text.isEmpty
                          ? SystemMouseCursors.text
                          : SystemMouseCursors.grab,
                      onTap: () {
                        widget.focusNode.requestFocus();
                        final len = widget.controller.text.length;
                        widget.controller.selection = TextSelection.collapsed(
                          offset: len,
                        );
                      },
                      child: const SizedBox.expand(),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  double _measureQueryWidth(
    String text,
    TextStyle style,
    TextDirection dir,
    TextScaler scaler,
  ) {
    if (text.isEmpty) return 0.0;
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: dir,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    return tp.width;
  }
}

class _SpotlightFieldGestures extends TextSelectionGestureDetectorBuilder {
  _SpotlightFieldGestures({required super.delegate});

  @override
  void onSingleTapUp(TapDragUpDetails details) {
    super.onSingleTapUp(details);
    editableText.requestKeyboard();
  }

  @override
  void onSecondaryTap() {}

  @override
  void onSecondaryTapDown(TapDownDetails details) {}
}
