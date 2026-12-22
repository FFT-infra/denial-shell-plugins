import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show KitLayer;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_springs.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../surface/declarative_panel_geometry.dart';
import '../surface/shell_drag_handle.dart' show ShellDragYieldScope;
import 'omni_launcher_models.dart';
import 'omni_launcher_sources.dart';
import 'omni_spotlight_chrome.dart';
import 'omni_spotlight_grids.dart';
import 'omni_spotlight_logic.dart';
import 'omni_spotlight_motion.dart';
import 'omni_spotlight_prefs.dart';
import 'omni_spotlight_quick_look.dart';
import 'omni_spotlight_rows.dart';

const List<OmniLauncherMode> _kSpotlightScopes = kSpotlightAllScopes;

List<OmniLauncherEntry> _filterSpotlightEntries(
  List<OmniLauncherEntry> entries, {
  required bool showFileFilters,
  required String fileFilter,
  required bool showAppCategories,
  required String appCategory,
  required OmniLauncherMode? globalFilter,
}) {
  if (globalFilter != null) {
    return entries
        .where((e) => e.mode == globalFilter)
        .toList(growable: false);
  }
  if (showFileFilters && fileFilter != 'all') {
    return entries
        .where((e) => OmniSpotlightFileFilterBar.matchesFilter(e, fileFilter))
        .toList(growable: false);
  }
  if (showAppCategories && appCategory != 'all') {
    return entries
        .where(
          (e) => shellSpotlightAppCategories.categoryFor(e) == appCategory,
        )
        .toList(growable: false);
  }
  return entries;
}

List<OmniLauncherMode> _collectAvailableGlobalModes(
  List<OmniLauncherEntry> entries,
) {
  final seen = <OmniLauncherMode>{};
  final ordered = <OmniLauncherMode>[];
  for (final e in entries) {
    if (seen.add(e.mode)) ordered.add(e.mode);
  }
  return ordered;
}

/// Authentic macOS 26 (Tahoe) Liquid Glass Spotlight presentation:
/// - Bare state: floating 56px Liquid Glass capsule + 4 spring-budding 54px
///   circular scope buttons sharing one [BackdropGroup].
/// - Typed / scoped state: buttons retract smoothly into the capsule while the
///   results card grows downward (`AnimatedSize 320ms outCubic`), keeping the
///   search field pinned at the exact same vertical position.
/// - Supports Top Hit inline ghost autocomplete, Up/Down search history recall,
///   grouped Top Hit + category sections (`Cmd/Ctrl+Up/Down` section jump),
///   `Tab`/`Ctrl+K` in-place per-item Actions drawer with two-Enter destructive
///   confirmation, `Cmd+Y` / preview toggle split Quick Look (`640 -> 780`),
///   and live `Cmd/Alt` path bar + `Cmd/Alt+Enter` Reveal in Files.
class OmniSpotlightView extends StatefulWidget {
  const OmniSpotlightView({
    required this.services,
    required this.searchController,
    required this.searchFocus,
    required this.activeMode,
    required this.rawMode,
    required this.needle,
    required this.entries,
    required this.searchingAsync,
    required this.filePreview,
    this.wallpaperDark = false,
    required this.onSelectMode,
    required this.onSelectedEntryChanged,
    required this.onActivateEntry,
    required this.onRunItemAction,
    required this.onCopyEntry,
    required this.onToggleDockPin,
    this.onStartClipboardDrag,
    this.onOpenSettings,
    required this.onClose,
    super.key,
  });

  final ShellServices services;
  final TextEditingController searchController;
  final FocusNode searchFocus;
  final OmniLauncherMode activeMode;
  final OmniLauncherMode rawMode;
  final String needle;
  final List<OmniLauncherEntry> entries;
  final bool searchingAsync;
  final OmniFilePreviewData? filePreview;
  final bool wallpaperDark;
  final ValueChanged<OmniLauncherMode> onSelectMode;
  final ValueChanged<OmniLauncherEntry?> onSelectedEntryChanged;
  final ValueChanged<OmniLauncherEntry> onActivateEntry;
  final Future<void> Function(OmniLauncherEntry entry, OmniItemAction action)
  onRunItemAction;
  final ValueChanged<OmniLauncherEntry> onCopyEntry;
  final Future<void> Function(OmniLauncherEntry entry) onToggleDockPin;
  final ValueChanged<int>? onStartClipboardDrag;
  final VoidCallback? onOpenSettings;
  final VoidCallback onClose;

  static const double fieldHeight = 56.0;
  static const double buttonSize = 54.0;
  static const double buttonGap = 10.0;
  static const double baseWidth = 640.0;
  static const double gridWidth = 844.0;
  static const double previewWidth = 780.0;
  static const int appGridColumns = 7;
  static const int fileGridColumns = 5;
  static const double maxListHeight = 410.0;
  static const double _maxBodyHeight = maxListHeight + 82.0;

  @override
  State<OmniSpotlightView> createState() => _OmniSpotlightViewState();
}

({double maxSafeWidth, double effectiveMaxBodyH, double effectiveMaxListH})
_clampSpotlightViewport(
  Size viewportSize, {
  double? parentMaxWidth,
  DeclarativePanelGeometryScope? geo,
}) {
  final maxSafeWidth = clampSpotlightStageWidth(
    targetWidth: geo != null
        ? math.min(geo.config.maxWidth, geo.availWidth)
        : (viewportSize.width > 0
              ? math.max(320.0, viewportSize.width - 32.0)
              : OmniSpotlightView.gridWidth),
    viewportWidth: viewportSize.width,
    parentMaxWidth: parentMaxWidth,
  );
  final availBodyH = geo != null
      ? math.max(
          180.0,
          geo.availHeight - OmniSpotlightView.fieldHeight - 20.0,
        )
      : (viewportSize.height > 0
            ? math.max(
                180.0,
                (viewportSize.height * (1.0 - 203 / 982)) -
                    OmniSpotlightView.fieldHeight -
                    28.0,
              )
            : OmniSpotlightView._maxBodyHeight);
  final desiredCap = geo?.userBodyHeight != null
      ? geo!.userBodyHeight!.clamp(geo.config.minHeight, availBodyH)
      : math.min(OmniSpotlightView._maxBodyHeight, availBodyH);
  final effectiveMaxBodyH = math.min(desiredCap, availBodyH);
  final effectiveMaxListH = math.max(
    160.0,
    effectiveMaxBodyH - 82.0,
  );
  return (
    maxSafeWidth: maxSafeWidth,
    effectiveMaxBodyH: effectiveMaxBodyH,
    effectiveMaxListH: effectiveMaxListH,
  );
}

class _OmniSpotlightViewState extends State<OmniSpotlightView>
    with TickerProviderStateMixin {
  // Unified velocity-preserving physics engine (single KitSprings ticker):
  // - widthSpring + heightSpring + yieldSpring stay 100% phase-locked and
  //   preserve momentum across rapid Ctrl+1/2/3/4/Esc sequences.
  static const double _firstDelay = 0.12;
  static const double _stagger = 0.068;
  static const double _budTime = 0.36;
  static const double _glyphDelay = 0.16;
  static const double _glyphTime = 0.20;
  static final double _revealSeconds =
      _firstDelay + (_kSpotlightScopes.length - 1) * _stagger + _budTime;
  static final Duration _revealDuration = Duration(
    milliseconds: (_revealSeconds * 1000).round(),
  );
  static const Duration _absorbDuration = Duration(milliseconds: 140);

  static const KitSpringTuning _widthTuning = KitSpringTuning(260, 0.94);
  static const KitSpringTuning _heightTuning = KitSpringTuning(280, 0.94);
  static const KitSpringTuning _giveWayTuning = KitSpringTuning(230, 0.92);
  static const KitSpringTuning _absorbTuning = KitSpringTuning(320, 0.94);

  late final KitSpring _widthSpring = KitSpring(
    OmniSpotlightView.baseWidth,
    _widthTuning,
  );
  late final KitSpring _heightSpring = KitSpring(0.0, _heightTuning);
  late final KitSpring _yieldSpring = KitSpring(
    (_isBare && KitMotion.now.reduced) ? 1.0 : 0.0,
    _giveWayTuning,
  );
  late final KitSprings _springs = KitSprings(
    this,
    <KitSpring>[_widthSpring, _heightSpring, _yieldSpring],
    tolerance: 0.002,
  );

  late final AnimationController _buttons = AnimationController(
    vsync: this,
    duration: KitMotion.now.duration(_revealDuration),
    value: (_isBare && KitMotion.now.reduced) ? 1.0 : 0.0,
  );
  late final AnimationController _absorbCtrl = AnimationController(
    vsync: this,
    duration: KitMotion.now.duration(_absorbDuration),
    value: 0.0,
  );
  Timer? _initialBudTimer;

  late final List<Animation<double>> _budding = <Animation<double>>[
    for (var i = 0; i < _kSpotlightScopes.length; i++)
      _buttons.drive(
        CurveTween(
          curve: Interval(
            (_firstDelay + i * _stagger) / _revealSeconds,
            (_firstDelay + i * _stagger + _budTime) / _revealSeconds,
            curve: const _SmoothStepCurve(),
          ),
        ),
      ),
  ];

  late final List<Animation<double>> _glyphs = <Animation<double>>[
    for (var i = 0; i < _kSpotlightScopes.length; i++)
      _buttons.drive(
        CurveTween(
          curve: Interval(
            (_firstDelay + i * _stagger + _glyphDelay) / _revealSeconds,
            (_firstDelay + i * _stagger + _glyphDelay + _glyphTime) /
                _revealSeconds,
            curve: const _SmoothStepCurve(),
          ),
        ),
      ),
  ];

  final ScrollController _scroll = ScrollController();
  final Map<int, GlobalKey> _rowKeys = <int, GlobalKey>{};

  int _selectedIdx = 0;
  bool _previewOpen = false;
  bool _lastAutoOpenPreview = false;
  bool _moreMenuOpen = false;
  bool _hasNavigatedResults = false;
  bool _holdingModifier = false;
  String _appCategory = 'all';
  String _fileFilter = 'all';
  OmniLauncherMode? _globalFilter;
  int? _historyCursor;
  bool _walkingHistory = false;

  OmniLauncherEntry? _actionsFor;
  List<OmniItemAction> _actionsList = const <OmniItemAction>[];
  int _actionIdx = 0;
  String? _armedActionId;

  String? _lastPressedId;
  DateTime _lastPressedAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastKeyAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _instantSelection = false;
  OmniLauncherMode? _hoveredScope;
  String? _lastReportedId;
  Offset? _lastHoverPos;
  bool _wasBare = true;
  double? _measuredBodyH;
  String _measuredSignature = '';
  bool _hasUserBodyHeight = false;

  bool get _isBare =>
      widget.searchController.text.isEmpty &&
      widget.rawMode == OmniLauncherMode.all;

  @override
  void initState() {
    super.initState();
    _wasBare = _isBare;
    shellSpotlightPrefs.ensureLoaded();
    _lastAutoOpenPreview = shellSpotlightPrefs.autoOpenPreview;
    _previewOpen = _lastAutoOpenPreview;
    shellSpotlightPrefs.addListener(_onPrefsOrCategoriesChanged);
    shellSpotlightHistory.load();
    shellSpotlightAppCategories.addListener(_onPrefsOrCategoriesChanged);
    unawaited(shellSpotlightAppCategories.ensureLoaded());
    widget.searchController.addListener(_onQueryTextChanged);
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    if (_isBare && !KitMotion.now.reduced) {
      _initialBudTimer = Timer(
        KitMotion.now.duration(const Duration(milliseconds: 110)),
        () {
          if (mounted && _isBare) {
            _buttons.forward(from: 0.0);
            _yieldSpring
              ..tune(_giveWayTuning)
              ..target = 1.0;
            _springs.kick(reduceMotion: KitMotion.now.reduced);
          }
        },
      );
    }
  }

  void _onPrefsOrCategoriesChanged() {
    if (!mounted) return;
    final nextAuto = shellSpotlightPrefs.autoOpenPreview;
    if (nextAuto != _lastAutoOpenPreview) {
      _lastAutoOpenPreview = nextAuto;
      _previewOpen = nextAuto;
    }
    setState(() {});
  }

  @override
  void didUpdateWidget(covariant OmniSpotlightView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rawMode != widget.rawMode ||
        oldWidget.needle != widget.needle) {
      if (oldWidget.rawMode != widget.rawMode) {
        _appCategory = 'all';
        _fileFilter = 'all';
        _globalFilter = null;
        _moreMenuOpen = false;
        _hasNavigatedResults = false;
      }
      _syncBareAnimations();
      if (_actionsFor != null) _closeActions();
    }
    if (oldWidget.entries.length != widget.entries.length) {
      _selectedIdx = widget.entries.isEmpty
          ? 0
          : _selectedIdx.clamp(0, widget.entries.length - 1);
    }
  }

  @override
  void dispose() {
    _initialBudTimer?.cancel();
    shellSpotlightPrefs.removeListener(_onPrefsOrCategoriesChanged);
    shellSpotlightAppCategories.removeListener(_onPrefsOrCategoriesChanged);
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    widget.searchController.removeListener(_onQueryTextChanged);
    _buttons.dispose();
    _absorbCtrl.dispose();
    _springs.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool _onHardwareKey(KeyEvent event) {
    final mod =
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed;
    if (mod != _holdingModifier && mounted) {
      setState(() => _holdingModifier = mod);
    }
    return false;
  }

  void _onQueryTextChanged() {
    _lastKeyAt = DateTime.now();
    _instantSelection = false;
    _hasNavigatedResults = false;
    _moreMenuOpen = false;
    _globalFilter = null;
    if (!_walkingHistory) _historyCursor = null;
    if (_actionsFor != null) _closeActions();
    _selectedIdx = 0;
    if (_scroll.hasClients && _scroll.offset != 0) {
      _scroll.jumpTo(0);
    }
    _syncBareAnimations();
    if (mounted) setState(() {});
  }

  void _syncBareAnimations() {
    final bare = _isBare;
    if (bare == _wasBare) return;
    _wasBare = bare;
    _initialBudTimer?.cancel();
    if (bare) {
      _hoveredScope = null;
      _absorbCtrl.value = 0.0;
      if (KitMotion.now.reduced) {
        _buttons.value = 1.0;
      } else {
        _buttons.forward(from: 0.0);
      }
      _yieldSpring
        ..tune(_giveWayTuning)
        ..target = 1.0;
      _springs.kick(reduceMotion: KitMotion.now.reduced);
    } else {
      _hoveredScope = null;
      final hadButtons = _buttons.value > 0.15;
      // Immediately release the 4 circular Stagecraft glass plates so they
      // never overlap the expanding capsule, and dissolve only their 4 icons
      // softly in place inside the unified capsule (exact macOS 26 behavior).
      _buttons.value = 0.0;
      if (hadButtons && !KitMotion.now.reduced) {
        _absorbCtrl.reverse(from: 1.0);
      } else {
        _absorbCtrl.value = 0.0;
      }
      _yieldSpring
        ..tune(_absorbTuning)
        ..target = 0.0;
      _springs.kick(reduceMotion: KitMotion.now.reduced);
    }
  }

  void _openActions(OmniLauncherEntry entry, {required bool zh}) {
    final list = buildOmniItemActions(entry, zh: zh);
    if (list.isEmpty) return;
    KitHaptics.tick();
    setState(() {
      _actionsFor = entry;
      _actionsList = list;
      _actionIdx = 0;
      _armedActionId = null;
    });
  }

  void _closeActions() {
    setState(() {
      _actionsFor = null;
      _actionsList = const <OmniItemAction>[];
      _actionIdx = 0;
      _armedActionId = null;
    });
  }

  void _executeAction(OmniLauncherEntry entry, OmniItemAction action) {
    if (action.destructive && _armedActionId != action.id) {
      KitHaptics.tick();
      setState(() => _armedActionId = action.id);
      return;
    }
    _armedActionId = null;
    if (widget.searchController.text.trim().isNotEmpty) {
      shellSpotlightHistory.record(widget.searchController.text);
    }
    unawaited(widget.onRunItemAction(entry, action));
  }

  void _submitSelected(List<OmniLauncherEntry> ordered) {
    if (_actionsFor != null && _actionsList.isNotEmpty) {
      final act = _actionsList[_actionIdx.clamp(0, _actionsList.length - 1)];
      _executeAction(_actionsFor!, act);
      return;
    }
    if (ordered.isEmpty) return;
    final item = ordered[_selectedIdx.clamp(0, ordered.length - 1)];
    if (widget.searchController.text.trim().isNotEmpty) {
      shellSpotlightHistory.record(widget.searchController.text);
    }
    widget.onActivateEntry(item);
  }

  bool _recallHistory(int delta) {
    final next = shellSpotlightHistory.step(_historyCursor, delta);
    if (next == null && _historyCursor == null) return false;
    final text = next == null ? '' : shellSpotlightHistory.entries[next];
    _walkingHistory = true;
    widget.searchController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _walkingHistory = false;
    _historyCursor = next;
    return true;
  }

  void _scrollToSelected(int idx) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _rowKeys[idx]?.currentContext;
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

  void _handleRowPress(
    int idx,
    OmniLauncherEntry entry, {
    required bool touch,
  }) {
    final now = DateTime.now();
    final isDouble =
        _lastPressedId == entry.id &&
        now.difference(_lastPressedAt) < const Duration(milliseconds: 500);
    _lastPressedId = entry.id;
    _lastPressedAt = now;
    setState(() => _selectedIdx = idx);
    if (touch || isDouble) {
      if (widget.searchController.text.trim().isNotEmpty) {
        shellSpotlightHistory.record(widget.searchController.text);
      }
      widget.onActivateEntry(entry);
    }
  }

  KeyEventResult _handleKey(
    KeyEvent event, {
    required List<OmniLauncherEntry> ordered,
    required List<OmniSpotlightSection> sections,
    required String ghost,
    required bool zh,
  }) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    _lastKeyAt = DateTime.now();
    _instantSelection = event is KeyRepeatEvent;
    // Never steal Enter, Escape, Arrows, or Space while an IME composition
    // (such as Chinese Pinyin candidate selection) is active.
    final composing = widget.searchController.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final meta = HardwareKeyboard.instance.isMetaPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;

    if (key == LogicalKeyboardKey.escape) {
      if (_moreMenuOpen) {
        setState(() => _moreMenuOpen = false);
        return KeyEventResult.handled;
      }
      if (_actionsFor != null) {
        _closeActions();
        return KeyEventResult.handled;
      }
      if (_previewOpen) {
        setState(() => _previewOpen = false);
        return KeyEventResult.handled;
      }
      if (widget.searchController.text.isNotEmpty) {
        widget.searchController.clear();
        return KeyEventResult.handled;
      }
      if (widget.rawMode != OmniLauncherMode.all) {
        widget.onSelectMode(OmniLauncherMode.all);
        return KeyEventResult.handled;
      }
      widget.onClose();
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.backspace &&
        widget.searchController.text.isEmpty &&
        widget.rawMode != OmniLauncherMode.all) {
      widget.onSelectMode(OmniLauncherMode.all);
      return KeyEventResult.handled;
    }

    final isAppGrid =
        widget.rawMode == OmniLauncherMode.apps &&
        shellSpotlightPrefs.appViewMode == 'grid' &&
        _actionsFor == null &&
        ordered.isNotEmpty;
    final isFileGrid =
        widget.rawMode == OmniLauncherMode.files &&
        shellSpotlightPrefs.fileViewMode == 'grid' &&
        _actionsFor == null &&
        ordered.isNotEmpty;
    final gridCols = isAppGrid
        ? shellSpotlightPrefs.appGridColumns
        : (isFileGrid ? shellSpotlightPrefs.fileGridColumns : 0);

    // Accept inline ghost completion with Right Arrow when actively typing at
    // the end of text (before navigating results); once browsing results in
    // Grid mode (or with empty query), Right Arrow steps to the next tile.
    if (key == LogicalKeyboardKey.arrowRight &&
        ghost.isNotEmpty &&
        !_previewOpen &&
        (gridCols == 0 || !_hasNavigatedResults)) {
      final val = widget.searchController.value;
      if (val.selection.isCollapsed &&
          val.selection.extentOffset == val.text.length) {
        final completed = val.text + ghost;
        widget.searchController.value = TextEditingValue(
          text: completed,
          selection: TextSelection.collapsed(offset: completed.length),
        );
        return KeyEventResult.handled;
      }
    }

    // Actions drawer navigation when open.
    if (_actionsFor != null) {
      if (key == LogicalKeyboardKey.arrowDown) {
        setState(() {
          _actionIdx = (_actionIdx + 1).clamp(0, _actionsList.length - 1);
          _armedActionId = null;
        });
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowUp) {
        setState(() {
          _actionIdx = (_actionIdx - 1).clamp(0, _actionsList.length - 1);
          _armedActionId = null;
        });
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter) {
        _submitSelected(ordered);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.tab ||
          (ctrl && key == LogicalKeyboardKey.keyK)) {
        _closeActions();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    // Cmd/Ctrl + 1..4 toggles the circular scopes (Apps, Files, Actions,
    // Clipboard), preserving any typed query so users can seamlessly narrow a
    // live search into Apps/Files/Actions/Clipboard and back.
    if (ctrl || meta) {
      final digitIdx = switch (key) {
        LogicalKeyboardKey.digit1 => 0,
        LogicalKeyboardKey.digit2 => 1,
        LogicalKeyboardKey.digit3 => 2,
        LogicalKeyboardKey.digit4 => 3,
        _ => -1,
      };
      if (digitIdx >= 0) {
        final scopes = shellSpotlightPrefs.enabledScopes;
        final digitScope = digitIdx < scopes.length
            ? scopes[digitIdx]
            : _kSpotlightScopes[digitIdx];
        if (_actionsFor != null) _closeActions();
        if (_moreMenuOpen) setState(() => _moreMenuOpen = false);
        KitHaptics.tick();
        widget.onSelectMode(
          widget.rawMode == digitScope ? OmniLauncherMode.all : digitScope,
        );
        return KeyEventResult.handled;
      }
    }

    // Open contextual Actions drawer (`Ctrl+K` or `Tab` when results are listed).
    if ((ctrl && key == LogicalKeyboardKey.keyK) ||
        (key == LogicalKeyboardKey.tab && !_isBare && ordered.isNotEmpty)) {
      if (ordered.isNotEmpty) {
        if (_moreMenuOpen) setState(() => _moreMenuOpen = false);
        _openActions(ordered[_selectedIdx.clamp(0, ordered.length - 1)], zh: zh);
        return KeyEventResult.handled;
      }
    }

    // Cycle enabled scopes with Tab while bare.
    if (key == LogicalKeyboardKey.tab && _isBare) {
      final scopes = shellSpotlightPrefs.enabledScopes;
      final idx = scopes.indexOf(widget.rawMode);
      final next = idx < 0
          ? (shift ? scopes.last : scopes.first)
          : scopes[(idx + (shift ? -1 : 1) + scopes.length) % scopes.length];
      widget.onSelectMode(next);
      return KeyEventResult.handled;
    }

    // Toggle Quick Look split preview:
    // - `Cmd/Ctrl+Y` or `Cmd/Ctrl/Shift+Space` always toggles.
    // - Plain `Space` toggles immediately when the query is empty (browsing
    //   Ctrl+1..4), after navigating results with arrows, or when Quick Look is
    //   already open (while still allowing normal spaces mid-typing).
    final plainSpaceQuickLook =
        shellSpotlightPrefs.spaceQuickLook &&
        key == LogicalKeyboardKey.space &&
        (ctrl ||
            meta ||
            shift ||
            widget.searchController.text.isEmpty ||
            _hasNavigatedResults ||
            _previewOpen);
    if (((meta || ctrl) && key == LogicalKeyboardKey.keyY) ||
        plainSpaceQuickLook) {
      if (ordered.isNotEmpty || _previewOpen) {
        KitHaptics.tick();
        setState(() {
          _moreMenuOpen = false;
          _previewOpen = !_previewOpen;
        });
        return KeyEventResult.handled;
      }
    }

    // Cmd + C (when no text is selected in query) copies the selected result.
    if (meta &&
        key == LogicalKeyboardKey.keyC &&
        widget.searchController.selection.isCollapsed &&
        ordered.isNotEmpty) {
      widget.onCopyEntry(ordered[_selectedIdx.clamp(0, ordered.length - 1)]);
      KitHaptics.tick();
      return KeyEventResult.handled;
    }

    // Cmd/Alt + Enter -> Reveal in Files directly.
    if ((meta || alt) &&
        (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter) &&
        ordered.isNotEmpty) {
      final item = ordered[_selectedIdx.clamp(0, ordered.length - 1)];
      final actions = buildOmniItemActions(item, zh: zh);
      for (final act in actions) {
        if (act.id == 'reveal') {
          _executeAction(item, act);
          return KeyEventResult.handled;
        }
      }
    }

    // Cmd/Ctrl + Up/Down -> Jump across Spotlight sections.
    if ((meta || ctrl) &&
        (key == LogicalKeyboardKey.arrowDown ||
            key == LogicalKeyboardKey.arrowUp) &&
        sections.length > 1) {
      final next = jumpSpotlightSection(
        sections,
        _selectedIdx,
        key == LogicalKeyboardKey.arrowDown ? 1 : -1,
      );
      setState(() {
        _hasNavigatedResults = true;
        _selectedIdx = next;
      });
      _scrollToSelected(next);
      return KeyEventResult.handled;
    }

    if (gridCols > 0 &&
        (key == LogicalKeyboardKey.arrowLeft ||
            key == LogicalKeyboardKey.arrowRight) &&
        ordered.isNotEmpty) {
      final val = widget.searchController.value;
      final atEnd =
          val.selection.isCollapsed &&
          val.selection.extentOffset == val.text.length;
      final canMoveRight =
          key == LogicalKeyboardKey.arrowRight &&
          (val.text.isEmpty || atEnd || _hasNavigatedResults);
      final canMoveLeft =
          key == LogicalKeyboardKey.arrowLeft &&
          (val.text.isEmpty || _selectedIdx > 0);
      if (canMoveRight || canMoveLeft) {
        final int next;
        if (!_hasNavigatedResults && val.text.isEmpty) {
          next = 0;
        } else {
          final delta = key == LogicalKeyboardKey.arrowRight ? 1 : -1;
          next = (_selectedIdx + delta).clamp(0, ordered.length - 1);
        }
        setState(() {
          _hasNavigatedResults = true;
          _selectedIdx = next;
        });
        _scrollToSelected(next);
        return KeyEventResult.handled;
      }
    }

    if (key == LogicalKeyboardKey.arrowUp) {
      if (_isBare || (_historyCursor != null && _selectedIdx == 0)) {
        if (_recallHistory(-1)) return KeyEventResult.handled;
      }
      if (ordered.isNotEmpty) {
        final step = gridCols > 0 ? gridCols : 1;
        final next = !_hasNavigatedResults && widget.searchController.text.isEmpty
            ? 0
            : (_selectedIdx - step).clamp(0, ordered.length - 1);
        setState(() {
          _hasNavigatedResults = true;
          _selectedIdx = next;
        });
        _scrollToSelected(next);
      }
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowDown) {
      if (_historyCursor != null && ordered.isEmpty) {
        if (_recallHistory(1)) return KeyEventResult.handled;
      }
      if (ordered.isNotEmpty) {
        final step = gridCols > 0 ? gridCols : 1;
        final next = !_hasNavigatedResults && widget.searchController.text.isEmpty
            ? 0
            : (_selectedIdx + step).clamp(0, ordered.length - 1);
        setState(() {
          _hasNavigatedResults = true;
          _selectedIdx = next;
        });
        _scrollToSelected(next);
      }
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _submitSelected(ordered);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void _onBodyHeightMeasured(String signature, double height) {
    if (!mounted || signature != _measuredSignature) return;
    final clamped = height.clamp(0.0, OmniSpotlightView._maxBodyHeight);
    if (_measuredBodyH != null && (clamped - _measuredBodyH!).abs() <= 1.0) {
      return;
    }
    _measuredBodyH = clamped;
    if (_hasUserBodyHeight) return;
    if ((_heightSpring.target - clamped).abs() > 1.0) {
      _heightSpring.target = clamped;
      _springs.kick(reduceMotion: KitMotion.now.reduced);
    }
  }

  void _onGridHover(int idx, Offset pos) {
    // 400ms typing guard: ignore incidental touchpad pointer jitter right after
    // keyboard input so selection never jumps away while typing.
    if (DateTime.now().difference(_lastKeyAt).inMilliseconds < 400) return;
    if (_lastHoverPos != null && (pos - _lastHoverPos!).distanceSquared < 1.5) {
      return;
    }
    _lastHoverPos = pos;
    _instantSelection = false;
    if (_selectedIdx != idx || !_hasNavigatedResults) {
      setState(() {
        _selectedIdx = idx;
        _hasNavigatedResults = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pace = KitMotion.pace(context);
    _buttons.duration = pace.duration(_revealDuration);
    _absorbCtrl.duration = pace.duration(_absorbDuration);
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final layerAnim =
        context.dependOnInheritedWidgetOfExactType<KitLayer>()?.animation ??
        kAlwaysCompleteAnimation;

    final prefs = shellSpotlightPrefs;
    final activeScopes = prefs.showScopeButtons
        ? prefs.enabledScopes
        : const <OmniLauncherMode>[];
    final appGridCols = prefs.appGridColumns;
    final vm = _resolveSpotlightLayout(
      entries: widget.entries,
      rawMode: widget.rawMode,
      activeMode: widget.activeMode,
      needle: widget.needle,
      rawQuery: widget.searchController.text,
      isBare: _isBare,
      selectedIdx: _selectedIdx,
      hasNavigatedResults: _hasNavigatedResults,
      previewOpen: _previewOpen,
      holdingModifier: _holdingModifier,
      inActionsMenu: _actionsFor != null,
      actionsCount: _actionsList.length,
      armedActionId: _armedActionId,
      appCategory: _appCategory,
      fileFilter: _fileFilter,
      globalFilter: _globalFilter,
      prefs: prefs,
      zh: zh,
    );

    if (vm.selectedEntry?.id != _lastReportedId) {
      _lastReportedId = vm.selectedEntry?.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onSelectedEntryChanged(vm.selectedEntry);
      });
    }

    final geoScope = DeclarativePanelGeometryScope.maybeOf(context);
    _hasUserBodyHeight = geoScope?.userBodyHeight != null;
    final glass = computeSpotlightGlassPalette(
      theme: theme,
      dark: dark,
      wallpaperDark: widget.wallpaperDark,
      listed: vm.listed,
      glassTone: prefs.glassTone,
    );
    if (vm.bodySignature != _measuredSignature) {
      _measuredSignature = vm.bodySignature;
      _measuredBodyH = null;
    }
    final clamp = _clampSpotlightViewport(
      MediaQuery.sizeOf(context),
      geo: geoScope,
    );
    final rawTargetBodyH = vm.listed
        ? (geoScope?.userBodyHeight ?? _measuredBodyH ?? vm.estimatedBodyH)
        : 0.0;
    final targetBodyH = rawTargetBodyH
        .clamp(0.0, clamp.effectiveMaxBodyH)
        .toDouble();
    final desiredWidth = geoScope?.userWidth ?? vm.targetWidth;
    final clampedTargetWidth = desiredWidth
        .clamp(
          geoScope?.config.minWidth ?? 480.0,
          clamp.maxSafeWidth,
        )
        .toDouble();
    _syncSpotlightShellSprings(
      springs: _springs,
      widthSpring: _widthSpring,
      heightSpring: _heightSpring,
      targetWidth: clampedTargetWidth,
      targetBodyH: targetBodyH,
      reducedMotion: KitMotion.reduced(context),
    );

    final footerMeta = resolveSpotlightFooterMeta(
      actionsFor: _actionsFor,
      actionsList: _actionsList,
      actionIdx: _actionIdx,
      selectedEntry: vm.selectedEntry,
      armedActionId: _armedActionId,
      zh: zh,
    );

    _rowKeys.removeWhere((k, _) => k >= vm.ordered.length);
    final rawMainPane = buildSpotlightMainPane(
      controller: _scroll,
      services: widget.services,
      showAppGrid: vm.showAppGrid,
      showFileGrid: vm.showFileGrid,
      hasQuery: vm.hasQuery,
      showSuggestedDivider: vm.showSuggestedDivider,
      appGridColumns: appGridCols,
      fileGridColumns: prefs.fileGridColumns,
      fileGrouping: prefs.fileGrouping,
      fileLiveThumbnails: prefs.fileLiveThumbnails,
      fileTypeBadges: prefs.fileTypeBadges,
      actionsFor: _actionsFor,
      actionsList: _actionsList,
      actionIdx: _actionIdx,
      onPickAction: (i) {
        if (_actionIdx != i) {
          setState(() {
            _actionIdx = i;
            _armedActionId = null;
          });
        }
      },
      onExecuteAction: _executeAction,
      ordered: vm.ordered,
      sections: vm.sections,
      safeIdx: vm.safeIdx,
      focusVisual: vm.focusVisual,
      searchingAsync: widget.searchingAsync,
      zh: zh,
      rowKeyFor: (idx) => _rowKeys.putIfAbsent(idx, GlobalKey.new),
      onSelectIndex: (idx) => setState(() {
        _selectedIdx = idx;
        _hasNavigatedResults = true;
      }),
      onActivateEntry: widget.onActivateEntry,
      onHover: _onGridHover,
      onPress: (idx, item, {required touch}) =>
          _handleRowPress(idx, item, touch: touch),
      onQuickCopy: (item) {
        widget.onCopyEntry(item);
        widget.onClose();
      },
      onStartClipboardDrag: widget.onStartClipboardDrag,
      instantSelection: _instantSelection,
    );
    final mainPane =
        widget.rawMode == OmniLauncherMode.clipboard && _actionsFor == null
        ? OmniSpotlightClipboardPane(
            count: vm.ordered.length,
            zh: zh,
            accent: accent,
            child: rawMainPane,
          )
        : rawMainPane;

    final placeholderMode = _isBare && _hoveredScope != null
        ? _hoveredScope!
        : widget.activeMode;

    final headerAndMenu = buildSpotlightHeaderAndMenu(
      fieldHeight: OmniSpotlightView.fieldHeight,
      theme: theme,
      accent: accent,
      dark: dark,
      zh: zh,
      services: widget.services,
      activeMode: widget.activeMode,
      rawMode: widget.rawMode,
      placeholderMode: placeholderMode,
      searchController: widget.searchController,
      searchFocus: widget.searchFocus,
      ghost: vm.ghost,
      ghostActionHint: vm.ghostActionHint,
      hasQuery: vm.hasQuery,
      listed: vm.listed,
      hasEntries: vm.ordered.isNotEmpty,
      selectedEntry: vm.selectedEntry,
      inActionsMenu: _actionsFor != null,
      moreMenuOpen: _moreMenuOpen,
      prefs: prefs,
      previewOpen: _previewOpen,
      geoScope: geoScope,
      onSelectMode: widget.onSelectMode,
      onKey: (_, e) => _handleKey(
        e,
        ordered: vm.ordered,
        sections: vm.sections,
        ghost: vm.ghost,
        zh: zh,
      ),
      onSubmit: () => _submitSelected(vm.ordered),
      onToggleMoreMenu: () => setState(() => _moreMenuOpen = !_moreMenuOpen),
      onCloseMoreMenu: () => setState(() => _moreMenuOpen = false),
      onTogglePreview: () => setState(() {
        _moreMenuOpen = false;
        _previewOpen = !_previewOpen;
      }),
      onOpenActions: () {
        setState(() => _moreMenuOpen = false);
        if (vm.ordered.isNotEmpty) _openActions(vm.ordered[vm.safeIdx], zh: zh);
      },
      onOpenSettings: widget.onOpenSettings == null
          ? null
          : () {
              setState(() => _moreMenuOpen = false);
              widget.onOpenSettings!();
            },
    );
    final headerBar = headerAndMenu.headerBar;
    final moreMenuOverlay = headerAndMenu.moreMenuOverlay;

    // Freeze inner content at its target width inside a RepaintBoundary so
    // width/height morphing never reflows 30+ icons per frame.
    final cachedExpandedBody = _buildSpotlightCachedExpandedBody(
      listed: vm.listed,
      onHeightChanged: (h) => _onBodyHeightMeasured(vm.bodySignature, h),
      zh: zh,
      theme: theme,
      scrollController: _scroll,
      vm: vm,
      maxListHeight: OmniSpotlightView.maxListHeight,
      fixedCanvasHeight: geoScope?.userBodyHeight != null,
      splitRatio: geoScope?.splitRatio ?? 0.52,
      onSplitRatioChanged: geoScope?.controller.setSplitRatio,
      onStepQuickLook: (delta) {
        if (vm.ordered.isEmpty) return;
        final next = (_selectedIdx + delta).clamp(0, vm.ordered.length - 1);
        setState(() {
          _hasNavigatedResults = true;
          _selectedIdx = next;
        });
        _scrollToSelected(next);
      },
      onCloseQuickLook: () => setState(() => _previewOpen = false),
      appCategory: _appCategory,
      onSelectAppCategory: (id) => setState(() {
        _appCategory = id;
        _selectedIdx = 0;
      }),
      onSelectFileFilter: (id) => setState(() {
        _fileFilter = id;
        _selectedIdx = 0;
      }),
      onSelectGlobalFilter: (m) => setState(() {
        _globalFilter = m;
        _selectedIdx = 0;
      }),
      mainPane: mainPane,
      services: widget.services,
      filePreview: widget.filePreview,
      onActivateEntry: widget.onActivateEntry,
      onCopyEntry: widget.onCopyEntry,
      onToggleDockPin: widget.onToggleDockPin,
      inActionsMenu: _actionsFor != null,
      holdingModifier: _holdingModifier,
      armedActionLabel: footerMeta.armedLabel,
      primaryLabel: footerMeta.primaryLabel,
      canReveal: footerMeta.canReveal,
    );

    return _OmniSpotlightStage(
      springs: _springs,
      widthSpring: _widthSpring,
      heightSpring: _heightSpring,
      yieldSpring: _yieldSpring,
      buttons: _buttons,
      budding: _budding,
      glyphs: _glyphs,
      activeScopes: activeScopes,
      absorbCtrl: _absorbCtrl,
      layerAnim: layerAnim,
      listed: vm.listed,
      autoTargetWidth: vm.targetWidth,
      autoTargetBodyH: vm.listed
          ? (_measuredBodyH ?? vm.estimatedBodyH)
          : 0.0,
      dark: dark,
      cardFill: glass.cardFill,
      cardFloor: glass.cardFloor,
      buttonFill: glass.buttonFill,
      bareFloor: glass.bareFloor,
      bareIconColor: glass.bareIconColor,
      fallbackIconColor: theme.colors.textSecondary,
      zh: zh,
      headerBar: headerBar,
      cachedExpandedBody: cachedExpandedBody,
      moreMenuOverlay: moreMenuOverlay,
      onDismissMoreMenu: () {
        if (_moreMenuOpen) setState(() => _moreMenuOpen = false);
      },
      onClose: widget.onClose,
      onHoverScope: (next) {
        if (_hoveredScope != next) setState(() => _hoveredScope = next);
      },
      onSelectScope: widget.onSelectMode,
      geoScope: geoScope,
    );
  }
}

Widget _buildSpotlightCachedExpandedBody({
  required bool listed,
  required ValueChanged<double> onHeightChanged,
  required bool zh,
  required ShellThemeData theme,
  required ScrollController scrollController,
  required _SpotlightResolvedLayout vm,
  required double maxListHeight,
  required bool fixedCanvasHeight,
  required double splitRatio,
  required ValueChanged<double>? onSplitRatioChanged,
  required ValueChanged<int> onStepQuickLook,
  required VoidCallback onCloseQuickLook,
  required String appCategory,
  required ValueChanged<String> onSelectAppCategory,
  required ValueChanged<String> onSelectFileFilter,
  required ValueChanged<OmniLauncherMode?> onSelectGlobalFilter,
  required Widget mainPane,
  required ShellServices services,
  required OmniFilePreviewData? filePreview,
  required ValueChanged<OmniLauncherEntry> onActivateEntry,
  required ValueChanged<OmniLauncherEntry> onCopyEntry,
  required Future<void> Function(OmniLauncherEntry entry) onToggleDockPin,
  required bool inActionsMenu,
  required bool holdingModifier,
  required String? armedActionLabel,
  required String primaryLabel,
  required bool canReveal,
}) {
  if (!listed) return const SizedBox.shrink();
  return RepaintBoundary(
    child: OmniSpotlightMeasuredHeight(
      onHeightChanged: onHeightChanged,
      child: OmniSpotlightExpandedPanel(
        zh: zh,
        theme: theme,
        scrollController: scrollController,
        maxListHeight: maxListHeight,
        showTopHairline: vm.showTopHairline,
        fixedCanvasHeight: fixedCanvasHeight,
        showPreview: vm.showPreview,
        showGridQuickLook: vm.showGridQuickLook,
        splitRatio: splitRatio,
        onSplitRatioChanged: onSplitRatioChanged,
        selectedIndex: vm.safeIdx,
        totalCount: vm.ordered.length,
        onStepQuickLook: onStepQuickLook,
        onCloseQuickLook: onCloseQuickLook,
        showAppCategories: vm.showAppCategories,
        appCategory: appCategory,
        availableAppCategories: vm.availableAppCategories,
        onSelectAppCategory: onSelectAppCategory,
        showFileFilters: vm.showFileFilters,
        fileFilter: vm.activeFileFilter,
        availableFileFilters: vm.availableFileFilters,
        onSelectFileFilter: onSelectFileFilter,
        showGlobalFilters: vm.showGlobalFilters,
        globalFilter: vm.activeGlobalFilter,
        availableGlobalModes: vm.availableGlobalModes,
        onSelectGlobalFilter: onSelectGlobalFilter,
        paneModeKey: vm.paneModeKey,
        mainPane: mainPane,
        services: services,
        selectedEntry: vm.selectedEntry,
        filePreview: filePreview,
        onActivateEntry: onActivateEntry,
        onCopyEntry: onCopyEntry,
        onToggleDockPin: onToggleDockPin,
        showFooter: vm.showFooter,
        inActionsMenu: inActionsMenu,
        holdingModifier: holdingModifier,
        armedActionLabel: armedActionLabel,
        primaryLabel: primaryLabel,
        canReveal: canReveal,
        hasResults: vm.ordered.isNotEmpty,
      ),
    ),
  );
}

class _OmniSpotlightStage extends StatelessWidget {
  const _OmniSpotlightStage({
    required this.springs,
    required this.widthSpring,
    required this.heightSpring,
    required this.yieldSpring,
    required this.buttons,
    required this.budding,
    required this.glyphs,
    required this.activeScopes,
    required this.absorbCtrl,
    required this.layerAnim,
    required this.listed,
    required this.autoTargetWidth,
    required this.autoTargetBodyH,
    required this.dark,
    required this.cardFill,
    required this.cardFloor,
    required this.buttonFill,
    required this.bareFloor,
    required this.bareIconColor,
    required this.fallbackIconColor,
    required this.zh,
    required this.headerBar,
    required this.cachedExpandedBody,
    required this.moreMenuOverlay,
    required this.onDismissMoreMenu,
    required this.onClose,
    required this.onHoverScope,
    required this.onSelectScope,
    this.geoScope,
  });

  final KitSprings springs;
  final KitSpring widthSpring;
  final KitSpring heightSpring;
  final KitSpring yieldSpring;
  final AnimationController buttons;
  final List<Animation<double>> budding;
  final List<Animation<double>> glyphs;
  final List<OmniLauncherMode> activeScopes;
  final AnimationController absorbCtrl;
  final Animation<double> layerAnim;
  final bool listed;
  final double autoTargetWidth;
  final double autoTargetBodyH;
  final bool dark;
  final Color cardFill;
  final double cardFloor;
  final Color buttonFill;
  final double bareFloor;
  final Color? bareIconColor;
  final Color fallbackIconColor;
  final bool zh;
  final Widget headerBar;
  final Widget cachedExpandedBody;
  final Widget? moreMenuOverlay;
  final VoidCallback onDismissMoreMenu;
  final VoidCallback onClose;
  final ValueChanged<OmniLauncherMode?> onHoverScope;
  final ValueChanged<OmniLauncherMode> onSelectScope;
  final DeclarativePanelGeometryScope? geoScope;

  @override
  Widget build(BuildContext context) {
    final buttonsWidth =
        activeScopes.length *
        (OmniSpotlightView.buttonSize + OmniSpotlightView.buttonGap);
    final geoCtrl = geoScope?.controller;
    final Listenable stageListenable = geoCtrl != null
        ? Listenable.merge(<Listenable>[springs, geoCtrl.layoutListenable])
        : springs;

    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: Alignment.topCenter,
        widthFactor: 1.0,
        heightFactor: 1.0,
        child: AnimatedBuilder(
          animation: stageListenable,
          builder: (context, _) {
            final liveGeo =
                geoCtrl?.current ?? DeclarativePanelGeometry.initial;
            final isResizing = geoCtrl?.isResizing ?? false;
            final clamp = _clampSpotlightViewport(
              MediaQuery.sizeOf(context),
              parentMaxWidth: constraints.maxWidth,
              geo: geoScope,
            );
            final availBodyH = geoScope != null
                ? math.max(
                    geoScope!.config.minHeight,
                    geoScope!.availHeight -
                        OmniSpotlightView.fieldHeight -
                        16.0,
                  )
                : clamp.effectiveMaxBodyH;
            final minCfgW =
                geoScope?.config.minWidth ?? OmniSpotlightView.baseWidth;
            final effectiveTargetW =
                (liveGeo.width ?? autoTargetWidth)
                    .clamp(math.min(minCfgW, clamp.maxSafeWidth), clamp.maxSafeWidth)
                    .toDouble();
            final effectiveTargetBodyH = listed
                ? (liveGeo.height ?? autoTargetBodyH)
                    .clamp(0.0, availBodyH)
                    .toDouble()
                : 0.0;

            final double currentWidth;
            final double currentBodyH;
            if (isResizing) {
              // 1:1 zero-lag cursor tracking during active edge/corner resize;
              // keep springs settled at the live size so releasing never bounces.
              currentWidth = effectiveTargetW;
              currentBodyH = effectiveTargetBodyH;
              widthSpring
                ..target = currentWidth
                ..settle();
              heightSpring
                ..target = currentBodyH
                ..settle();
            } else {
              // If user reset geometry or changed size outside build(), sync
              // springs smoothly toward the resolved target.
              if ((widthSpring.target - effectiveTargetW).abs() > 0.5 ||
                  (heightSpring.target - effectiveTargetBodyH).abs() > 0.5) {
                _syncSpotlightShellSprings(
                  springs: springs,
                  widthSpring: widthSpring,
                  heightSpring: heightSpring,
                  targetWidth: effectiveTargetW,
                  targetBodyH: effectiveTargetBodyH,
                  reducedMotion: KitMotion.reduced(context),
                );
              }
              final minSafeWidth = math.min(
                math.min(effectiveTargetW, minCfgW),
                clamp.maxSafeWidth,
              );
              currentWidth = widthSpring.value.clamp(
                minSafeWidth,
                clamp.maxSafeWidth,
              );
              currentBodyH = heightSpring.value.clamp(0.0, availBodyH);
            }

            geoCtrl?.reportLiveCardSize(
              width: currentWidth,
              totalHeight: OmniSpotlightView.fieldHeight + currentBodyH,
            );

            final safeBodyWidth = math.min(
              effectiveTargetW,
              clamp.maxSafeWidth,
            );
            final yieldVal = math.max(0.0, yieldSpring.value);
            final room = currentWidth >= 2 * buttonsWidth ? buttonsWidth : 0.0;
            final rightInset = room * yieldVal;
            final capsuleW = math.max(120.0, currentWidth - rightInset);

            final useDirectSizedBody =
                isResizing || liveGeo.height != null || liveGeo.width != null;
            Widget bodySlot = const SizedBox.shrink();
            if (currentBodyH > 0.5) {
              if (!listed) {
                bodySlot = SizedBox(height: currentBodyH);
              } else if (useDirectSizedBody) {
                // During active resize or user-sized mode, give the expanded
                // panel tight exact (width, height) constraints so list/grid/
                // Quick Look & footer reflow cleanly pixel-for-pixel with zero
                // OverflowBox clipping and zero 82px collapse jump.
                bodySlot = ClipRect(
                  child: SizedBox(
                    height: currentBodyH,
                    child: cachedExpandedBody,
                  ),
                );
              } else {
                final double bodyReveal = effectiveTargetBodyH <= 1.0
                    ? 1.0
                    : ((currentBodyH / effectiveTargetBodyH) - 0.14)
                              .clamp(0.0, 0.86) /
                          0.86;
                Widget content = cachedExpandedBody;
                if (bodyReveal < 0.995) {
                  content = FadeTransition(
                    opacity: AlwaysStoppedAnimation<double>(bodyReveal),
                    child: content,
                  );
                }
                bodySlot = ClipRect(
                  child: SizedBox(
                    height: currentBodyH,
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      minWidth: safeBodyWidth,
                      maxWidth: safeBodyWidth,
                      minHeight: 0.0,
                      maxHeight: availBodyH,
                      child: content,
                    ),
                  ),
                );
              }
            }

            final Widget glassCard = GlassCard(
              radius: OmniSpotlightView.fieldHeight / 2,
              preserveRadius: true,
              elevation: 1.25,
              fill: cardFill,
              minOpacity: cardFloor,
              fade: layerAnim,
              grouped: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[headerBar, bodySlot],
              ),
            );
            final Widget cardShell =
                geoScope?.resizable == true && geoCtrl != null && listed
                ? DeclarativePanelResizeOverlay(
                    controller: geoCtrl,
                    enabled: true,
                    headerHeight: OmniSpotlightView.fieldHeight,
                    currentWidth: currentWidth,
                    currentBodyHeight: math.max(
                      currentBodyH,
                      geoScope!.config.minHeight,
                    ),
                    minWidth: geoScope!.config.minWidth,
                    maxWidth: clamp.maxSafeWidth,
                    minBodyHeight: geoScope!.config.minHeight,
                    maxBodyHeight: availBodyH,
                    dark: dark,
                    child: glassCard,
                  )
                : glassCard;

            return ShellDragYieldScope(
              surfaceId: 'omni_launcher',
              onDropDismiss: onClose,
              child: SizedBox(
                width: currentWidth,
                child: BackdropGroup(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                        if (room > 0)
                          Positioned(
                            left: 0,
                            top: 0,
                            width: currentWidth,
                            height: OmniSpotlightView.fieldHeight,
                            child: IgnorePointer(
                              child: AnimatedBuilder(
                                animation: buttons,
                                builder: (context, _) {
                                  if (buttons.value <= 0.02 ||
                                      buttons.value >= 0.96) {
                                    return const SizedBox.shrink();
                                  }
                                  return CustomPaint(
                                    painter: OmniSpotlightLiquidNeckPainter(
                                      capsuleRight: capsuleW,
                                      centerY:
                                          OmniSpotlightView.fieldHeight / 2,
                                      capsuleRadius:
                                          OmniSpotlightView.fieldHeight / 2,
                                      buttonSize: OmniSpotlightView.buttonSize,
                                      buttonGap: OmniSpotlightView.buttonGap,
                                      budValues: <double>[
                                        for (
                                          var i = 0;
                                          i < activeScopes.length;
                                          i++
                                        )
                                          budding[i].value,
                                      ],
                                      tint: buttonFill,
                                      rimColor: const Color(0xFFFFFFFF),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        Padding(
                          padding: EdgeInsets.only(right: rightInset),
                          child: Listener(
                            behavior: HitTestBehavior.opaque,
                            onPointerDown: moreMenuOverlay != null
                                ? (_) => onDismissMoreMenu()
                                : null,
                            child: cardShell,
                          ),
                        ),
                  if (room > 0)
                    Positioned(
                      top:
                          (OmniSpotlightView.fieldHeight -
                              OmniSpotlightView.buttonSize) /
                          2,
                      right: 0,
                      child: OmniSpotlightAbsorbIcons(
                        progress: absorbCtrl,
                        modes: activeScopes,
                        buttonSize: OmniSpotlightView.buttonSize,
                        buttonGap: OmniSpotlightView.buttonGap,
                        iconColor: bareIconColor ?? fallbackIconColor,
                      ),
                    ),
                  if (room > 0)
                    _OmniSpotlightScopeButtonsRow(
                      buttons: buttons,
                      budding: budding,
                      glyphs: glyphs,
                      activeScopes: activeScopes,
                      layer: layerAnim,
                      fill: buttonFill,
                      minOpacity: bareFloor,
                      iconColor: bareIconColor,
                      zh: zh,
                      onHoverScope: onHoverScope,
                      onSelectScope: onSelectScope,
                    ),
                  if (moreMenuOverlay != null)
                    Positioned(
                      top: OmniSpotlightView.fieldHeight - 4,
                      right: 12,
                      child: moreMenuOverlay!,
                    ),
                ],
              ),
            ),
            ),
            );
          },
        ),
      ),
    );
  }
}

class _OmniSpotlightScopeButtonsRow extends StatelessWidget {
  const _OmniSpotlightScopeButtonsRow({
    required this.buttons,
    required this.budding,
    required this.glyphs,
    required this.activeScopes,
    required this.layer,
    required this.fill,
    required this.minOpacity,
    required this.iconColor,
    required this.zh,
    required this.onHoverScope,
    required this.onSelectScope,
  });

  final AnimationController buttons;
  final List<Animation<double>> budding;
  final List<Animation<double>> glyphs;
  final List<OmniLauncherMode> activeScopes;
  final Animation<double> layer;
  final Color fill;
  final double minOpacity;
  final Color? iconColor;
  final bool zh;
  final ValueChanged<OmniLauncherMode?> onHoverScope;
  final ValueChanged<OmniLauncherMode> onSelectScope;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: (OmniSpotlightView.fieldHeight - OmniSpotlightView.buttonSize) / 2,
      right: 0,
      child: AnimatedBuilder(
        animation: buttons,
        builder: (context, child) => IgnorePointer(
          ignoring: buttons.value < 0.85,
          child: buttons.value == 0 ? const SizedBox.shrink() : child,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < activeScopes.length; i++) ...<Widget>[
              const SizedBox(width: OmniSpotlightView.buttonGap),
              AnimatedBuilder(
                animation: budding[i],
                builder: (context, child) {
                  final t = budding[i].value;
                  return Transform.translate(
                    offset: Offset(-(1 - t) * (36 + 7 * i), 0),
                    child: Transform.scale(scale: 0.38 + 0.62 * t, child: child),
                  );
                },
                child: OmniSpotlightScopeButton(
                  mode: activeScopes[i],
                  label: activeScopes[i].label(zh: zh),
                  fill: fill,
                  minOpacity: minOpacity,
                  iconColor: iconColor,
                  fade: AnimationMin<double>(layer, budding[i]),
                  glyph: glyphs[i],
                  onHoverChanged: (hovered) =>
                      onHoverScope(hovered ? activeScopes[i] : null),
                  onPressed: () => onSelectScope(activeScopes[i]),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SpotlightResolvedLayout {
  const _SpotlightResolvedLayout({
    required this.hasQuery,
    required this.showAppCategories,
    required this.showFileFilters,
    required this.availableFileFilters,
    required this.activeFileFilter,
    required this.availableAppCategories,
    required this.availableGlobalModes,
    required this.showGlobalFilters,
    required this.activeGlobalFilter,
    required this.ordered,
    required this.sections,
    required this.safeIdx,
    required this.focusVisual,
    required this.selectedEntry,
    required this.ghost,
    required this.ghostActionHint,
    required this.listed,
    required this.showPreview,
    required this.showGridQuickLook,
    required this.showAppGrid,
    required this.showFileGrid,
    required this.showSuggestedDivider,
    required this.showFooter,
    required this.showTopHairline,
    required this.targetWidth,
    required this.paneModeKey,
    required this.bodySignature,
    required this.estimatedBodyH,
  });

  final bool hasQuery;
  final bool showAppCategories;
  final bool showFileFilters;
  final List<String> availableFileFilters;
  final String activeFileFilter;
  final Set<String> availableAppCategories;
  final List<OmniLauncherMode> availableGlobalModes;
  final bool showGlobalFilters;
  final OmniLauncherMode? activeGlobalFilter;
  final List<OmniLauncherEntry> ordered;
  final List<OmniSpotlightSection> sections;
  final int safeIdx;
  final SpotlightFocusVisual focusVisual;
  final OmniLauncherEntry? selectedEntry;
  final String ghost;
  final String ghostActionHint;
  final bool listed;
  final bool showPreview;
  final bool showGridQuickLook;
  final bool showAppGrid;
  final bool showFileGrid;
  final bool showSuggestedDivider;
  final bool showFooter;
  final bool showTopHairline;
  final double targetWidth;
  final String paneModeKey;
  final String bodySignature;
  final double estimatedBodyH;
}

_SpotlightResolvedLayout _resolveSpotlightLayout({
  required List<OmniLauncherEntry> entries,
  required OmniLauncherMode rawMode,
  required OmniLauncherMode activeMode,
  required String needle,
  required String rawQuery,
  required bool isBare,
  required int selectedIdx,
  required bool hasNavigatedResults,
  required bool previewOpen,
  required bool holdingModifier,
  required bool inActionsMenu,
  required int actionsCount,
  required String? armedActionId,
  required String appCategory,
  required String fileFilter,
  required OmniLauncherMode? globalFilter,
  required OmniSpotlightPrefs prefs,
  required bool zh,
}) {
  final hasQuery = needle.isNotEmpty;
  final showAppCategories =
      prefs.showAppCategories &&
      rawMode == OmniLauncherMode.apps &&
      !hasQuery &&
      !inActionsMenu;
  final availableFileFilters =
      prefs.showFileFilterChips &&
          rawMode == OmniLauncherMode.files &&
          !inActionsMenu
      ? availableSpotlightFileFilters(entries)
      : const <String>[];
  final activeFileFilter =
      fileFilter != 'all' && availableFileFilters.contains(fileFilter)
      ? fileFilter
      : 'all';
  final showFileFilters =
      prefs.showFileFilterChips &&
      rawMode == OmniLauncherMode.files &&
      !inActionsMenu &&
      (availableFileFilters.length >= 2 || activeFileFilter != 'all');
  final availableAppCategories = showAppCategories
      ? <String>{
          for (final e in entries) shellSpotlightAppCategories.categoryFor(e),
        }
      : const <String>{};
  final availableGlobalModes =
      prefs.showGlobalFilterPills &&
          rawMode == OmniLauncherMode.all &&
          hasQuery &&
          !inActionsMenu
      ? _collectAvailableGlobalModes(entries)
      : const <OmniLauncherMode>[];
  final showGlobalFilters = availableGlobalModes.length >= 2;
  final activeGlobalFilter =
      showGlobalFilters && availableGlobalModes.contains(globalFilter)
      ? globalFilter
      : null;

  final filteredEntries = _filterSpotlightEntries(
    entries,
    showFileFilters: showFileFilters,
    fileFilter: activeFileFilter,
    showAppCategories: showAppCategories,
    appCategory: appCategory,
    globalFilter: activeGlobalFilter,
  );
  final showSuggestedRow =
      rawMode == OmniLauncherMode.apps &&
      !hasQuery &&
      appCategory == 'all' &&
      prefs.showSuggestedAppsRow;
  final arrangedEntries =
      rawMode == OmniLauncherMode.apps && !hasQuery && !inActionsMenu
      ? orderSpotlightAppsForEmptyGrid(
          filteredEntries,
          columns: prefs.appGridColumns,
          showSuggestedRow: showSuggestedRow,
        )
      : filteredEntries;
  final grouped = buildSpotlightSections(
    arrangedEntries,
    activeMode: activeMode,
    hasQuery: hasQuery,
    zh: zh,
    flat: activeMode == OmniLauncherMode.all,
  );
  final ordered = grouped.ordered;
  final safeIdx = ordered.isEmpty ? 0 : selectedIdx.clamp(0, ordered.length - 1);
  final selectedEntry = ordered.isEmpty ? null : ordered[safeIdx];
  final focusVisual = hasNavigatedResults
      ? SpotlightFocusVisual.active
      : (hasQuery ? SpotlightFocusVisual.implicit : SpotlightFocusVisual.none);

  final ghost =
      prefs.showInlineCompletion &&
          !inActionsMenu &&
          selectedEntry != null &&
          selectedEntry.mode != OmniLauncherMode.calc
      ? computeSpotlightInlineCompletion(rawQuery, selectedEntry.title)
      : '';
  final ghostActionHint =
      prefs.showInlineCompletion &&
          !inActionsMenu &&
          hasQuery &&
          selectedEntry != null &&
          selectedEntry.mode != OmniLauncherMode.calc
      ? spotlightPrimaryActionVerb(selectedEntry, zh: zh)
      : '';

  final listed =
      !isBare &&
      (ordered.isNotEmpty || hasQuery || rawMode != OmniLauncherMode.all);
  final showPreview = listed && previewOpen && !inActionsMenu;
  final showAppGrid =
      listed &&
      !inActionsMenu &&
      rawMode == OmniLauncherMode.apps &&
      prefs.appViewMode == 'grid' &&
      ordered.isNotEmpty;
  final showFileGrid =
      listed &&
      !inActionsMenu &&
      rawMode == OmniLauncherMode.files &&
      prefs.fileViewMode == 'grid' &&
      ordered.isNotEmpty;
  final showGridQuickLook = showPreview && (showAppGrid || showFileGrid);
  final showSplitPreview = showPreview && !showGridQuickLook;
  final showSuggestedDivider =
      showAppGrid &&
      !hasQuery &&
      appCategory == 'all' &&
      prefs.showSuggestedAppsRow;
  final showFooter = switch (prefs.footerMode) {
    SpotlightFooterMode.always => true,
    SpotlightFooterMode.never => false,
    SpotlightFooterMode.auto =>
      holdingModifier || inActionsMenu || armedActionId != null,
  };
  const showTopHairline = true;

  final widthPreset = prefs.panelWidth;
  final targetWidth = (showAppGrid || showFileGrid)
      ? widthPreset.gridWidth
      : (showSplitPreview ? widthPreset.previewWidth : widthPreset.baseWidth);
  final paneModeKey = inActionsMenu
      ? 'actions'
      : showAppGrid
      ? 'app_grid:$appCategory:${prefs.appGridColumns}'
      : showFileGrid
      ? 'file_grid:$activeFileFilter:$hasQuery:${prefs.fileGridColumns}:${prefs.fileGrouping.name}'
      : 'list:${rawMode.name}:${activeGlobalFilter?.name ?? 'all'}';
  final bodySignature = listed
      ? '$paneModeKey|$showPreview|$showFooter|${ordered.length}|$actionsCount|${availableAppCategories.length}|${availableFileFilters.length}|$showGlobalFilters|${widthPreset.name}'
      : 'bare';
  final estimatedBodyH = estimateSpotlightBodyHeight(
    listed: listed,
    showPreview: showPreview,
    hasActionsMenu: inActionsMenu,
    actionsCount: actionsCount,
    showAppGrid: showAppGrid,
    showAppCategories: showAppCategories,
    appCategoryCount: availableAppCategories.length,
    showFileGrid: showFileGrid,
    showFileFilters: showFileFilters,
    showGlobalFilters: showGlobalFilters,
    showFooter: showFooter,
    showSuggestedDivider: showSuggestedDivider,
    hasQuery: hasQuery,
    appGridColumns: prefs.appGridColumns,
    fileGridColumns: prefs.fileGridColumns,
    maxListHeight: OmniSpotlightView.maxListHeight,
    maxBodyHeight: OmniSpotlightView._maxBodyHeight,
    ordered: ordered,
    sections: grouped.sections,
  );

  return _SpotlightResolvedLayout(
    hasQuery: hasQuery,
    showAppCategories: showAppCategories,
    showFileFilters: showFileFilters,
    availableFileFilters: availableFileFilters,
    activeFileFilter: activeFileFilter,
    availableAppCategories: availableAppCategories,
    availableGlobalModes: availableGlobalModes,
    showGlobalFilters: showGlobalFilters,
    activeGlobalFilter: activeGlobalFilter,
    ordered: ordered,
    sections: grouped.sections,
    safeIdx: safeIdx,
    focusVisual: focusVisual,
    selectedEntry: selectedEntry,
    ghost: ghost,
    ghostActionHint: ghostActionHint,
    listed: listed,
    showPreview: showPreview,
    showGridQuickLook: showGridQuickLook,
    showAppGrid: showAppGrid,
    showFileGrid: showFileGrid,
    showSuggestedDivider: showSuggestedDivider,
    showFooter: showFooter,
    showTopHairline: showTopHairline,
    targetWidth: targetWidth,
    paneModeKey: paneModeKey,
    bodySignature: bodySignature,
    estimatedBodyH: estimatedBodyH,
  );
}

class _SmoothStepCurve extends Curve {
  const _SmoothStepCurve();

  @override
  double transformInternal(double t) => t * t * (3 - 2 * t);
}

void _syncSpotlightShellSprings({
  required KitSprings springs,
  required KitSpring widthSpring,
  required KitSpring heightSpring,
  required double targetWidth,
  required double targetBodyH,
  required bool reducedMotion,
}) {
  var needsKick = false;
  if ((widthSpring.target - targetWidth).abs() > 0.5) {
    widthSpring.target = targetWidth;
    if (reducedMotion) {
      widthSpring.settle();
    } else {
      needsKick = true;
    }
  }
  if ((heightSpring.target - targetBodyH).abs() > 0.5) {
    heightSpring.target = targetBodyH;
    if (reducedMotion) {
      heightSpring.settle();
    } else {
      needsKick = true;
    }
  }
  if (needsKick) springs.kick();
}
