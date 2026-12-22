import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'omni_launcher_models.dart';
import 'omni_spotlight_logic.dart';
import 'omni_spotlight_prefs.dart';
import 'omni_spotlight_rows.dart';

export 'omni_spotlight_files_grid.dart' show OmniSpotlightFilesGridPane;

/// Lazy in-memory XDG `.desktop` category index so Spotlight's Applications
/// scope can show authentic macOS 26 category filter pills without blocking
/// the UI thread.
class OmniAppCategoryIndex {
  final Map<String, String> _byKey = <String, String>{};
  final Map<String, List<String>> _rawByKey = <String, List<String>>{};
  bool _loaded = false;
  bool _loading = false;
  final List<VoidCallback> _listeners = <VoidCallback>[];

  bool get loaded => _loaded;

  void addListener(VoidCallback listener) => _listeners.add(listener);
  void removeListener(VoidCallback listener) => _listeners.remove(listener);

  /// Returns raw freedesktop `.desktop` `Categories=` tokens for [id]/[appId],
  /// or an empty list if not indexed yet.
  List<String> rawCategoriesFor({
    required String id,
    required String appId,
  }) {
    String norm(String raw) {
      var s = raw.trim().toLowerCase();
      if (s.startsWith('desktop:')) s = s.substring(8);
      return s;
    }

    final a = norm(id);
    final b = norm(appId);
    return _rawByKey[a] ??
        _rawByKey['$a.desktop'] ??
        _rawByKey[b] ??
        _rawByKey['$b.desktop'] ??
        const <String>[];
  }

  String categoryFor(OmniLauncherEntry entry) {
    final desk = (entry.desktopId ?? '').toLowerCase();
    final appId = (entry.appId ?? '').toLowerCase();
    final hit =
        _byKey[desk] ??
        _byKey['$desk.desktop'] ??
        _byKey[appId] ??
        _byKey['$appId.desktop'];
    if (hit != null) return hit;
    return classifySpotlightAppCategory(
      rawCategories: '',
      appId: appId.isEmpty ? desk : appId,
      title: entry.title,
    );
  }

  Future<void> ensureLoaded() async {
    if (_loaded || _loading) return;
    _loading = true;
    try {
      final home = Platform.environment['HOME'] ?? '';
      final dirs = <String>[
        '/usr/share/applications',
        '/usr/local/share/applications',
        '/var/lib/flatpak/exports/share/applications',
        if (home.isNotEmpty) '$home/.local/share/applications',
        if (home.isNotEmpty)
          '$home/.local/share/flatpak/exports/share/applications',
      ];
      for (final dirPath in dirs) {
        final dir = Directory(dirPath);
        if (!await dir.exists()) continue;
        await for (final entity
            in dir.list(followLinks: false).handleError((_) {})) {
          if (entity is! File || !entity.path.endsWith('.desktop')) continue;
          final slash = entity.path.lastIndexOf('/');
          final fileName = slash >= 0
              ? entity.path.substring(slash + 1).toLowerCase()
              : entity.path.toLowerCase();
          final stem = fileName.endsWith('.desktop')
              ? fileName.substring(0, fileName.length - 8)
              : fileName;
          try {
            final raf = await entity.open();
            try {
              final bytes = await raf.read(2048);
              final text = String.fromCharCodes(
                bytes.where((b) => b == 10 || b == 13 || (b >= 32 && b < 127)),
              );
              String rawCats = '';
              String name = '';
              for (final line in text.split('\n')) {
                if (line.startsWith('Categories=')) {
                  rawCats = line.substring(11).trim();
                } else if (name.isEmpty && line.startsWith('Name=')) {
                  name = line.substring(5).trim();
                }
                if (rawCats.isNotEmpty && name.isNotEmpty) break;
              }
              final bucket = classifySpotlightAppCategory(
                rawCategories: rawCats,
                appId: stem,
                title: name,
              );
              _byKey[fileName] = bucket;
              _byKey[stem] = bucket;
              if (rawCats.isNotEmpty) {
                final tokens = <String>[
                  for (final part in rawCats.split(';'))
                    if (part.trim().isNotEmpty) part.trim(),
                ];
                if (tokens.isNotEmpty) {
                  _rawByKey[fileName] = tokens;
                  _rawByKey[stem] = tokens;
                }
              }
            } finally {
              await raf.close();
            }
          } on Object {
            // Skip unreadable desktop entries.
          }
        }
      }
    } on Object {
      // Best-effort category scan.
    } finally {
      _loaded = true;
      _loading = false;
      for (final cb in List<VoidCallback>.of(_listeners)) {
        cb();
      }
    }
  }
}

final OmniAppCategoryIndex shellSpotlightAppCategories = OmniAppCategoryIndex();

/// macOS 26 Spotlight Applications-scope category filter pill strip.
class OmniSpotlightAppCategoryBar extends StatelessWidget {
  const OmniSpotlightAppCategoryBar({
    required this.activeCategory,
    required this.availableCategories,
    required this.zh,
    required this.onSelect,
    super.key,
  });

  final String activeCategory;
  final Set<String> availableCategories;
  final bool zh;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    // macOS 26 style: no redundant "All" pill — all pills unselected means All,
    // tapping a pill activates it and tapping again clears back to All.
    final pills = <({String id, String en, String zh})>[
      for (final cat in shellSpotlightPrefs.enabledAppCategories)
        if (availableCategories.contains(cat.id)) cat,
    ];
    if (pills.length < 2) return const SizedBox.shrink();

    Widget buildChip(({String id, String en, String zh}) cat) {
      final selected = activeCategory == cat.id;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          KitHaptics.tick();
          onSelect(selected ? 'all' : cat.id);
        },
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 13),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: dark ? 0.88 : 0.94)
                : (dark
                      ? const Color(0xFFFFFFFF).withValues(alpha: 0.12)
                      : const Color(0xFFFFFFFF).withValues(alpha: 0.78)),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: selected
                  ? accent
                  : (dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000))
                        .withValues(alpha: dark ? 0.10 : 0.055),
              width: 0.6,
            ),
            boxShadow: !dark && !selected
                ? const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x0A000000),
                      blurRadius: 3,
                      offset: Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            zh ? cat.zh : cat.en,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: OmniSpotType.detail(context).copyWith(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected
                  ? const Color(0xFFFFFFFF)
                  : theme.colors.textPrimary,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 42,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availW = constraints.maxWidth - 44.0;
          final estW = pills.length * 88.0;
          if (availW.isFinite && pills.length <= 8 && estW <= availW) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(22, 10, 22, 4),
              child: Row(
                children: <Widget>[
                  for (var i = 0; i < pills.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: buildChip(pills[i])),
                  ],
                ],
              ),
            );
          }
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 4),
            child: Row(
              children: <Widget>[
                for (var i = 0; i < pills.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: 8),
                  buildChip(pills[i]),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Inline Global Search quick filter pill strip matching macOS 26 Spotlight
/// search results (shows only categories present in current results; tap to
/// filter in place, tap again to clear).
class OmniSpotlightGlobalFilterBar extends StatelessWidget {
  const OmniSpotlightGlobalFilterBar({
    required this.activeModeFilter,
    required this.availableModes,
    required this.zh,
    required this.onSelect,
    super.key,
  });

  final OmniLauncherMode? activeModeFilter;
  final List<OmniLauncherMode> availableModes;
  final bool zh;
  final ValueChanged<OmniLauncherMode?> onSelect;

  @override
  Widget build(BuildContext context) {
    if (availableModes.length < 2) return const SizedBox.shrink();
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;

    return SizedBox(
      height: 40,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 4),
        child: Row(
          children: <Widget>[
            for (var i = 0; i < availableModes.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 8),
              () {
                final m = availableModes[i];
                final active = activeModeFilter == m;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    KitHaptics.tick();
                    onSelect(active ? null : m);
                  },
                  child: Container(
                    height: 27,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: active
                          ? accent.withValues(alpha: dark ? 0.88 : 0.94)
                          : (dark
                                ? const Color(0xFFFFFFFF)
                                      .withValues(alpha: 0.12)
                                : const Color(0xFFFFFFFF)
                                      .withValues(alpha: 0.78)),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: active
                            ? accent
                            : (dark
                                      ? const Color(0xFFFFFFFF)
                                      : const Color(0xFF000000))
                                  .withValues(alpha: dark ? 0.10 : 0.055),
                        width: 0.6,
                      ),
                    ),
                    child: Text(
                      m.label(zh: zh),
                      maxLines: 1,
                      style: OmniSpotType.detail(context).copyWith(
                        fontSize: 12.5,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                        color: active
                            ? const Color(0xFFFFFFFF)
                            : theme.colors.textPrimary,
                      ),
                    ),
                  ),
                );
              }(),
            ],
          ],
        ),
      ),
    );
  }
}

