import 'dart:async';

import 'package:denial_shell_kit/detached_run.dart';
import 'package:denial_shell_kit/kit_custom_modules.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../bar_button.dart';
import '../bar_icons.dart';
import '../bar_tokens.dart';
import '../bar_type.dart';
import 'mac_kit.dart' show macGreen, macOrange, macRed;

/// Waybar-compatible custom script bar module (`custom.<slug>`).
///
/// Periodically executes `def.command` via `runDetached`, parses plain-text or
/// Waybar JSON output via [parseCustomModuleOutput], and dispatches click,
/// middle-click, right-click, and scroll commands via
/// [spawnDetachedFireAndForget].
class CustomBarModulePill extends StatefulWidget {
  const CustomBarModulePill({
    required this.def,
    required this.ink,
    this.horizontal = true,
    this.crossExtent = BarTokens.height,
    super.key,
  });

  final KitCustomBarModuleDef def;
  final Color ink;
  final bool horizontal;
  final double crossExtent;

  @override
  State<CustomBarModulePill> createState() => _CustomBarModulePillState();
}

class _CustomBarModulePillState extends State<CustomBarModulePill> {
  KitCustomModuleOutput _output = const KitCustomModuleOutput();
  Timer? _timer;
  Timer? _postActionTimer;
  DateTime _lastScroll = DateTime(0);
  bool _running = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void didUpdateWidget(covariant CustomBarModulePill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.def.id != widget.def.id ||
        oldWidget.def.command != widget.def.command ||
        oldWidget.def.intervalSeconds != widget.def.intervalSeconds ||
        oldWidget.def.format != widget.def.format) {
      _generation++;
      _running = false;
      _timer?.cancel();
      _timer = null;
      _arm();
    }
  }

  @override
  void dispose() {
    _generation++;
    _timer?.cancel();
    _timer = null;
    _postActionTimer?.cancel();
    _postActionTimer = null;
    super.dispose();
  }

  void _arm() {
    final cmd = widget.def.command.trim();
    if (cmd.isEmpty) {
      _output = KitCustomModuleOutput(text: widget.def.label);
      return;
    }
    unawaited(_poll());
    final interval = widget.def.intervalSeconds;
    if (interval > 0) {
      _timer = Timer.periodic(
        Duration(seconds: interval.clamp(1, 3600)),
        (_) => unawaited(_poll()),
      );
    }
  }

  Future<void> _poll() async {
    final cmd = widget.def.command.trim();
    if (cmd.isEmpty || _running) return;
    _running = true;
    final generation = _generation;
    try {
      final res = await runDetached(
        'sh',
        <String>['-c', cmd],
        timeout: const Duration(seconds: 4),
        maxOutputBytes: 16384,
      );
      if (!mounted || generation != _generation) return;
      final parsed = parseCustomModuleOutput(res.stdout, widget.def.format);
      setState(() => _output = parsed);
    } on Object {
      // Keep prior output if transient execution fails.
    } finally {
      if (generation == _generation) {
        _running = false;
      }
    }
  }

  void _runAction(String command, {bool refreshAfter = false}) {
    final clean = command.trim();
    if (clean.isEmpty) return;
    unawaited(spawnDetachedFireAndForget('sh', <String>['-c', clean]));
    if (refreshAfter && widget.def.command.trim().isNotEmpty) {
      _postActionTimer?.cancel();
      _postActionTimer = Timer(const Duration(milliseconds: 220), () {
        if (mounted) unawaited(_poll());
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final def = widget.def;
    if (def.hideWhenEmpty && _output.isEmpty && def.command.trim().isNotEmpty) {
      return const SizedBox.shrink();
    }

    final rawBody = _output.isEmpty ? def.label : _output.text;
    final combined = '${def.prefix}$rawBody${def.suffix}';
    final truncated = combined.length <= def.maxLength
        ? combined
        : '${combined.substring(0, def.maxLength - 1)}…';

    final css = _output.cssClass.toLowerCase();
    final Color inkColor;
    if (css.contains('critical') || css.contains('error')) {
      inkColor = macRed;
    } else if (css.contains('warning')) {
      inkColor = macOrange;
    } else if (css.contains('active') || css.contains('good')) {
      inkColor = macGreen;
    } else if (def.accentRgb != null) {
      inkColor = Color(0xff000000 | def.accentRgb!);
    } else {
      inkColor = widget.ink;
    }

    final icon = def.showIcon ? _iconForName(def.iconName) : null;
    final tooltip = _output.tooltip.isNotEmpty ? _output.tooltip : def.label;
    final VoidCallback onPrimaryTap = def.onClickCommand.trim().isNotEmpty
        ? () => _runAction(def.onClickCommand, refreshAfter: true)
        : () => unawaited(_poll());
    final VoidCallback? onSecondaryTap = def.onRightClickCommand.trim().isNotEmpty
        ? () => _runAction(def.onRightClickCommand, refreshAfter: true)
        : null;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse &&
            (event.buttons & kMiddleMouseButton) != 0 &&
            def.onMiddleClickCommand.trim().isNotEmpty) {
          _runAction(def.onMiddleClickCommand, refreshAfter: true);
        }
      },
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent) return;
        final dy = event.scrollDelta.dy;
        if (dy == 0) return;
        final cmd = dy < 0 ? def.onScrollUpCommand : def.onScrollDownCommand;
        if (cmd.trim().isEmpty) return;
        final now = DateTime.now();
        if (now.difference(_lastScroll) < const Duration(milliseconds: 220)) {
          return;
        }
        _lastScroll = now;
        _runAction(cmd, refreshAfter: true);
      },
      child: widget.horizontal
          ? BarButton(
              ink: widget.ink,
              onTap: onPrimaryTap,
              onSecondaryTap: onSecondaryTap,
              tooltip: tooltip,
              padding: const EdgeInsets.symmetric(horizontal: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (icon != null) ...<Widget>[
                    BarGlyph(icon, size: 12.5, color: inkColor),
                    if (truncated.isNotEmpty) const SizedBox(width: 5),
                  ],
                  if (truncated.isNotEmpty)
                    Text(
                      truncated,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.caption.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: inkColor,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                ],
              ),
            )
          : BarButton(
              ink: widget.ink,
              width: widget.crossExtent,
              onTap: onPrimaryTap,
              onSecondaryTap: onSecondaryTap,
              tooltip: tooltip,
              padding: EdgeInsets.zero,
              child: icon != null
                  ? BarGlyph(icon, size: BarTokens.statusIconSize, color: inkColor)
                  : Text(
                      truncated.length <= 4
                          ? truncated
                          : truncated.substring(0, 4),
                      maxLines: 1,
                      style: BarType.caption.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: inkColor,
                      ),
                    ),
            ),
    );
  }

  static IconData? _iconForName(String? name) {
    if (name == null || name.trim().isEmpty) return null;
    final key = name.trim().toLowerCase();
    return switch (key) {
      'terminal' || 'cpu' => BarIcons.cpu,
      'wifi' => BarIcons.wifi,
      'bluetooth' => BarIcons.bluetooth,
      'volume' || 'speaker' || 'audio' => BarIcons.speaker3Fill,
      'battery' => BarIcons.batteryFull,
      'bolt' || 'power' || 'caffeine' => BarIcons.boltFill,
      'sun' || 'brightness' || 'weather' => BarIcons.sunMaxFill,
      'moon' => BarIcons.moonFill,
      'clock' || 'time' => BarIcons.clock,
      'timer' || 'stopwatch' => BarIcons.timer,
      'calendar' => BarIcons.calendar,
      'folder' || 'storage' => BarIcons.folder,
      'clipboard' => BarIcons.clipboard,
      'search' => BarIcons.search,
      'bell' || 'notifications' => BarIcons.bellFill,
      'play' || 'media' => BarIcons.playFill,
      'globe' || 'network' => BarIcons.globe,
      'lock' => BarIcons.lockFill,
      'gear' || 'settings' => BarIcons.gear,
      'display' || 'monitor' => BarIcons.display,
      'paintbrush' || 'color' => BarIcons.paintbrushFill,
      'trash' => BarIcons.trash,
      'doc' || 'note' => BarIcons.doc,
      _ => BarIcons.capsuleFill,
    };
  }
}
