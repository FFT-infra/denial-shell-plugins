import 'dart:io';

void _expect(bool condition, String message) {
  if (!condition) {
    stderr.writeln('FAIL: $message');
    exit(1);
  }
}

void main() {
  final pubspec = File('pubspec.yaml').readAsStringSync();
  final libSrc = File('lib/denial_shell_window_frames.dart').readAsStringSync();
  final corePubspec = File('../denial_shell/pubspec.yaml').readAsStringSync();
  final coreContrib =
      File('../denial_shell/lib/shell_sdk_contributions.dart').readAsStringSync();

  _expect(
    pubspec.contains('window_frames.dart#ShellWindowFrame'),
    'denial_shell_window_frames must declare ShellWindowFrame contract',
  );
  _expect(
    libSrc.contains('@Plugin()') && libSrc.contains('@Provides(ShellWindowFrame)'),
    'denial_shell_window_frames must provide ShellWindowFrame',
  );
  _expect(
    pubspec.contains('denial_window_frame_ui:') &&
        !pubspec.contains('denial_topbar_ui:') &&
        !pubspec.contains('../../packs/'),
    'denial_shell_window_frames must depend on lightweight denial_window_frame_ui rather than denial_topbar_ui or packs/*',
  );
  _expect(
    !corePubspec.contains('ShellWindowFrame') &&
        !coreContrib.contains('@Provides(ShellWindowFrame)'),
    'core denial_shell must NOT provide ShellWindowFrame by default',
  );
  print('denial_shell_window_frames_test: all assertions passed');
}
