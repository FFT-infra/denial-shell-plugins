import 'package:denial_shell_kit/detached_run.dart';

/// Screenshot and colour-pick helpers.
///
/// Denial's own screenshot flow lives behind
/// `SystemActionsService.takeScreenshot`, which the compositor already
/// implements. A colour pick has no SDK surface, so this runs the standard
/// Wayland pair: `slurp -p` reports one point and `grim -g` grabs that single
/// pixel, which `magick` turns into a hex value and `wl-copy` puts on the
/// clipboard via atomic portal and pixel-sampling helpers.
abstract final class ScreenTools {
  static Future<void> pickColor() async {
    const script =
        'p=\$(slurp -p) || exit 1; '
        'hex=\$(grim -g "\$p" -t ppm - 2>/dev/null '
        '| magick - -format "%[hex:p{0,0}]" info:-) || exit 1; '
        'printf "#%s" "\$hex" | wl-copy';
    await _run(script);
  }

  /// Captures a user-selected screen region, saves to ~/Pictures/Screenshots,
  /// and copies the PNG to the Wayland clipboard.
  static Future<void> captureRegion() async {
    const script =
        'g=\$(slurp) || exit 1; '
        'dir="\$HOME/Pictures/Screenshots"; mkdir -p "\$dir"; '
        'f="\$dir/screenshot-\$(date +%Y%m%d-%H%M%S).png"; '
        'grim -g "\$g" "\$f" && wl-copy -t image/png < "\$f"';
    await _run(script);
  }

  /// Captures the full screen, saves to ~/Pictures/Screenshots, and copies
  /// the PNG to the Wayland clipboard.
  static Future<void> captureFull() async {
    const script =
        'dir="\$HOME/Pictures/Screenshots"; mkdir -p "\$dir"; '
        'f="\$dir/screenshot-\$(date +%Y%m%d-%H%M%S).png"; '
        'grim "\$f" && wl-copy -t image/png < "\$f"';
    await _run(script);
  }

  /// Captures the full screen after [seconds] delay (clamped 1..15s).
  static Future<void> captureDelayed(int seconds) async {
    final s = seconds.clamp(1, 15);
    final script =
        'sleep $s; '
        'dir="\$HOME/Pictures/Screenshots"; mkdir -p "\$dir"; '
        'f="\$dir/screenshot-\$(date +%Y%m%d-%H%M%S).png"; '
        'grim "\$f" && wl-copy -t image/png < "\$f"';
    await _run(script);
  }

  static Future<void> _run(String script) async {
    // A host without grim/slurp simply gets no pick; the menu row stays
    // available so a missing tool is not mistaken for a dead command.
    await runDetached('sh', <String>['-c', script]);
  }
}
