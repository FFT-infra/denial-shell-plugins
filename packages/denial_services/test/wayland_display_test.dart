import 'dart:io';

import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/wayland_display.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('FAIL: $msg');
}

void main() {
  // 1. WaylandDisplay discovery honors explicit WAYLAND_DISPLAY first.
  _expect(
    WaylandDisplay.discoverWaylandDisplay(
          env: const <String, String>{'WAYLAND_DISPLAY': 'wayland-7'},
        ) ==
        'wayland-7',
    'honors explicit WAYLAND_DISPLAY',
  );
  _expect(
    WaylandDisplay.openerEnvironment(
      env: const <String, String>{'WAYLAND_DISPLAY': 'wayland-7'},
    ).isEmpty,
    'openerEnvironment is empty when WAYLAND_DISPLAY is already set',
  );

  // 2. Falls back to highest wayland-N socket in XDG_RUNTIME_DIR.
  final tmp = Directory.systemTemp.createTempSync('denial_wl_');
  try {
    File('${tmp.path}/wayland-0').createSync();
    File('${tmp.path}/wayland-2').createSync();
    File('${tmp.path}/wayland-1').createSync();
    File('${tmp.path}/wayland-2.lock').createSync();
    _expect(
      WaylandDisplay.discoverWaylandDisplay(
            env: <String, String>{'XDG_RUNTIME_DIR': tmp.path},
          ) ==
          'wayland-2',
      'picks highest-numbered wayland-N socket',
    );
    final env = WaylandDisplay.openerEnvironment(
      env: <String, String>{'XDG_RUNTIME_DIR': tmp.path},
    );
    _expect(
      env['WAYLAND_DISPLAY'] == 'wayland-2',
      'openerEnvironment injects discovered WAYLAND_DISPLAY',
    );
  } finally {
    tmp.deleteSync(recursive: true);
  }

  // 3. Hot-corner action IDs offered in Settings all exist in KitActionRegistry
  //    (and dead legacy IDs panel.omni_launcher / session.lock do not).
  for (final id in const <String>[
    'workspace.overview',
    'omni_launcher.toggle',
    'panel.control_center',
    'system.lock',
  ]) {
    _expect(
      kitActions.byId(id) != null,
      'hot-corner action $id is registered in kitActions',
    );
  }
  _expect(
    kitActions.byId('workspaces.toggle_overview') == null,
    'dead ID workspaces.toggle_overview is not a valid spec',
  );
  _expect(
    kitActions.byId('panel.omni_launcher') == null,
    'dead ID panel.omni_launcher is not a valid spec',
  );
  _expect(
    kitActions.byId('session.lock') == null,
    'dead ID session.lock is not a valid spec',
  );

  stdout.writeln('wayland_display_test: ALL PASSED');
}
