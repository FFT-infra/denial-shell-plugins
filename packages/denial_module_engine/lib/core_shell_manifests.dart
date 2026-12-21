/// Pure-Dart `ShellManifest` v1 registry entry point registering the core
/// default `mac` shell profile and mac-family legacy migration aliases.
/// Additional desktop styles register dynamically via `@Plugin()` native
/// extensions implementing `ShellNativeExtension`.
library;

import 'mac_shell_manifest.dart';
import 'shell_surface_manifest.dart';

export 'mac_shell_manifest.dart';
export 'shell_manifest_subpages.dart';

bool _coreManifestsRegistered = false;

/// Registers the core default [macShellManifest], mac-family legacy aliases,
/// and any persisted manifest overrides into [shellManifestRegistry].
/// Safe to call multiple times.
void registerCoreShellManifests() {
  if (_coreManifestsRegistered) return;
  _coreManifestsRegistered = true;
  shellManifestRegistry
    ..registerBuiltin(macShellManifest)
    // Legacy migration aliases for the mac-family default profile
    ..registerAlias('macos', 'mac')
    ..registerAlias('denial', 'mac')
    ..registerAlias('segments', 'mac')
    ..registerAlias('compact', 'mac')
    ..registerAlias('unified', 'mac')
    ..registerAlias('tablet', 'mac')
    ..registerAlias('blank', 'mac')
    ..registerAlias('cutefish', 'mac')
    ..loadPersistedOverrides();
}
