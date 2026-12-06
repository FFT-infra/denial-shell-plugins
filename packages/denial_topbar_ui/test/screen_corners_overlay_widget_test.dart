import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_topbar_ui/denial_topbar_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('ScreenCornersOverlay respects pure-data spec without presets', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: ScreenCornersOverlay(
          overrideSpec: ShellScreenCornersSpec(enabled: false, radius: 18),
        ),
      ),
    );
    expect(find.byType(IgnorePointer), findsNothing);

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: ScreenCornersOverlay(
          overrideSpec: ShellScreenCornersSpec(enabled: true, radius: 18),
        ),
      ),
    );
    expect(find.byType(IgnorePointer), findsOneWidget);
    expect(find.byType(CustomPaint), findsOneWidget);
  });
}
