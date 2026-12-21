/// Minimal standalone Denial `@Plugin()` example demonstrating custom `.frag`
/// shader registration via `@Provides(ShellNativeExtension)` with zero idle
/// overhead when unmounted.
///
/// Install directly with Denial's plugin CLI:
///   denial-plugins add <repo-or-path> --path examples/plugins/denial_shader_pack
///   denial-plugins apply
@Plugin()
library;

import 'package:denial_module_engine/shell_native_extensions.dart';
import 'package:denial_sdk/composition.dart';

@Provides(ShellNativeExtension)
final class DenialAmbientShaderExtension implements ShellNativeExtension {
  const DenialAmbientShaderExtension();

  @override
  String get id => 'denial_shader_pack';

  @override
  String get name => 'Denial Ambient Shader Pack';

  @override
  String get version => '0.1.0';

  @override
  int get priority => 10;

  @override
  List<String> get shaderAssets => const <String>[
    'packages/denial_shader_pack/shaders/ambient.frag',
  ];

  @override
  void register(ShellNativeExtensionContext context) {
    // Shaders declared in [shaderAssets] are indexed automatically into
    // [shellNativeExtensions.shaderAssets] for `shader.native` atoms.
  }
}
