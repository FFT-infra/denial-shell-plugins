import 'dart:io';

void _expect(bool ok, String msg) {
  if (!ok) {
    throw StateError('popup_barrier_leak_regression_test failed: $msg');
  }
}

String _read(String relativeToTopbarUi) {
  final file = File(relativeToTopbarUi);
  _expect(file.existsSync(), 'Expected file to exist: $relativeToTopbarUi');
  return file.readAsStringSync();
}

void main() {
  // 1. Dux OSD & notification toasts must render directly in aboveWindows
  //    with tight ShellInputRegions (never via ShellPopupHost, whose barrier
  //    GestureDetector is full-screen opaque) and must not misfire on startup
  //    hydration before audio/mic providers settle.
  final duxOsdSrc = _read('../../packs/dux_shell/lib/src/dux_osd.dart');
  final duxManifestSrc = _read('../../packs/dux_shell/lib/dux_manifest.dart');
  _expect(
    !duxOsdSrc.contains('shellPopupControllerProvider') &&
        !duxOsdSrc.contains('ShellDismissPolicy'),
    'dux_osd.dart must not mount OSD or toasts in ShellPopupHost',
  );
  _expect(
    duxOsdSrc.contains("debugLabel: 'dux.osd.capsule'") &&
        duxOsdSrc.contains("debugLabel: 'dux.notifications.toasts'") &&
        duxOsdSrc.contains('_pastStartup'),
    'dux_osd.dart must render tight ShellInputRegions and gate startup hydration',
  );
  final initStart = duxOsdSrc.indexOf('void initState()');
  final disposeStart = duxOsdSrc.indexOf('void dispose()', initStart);
  _expect(
    initStart != -1 && disposeStart > initStart,
    'dux_osd.dart must define initState() before dispose()',
  );
  final initBlock = duxOsdSrc.substring(initStart, disposeStart);
  _expect(
    !initBlock.contains('?? false') &&
        initBlock.contains(
          '_lastMuted = ref.read(audioLevelStateProvider).value?.muted;',
        ) &&
        initBlock.contains('_lastMicMuted = ref.read(microphonesProvider)?.muted;'),
    'dux_osd.dart initState must keep unset muted state nullable instead of coercing to false',
  );
  _expect(
    duxManifestSrc.contains('ShellSurfaceAnchor.fullScreen'),
    'dux_manifest.dart must place dux.osd as a fullScreen pass-through host',
  );

  // 2. BarHud must render via BarHudOverlayHost in ShellLayerHost(aboveWindows)
  //    rather than ShellPopupHost, and BarHudWatcher.dispose() must dismiss it.
  final barHudSrc = _read('lib/src/bar_hud.dart');
  final layerHostSrc = _read('lib/src/surface/shell_layer_host.dart');
  _expect(
    !barHudSrc.contains('shellPopupControllerProvider') &&
        !barHudSrc.contains('_activeRef'),
    'bar_hud.dart must not use ShellPopupHost or stash a WidgetRef across timers',
  );
  _expect(
    barHudSrc.contains('class BarHudOverlayHost') &&
        barHudSrc.contains('static final ValueNotifier<bool> mounted') &&
        barHudSrc.contains('BarHudHost.dismiss();'),
    'bar_hud.dart must expose BarHudOverlayHost and dismiss active HUD on watcher dispose',
  );
  _expect(
    layerHostSrc.contains('BarHudOverlayHost(') &&
        layerHostSrc.contains('ShellSurfaceAnchor.fullScreen'),
    'shell_layer_host.dart must mount BarHudOverlayHost and pass through fullScreen OSD hosts',
  );

  // 3. Display Identify overlays must be tracked dialogs and cleaned up on
  //    timer expiration and Settings tab dispose.
  final displaysTabSrc = _read('lib/src/panels/shell_displays_color_tabs.dart');
  final identifyStart = displaysTabSrc.indexOf('void _identifyOutputs(');
  _expect(identifyStart != -1, '_identifyOutputs must exist');
  final identifyBlock = displaysTabSrc.substring(
    identifyStart,
    (identifyStart + 1800).clamp(0, displaysTabSrc.length),
  );
  _expect(
    identifyBlock.contains('trackDialog: true') &&
        displaysTabSrc.contains('void _clearIdentifyOverlays()') &&
        displaysTabSrc.contains('forceCloseKitLayer(key)'),
    'shell_displays_color_tabs.dart must track display-identify layers and clean them up',
  );

  // 4. kit_layer.dart must completeClose directly on exit, clean up abrupt
  //    unmounts in dispose(), and provide dispose-safe forceCloseKitLayer().
  final kitLayerSrc = _read('../denial_design/lib/kit_layer.dart');
  _expect(
    !kitLayerSrc.contains('onClosed: popup.close') &&
        kitLayerSrc.contains('controller.completeClose(popup.id)') &&
        kitLayerSrc.contains('bool forceCloseKitLayer(String keyName)') &&
        kitLayerSrc.contains('if (!_closed)'),
    'kit_layer.dart must completeClose immediately, guard abrupt unmount, and export forceCloseKitLayer',
  );

  // 5. Sibling overlay hosts must not read WidgetRef in dispose() and must
  //    fall back to forceCloseKitLayer when closing transient popups.
  final fluentPreviewSrc = _read('lib/src/panels/fluent_taskbar_preview.dart');
  final fluentSurfaceSrc = _read('lib/src/panels/fluent_taskbar_surface.dart');
  final runtimeCtrlSrc = _read('lib/src/surface/shell_runtime_controller.dart');
  final winFrameSrc = _read(
    '../denial_window_frame_ui/lib/src/shell_window_frame.dart',
  );
  final fsRevealSrc = _read('lib/src/surface/shell_fullscreen_reveal.dart');
  _expect(
    !fluentPreviewSrc.contains('shellPopupControllerProvider') &&
        fluentPreviewSrc.contains('forceCloseKitLayer(kFluentTaskbarPreviewLayerKey)'),
    'fluent_taskbar_preview.dart must close via forceCloseKitLayer without WidgetRef',
  );
  _expect(
    fluentSurfaceSrc.contains('closeFluentTaskbarPreview();'),
    'fluent_taskbar_surface.dart dispose() must call closeFluentTaskbarPreview() without ref',
  );
  _expect(
    runtimeCtrlSrc.contains('void _closeKitDialogOrForce(String key)') &&
        runtimeCtrlSrc.contains('forceCloseKitLayer(key)') &&
        runtimeCtrlSrc.contains("_closeKitDialogOrForce('\$_dragGhostLayerKey:\$_monitorId')") &&
        runtimeCtrlSrc.contains("_closeKitDialogOrForce('\$_desktopEditLayerKey:\$_monitorId')"),
    'shell_runtime_controller.dart must fall back to forceCloseKitLayer on dispose',
  );
  _expect(
    winFrameSrc.contains('forceCloseKitLayer(_tilePopoverKey)') &&
        winFrameSrc.contains('forceCloseKitLayer(_touchCapsuleKey)'),
    'shell_window_frame.dart must fall back to forceCloseKitLayer for transient popovers',
  );
  _expect(
    fsRevealSrc.contains('forceCloseKitLayer(_tilePopoverKey)') &&
        fsRevealSrc.contains('forceCloseKitLayer(_touchCapsuleKey)'),
    'shell_fullscreen_reveal.dart must fall back to forceCloseKitLayer for transient popovers',
  );

  stdout.writeln('popup_barrier_leak_regression_test passed');
}
