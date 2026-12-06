import 'dart:async';

import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Native `wallpaper.gallery` atom displaying local wallpaper thumbnails from
/// `localWallpaperSourceProvider` and switching active wallpaper + 26-role HCT
/// palette via `wallpaperControllerProvider` on click.
class ShellWallpaperGalleryAtom extends ConsumerStatefulWidget {
  const ShellWallpaperGalleryAtom({
    super.key,
    this.options = const <String, Object?>{},
    this.compact = false,
  });

  final Map<String, Object?> options;
  final bool compact;

  @override
  ConsumerState<ShellWallpaperGalleryAtom> createState() =>
      _ShellWallpaperGalleryAtomState();
}

class _ShellWallpaperGalleryAtomState
    extends ConsumerState<ShellWallpaperGalleryAtom> {
  List<WallpaperCandidate> _candidates = const <WallpaperCandidate>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCandidates());
  }

  Future<void> _loadCandidates() async {
    final maxItems = _optInt('maxItems', 9).clamp(2, 24);
    try {
      final source = ref.read(localWallpaperSourceProvider);
      final page = await source.search(
        WallpaperQuery(
          text: '',
          page: 1,
          limit: maxItems,
          targetPixelSize: const Size(320, 180),
        ),
      );
      if (mounted) {
        setState(() {
          _candidates = page.items;
          _loading = false;
        });
      }
    } on Object {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _applyCandidate(WallpaperCandidate candidate) async {
    final ctrl = ref.read(wallpaperControllerProvider.notifier);
    final res = candidate.resource ?? await ctrl.resolveCandidate(candidate);
    if (res != null) {
      ctrl.commitCandidate(
        candidate,
        res,
        revealOriginFraction: const Offset(0.5, 0.5),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final current = ref.watch(wallpaperControllerProvider).current;
    final cols = _optInt('columns', widget.compact ? 2 : 3).clamp(1, 6);
    final maxItems = _optInt('maxItems', widget.compact ? 4 : 9).clamp(1, 24);
    final aspect = _optDouble('aspectRatio', 16 / 10).clamp(0.8, 2.5).toDouble();
    final gap = _optDouble('gap', 6).clamp(2.0, 16.0).toDouble();
    final items = _candidates.take(maxItems).toList(growable: false);

    if (_loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'Loading wallpapers...',
          style: TextStyle(
            fontSize: 11.5,
            color: theme.colors.textSecondary,
            decoration: TextDecoration.none,
          ),
        ),
      );
    }

    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(
          'No local wallpapers found',
          style: TextStyle(
            fontSize: 11.5,
            color: theme.colors.textSecondary,
            decoration: TextDecoration.none,
          ),
        ),
      );
    }

    final rows = <List<WallpaperCandidate>>[];
    for (var i = 0; i < items.length; i += cols) {
      rows.add(items.sublist(i, (i + cols).clamp(0, items.length)));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var r = 0; r < rows.length; r++) ...<Widget>[
          if (r > 0) SizedBox(height: gap),
          Row(
            children: <Widget>[
              for (var c = 0; c < cols; c++) ...<Widget>[
                if (c > 0) SizedBox(width: gap),
                Expanded(
                  child: c < rows[r].length
                      ? _buildTile(
                          candidate: rows[r][c],
                          selected: rows[r][c].resource?.path == current.path,
                          accent: accent,
                          radius: style.corner(8),
                          aspect: aspect,
                          fallbackColor: theme.colors.textPrimary.withValues(
                            alpha: 0.08,
                          ),
                          hairline: theme.colors.hairline,
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildTile({
    required WallpaperCandidate candidate,
    required bool selected,
    required Color accent,
    required double radius,
    required double aspect,
    required Color fallbackColor,
    required Color hairline,
  }) {
    final imageProvider = wallpaperCandidateImageProvider(
      candidate,
      cacheHeight: 160,
    );
    return Pressable(
      onTap: () => unawaited(_applyCandidate(candidate)),
      scale: Pressable.small,
      shape: BorderRadius.circular(radius),
      child: AspectRatio(
        aspectRatio: aspect,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: selected ? accent : hairline,
              width: selected ? 2.0 : 0.8,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: imageProvider != null
              ? Image(
                  image: imageProvider,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => ColoredBox(color: fallbackColor),
                )
              : ColoredBox(color: fallbackColor),
        ),
      ),
    );
  }

  int _optInt(String key, int fallback) {
    final v = widget.options[key];
    return v is num && v.isFinite ? v.round() : fallback;
  }

  double _optDouble(String key, double fallback) {
    final v = widget.options[key];
    return v is num && v.isFinite ? v.toDouble() : fallback;
  }
}
