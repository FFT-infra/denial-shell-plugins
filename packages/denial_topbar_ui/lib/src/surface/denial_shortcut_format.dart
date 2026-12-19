/// Pure-Dart formatting, safety validation, and conflict helpers for Denial
/// compositor shortcut strings (e.g. `Super+Space`, `Ctrl+Shift+C`).
library;

/// Canonical modifier ordering expected by `deniald`.
const List<String> kDenialShortcutModifierOrder = <String>[
  'Super',
  'Ctrl',
  'Alt',
  'Shift',
];

const Set<String> _bareAllowedKeys = <String>{
  'F1',
  'F2',
  'F3',
  'F4',
  'F5',
  'F6',
  'F7',
  'F8',
  'F9',
  'F10',
  'F11',
  'F12',
  'Print',
  'Pause',
  'ScrollLock',
  'Insert',
  'AudioRaiseVolume',
  'AudioLowerVolume',
  'AudioMute',
  'AudioPlay',
  'AudioPause',
  'AudioNext',
  'AudioPrev',
  'MonBrightnessUp',
  'MonBrightnessDown',
};

/// Formats modifiers and a primary key token into a canonical Denial shortcut
/// string (for example `Super+Shift+Space`).
///
/// Returns `null` if [keyToken] is empty or represents a bare unsafe typing
/// key (such as plain `A`, `Space`, or `Return` without modifiers).
String? formatDenialShortcutFromTokens({
  required bool superKey,
  required bool ctrl,
  required bool alt,
  required bool shift,
  required String keyToken,
}) {
  final trimmed = keyToken.trim();
  if (trimmed.isEmpty) return null;
  if (isDisallowedBareShortcut(
    superKey: superKey,
    ctrl: ctrl,
    alt: alt,
    shift: shift,
    keyToken: trimmed,
  )) {
    return null;
  }
  final parts = <String>[
    if (superKey) 'Super',
    if (ctrl) 'Ctrl',
    if (alt) 'Alt',
    if (shift) 'Shift',
    trimmed,
  ];
  return parts.join('+');
}

/// Formats currently held modifiers during live key capture (e.g. `Super+Shift+...`).
String formatLiveModifierPreview({
  required bool superKey,
  required bool ctrl,
  required bool alt,
  required bool shift,
}) {
  final parts = <String>[
    if (superKey) 'Super',
    if (ctrl) 'Ctrl',
    if (alt) 'Alt',
    if (shift) 'Shift',
  ];
  if (parts.isEmpty) return '';
  return '${parts.join('+')}+...';
}

/// Returns `true` when binding [keyToken] with the given modifiers would steal
/// normal typing or navigation keys (for example plain `Space`, `A`, `Shift+A`,
/// `Tab`, `Return`, or arrow keys without `Super`/`Ctrl`/`Alt`).
bool isDisallowedBareShortcut({
  required bool superKey,
  required bool ctrl,
  required bool alt,
  required bool shift,
  required String keyToken,
}) {
  final trimmed = keyToken.trim();
  if (trimmed.isEmpty) return true;
  if (superKey || ctrl || alt) return false;
  if (shift) {
    // Shift + function/print keys are safe; Shift + letter/digit/space steals
    // normal uppercase typing.
    return !_bareAllowedKeys.contains(trimmed);
  }
  return !_bareAllowedKeys.contains(trimmed);
}

/// Normalizes a shortcut string for case-insensitive canonical comparison.
String normalizeShortcutCombo(String shortcut) {
  final rawParts = shortcut
      .split('+')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList(growable: false);
  if (rawParts.isEmpty) return '';
  final mods = <String>{};
  final keys = <String>[];
  for (final part in rawParts) {
    final lower = part.toLowerCase();
    switch (lower) {
      case 'super':
      case 'meta':
      case 'mod4':
      case 'logo':
        mods.add('super');
      case 'ctrl':
      case 'control':
        mods.add('ctrl');
      case 'alt':
      case 'mod1':
        mods.add('alt');
      case 'shift':
        mods.add('shift');
      default:
        keys.add(lower);
    }
  }
  final ordered = <String>[
    if (mods.contains('super')) 'super',
    if (mods.contains('ctrl')) 'ctrl',
    if (mods.contains('alt')) 'alt',
    if (mods.contains('shift')) 'shift',
    ...keys,
  ];
  return ordered.join('+');
}

/// Finds the first item in [existingShortcuts] that collides with [candidate],
/// skipping [ignoreShortcut] when rebinding an existing entry.
T? findShortcutConflict<T>(
  Iterable<T> entries, {
  required String Function(T entry) shortcutOf,
  required String candidate,
  String? ignoreShortcut,
}) {
  final needle = normalizeShortcutCombo(candidate);
  if (needle.isEmpty) return null;
  final ignored = ignoreShortcut == null
      ? ''
      : normalizeShortcutCombo(ignoreShortcut);
  for (final entry in entries) {
    final normalized = normalizeShortcutCombo(shortcutOf(entry));
    if (normalized.isEmpty) continue;
    if (ignored.isNotEmpty && normalized == ignored) continue;
    if (normalized == needle) return entry;
  }
  return null;
}

/// Priority ordering for featured Denial Shell plugin actions shown first in
/// the interactive shortcut recorder.
const List<String> kFeaturedShellShortcutActionIds = <String>[
  'denial_shell.omni_launcher.toggle',
  'denial_shell.launchpad.toggle',
  'denial_shell.controlCentre',
  'denial_shell.notificationCentre',
  'denial_shell.stage_manager.toggle',
  'denial_shell.toggleIsland',
  'denial_shell.toggleClipboard',
  'denial_shell.settings',
  'denial_shell.takeScreenshot',
  'denial_shell.pickColor',
  'denial_shell.toggleCaffeine',
  'denial_shell.toggleDnd',
  'denial_shell.force_quit',
  'denial_shell.toggleDockVisibility',
  'denial_shell.toggleBarAutoHide',
];

/// Splits [actionIds] into `(featured, extra)` preserving the curated order
/// for featured actions and original order for extra actions.
({List<T> featured, List<T> extra}) partitionFeaturedPluginActions<T>(
  Iterable<T> actions, {
  required String Function(T action) idOf,
}) {
  final byId = <String, T>{};
  final all = <T>[];
  for (final action in actions) {
    final id = idOf(action);
    byId[id] = action;
    all.add(action);
  }
  final featured = <T>[];
  final featuredIds = <String>{};
  for (final id in kFeaturedShellShortcutActionIds) {
    final match = byId[id];
    if (match != null) {
      featured.add(match);
      featuredIds.add(id);
    }
  }
  final extra = <T>[
    for (final action in all)
      if (!featuredIds.contains(idOf(action))) action,
  ];
  return (featured: featured, extra: extra);
}
