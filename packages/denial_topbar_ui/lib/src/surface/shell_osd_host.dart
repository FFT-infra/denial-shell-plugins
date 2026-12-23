import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/surfaces.dart' show ShellSurfaceEnvironment;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_hud.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import 'shell_manifest_work_area.dart';

/// Declarative `role: osd` surface watcher (`A6` primitive) driving the
/// non-focus-stealing passthrough OSD overlay from live audio/display/battery/
/// connectivity streams whenever the Dynamic Island is not superseding it.
class ShellOsdHost extends ConsumerWidget {
  const ShellOsdHost({
    required this.services,
    required this.environment,
    this.volumeAnchorKey,
    this.controlCenterAnchorKey,
    super.key,
  });

  final ShellServices services;
  final ShellSurfaceEnvironment environment;
  final GlobalKey? volumeAnchorKey;
  final GlobalKey? controlCenterAnchorKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final side = effectiveTopBarSide(environment.settings.layout);
    return BarHudWatcher(
      services: services,
      settings: settings,
      environment: environment,
      monitorId: environment.output.monitorId,
      side: side == PanelEdge.hidden ? PanelEdge.top : side,
      barHeight: settings.barHeight ?? 28.0,
      enabled: true,
      volumeAnchorKey: volumeAnchorKey,
      controlCenterAnchorKey: controlCenterAnchorKey,
    );
  }
}
