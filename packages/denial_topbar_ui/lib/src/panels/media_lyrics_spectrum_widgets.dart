import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:denial_services/shell_data_bus.dart';
import 'package:flutter/widgets.dart';

import '../shell_media_spectrum_atoms.dart';
import '../surface/desktop_visibility_gate.dart';

/// Desktop and Control Centre Lyrics widget backed by [ShellDataBus] `lyrics`
/// and `media` topics, pausing updates cleanly when occluded.
class LyricsWidgetCard extends StatefulWidget {
  const LyricsWidgetCard({
    required this.size,
    this.options = const <String, Object?>{},
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;

  @override
  State<LyricsWidgetCard> createState() => _LyricsWidgetCardState();
}

class _LyricsWidgetCardState extends State<LyricsWidgetCard> {
  ShellBusSubscription? _sub;
  bool _occluded = false;
  String _line = '';
  String _translation = '';
  String _title = '';

  @override
  void initState() {
    super.initState();
    _readBus();
    _syncSub();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextOccluded =
        DesktopVisibilityScope.maybeOf(context)?.occluded ?? false;
    if (nextOccluded != _occluded) {
      _occluded = nextOccluded;
      _syncSub();
      if (!_occluded && mounted) {
        setState(_readBus);
      }
    }
  }

  void _readBus() {
    final lyrics = shellDataBus.readTopic('lyrics');
    final media = shellDataBus.readTopic('media');
    _line = (lyrics['line'] ?? lyrics['text'] ?? '').toString().trim();
    _translation = (lyrics['translation'] ?? '').toString().trim();
    _title = (media['title'] ?? '').toString().trim();
  }

  void _syncSub() {
    if (_occluded) {
      _sub?.cancel();
      _sub = null;
      return;
    }
    _sub ??= shellDataBus.subscribe(
      const <String>['lyrics', 'media'],
      () {
        if (mounted && !_occluded) setState(_readBus);
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    final showTrans = widget.options['showTranslation'] != false;
    final fontSize = ((widget.options['fontSize'] as num?)?.toDouble() ?? 14.0)
        .clamp(11.0, 22.0);
    final hasLine = _line.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          if (_title.isNotEmpty) ...<Widget>[
            Text(
              _title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KitTypography.caption.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
            const SizedBox(height: 6),
          ],
          Text(
            hasLine ? _line : (zh ? '暂无歌词' : 'No Lyrics Playing'),
            maxLines: widget.size == KitWidgetSize.large ? 4 : 2,
            overflow: TextOverflow.ellipsis,
            style: KitTypography.title.copyWith(
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              color: hasLine
                  ? theme.colors.textPrimary
                  : theme.colors.textSecondary,
            ),
          ),
          if (showTrans && _translation.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              _translation,
              maxLines: widget.size == KitWidgetSize.large ? 3 : 1,
              overflow: TextOverflow.ellipsis,
              style: KitTypography.caption.copyWith(
                fontSize: (fontSize - 2).clamp(10.0, 18.0),
                color: theme.colors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Desktop and Control Centre audio spectrum visualizer widget backed by
/// [ShellMediaSpectrumAtom].
class SpectrumWidgetCard extends StatelessWidget {
  const SpectrumWidgetCard({
    required this.size,
    this.options = const <String, Object?>{},
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: ShellMediaSpectrumAtom(
        radial: size == KitWidgetSize.small,
        options: options,
        compact: size == KitWidgetSize.small,
      ),
    );
  }
}
