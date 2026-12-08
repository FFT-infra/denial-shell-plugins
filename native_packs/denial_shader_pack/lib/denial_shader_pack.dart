/// Bundled compile-time native extension example demonstrating custom `.frag`
/// shader registration with zero idle overhead when unmounted.
library;

import 'package:denial_module_engine/shell_native_extensions.dart';

class DenialAmbientShaderExtension implements ShellNativeExtension {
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
