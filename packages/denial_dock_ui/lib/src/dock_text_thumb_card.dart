import 'package:flutter/widgets.dart';

/// macOS-style miniature white document page showing actual opening lines of a
/// text or source file, with a crisp extension tag at the foot.
class DockTextPreviewCard extends StatelessWidget {
  const DockTextPreviewCard({
    required this.snippet,
    required this.extension,
    required this.size,
    super.key,
  });

  final String snippet;
  final String extension;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fontSize = (size * 0.085).clamp(3.8, 7.5);
    final pad = (size * 0.10).clamp(3.0, 7.0);
    final badge = extension.trim().toUpperCase();
    return ExcludeSemantics(
      child: ColoredBox(
        color: const Color(0xFFFCFCFD),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(pad, pad, pad, pad * 1.4),
            child: Text(
              snippet,
              maxLines: 8,
              overflow: TextOverflow.fade,
              softWrap: false,
              style: TextStyle(
                fontSize: fontSize,
                height: 1.28,
                color: const Color(0xFF26262B),
                fontWeight: FontWeight.w400,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          if (size >= 24 && badge.isNotEmpty && badge.length <= 5)
            Positioned(
              left: 0,
              right: 0,
              bottom: (size * 0.06).clamp(2.0, 5.0),
              child: Center(
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: (size * 0.07).clamp(3.0, 6.0),
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE9ECF2),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    badge,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: (size * 0.11).clamp(5.0, 9.0),
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                      color: const Color(0xFF525866),
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      ),
    );
  }
}
