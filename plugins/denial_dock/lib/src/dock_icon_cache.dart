import 'package:denial_shell_kit/kit_cached_vector.dart';
import 'package:flutter/widgets.dart';

/// Convenience wrapper for square 2x supersampled Dock vector icons backed by
/// [KitCachedVector].
class DockCachedVectorIcon extends StatelessWidget {
  const DockCachedVectorIcon({
    required this.cacheKey,
    required this.size,
    required this.painter,
    super.key,
  });

  final Object cacheKey;
  final double size;
  final CustomPainter painter;

  @override
  Widget build(BuildContext context) => KitCachedVector(
    cacheKey: ('dock', cacheKey),
    width: size,
    height: size,
    painter: painter,
  );
}
