import 'dart:io';

import 'package:denial_topbar_ui/src/surface/denial_shortcut_format.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('denial_shortcut_format_test: $message');
  }
}

void main() {
  // Canonical modifier ordering
  _expect(
    formatDenialShortcutFromTokens(
          superKey: true,
          ctrl: false,
          alt: false,
          shift: true,
          keyToken: 'Space',
        ) ==
        'Super+Shift+Space',
    'Expected Super+Shift+Space ordering',
  );
  _expect(
    formatDenialShortcutFromTokens(
          superKey: true,
          ctrl: true,
          alt: true,
          shift: true,
          keyToken: 'C',
        ) ==
        'Super+Ctrl+Alt+Shift+C',
    'Expected full modifier ordering Super+Ctrl+Alt+Shift+C',
  );

  // Bare typing keys rejected; function / print / media keys allowed
  _expect(
    formatDenialShortcutFromTokens(
          superKey: false,
          ctrl: false,
          alt: false,
          shift: false,
          keyToken: 'Space',
        ) ==
        null,
    'Bare Space must be rejected',
  );
  _expect(
    formatDenialShortcutFromTokens(
          superKey: false,
          ctrl: false,
          alt: false,
          shift: true,
          keyToken: 'A',
        ) ==
        null,
    'Shift+A must be rejected so uppercase typing works',
  );
  _expect(
    formatDenialShortcutFromTokens(
          superKey: false,
          ctrl: false,
          alt: false,
          shift: false,
          keyToken: 'Print',
        ) ==
        'Print',
    'Bare Print key must be allowed',
  );
  _expect(
    formatDenialShortcutFromTokens(
          superKey: false,
          ctrl: false,
          alt: false,
          shift: true,
          keyToken: 'F12',
        ) ==
        'Shift+F12',
    'Shift+F12 must be allowed',
  );

  // Live modifier preview
  _expect(
    formatLiveModifierPreview(
          superKey: true,
          ctrl: false,
          alt: true,
          shift: false,
        ) ==
        'Super+Alt+...',
    'Expected Super+Alt+...',
  );
  _expect(
    formatLiveModifierPreview(
          superKey: false,
          ctrl: false,
          alt: false,
          shift: false,
        ).isEmpty,
    'Empty preview when no modifiers held',
  );

  // Normalization & conflict detection
  _expect(
    normalizeShortcutCombo('Shift + Meta + Space') ==
        normalizeShortcutCombo('Super+Shift+Space'),
    'Meta and Super with different order should normalize identically',
  );
  final existing = <({String shortcut, String owner})>[
    (shortcut: 'Super+Space', owner: 'layout'),
    (shortcut: 'Ctrl+Alt+L', owner: 'lock'),
  ];
  final conflict = findShortcutConflict(
    existing,
    shortcutOf: (e) => e.shortcut,
    candidate: 'meta+space',
  );
  _expect(conflict?.owner == 'layout', 'Expected conflict with Super+Space');
  final ignored = findShortcutConflict(
    existing,
    shortcutOf: (e) => e.shortcut,
    candidate: 'Super+Space',
    ignoreShortcut: 'super+space',
  );
  _expect(ignored == null, 'Own existing binding must not self-conflict');

  // Featured partitioning
  final part = partitionFeaturedPluginActions<String>(
    const <String>[
      'denial_shell.switchWorkspace1',
      'denial_shell.controlCentre',
      'denial_shell.omni_launcher.toggle',
      'other.action',
    ],
    idOf: (id) => id,
  );
  _expect(
    part.featured.length == 2 &&
        part.featured.first == 'denial_shell.omni_launcher.toggle' &&
        part.featured.last == 'denial_shell.controlCentre',
    'Featured actions should follow curated priority order',
  );
  _expect(
    part.extra.length == 2 &&
        part.extra.contains('denial_shell.switchWorkspace1') &&
        part.extra.contains('other.action'),
    'Non-featured actions should remain in extra',
  );

  stdout.writeln('All denial_shortcut_format_test cases passed.');
}
