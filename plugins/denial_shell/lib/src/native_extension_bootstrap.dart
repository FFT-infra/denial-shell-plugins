import 'package:denial_design/kit_style.dart' show kitStyle;
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellNativeExtension,
        registerCoreShellManifests,
        shellNativeExtensions;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;

import '../generated_native_extensions.g.dart' show kCompiledNativeExtensions;

/// Registers compiled and Denial-DI-injected [ShellNativeExtension] plugins
/// and rehydrates `kitStyle` / `kitPreset` from disk if they were accessed
/// before native plugins ran during cold boot.
void bootstrapNativeExtensionsData([
  List<ShellNativeExtension> injectedExtensions = const <ShellNativeExtension>[],
]) {
  registerCoreShellManifests();
  shellNativeExtensions.registerAll(kCompiledNativeExtensions);
  if (injectedExtensions.isNotEmpty) {
    shellNativeExtensions.registerAll(injectedExtensions);
  }
  final applied = shellNativeExtensions.applyAll();
  if (applied > 0) {
    kitStyle.rehydrateFromStore();
    kitPreset.rehydrateFromStore();
  }
}
