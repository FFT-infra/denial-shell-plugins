import 'package:denial_services/default_file_manager.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('FAIL: $message');
}

void main() {
  const sampleMimeapps = '''
[Added Associations]
inode/directory=thunar.desktop;org.kde.dolphin.desktop;

[Default Applications]
text/plain=org.gnome.TextEditor.desktop
inode/directory=org.kde.dolphin.desktop;org.gnome.Nautilus.desktop;
''';

  _expect(
    DefaultFileManager.parseMimeappsDirectoryHandler(sampleMimeapps) ==
        'org.kde.dolphin.desktop',
    'prefers Default Applications over Added Associations',
  );

  const addedOnly = '''
[Added Associations]
inode/directory=thunar.desktop;
''';
  _expect(
    DefaultFileManager.parseMimeappsDirectoryHandler(addedOnly) ==
        'thunar.desktop',
    'falls back to Added Associations when Default Applications absent',
  );

  const sampleDesktop = '''
[Desktop Entry]
Type=Application
Name=Files
Name[zh_CN]=文件
Name[zh]=檔案

[Desktop Action new-window]
Name=New Window
''';
  final parsed = DefaultFileManager.parseDesktopEntryNames(
    sampleDesktop,
    desktopId: 'org.gnome.Nautilus.desktop',
  );
  _expect(parsed != null, 'parses valid Desktop Entry');
  _expect(parsed!.enName == 'Files', 'reads English Name');
  _expect(parsed.zhName == '文件', 'prefers Name[zh_CN] over Name[zh]');
  _expect(
    parsed.openLabel(zh: true) == '在 文件 中打开',
    'formats Chinese open label with dynamic app name',
  );
  _expect(
    parsed.openLabel(zh: false) == 'Open in Files',
    'formats English open label with dynamic app name',
  );
  _expect(
    parsed.moreLabel(zh: true, count: 5) == '还有 5 项，在 文件 中打开',
    'formats Chinese more label with count and dynamic app name',
  );
  _expect(
    parsed.showLabel(zh: true) == '在 文件 中显示',
    'formats Chinese show label with dynamic app name',
  );

  print('PASS: default_file_manager_test');
}
