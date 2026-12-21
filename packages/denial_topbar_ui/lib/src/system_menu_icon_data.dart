import 'dart:io';

/// Built-in choices for the top-left System Menu icon.
const List<String> systemMenuIconIds = <String>[
  'auto',
  'apple',
  'fedora',
  'arch',
  'ubuntu',
  'debian',
  'nixos',
  'manjaro',
  'denial',
  'grid',
  'terminal',
  'spark',
  'power',
];

const Set<String> knownSystemMenuIcons = <String>{
  'auto',
  'apple',
  'fedora',
  'arch',
  'ubuntu',
  'debian',
  'nixos',
  'manjaro',
  'denial',
  'grid',
  'terminal',
  'spark',
  'power',
};

String? _cachedDetectedIconId;

/// Returns a known icon id or `'auto'` when [raw] is unrecognized.
String sanitizeSystemMenuIcon(Object? raw) {
  if (raw is! String) return 'auto';
  final normalized = raw.trim().toLowerCase();
  return knownSystemMenuIcons.contains(normalized) ? normalized : 'auto';
}

String _readOsRelease() {
  for (final path in const <String>['/etc/os-release', '/usr/lib/os-release']) {
    try {
      final text = File(path).readAsStringSync();
      if (text.trim().isNotEmpty) return text;
    } on FileSystemException {
      continue;
    }
  }
  return '';
}

List<String> _osReleaseTokens(String text) {
  var id = '';
  final idLike = <String>[];
  for (final rawLine in text.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final eq = line.indexOf('=');
    if (eq <= 0) continue;
    final key = line.substring(0, eq).trim();
    var value = line.substring(eq + 1).trim();
    if ((value.startsWith('"') && value.endsWith('"')) ||
        (value.startsWith("'") && value.endsWith("'"))) {
      if (value.length >= 2) {
        value = value.substring(1, value.length - 1);
      }
    }
    value = value.toLowerCase();
    if (key == 'ID') {
      id = value;
    } else if (key == 'ID_LIKE') {
      idLike.addAll(value.split(RegExp(r'\s+')).where((s) => s.isNotEmpty));
    }
  }
  return <String>[
    if (id.isNotEmpty) id,
    ...idLike,
  ];
}

/// Detects an appropriate built-in distro mark from `/etc/os-release`
/// (or a supplied [osRelease] string in unit tests), defaulting to `'denial'`.
String detectSystemDistroIconId({String? osRelease}) {
  if (osRelease == null && _cachedDetectedIconId != null) {
    return _cachedDetectedIconId!;
  }
  final tokens = _osReleaseTokens(osRelease ?? _readOsRelease());
  String detected = 'denial';
  for (final token in tokens) {
    switch (token) {
      case 'fedora' || 'rhel' || 'centos' || 'nobara' || 'bazzite' || 'bluefin':
        detected = 'fedora';
      case 'manjaro':
        detected = 'manjaro';
      case 'arch' || 'cachyos' || 'endeavouros' || 'garuda':
        detected = 'arch';
      case 'ubuntu' || 'pop' || 'linuxmint' || 'elementary' || 'zorin':
        detected = 'ubuntu';
      case 'debian' || 'kali' || 'raspbian':
        detected = 'debian';
      case 'nixos':
        detected = 'nixos';
    }
    if (detected != 'denial') break;
  }
  if (osRelease == null) {
    _cachedDetectedIconId = detected;
  }
  return detected;
}

/// Resolves [configured] (`'auto'` detects the running distro; explicit ids
/// resolve directly to themselves or fallback to auto detection if invalid).
String resolveSystemMenuIconId(String configured, {String? osRelease}) {
  final sanitized = sanitizeSystemMenuIcon(configured);
  if (sanitized == 'auto') {
    return detectSystemDistroIconId(osRelease: osRelease);
  }
  return sanitized;
}
