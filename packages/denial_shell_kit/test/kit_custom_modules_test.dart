import 'package:denial_shell_kit/kit_custom_modules.dart';

void _expect(bool condition, String label) {
  if (!condition) throw StateError('FAIL: $label');
}

void main() {
  // Plain text parsing.
  final plain = parseCustomModuleOutput(
    '42.1°C\nsecond line ignored',
    KitCustomModuleFormat.plain,
  );
  _expect(plain.text == '42.1°C' && !plain.isEmpty, 'plain first line');

  final empty = parseCustomModuleOutput('   \n  ', KitCustomModuleFormat.plain);
  _expect(empty.isEmpty, 'blank stdout is empty');

  // Waybar JSON protocol parsing.
  final waybar = parseCustomModuleOutput(
    '{"text":"12 updates","alt":"pending","tooltip":"dnf: 10\\nflatpak: 2","class":["warning","updates"],"percentage":142}',
    KitCustomModuleFormat.waybarJson,
  );
  _expect(
    waybar.text == '12 updates' &&
        waybar.alt == 'pending' &&
        waybar.tooltip == 'dnf: 10\nflatpak: 2' &&
        waybar.cssClass == 'warning updates' &&
        waybar.percentage == 100.0,
    'waybar JSON fields & percentage clamp',
  );

  // Graceful fallback when waybarJson command prints plain text.
  final fallback = parseCustomModuleOutput(
    'not json output',
    KitCustomModuleFormat.waybarJson,
  );
  _expect(fallback.text == 'not json output', 'waybar fallback to plain');

  // Registry CRUD & JSON roundtrip.
  final reg = KitCustomBarModuleRegistry();
  var notified = 0;
  void onNotify() => notified++;
  reg.addListener(onNotify);

  final id = reg.freshId('Kernel Version');
  _expect(id == 'custom.kernel_version', 'freshId slug');

  final def = KitCustomBarModuleDef(
    id: id,
    label: 'Kernel',
    iconName: 'terminal',
    command: 'uname -r',
    intervalSeconds: 60,
    format: KitCustomModuleFormat.waybarJson,
    prefix: '[',
    suffix: ']',
    maxLength: 48,
    onClickCommand: 'kitty htop',
    onMiddleClickCommand: 'notify-send mid',
    onRightClickCommand: 'notify-send right',
    onScrollUpCommand: 'wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+',
    onScrollDownCommand: 'wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-',
    accentRgb: 0x0a84ff,
    showIcon: false,
    hideWhenEmpty: true,
  );
  reg.register(def);
  _expect(notified == 1, 'register notifies');
  _expect(reg.byId(id)?.label == 'Kernel', 'lookup by id');

  final exported = reg.exportJson();
  final reg2 = KitCustomBarModuleRegistry()..loadJson(exported);
  final restored = reg2.byId(id);
  _expect(
    restored != null &&
        restored.command == 'uname -r' &&
        restored.intervalSeconds == 60 &&
        restored.format == KitCustomModuleFormat.waybarJson &&
        restored.prefix == '[' &&
        restored.suffix == ']' &&
        restored.maxLength == 48 &&
        restored.onClickCommand == 'kitty htop' &&
        restored.onMiddleClickCommand == 'notify-send mid' &&
        restored.onRightClickCommand == 'notify-send right' &&
        restored.onScrollUpCommand ==
            'wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+' &&
        restored.onScrollDownCommand ==
            'wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-' &&
        restored.accentRgb == 0x0a84ff &&
        restored.showIcon == false &&
        restored.hideWhenEmpty == true,
    'custom bar module JSON roundtrip',
  );

  // Clamping on malformed JSON.
  final clamped = KitCustomBarModuleDef.fromJson(<String, Object?>{
    'id': 'clamped_mod',
    'label': 'Clamped',
    'intervalSeconds': 99999,
    'maxLength': 1,
  })!;
  _expect(
    clamped.id == 'custom.clamped_mod' &&
        clamped.intervalSeconds == 3600 &&
        clamped.maxLength == 4,
    'malformed JSON clamped safely',
  );

  reg.remove(id);
  _expect(reg.byId(id) == null && notified == 2, 'remove notifies');
  reg.removeListener(onNotify);
}
