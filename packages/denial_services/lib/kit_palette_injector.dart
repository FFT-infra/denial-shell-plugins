/// Pure-Dart custom `.tpl`/`.tmpl` `@output:` path resolver (strictly confined
/// inside `$XDG_CONFIG_HOME` / `configDir`), idempotent marked-block config
/// injection (`#`, `//`, `/* ... */`), and safe reload signal dispatchers.
library;

import 'dart:convert';
import 'dart:io';

import 'detached_run.dart';

/// Runner signature for reload signals (shared with `kit_palette_deploy.dart`).
typedef PaletteReloadRunner =
    Future<DetachedResult> Function(
      String program,
      List<String> arguments, {
      Duration? timeout,
    });

Future<DetachedResult> _defaultReloadRunner(
  String program,
  List<String> arguments, {
  Duration? timeout,
}) => runDetached(program, arguments, timeout: timeout);

/// Comment marker syntax for idempotent config include injection.
enum PaletteMarkerStyle {
  /// `# >>> denial-palette >>> ... # <<< denial-palette <<<`
  hash,

  /// `// >>> denial-palette >>> ... // <<< denial-palette <<<`
  slash,

  /// `/* >>> denial-palette >>> */ ... /* <<< denial-palette <<< */`
  css,
}

({String start, String end}) _markersFor(PaletteMarkerStyle style) =>
    switch (style) {
      PaletteMarkerStyle.hash => (
        start: '# >>> denial-palette >>>',
        end: '# <<< denial-palette <<<',
      ),
      PaletteMarkerStyle.slash => (
        start: '// >>> denial-palette >>>',
        end: '// <<< denial-palette <<<',
      ),
      PaletteMarkerStyle.css => (
        start: '/* >>> denial-palette >>> */',
        end: '/* <<< denial-palette <<< */',
      ),
    };

/// Placement rule for inserting a new `denial-palette` block into a host config.
enum PaletteInjectionPlacement {
  /// Append at the end of the file (default for flat configs / TOML tables).
  append,

  /// Prepend at the top of the file (required for CSS `@import` rules).
  prepend,

  /// Insert inside an existing INI section (e.g. `[main]`), or create that
  /// section at the top of the file if absent.
  iniSection,
}

/// Idempotently inserts or replaces the `denial-palette` marked block inside
/// [existingContent], preserving all surrounding user configuration untouched.
String upsertMarkedConfigBlock(
  String existingContent, {
  required String line,
  required PaletteMarkerStyle style,
  PaletteInjectionPlacement placement = PaletteInjectionPlacement.append,
  String? sectionHeader,
}) {
  final markers = _markersFor(style);
  final block = '${markers.start}\n${line.trimRight()}\n${markers.end}';
  final blockRe = RegExp(
    '${RegExp.escape(markers.start)}\\r?\\n[\\s\\S]*?${RegExp.escape(markers.end)}',
  );
  if (blockRe.hasMatch(existingContent)) {
    final replaced = existingContent.replaceAll(blockRe, block);
    return replaced.endsWith('\n') ? replaced : '$replaced\n';
  }
  if (existingContent.trim().isEmpty) {
    if (placement == PaletteInjectionPlacement.iniSection &&
        sectionHeader != null &&
        sectionHeader.trim().isNotEmpty) {
      return '${sectionHeader.trim()}\n$block\n';
    }
    return '$block\n';
  }
  final normalized = existingContent.endsWith('\n')
      ? existingContent
      : '$existingContent\n';
  switch (placement) {
    case PaletteInjectionPlacement.prepend:
      return '$block\n\n$normalized';
    case PaletteInjectionPlacement.iniSection:
      final header = sectionHeader?.trim() ?? '[main]';
      final sectionRe = RegExp(
        '^${RegExp.escape(header)}[ \\t]*\\r?\$',
        multiLine: true,
      );
      final match = sectionRe.firstMatch(normalized);
      if (match != null) {
        final insertAt = match.end;
        final before = normalized.substring(0, insertAt);
        final after = normalized.substring(insertAt);
        final sep = after.startsWith('\n') ? '' : '\n';
        return '$before\n$block$sep$after';
      }
      return '$header\n$block\n\n$normalized';
    case PaletteInjectionPlacement.append:
      return '$normalized\n$block\n';
  }
}

/// Returns `true` when [content] contains a `denial-palette` marked block.
bool hasMarkedConfigBlock(
  String content, {
  required PaletteMarkerStyle style,
}) {
  final markers = _markersFor(style);
  return content.contains(markers.start) && content.contains(markers.end);
}

/// Strips `//` line comments, `/* ... */` block comments, and trailing commas
/// outside JSON string literals so VS Code's JSONC `settings.json` parses
/// cleanly with `jsonDecode`.
String stripJsoncCommentsAndTrailingCommas(String raw) {
  final noComments = StringBuffer();
  var inString = false;
  var escaped = false;
  var i = 0;
  while (i < raw.length) {
    final ch = raw[i];
    if (inString) {
      noComments.write(ch);
      if (escaped) {
        escaped = false;
      } else if (ch == r'\') {
        escaped = true;
      } else if (ch == '"') {
        inString = false;
      }
      i++;
      continue;
    }
    if (ch == '"') {
      inString = true;
      noComments.write(ch);
      i++;
      continue;
    }
    if (ch == '/' && i + 1 < raw.length && raw[i + 1] == '/') {
      i += 2;
      while (i < raw.length && raw[i] != '\n') {
        i++;
      }
      continue;
    }
    if (ch == '/' && i + 1 < raw.length && raw[i + 1] == '*') {
      i += 2;
      while (i + 1 < raw.length && !(raw[i] == '*' && raw[i + 1] == '/')) {
        i++;
      }
      i = i + 2 <= raw.length ? i + 2 : raw.length;
      continue;
    }
    noComments.write(ch);
    i++;
  }

  final stripped = noComments.toString();
  final out = StringBuffer();
  inString = false;
  escaped = false;
  for (var j = 0; j < stripped.length; j++) {
    final ch = stripped[j];
    if (inString) {
      out.write(ch);
      if (escaped) {
        escaped = false;
      } else if (ch == r'\') {
        escaped = true;
      } else if (ch == '"') {
        inString = false;
      }
      continue;
    }
    if (ch == '"') {
      inString = true;
      out.write(ch);
      continue;
    }
    if (ch == ',') {
      var k = j + 1;
      while (k < stripped.length &&
          (stripped[k] == ' ' ||
              stripped[k] == '\t' ||
              stripped[k] == '\n' ||
              stripped[k] == '\r')) {
        k++;
      }
      if (k < stripped.length && (stripped[k] == '}' || stripped[k] == ']')) {
        continue;
      }
    }
    out.write(ch);
  }
  return out.toString();
}

/// Safely merges `workbench.colorCustomizations` from [paletteJson] into an
/// existing VS Code `settings.json` (supporting JSONC comments and trailing
/// commas), preserving all other user settings.
String? mergeVscodeColorCustomizations(
  String existingSettingsJson,
  String paletteJson,
) {
  Object? decodedPalette;
  try {
    decodedPalette = jsonDecode(paletteJson);
  } on Object {
    return null;
  }
  if (decodedPalette is! Map ||
      decodedPalette['workbench.colorCustomizations'] is! Map) {
    return null;
  }
  final nextColors = Map<String, Object?>.from(
    decodedPalette['workbench.colorCustomizations'] as Map,
  );
  Map<String, Object?> root;
  final cleanExisting = stripJsoncCommentsAndTrailingCommas(existingSettingsJson);
  if (cleanExisting.trim().isEmpty) {
    root = <String, Object?>{};
  } else {
    try {
      final decoded = jsonDecode(cleanExisting);
      if (decoded is! Map) return null;
      root = Map<String, Object?>.from(decoded);
    } on Object {
      return null;
    }
  }
  final existingColors = root['workbench.colorCustomizations'];
  final merged = <String, Object?>{
    if (existingColors is Map) ...Map<String, Object?>.from(existingColors),
    ...nextColors,
  };
  root['workbench.colorCustomizations'] = merged;
  return '${const JsonEncoder.withIndent('  ').convert(root)}\n';
}

/// Removes Denial-managed keys from `workbench.colorCustomizations` inside a
/// VS Code `settings.json` (JSONC-safe). Returns `null` if no keys changed.
String? removeVscodeColorCustomizations(
  String existingSettingsJson,
  Iterable<String> managedKeys,
) {
  final cleanExisting = stripJsoncCommentsAndTrailingCommas(existingSettingsJson);
  if (cleanExisting.trim().isEmpty) return null;
  Object? decoded;
  try {
    decoded = jsonDecode(cleanExisting);
  } on Object {
    return null;
  }
  if (decoded is! Map) return null;
  final root = Map<String, Object?>.from(decoded);
  final existingColors = root['workbench.colorCustomizations'];
  if (existingColors is! Map) return null;
  final colors = Map<String, Object?>.from(existingColors);
  var removedAny = false;
  for (final k in managedKeys) {
    if (colors.remove(k) != null) removedAny = true;
  }
  if (!removedAny) return null;
  if (colors.isEmpty) {
    root.remove('workbench.colorCustomizations');
  } else {
    root['workbench.colorCustomizations'] = colors;
  }
  return '${const JsonEncoder.withIndent('  ').convert(root)}\n';
}

/// Canonical color customization keys emitted by the built-in VS Code template.
const List<String> kVscodeManagedColorKeys = <String>[
  'focusBorder',
  'editor.background',
  'editor.foreground',
  'sideBar.background',
  'sideBar.foreground',
  'activityBar.background',
  'statusBar.background',
  'statusBar.foreground',
  'titleBar.activeBackground',
  'list.activeSelectionBackground',
  'list.activeSelectionForeground',
];

/// Safely upserts `denial-palette.toml` into `alacritty.toml` under `[general]`
/// without ever duplicating a `[general]` table or an `import = [...]` key.
String upsertAlacrittyImport(String existingContent, String paletteTomlPath) {
  final cleaned = removeAlacrittyImport(existingContent, paletteTomlPath);
  final normalized = cleaned.replaceAll('\r\n', '\n');
  final generalHeaderRe = RegExp(r'^\[general\][ \t]*$', multiLine: true);
  final generalMatch = generalHeaderRe.firstMatch(normalized);
  if (generalMatch == null) {
    final base = normalized.trim().isEmpty
        ? ''
        : (normalized.endsWith('\n') ? '$normalized\n' : '$normalized\n\n');
    return '$base# >>> denial-palette >>>\n'
        '[general]\n'
        'import = ["$paletteTomlPath"]\n'
        '# <<< denial-palette <<<\n';
  }

  // Locate the extent of the existing [general] table (up to next [table]).
  final bodyStart = generalMatch.end;
  final nextTableMatch = RegExp(r'^\[', multiLine: true).firstMatch(
    normalized.substring(bodyStart),
  );
  final bodyEnd = nextTableMatch == null
      ? normalized.length
      : bodyStart + nextTableMatch.start;
  final generalBody = normalized.substring(bodyStart, bodyEnd);

  // If [general] already has an `import = [...]` array, append our path inside it.
  final importRe = RegExp(
    r'^([ \t]*import[ \t]*=[ \t]*\[)([\s\S]*?)(\])',
    multiLine: true,
  );
  final importMatch = importRe.firstMatch(generalBody);
  if (importMatch != null) {
    final prefix = importMatch.group(1)!;
    final inner = importMatch.group(2)!;
    final suffix = importMatch.group(3)!;
    final quoted = '"$paletteTomlPath"';
    final trimmedInner = inner.trimRight();
    final updatedInner = trimmedInner.trim().isEmpty
        ? quoted
        : (trimmedInner.endsWith(',')
              ? '$trimmedInner $quoted'
              : '$trimmedInner, $quoted');
    final newBody = generalBody.replaceRange(
      importMatch.start,
      importMatch.end,
      '$prefix$updatedInner$suffix',
    );
    final res =
        '${normalized.substring(0, bodyStart)}$newBody${normalized.substring(bodyEnd)}';
    return res.endsWith('\n') ? res : '$res\n';
  }

  // Otherwise insert a marked `import = [...]` line right under [general].
  final block =
      '# >>> denial-palette >>>\nimport = ["$paletteTomlPath"]\n# <<< denial-palette <<<';
  final before = normalized.substring(0, bodyStart);
  final after = normalized.substring(bodyStart);
  final sep = after.startsWith('\n') ? '' : '\n';
  final res = '$before\n$block$sep$after';
  return res.endsWith('\n') ? res : '$res\n';
}

/// Removes Denial's Alacritty import cleanly from either a marked block or an
/// existing `[general]` `import = [...]` array.
String removeAlacrittyImport(String existingContent, String paletteTomlPath) {
  var result = removeMarkedConfigBlock(
    existingContent,
    style: PaletteMarkerStyle.hash,
  );
  final quotedEsc = RegExp.escape('"$paletteTomlPath"');
  result = result.replaceAll(RegExp(',\\s*$quotedEsc'), '');
  result = result.replaceAll(RegExp('$quotedEsc\\s*,\\s*'), '');
  result = result.replaceAll(RegExp(quotedEsc), '');
  return result;
}

/// Safely injects Denial's palette into `starship.toml`: updates/prepends a
/// single root `palette = "denial"` key (avoiding duplicate key errors) and
/// appends `[palettes.denial]` directly in a marked block since Starship does
/// not support external file includes.
String upsertStarshipPalette(
  String existingContent,
  String renderedPaletteTable,
) {
  var body = removeStarshipPalette(existingContent).replaceAll('\r\n', '\n');
  final firstTableMatch = RegExp(r'^\[', multiLine: true).firstMatch(body);
  final rootEnd = firstTableMatch?.start ?? body.length;
  final rootPart = body.substring(0, rootEnd);
  final restPart = body.substring(rootEnd);

  final paletteKeyRe = RegExp(r'^[ \t]*palette[ \t]*=.*$', multiLine: true);
  final replacedRoot = paletteKeyRe.hasMatch(rootPart)
      ? rootPart.replaceFirst(
          paletteKeyRe,
          '# >>> denial-palette-key >>>\npalette = "denial"\n# <<< denial-palette-key <<<',
        )
      : '# >>> denial-palette-key >>>\npalette = "denial"\n# <<< denial-palette-key <<<\n\n$rootPart';

  final combined = '$replacedRoot$restPart';
  final normalized = combined.trim().isEmpty
      ? ''
      : (combined.endsWith('\n') ? combined : '$combined\n');
  final tableBlock =
      '# >>> denial-palette >>>\n${renderedPaletteTable.trim()}\n# <<< denial-palette <<<\n';
  return normalized.isEmpty ? tableBlock : '$normalized\n$tableBlock';
}

/// Removes Denial's Starship root palette key and `[palettes.denial]` table.
String removeStarshipPalette(String existingContent) {
  var res = removeMarkedConfigBlock(
    existingContent,
    style: PaletteMarkerStyle.hash,
  );
  final keyBlockRe = RegExp(
    r'\r?\n?# >>> denial-palette-key >>>\r?\n[\s\S]*?# <<< denial-palette-key <<<\r?\n?',
  );
  res = res.replaceAll(keyBlockRe, '\n').trimLeft();
  return res;
}

/// Removes any `denial-palette` marked block from [existingContent].
String removeMarkedConfigBlock(
  String existingContent, {
  required PaletteMarkerStyle style,
}) {
  final markers = _markersFor(style);
  final blockRe = RegExp(
    '\\r?\\n?${RegExp.escape(markers.start)}\\r?\\n[\\s\\S]*?${RegExp.escape(markers.end)}\\r?\\n?',
  );
  return existingContent.replaceAll(blockRe, '\n').trimLeft();
}

/// Target host config file and safe include directive for one opt-in app.
class PaletteInjectionTarget {
  const PaletteInjectionTarget({
    required this.appId,
    required this.configRelativePath,
    required this.style,
    required this.buildDirective,
    this.placement = PaletteInjectionPlacement.append,
    this.sectionHeader,
  });

  final String appId;
  final String configRelativePath;
  final PaletteMarkerStyle style;
  final String Function(Directory configDir) buildDirective;
  final PaletteInjectionPlacement placement;
  final String? sectionHeader;
}

String _kittyDirective(Directory _) => 'include denial-palette.conf';
String _alacrittyDirective(Directory cfg) =>
    '[general]\nimport = ["${cfg.path}/alacritty/denial-palette.toml"]';
String _footDirective(Directory cfg) =>
    'include=${cfg.path}/foot/denial-palette.ini';
String _hyprlandDirective(Directory cfg) =>
    'source = ${cfg.path}/hypr/denial-palette.conf';
String _niriDirective(Directory cfg) =>
    'include "${cfg.path}/niri/denial-palette.kdl"';
String _swayDirective(Directory cfg) =>
    'include ${cfg.path}/sway/denial-palette';
String _gtk3Directive(Directory _) => '@import url("denial-palette.css");';
String _gtk4Directive(Directory _) => '@import url("denial-palette.css");';
String _fuzzelDirective(Directory cfg) =>
    'include=${cfg.path}/fuzzel/denial-palette.ini';
String _rofiDirective(Directory _) => '@import "denial-palette.rasi"';
String _ghosttyDirective(Directory _) => 'theme = denial';
String _starshipDirective(Directory _) => 'palette = "denial"';

/// Opt-in host config injection registry for apps supporting safe imports.
const Map<String, PaletteInjectionTarget> kPaletteInjectionTargets =
    <String, PaletteInjectionTarget>{
      'kitty': PaletteInjectionTarget(
        appId: 'kitty',
        configRelativePath: 'kitty/kitty.conf',
        style: PaletteMarkerStyle.hash,
        buildDirective: _kittyDirective,
      ),
      'alacritty': PaletteInjectionTarget(
        appId: 'alacritty',
        configRelativePath: 'alacritty/alacritty.toml',
        style: PaletteMarkerStyle.hash,
        buildDirective: _alacrittyDirective,
      ),
      'foot': PaletteInjectionTarget(
        appId: 'foot',
        configRelativePath: 'foot/foot.ini',
        style: PaletteMarkerStyle.hash,
        buildDirective: _footDirective,
        placement: PaletteInjectionPlacement.iniSection,
        sectionHeader: '[main]',
      ),
      'hyprland': PaletteInjectionTarget(
        appId: 'hyprland',
        configRelativePath: 'hypr/hyprland.conf',
        style: PaletteMarkerStyle.hash,
        buildDirective: _hyprlandDirective,
      ),
      'niri': PaletteInjectionTarget(
        appId: 'niri',
        configRelativePath: 'niri/config.kdl',
        style: PaletteMarkerStyle.slash,
        buildDirective: _niriDirective,
      ),
      'sway': PaletteInjectionTarget(
        appId: 'sway',
        configRelativePath: 'sway/config',
        style: PaletteMarkerStyle.hash,
        buildDirective: _swayDirective,
      ),
      'gtk3': PaletteInjectionTarget(
        appId: 'gtk3',
        configRelativePath: 'gtk-3.0/gtk.css',
        style: PaletteMarkerStyle.css,
        buildDirective: _gtk3Directive,
        placement: PaletteInjectionPlacement.prepend,
      ),
      'gtk4': PaletteInjectionTarget(
        appId: 'gtk4',
        configRelativePath: 'gtk-4.0/gtk.css',
        style: PaletteMarkerStyle.css,
        buildDirective: _gtk4Directive,
        placement: PaletteInjectionPlacement.prepend,
      ),
      'fuzzel': PaletteInjectionTarget(
        appId: 'fuzzel',
        configRelativePath: 'fuzzel/fuzzel.ini',
        style: PaletteMarkerStyle.hash,
        buildDirective: _fuzzelDirective,
        placement: PaletteInjectionPlacement.iniSection,
        sectionHeader: '[main]',
      ),
      'rofi': PaletteInjectionTarget(
        appId: 'rofi',
        configRelativePath: 'rofi/config.rasi',
        style: PaletteMarkerStyle.css,
        buildDirective: _rofiDirective,
      ),
      'ghostty': PaletteInjectionTarget(
        appId: 'ghostty',
        configRelativePath: 'ghostty/config',
        style: PaletteMarkerStyle.hash,
        buildDirective: _ghosttyDirective,
      ),
      'starship': PaletteInjectionTarget(
        appId: 'starship',
        configRelativePath: 'starship.toml',
        style: PaletteMarkerStyle.hash,
        buildDirective: _starshipDirective,
        placement: PaletteInjectionPlacement.prepend,
      ),
    };

/// Parsed `@output:` directive (or companion `.meta.json`) for a custom
/// `.tpl`/`.tmpl` template file.
class CustomTemplateDirective {
  const CustomTemplateDirective({
    required this.cleanTemplate,
    this.outputPath,
  });

  final String cleanTemplate;
  final String? outputPath;
}

final List<RegExp> _outputDirectivePatterns = <RegExp>[
  RegExp(r'^[ \t]*#\s*@output:\s*(.+?)\s*$'),
  RegExp(r'^[ \t]*//\s*@output:\s*(.+?)\s*$'),
  RegExp(r'^[ \t]*/\*\s*@output:\s*(.+?)\s*\*/\s*$'),
];

/// Extracts an optional `outputPath` from [rawTemplate] header directives
/// (`# @output:`, `// @output:`, `/* @output: ... */`) or a sibling
/// `<name>.meta.json` file (`{"outputPath": "..."}`).
CustomTemplateDirective parseCustomTemplateDirective(
  String rawTemplate, {
  File? metaJsonFile,
}) {
  final normalized = rawTemplate.replaceAll('\r\n', '\n');
  final lines = normalized.split('\n');
  final headerLimit = lines.length < 10 ? lines.length : 10;

  for (var i = 0; i < headerLimit; i++) {
    final line = lines[i];
    for (final pattern in _outputDirectivePatterns) {
      final m = pattern.firstMatch(line);
      if (m != null) {
        final out = m.group(1)?.trim() ?? '';
        final remaining = <String>[
          ...lines.take(i),
          ...lines.skip(i + 1),
        ].join('\n');
        return CustomTemplateDirective(
          cleanTemplate: remaining,
          outputPath: out.isEmpty ? null : out,
        );
      }
    }
  }

  if (metaJsonFile != null && metaJsonFile.existsSync()) {
    try {
      final decoded = jsonDecode(metaJsonFile.readAsStringSync());
      if (decoded is Map) {
        final rawOut = (decoded['outputPath'] ?? decoded['output_path'])
            ?.toString()
            .trim();
        if (rawOut != null && rawOut.isNotEmpty) {
          return CustomTemplateDirective(
            cleanTemplate: rawTemplate,
            outputPath: rawOut,
          );
        }
      }
    } on Object {
      // Ignore malformed companion metadata.
    }
  }

  return CustomTemplateDirective(cleanTemplate: rawTemplate);
}

/// Resolves [rawOutputPath] strictly inside [configDir], rejecting `..`
/// traversal, backslashes, null bytes, or paths escaping [configDir].
File? resolveConfinedConfigOutputFile(
  String rawOutputPath,
  Directory configDir,
) {
  var candidate = rawOutputPath.trim();
  if (candidate.isEmpty ||
      candidate.contains('\x00') ||
      candidate.contains(r'\')) {
    return null;
  }

  const prefixes = <String>[
    r'$XDG_CONFIG_HOME/',
    r'${XDG_CONFIG_HOME}/',
    '~/.config/',
  ];
  for (final prefix in prefixes) {
    if (candidate.startsWith(prefix)) {
      candidate = candidate.substring(prefix.length);
      break;
    }
  }

  final cfgRoot = Uri.directory(configDir.absolute.path)
      .normalizePath()
      .toFilePath();
  final cleanRoot = cfgRoot.endsWith('/')
      ? cfgRoot.substring(0, cfgRoot.length - 1)
      : cfgRoot;

  if (candidate.startsWith('/')) {
    if (!candidate.startsWith('$cleanRoot/')) {
      return null;
    }
    candidate = candidate.substring(cleanRoot.length + 1);
  }

  if (candidate.isEmpty) return null;
  final segments = candidate.split('/');
  for (final seg in segments) {
    if (seg.isEmpty || seg == '.' || seg == '..') {
      return null;
    }
  }

  final resolved = Uri.file('$cleanRoot/${segments.join('/')}')
      .normalizePath()
      .toFilePath();
  if (!resolved.startsWith('$cleanRoot/')) return null;

  // Verify symlink-resolved ancestor path also remains confined inside the real
  // config root so a symlink directory under `~/.config` cannot escape.
  final realRoot = _resolveExistingPrefix(cleanRoot);
  final realTarget = _resolveExistingPrefix(resolved);
  if (realTarget != realRoot && !realTarget.startsWith('$realRoot/')) {
    return null;
  }
  return File(resolved);
}

String _resolveExistingPrefix(String path) {
  final trailing = <String>[];
  var current = path;
  while (true) {
    final type = FileSystemEntity.typeSync(current, followLinks: false);
    if (type != FileSystemEntityType.notFound) {
      try {
        final real = type == FileSystemEntityType.directory
            ? Directory(current).resolveSymbolicLinksSync()
            : File(current).resolveSymbolicLinksSync();
        final clean = real.endsWith('/') && real.length > 1
            ? real.substring(0, real.length - 1)
            : real;
        if (trailing.isEmpty) return clean;
        return '$clean/${trailing.reversed.join('/')}';
      } on FileSystemException {
        // Fall through to walk parent when dangling link exists.
      }
    }
    final idx = current.lastIndexOf('/');
    if (idx <= 0) {
      return path;
    }
    trailing.add(current.substring(idx + 1));
    current = current.substring(0, idx);
  }
}

const Map<String, List<String>> _reloadCommandsByApp = <String, List<String>>{
  'kitty': <String>['pkill', '-USR1', '-x', 'kitty'],
  'hyprland': <String>['hyprctl', 'reload'],
  'sway': <String>['swaymsg', 'reload'],
  'fcitx5': <String>['fcitx5-remote', '-r'],
  'cava': <String>['pkill', '-USR1', '-x', 'cava'],
  'ghostty': <String>['pkill', '-USR2', '-x', 'ghostty'],
  'btop': <String>['pkill', '-USR2', '-x', 'btop'],
  'helix': <String>['pkill', '-USR1', '-x', 'hx'],
};

/// Triggers built-in safe reload signals for [activeApps] strictly via
/// [runDetached] (or [runner] in tests), returning per-app success flags.
Future<Map<String, bool>> triggerPaletteAppReloadSignals(
  Set<String> activeApps, {
  PaletteReloadRunner? runner,
}) async {
  if (activeApps.isEmpty) return const <String, bool>{};
  final exec = runner ?? _defaultReloadRunner;
  final results = <String, bool>{};
  final sorted = activeApps.toList()..sort();
  for (final appId in sorted) {
    final argv = _reloadCommandsByApp[appId];
    if (argv == null || argv.isEmpty) continue;
    try {
      final res = await exec(
        argv.first,
        argv.skip(1).toList(growable: false),
        timeout: const Duration(seconds: 3),
      );
      results[appId] = res.exitCode == 0;
    } on Object {
      results[appId] = false;
    }
  }
  return results;
}
