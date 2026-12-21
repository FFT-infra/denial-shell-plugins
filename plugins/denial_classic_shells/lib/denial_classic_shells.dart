/// Optional standalone installable Denial bundle plugin providing the 7 classic
/// desktop packs (`taskbar`, `gnome`, `plasma`, `cosmic`, `omarchy`, `capsule`,
/// `material`) via Denial's `@Plugin()` / `@Provides(ShellNativeExtension)`
/// composition.
///
/// Each pack lives in its own self-contained file under `lib/src/` so any style
/// can also be promoted to an independent plugin later.
///
/// Install/uninstall directly with Denial's plugin CLI:
///   denial-plugins add <repo-or-path> --path plugins/denial_classic_shells
///   denial-plugins apply
@Plugin()
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';
import 'package:denial_sdk/composition.dart';

import 'src/capsule_pack.dart';
import 'src/cosmic_pack.dart';
import 'src/gnome_pack.dart';
import 'src/material_pack.dart';
import 'src/omarchy_pack.dart';
import 'src/plasma_pack.dart';
import 'src/taskbar_pack.dart';

export 'src/capsule_pack.dart';
export 'src/cosmic_pack.dart';
export 'src/gnome_pack.dart';
export 'src/material_pack.dart';
export 'src/omarchy_pack.dart';
export 'src/plasma_pack.dart';
export 'src/taskbar_pack.dart';

/// Compiled native Dart bundle plugin registering all 7 classic desktop packs.
@Provides(ShellNativeExtension)
final class DenialClassicShellsExtension implements ShellNativeExtension {
  const DenialClassicShellsExtension();

  @override
  String get id => 'denial_classic_shells';

  @override
  String get name => 'Denial Classic Shells';

  @override
  String get version => '0.1.0';

  @override
  int get priority => 0;

  @override
  List<String> get shaderAssets => const <String>[];

  @override
  void register(ShellNativeExtensionContext context) {
    context
      ..registerLook(kTaskbarLook)
      ..registerLook(kGnomeLook)
      ..registerLook(kPlasmaLook)
      ..registerLook(kCosmicLook)
      ..registerLook(kOmarchyLook)
      ..registerLook(kNoctaliaLook)
      ..registerLook(kDmsLook)
      ..registerPreset(kTaskbarPreset)
      ..registerPreset(kGnomePreset)
      ..registerPreset(kPlasmaPreset)
      ..registerPreset(kCosmicPreset)
      ..registerPreset(kOmarchyPreset)
      ..registerPreset(kCapsulePreset)
      ..registerPreset(kMaterialPreset);
    context.manifests
      ..registerBuiltin(taskbarShellManifest)
      ..registerBuiltin(gnomeShellManifest)
      ..registerBuiltin(plasmaShellManifest)
      ..registerBuiltin(cosmicShellManifest)
      ..registerBuiltin(omarchyShellManifest)
      ..registerBuiltin(capsuleShellManifest)
      ..registerBuiltin(materialShellManifest)
      ..registerAlias('windows', 'taskbar')
      ..registerAlias('dms', 'material')
      ..registerAlias('noctalia', 'capsule')
      ..registerAlias('caelestia', 'capsule')
      ..registerAlias('hyprpanel', 'capsule')
      ..registerAlias('axshell', 'capsule')
      ..registerAlias('clavis', 'capsule');
  }
}
