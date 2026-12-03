import 'dart:io';

import 'package:denial_topbar_ui/src/l10n/zh.dart';

/// Verifies that every literal `context.tr('...')` / `context.tr("...")` across
/// `denial_topbar/lib` and essential dynamic labels have non-empty entries in
/// `zh.dart` (preventing untranslated English UI slips).
void main() {
  final libDir = Directory('lib');
  if (!libDir.existsSync()) {
    throw StateError('Run from plugins/denial_topbar');
  }

  final singleQuote = RegExp(r"context\.tr\(\s*'((?:\\'|[^'])+)'");
  final doubleQuote = RegExp(r'context\.tr\(\s*"((?:\\"|[^"])+)"');
  final missing = <String>[];

  void checkKey(String raw) {
    final value = zh[raw];
    if ((value == null || value.trim().isEmpty) && !missing.contains(raw)) {
      missing.add(raw);
    }
  }

  for (final entity in libDir.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    if (entity.path.endsWith('l10n/zh.dart')) continue;
    final text = entity.readAsStringSync();
    for (final match in singleQuote.allMatches(text)) {
      checkKey(match.group(1)!.replaceAll(r"\'", "'"));
    }
    for (final match in doubleQuote.allMatches(text)) {
      checkKey(match.group(1)!.replaceAll(r'\"', '"'));
    }
  }

  const requiredDynamicKeys = <String>[
    'Appearance',
    'Layout',
    'Menu Bar Items',
    'Dynamic Island',
    'Workspaces',
    'Window Title',
    'Taskbar',
    'Privacy',
    'Caffeine',
    'System Vitals',
    'Now Playing',
    'Clipboard',
    'CPU',
    'Memory',
    'GPU',
    'Temperature',
    'Network',
    'Tray & Menu Bar Collapse',
    'Inline',
    'Hover Pill',
    'Floating Shelf',
    'Grid Popover',
    'Labeled List',
    'Control Centre',
    'Always Hidden',
    'Arrange Icons',
    'Arrange Icons on Menu Bar',
    'Selective Item Tiers & Order',
    'Search Menu Bar Icons',
    'Search Menu Bar Icons…',
    'Search menu bar items…',
    'Collapse',
    'Expand',
    'Hide Always Hidden',
    'Reveal Always Hidden',
    'Keyboard',
    'Bar Gestures',
    'Todo List',
    'Countdown',
    'VPN & Tailscale',
    'Counters',
    'Device Batteries',
    'Double-click empty bar',
    'Middle-click empty bar',
    'Scroll empty bar',
  ];
  for (final key in requiredDynamicKeys) {
    checkKey(key);
  }

  if (missing.isNotEmpty) {
    throw StateError(
      'Missing ${missing.length} zh.dart translations: ${missing.join(', ')}',
    );
  }
}
