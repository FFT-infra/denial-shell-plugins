import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellNativeExtension,
        registerCoreShellManifests,
        shellNativeExtensions;

/// Registers Denial-DI-injected [ShellNativeExtension] plugins (`@Provides`).
///
/// Cold-boot persisted preset/look IDs in `kitPreset` / `kitStyle` stay
/// preserved and auto-resolve the moment an extension registers its
/// `ShellPreset` or `KitLook`, so plugin injection order never clobbers the
/// user's selection.
void bootstrapNativeExtensionsData([
  List<ShellNativeExtension> injectedExtensions = const <ShellNativeExtension>[],
]) {
  registerCoreShellManifests();
  if (injectedExtensions.isNotEmpty) {
    shellNativeExtensions.registerAll(injectedExtensions);
  }
  shellNativeExtensions.applyAll();
}
