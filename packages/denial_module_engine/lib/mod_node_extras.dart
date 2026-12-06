/// Rich declarative node widgets (`ui.markdown`, `ui.select`) for
/// `KitModRenderer`, keeping `mod_renderer.dart` and `mod_node_controls.dart`
/// crisp and below the 800-line ceiling.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/shell_action_envelope.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'mod_actions.dart';
import 'mod_eval.dart';
import 'mod_registry.dart';
import 'mod_schema.dart';

/// Builds a [KitModNodeKind.markdown] rich-text block supporting headings,
/// bullet/ordered lists, quotes, fenced code blocks, dividers, bold/italic/code
/// inline spans, and clickable `[text](url)` links.
Widget buildKitModMarkdown(
  BuildContext context, {
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Color fg,
  required bool isBar,
}) {
  final style = KitStyle.of(context);
  final theme = context.shellTheme;
  final accent = style.accent(theme);
  final localized = kitIsChinese(context) && node.zhText.isNotEmpty
      ? node.zhText
      : node.text;
  final source = evalKitModTemplate(localized, ctx);
  if (source.trim().isEmpty) return const SizedBox.shrink();

  final baseSize = (node.fontSize ?? (isBar ? 12.0 : 13.0)) * style.fontScale;
  final blocks = _parseMarkdownBlocks(source);
  final widgets = <Widget>[];

  for (final blk in blocks) {
    switch (blk.kind) {
      case _MdBlockKind.divider:
        widgets.add(
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(vertical: 4),
            color: fg.withValues(alpha: 0.14),
          ),
        );
      case _MdBlockKind.codeBlock:
        widgets.add(
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: theme.colors.textPrimary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(style.corner(8)),
              border: Border.all(
                color: theme.colors.textPrimary.withValues(alpha: 0.12),
                width: 0.7,
              ),
            ),
            child: Text(
              blk.text,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: baseSize * 0.90,
                color: fg,
                decoration: TextDecoration.none,
                height: 1.35,
              ),
            ),
          ),
        );
      case _MdBlockKind.quote:
        widgets.add(
          Container(
            padding: const EdgeInsets.only(left: 10, top: 2, bottom: 2),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(color: accent.withValues(alpha: 0.72), width: 3),
              ),
            ),
            child: RichText(
              text: TextSpan(
                children: _parseInlineSpans(
                  blk.text,
                  baseSize: baseSize,
                  fg: fg.withValues(alpha: 0.85),
                  accent: accent,
                ),
              ),
            ),
          ),
        );
      case _MdBlockKind.heading:
        final scale = blk.level == 1
            ? 1.35
            : (blk.level == 2 ? 1.18 : 1.08);
        widgets.add(
          RichText(
            text: TextSpan(
              children: _parseInlineSpans(
                blk.text,
                baseSize: baseSize * scale,
                weight: FontWeight.w700,
                fg: fg,
                accent: accent,
              ),
            ),
          ),
        );
      case _MdBlockKind.listItem:
        widgets.add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                blk.prefix.isEmpty ? '  ' : '${blk.prefix} ',
                style: TextStyle(
                  fontSize: baseSize,
                  color: accent,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.none,
                ),
              ),
              Expanded(
                child: RichText(
                  text: TextSpan(
                    children: _parseInlineSpans(
                      blk.text,
                      baseSize: baseSize,
                      fg: fg,
                      accent: accent,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      case _MdBlockKind.paragraph:
        widgets.add(
          RichText(
            text: TextSpan(
              children: _parseInlineSpans(
                blk.text,
                baseSize: baseSize,
                fg: fg,
                accent: accent,
              ),
            ),
          ),
        );
    }
  }

  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      for (var i = 0; i < widgets.length; i++) ...<Widget>[
        if (i > 0) SizedBox(height: node.gap > 0 ? node.gap : 5),
        widgets[i],
      ],
    ],
  );
}

enum _MdBlockKind { paragraph, heading, listItem, quote, codeBlock, divider }

class _MdBlock {
  const _MdBlock(this.kind, this.text, {this.level = 0, this.prefix = ''});
  final _MdBlockKind kind;
  final String text;
  final int level;
  final String prefix;
}

List<_MdBlock> _parseMarkdownBlocks(String src) {
  final lines = src.replaceAll('\r\n', '\n').split('\n');
  final blocks = <_MdBlock>[];
  var inCode = false;
  final codeBuf = StringBuffer();

  for (final raw in lines) {
    final trimmed = raw.trimRight();
    if (trimmed.startsWith('```')) {
      if (!inCode) {
        inCode = true;
        codeBuf.clear();
      } else {
        inCode = false;
        blocks.add(_MdBlock(_MdBlockKind.codeBlock, codeBuf.toString().trimRight()));
      }
      continue;
    }
    if (inCode) {
      codeBuf.writeln(raw);
      continue;
    }
    final t = trimmed.trim();
    if (t.isEmpty) continue;
    if (t == '---' || t == '***') {
      blocks.add(const _MdBlock(_MdBlockKind.divider, ''));
      continue;
    }
    if (t.startsWith('### ')) {
      blocks.add(_MdBlock(_MdBlockKind.heading, t.substring(4), level: 3));
    } else if (t.startsWith('## ')) {
      blocks.add(_MdBlock(_MdBlockKind.heading, t.substring(3), level: 2));
    } else if (t.startsWith('# ')) {
      blocks.add(_MdBlock(_MdBlockKind.heading, t.substring(2), level: 1));
    } else if (t.startsWith('> ')) {
      blocks.add(_MdBlock(_MdBlockKind.quote, t.substring(2)));
    } else if (t.startsWith('- ') || t.startsWith('* ')) {
      blocks.add(_MdBlock(_MdBlockKind.listItem, t.substring(2), prefix: '-'));
    } else {
      final numMatch = RegExp(r'^(\d+\.)\s+(.*)$').firstMatch(t);
      if (numMatch != null) {
        blocks.add(
          _MdBlock(
            _MdBlockKind.listItem,
            numMatch.group(2)!,
            prefix: numMatch.group(1)!,
          ),
        );
      } else {
        blocks.add(_MdBlock(_MdBlockKind.paragraph, t));
      }
    }
  }
  if (inCode && codeBuf.isNotEmpty) {
    blocks.add(_MdBlock(_MdBlockKind.codeBlock, codeBuf.toString().trimRight()));
  }
  return blocks;
}

List<InlineSpan> _parseInlineSpans(
  String text, {
  required double baseSize,
  required Color fg,
  required Color accent,
  FontWeight weight = FontWeight.w400,
}) {
  final spans = <InlineSpan>[];
  final tokenRe = RegExp(
    r'(\*\*[^*]+\*\*|`[^`]+`|\[[^\]]+\]\([^\)]+\)|\*[^*]+\*)',
  );
  var cursor = 0;
  for (final m in tokenRe.allMatches(text)) {
    if (m.start > cursor) {
      spans.add(
        TextSpan(
          text: text.substring(cursor, m.start),
          style: TextStyle(
            fontSize: baseSize,
            fontWeight: weight,
            color: fg,
            decoration: TextDecoration.none,
          ),
        ),
      );
    }
    final tok = m.group(0)!;
    if (tok.startsWith('**') && tok.endsWith('**')) {
      spans.add(
        TextSpan(
          text: tok.substring(2, tok.length - 2),
          style: TextStyle(
            fontSize: baseSize,
            fontWeight: FontWeight.w700,
            color: fg,
            decoration: TextDecoration.none,
          ),
        ),
      );
    } else if (tok.startsWith('`') && tok.endsWith('`')) {
      spans.add(
        TextSpan(
          text: tok.substring(1, tok.length - 1),
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: baseSize * 0.92,
            color: accent,
            backgroundColor: fg.withValues(alpha: 0.10),
            decoration: TextDecoration.none,
          ),
        ),
      );
    } else if (tok.startsWith('[')) {
      final lm = RegExp(r'^\[([^\]]+)\]\(([^\)]+)\)$').firstMatch(tok);
      final label = lm?.group(1) ?? tok;
      final url = lm?.group(2) ?? '';
      spans.add(
        TextSpan(
          text: label,
          style: TextStyle(
            fontSize: baseSize,
            fontWeight: FontWeight.w500,
            color: accent,
            decoration: TextDecoration.underline,
          ),
          recognizer: url.isNotEmpty
              ? (TapGestureRecognizer()
                  ..onTap = () => unawaited(
                    shellActions.dispatch(
                      ShellActionEnvelope(
                        id: 'system.open_url',
                        params: <String, Object?>{'url': url},
                      ),
                    ),
                  ))
              : null,
        ),
      );
    } else if (tok.startsWith('*') && tok.endsWith('*')) {
      spans.add(
        TextSpan(
          text: tok.substring(1, tok.length - 1),
          style: TextStyle(
            fontSize: baseSize,
            fontStyle: FontStyle.italic,
            fontWeight: weight,
            color: fg,
            decoration: TextDecoration.none,
          ),
        ),
      );
    }
    cursor = m.end;
  }
  if (cursor < text.length) {
    spans.add(
      TextSpan(
        text: text.substring(cursor),
        style: TextStyle(
          fontSize: baseSize,
          fontWeight: weight,
          color: fg,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
  return spans;
}

/// Builds a [KitModNodeKind.select] dropdown control emitting `{value, label,
/// index}` into `onChanged` and state key.
Widget buildKitModSelect(
  BuildContext context, {
  required KitModSpec spec,
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Color fg,
  required bool interactive,
  required ValueChanged<String>? onSelectNode,
  required String surfaceId,
  required String outputName,
  required int? monitorId,
}) => _KitModSelectControl(
  spec: spec,
  node: node,
  ctx: ctx,
  fg: fg,
  interactive: interactive,
  onSelectNode: onSelectNode,
  surfaceId: surfaceId,
  outputName: outputName,
  monitorId: monitorId,
);

class _KitModSelectControl extends StatefulWidget {
  const _KitModSelectControl({
    required this.spec,
    required this.node,
    required this.ctx,
    required this.fg,
    required this.interactive,
    required this.onSelectNode,
    required this.surfaceId,
    required this.outputName,
    required this.monitorId,
  });

  final KitModSpec spec;
  final KitModNode node;
  final Map<String, Object?> ctx;
  final Color fg;
  final bool interactive;
  final ValueChanged<String>? onSelectNode;
  final String surfaceId;
  final String outputName;
  final int? monitorId;

  @override
  State<_KitModSelectControl> createState() => _KitModSelectControlState();
}

class _KitModSelectControlState extends State<_KitModSelectControl> {
  OverlayEntry? _entry;

  @override
  void dispose() {
    _entry?.remove();
    _entry = null;
    super.dispose();
  }

  String _stateKey() => widget.node.valueExpr.trim().isNotEmpty
      ? widget.node.valueExpr.trim().replaceFirst(RegExp(r'^state\.'), '')
      : '${widget.node.id}_selected';

  void _openMenu(List<Map<String, Object?>> opts, String activeValue) {
    _entry?.remove();
    _entry = null;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    final box = context.findRenderObject() as RenderBox?;
    if (overlay == null || box == null || !box.hasSize || opts.isEmpty) return;

    final origin = box.localToGlobal(Offset.zero);
    final zh = kitIsChinese(context);
    late OverlayEntry nextEntry;
    nextEntry = OverlayEntry(
      builder: (overlayCtx) {
        final theme = overlayCtx.shellTheme;
        final style = KitStyle.of(overlayCtx);
        final accent = style.accent(theme);
        final screen = MediaQuery.sizeOf(overlayCtx);
        final w = math.max(150.0, box.size.width);
        final left = origin.dx.clamp(8.0, math.max(8.0, screen.width - w - 8.0)).toDouble();
        final top = (origin.dy + box.size.height + 4)
            .clamp(8.0, math.max(8.0, screen.height - 220.0))
            .toDouble();
        return Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  nextEntry.remove();
                  _entry = null;
                },
                child: const SizedBox.expand(),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              width: w,
              child: Container(
                constraints: const BoxConstraints(maxHeight: 220),
                padding: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  color: theme.colors.panelBackground.withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(style.corner(10)),
                  border: Border.all(
                    color: theme.colors.textPrimary.withValues(alpha: 0.14),
                  ),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (var i = 0; i < opts.length; i++)
                        () {
                          final o = opts[i];
                          final val = (o['value'] ?? o['label'] ?? '$i').toString();
                          final lbl = (zh && o['zhLabel'] is String
                                  ? o['zhLabel']
                                  : (o['label'] ?? val))
                              .toString();
                          final selected = val == activeValue;
                          return Pressable(
                            onTap: () {
                              nextEntry.remove();
                              _entry = null;
                              kitModules.setStateKey(widget.spec.id, _stateKey(), val);
                              if (widget.node.onChanged != null &&
                                  widget.node.onChanged!.isActive) {
                                final payload = <String, Object?>{
                                  'value': val,
                                  'label': lbl,
                                  'index': i,
                                };
                                unawaited(
                                  runKitModAction(
                                    context,
                                    widget.spec,
                                    widget.node.onChanged,
                                    evalContext: widget.ctx,
                                    newValue: payload,
                                    surfaceId: widget.surfaceId.isNotEmpty
                                        ? widget.surfaceId
                                        : null,
                                    outputName: widget.outputName.isNotEmpty
                                        ? widget.outputName
                                        : null,
                                    monitorId: widget.monitorId,
                                  ),
                                );
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              color: selected
                                  ? accent.withValues(alpha: 0.16)
                                  : null,
                              child: Text(
                                lbl,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5 * style.fontScale,
                                  fontWeight:
                                      selected ? FontWeight.w600 : FontWeight.w400,
                                  color: selected ? accent : theme.colors.textPrimary,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ),
                          );
                        }(),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    _entry = nextEntry;
    overlay.insert(nextEntry);
  }

  @override
  Widget build(BuildContext context) {
    final style = KitStyle.of(context);
    final theme = context.shellTheme;
    final opts = widget.node.options;
    final stored = kitModules.stateFor(widget.spec)[_stateKey()]?.toString();
    final activeVal = stored ??
        (widget.node.selectedValue.isNotEmpty
            ? widget.node.selectedValue
            : (opts.isNotEmpty ? (opts.first['value'] ?? '').toString() : ''));
    final zh = kitIsChinese(context);
    var activeLabel = widget.node.placeholder.isNotEmpty
        ? evalKitModTemplate(widget.node.placeholder, widget.ctx)
        : (activeVal.isNotEmpty ? activeVal : 'Select');
    for (final o in opts) {
      if ((o['value'] ?? '').toString() == activeVal) {
        activeLabel = (zh && o['zhLabel'] is String
                ? o['zhLabel']
                : (o['label'] ?? activeVal))
            .toString();
        break;
      }
    }
    return Pressable(
      onTap: widget.onSelectNode != null
          ? () => widget.onSelectNode!(widget.node.id)
          : (widget.interactive ? () => _openMenu(opts, activeVal) : null),
      shape: BorderRadius.circular(style.corner(widget.node.radius ?? 9)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colors.textPrimary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(
            style.corner(widget.node.radius ?? 9),
          ),
          border: Border.all(
            color: theme.colors.textPrimary.withValues(alpha: 0.14),
            width: 0.85,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Flexible(
              child: Text(
                activeLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: (widget.node.fontSize ?? 12.5) * style.fontScale,
                  color: widget.fg,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              KitIcons.chevronDown,
              size: 12,
              color: widget.fg.withValues(alpha: 0.72),
            ),
          ],
        ),
      ),
    );
  }
}

/// Renders the fallback label for an unregistered [KitModNodeKind.atom] node.
Widget buildKitModAtomFallback(KitModNode node, String? metaIcon, Color fg) =>
    Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(kitIconForName(metaIcon ?? node.icon), size: 14, color: fg),
        const SizedBox(width: 6),
        Text(
          node.atomId.isEmpty ? 'atom' : node.atomId,
          style: TextStyle(
            fontSize: 12,
            color: fg,
            decoration: TextDecoration.none,
          ),
        ),
      ],
    );

/// Renders the trigger content for a [KitModNodeKind.popover] node.
Widget buildKitModPopoverTrigger(
  BuildContext context, {
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Color fg,
  required double fontScale,
  required FontWeight? resolvedWeight,
  required Widget Function(BuildContext, KitModNode, Map<String, Object?>)
  buildNode,
}) => node.children.isNotEmpty
    ? Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < node.children.length; i++) ...<Widget>[
            if (i > 0 && node.gap > 0) SizedBox(width: node.gap),
            buildNode(context, node.children[i], ctx),
          ],
        ],
      )
    : Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (node.icon.isNotEmpty) ...<Widget>[
            Icon(kitIconForName(node.icon), size: 14, color: fg),
            if (node.text.isNotEmpty) const SizedBox(width: 5),
          ],
          if (node.text.isNotEmpty)
            Text(
              evalKitModTemplate(node.text, ctx),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: (node.fontSize ?? 12.0) * fontScale,
                fontWeight: resolvedWeight,
                color: fg,
                decoration: TextDecoration.none,
              ),
            ),
        ],
      );
