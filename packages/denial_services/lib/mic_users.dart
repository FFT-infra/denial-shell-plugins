import 'kit_device_usage.dart';

/// Names of the applications recording from a microphone, from
/// `pactl -f json list source-outputs`. Delegates to the canonical parser in
/// [KitDeviceUsage.parsePactlSourceOutputsJson].
List<String> parseMicUsers(String json) =>
    KitDeviceUsage.parsePactlSourceOutputsJson(json);
