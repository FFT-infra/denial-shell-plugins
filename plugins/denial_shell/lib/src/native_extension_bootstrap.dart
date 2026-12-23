import 'package:cosmic_shell/cosmic_shell.dart' show CosmicShellNativeExtension;
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellNativeExtension,
        registerCoreShellManifests,
        shellNativeExtensions;
import 'package:dux_shell/dux_shell.dart' show DuxShellNativeExtension;
import 'package:gnome_shell/gnome_shell.dart' show GnomeShellNativeExtension;
import 'package:noctalia_shell/noctalia_shell.dart'
    show NoctaliaShellNativeExtension;
import 'package:omarchy_shell/omarchy_shell.dart'
    show OmarchyShellNativeExtension;
import 'package:plasma_shell/plasma_shell.dart'
    show PlasmaShellNativeExtension;
import 'package:windows_shell/windows_shell.dart'
    show WindowsShellNativeExtension;

/// Official desktop packs bundled directly inside the single `denial_shell`
/// plugin alongside built-in `mac`, giving users all 8 desktops from one
/// Denial plugin install while keeping each pack cleanly decoupled in `packs/`.
const List<ShellNativeExtension> kBundledDesktopExtensions =
    <ShellNativeExtension>[
      WindowsShellNativeExtension(),
      DuxShellNativeExtension(),
      GnomeShellNativeExtension(),
      PlasmaShellNativeExtension(),
      OmarchyShellNativeExtension(),
      CosmicShellNativeExtension(),
      NoctaliaShellNativeExtension(),
    ];

bool _bundledRegistered = false;

/// Registers the 7 bundled official desktop packs plus any external
/// Denial-DI-injected [ShellNativeExtension] plugins (`@Provides`).
///
/// Cold-boot persisted preset/look IDs in `kitPreset` / `kitStyle` stay
/// preserved and auto-resolve the moment an extension registers its
/// `ShellPreset` or `KitLook`, so registration order never clobbers the
/// user's selection.
void bootstrapNativeExtensionsData([
  List<ShellNativeExtension> injectedExtensions = const <ShellNativeExtension>[],
]) {
  registerCoreShellManifests();
  if (!_bundledRegistered) {
    _bundledRegistered = true;
    shellNativeExtensions.registerAll(kBundledDesktopExtensions);
  }
  if (injectedExtensions.isNotEmpty) {
    shellNativeExtensions.registerAll(injectedExtensions);
  }
  shellNativeExtensions.applyAll();
}
