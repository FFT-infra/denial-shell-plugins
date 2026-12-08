final RegExp _ephemeralBusPrefixRe = RegExp(r'^:?\d+\.\d+(?:[/:]|$)');
final RegExp _ephemeralBusExactRe = RegExp(r'^:?\d+\.\d+$');
final RegExp _pidInstanceRe = RegExp(r'^\d+(?:-\d+)+$');
final RegExp _sniPrefixRe = RegExp(r'^org\.(?:kde|freedesktop)\.StatusNotifierItem-');

String _normalizeTrayId(String id) {
  var raw = id.trim();
  if (raw.startsWith('status_notifier::')) {
    raw = raw.substring('status_notifier::'.length);
  } else if (raw.startsWith('status_notifier:')) {
    raw = raw.substring('status_notifier:'.length);
  } else if (raw.startsWith('status-notifier:')) {
    raw = raw.substring('status-notifier:'.length);
  }
  // `status_notifier::1.84` collapses `status_notifier:` + `:1.84`; restore `:`.
  if (!raw.startsWith(':') && _ephemeralBusPrefixRe.hasMatch(raw)) {
    raw = ':$raw';
  }
  return raw.replaceAll('::/', ':/');
}

/// Where a tray item lives on the session bus, from the watcher's
/// `service/path` form. A bare service uses the default object path.
({String service, String path})? trayAddress(String id) {
  final normalized = _normalizeTrayId(id);
  if (normalized.isEmpty) return null;
  final colonSlash = normalized.indexOf(':/');
  final slash = normalized.indexOf('/');
  final String service;
  final String path;
  if (colonSlash >= 0 && (slash < 0 || colonSlash < slash)) {
    service = normalized.substring(0, colonSlash);
    path = normalized.substring(colonSlash + 1);
  } else {
    service = slash < 0 ? normalized : normalized.substring(0, slash);
    path = slash < 0 ? '/StatusNotifierItem' : normalized.substring(slash);
  }
  if (!path.startsWith('/')) return null;
  final unique = RegExp(r'^:\d+\.\d+$').hasMatch(service);
  final named = RegExp(r'^[A-Za-z_][\w-]*(\.[A-Za-z_][\w-]*)+$')
      .hasMatch(service);
  if (!unique && !named) return null;
  return (service: service, path: path);
}

/// Whether [key] identifies an ephemeral D-Bus address or generic SNI object
/// path that must not be shown literally or persisted as a permanent rule.
bool isEphemeralTrayKey(String key) {
  final k = key.trim();
  if (k.isEmpty) return true;
  if (k.startsWith('status_notifier:') || k.startsWith('status-notifier:')) {
    return true;
  }
  if (_ephemeralBusPrefixRe.hasMatch(k)) return true;
  if (k.contains('/StatusNotifierItem') || k.contains('/org/ayatana/')) {
    return true;
  }
  if (k.startsWith('org.kde.StatusNotifierItem-') ||
      k.startsWith('org.freedesktop.StatusNotifierItem-')) {
    return true;
  }
  return k == 'StatusNotifierItem' || k == 'Tray App';
}

/// A readable stand-in for an id nothing could be learnt about.
String trayFallbackName(String id) {
  final normalized = _normalizeTrayId(id);
  final pathLike = normalized.contains(':/')
      ? normalized.replaceFirst(':/', '/')
      : normalized;
  final parts = pathLike
      .split('/')
      .where((part) => part.isNotEmpty)
      .toList(growable: false);
  final tail = parts.isNotEmpty ? parts.last : pathLike;
  final name = tail.replaceFirst(_sniPrefixRe, '').trim();
  if (name.isEmpty ||
      _ephemeralBusExactRe.hasMatch(name) ||
      _pidInstanceRe.hasMatch(name) ||
      name.startsWith('status_notifier:') ||
      name.startsWith('status-notifier:')) {
    return 'Tray App';
  }
  return name.length > 28 ? '${name.substring(0, 27)}…' : name;
}
