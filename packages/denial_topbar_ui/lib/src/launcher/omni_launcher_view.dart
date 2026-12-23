import 'dart:async';
import 'dart:io' show File;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show KitLayer, closeKitPanel;
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings.dart'
    show kitSettingsToggles, showKitSettings;
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/applications.dart'
    show applicationRecentsProvider, desktopApplicationRecentId;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show KitModPanelScope, ShellSurfaceHostScope;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/detached_run.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../surface/shell_drag_handle.dart' show ShellDragYieldScope;

import 'omni_file_index.dart';
import 'omni_launcher_cards.dart';
import 'omni_launcher_models.dart';
import 'omni_launcher_preview.dart';
import 'omni_launcher_sources.dart';
import 'omni_spotlight_logic.dart';
import 'omni_spotlight_prefs.dart';
import 'omni_spotlight_view.dart';

/// Declarative Omni Launcher / Spotlight atom (`omni.launcher`) supporting 3
/// visual skins (`spotlight`, `bento`, `grid`), 9 unified search modes, inline
/// math/unit evaluation, async `fd` file search, drag-to-Dock, Quick Look
/// split preview, and full keyboard navigation.
class OmniLauncherView extends ConsumerStatefulWidget {
  const OmniLauncherView({
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<OmniLauncherView> createState() => _OmniLauncherViewState();
}

class _OmniLauncherViewState extends ConsumerState<OmniLauncherView> {
  static const Duration _kRecallWindow = Duration(seconds: 90);
  static String _lastClosedQuery = '';
  static OmniLauncherMode _lastClosedMode = OmniLauncherMode.all;
  static DateTime? _lastClosedAt;

  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode(debugLabel: 'OmniLauncherSearch');
  final Map<int, GlobalKey> _itemKeys = <int, GlobalKey>{};

  OmniLauncherMode _mode = OmniLauncherMode.all;
  int _selectedIdx = 0;
  bool _previewOpen = false;
  bool _searchingAsync = false;
  int _asyncGen = 0;
  Timer? _debounce;

  Set<String> _pinnedDockApps = const <String>{};
  List<WallpaperCandidate> _wallpapers = const <WallpaperCandidate>[];
  List<OmniLauncherEntry> _files = const <OmniLauncherEntry>[];
  String? _lastFilePreviewPath;
  OmniFilePreviewData? _filePreview;
  bool _didInitLaunchParams = false;
  List<OmniLauncherEntry>? _cachedEntries;
  Object? _cachedApps;
  Object? _cachedWindows;
  Object? _cachedClipboard;
  Object? _cachedRecents;
  OmniLauncherMode? _cachedMode;
  String? _cachedNeedle;
  bool? _cachedRawEquals;
  bool? _cachedZh;
  Set<String>? _cachedPinned;
  List<WallpaperCandidate>? _cachedWallpapers;
  List<OmniLauncherEntry>? _cachedFiles;

  @override
  void initState() {
    super.initState();
    shellOmniFrecency.load();
    shellSpotlightPrefs.ensureLoaded();
    shellOmniFileIndex.ensureWarm();
    _pinnedDockApps = readOmniDockPinnedAppIds();
    kitOmniLauncherSkin.addListener(_onPrefChanged);
    shellSpotlightPrefs.addListener(_onPrefChanged);
    _searchCtrl.addListener(_onQueryChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _searchFocus.requestFocus();
      _triggerAsyncSources();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInitLaunchParams) {
      _didInitLaunchParams = true;
      _applyInitialLaunchParams();
    }
  }

  @override
  void dispose() {
    _lastClosedQuery = _searchCtrl.text;
    _lastClosedMode = _mode;
    _lastClosedAt = DateTime.now();
    _debounce?.cancel();
    kitOmniLauncherSkin.removeListener(_onPrefChanged);
    shellSpotlightPrefs.removeListener(_onPrefChanged);
    _searchCtrl.removeListener(_onQueryChanged);
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onPrefChanged() {
    _cachedEntries = null;
    if (mounted) setState(() {});
  }

  void _applyInitialLaunchParams() {
    final panelScope = KitModPanelScope.of(context);
    final surfaceScope = ShellSurfaceHostScope.maybeOf(context);
    final outName =
        panelScope.output?.name ?? surfaceScope?.output.name ?? '';
    final surfaceId =
        panelScope.surfaceId ?? surfaceScope?.surface.id ?? '';
    if (outName.isEmpty || surfaceId.isEmpty) return;
    final state = shellSurfaceRuntime.localState(outName, surfaceId);
    final rawMode = state['mode']?.toString();
    final parsedMode = OmniLauncherMode.tryParse(rawMode);
    var explicitParam = false;
    if (parsedMode != null) {
      explicitParam = true;
      _mode = parsedMode;
      shellSurfaceRuntime.setLocalState(outName, surfaceId, 'mode', null);
    }
    final rawQuery = state['query']?.toString();
    if (rawQuery != null && rawQuery.isNotEmpty) {
      explicitParam = true;
      _searchCtrl.text = rawQuery;
      shellSurfaceRuntime.setLocalState(outName, surfaceId, 'query', null);
    }
    // Native macOS Spotlight short-window recall: reopening within 90s restores
    // the previous query fully selected so typing replaces it immediately and
    // pressing Enter re-runs it effortlessly.
    final closedAt = _lastClosedAt;
    if (!explicitParam &&
        closedAt != null &&
        DateTime.now().difference(closedAt) <= _kRecallWindow &&
        (_lastClosedQuery.isNotEmpty ||
            _lastClosedMode != OmniLauncherMode.all)) {
      _mode = _lastClosedMode;
      if (_lastClosedQuery.isNotEmpty) {
        _searchCtrl.value = TextEditingValue(
          text: _lastClosedQuery,
          selection: TextSelection(
            baseOffset: 0,
            extentOffset: _lastClosedQuery.length,
          ),
        );
      }
    }
  }

  void _onQueryChanged() {
    _selectedIdx = 0;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 110), () {
      if (mounted) _triggerAsyncSources();
    });
    if (mounted) setState(() {});
  }

  ({OmniLauncherMode effectiveMode, String needle, bool rawEquals})
  _parsedQuery() {
    final raw = _searchCtrl.text;
    final parsed = parseOmniLauncherQuery(raw);
    return (
      effectiveMode: parsed.forcedMode ?? _mode,
      needle: parsed.needle,
      rawEquals: raw.trimLeft().startsWith('='),
    );
  }

  void _triggerAsyncSources() {
    final pq = _parsedQuery();
    final gen = ++_asyncGen;
    final needFiles =
        pq.effectiveMode == OmniLauncherMode.files ||
        (pq.effectiveMode == OmniLauncherMode.all &&
            shellSpotlightPrefs.isSearchSourceEnabled('files') &&
            pq.needle.length >= 2);
    final needWallpapers =
        pq.effectiveMode == OmniLauncherMode.wallpaper ||
        (pq.effectiveMode == OmniLauncherMode.all &&
            shellSpotlightPrefs.isSearchSourceEnabled('wallpaper') &&
            (_isWallpaperKeyword(pq.needle) || pq.needle.isEmpty));

    if (!needFiles && !needWallpapers) {
      if (_files.isNotEmpty || _searchingAsync) {
        setState(() {
          _files = const <OmniLauncherEntry>[];
          _searchingAsync = false;
        });
      }
      return;
    }

    setState(() => _searchingAsync = true);
    unawaited(() async {
      final futures = await Future.wait<Object>(<Future<Object>>[
        needFiles
            ? queryOmniFiles(needle: pq.needle)
            : Future<List<OmniLauncherEntry>>.value(
                const <OmniLauncherEntry>[],
              ),
        needWallpapers
            ? queryOmniWallpapers(ref, pq.needle)
            : Future<List<WallpaperCandidate>>.value(
                const <WallpaperCandidate>[],
              ),
      ]);
      if (!mounted || gen != _asyncGen) return;
      setState(() {
        _files = futures[0] as List<OmniLauncherEntry>;
        _wallpapers = futures[1] as List<WallpaperCandidate>;
        _searchingAsync = false;
      });
    }());
  }

  bool _isWallpaperKeyword(String q) {
    final l = q.toLowerCase();
    return l.contains('wall') || l.contains('bg') || l.contains('壁纸');
  }

  void _ensureFilePreviewLoaded(OmniLauncherEntry? entry) {
    final path = entry?.filePath;
    if (path == null || path.isEmpty) {
      _lastFilePreviewPath = null;
      _filePreview = null;
      return;
    }
    if (path == _lastFilePreviewPath) return;
    _lastFilePreviewPath = path;
    // Retain the previous preview frame while the next file loads asynchronously
    // so rapid arrow-key browsing never flashes blank between items.
    unawaited(
      readOmniFilePreview(path).then((data) {
        if (!mounted || _lastFilePreviewPath != path) return;
        setState(() => _filePreview = data);
      }),
    );
  }

  void _closeLauncher() {
    final sid = KitModPanelScope.of(context).surfaceId;
    if (sid != null && sid.isNotEmpty) {
      closeKitPanel(sid);
    } else {
      closeKitPanel();
    }
  }

  void _activateEntry(OmniLauncherEntry entry) {
    shellOmniFrecency.recordLaunch(entry.id);
    switch (entry.mode) {
      case OmniLauncherMode.apps:
        final winId = entry.metadata['windowId'];
        if (winId is int) {
          widget.services.activateWindow(winId);
          _closeLauncher();
          return;
        }
        final id = entry.desktopId ?? entry.appId;
        if (id != null && id.isNotEmpty) {
          ref
              .read(applicationRecentsProvider.notifier)
              .record(desktopApplicationRecentId(id));
          final mid = KitModPanelScope.of(context).output?.monitorId;
          unawaited(widget.services.launchApplication(id, monitorId: mid));
        }
        _closeLauncher();
      case OmniLauncherMode.files:
        final path = entry.filePath;
        if (path != null && path.isNotEmpty) {
          unawaited(
            runDetached(
              'xdg-open',
              <String>[path],
              timeout: const Duration(seconds: 4),
            ),
          );
        }
        _closeLauncher();
      case OmniLauncherMode.clipboard:
        final clipId = entry.clipboardId;
        if (clipId != null) {
          unawaited(ref.read(clipboardHistoryProvider.notifier).activate(clipId));
        }
        _closeLauncher();
      case OmniLauncherMode.calc:
        final val = entry.mathResult ?? entry.title;
        unawaited(Clipboard.setData(ClipboardData(text: val)));
        _closeLauncher();
      case OmniLauncherMode.wallpaper:
        final candidate = entry.metadata['candidate'];
        if (candidate is WallpaperCandidate) {
          final ctrl = ref.read(wallpaperControllerProvider.notifier);
          unawaited(() async {
            final res =
                candidate.resource ?? await ctrl.resolveCandidate(candidate);
            if (res != null) {
              final targetOut = kitWallpaperTargetOutput.value.trim();
              ctrl.commitCandidate(
                candidate,
                res,
                revealOriginFraction: const Offset(0.5, 0.5),
                target: targetOut.isNotEmpty
                    ? WallpaperTarget.output(targetOut)
                    : const WallpaperTarget.all(),
              );
            }
          }());
        }
        _closeLauncher();
      case OmniLauncherMode.settings:
        final paletteId = entry.metadata['paletteId'];
        if (paletteId is String && paletteId.isNotEmpty) {
          kitPaletteOverride.set(paletteId == '__reset__' ? null : paletteId);
          _closeLauncher();
          return;
        }
        final toggleId = entry.metadata['toggleId'];
        if (toggleId is String && toggleId.isNotEmpty) {
          for (final t in kitSettingsToggles.all) {
            if (t.id == toggleId) {
              t.write(!t.read());
              setState(() {});
              return;
            }
          }
        }
        _closeLauncher();
        if (entry.settingsPageId != null) {
          showKitSettings(
            ref: ref,
            page: entry.settingsPageId,
            tab: entry.settingsTabId,
            focusId: entry.settingsFocusId,
          );
        }
      case OmniLauncherMode.actions:
        _closeLauncher();
        final openUrl = entry.metadata['openUrl'];
        if (openUrl is String && openUrl.isNotEmpty) {
          unawaited(
            runDetached(
              'xdg-open',
              <String>[openUrl],
              timeout: const Duration(seconds: 4),
            ),
          );
          return;
        }
        final actionId = entry.actionId;
        if (actionId != null && actionId.isNotEmpty) {
          final mid = KitModPanelScope.of(context).output?.monitorId;
          unawaited(
            kitActions.invokeBinding(
              KitActionBinding(actionId: actionId, arg: entry.actionArg),
              monitorId: mid,
            ),
          );
        }
      case OmniLauncherMode.scripts:
      case OmniLauncherMode.all:
        _closeLauncher();
    }
  }

  void _copyEntry(OmniLauncherEntry entry) {
    final text = switch (entry.mode) {
      OmniLauncherMode.calc => entry.mathResult ?? entry.title,
      OmniLauncherMode.files => entry.filePath ?? entry.title,
      OmniLauncherMode.clipboard =>
        entry.metadata['preview']?.toString() ?? entry.title,
      _ => entry.subtitle.isNotEmpty ? entry.subtitle : entry.title,
    };
    unawaited(Clipboard.setData(ClipboardData(text: text)));
  }

  Future<void> _toggleDockPin(OmniLauncherEntry entry) async {
    if (!entry.supportsDockPin) return;
    await shellActions.dispatch(
      ShellActionEnvelope(
        id: 'dock.toggle_pin',
        params: <String, Object?>{
          'id': entry.desktopId ?? entry.appId!,
          'appId': entry.appId!,
          'name': entry.title,
        },
      ),
    );
    if (!mounted) return;
    setState(() => _pinnedDockApps = readOmniDockPinnedAppIds());
  }

  Future<void> _revealPathInFiles(String path) async {
    final uri = Uri.file(path).toString();
    final res = await runDetached(
      'dbus-send',
      <String>[
        '--session',
        '--dest=org.freedesktop.FileManager1',
        '--type=method_call',
        '/org/freedesktop/FileManager1',
        'org.freedesktop.FileManager1.ShowItems',
        'array:string:$uri',
        'string:',
      ],
      timeout: const Duration(seconds: 3),
    );
    if (res.exitCode != 0) {
      final parent = File(path).parent.path;
      await runDetached(
        'xdg-open',
        <String>[parent],
        timeout: const Duration(seconds: 4),
      );
    }
  }

  Future<void> _runSpotlightItemAction(
    OmniLauncherEntry entry,
    OmniItemAction action,
  ) async {
    switch (action.id) {
      case 'primary':
        _activateEntry(entry);
      case 'toggle_pin':
        await _toggleDockPin(entry);
      case 'reveal':
        final path = entry.filePath ?? entry.wallpaperPath;
        if (path != null && path.isNotEmpty) {
          _closeLauncher();
          await _revealPathInFiles(path);
        }
      case 'copy':
        _copyEntry(entry);
        _closeLauncher();
      case 'copy_path':
        final path = entry.filePath ?? entry.wallpaperPath ?? '';
        if (path.isNotEmpty) {
          await Clipboard.setData(ClipboardData(text: path));
        }
        _closeLauncher();
      case 'copy_breakdown':
        final text =
            entry.conversionBreakdown ?? entry.mathResult ?? entry.title;
        await Clipboard.setData(ClipboardData(text: text));
        _closeLauncher();
      case 'trash':
        final path = entry.filePath;
        if (path != null && path.isNotEmpty) {
          await runDetached(
            'gio',
            <String>['trash', path],
            timeout: const Duration(seconds: 5),
          );
          if (mounted) _triggerAsyncSources();
        }
        _closeLauncher();
    }
  }

  void _cycleMode(int delta) {
    const modes = OmniLauncherMode.values;
    final idx = (modes.indexOf(_mode) + delta) % modes.length;
    setState(() {
      _mode = modes[idx < 0 ? idx + modes.length : idx];
      _selectedIdx = 0;
    });
    _triggerAsyncSources();
  }

  void _moveSelection(int delta, int count) {
    if (count <= 0) return;
    setState(() {
      _selectedIdx = (_selectedIdx + delta).clamp(0, count - 1);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final key = _itemKeys[_selectedIdx];
      final ctx = key?.currentContext;
      if (ctx != null) {
        unawaited(
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 90),
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ),
        );
      }
    });
  }

  KeyEventResult _handleKeyEvent(
    KeyEvent event,
    List<OmniLauncherEntry> entries,
    OmniLauncherSkin skin,
  ) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;

    if (ctrl && key == LogicalKeyboardKey.keyK) {
      setState(() {
        _mode = OmniLauncherMode.actions;
        _selectedIdx = 0;
      });
      _searchFocus.requestFocus();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_searchCtrl.text.isNotEmpty) {
        _searchCtrl.clear();
        return KeyEventResult.handled;
      }
      if (_previewOpen && skin != OmniLauncherSkin.bento) {
        setState(() => _previewOpen = false);
        return KeyEventResult.handled;
      }
      _closeLauncher();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab) {
      _cycleMode(shift ? -1 : 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _moveSelection(skin == OmniLauncherSkin.grid ? 4 : 1, entries.length);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _moveSelection(skin == OmniLauncherSkin.grid ? -4 : -1, entries.length);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageDown) {
      final pageStep = skin == OmniLauncherSkin.grid ? 8 : 6;
      _moveSelection(pageStep, entries.length);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageUp) {
      final pageStep = skin == OmniLauncherSkin.grid ? -8 : -6;
      _moveSelection(pageStep, entries.length);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home && _searchCtrl.text.isEmpty) {
      if (entries.isNotEmpty) {
        setState(() => _selectedIdx = 0);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end && _searchCtrl.text.isEmpty) {
      if (entries.isNotEmpty) {
        setState(() => _selectedIdx = entries.length - 1);
      }
      return KeyEventResult.handled;
    }
    if (skin == OmniLauncherSkin.grid && key == LogicalKeyboardKey.arrowRight) {
      _moveSelection(1, entries.length);
      return KeyEventResult.handled;
    }
    if (skin == OmniLauncherSkin.grid && key == LogicalKeyboardKey.arrowLeft) {
      _moveSelection(-1, entries.length);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (entries.isNotEmpty) {
        _activateEntry(entries[_selectedIdx.clamp(0, entries.length - 1)]);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.space &&
        (ctrl || shift || _searchCtrl.text.isEmpty || !_searchFocus.hasFocus)) {
      if (skin != OmniLauncherSkin.bento) {
        setState(() => _previewOpen = !_previewOpen);
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final muted = theme.colors.textSecondary;
    final accent = style.accent(theme);

    final appsVal = ref.watch(widget.services.applications);
    final windowsVal = ref.watch(
      shellControllerProvider.select((s) => s.openAppWindows),
    );
    final clipboardVal = ref.watch(clipboardHistoryProvider);
    final recentsVal = ref.watch(applicationRecentsProvider);

    final skin = resolveOmniLauncherSkin(
      configuredSkin: kitOmniLauncherSkin.value,
      chromeLauncherSkin: style.chrome.launcherSkin,
      archetypeName: style.archetype.name,
      presetId: kitPreset.value,
    );
    final showPreview = skin == OmniLauncherSkin.bento || _previewOpen;
    final pq = _parsedQuery();
    final cacheHit =
        _cachedEntries != null &&
        _cachedMode == pq.effectiveMode &&
        _cachedNeedle == pq.needle &&
        _cachedRawEquals == pq.rawEquals &&
        _cachedZh == zh &&
        identical(_cachedApps, appsVal) &&
        identical(_cachedWindows, windowsVal) &&
        identical(_cachedClipboard, clipboardVal) &&
        identical(_cachedRecents, recentsVal) &&
        identical(_cachedPinned, _pinnedDockApps) &&
        identical(_cachedWallpapers, _wallpapers) &&
        identical(_cachedFiles, _files);
    final entries = cacheHit
        ? _cachedEntries!
        : (_cachedEntries = collectSyncOmniEntries(
            context: context,
            ref: ref,
            services: widget.services,
            activeMode: pq.effectiveMode,
            needle: pq.needle,
            rawStartsWithEquals: pq.rawEquals,
            pinnedDockApps: _pinnedDockApps,
            cachedWallpapers: _wallpapers,
            cachedFiles: _files,
          ));
    if (!cacheHit) {
      _cachedMode = pq.effectiveMode;
      _cachedNeedle = pq.needle;
      _cachedRawEquals = pq.rawEquals;
      _cachedZh = zh;
      _cachedApps = appsVal;
      _cachedWindows = windowsVal;
      _cachedClipboard = clipboardVal;
      _cachedRecents = recentsVal;
      _cachedPinned = _pinnedDockApps;
      _cachedWallpapers = _wallpapers;
      _cachedFiles = _files;
    }
    if (skin == OmniLauncherSkin.spotlight) {
      final wallpaperDark =
          ref.watch(wallpaperAccentProvider).color.computeLuminance() < 0.34;
      return OmniSpotlightView(
        services: widget.services,
        searchController: _searchCtrl,
        searchFocus: _searchFocus,
        activeMode: pq.effectiveMode,
        rawMode: _mode,
        needle: pq.needle,
        entries: entries,
        searchingAsync: _searchingAsync,
        filePreview: _filePreview,
        wallpaperDark: wallpaperDark,
        onSelectMode: (m) {
          _debounce?.cancel();
          setState(() {
            _mode = m;
            _selectedIdx = 0;
            _cachedEntries = null;
          });
          _triggerAsyncSources();
          _searchFocus.requestFocus();
        },
        onOpenSettings: () {
          _closeLauncher();
          showKitSettings(ref: ref, page: 'launcher');
        },
        onSelectedEntryChanged: _ensureFilePreviewLoaded,
        onActivateEntry: _activateEntry,
        onRunItemAction: _runSpotlightItemAction,
        onCopyEntry: _copyEntry,
        onToggleDockPin: _toggleDockPin,
        onStartClipboardDrag: (id) =>
            unawaited(ref.read(clipboardHistoryProvider.notifier).startDrag(id)),
        onClose: _closeLauncher,
      );
    }

    final safeIdx = entries.isEmpty
        ? 0
        : _selectedIdx.clamp(0, entries.length - 1);
    final selectedEntry = entries.isEmpty ? null : entries[safeIdx];
    if (showPreview) _ensureFilePreviewLoaded(selectedEntry);

    final layerAnim =
        context.dependOnInheritedWidgetOfExactType<KitLayer>()?.animation ??
        kAlwaysCompleteAnimation;

    return ShellDragYieldScope(
      surfaceId: 'omni_launcher',
      onDropDismiss: _closeLauncher,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        child: GlassCard(
        radius: style.corner(20),
        tier: KitTier.popover,
        fade: layerAnim,
        child: Focus(
          onKeyEvent: (_, event) => _handleKeyEvent(event, entries, skin),
          child: SizedBox(
            height: 490,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _buildSearchHeader(
                    context: context,
                    zh: zh,
                    ink: ink,
                    muted: muted,
                    accent: accent,
                    skin: skin,
                    showPreview: showPreview,
                    style: style,
                  ),
                  const SizedBox(height: 10),
                  OmniModeChipsBar(
                    activeMode: pq.effectiveMode,
                    onSelect: (m) {
                      setState(() {
                        _mode = m;
                        _selectedIdx = 0;
                      });
                      _triggerAsyncSources();
                    },
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Expanded(
                          flex: showPreview ? 11 : 1,
                          child: _buildResultsList(
                            entries,
                            safeIdx,
                            skin,
                            zh,
                            muted,
                          ),
                        ),
                        if (showPreview) ...<Widget>[
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 10,
                            child: OmniLauncherPreviewPane(
                              entry: selectedEntry,
                              services: widget.services,
                              filePreview: _filePreview,
                              onActivate: () {
                                if (selectedEntry != null) {
                                  _activateEntry(selectedEntry);
                                }
                              },
                              onCopy: () {
                                if (selectedEntry != null) {
                                  _copyEntry(selectedEntry);
                                }
                              },
                              onToggleDockPin:
                                  selectedEntry?.supportsDockPin == true
                                  ? () => unawaited(
                                      _toggleDockPin(selectedEntry!),
                                    )
                                  : null,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildFooterHints(zh, muted, skin),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildSearchHeader({
    required BuildContext context,
    required bool zh,
    required Color ink,
    required Color muted,
    required Color accent,
    required OmniLauncherSkin skin,
    required bool showPreview,
    required KitStyle style,
  }) {
    final isTerminal = skin == OmniLauncherSkin.terminal;
    final isFluent = skin == OmniLauncherSkin.fluent;
    final radius = isTerminal
        ? BorderRadius.zero
        : BorderRadius.circular(isFluent ? 6 : style.corner(12));
    final border = isTerminal
        ? Border.all(color: accent.withValues(alpha: 0.85), width: 1.4)
        : isFluent
        ? Border(
            top: BorderSide(color: ink.withValues(alpha: 0.10), width: 0.8),
            left: BorderSide(color: ink.withValues(alpha: 0.10), width: 0.8),
            right: BorderSide(color: ink.withValues(alpha: 0.10), width: 0.8),
            bottom: BorderSide(color: accent.withValues(alpha: 0.90), width: 2),
          )
        : Border.all(color: ink.withValues(alpha: 0.10), width: 0.8);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isTerminal ? 10 : 12,
        vertical: isTerminal ? 7 : 9,
      ),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: isTerminal ? 0.04 : 0.065),
        borderRadius: radius,
        border: border,
      ),
      child: Row(
        children: <Widget>[
          if (isTerminal)
            Text(
              '>',
              style: KitTypography.menuRow.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            )
          else
            Icon(KitIcons.search, size: 16, color: accent),
          const SizedBox(width: 9),
          Expanded(
            child: Stack(
              alignment: Alignment.centerLeft,
              children: <Widget>[
                if (_searchCtrl.text.isEmpty)
                  IgnorePointer(
                    child: Text(
                      zh
                          ? '搜索应用、文件、剪贴板、算式或 >动作…'
                          : 'Search apps, files, clipboard, math, or >actions...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.menuRow.copyWith(
                        fontSize: 13.5,
                        color: muted,
                      ),
                    ),
                  ),
                EditableText(
                  controller: _searchCtrl,
                  focusNode: _searchFocus,
                  style: KitTypography.menuRow.copyWith(
                    fontSize: 13.5,
                    color: ink,
                  ),
                  cursorColor: accent,
                  backgroundCursorColor: accent.withValues(alpha: 0.25),
                ),
              ],
            ),
          ),
          if (_searchingAsync)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Text(
                '...',
                style: KitTypography.caption.copyWith(color: muted),
              ),
            ),
          if (_searchCtrl.text.isNotEmpty)
            Pressable(
              onTap: () => _searchCtrl.clear(),
              scale: 0.92,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.close_rounded, size: 15, color: muted),
              ),
            ),
          if (skin != OmniLauncherSkin.bento)
            Pressable(
              onTap: () => setState(() => _previewOpen = !_previewOpen),
              scale: 0.92,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  showPreview
                      ? Icons.vertical_split_rounded
                      : Icons.vertical_split_outlined,
                  size: 16,
                  color: showPreview ? accent : muted,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildResultsList(
    List<OmniLauncherEntry> entries,
    int safeIdx,
    OmniLauncherSkin skin,
    bool zh,
    Color muted,
  ) {
    if (entries.isEmpty) {
      return Center(
        child: Text(
          zh ? '未找到匹配结果' : 'No matching results',
          style: KitTypography.caption.copyWith(color: muted),
        ),
      );
    }

    if (skin == OmniLauncherSkin.grid) {
      return GridView.builder(
        itemCount: entries.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.05,
        ),
        itemBuilder: (_, i) {
          final key = _itemKeys.putIfAbsent(i, () => GlobalKey());
          final item = entries[i];
          return KeyedSubtree(
            key: key,
            child: OmniLauncherGridTile(
              entry: item,
              services: widget.services,
              selected: i == safeIdx,
              onTap: () => _activateEntry(item),
              onHover: () {
                if (_selectedIdx != i) setState(() => _selectedIdx = i);
              },
            ),
          );
        },
      );
    }

    return ListView.separated(
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 3),
      itemBuilder: (_, i) {
        final key = _itemKeys.putIfAbsent(i, () => GlobalKey());
        final item = entries[i];
        return KeyedSubtree(
          key: key,
          child: OmniLauncherResultTile(
            entry: item,
            services: widget.services,
            selected: i == safeIdx,
            onTap: () => _activateEntry(item),
            onHover: () {
              if (_selectedIdx != i) setState(() => _selectedIdx = i);
            },
          ),
        );
      },
    );
  }

  Widget _buildFooterHints(bool zh, Color muted, OmniLauncherSkin skin) {
    final dockHint = kitDockEnabled.value
        ? (zh ? '  |  拖拽应用到 Dock 固定' : '  |  Drag app to Dock to pin')
        : '';
    final hint = zh
        ? 'Enter 打开  |  Tab 切换分类  |  Ctrl+K 动作  |  ${skin == OmniLauncherSkin.bento ? 'Bento 预览常驻' : 'Space 快速预览'}$dockHint'
        : 'Enter Open  |  Tab Mode  |  Ctrl+K Actions  |  ${skin == OmniLauncherSkin.bento ? 'Bento preview active' : 'Space Quick Look'}$dockHint';
    return Text(
      hint,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: KitTypography.caption.copyWith(fontSize: 10.5, color: muted),
    );
  }
}
