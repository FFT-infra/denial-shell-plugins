/// Bundled pure-Dart desktop pack providing the Windows 11 (`taskbar` /
/// `windows`) Fluent 2 taskbar, Start menu, Quick Settings, and OSD manifest.
library;

import 'package:denial_module_engine/shell_pack_sdk.dart';

import 'src/taskbar_pack.dart';

export 'src/taskbar_pack.dart';

/// Compiled native Dart desktop pack registering Windows 11 (`taskbar`).
final class WindowsShellNativeExtension implements ShellNativeExtension {
  const WindowsShellNativeExtension();

  @override
  String get id => 'windows_shell';

  @override
  String get name => 'Windows 11 Shell';

  @override
  String get version => '1.0.0';

  @override
  int get priority => 10;

  @override
  List<String> get shaderAssets => const <String>[];

  @override
  void register(ShellNativeExtensionContext context) {
    context
      ..registerLook(kTaskbarLook)
      ..registerPreset(kTaskbarPreset);
    ShellPreset.registerAlias('windows', 'taskbar');
    context.manifests
      ..registerBuiltin(taskbarShellManifest)
      ..registerAlias('windows', 'taskbar')
      ..registerAlias('windows_shell', 'taskbar');
  }
}
