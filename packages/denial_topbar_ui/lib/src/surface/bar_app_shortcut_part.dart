import 'dart:async';

import 'package:denial_flutter_sdk/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_button.dart';
import '../bar_settings.dart';

/// Compact pinned-application launch shortcut placed onto any Bar via drag from
/// Omni Launcher (`app:<appId>`).
class BarAppShortcutPart extends ConsumerWidget {
  const BarAppShortcutPart({
    required this.appId,
    required this.services,
    required this.settings,
    required this.ink,
    required this.monitorId,
    required this.horizontal,
    super.key,
  });

  final String appId;
  final ShellServices services;
  final BarSettings settings;
  final Color ink;
  final int monitorId;
  final bool horizontal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compact = settings.barCompactMode;
    final apps = ref.watch(services.applications);
    LaunchableApplication? matched;
    final cleanKey = appId.trim().toLowerCase();
    for (final app in apps) {
      if (app.id.toLowerCase() == cleanKey ||
          app.appId.toLowerCase() == cleanKey) {
        matched = app;
        break;
      }
    }
    final launchId = matched?.id ?? appId;

    return BarButton(
      open: false,
      ink: ink,
      padding: EdgeInsets.symmetric(
        horizontal: horizontal ? (compact ? 4 : 6) : 2,
        vertical: horizontal ? 2 : (compact ? 4 : 6),
      ),
      onTap: () => unawaited(
        services.launchApplication(launchId, monitorId: monitorId),
      ),
      child: SizedBox.square(
        dimension: 16,
        child: services.buildApplicationIcon(context, matched?.appId ?? appId),
      ),
    );
  }
}
