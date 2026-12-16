import 'package:denial_flutter_sdk/state.dart' show desktopPowerModesProvider;
import 'package:denial_flutter_sdk/system_services.dart'
    show PowerProfile, powerProfileServiceProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';

const List<String> _canonicalPowerProfileOrder = <String>[
  PowerProfile.powerSave,
  PowerProfile.balanced,
  PowerProfile.performance,
];

/// Normalizes and orders system power profiles reported by Denial's
/// `PowerProfileService.readProfiles()` into the canonical cycle order
/// (`power-save`, `balanced`, `performance`).
///
/// Returns an empty list when the service did not report any recognized
/// profiles, signaling callers to fall back to the full three-mode set.
List<String> normalizeOfferedPowerProfiles(Iterable<String> raw) {
  final seen = <String>{};
  for (final entry in raw) {
    final normalized = PowerProfile.normalize(entry);
    if (normalized != null) seen.add(normalized);
  }
  if (seen.isEmpty) return const <String>[];
  return <String>[
    for (final id in _canonicalPowerProfileOrder)
      if (seen.contains(id)) id,
  ];
}

/// Filters a static list of UI power-profile entries to those actually offered
/// by the current machine, falling back to [all] when [available] is empty or
/// yields no matches.
List<T> filterOfferedPowerProfiles<T>(
  List<T> all,
  String Function(T item) idOf,
  List<String> available,
) {
  if (available.isEmpty) return all;
  final offered = available.toSet();
  final filtered = <T>[
    for (final item in all)
      if (offered.contains(idOf(item))) item,
  ];
  return filtered.isEmpty ? all : filtered;
}

/// Returns the next supported power profile after [current], skipping profiles
/// that the machine's power daemon does not advertise.
String nextAvailablePowerProfile(
  String current,
  Iterable<String> available,
) => PowerProfile.next(current, available);

/// Discovered canonical power profiles offered by `power-profiles-daemon` or
/// `tuned-ppd` on this machine via Denial 0.7.3's `PowerProfileService`.
final availablePowerProfilesProvider = FutureProvider<List<String>>((
  ref,
) async {
  final systemAvailable = ref.watch(
    desktopPowerModesProvider.select((s) => s.systemAvailable),
  );
  if (!systemAvailable) return const <String>[];
  try {
    final profiles = await ref.watch(powerProfileServiceProvider).readProfiles();
    if (profiles == null) return const <String>[];
    return normalizeOfferedPowerProfiles(profiles.available);
  } on Object {
    return const <String>[];
  }
});
