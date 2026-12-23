import 'dart:async';
import 'dart:ui' as ui;

import 'package:denial_design/kit_chrome_spec.dart'
    show KitOverlayChromeSkin, KitSwitcherStyle;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart'
    show ShellInputRegion, ShellKeyboardPolicy, ShellPointerPolicy;
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/evdev_modifier_probe.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'shell_overlay_slot_policy.dart';
import 'window_switcher_hover_gate.dart';
import 'window_switcher_policy.dart';
import 'window_switcher_views.dart';

export 'window_switcher_policy.dart';

const String _switcherStyleStoreKey = 'windowSwitcherStyle';
const String _switcherGroupStoreKey = 'windowSwitcherGroup';

/// Persisted user override for the global Cmd-Tab / Alt-Tab switcher style.
final ValueNotifier<WindowSwitcherStyleOverride> kitWindowSwitcherStyle =
    ValueNotifier<WindowSwitcherStyleOverride>(
      WindowSwitcherStyleOverride.parse(
        kitStore.read()[_switcherStyleStoreKey],
      ),
    );

/// Persisted user override for grouping windows by application in Cmd-Tab.
final ValueNotifier<WindowSwitcherGroupOverride> kitWindowSwitcherGroup =
    ValueNotifier<WindowSwitcherGroupOverride>(
      WindowSwitcherGroupOverride.parse(
        kitStore.read()[_switcherGroupStoreKey],
      ),
    );

void setKitWindowSwitcherStyle(WindowSwitcherStyleOverride style) {
  if (kitWindowSwitcherStyle.value != style) {
    kitWindowSwitcherStyle.value = style;
  }
  kitStore.put(_switcherStyleStoreKey, style.id);
}

void setKitWindowSwitcherGroup(WindowSwitcherGroupOverride group) {
  if (kitWindowSwitcherGroup.value != group) {
    kitWindowSwitcherGroup.value = group;
  }
  kitStore.put(_switcherGroupStoreKey, group.id);
}

/// True when the active desktop pack claims the `windowSwitcher` slot.
bool isBaseWindowSwitcherTakenOverByPack() => manifestClaimsOverlaySlot(
  shellManifestRegistry.resolveActive(kitPreset.value),
  ShellOverlaySlots.windowSwitcher,
);

/// Shared state controller for the global Alt-Tab / Super-Tab window switcher.
class ShellWindowSwitcherController extends ChangeNotifier {
  bool _open = false;
  int _selectedIndex = 0;
  int _stepNonce = 0;
  int _pendingStep = 0;
  bool _openedFromShortcut = false;

  bool get isOpen => _open;
  int get selectedIndex => _selectedIndex;
  int get stepNonce => _stepNonce;
  bool get openedFromShortcut => _openedFromShortcut;

  void step(int delta, {bool fromShortcut = false}) {
    if (!_open) {
      _open = true;
      _openedFromShortcut = fromShortcut;
      _selectedIndex = delta >= 0 ? 1 : -1;
      _pendingStep = 0;
    } else {
      _pendingStep = delta;
    }
    _stepNonce++;
    notifyListeners();
  }

  int consumePendingStep() {
    final v = _pendingStep;
    _pendingStep = 0;
    return v;
  }

  void setIndex(int index) {
    if (_selectedIndex == index) return;
    _selectedIndex = index;
    notifyListeners();
  }

  void close() {
    if (!_open) return;
    _open = false;
    _openedFromShortcut = false;
    _selectedIndex = 0;
    _pendingStep = 0;
    notifyListeners();
  }
}

final ShellWindowSwitcherController shellWindowSwitcher =
    ShellWindowSwitcherController();

/// Zero-idle centered window switcher mounted on `aboveWindows`.
///
/// Renders `SizedBox.shrink()` with zero key hooks or input regions while
/// closed. While open, attaches both a raw `PlatformDispatcher.onKeyData`
/// observer (to catch orphan `Alt`/`Super` key-up events whose key-down
/// occurred inside an external Wayland client) and a `HardwareKeyboard`
/// handler so releasing `Alt` or `Super` commits and switches immediately.
class WindowSwitcherOverlayHost extends ConsumerStatefulWidget {
  const WindowSwitcherOverlayHost({
    required this.services,
    super.key,
  });

  final ShellServices services;

  @override
  ConsumerState<WindowSwitcherOverlayHost> createState() =>
      _WindowSwitcherOverlayHostState();
}

class _WindowSwitcherOverlayHostState
    extends ConsumerState<WindowSwitcherOverlayHost>
    with SingleTickerProviderStateMixin {
  final FocusNode _focusNode = FocusNode(debugLabel: 'window-switcher');
  final SwitcherHoverGate _hoverGate = SwitcherHoverGate();
  late final AnimationController _enterCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 135),
  );
  late final CurvedAnimation _enterCurve = CurvedAnimation(
    parent: _enterCtrl,
    curve: Curves.easeOutCubic,
  );
  late final Animation<double> _scaleAnim = Tween<double>(
    begin: 0.955,
    end: 1.0,
  ).animate(_enterCurve);

  bool _wasOpen = false;
  int _lastStepNonce = 0;
  bool _hooksAttached = false;
  ui.KeyDataCallback? _prevOnKeyData;
  ui.KeyDataCallback? _boundRawKeyHandler;
  final EvdevModifierProbe _evdevProbe = EvdevModifierProbe();
  EvdevModifierMask _evdevMask = EvdevModifierMask.altOrSuper;
  Timer? _evdevPollTimer;
  bool _sawEvdevModifierHeld = false;

  /// Frozen MRU window ID order captured when the switcher session starts so
  /// focus capture while open never shuffles icons mid-switch.
  List<int> _sessionOrder = const <int>[];
  List<DenialWindow> _activeWindows = const <DenialWindow>[];
  int _activeIndex = 0;

  @override
  void initState() {
    super.initState();
    shellWindowSwitcher.addListener(_onChanged);
    kitWindowSwitcherStyle.addListener(_onChanged);
    kitWindowSwitcherGroup.addListener(_onChanged);
    if (shellWindowSwitcher.isOpen) {
      _wasOpen = true;
      _attachKeyHooks();
      _enterCtrl.value = 1.0;
    }
  }

  @override
  void dispose() {
    _detachKeyHooks();
    shellWindowSwitcher.removeListener(_onChanged);
    kitWindowSwitcherStyle.removeListener(_onChanged);
    kitWindowSwitcherGroup.removeListener(_onChanged);
    _enterCurve.dispose();
    _enterCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _attachKeyHooks() {
    if (_hooksAttached) return;
    _hooksAttached = true;
    final prev = ui.PlatformDispatcher.instance.onKeyData;
    _prevOnKeyData = prev;
    bool rawHandler(ui.KeyData data) {
      final shouldCommit =
          mounted &&
          shellWindowSwitcher.isOpen &&
          !data.synthesized &&
          data.type == ui.KeyEventType.up &&
          _isCommitModifierKeyData(data);
      if (shouldCommit) {
        // Detach before forwarding so HardwareKeyboard clears its internal
        // pressed-key state without double-triggering our handler.
        _detachKeyHooks();
        final forwarded = prev != null ? prev(data) : false;
        _commitCurrent();
        return forwarded || true;
      }
      return prev != null ? prev(data) : false;
    }

    _boundRawKeyHandler = rawHandler;
    ui.PlatformDispatcher.instance.onKeyData = rawHandler;
    // Denial delivers keys over `flutter/keyevent` (`RawKeyboard`), where
    // Flutter's `KeyEventManager` drops orphan `KeyUpEvent`s whose `KeyDown`
    // happened inside an external Wayland window before keyboard capture.
    // Passive `RawKeyboard` observation catches orphan ups when forwarded, and
    // our read-only Linux `EVIOCGKEY` probe catches modifier release even when
    // the compositor routes the modifier key-up back to the previous Wayland
    // client instead of Flutter.
    // ignore: deprecated_member_use
    RawKeyboard.instance.addListener(_handleRawKeyEvent);
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
    _startEvdevModifierWatch();
  }

  void _startEvdevModifierWatch() {
    _evdevPollTimer?.cancel();
    _evdevPollTimer = null;
    _sawEvdevModifierHeld = false;
    _evdevMask = readDenialSwitcherShortcutModifiers();
    if (!_evdevMask.hasAny) {
      _evdevProbe.close();
      return;
    }
    _evdevProbe.open(mask: _evdevMask);
    final heldNow = _evdevProbe.isModifierHeld(mask: _evdevMask);
    if (heldNow == null) {
      _evdevProbe.close();
      return;
    }
    if (heldNow) {
      _sawEvdevModifierHeld = true;
    } else if (shellWindowSwitcher.openedFromShortcut) {
      // Single quick tap ("Alt+Tab" released before Flutter processed the IPC
      // action): commit the previous MRU window immediately instead of leaving
      // the switcher stuck open.
      _evdevProbe.close();
      scheduleMicrotask(() {
        if (mounted && shellWindowSwitcher.isOpen) {
          _commitCurrent();
        }
      });
      return;
    }
    _evdevPollTimer = Timer.periodic(
      const Duration(milliseconds: 16),
      (_) {
        if (!mounted || !shellWindowSwitcher.isOpen) {
          _stopEvdevModifierWatch();
          return;
        }
        final held = _evdevProbe.isModifierHeld(mask: _evdevMask);
        if (held == null) {
          _stopEvdevModifierWatch();
          return;
        }
        if (held) {
          _sawEvdevModifierHeld = true;
        } else if (_sawEvdevModifierHeld) {
          _commitCurrent();
        }
      },
    );
  }

  void _stopEvdevModifierWatch() {
    _evdevPollTimer?.cancel();
    _evdevPollTimer = null;
    _sawEvdevModifierHeld = false;
    _evdevProbe.close();
  }

  void _detachKeyHooks() {
    _stopEvdevModifierWatch();
    if (!_hooksAttached) return;
    _hooksAttached = false;
    // ignore: deprecated_member_use
    RawKeyboard.instance.removeListener(_handleRawKeyEvent);
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    if (identical(
      ui.PlatformDispatcher.instance.onKeyData,
      _boundRawKeyHandler,
    )) {
      ui.PlatformDispatcher.instance.onKeyData = _prevOnKeyData;
    }
    _prevOnKeyData = null;
    _boundRawKeyHandler = null;
  }

  // ignore: deprecated_member_use
  void _handleRawKeyEvent(RawKeyEvent event) {
    if (!mounted || !shellWindowSwitcher.isOpen) return;
    // ignore: deprecated_member_use
    if (event is RawKeyUpEvent &&
        (_isCommitModifierLogicalKey(event.logicalKey) ||
            isSwitcherCommitModifierPhysicalKey(
              event.physicalKey.usbHidUsage,
            ))) {
      _commitCurrent();
    }
  }

  static bool _isCommitModifierKeyData(ui.KeyData data) {
    if (isSwitcherCommitModifierPhysicalKey(data.physical)) return true;
    final logical = data.logical;
    return logical == LogicalKeyboardKey.altLeft.keyId ||
        logical == LogicalKeyboardKey.altRight.keyId ||
        logical == LogicalKeyboardKey.metaLeft.keyId ||
        logical == LogicalKeyboardKey.metaRight.keyId;
  }

  static bool _isCommitModifierLogicalKey(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.altLeft ||
      key == LogicalKeyboardKey.altRight ||
      key == LogicalKeyboardKey.metaLeft ||
      key == LogicalKeyboardKey.metaRight ||
      key == LogicalKeyboardKey.superKey;

  bool _handleHardwareKey(KeyEvent event) {
    if (!mounted || !shellWindowSwitcher.isOpen) return false;
    if (event is KeyUpEvent && _isCommitModifierLogicalKey(event.logicalKey)) {
      _commitCurrent();
      return true;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return false;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      shellWindowSwitcher.close();
      return true;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space) {
      _commitCurrent();
      return true;
    }
    if (key == LogicalKeyboardKey.tab) {
      final backward = HardwareKeyboard.instance.isShiftPressed;
      shellWindowSwitcher.step(backward ? -1 : 1);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowDown) {
      shellWindowSwitcher.step(1);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowUp) {
      shellWindowSwitcher.step(-1);
      return true;
    }
    if (key == LogicalKeyboardKey.keyQ) {
      _closeSelected();
      return true;
    }
    if (key == LogicalKeyboardKey.keyH) {
      _minimizeSelected();
      return true;
    }
    return false;
  }

  void _onChanged() {
    if (!mounted) return;
    final nowOpen = shellWindowSwitcher.isOpen;
    final stepNonce = shellWindowSwitcher.stepNonce;
    final justOpened = nowOpen && !_wasOpen;
    final justClosed = !nowOpen && _wasOpen;
    if (nowOpen != _wasOpen || stepNonce != _lastStepNonce) {
      _wasOpen = nowOpen;
      _lastStepNonce = stepNonce;
      _hoverGate.reset();
    }
    if (justOpened) {
      _captureSessionOrder();
      _attachKeyHooks();
      final reduced = KitMotion.reduced(context);
      if (reduced) {
        _enterCtrl.value = 1.0;
      } else {
        _enterCtrl.forward(from: 0.0);
      }
    } else if (justClosed) {
      _detachKeyHooks();
      _enterCtrl.value = 0.0;
      _sessionOrder = const <int>[];
      _activeWindows = const <DenialWindow>[];
      _activeIndex = 0;
    }
    setState(() {});
    if (nowOpen) {
      _focusNode.requestFocus();
    }
  }

  /// Freezes MRU order (focused window at index 0, previous window at index 1)
  /// once at session open before keyboard capture unfocuses the foreground app.
  void _captureSessionOrder() {
    final shell = ref.read(shellControllerProvider);
    final userApps = shell.openAppWindows
        .where((w) => w.isUserApp)
        .toList(growable: false);
    final ordered = orderSwitcherWindowsMru<DenialWindow>(
      userApps,
      idOf: (w) => w.objectId,
      foregroundId: shell.foregroundObjectId,
    );
    _sessionOrder = <int>[for (final w in ordered) w.objectId];
  }

  List<DenialWindow> _applySessionOrder(List<DenialWindow> liveRaw) {
    if (_sessionOrder.isEmpty) {
      final shell = ref.read(shellControllerProvider);
      return orderSwitcherWindowsMru<DenialWindow>(
        liveRaw,
        idOf: (w) => w.objectId,
        foregroundId: shell.foregroundObjectId,
      );
    }
    final byId = <int, DenialWindow>{for (final w in liveRaw) w.objectId: w};
    final out = <DenialWindow>[];
    final seen = <int>{};
    for (final id in _sessionOrder) {
      final w = byId[id];
      if (w != null && seen.add(id)) out.add(w);
    }
    for (final w in liveRaw.reversed) {
      if (seen.add(w.objectId)) out.add(w);
    }
    return out;
  }

  List<DenialWindow> _resolveLiveWindows() {
    if (_activeWindows.isNotEmpty) return _activeWindows;
    final raw = ref
        .read(shellControllerProvider)
        .openAppWindows
        .where((w) => w.isUserApp)
        .toList(growable: false);
    if (raw.isEmpty) return const <DenialWindow>[];
    final ordered = _applySessionOrder(raw);
    final resolved = resolveSwitcherPresentation(
      chrome: kitStyle.value.chrome,
      styleOverride: kitWindowSwitcherStyle.value,
      groupOverride: kitWindowSwitcherGroup.value,
    );
    final entries = groupSwitcherEntries<DenialWindow>(
      ordered,
      appKeyOf: (w) => normalizeSwitcherAppKey(w.appId, '${w.objectId}'),
      groupByApp: resolved.groupByApp,
    );
    return <DenialWindow>[for (final e in entries) e.primary];
  }

  void _commitCurrent() {
    final windows = _resolveLiveWindows();
    final idx = _activeWindows.isNotEmpty
        ? _activeIndex
        : shellWindowSwitcher.selectedIndex;
    _commit(windows, idx);
  }

  void _commit(List<DenialWindow> windows, int idx) {
    _detachKeyHooks();
    if (windows.isNotEmpty) {
      final safe = ((idx % windows.length) + windows.length) % windows.length;
      widget.services.activateWindow(windows[safe].objectId);
    }
    shellWindowSwitcher.close();
  }

  void _closeSelected() {
    final windows = _resolveLiveWindows();
    if (windows.isEmpty) return;
    final safe =
        ((_activeIndex % windows.length) + windows.length) % windows.length;
    ref.read(shellControllerProvider.notifier).closeWindow(windows[safe]);
    if (windows.length <= 1) {
      shellWindowSwitcher.close();
    }
  }

  void _minimizeSelected() {
    final windows = _resolveLiveWindows();
    if (windows.isEmpty) return;
    final safe =
        ((_activeIndex % windows.length) + windows.length) % windows.length;
    widget.services.minimizeWindow(windows[safe].objectId);
    if (windows.length <= 1) {
      shellWindowSwitcher.close();
    } else {
      shellWindowSwitcher.step(1);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!shellWindowSwitcher.isOpen) return const SizedBox.shrink();
    final rawWindows = ref.watch(
      shellControllerProvider.select(
        (s) =>
            s.openAppWindows.where((w) => w.isUserApp).toList(growable: false),
      ),
    );
    if (rawWindows.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) shellWindowSwitcher.close();
      });
      return const SizedBox.shrink();
    }

    final apps = ref.watch(widget.services.applications);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final styleOverride = kitWindowSwitcherStyle.value;
    final resolved = resolveSwitcherPresentation(
      chrome: style.chrome,
      styleOverride: styleOverride,
      groupOverride: kitWindowSwitcherGroup.value,
    );
    final orderedRaw = _applySessionOrder(rawWindows);
    final entries = groupSwitcherEntries<DenialWindow>(
      orderedRaw,
      appKeyOf: (w) => normalizeSwitcherAppKey(w.appId, '${w.objectId}'),
      groupByApp: resolved.groupByApp,
    );
    final windows = <DenialWindow>[for (final e in entries) e.primary];
    final pending = shellWindowSwitcher.consumePendingStep();
    var idx = shellWindowSwitcher.selectedIndex + pending;
    idx = ((idx % windows.length) + windows.length) % windows.length;
    if (idx != shellWindowSwitcher.selectedIndex) {
      shellWindowSwitcher.setIndex(idx);
    }
    _activeWindows = windows;
    _activeIndex = idx;

    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final effectiveSkin = switch (styleOverride) {
      WindowSwitcherStyleOverride.iconBar => KitOverlayChromeSkin.liquidGlass,
      WindowSwitcherStyleOverride.thumbnailGrid => KitOverlayChromeSkin.fluent,
      WindowSwitcherStyleOverride.compactList => KitOverlayChromeSkin.omarchy,
      WindowSwitcherStyleOverride.auto => style.chrome.overlaySkin,
    };

    return Positioned.fill(
      child: ShellInputRegion(
        debugLabel: 'denial_shell.window_switcher',
        pointerPolicy: ShellPointerPolicy.fullScene,
        keyboardPolicy: ShellKeyboardPolicy.capture,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: shellWindowSwitcher.close,
          child: Center(
            child: Focus(
              focusNode: _focusNode,
              autofocus: true,
              child: GestureDetector(
                onTap: () {},
                child: ScaleTransition(
                  scale: _scaleAnim,
                  child: Builder(
                    builder: (context) {
                      final viewport = MediaQuery.sizeOf(context);
                      final safeW = viewport.width > 0 ? viewport.width : 1280.0;
                      final safeH = viewport.height > 0 ? viewport.height : 800.0;
                      if (resolved.style == KitSwitcherStyle.iconBar) {
                        if (effectiveSkin == KitOverlayChromeSkin.liquidGlass) {
                          return MacIconBarSwitcher(
                            entries: entries,
                            apps: apps,
                            selectedIndex: idx,
                            services: widget.services,
                            viewportWidth: safeW,
                            ink: ink,
                            dark: dark,
                            fade: _enterCurve,
                            onHover: (i, pos) {
                              if (_hoverGate.allowSelect(pos.dx, pos.dy)) {
                                shellWindowSwitcher.setIndex(i);
                              }
                            },
                            onTap: (i) => _commit(windows, i),
                          );
                        }
                        return SolidIconBarSwitcher(
                          entries: entries,
                          apps: apps,
                          selectedIndex: idx,
                          services: widget.services,
                          viewportWidth: safeW,
                          ink: ink,
                          accent: accent,
                          dark: dark,
                          skin: effectiveSkin,
                          fade: _enterCurve,
                          onHover: (i, pos) {
                            if (_hoverGate.allowSelect(pos.dx, pos.dy)) {
                              shellWindowSwitcher.setIndex(i);
                            }
                          },
                          onTap: (i) => _commit(windows, i),
                        );
                      }
                      if (resolved.style == KitSwitcherStyle.compactList) {
                        return CompactListSwitcher(
                          entries: entries,
                          apps: apps,
                          selectedIndex: idx,
                          services: widget.services,
                          viewportWidth: safeW,
                          viewportHeight: safeH,
                          ink: ink,
                          accent: accent,
                          dark: dark,
                          style: style,
                          skin: effectiveSkin,
                          fade: _enterCurve,
                          onHover: (i, pos) {
                            if (_hoverGate.allowSelect(pos.dx, pos.dy)) {
                              shellWindowSwitcher.setIndex(i);
                            }
                          },
                          onTap: (i) => _commit(windows, i),
                        );
                      }
                      return ThumbnailGridSwitcher(
                        windows: windows,
                        selectedIndex: idx,
                        services: widget.services,
                        viewportWidth: safeW,
                        viewportHeight: safeH,
                        ink: ink,
                        accent: accent,
                        dark: dark,
                        style: style,
                        skin: effectiveSkin,
                        fade: _enterCurve,
                        onHover: (i, pos) {
                          if (_hoverGate.allowSelect(pos.dx, pos.dy)) {
                            shellWindowSwitcher.setIndex(i);
                          }
                        },
                        onTap: (i) => _commit(windows, i),
                        onClose: (i) {
                          ref
                              .read(shellControllerProvider.notifier)
                              .closeWindow(windows[i]);
                        },
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
