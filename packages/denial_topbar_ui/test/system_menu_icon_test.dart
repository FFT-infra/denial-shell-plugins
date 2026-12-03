import 'package:denial_topbar_ui/src/system_menu_icon_data.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}

void main() {
  _expect(sanitizeSystemMenuIcon(null) == 'auto', 'null sanitizes to auto');
  _expect(
    sanitizeSystemMenuIcon('unknown-distro') == 'auto',
    'unknown icon sanitizes to auto',
  );
  _expect(
    sanitizeSystemMenuIcon('  APPLE  ') == 'apple',
    'known icon trims and lowercases',
  );

  const fedoraContainerOsRelease = '''
NAME="Fedora Linux"
VERSION="44 (Container Image)"
ID=fedora
VERSION_ID=44
VARIANT_ID=container
''';
  _expect(
    detectSystemDistroIconId(osRelease: fedoraContainerOsRelease) == 'fedora',
    'detects Fedora container image',
  );
  _expect(
    resolveSystemMenuIconId('auto', osRelease: fedoraContainerOsRelease) ==
        'fedora',
    'auto resolves Fedora container image to fedora',
  );
  _expect(
    resolveSystemMenuIconId('apple', osRelease: fedoraContainerOsRelease) ==
        'apple',
    'explicit apple overrides OS auto detection',
  );

  _expect(
    detectSystemDistroIconId(osRelease: 'ID=arch\nNAME="Arch Linux"\n') ==
        'arch',
    'detects Arch',
  );
  _expect(
    detectSystemDistroIconId(
          osRelease: 'ID=manjaro\nID_LIKE=arch\n',
        ) ==
        'manjaro',
    'Manjaro matches specific ID before ID_LIKE',
  );
  _expect(
    detectSystemDistroIconId(
          osRelease: 'ID="ubuntu"\nID_LIKE=debian\n',
        ) ==
        'ubuntu',
    'Ubuntu matches ID before debian ID_LIKE',
  );
  _expect(
    detectSystemDistroIconId(osRelease: 'ID=raspbian\nID_LIKE=debian\n') ==
        'debian',
    'Raspbian falls back via ID to debian',
  );
  _expect(
    detectSystemDistroIconId(osRelease: 'ID=nixos\n') == 'nixos',
    'detects NixOS',
  );
  _expect(
    detectSystemDistroIconId(osRelease: 'ID=gentoo\n') == 'denial',
    'unmapped distro falls back cleanly to denial',
  );
}
