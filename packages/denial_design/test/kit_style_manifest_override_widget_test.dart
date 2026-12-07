import 'package:denial_design/kit_style.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'kitStyle.preview(null) from LookPage.dispose does not clobber manifestOverride',
    (tester) async {
      final originalChosen = KitStyle.byId(kitStyle.chosen);
      addTearDown(() {
        kitStyle.preview(null);
        kitStyle.setManifestOverride(null);
        kitStyle.choose(originalChosen);
      });

      final jsShellStyle = KitStyle(
        KitLook.stored('script_override_demo', const <String, Object?>{
          'base': 'mac',
          'accent': '#ff4488',
        }),
      );
      kitStyle.setManifestOverride(jsShellStyle);
      expect(kitStyle.value.id, 'script_override_demo');

      // LookPage live edit previews another style, then disposes calling preview(null).
      kitStyle.preview(KitStyle.terminal);
      expect(kitStyle.value.id, KitStyle.terminal.id);

      kitStyle.preview(null);
      expect(kitStyle.value.id, 'script_override_demo');
      expect(kitStyle.manifestOverride?.id, 'script_override_demo');

      // Deactivating the JS shell restores the chosen look cleanly.
      kitStyle.setManifestOverride(null);
      expect(kitStyle.value.id, kitStyle.chosen);
    },
  );
}
