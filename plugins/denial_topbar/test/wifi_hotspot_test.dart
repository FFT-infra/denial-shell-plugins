import 'dart:io';

import 'package:denial_topbar/src/wifi_hotspot_probe.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('FAIL: $message');
}

void main() {
  // 1. unescapeIwSsid handles plain ASCII, UTF-8 hex escapes, and hidden NULs.
  _expect(unescapeIwSsid('PhoneHotspot') == 'PhoneHotspot', 'plain ASCII SSID');
  _expect(
    unescapeIwSsid(r'\xe4\xb8\xad\xe6\x96\x87\xe7\x83\xad\xe7\x82\xb9') ==
        '中文热点',
    'UTF-8 hex escaped Chinese SSID',
  );
  _expect(
    unescapeIwSsid(r"Alice\xe2\x80\x99s iPhone") == 'Alice’s iPhone',
    'mixed ASCII and hex escaped apostrophe',
  );
  _expect(
    unescapeIwSsid(r'\x00\x00\x00\x00') == '',
    'NUL-padded hidden SSID is treated as empty',
  );

  // 2. parseIwScanDumpHotspots detects explicit mobile hotspot signatures and
  // rejects ordinary APs / non-hotspot Apple OUI subtypes.
  const sampleScan = r'''
BSS 02:00:00:00:00:01(on wlp1s0) -- associated
	SSID: HomeRouter
		 * Manufacturer: Ralink Technology, Corp.
	Vendor specific: OUI 00:0c:e7, data: 00 00 00 00 bf 0c b1
BSS 12:34:56:78:9a:bc(on wlp1s0)
	SSID: PhoneHotspot
	Vendor specific: OUI 00:17:f2, data: 06 01 01 03 01 00 00
BSS 22:33:44:55:66:77(on wlp1s0)
	SSID: AppleAirportExtreme
	Vendor specific: OUI 00:17:f2, data: 01 02 03 04
BSS 32:33:44:55:66:88(on wlp1s0)
	SSID: \xe5\xb0\x8f\xe6\x98\x8e\xe7\x9a\x84iPhone
	Unknown IE (221): 00 17 f2 06 01 01 03 01 00 00
BSS 42:33:44:55:66:99(on wlp1s0)
	SSID: MeteredPhone
	Vendor specific: OUI 00:50:f2, data: 41 4e 44 52 4f 49 44 5f 4d 45 54 45 52 45 44
''';
  final detected = parseIwScanDumpHotspots(sampleScan);
  _expect(detected.contains('PhoneHotspot'), 'detects Apple 00:17:f2 subtype 06');
  _expect(detected.contains('小明的iPhone'), 'detects Unknown IE 221 + UTF-8 SSID');
  _expect(
    detected.contains('MeteredPhone'),
    'detects explicit ANDROID_METERED IE',
  );
  _expect(!detected.contains('HomeRouter'), 'ignores Ralink AP');
  _expect(
    !detected.contains('AppleAirportExtreme'),
    'ignores Apple 00:17:f2 non-06 subtype (router)',
  );

  // 3. discoverWirelessInterfaces enumerates only interfaces with /wireless.
  final tmpDir = Directory.systemTemp.createTempSync('denial_hotspot_test_');
  try {
    final sysNet = Directory('${tmpDir.path}/net')..createSync();
    Directory('${sysNet.path}/eth0').createSync();
    Directory('${sysNet.path}/lo').createSync();
    Directory('${sysNet.path}/wlp2s0/wireless').createSync(recursive: true);
    Directory('${sysNet.path}/wlan0/wireless').createSync(recursive: true);

    final ifaces = discoverWirelessInterfaces(netSysRoot: sysNet.path);
    _expect(
      ifaces.length == 2 && ifaces[0] == 'wlan0' && ifaces[1] == 'wlp2s0',
      'discovers wireless interfaces dynamically sorted ($ifaces)',
    );

    // 4. WifiHotspotStore precedence & atomic persistence round-trip.
    final storeFile = File('${tmpDir.path}/hotspots.json');
    final store = WifiHotspotStore(storeFile: storeFile, netSysRoot: sysNet.path);
    var notifications = 0;
    store.addListener(() => notifications++);

    _expect(!store.isHotspot('CustomAP'), 'unknown SSID defaults false');
    store.setManualHotspot('CustomAP', true);
    _expect(store.isHotspot('CustomAP'), 'manual hotspot becomes true');
    _expect(notifications == 1, 'notifies listener on add');

    store.setManualHotspot('CustomAP', false);
    _expect(!store.isHotspot('CustomAP'), 'manual exclusion clears hotspot');
    _expect(notifications == 2, 'notifies listener on remove');

    final reloaded = WifiHotspotStore(storeFile: storeFile, netSysRoot: sysNet.path);
    _expect(
      !reloaded.isHotspot('CustomAP'),
      'excluded SSID stays excluded after reload',
    );
    reloaded.setManualHotspot('MyPhone', true);

    final reloaded2 = WifiHotspotStore(
      storeFile: storeFile,
      netSysRoot: sysNet.path,
    );
    _expect(
      reloaded2.isHotspot('MyPhone'),
      'manual hotspot survives reload from JSON',
    );
  } finally {
    tmpDir.deleteSync(recursive: true);
  }
}
