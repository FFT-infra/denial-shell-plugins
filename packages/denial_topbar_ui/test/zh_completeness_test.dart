import 'dart:io';

import 'package:denial_design/l10n/zh.dart' as design_zh;
import 'package:denial_topbar_ui/src/l10n/zh.dart';

/// Verifies that every literal `context.tr('...')` / `context.tr("...")` across
/// `denial_topbar_ui/lib` and essential dynamic labels have non-empty entries in
/// `zh.dart` and have zero conflicting translations against `denial_design`.
void main() {
  final libDir = Directory('lib');
  if (!libDir.existsSync()) {
    throw StateError('Run from packages/denial_topbar_ui');
  }

  final conflicts = <String>[];
  for (final entry in zh.entries) {
    final other = design_zh.kitL10nZh[entry.key];
    if (other != null && other != entry.value) {
      conflicts.add(
        '${entry.key}: design="$other" vs topbar="${entry.value}"',
      );
    }
  }
  if (conflicts.isNotEmpty) {
    throw StateError(
      'Conflicting zh translations (${conflicts.length}):\n'
      '${conflicts.join('\n')}',
    );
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
