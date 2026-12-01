import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:denial_shell_kit/detached_run.dart';

/// Discovers active Linux wireless interface names (e.g. `wlan0`, `wlo1`,
/// `wlp2s0`) dynamically via `/sys/class/net/*/wireless`.
List<String> discoverWirelessInterfaces({
  String netSysRoot = '/sys/class/net',
}) {
  final root = Directory(netSysRoot);
  if (!root.existsSync()) return const <String>[];
  final names = <String>[];
  try {
    for (final entry in root.listSync(followLinks: true)) {
      if (entry is! Directory) continue;
      final name = entry.uri.pathSegments.lastWhere(
        (segment) => segment.isNotEmpty,
        orElse: () => '',
      );
      if (name.isEmpty) continue;
      if (Directory('${entry.path}/wireless').existsSync()) {
        names.add(name);
      }
    }
  } on FileSystemException {
    return const <String>[];
  }
  names.sort();
  return List<String>.unmodifiable(names);
}

/// Decodes `iw`'s `\xNN` escaped UTF-8 bytes inside `SSID:` lines back into the
/// exact decoded [String] exposed by NetworkManager / `WifiNetwork.ssid`.
String unescapeIwSsid(String raw) {
  if (raw.isEmpty) return '';
  final bytes = <int>[];
  var index = 0;
  while (index < raw.length) {
    if (index + 3 < raw.length &&
        raw.codeUnitAt(index) == 0x5c /* \ */ &&
        raw.codeUnitAt(index + 1) == 0x78 /* x */ ) {
      final hex = raw.substring(index + 2, index + 4);
      final parsed = int.tryParse(hex, radix: 16);
      if (parsed != null) {
        bytes.add(parsed);
        index += 4;
        continue;
      }
    }
    if (index + 1 < raw.length && raw.codeUnitAt(index) == 0x5c /* \ */ ) {
      final next = raw.codeUnitAt(index + 1);
      if (next == 0x5c /* \ */ ) {
        bytes.add(0x5c);
        index += 2;
        continue;
      }
    }
    bytes.addAll(utf8.encode(raw[index]));
    index++;
  }
  // Hidden SSIDs can appear as all NUL bytes; treat those as empty.
  if (bytes.every((b) => b == 0)) return '';
  return utf8.decode(bytes, allowMalformed: true);
}

final RegExp _appleVendorIe = RegExp(
  r'Vendor specific:\s*OUI\s*00:17:f2,\s*data:\s*06(?:\s|$)',
  caseSensitive: false,
);
final RegExp _appleUnknownIe = RegExp(
  r'Unknown IE\s*\(221\):\s*00\s+17\s+f2\s+06(?:\s|$)',
  caseSensitive: false,
);
const String _androidMeteredHex =
    '41 4e 44 52 4f 49 44 5f 4d 45 54 45 52 45 44';

bool _isHotspotIeLine(String line) {
  final trimmed = line.trim();
  if (_appleVendorIe.hasMatch(trimmed) || _appleUnknownIe.hasMatch(trimmed)) {
    return true;
  }
  if (trimmed.startsWith('Vendor specific:') ||
      trimmed.startsWith('Unknown IE (221):')) {
    if (trimmed.contains('ANDROID_METERED')) return true;
    final normalizedHex = trimmed
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
    if (normalizedHex.contains(_androidMeteredHex)) return true;
  }
  return false;
}

/// Parses `iw dev <iface> scan dump -u` stdout and returns every non-empty SSID
/// carrying an explicit mobile hotspot protocol signature:
/// - Apple Personal Hotspot Vendor-Specific IE (`OUI 00:17:f2`, subtype `06`)
/// - Explicit `ANDROID_METERED` Vendor IE tag
Set<String> parseIwScanDumpHotspots(String output) {
  final hotspots = <String>{};
  String currentSsid = '';
  bool currentIsHotspot = false;

  void flush() {
    if (currentIsHotspot && currentSsid.isNotEmpty) {
      hotspots.add(currentSsid);
    }
    currentSsid = '';
    currentIsHotspot = false;
  }

  for (final line in LineSplitter.split(output)) {
    if (line.startsWith('BSS ')) {
      flush();
      continue;
    }
    final trimmed = line.trim();
    if (trimmed.startsWith('SSID:')) {
      final raw = trimmed.substring(5).trimLeft();
      currentSsid = unescapeIwSsid(raw);
      continue;
    }
    if (!currentIsHotspot && _isHotspotIeLine(trimmed)) {
      currentIsHotspot = true;
    }
  }
  flush();
  return hotspots;
}

/// Pluggable per-SSID personal hotspot classifier backed by generic Linux
/// interfaces (`nl80211` scan dump cache + NetworkManager D-Bus metered state)
/// and minimal local overrides.
class WifiHotspotStore {
  WifiHotspotStore({
    File? storeFile,
    this.netSysRoot = '/sys/class/net',
  }) : _storeFileOverride = storeFile;

  final File? _storeFileOverride;
  final String netSysRoot;

  final Set<String> _beaconHotspots = <String>{};
  final Set<String> _meteredHotspots = <String>{};
  final Set<String> _nmMeteredSettings = <String>{};
  final Set<String> _manualHotspots = <String>{};
  final Set<String> _manualExcluded = <String>{};
  final Set<void Function()> _listeners = <void Function()>{};

  bool _loaded = false;
  bool _refreshing = false;

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  File? get _storeFile {
    if (_storeFileOverride != null) return _storeFileOverride;
    final home = Platform.environment['HOME'];
    if (home == null || home.isEmpty) return null;
    final xdg = Platform.environment['XDG_CONFIG_HOME'];
    final root = xdg != null && xdg.startsWith('/') ? xdg : '$home/.config';
    return File('$root/denial/plugins/denial_topbar_hotspots.json');
  }

  void _ensureLoadedSync() {
    if (_loaded) return;
    _loaded = true;
    final file = _storeFile;
    if (file == null) return;
    try {
      if (!file.existsSync()) return;
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map<String, dynamic>) return;
      void readSet(String key, Set<String> target) {
        final raw = decoded[key];
        if (raw is! List) return;
        for (final entry in raw) {
          if (entry is String && entry.isNotEmpty) target.add(entry);
        }
      }
      readSet('manual', _manualHotspots);
      readSet('excluded', _manualExcluded);
      readSet('metered', _meteredHotspots);
    } on FileSystemException {
      // Ignore corrupt or inaccessible cache files cleanly.
    } on FormatException {
      // Ignore malformed JSON cache files cleanly.
    }
  }

  void _saveSync() {
    final file = _storeFile;
    if (file == null) return;
    try {
      file.parent.createSync(recursive: true);
      final payload = jsonEncode(<String, dynamic>{
        'manual': _manualHotspots.toList()..sort(),
        'excluded': _manualExcluded.toList()..sort(),
        'metered': _meteredHotspots.toList()..sort(),
      });
      final tmp = File('${file.path}.tmp');
      tmp.writeAsStringSync(payload);
      tmp.renameSync(file.path);
    } on FileSystemException {
      // Best-effort persistence; never crash UI if config dir is read-only.
    }
  }

  bool isHotspot(String ssid) {
    if (ssid.isEmpty) return false;
    _ensureLoadedSync();
    if (_manualHotspots.contains(ssid)) return true;
    if (_manualExcluded.contains(ssid)) return false;
    return _beaconHotspots.contains(ssid) ||
        _meteredHotspots.contains(ssid) ||
        _nmMeteredSettings.contains(ssid);
  }

  /// Records a user's explicit Personal Hotspot classification for [ssid].
  void setManualHotspot(String ssid, bool hotspot) {
    if (ssid.isEmpty) return;
    _ensureLoadedSync();
    final before = isHotspot(ssid);
    if (hotspot) {
      _manualExcluded.remove(ssid);
      _manualHotspots.add(ssid);
    } else {
      _manualHotspots.remove(ssid);
      _meteredHotspots.remove(ssid);
      _manualExcluded.add(ssid);
    }
    _saveSync();
    if (isHotspot(ssid) != before) {
      _notify();
    }
  }

  Set<String> _effectiveSignature() => <String>{
    ..._manualHotspots,
    ..._beaconHotspots,
    ..._meteredHotspots,
    ..._nmMeteredSettings,
  }.difference(_manualExcluded);

  /// Queries cached 802.11 scan IEs (`iw scan dump -u`) and NetworkManager
  /// D-Bus `Metered` / saved profile settings once on demand. Never schedules
  /// background polling or active RF scans.
  Future<void> refresh({String? connectedSsid}) async {
    _ensureLoadedSync();
    if (_refreshing) return;
    _refreshing = true;
    final before = _effectiveSignature();
    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        _probeIwBeacons(),
        _probeNetworkManagerMetered(connectedSsid),
      ]);
      final beaconFound = results[0] as Set<String>;
      final nmResult =
          results[1] as ({String? activeMeteredSsid, Set<String> settingMetered});
      _beaconHotspots
        ..clear()
        ..addAll(beaconFound);
      _nmMeteredSettings
        ..clear()
        ..addAll(nmResult.settingMetered);
      var saveNeeded = false;
      final activeMetered = nmResult.activeMeteredSsid;
      if (activeMetered != null &&
          activeMetered.isNotEmpty &&
          !_manualExcluded.contains(activeMetered) &&
          _meteredHotspots.add(activeMetered)) {
        saveNeeded = true;
      }
      if (saveNeeded) {
        _saveSync();
      }
      final after = _effectiveSignature();
      if (after.length != before.length || !after.containsAll(before)) {
        _notify();
      }
    } finally {
      _refreshing = false;
    }
  }

  Future<Set<String>> _probeIwBeacons() async {
    final ifaces = discoverWirelessInterfaces(netSysRoot: netSysRoot);
    if (ifaces.isEmpty) return const <String>{};
    final found = <String>{};
    for (final iface in ifaces) {
      final res = await runDetached(
        'iw',
        <String>['dev', iface, 'scan', 'dump', '-u'],
        timeout: const Duration(milliseconds: 1200),
        maxOutputBytes: 256 * 1024,
      );
      if (res.exitCode == 0 && res.stdout.isNotEmpty) {
        found.addAll(parseIwScanDumpHotspots(res.stdout));
      }
    }
    return found;
  }

  Future<({String? activeMeteredSsid, Set<String> settingMetered})>
  _probeNetworkManagerMetered(String? connectedSsid) async {
    const nmService = 'org.freedesktop.NetworkManager';
    const nmInterface = 'org.freedesktop.NetworkManager';
    const nmPath = '/org/freedesktop/NetworkManager';
    const settingsPath = '/org/freedesktop/NetworkManager/Settings';
    const settingsInterface = 'org.freedesktop.NetworkManager.Settings';
    const connectionInterface =
        'org.freedesktop.NetworkManager.Settings.Connection';
    const timeout = Duration(seconds: 2);

    String? activeMeteredSsid;
    final settingMetered = <String>{};
    DBusClient? client;
    try {
      client = DBusClient.system();
      final nm = DBusRemoteObject(
        client,
        name: nmService,
        path: DBusObjectPath(nmPath),
      );
      if (connectedSsid != null && connectedSsid.isNotEmpty) {
        final primaryType = await nm
            .getProperty(
              nmInterface,
              'PrimaryConnectionType',
              signature: DBusSignature('s'),
            )
            .timeout(timeout);
        if (primaryType.asString() == '802-11-wireless') {
          final metered = await nm
              .getProperty(nmInterface, 'Metered', signature: DBusSignature('u'))
              .timeout(timeout);
          final code = metered.asUint32();
          // NetworkManager NMMetered: 1 = YES, 3 = GUESS_YES (ANDROID_METERED).
          if (code == 1 || code == 3) {
            activeMeteredSsid = connectedSsid;
          }
        }
      }

      final settingsObj = DBusRemoteObject(
        client,
        name: nmService,
        path: DBusObjectPath(settingsPath),
      );
      final listRes = await settingsObj
          .callMethod(
            settingsInterface,
            'ListConnections',
            const <DBusValue>[],
            replySignature: DBusSignature('ao'),
          )
          .timeout(timeout);
      if (listRes.returnValues.isNotEmpty) {
        final paths = listRes.returnValues.first.asObjectPathArray().take(64);
        for (final path in paths) {
          final connObj = DBusRemoteObject(client, name: nmService, path: path);
          final connRes = await connObj
              .callMethod(
                connectionInterface,
                'GetSettings',
                const <DBusValue>[],
                replySignature: DBusSignature('a{sa{sv}}'),
              )
              .timeout(timeout);
          if (connRes.returnValues.isEmpty) continue;
          final rawOuter = connRes.returnValues.first;
          if (rawOuter is! DBusDict) continue;
          final outer = rawOuter.asStringVariantDict();
          final connSection = outer['connection'];
          final wifiSection = outer['802-11-wireless'];
          if (connSection is! DBusDict || wifiSection is! DBusDict) continue;
          final connMap = connSection.asStringVariantDict();
          final meteredVal = connMap['metered'];
          final isExplicitMetered =
              meteredVal is DBusUint32 && meteredVal.value == 1;
          if (!isExplicitMetered) continue;
          final wifiMap = wifiSection.asStringVariantDict();
          final ssidVal = wifiMap['ssid'];
          if (ssidVal is DBusArray) {
            final ssidBytes = ssidVal.asByteArray().toList();
            if (ssidBytes.isNotEmpty) {
              final ssid = utf8.decode(ssidBytes, allowMalformed: true);
              if (ssid.isNotEmpty) {
                settingMetered.add(ssid);
              }
            }
          }
        }
      }
    } catch (_) {
      // Gracefully degrade when NetworkManager is absent or D-Bus denies access.
    } finally {
      if (client != null) {
        await client.close();
      }
    }
    return (
      activeMeteredSsid: activeMeteredSsid,
      settingMetered: settingMetered,
    );
  }
}

/// Shared plugin-level personal hotspot store.
final WifiHotspotStore wifiHotspotStore = WifiHotspotStore();
