/// Pure-Dart, atomic, reversible synchronization of macOS-style traffic light
/// window controls and button layout into GTK3, GTK4 / libadwaita, and
/// GTK-themed Chromium/Chrome clients.
///
/// Opt-in only (disabled by default). Writes strictly inside a fenced comment
/// block (`/* >>> denial-window-controls >>> */ ... /* <<< denial-window-controls <<< */`)
/// so existing user CSS in `~/.config/gtk-3.0/gtk.css` and
/// `~/.config/gtk-4.0/gtk.css` is preserved byte-for-byte on toggle or removal.
library;

import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_window_frame_spec.dart';

import 'detached_run.dart';

const String _kBeginMarker = '/* >>> denial-window-controls >>> */';
const String _kEndMarker = '/* <<< denial-window-controls <<< */';

/// Builds authentic 12x12 circular macOS traffic-light CSS for GTK3
/// (`titlebutton > image`) and GTK4 / libadwaita (`windowcontrols button > image`).
///
/// Styling the circle strictly on the centered `> image` child (keeping the
/// outer `button` transparent) prevents GTK4/libadwaita from stretching the
/// traffic lights vertically to the full 36px headerbar height.
String buildMacTrafficLightsGtkCss({
  required KitWindowFrameSpec spec,
  required bool gtk4,
}) {
  String hexRgb(int argb) {
    final r = ((argb >> 16) & 0xFF).toRadixString(16).padLeft(2, '0');
    final g = ((argb >> 8) & 0xFF).toRadixString(16).padLeft(2, '0');
    final b = (argb & 0xFF).toRadixString(16).padLeft(2, '0');
    return '#$r$g$b';
  }

  String darkenHex(int argb, double factor) {
    final r = (((argb >> 16) & 0xFF) * factor).round().clamp(0, 255);
    final g = (((argb >> 8) & 0xFF) * factor).round().clamp(0, 255);
    final b = ((argb & 0xFF) * factor).round().clamp(0, 255);
    return '#${r.toRadixString(16).padLeft(2, '0')}'
        '${g.toRadixString(16).padLeft(2, '0')}'
        '${b.toRadixString(16).padLeft(2, '0')}';
  }

  final active = spec.lightActive;
  final closeHex = hexRgb(active.trafficCloseArgb);
  final minHex = hexRgb(active.trafficMinimizeArgb);
  final zoomHex = hexRgb(active.trafficZoomArgb);
  final closePress = darkenHex(active.trafficCloseArgb, 0.82);
  final minPress = darkenHex(active.trafficMinimizeArgb, 0.82);
  final zoomPress = darkenHex(active.trafficZoomArgb, 0.82);

  if (gtk4) {
    return '''
/* Denial Shell: hide duplicate GTK4 / libadwaita windowcontrols when Denial
 * compositor already wraps GTK4 windows with our SSD macOS traffic-light frame. */
windowcontrols,
headerbar windowcontrols {
  opacity: 0;
  min-width: 0;
  min-height: 0;
  margin: 0;
  padding: 0;
  border-spacing: 0;
}
windowcontrols > button,
windowcontrols > button > image,
headerbar windowcontrols > button,
headerbar windowcontrols > button > image {
  min-width: 0;
  min-height: 0;
  margin: 0;
  padding: 0;
  border: none;
  box-shadow: none;
  background: transparent;
  background-image: none;
  color: transparent;
  -gtk-icon-size: 0;
}
''';
  }

  return '''
/* Denial Shell: macOS 14px Liquid Glass traffic lights for GTK3 & Chrome GTK theme */
headerbar button.titlebutton.close,
headerbar button.titlebutton.minimize,
headerbar button.titlebutton.maximize,
.titlebar button.titlebutton.close,
.titlebar button.titlebutton.minimize,
.titlebar button.titlebutton.maximize {
  background: transparent;
  background-color: transparent;
  background-image: none;
  border: none;
  box-shadow: none;
  padding: 0;
  margin: 0 4.5px;
  min-width: 14px;
  min-height: 14px;
}
headerbar button.titlebutton.close > image,
headerbar button.titlebutton.minimize > image,
headerbar button.titlebutton.maximize > image,
.titlebar button.titlebutton.close > image,
.titlebar button.titlebutton.minimize > image,
.titlebar button.titlebutton.maximize > image {
  min-width: 14px;
  min-height: 14px;
  padding: 0;
  margin: 0;
  border-radius: 9999px;
  border: 1px solid rgba(0, 0, 0, 0.16);
  box-shadow: inset 0 -1px 1.5px rgba(255, 255, 255, 0.35), 0 0.75px 1.5px rgba(0, 0, 0, 0.18);
  color: transparent;
  background-image: none;
  -gtk-icon-shadow: none;
}
headerbar button.titlebutton.close > image,
.titlebar button.titlebutton.close > image {
  background-color: $closeHex;
  background-image: linear-gradient(to bottom, #ff5b52 0%, #ff6a61 56%, #ff8f85 100%);
  border-color: #e03e36;
}
headerbar button.titlebutton.minimize > image,
.titlebar button.titlebutton.minimize > image {
  background-color: $minHex;
  background-image: linear-gradient(to bottom, #feba2b 0%, #fec736 56%, #ffdf5a 100%);
  border-color: #da9b15;
}
headerbar button.titlebutton.maximize > image,
.titlebar button.titlebutton.maximize > image {
  background-color: $zoomHex;
  background-image: linear-gradient(to bottom, #2bc841 0%, #42d353 56%, #81e37e 100%);
  border-color: #1fa634;
}
headerbar button.titlebutton.close:hover > image,
.titlebar button.titlebutton.close:hover > image {
  color: #9e1400;
}
headerbar button.titlebutton.minimize:hover > image,
.titlebar button.titlebutton.minimize:hover > image {
  color: #a64700;
}
headerbar button.titlebutton.maximize:hover > image,
.titlebar button.titlebutton.maximize:hover > image {
  color: #176b00;
}
headerbar button.titlebutton.close:active > image,
.titlebar button.titlebutton.close:active > image {
  background-image: none;
  background-color: $closePress;
}
headerbar button.titlebutton.minimize:active > image,
.titlebar button.titlebutton.minimize:active > image {
  background-image: none;
  background-color: $minPress;
}
headerbar button.titlebutton.maximize:active > image,
.titlebar button.titlebutton.maximize:active > image {
  background-image: none;
  background-color: $zoomPress;
}
headerbar button.titlebutton.close:backdrop > image,
headerbar button.titlebutton.minimize:backdrop > image,
headerbar button.titlebutton.maximize:backdrop > image,
.titlebar button.titlebutton.close:backdrop > image,
.titlebar button.titlebutton.minimize:backdrop > image,
.titlebar button.titlebutton.maximize:backdrop > image {
  background-image: none;
  background-color: rgba(155, 158, 165, 0.55);
  border-color: rgba(0, 0, 0, 0.12);
  box-shadow: none;
  color: transparent;
}
''';
}

/// Resolves the canonical GNOME/GTK `button-layout` string for [spec].
String gtkButtonLayoutForSpec(KitWindowFrameSpec spec) {
  final order = <String>[
    for (final k in spec.buttonOrder)
      switch (k) {
        KitWindowButtonKind.close => 'close',
        KitWindowButtonKind.minimize => 'minimize',
        KitWindowButtonKind.maximize => 'maximize',
      },
  ];
  final joined = order.isEmpty ? 'close,minimize,maximize' : order.join(',');
  return spec.buttonSide == KitWindowCaptionSide.left ? '$joined:' : ':$joined';
}

/// Injects or replaces the fenced block in [existing] without touching any
/// user content outside the markers.
String upsertWindowControlsBlock(String existing, String body) {
  final stripped = removeWindowControlsBlock(existing);
  final block = '$_kBeginMarker\n${body.trimRight()}\n$_kEndMarker\n';
  if (stripped.trim().isEmpty) return block;
  final sep = stripped.endsWith('\n\n')
      ? ''
      : (stripped.endsWith('\n') ? '\n' : '\n\n');
  return '$stripped$sep$block';
}

/// Removes only the fenced Denial window-controls block from [existing],
/// preserving all surrounding user CSS verbatim.
String removeWindowControlsBlock(String existing) {
  final start = existing.indexOf(_kBeginMarker);
  if (start < 0) return existing;
  final end = existing.indexOf(_kEndMarker, start);
  if (end < 0) return existing;
  final before = existing.substring(0, start);
  var after = existing.substring(end + _kEndMarker.length);
  if (after.startsWith('\n')) after = after.substring(1);
  if (before.isEmpty) return after;
  if (after.isEmpty) {
    if (before.endsWith('\n\n')) return before.substring(0, before.length - 1);
    return before;
  }
  return '$before$after';
}

/// Coordinator synchronizing GTK3/GTK4 CSS and `gsettings` button layout when
/// the user explicitly opts in (`gtkWindowControlsSyncEnabled == true`).
class GtkWindowControlsSync {
  GtkWindowControlsSync({
    Directory? configHome,
    this.runGsettings = true,
  }) : _configHome = configHome;

  final Directory? _configHome;
  final bool runGsettings;

  Directory get _resolvedConfigHome {
    if (_configHome != null) return _configHome;
    final xdg = Platform.environment['XDG_CONFIG_HOME'];
    if (xdg != null && xdg.trim().isNotEmpty) return Directory(xdg.trim());
    final home = Platform.environment['HOME'] ?? '/';
    return Directory('$home/.config');
  }

  File get gtk3CssFile => File('${_resolvedConfigHome.path}/gtk-3.0/gtk.css');
  File get gtk4CssFile => File('${_resolvedConfigHome.path}/gtk-4.0/gtk.css');
  File get gtk4SettingsFile =>
      File('${_resolvedConfigHome.path}/gtk-4.0/settings.ini');
  File get _gtk4LayoutBackupFile =>
      File('${_resolvedConfigHome.path}/gtk-4.0/.denial-decoration-layout.bak');

  /// Updates `gtk-decoration-layout` in `gtk-4.0/settings.ini` to `:` (no
  /// duplicate buttons inside `AdwHeaderBar` when Denial already draws an SSD
  /// frame around GTK4 apps), backing up the user's original value for
  /// byte-accurate restoration when disabled.
  void _setGtk4DecorationLayout(String? value) {
    if (value == null) {
      if (!_gtk4LayoutBackupFile.existsSync()) return;
      final orig = _gtk4LayoutBackupFile.readAsStringSync();
      try {
        _gtk4LayoutBackupFile.deleteSync();
      } on Object {
        // Best-effort backup cleanup.
      }
      if (!gtk4SettingsFile.existsSync()) return;
      final prev = gtk4SettingsFile.readAsStringSync();
      final lines = prev.split('\n');
      final out = <String>[];
      var replaced = false;
      for (final line in lines) {
        if (line.trimLeft().startsWith('gtk-decoration-layout=')) {
          if (orig.isNotEmpty) out.add(orig);
          replaced = true;
        } else {
          out.add(line);
        }
      }
      if (!replaced && orig.isNotEmpty) out.add(orig);
      _atomicWrite(gtk4SettingsFile, out.join('\n'));
      return;
    }

    final prev = gtk4SettingsFile.existsSync()
        ? gtk4SettingsFile.readAsStringSync()
        : '[Settings]\n';
    final lines = prev.split('\n');
    String? existingLine;
    for (final line in lines) {
      if (line.trimLeft().startsWith('gtk-decoration-layout=')) {
        existingLine = line;
        break;
      }
    }
    if (!_gtk4LayoutBackupFile.existsSync()) {
      _gtk4LayoutBackupFile.parent.createSync(recursive: true);
      _gtk4LayoutBackupFile.writeAsStringSync(existingLine ?? '');
    }
    final desired = 'gtk-decoration-layout=$value';
    if (existingLine == desired) return;
    final out = <String>[];
    var inserted = false;
    for (final line in lines) {
      if (line.trimLeft().startsWith('gtk-decoration-layout=')) {
        out.add(desired);
        inserted = true;
      } else {
        out.add(line);
      }
    }
    if (!inserted) {
      final idx = out.indexWhere((l) => l.trim() == '[Settings]');
      if (idx >= 0) {
        out.insert(idx + 1, desired);
      } else {
        out
          ..add('[Settings]')
          ..add(desired);
      }
    }
    _atomicWrite(gtk4SettingsFile, out.join('\n'));
  }

  void _atomicWrite(File target, String content) {
    target.parent.createSync(recursive: true);
    final tmp = File('${target.path}.denial-wc.tmp');
    tmp.writeAsStringSync(content);
    tmp.renameSync(target.path);
  }

  void _upsertFile(File target, String body) {
    final prev = target.existsSync() ? target.readAsStringSync() : '';
    final next = upsertWindowControlsBlock(prev, body);
    if (next == prev) return;
    _atomicWrite(target, next);
  }

  void _removeFromFile(File target) {
    if (!target.existsSync()) return;
    final prev = target.readAsStringSync();
    final next = removeWindowControlsBlock(prev);
    if (next == prev) return;
    if (next.trim().isEmpty) {
      try {
        target.deleteSync();
      } on Object {
        _atomicWrite(target, '');
      }
      return;
    }
    _atomicWrite(target, next);
  }

  void _setGsettingsLayout(String layout) {
    if (!runGsettings) return;
    unawaited(
      spawnDetachedFireAndForget('gsettings', <String>[
        'set',
        'org.gnome.desktop.wm.preferences',
        'button-layout',
        layout,
      ]),
    );
  }

  /// Applies [spec] when [enabled] is true, or cleanly removes our fenced CSS
  /// block and restores the default layout when [enabled] is false.
  void sync({
    required bool enabled,
    required KitWindowFrameSpec spec,
  }) {
    if (!enabled) {
      _removeFromFile(gtk3CssFile);
      _removeFromFile(gtk4CssFile);
      _setGtk4DecorationLayout(null);
      _setGsettingsLayout(':minimize,maximize,close');
      return;
    }

    _setGsettingsLayout(gtkButtonLayoutForSpec(spec));

    if (spec.buttonStyle == KitWindowButtonStyle.trafficLights) {
      _upsertFile(
        gtk3CssFile,
        buildMacTrafficLightsGtkCss(spec: spec, gtk4: false),
      );
      _upsertFile(
        gtk4CssFile,
        buildMacTrafficLightsGtkCss(spec: spec, gtk4: true),
      );
      // Denial wraps GTK4/libadwaita apps in an SSD frame (drawing our full
      // macOS traffic-light titlebar). Clearing gtk-4.0's internal
      // gtk-decoration-layout prevents a second duplicate row of close/min/max
      // buttons from appearing inside AdwHeaderBar (e.g. Nautilus).
      _setGtk4DecorationLayout(':');
    } else {
      _removeFromFile(gtk3CssFile);
      _removeFromFile(gtk4CssFile);
      _setGtk4DecorationLayout(null);
    }
  }
}
