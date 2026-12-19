import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/rendering.dart'
    show BackdropCell, BackdropSample;
import 'package:denial_topbar_ui/src/surface/bar_backdrop_live_sampler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Denial 0.7.5 live BackdropSampler adapters', () {
    test('uncovered or null samples return null so wallpaper fallback runs', () {
      expect(liveBackdropToBarSample(null), isNull);
      final empty = BackdropSample(
        columns: 2,
        rows: 1,
        cells: const <BackdropCell>[BackdropCell.none, BackdropCell.none],
      );
      expect(liveBackdropToBarSample(empty), isNull);
      expect(resolveLiveBackdropInk(empty, previousInk: null), isNull);
    });

    test('converts bright and dark linear cells into sRGB bar samples', () {
      final dark = BackdropSample(
        columns: 2,
        rows: 1,
        cells: const <BackdropCell>[
          BackdropCell(0.01, 0.01, 0.02, 1.0),
          BackdropCell(0.01, 0.01, 0.02, 1.0),
        ],
      );
      final darkSample = liveBackdropToBarSample(dark);
      expect(darkSample, isNotNull);
      expect(darkSample!.valid, isTrue);
      expect(darkSample.red, lessThan(40));
      expect(
        resolveLiveBackdropInk(dark, previousInk: null),
        const Color(0xffffffff),
      );

      final bright = BackdropSample(
        columns: 2,
        rows: 1,
        cells: const <BackdropCell>[
          BackdropCell(0.85, 0.85, 0.85, 1.0),
          BackdropCell(0.85, 0.85, 0.85, 1.0),
        ],
      );
      final brightSample = liveBackdropToBarSample(bright);
      expect(brightSample, isNotNull);
      expect(brightSample!.red, greaterThan(220));
      expect(
        resolveLiveBackdropInk(bright, previousInk: null),
        const Color(0xff000000),
      );
    });

    test('busy alternating cells elevate detail and hysteresis avoids flicker', () {
      final busy = BackdropSample(
        columns: 4,
        rows: 1,
        cells: const <BackdropCell>[
          BackdropCell(0.02, 0.02, 0.02, 1.0),
          BackdropCell(0.82, 0.82, 0.82, 1.0),
          BackdropCell(0.02, 0.02, 0.02, 1.0),
          BackdropCell(0.82, 0.82, 0.82, 1.0),
        ],
      );
      final sample = liveBackdropToBarSample(busy);
      expect(sample, isNotNull);
      expect(sample!.detail, greaterThan(8.0));

      // Mid-tone around equal WCAG contrast (~0.18 linear luminance): holding
      // previousInk keeps ink steady instead of flipping back and forth.
      final mid = BackdropSample(
        columns: 2,
        rows: 1,
        cells: const <BackdropCell>[
          BackdropCell(0.18, 0.18, 0.18, 1.0),
          BackdropCell(0.18, 0.18, 0.18, 1.0),
        ],
      );
      expect(
        resolveLiveBackdropInk(mid, previousInk: const Color(0xffffffff)),
        const Color(0xffffffff),
      );
      expect(
        resolveLiveBackdropInk(mid, previousInk: const Color(0xff000000)),
        const Color(0xff000000),
      );
    });

    test('quantizeLiveBackdropSignature ignores sub-pixel jitter', () {
      final a = liveBackdropToBarSample(
        BackdropSample(
          columns: 1,
          rows: 1,
          cells: const <BackdropCell>[BackdropCell(0.500, 0.500, 0.500, 1.0)],
        ),
      );
      final b = liveBackdropToBarSample(
        BackdropSample(
          columns: 1,
          rows: 1,
          cells: const <BackdropCell>[BackdropCell(0.503, 0.502, 0.501, 1.0)],
        ),
      );
      final c = liveBackdropToBarSample(
        BackdropSample(
          columns: 1,
          rows: 1,
          cells: const <BackdropCell>[BackdropCell(0.10, 0.10, 0.10, 1.0)],
        ),
      );
      expect(
        quantizeLiveBackdropSignature(a, const Color(0xff000000)),
        quantizeLiveBackdropSignature(b, const Color(0xff000000)),
      );
      expect(
        quantizeLiveBackdropSignature(a, const Color(0xff000000)),
        isNot(quantizeLiveBackdropSignature(c, const Color(0xffffffff))),
      );
    });

    testWidgets('LiveEdgeBackdropProbe and LiveBarBackdropSampler toggle cleanly', (
      tester,
    ) async {
      LiveBarBackdropUpdate? received;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            children: <Widget>[
              LiveEdgeBackdropProbe.positioned(
                enabled: false,
                side: PanelEdge.top,
                thickness: 28,
                onChanged: (u) => received = u,
              ),
              LiveBarBackdropSampler(
                enabled: true,
                horizontal: true,
                builder: (_, sample, _, _) =>
                    Text(sample == null ? 'fallback' : 'live'),
              ),
            ],
          ),
        ),
      );
      expect(find.text('fallback'), findsOneWidget);
      expect(received, isNull);
    });
  });
}
