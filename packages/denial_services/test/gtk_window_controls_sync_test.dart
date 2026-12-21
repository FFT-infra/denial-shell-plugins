import 'dart:io';

import 'package:denial_design/kit_window_frame_spec.dart';
import 'package:denial_services/gtk_window_controls_sync.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('gtk_window_controls_sync_test: $message');
  }
}

void main() {
  final root = Directory.systemTemp.createTempSync('denial_gtk_wc_test_');
  try {
    final sync = GtkWindowControlsSync(configHome: root, runGsettings: false);

    // 1. Seed pre-existing user CSS in gtk-4.0/gtk.css to verify zero clobber.
    const userCss = '/* my custom rule */\nwindow { font-size: 13px; }\n';
    sync.gtk4CssFile
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(userCss);

    // 2. Enabling with macOS traffic lights injects fenced CSS into gtk3 & gtk4.
    sync.sync(enabled: true, spec: KitWindowFrameSpec.macos);
    _expect(
      sync.gtk3CssFile.existsSync() &&
          sync.gtk3CssFile.readAsStringSync().contains('#ff5f57') &&
          sync.gtk4CssFile.readAsStringSync().contains('/* my custom rule */') &&
          sync.gtk4CssFile.readAsStringSync().contains('windowcontrols'),
      'injects GTK3 macOS traffic-light CSS and GTK4 duplicate-controls suppression while preserving user CSS',
    );

    // 3. Re-applying is strictly idempotent.
    final snap4 = sync.gtk4CssFile.readAsStringSync();
    sync.sync(enabled: true, spec: KitWindowFrameSpec.macos);
    _expect(
      sync.gtk4CssFile.readAsStringSync() == snap4,
      'repeated traffic-light injection is idempotent',
    );

    // 4. Switching to Windows 11 removes our fenced block cleanly and restores user CSS.
    sync.sync(enabled: true, spec: KitWindowFrameSpec.windows);
    _expect(
      !sync.gtk3CssFile.existsSync() &&
          sync.gtk4CssFile.readAsStringSync() == userCss,
      'switching to non-traffic-light frame strips fenced block and restores user CSS byte-for-byte',
    );

    // 5. Button-layout formatting matches left vs right window specs.
    _expect(
      gtkButtonLayoutForSpec(KitWindowFrameSpec.macos) ==
          'close,minimize,maximize:',
      'macOS uses left-side close,minimize,maximize:',
    );
    _expect(
      gtkButtonLayoutForSpec(KitWindowFrameSpec.windows) ==
          ':minimize,maximize,close',
      'Windows uses right-side :minimize,maximize,close',
    );

    stdout.writeln('All gtk_window_controls_sync_test cases passed.');
  } finally {
    root.deleteSync(recursive: true);
  }
}
