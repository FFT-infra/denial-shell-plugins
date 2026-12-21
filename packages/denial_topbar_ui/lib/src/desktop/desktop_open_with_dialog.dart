/// Shell-native Liquid Glass "Open With / Choose Application" dialog.
///
/// Backed by Freedesktop `.desktop` indexing ([shellDesktopAppIndex]) and
/// `gio mime` / `mimeapps.list` default persistence, giving desktop files a
/// genuine macOS-style "Other..." application chooser with search, recommended
/// vs. all installed apps, and "Always Open With".
library;

import 'dart:async';

import 'package:denial_design/kit_layer.dart'
    show closeKitDialog, isKitDialogOpen, showKitDialog;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/rendering.dart' show AppIconImage;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/desktop_open_with.dart';
import 'package:denial_services/mime_icon_resolver.dart';
import 'package:material_ui/material_ui.dart'
    show Colors, Icons, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

import '../surface/shell_toast_host.dart' show shellToastStore;
import 'desktop_icons_prefs.dart' show desktopDialogRadiusForPreset;

const String kDesktopOpenWithDialogKey = 'denial_shell.desktop_open_with';

/// Opens the native Liquid Glass "Choose Application" dialog for [paths].
void showDesktopOpenWithPickerDialog({
  required WidgetRef ref,
  required List<String> paths,
  required String? mime,
  required String? defaultDesktopId,
  required bool zh,
}) {
  if (paths.isEmpty) return;
  if (isKitDialogOpen(kDesktopOpenWithDialogKey)) {
    closeKitDialog(kDesktopOpenWithDialogKey);
  }
  showKitDialog(
    ref: ref,
    keyName: kDesktopOpenWithDialogKey,
    debugLabel: 'denial_shell.desktop.open_with',
    width: 480,
    radius: desktopDialogRadiusForPreset(kitPreset.value, base: 20),
    closeOpenPanel: true,
    builder: (context, close) => _DesktopOpenWithDialogCard(
      paths: paths,
      initialMime: mime,
      initialDefaultId: defaultDesktopId,
      zh: zh,
      onClose: close,
    ),
  );
}

class _DesktopOpenWithDialogCard extends StatefulWidget {
  const _DesktopOpenWithDialogCard({
    required this.paths,
    required this.initialMime,
    required this.initialDefaultId,
    required this.zh,
    required this.onClose,
  });

  final List<String> paths;
  final String? initialMime;
  final String? initialDefaultId;
  final bool zh;
  final VoidCallback onClose;

  @override
  State<_DesktopOpenWithDialogCard> createState() =>
      _DesktopOpenWithDialogCardState();
}

class _DesktopOpenWithDialogCardState
    extends State<_DesktopOpenWithDialogCard> {
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode(debugLabel: 'open_with_search');

  String _query = '';
  String? _mime;
  String? _defaultId;
  List<DesktopAppEntry> _recommended = const <DesktopAppEntry>[];
  List<DesktopAppEntry> _allApps = const <DesktopAppEntry>[];
  String? _selectedDesktopId;
  bool _alwaysOpenWith = false;
  bool _loading = true;
  String? _lastTapId;
  DateTime? _lastTapAt;

  @override
  void initState() {
    super.initState();
    _mime = widget.initialMime;
    _defaultId = widget.initialDefaultId;
    unawaited(_load());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    await shellDesktopAppIndex.ensureLoaded();
    var mime = _mime;
    if ((mime == null || mime.isEmpty) && widget.paths.isNotEmpty) {
      mime = await detectMimeTypeForPath(widget.paths.first);
    }
    var defaultId = _defaultId;
    List<DesktopAppEntry> recommended = const <DesktopAppEntry>[];
    if (mime != null && mime.isNotEmpty) {
      final assoc = mimeappsAssociationsForMime(mime);
      defaultId = (defaultId != null && defaultId.isNotEmpty)
          ? defaultId
          : assoc.defaultId;
      recommended = shellDesktopAppIndex.appsForMime(
        mime,
        defaultDesktopId: defaultId,
        addedDesktopIds: assoc.added,
        removedDesktopIds: assoc.removed,
      );
    }
    final all = shellDesktopAppIndex.visibleApps;
    if (!mounted) return;
    setState(() {
      _mime = mime;
      _defaultId = defaultId;
      _recommended = recommended;
      _allApps = all;
      _selectedDesktopId = recommended.isNotEmpty
          ? recommended.first.desktopId
          : (all.isNotEmpty ? all.first.desktopId : null);
      _loading = false;
    });
  }

  bool _matchesQuery(DesktopAppEntry app) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return app.name.toLowerCase().contains(q) ||
        app.zhName.toLowerCase().contains(q) ||
        app.desktopId.toLowerCase().contains(q);
  }

  List<DesktopAppEntry> _visibleMatches([String? queryOverride]) {
    final q = (queryOverride ?? _query).trim().toLowerCase();
    bool matches(DesktopAppEntry app) =>
        q.isEmpty ||
        app.name.toLowerCase().contains(q) ||
        app.zhName.toLowerCase().contains(q) ||
        app.desktopId.toLowerCase().contains(q);
    final recIds = <String>{for (final a in _recommended) a.desktopId};
    return <DesktopAppEntry>[
      for (final a in _recommended)
        if (matches(a)) a,
      for (final a in _allApps)
        if (!recIds.contains(a.desktopId) && matches(a)) a,
    ];
  }

  void _updateQuery(String next) {
    final matches = _visibleMatches(next);
    final keepCurrent =
        _selectedDesktopId != null &&
        matches.any((a) => a.desktopId == _selectedDesktopId);
    setState(() {
      _query = next;
      _selectedDesktopId = keepCurrent
          ? _selectedDesktopId
          : (matches.isNotEmpty ? matches.first.desktopId : null);
    });
  }

  void _stepSelection(int delta) {
    final matches = _visibleMatches();
    if (matches.isEmpty) return;
    final curIdx = matches.indexWhere((a) => a.desktopId == _selectedDesktopId);
    final nextIdx = curIdx < 0
        ? (delta > 0 ? 0 : matches.length - 1)
        : (curIdx + delta).clamp(0, matches.length - 1);
    setState(() => _selectedDesktopId = matches[nextIdx].desktopId);
  }

  DesktopAppEntry? get _selectedApp {
    final id = _selectedDesktopId;
    if (id == null) return null;
    for (final a in _visibleMatches()) {
      if (a.desktopId == id) return a;
    }
    return null;
  }

  Future<void> _confirmOpen([DesktopAppEntry? explicit]) async {
    final app = explicit ?? _selectedApp;
    if (app == null) return;
    final mime = _mime;
    if (_alwaysOpenWith && mime != null && mime.isNotEmpty) {
      final saved = await setDefaultDesktopAppForMime(mime, app.desktopId);
      if (saved) {
        shellToastStore.show(
          title: widget.zh
              ? '已将“${app.displayName(zh: true)}”设为默认打开方式'
              : 'Set "${app.displayName(zh: false)}" as default',
          body: mime,
          icon: 'check',
        );
      }
    }
    widget.onClose();
    final ok = await openPathsWithDesktopFile(app.path, widget.paths);
    if (!ok) {
      shellToastStore.show(
        title: widget.zh ? '打开失败' : 'Failed to Open',
        body: app.displayName(zh: widget.zh),
        icon: 'warning',
        tone: 'error',
      );
    }
  }

  void _onRowTap(DesktopAppEntry app) {
    final now = DateTime.now();
    if (_lastTapId == app.desktopId &&
        _lastTapAt != null &&
        now.difference(_lastTapAt!) <= const Duration(milliseconds: 360)) {
      _lastTapId = null;
      _lastTapAt = null;
      unawaited(_confirmOpen(app));
      return;
    }
    _lastTapId = app.desktopId;
    _lastTapAt = now;
    setState(() => _selectedDesktopId = app.desktopId);
  }

  @override
  Widget build(BuildContext context) {
    final zh = widget.zh;
    final theme = ShellTheme.of(context);
    final accent = KitStyle.of(context).accent(theme);
    final isDark = theme.brightness == Brightness.dark;
    final fg = isDark ? Colors.white : const Color(0xFF141821);
    final muted = isDark ? const Color(0x99FFFFFF) : const Color(0x8C141821);
    final border = isDark ? const Color(0x22FFFFFF) : const Color(0x1E000000);
    final inputFill = isDark
        ? const Color(0x24FFFFFF)
        : const Color(0x12000000);

    final targetLabel = widget.paths.length == 1
        ? widget.paths.first.split('/').last
        : (zh ? '${widget.paths.length} 个项目' : '${widget.paths.length} items');

    final defaultNorm = (_defaultId == null || _defaultId!.isEmpty)
        ? ''
        : (_defaultId!.endsWith('.desktop')
              ? _defaultId!
              : '${_defaultId!}.desktop');

    final recIds = <String>{for (final a in _recommended) a.desktopId};
    final filteredRec = _recommended.where(_matchesQuery).toList();
    final filteredOther = <DesktopAppEntry>[
      for (final a in _allApps)
        if (!recIds.contains(a.desktopId) && _matchesQuery(a)) a,
    ];

    return Focus(
      onKeyEvent: (_, ev) {
        if (ev is KeyDownEvent) {
          if (ev.logicalKey == LogicalKeyboardKey.escape) {
            widget.onClose();
            return KeyEventResult.handled;
          }
          if (ev.logicalKey == LogicalKeyboardKey.arrowDown) {
            _stepSelection(1);
            return KeyEventResult.handled;
          }
          if (ev.logicalKey == LogicalKeyboardKey.arrowUp) {
            _stepSelection(-1);
            return KeyEventResult.handled;
          }
          if (ev.logicalKey == LogicalKeyboardKey.enter ||
              ev.logicalKey == LogicalKeyboardKey.numpadEnter) {
            if (_selectedApp != null) {
              unawaited(_confirmOpen());
              return KeyEventResult.handled;
            }
          }
        }
        return KeyEventResult.ignored;
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 540),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildHeader(
              zh: zh,
              targetLabel: targetLabel,
              fg: fg,
              muted: muted,
            ),
            _buildSearchBar(
              zh: zh,
              fg: fg,
              muted: muted,
              border: border,
              inputFill: inputFill,
              accent: accent,
            ),
            SizedBox(height: 1, child: ColoredBox(color: border)),
            Flexible(
              child: _buildAppList(
                zh: zh,
                filteredRec: filteredRec,
                filteredOther: filteredOther,
                defaultNorm: defaultNorm,
                accent: accent,
                fg: fg,
                muted: muted,
              ),
            ),
            SizedBox(height: 1, child: ColoredBox(color: border)),
            _buildFooter(
              zh: zh,
              isDark: isDark,
              accent: accent,
              fg: fg,
              muted: muted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader({
    required bool zh,
    required String targetLabel,
    required Color fg,
    required Color muted,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 16, 14, 10),
    child: Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                zh ? '选择应用程序' : 'Choose Application',
                style: TextStyle(
                  color: fg,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _mime != null && _mime!.isNotEmpty
                    ? '$targetLabel ($_mime)'
                    : targetLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: muted,
                  fontSize: 11.5,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: widget.onClose,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.close_rounded, size: 18, color: muted),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _buildSearchBar({
    required bool zh,
    required Color fg,
    required Color muted,
    required Color border,
    required Color inputFill,
    required Color accent,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
    child: Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: inputFill,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: border),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.search_rounded, size: 16, color: muted),
          const SizedBox(width: 8),
          Expanded(
            child: Material(
              type: MaterialType.transparency,
              child: TextField(
                controller: _searchCtrl,
                focusNode: _searchFocus,
                onChanged: _updateQuery,
                style: TextStyle(
                  color: fg,
                  fontSize: 13,
                  decoration: TextDecoration.none,
                ),
                cursorColor: accent,
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: zh ? '搜索应用程序...' : 'Search applications...',
                  hintStyle: TextStyle(color: muted, fontSize: 13),
                ),
              ),
            ),
          ),
          if (_query.isNotEmpty)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () {
                  _searchCtrl.clear();
                  _updateQuery('');
                },
                child: Icon(Icons.cancel_rounded, size: 15, color: muted),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _buildAppList({
    required bool zh,
    required List<DesktopAppEntry> filteredRec,
    required List<DesktopAppEntry> filteredOther,
    required String defaultNorm,
    required Color accent,
    required Color fg,
    required Color muted,
  }) {
    if (_loading) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            zh ? '正在加载应用程序...' : 'Loading applications...',
            style: TextStyle(
              color: muted,
              fontSize: 13,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      );
    }
    if (filteredRec.isEmpty && filteredOther.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            zh ? '没有找到匹配的应用程序' : 'No matching applications',
            style: TextStyle(
              color: muted,
              fontSize: 13,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      shrinkWrap: true,
      children: <Widget>[
        if (filteredRec.isNotEmpty) ...<Widget>[
          _SectionHeader(
            title: zh ? '推荐应用程序' : 'Recommended Applications',
            color: muted,
          ),
          for (final app in filteredRec)
            _AppPickerRow(
              app: app,
              zh: zh,
              isDefault: app.desktopId == defaultNorm,
              selected: app.desktopId == _selectedDesktopId,
              accent: accent,
              fg: fg,
              muted: muted,
              onTap: () => _onRowTap(app),
            ),
          if (filteredOther.isNotEmpty) const SizedBox(height: 8),
        ],
        if (filteredOther.isNotEmpty) ...<Widget>[
          _SectionHeader(
            title: zh ? '所有应用程序' : 'All Applications',
            color: muted,
          ),
          for (final app in filteredOther)
            _AppPickerRow(
              app: app,
              zh: zh,
              isDefault: app.desktopId == defaultNorm,
              selected: app.desktopId == _selectedDesktopId,
              accent: accent,
              fg: fg,
              muted: muted,
              onTap: () => _onRowTap(app),
            ),
        ],
      ],
    );
  }

  Widget _buildFooter({
    required bool zh,
    required bool isDark,
    required Color accent,
    required Color fg,
    required Color muted,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
    child: Row(
      children: <Widget>[
        Expanded(
          child: _mime != null && _mime!.isNotEmpty
              ? MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () =>
                        setState(() => _alwaysOpenWith = !_alwaysOpenWith),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: _alwaysOpenWith
                                ? accent
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: _alwaysOpenWith ? accent : muted,
                              width: 1.3,
                            ),
                          ),
                          child: _alwaysOpenWith
                              ? const Icon(
                                  Icons.check_rounded,
                                  size: 12,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            zh ? '始终以此方式打开' : 'Always Open With',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: fg,
                              fontSize: 12.5,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        const SizedBox(width: 8),
        _DialogBtn(
          label: zh ? '取消' : 'Cancel',
          isDark: isDark,
          accent: accent,
          primary: false,
          enabled: true,
          onTap: widget.onClose,
        ),
        const SizedBox(width: 8),
        _DialogBtn(
          label: zh ? '打开' : 'Open',
          isDark: isDark,
          accent: accent,
          primary: true,
          enabled: _selectedApp != null,
          onTap: () => unawaited(_confirmOpen()),
        ),
      ],
    ),
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.color});

  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
    child: Text(
      title,
      style: TextStyle(
        color: color,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        decoration: TextDecoration.none,
      ),
    ),
  );
}

class _AppPickerRow extends StatelessWidget {
  const _AppPickerRow({
    required this.app,
    required this.zh,
    required this.isDefault,
    required this.selected,
    required this.accent,
    required this.fg,
    required this.muted,
    required this.onTap,
  });

  final DesktopAppEntry app;
  final bool zh;
  final bool isDefault;
  final bool selected;
  final Color accent;
  final Color fg;
  final Color muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final asset = MimeIconResolver.iconAssetByNameCached(app.icon);
    final labelColor = selected ? Colors.white : fg;
    final subColor = selected ? const Color(0xCCFFFFFF) : muted;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: selected ? accent : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 22,
                height: 22,
                child: asset != null
                    ? AppIconImage(iconPath: asset)
                    : Icon(
                        Icons.apps_rounded,
                        size: 18,
                        color: subColor,
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  app.displayName(zh: zh) +
                      (isDefault
                          ? (zh ? '（默认）' : ' (default)')
                          : ''),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: labelColor,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DialogBtn extends StatelessWidget {
  const _DialogBtn({
    required this.label,
    required this.isDark,
    required this.accent,
    required this.primary,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool isDark;
  final Color accent;
  final bool primary;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = primary
        ? (enabled ? accent : accent.withValues(alpha: 0.35))
        : (isDark ? const Color(0x26FFFFFF) : const Color(0x16000000));
    final fg = primary
        ? Colors.white.withValues(alpha: enabled ? 1.0 : 0.6)
        : (isDark ? Colors.white : const Color(0xFF141821));
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    );
  }
}
