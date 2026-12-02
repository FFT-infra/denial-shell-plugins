import 'package:denial_shell_kit/kit_system_settings.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('Assertion failed: $message');
}

void main() {
  _expect(
    KitSystemSettingsPages.wifi == 'wifi' &&
        KitSystemSettingsPages.bluetooth == 'bluetooth' &&
        KitSystemSettingsPages.sound == 'sound' &&
        KitSystemSettingsPages.display == 'display' &&
        KitSystemSettingsPages.displays == 'displays' &&
        KitSystemSettingsPages.battery == 'battery' &&
        KitSystemSettingsPages.power == 'power' &&
        KitSystemSettingsPages.notifications == 'notifications' &&
        KitSystemSettingsPages.about == 'about',
    'canonical page ids match upstream denial-settings catalog',
  );

  final home = kitSystemSettingsCommand(environment: const <String, String>{});
  _expect(
    home.length == 1 && home.first == 'denial-settings',
    'home command uses denial-settings with no --page flag',
  );

  final emptyPage = kitSystemSettingsCommand(
    page: '   ',
    environment: const <String, String>{},
  );
  _expect(
    emptyPage.length == 1 && emptyPage.first == 'denial-settings',
    'blank page argument is omitted',
  );

  final wifi = kitSystemSettingsCommand(
    page: KitSystemSettingsPages.wifi,
    environment: const <String, String>{},
  );
  _expect(
    wifi.length == 2 && wifi[0] == 'denial-settings' && wifi[1] == '--page=wifi',
    'wifi command appends --page=wifi',
  );

  final customBin = kitSystemSettingsCommand(
    page: ' ${KitSystemSettingsPages.displays} ',
    environment: const <String, String>{
      'DENIAL_SETTINGS_BINARY': '/usr/local/bin/denial-settings-dev',
    },
  );
  _expect(
    customBin.length == 2 &&
        customBin[0] == '/usr/local/bin/denial-settings-dev' &&
        customBin[1] == '--page=displays',
    'respects DENIAL_SETTINGS_BINARY and trims page id',
  );
}
