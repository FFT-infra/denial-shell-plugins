/// Optional standalone installable Denial bundle plugin providing the 6 classic
/// desktop packs (`taskbar`, `gnome`, `plasma`, `cosmic`, `omarchy`, `capsule`)
/// via Denial's `@Plugin()` / `@Provides(ShellNativeExtension)` composition.
///
/// The `material` / `dms` style has been merged into `plugins/dux_shell`.
/// Each style can also be upgraded in-place by installing its dedicated
/// flagship 120Hz native UI plugin (`gnome_shell`, `plasma_shell`,
/// `omarchy_shell`, `cosmic_shell`, `noctalia_shell`, `dux_shell`) at higher
/// registration priority.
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
import 'src/omarchy_pack.dart';
import 'src/plasma_pack.dart';
import 'src/taskbar_pack.dart';

export 'src/capsule_pack.dart';
export 'src/cosmic_pack.dart';
export 'src/gnome_pack.dart';
export 'src/omarchy_pack.dart';
export 'src/plasma_pack.dart';
export 'src/taskbar_pack.dart';

/// Compiled native Dart bundle plugin registering the 6 classic desktop packs.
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
      ..registerPreset(kTaskbarPreset)
      ..registerPreset(kGnomePreset)
      ..registerPreset(kPlasmaPreset)
      ..registerPreset(kCosmicPreset)
      ..registerPreset(kOmarchyPreset)
      ..registerPreset(kCapsulePreset);
    ShellPreset.registerAlias('windows', 'taskbar');
    ShellPreset.registerAlias('noctalia', 'capsule');
    ShellPreset.registerAlias('caelestia', 'capsule');
    context.manifests
      ..registerBuiltin(taskbarShellManifest)
      ..registerBuiltin(gnomeShellManifest)
      ..registerBuiltin(plasmaShellManifest)
      ..registerBuiltin(cosmicShellManifest)
      ..registerBuiltin(omarchyShellManifest)
      ..registerBuiltin(capsuleShellManifest)
      ..registerAlias('windows', 'taskbar')
      ..registerAlias('noctalia', 'capsule')
      ..registerAlias('caelestia', 'capsule')
      ..registerAlias('hyprpanel', 'capsule')
      ..registerAlias('axshell', 'capsule')
      ..registerAlias('clavis', 'capsule');
  }
}
