import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

/// Linux `input-event-codes.h` key codes for Alt, Super/Meta, and Ctrl.
const int kEvdevKeyLeftCtrl = 29;
const int kEvdevKeyLeftAlt = 56;
const int kEvdevKeyRightCtrl = 97;
const int kEvdevKeyRightAlt = 100;
const int kEvdevKeyLeftMeta = 125;
const int kEvdevKeyRightMeta = 126;

/// Size in bytes of the `EV_KEY` bitmask buffer (`96 * 8 = 768 >= KEY_MAX`).
const int kEvdevKeyBitsLength = 96;

/// `_IOC(_IOC_READ, 'E', 0x20 + EV_KEY(1), 96)` (`EVIOCGBIT(EV_KEY, 96)`).
const int _kEviocgbitKey96 = 0x80604521;

/// `_IOC(_IOC_READ, 'E', 0x18, 96)` (`EVIOCGKEY(96)`).
const int _kEviocgkey96 = 0x80604518;

/// Which hardware modifier families should commit the window switcher on
/// release.
class EvdevModifierMask {
  const EvdevModifierMask({
    this.alt = true,
    this.superKey = true,
    this.ctrl = false,
  });

  static const EvdevModifierMask altOrSuper = EvdevModifierMask(
    alt: true,
    superKey: true,
    ctrl: false,
  );

  static const EvdevModifierMask none = EvdevModifierMask(
    alt: false,
    superKey: false,
    ctrl: false,
  );

  final bool alt;
  final bool superKey;
  final bool ctrl;

  bool get hasAny => alt || superKey || ctrl;
}

/// Returns true when [keyCode] is set in a Linux `EV_KEY` bitmask [bits].
bool evdevKeyBitIsSet(List<int> bits, int keyCode) {
  if (keyCode < 0) return false;
  final byteIndex = keyCode >> 3;
  if (byteIndex >= bits.length) return false;
  return (bits[byteIndex] & (1 << (keyCode & 7))) != 0;
}

/// Returns true when any modifier enabled in [mask] is set in a Linux `EV_KEY`
/// bitmask [bits].
bool evdevHasModifierBit(
  List<int> bits, {
  EvdevModifierMask mask = EvdevModifierMask.altOrSuper,
}) =>
    (mask.alt &&
        (evdevKeyBitIsSet(bits, kEvdevKeyLeftAlt) ||
            evdevKeyBitIsSet(bits, kEvdevKeyRightAlt))) ||
    (mask.superKey &&
        (evdevKeyBitIsSet(bits, kEvdevKeyLeftMeta) ||
            evdevKeyBitIsSet(bits, kEvdevKeyRightMeta))) ||
    (mask.ctrl &&
        (evdevKeyBitIsSet(bits, kEvdevKeyLeftCtrl) ||
            evdevKeyBitIsSet(bits, kEvdevKeyRightCtrl)));

/// Returns true when any of Left/Right Alt or Left/Right Super/Meta is set in
/// a Linux `EV_KEY` bitmask [bits].
bool evdevHasAltOrSuperBit(List<int> bits) =>
    evdevHasModifierBit(bits, mask: EvdevModifierMask.altOrSuper);

/// Parses Denial's `shortcuts.json` structure to determine which modifier keys
/// are bound to `denial_shell.window_switcher_next` / `_prev`.
///
/// Returns [EvdevModifierMask.altOrSuper] if no switcher shortcut is present,
/// or [EvdevModifierMask.none] if explicitly bound to a bare key with no
/// modifier (e.g. `F8`).
EvdevModifierMask parseDenialSwitcherShortcutModifiers(Object? decoded) {
  if (decoded is! Map) return EvdevModifierMask.altOrSuper;
  final rawList = decoded['shortcuts'];
  if (rawList is! List) return EvdevModifierMask.altOrSuper;
  var matchedAny = false;
  var alt = false;
  var superKey = false;
  var ctrl = false;
  for (final item in rawList) {
    if (item is! Map) continue;
    final target = item['target'];
    if (target is! Map) continue;
    final id = target['id']?.toString() ?? '';
    if (id != 'denial_shell.window_switcher_next' &&
        id != 'denial_shell.window_switcher_prev') {
      continue;
    }
    matchedAny = true;
    final shortcut = item['shortcut']?.toString() ?? '';
    for (final rawPart in shortcut.split('+')) {
      final part = rawPart.trim().toLowerCase();
      if (part == 'alt' || part == 'option') alt = true;
      if (part == 'super' || part == 'meta' || part == 'cmd' || part == 'win') {
        superKey = true;
      }
      if (part == 'ctrl' || part == 'control') ctrl = true;
    }
  }
  if (!matchedAny) return EvdevModifierMask.altOrSuper;
  return EvdevModifierMask(alt: alt, superKey: superKey, ctrl: ctrl);
}

/// Reads `$HOME/.config/denial/shortcuts.json` to resolve the bound modifier
/// family for the window switcher without ever throwing.
EvdevModifierMask readDenialSwitcherShortcutModifiers() {
  try {
    final home = Platform.environment['HOME'];
    if (home == null || home.isEmpty) return EvdevModifierMask.altOrSuper;
    final file = File('$home/.config/denial/shortcuts.json');
    if (!file.existsSync()) return EvdevModifierMask.altOrSuper;
    final decoded = jsonDecode(file.readAsStringSync());
    return parseDenialSwitcherShortcutModifiers(decoded);
  } catch (_) {
    return EvdevModifierMask.altOrSuper;
  }
}

typedef _OpenNative = Int32 Function(Pointer<Uint8>, Int32);
typedef _OpenDart = int Function(Pointer<Uint8>, int);
typedef _CloseNative = Int32 Function(Int32);
typedef _CloseDart = int Function(int);
typedef _IoctlNative =
    Int32 Function(Int32, UnsignedLong, VarArgs<(Pointer<Uint8>,)>);
typedef _IoctlDart = int Function(int, int, Pointer<Uint8>);
typedef _MallocNative = Pointer<Uint8> Function(Size);
typedef _MallocDart = Pointer<Uint8> Function(int);
typedef _FreeNative = Void Function(Pointer<Uint8>);
typedef _FreeDart = void Function(Pointer<Uint8>);

class _LibcEvdev {
  _LibcEvdev._(this.open, this.close, this.ioctl, this.malloc, this.free);

  final _OpenDart open;
  final _CloseDart close;
  final _IoctlDart ioctl;
  final _MallocDart malloc;
  final _FreeDart free;

  static _LibcEvdev? _cached;
  static bool _attempted = false;

  static _LibcEvdev? tryLoad() {
    if (_attempted) return _cached;
    _attempted = true;
    if (!Platform.isLinux) return null;
    try {
      final libc = DynamicLibrary.process();
      _cached = _LibcEvdev._(
        libc.lookupFunction<_OpenNative, _OpenDart>('open'),
        libc.lookupFunction<_CloseNative, _CloseDart>('close'),
        libc.lookupFunction<_IoctlNative, _IoctlDart>('ioctl'),
        libc.lookupFunction<_MallocNative, _MallocDart>('malloc'),
        libc.lookupFunction<_FreeNative, _FreeDart>('free'),
      );
    } catch (_) {
      _cached = null;
    }
    return _cached;
  }
}

/// Zero-subprocess, read-only Linux `EVIOCGKEY` modifier state probe.
///
/// Used exclusively while the global Alt-Tab / Super-Tab window switcher is
/// open: queries only the configured modifier bits via `ioctl(EVIOCGKEY)`
/// without ever calling `read()` on any input device, so releasing `Alt`,
/// `Super`, or `Ctrl` commits immediately even when the compositor routed the
/// modifier key-up to the previously focused Wayland client instead of Flutter.
///
/// Degrades cleanly (returns `null`) on non-Linux hosts or when the user does
/// not have read access to `/dev/input/event*`.
class EvdevModifierProbe {
  final List<int> _fds = <int>[];
  Pointer<Uint8>? _buf;

  bool get isAvailable => _fds.isNotEmpty && _buf != null;

  /// Scans `/dev/input/event*` for readable keyboard devices supporting any
  /// modifier in [mask]. Safe to call repeatedly; always pair with [close].
  void open({EvdevModifierMask mask = EvdevModifierMask.altOrSuper}) {
    close();
    if (!mask.hasAny) return;
    final libc = _LibcEvdev.tryLoad();
    if (libc == null) return;
    final inputDir = Directory('/dev/input');
    if (!inputDir.existsSync()) return;

    final buf = libc.malloc(kEvdevKeyBitsLength);
    final pathBuf = libc.malloc(128);
    if (buf == nullptr || pathBuf == nullptr) {
      if (buf != nullptr) libc.free(buf);
      if (pathBuf != nullptr) libc.free(pathBuf);
      return;
    }

    try {
      final pathView = pathBuf.asTypedList(128);
      final bitsView = buf.asTypedList(kEvdevKeyBitsLength);
      List<FileSystemEntity> entries;
      try {
        entries = inputDir.listSync(followLinks: false);
      } catch (_) {
        entries = const <FileSystemEntity>[];
      }
      for (final ent in entries) {
        final path = ent.path;
        final slash = path.lastIndexOf('/');
        final name = slash >= 0 ? path.substring(slash + 1) : path;
        if (!name.startsWith('event')) continue;
        final units = path.codeUnits;
        if (units.isEmpty || units.length >= 127) continue;
        for (var i = 0; i < units.length; i++) {
          pathView[i] = units[i];
        }
        pathView[units.length] = 0;

        final fd = libc.open(pathBuf, 0); // O_RDONLY
        if (fd < 0) continue;

        bitsView.fillRange(0, kEvdevKeyBitsLength, 0);
        final rc = libc.ioctl(fd, _kEviocgbitKey96, buf);
        if (rc >= 0 && evdevHasModifierBit(bitsView, mask: mask)) {
          _fds.add(fd);
        } else {
          libc.close(fd);
        }
      }
    } finally {
      libc.free(pathBuf);
    }

    if (_fds.isEmpty) {
      libc.free(buf);
    } else {
      _buf = buf;
    }
  }

  /// Returns `true` if any modifier in [mask] is currently depressed on any
  /// open keyboard device, `false` if none are depressed, or `null` if kernel
  /// evdev state is unavailable (missing permissions or non-Linux).
  bool? isModifierHeld({EvdevModifierMask mask = EvdevModifierMask.altOrSuper}) {
    final buf = _buf;
    final libc = _LibcEvdev.tryLoad();
    if (buf == null || libc == null || _fds.isEmpty) return null;
    final bitsView = buf.asTypedList(kEvdevKeyBitsLength);
    var queried = 0;
    for (final fd in _fds) {
      bitsView.fillRange(0, kEvdevKeyBitsLength, 0);
      if (libc.ioctl(fd, _kEviocgkey96, buf) >= 0) {
        queried++;
        if (evdevHasModifierBit(bitsView, mask: mask)) return true;
      }
    }
    return queried > 0 ? false : null;
  }

  bool? isAltOrSuperHeld() =>
      isModifierHeld(mask: EvdevModifierMask.altOrSuper);

  /// Closes all open keyboard file descriptors and frees the native ioctl
  /// buffer. Safe to call multiple times.
  void close() {
    final libc = _LibcEvdev.tryLoad();
    if (libc != null) {
      for (final fd in _fds) {
        libc.close(fd);
      }
      final buf = _buf;
      if (buf != null && buf != nullptr) {
        libc.free(buf);
      }
    }
    _fds.clear();
    _buf = null;
  }
}
