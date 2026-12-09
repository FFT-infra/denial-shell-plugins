import 'package:denial_design/kit_look.dart';
import 'package:denial_design/kit_output_target.dart';
import 'package:denial_design/kit_palette.dart';
import 'package:denial_design/kit_settings_order.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('pre4e_design_hotfix_test failed: $message');
  }
}

void main() {
  // 1. 2-monitor isTargetOutputActive with main monitor at index 1 and null focus.
  const monitors = <int>[10, 20];
  final activeOnSecondary = isTargetOutputActive(
    outputMonitorId: 10,
    isMainOutput: false,
    focusedMonitorId: null,
    availableMonitorIds: monitors,
  );
  final activeOnMainAtIdx1 = isTargetOutputActive(
    outputMonitorId: 20,
    isMainOutput: true,
    focusedMonitorId: null,
    availableMonitorIds: monitors,
  );
  _expect(
    !activeOnSecondary && activeOnMainAtIdx1,
    '2 monitors with main at index 1 and null focus activates ONLY main output',
  );

  // Stale/unplugged focusedMonitorId also falls back cleanly to main output only.
  _expect(
    !isTargetOutputActive(
          outputMonitorId: 10,
          isMainOutput: false,
          focusedMonitorId: 999,
          availableMonitorIds: monitors,
        ) &&
        isTargetOutputActive(
          outputMonitorId: 20,
          isMainOutput: true,
          focusedMonitorId: 999,
          availableMonitorIds: monitors,
        ),
    'stale focusedMonitorId activates ONLY main output',
  );

  // Active focus on secondary monitor routes exclusively to secondary monitor.
  _expect(
    isTargetOutputActive(
          outputMonitorId: 10,
          isMainOutput: false,
          focusedMonitorId: 10,
          availableMonitorIds: monitors,
        ) &&
        !isTargetOutputActive(
          outputMonitorId: 20,
          isMainOutput: true,
          focusedMonitorId: 10,
          availableMonitorIds: monitors,
        ),
    'valid focusedMonitorId activates ONLY the focused output',
  );

  // 2. Canonical section#tab syntax resolves cleanly without legacy aliases.
  final resolvedDockTab = kitResolveSettingsTarget('dock#content');
  _expect(
    resolvedDockTab != null &&
        resolvedDockTab.pageId == 'dock' &&
        resolvedDockTab.tabId == 'content',
    'dock#content resolves to dock tab content',
  );

  // 3. KitLook.change Accent Source & Interface Font serialization.
  final fixedAccent = KitLook.mac.change(<String, Object?>{
    'accent': kitRgbText(0xff453a),
  });
  _expect(
    fixedAccent.accentSource == KitAccentSource.fixed &&
        fixedAccent.accentRgb == 0xff453a,
    'KitLook.change accent hex switches accentSource to fixed with RGB',
  );

  final wallpaperAccent = fixedAccent.change(const <String, Object?>{
    'accent': 'wallpaper',
  });
  _expect(
    wallpaperAccent.accentSource == KitAccentSource.wallpaper,
    'KitLook.change accent "wallpaper" switches accentSource to wallpaper',
  );

  final interFont = KitLook.mac.change(const <String, Object?>{
    'font': <String, Object?>{'family': 'Inter', 'package': 'denial_design'},
  });
  _expect(
    interFont.fontFamily == 'Inter' && interFont.fontPackage == 'denial_design',
    'KitLook.change structured font map applies Inter + denial_design package',
  );

  final monoFont = interFont.change(const <String, Object?>{
    'font': <String, Object?>{
      'family': 'JetBrainsMono',
      'package': 'denial_flutter_sdk',
    },
  });
  _expect(
    monoFont.fontFamily == 'JetBrainsMono' &&
        monoFont.fontPackage == 'denial_flutter_sdk',
    'KitLook.change structured font map applies JetBrainsMono + denial_flutter_sdk',
  );

  final systemFont = monoFont.change(const <String, Object?>{
    'font': <String, Object?>{'family': null, 'package': null},
  });
  _expect(
    systemFont.fontFamily == null && systemFont.fontPackage == null,
    'KitLook.change null font clears back to system default',
  );

  print('pre4e_design_hotfix_test: all assertions passed');
}
