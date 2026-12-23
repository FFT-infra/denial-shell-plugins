@Plugin()
library;

import 'package:denial_flutter_sdk/window_frames.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellNativeExtension, registerCoreShellManifests, shellNativeExtensions;
import 'package:denial_module_engine/shell_native_ui_extensions.dart'
    show shellNativeWindowFrames;
import 'package:denial_sdk/composition.dart';
import 'package:denial_window_frame_ui/denial_window_frame_ui.dart'
    show ShellPersonaFrameReach, ShellPersonaWindowFrame;
import 'package:flutter/widgets.dart';

/// Optional persona-adaptive decorated window frame plugin (`ShellWindowFrame`):
/// macOS traffic lights, Windows 11 Fluent caption bar, or Omarchy monochrome
/// tiling chrome, switching live alongside the active `denial_shell` preset.
///
/// Split out of `plugins/denial_shell` so default installs never modify window
/// borders and remain compatible with Denial's built-in window frames or the
/// official `denial_window_frames` plugin. Depends only on the lightweight
/// `denial_window_frame_ui` package rather than the full `denial_topbar_ui`
/// shell or desktop UI packs.
@Provides(ShellWindowFrame)
final class DenialShellWindowFrame implements ShellWindowFrame {
  const DenialShellWindowFrame({
    this.nativeExtensions = const <ShellNativeExtension>[],
  });

  final List<ShellNativeExtension> nativeExtensions;

  static const double titleBarHeight = 36.0;
  static const double border = 1.0;
  static const double resizeReach = 12.0;

  @override
  DenialWindowFrameMargins get margins => const DenialWindowFrameMargins(
    left: border,
    top: titleBarHeight,
    right: border,
    bottom: border,
  );

  @override
  DenialWindowFrameMargins get maximizedMargins =>
      const DenialWindowFrameMargins(top: titleBarHeight);

  @override
  DenialWindowFrameMargins get reach => const DenialWindowFrameMargins(
    left: resizeReach,
    top: resizeReach,
    right: resizeReach,
    bottom: resizeReach,
  );

  @override
  Widget build(BuildContext context, {required ShellWindowFrameContext frame}) {
    registerCoreShellManifests();
    if (nativeExtensions.isNotEmpty) {
      shellNativeExtensions.registerAll(nativeExtensions);
    }
    shellNativeExtensions.applyAll();
    return ShellPersonaWindowFrame(
      frame: frame,
      customFrameListenable: shellNativeWindowFrames,
      customFrameLookup: (specId) {
        final entry = shellNativeWindowFrames.entryFor(specId);
        if (entry == null) return null;
        return (
          builder: entry.builder,
          includeDefaultResizeZones: entry.includeDefaultResizeZones,
        );
      },
    );
  }

  @override
  Widget buildReach(
    BuildContext context, {
    required ShellWindowFrameContext frame,
  }) => ShellPersonaFrameReach(frame: frame);
}
