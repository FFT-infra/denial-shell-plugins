import 'dart:io' show Platform;

/// Canonical page IDs accepted by `denial-settings --page=<id>`.
abstract final class KitSystemSettingsPages {
  static const String wifi = 'wifi';
  static const String bluetooth = 'bluetooth';
  static const String sound = 'sound';
  static const String display = 'display';
  static const String displays = 'displays';
  static const String battery = 'battery';
  static const String power = 'power';
  static const String notifications = 'notifications';
  static const String about = 'about';
}

/// Builds the command vector to open Denial's native Settings app, optionally
/// jumping directly to [page] (`--page=<id>`).
List<String> kitSystemSettingsCommand({
  String? page,
  Map<String, String>? environment,
}) {
  final binary = (environment ?? Platform.environment)['DENIAL_SETTINGS_BINARY']
      ?.trim();
  final executable = binary == null || binary.isEmpty
      ? 'denial-settings'
      : binary;
  final trimmedPage = page?.trim();
  return <String>[
    executable,
    if (trimmedPage != null && trimmedPage.isNotEmpty) '--page=$trimmedPage',
  ];
}
