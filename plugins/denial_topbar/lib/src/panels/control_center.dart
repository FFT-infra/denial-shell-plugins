import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show
        PowerProfile,
        WifiNetwork,
        logindServiceProvider,
        systemActionsServiceProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_shell_kit/detached_run.dart';
import 'package:denial_shell_kit/kit_control_math.dart';
import 'package:denial_shell_kit/kit_entrance.dart';
import 'package:denial_shell_kit/kit_glass.dart';
import 'package:denial_shell_kit/kit_host.dart'
    show KitBarMode, kitBarModeInForce;
import 'package:denial_shell_kit/kit_layer.dart'
    show KitLayer, closeKitDialog, showKitDialog;
import 'package:denial_shell_kit/kit_material.dart';
import 'package:denial_shell_kit/kit_module_runtime.dart';
import 'package:denial_shell_kit/kit_module_schema.dart';
import 'package:denial_shell_kit/kit_morph.dart';
import 'package:denial_shell_kit/kit_motion.dart';
import 'package:denial_shell_kit/kit_mpris.dart';
import 'package:denial_shell_kit/kit_requests.dart';
import 'package:denial_shell_kit/kit_springs.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:denial_shell_kit/kit_system_settings.dart';
import 'package:denial_shell_kit/kit_tiles.dart';
import 'package:flutter/material.dart' show Tooltip;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_icons.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_status.dart';
import '../bar_tokens.dart';
import '../bar_type.dart';
import '../caffeine.dart';
import '../clipboard_watch.dart' show barClipboardProvider;
import '../debug_remote.dart';
import '../island/island_timer.dart';
import '../l10n.dart';
import '../media_art.dart';
import '../night_light.dart';
import '../screen_tools.dart';
import '../tray_fold_bar.dart' show showTrayItemTierMenu;
import '../tray_names.dart';
import 'caffeine_popover.dart' show CaffeinePopover;
import 'control_center_shells.dart';
import 'control_gallery.dart';
import 'device_users_tile.dart';
import 'extra_popovers.dart' show ClipboardRichPopover, PowerModePopover;
import 'mac_kit.dart';
import 'popovers.dart';
import 'tile_grid.dart';
import 'tray_motion_widgets.dart';
import 'utility_widgets.dart' show ShortcutsPopover;
import 'vitals_widgets.dart' show SystemVitalsPopover;
import 'widgets.dart' show barIconForName;

part 'cc_tiles.dart';
part 'cc_subpages.dart';

const double controlCenterWidth = 320;

/// Control Centre width tailored to the active shell archetype.
double controlCenterWidthFor(KitShellArchetype archetype) =>
    archetype.controlCenterWidth;

abstract final class _C {
  static const double inset = 14;
  static const double gap = 12;
  static const double row = 64;
  static const double sliderRadius = 22;
}

/// Control Centre: connectivity capsules beside Now Playing, the round
/// switches, then the display and sound sliders. A capsule's disc toggles;
/// the rest of it opens the detail page in place.
class ControlCenterPanel extends ConsumerStatefulWidget {
  const ControlCenterPanel({
    required this.services,
    required this.output,
    required this.onSettings,
    this.onSettingsPage,
    required this.onJoinNetwork,
    required this.onConfirmPower,
    required this.onClose,
    super.key,
  });

  final ShellServices services;
  final DisplayOutput output;
  final VoidCallback onSettings;
  final ValueChanged<String?>? onSettingsPage;
  final ValueChanged<WifiNetwork> onJoinNetwork;

  /// Asks the bar to put the confirmation up for a power action. The bar owns
  /// the dialog because the sheet closes behind it.
  final ValueChanged<SessionPowerAction> onConfirmPower;
  final VoidCallback onClose;

  @override
  ConsumerState<ControlCenterPanel> createState() => _ControlCenterPanelState();
}

class _FadeValue extends Animation<double>
    with AnimationLocalListenersMixin, AnimationLocalStatusListenersMixin {
  _FadeValue(this._value);

  double _value;

  @override
  double get value => _value;

  @override
  AnimationStatus get status =>
      _value <= 0 ? AnimationStatus.dismissed : AnimationStatus.completed;

  @override
  void didRegisterListener() {}

  @override
  void didUnregisterListener() {}

  void setValue(double next) {
    final clamped = next.clamp(0.0, 1.0).toDouble();
    if (clamped == _value) return;
    _value = clamped;
    notifyListeners();
  }
}

/// High-legibility white ink palette for macOS 26 Tahoe floating Control Centre
/// glass: lifts secondary/tertiary labels (`84%` / `66%` white) so subtitles
/// (`HomeRouter`, `Off`, `Personal Hotspot`) remain crisp even over `#FFFFFF` windows.
final ShellColorScheme _tahoeDarkColors = ShellColorScheme(
  brightness: Brightness.dark,
  background: ShellColorScheme.dark.background,
  surfaceContainerLow: ShellColorScheme.dark.surfaceContainerLow,
  surfaceContainer: ShellColorScheme.dark.surfaceContainer,
  surfaceContainerHigh: ShellColorScheme.dark.surfaceContainerHigh,
  surfaceContainerHighest: ShellColorScheme.dark.surfaceContainerHighest,
  textPrimary: const Color(0xffffffff),
  panelText: const Color(0xffffffff),
  textSecondary: const Color(0xd6ffffff),
  textTertiary: const Color(0xa8ffffff),
  panelBackground: ShellColorScheme.dark.panelBackground,
  panelBackgroundBottom: ShellColorScheme.dark.panelBackgroundBottom,
  panelHighlight: ShellColorScheme.dark.panelHighlight,
  tileOff: ShellColorScheme.dark.tileOff,
  tileIcon: ShellColorScheme.dark.tileIcon,
  chip: ShellColorScheme.dark.chip,
  overviewScrim: ShellColorScheme.dark.overviewScrim,
  hairline: ShellColorScheme.dark.hairline,
  hairlineSoft: ShellColorScheme.dark.hairlineSoft,
  hairlineWindow: ShellColorScheme.dark.hairlineWindow,
  windowFrameSurface: ShellColorScheme.dark.windowFrameSurface,
  shadow: ShellColorScheme.dark.shadow,
  shadowSoft: ShellColorScheme.dark.shadowSoft,
  brightnessTrack: ShellColorScheme.dark.brightnessTrack,
  volumeTrack: ShellColorScheme.dark.volumeTrack,
  wallpaperEffectTrack: ShellColorScheme.dark.wallpaperEffectTrack,
  sliderThumb: ShellColorScheme.dark.sliderThumb,
  glyphInactive: ShellColorScheme.dark.glyphInactive,
  gesturePill: ShellColorScheme.dark.gesturePill,
  gestureArmed: ShellColorScheme.dark.gestureArmed,
  fallbackAppIcon: ShellColorScheme.dark.fallbackAppIcon,
  launchSurface: ShellColorScheme.dark.launchSurface,
  performanceGood: ShellColorScheme.dark.performanceGood,
  performanceWarning: ShellColorScheme.dark.performanceWarning,
  performanceBad: ShellColorScheme.dark.performanceBad,
);

/// Whether floating Control Centre modules should render in macOS 26 Tahoe's
/// translucent smoked glass with pure `#FFFFFF` white ink regardless of system
/// light/dark brightness (while still allowing users to switch to `Clear glass`
/// for system-adaptive ink or `Smoked` for higher-contrast charcoal).
bool _ccUsesTahoeDarkInk(
  BuildContext context, [
  BarCcGlassContrast? contrastOverride,
]) {
  final style = KitStyle.of(context);
  if (style.custom || kitGlassTint.value || style.usesSystemGlass) return false;
  return style.archetype == KitShellArchetype.macos;
}

/// Neutral cool-silver Liquid Glass material tailored for floating Control
/// Centre cards & detail popovers in macOS 26 Tahoe look, driven continuously
/// by [kitGlassFrost] (`0.0` Clear <-> `1.0` Tinted) with Stagecraft Vulkan
/// handling the 3D specular bevel cleanly (no double hard wireframe).
KitMaterial _ccFloatingMaterial(
  BuildContext context, [
  BarCcGlassContrast? contrastOverride,
]) {
  final base = kitMaterialOf(context, KitTier.popover);
  final style = KitStyle.of(context);
  if (style.custom ||
      kitGlassTint.value ||
      style.usesSystemGlass ||
      style.surfaceMode != KitSurfaceMode.liquidGlass ||
      style.archetype != KitShellArchetype.macos) {
    return base;
  }
  final tuning = kitResolveMacLiquidGlass(
    frost: kitGlassFrost.value,
    tier: KitTier.popover,
    refractionScale: kitGlassRefraction.value,
    rimScale: kitGlassRim.value,
    blurScale: kitGlassBlur.value,
  );
  final dark = context.shellTheme.brightness == Brightness.dark;
  return KitMaterial(
    fill: KitTone(dark ? 0x26282C : 0x5A5E66, tuning.fillOpacity),
    saturation: tuning.saturation,
    radius: base.radius,
    continuous: base.continuous,
    outer: KitLine(
      KitTone(KitTone.black, tuning.outerRimAlpha),
      width: tuning.outerRimWidth,
      edges: KitEdges.all,
    ),
    inner: KitLine(
      KitTone(KitTone.white, tuning.innerRimAlpha),
      width: tuning.innerRimWidth,
      edges: KitEdges.specular,
      tail: tuning.innerRimTail,
      reach: tuning.innerRimReach,
    ),
    shadow: const KitShadow(
      KitTone(KitTone.black, 0.16),
      blur: 26,
      dy: 8,
    ),
  );
}

/// Propagates whether Control Centre is in macOS 26 floating-module mode (each
/// tile draws its own [KitGlass] block) and the per-face opacity animation.
class _CcGlassScope extends InheritedWidget {
  const _CcGlassScope({
    required this.floating,
    required this.blur,
    this.fade,
    this.layer,
    this.homeMorphFade,
    this.waveOpen = false,
    this.morphing = false,
    this.contrast = BarCcGlassContrast.followPreset,
    this.sliderReading = BarCcSliderReading.followLook,
    required super.child,
  });

  final bool floating;
  final bool blur;
  final Animation<double>? fade;
  final Animation<double>? layer;
  final Animation<double>? homeMorphFade;
  final bool waveOpen;
  final bool morphing;
  final BarCcGlassContrast contrast;
  final BarCcSliderReading sliderReading;

  static _CcGlassScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_CcGlassScope>() ??
      const _CcGlassScope(floating: false, blur: true, child: SizedBox.shrink());

  @override
  bool updateShouldNotify(_CcGlassScope old) =>
      floating != old.floating ||
      blur != old.blur ||
      fade != old.fade ||
      layer != old.layer ||
      homeMorphFade != old.homeMorphFade ||
      waveOpen != old.waveOpen ||
      morphing != old.morphing ||
      contrast != old.contrast ||
      sliderReading != old.sliderReading;
}

class _WaveRowFade extends Animation<double>
    with
        AnimationLazyListenerMixin,
        AnimationLocalListenersMixin,
        AnimationLocalStatusListenersMixin {
  _WaveRowFade({required this.delay, required this.closeDelay});

  double delay;
  double closeDelay;
  Animation<double>? _layer;
  Animation<double>? _fallback;
  Animation<double>? _homeMorphFade;
  bool _listening = false;
  bool _hasSettled = false;

  void attach({
    required Animation<double>? layer,
    required Animation<double>? fallback,
    required Animation<double>? homeMorphFade,
    required double delay,
    required double closeDelay,
  }) {
    if (_layer == layer &&
        _fallback == fallback &&
        _homeMorphFade == homeMorphFade &&
        this.delay == delay &&
        this.closeDelay == closeDelay) {
      return;
    }
    if (_listening) {
      _detach();
      _layer = layer;
      _fallback = fallback;
      _homeMorphFade = homeMorphFade;
      this.delay = delay;
      this.closeDelay = closeDelay;
      _attach();
    } else {
      _layer = layer;
      _fallback = fallback;
      _homeMorphFade = homeMorphFade;
      this.delay = delay;
      this.closeDelay = closeDelay;
    }
  }

  void _attach() {
    if (_listening) return;
    _listening = true;
    _layer?.addListener(_tick);
    _layer?.addStatusListener(_statusTick);
    _fallback?.addListener(_tick);
    _homeMorphFade?.addListener(_tick);
  }

  void _detach() {
    if (!_listening) return;
    _listening = false;
    _layer?.removeListener(_tick);
    _layer?.removeStatusListener(_statusTick);
    _fallback?.removeListener(_tick);
    _homeMorphFade?.removeListener(_tick);
  }

  void _tick() => notifyListeners();
  void _statusTick(AnimationStatus status) => notifyStatusListeners(status);

  @override
  void didStartListening() {
    _attach();
  }

  @override
  void didStopListening() {
    _detach();
  }

  @override
  double get value {
    final layer = _layer;
    final fallback = _fallback;
    if (layer == null) return fallback?.value ?? 1.0;
    final lv = layer.value.clamp(0.0, 1.0);
    if (lv <= 0.01 && layer.status != AnimationStatus.reverse) {
      _hasSettled = false;
    }
    if (lv >= 0.995) {
      _hasSettled = true;
      return fallback?.value ?? 1.0;
    }
    final morph = _homeMorphFade?.value ?? 1.0;
    if (morph <= 0.002) return 0.0;
    if (layer.status == AnimationStatus.reverse) {
      final revT = 1.0 - lv;
      final cEnd = (closeDelay + 0.93).clamp(0.0, 1.0);
      final closeAlpha =
          1.0 - Curves.easeOutCubic.transform(kitPhase(revT, closeDelay, cEnd));
      final closing = (closeAlpha * morph).clamp(0.0, 1.0).toDouble();
      if (_hasSettled) {
        return math.min(fallback?.value ?? 1.0, closing);
      }
      final end = (delay + 0.94).clamp(0.0, 1.0);
      final wave = kitPhase(lv, delay, end);
      return math.min(fallback?.value ?? 1.0, (wave * morph).clamp(0.0, 1.0));
    }
    // Pass linear phase progress on open so KitGlass.condenseOpen executes its
    // 2-stage reverse-engineered macOS 26 Tahoe optical curve undistorted.
    final end = (delay + 0.94).clamp(0.0, 1.0);
    final wave = kitPhase(lv, delay, end);
    final current = (wave * morph).clamp(0.0, 1.0).toDouble();
    // Pre-warm floor 0.004 (> 0.002) ensures all 12 KitGlass BackdropFilter
    // subtrees mount on Frame 0 before forward() ticks, preventing mid-wave jank.
    return math.max(0.004, current);
  }

  @override
  AnimationStatus get status => _layer?.status ?? AnimationStatus.completed;
}

class _CcWaveItem extends StatefulWidget {
  const _CcWaveItem({
    required this.row,
    required this.child,
    this.col = 0,
  });

  final int row;
  final int col;
  final Widget child;

  @override
  State<_CcWaveItem> createState() => _CcWaveItemState();
}

class _CcWaveItemState extends State<_CcWaveItem> {
  late final _WaveRowFade _rowFade = _WaveRowFade(
    delay: _delay,
    closeDelay: _closeDelay,
  );

  double get _delay => (widget.row * 0.009 + widget.col * 0.003).clamp(0.0, 0.06);
  double get _closeDelay =>
      ((6 - widget.row).clamp(0, 6) * 0.008).clamp(0.0, 0.05);

  @override
  void dispose() {
    _rowFade._detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = _CcGlassScope.of(context);
    final layer = scope.layer;
    if (!scope.waveOpen || layer == null || KitMotion.reduced(context)) {
      return widget.child;
    }
    _rowFade.attach(
      layer: layer,
      fallback: scope.fade,
      homeMorphFade: scope.homeMorphFade,
      delay: _delay,
      closeDelay: _closeDelay,
    );
    return _CcGlassScope(
      floating: scope.floating,
      blur: scope.blur,
      fade: _rowFade,
      layer: scope.layer,
      homeMorphFade: scope.homeMorphFade,
      waveOpen: scope.waveOpen,
      contrast: scope.contrast,
      sliderReading: scope.sliderReading,
      child: widget.child,
    );
  }
}

class _ControlCenterPanelState extends ConsumerState<ControlCenterPanel>
    with SingleTickerProviderStateMixin {
  /// The page the panel is heading for; empty is the grid.
  String _page = '';

  /// The detail page on screen, kept while it shrinks back into its tile.
  String _shown = '';
  bool _editing = false;

  /// Always true so floating modules share one BackdropGroup from frame 0
  /// without a post-settle opacity/rim flash.
  final bool _settled = true;

  /// One spring carries a detail page out of its tile and back: the frame,
  /// its corners, the hand-over between the two faces and the panel's height
  /// all read this value, so they cannot come apart. A new target keeps the
  /// velocity, so turning back half way does not jump.
  late final KitSpring _grow = KitSpring(0, _plainGrow);
  late final KitSprings _springs = KitSprings(this, <KitSpring>[_grow])
    ..onRest = _rested;
  late final _FadeValue _homeFade = _FadeValue(1.0);
  late final _FadeValue _homeMorphFade = _FadeValue(1.0);
  late final _FadeValue _detailShellFade = _FadeValue(0.0);
  late final _FadeValue _detailFade = _FadeValue(0.0);
  Animation<double>? _layerAnim;

  /// Denial lets the page pass its size by a hair; the other look lands
  /// without overshoot.
  static const KitSpringTuning _liquidGrow = KitSpringTuning(380, 0.88);
  static const KitSpringTuning _plainGrow = KitSpringTuning(322, 1);

  /// A look whose transitions run brisker than written takes its own popup
  /// spring for the page as well, and lands as dead-beat as its popups do.
  static KitSpringTuning _growTuning(KitStyle style) => style.liquid
      ? _liquidGrow
      : style.pace > 1
      ? style.panelGrow
      : _plainGrow;

  final GlobalKey _morphKey = GlobalKey();
  final Map<String, GlobalKey> _tileKeys = <String, GlobalKey>{};
  Rect? _from;
  double _fromRadius = 0;

  /// Its own scope, so Tab and the arrows stay inside the panel. Keys it
  /// does not use, Escape above all, still travel up to the layer.
  final FocusScopeNode _root = FocusScopeNode(debugLabel: 'control centre');
  final FocusNode _detailFocus = FocusNode(
    debugLabel: 'control centre detail',
    skipTraversal: true,
  );

  /// The tile a detail page was opened from with the keyboard, which takes
  /// the focus back when the page closes.
  FocusNode? _opener;
  ValueChanged<bool Function()?>? _intercept;

  /// Tab walks the controls and the arrows jump to the nearest one that
  /// way. A control that uses a key itself (a slider its arrows, a text
  /// field everything) has already taken it by the time it gets here.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final focus = FocusManager.instance.primaryFocus;
    final at = focus?.context;
    if (focus == null || at == null) return KeyEventResult.ignored;
    final editingText =
        at.widget is EditableText ||
        at.findAncestorWidgetOfExactType<EditableText>() != null;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.tab) {
      keyboardInput.value = true;
      HardwareKeyboard.instance.isShiftPressed
          ? focus.previousFocus()
          : focus.nextFocus();
      return KeyEventResult.handled;
    }
    final direction = key == LogicalKeyboardKey.arrowLeft
        ? TraversalDirection.left
        : key == LogicalKeyboardKey.arrowRight
        ? TraversalDirection.right
        : key == LogicalKeyboardKey.arrowUp
        ? TraversalDirection.up
        : key == LogicalKeyboardKey.arrowDown
        ? TraversalDirection.down
        : null;
    if (direction == null) return KeyEventResult.ignored;
    if (editingText &&
        (direction == TraversalDirection.left ||
            direction == TraversalDirection.right)) {
      return KeyEventResult.ignored;
    }
    keyboardInput.value = true;
    if (!focus.focusInDirection(direction)) {
      if (direction == TraversalDirection.down) {
        focus.nextFocus();
      } else if (direction == TraversalDirection.up) {
        focus.previousFocus();
      }
    }
    return KeyEventResult.handled;
  }

  ShellServices get services => widget.services;

  void _onTrayNames() {
    if (!mounted) return;
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    if (settings.showTray &&
        settings.trayFoldInForce == BarTrayFold.controlCenter) {
      setState(() {});
    }
  }

  static bool _extraBuiltinTilesRegistered = false;

  static void _ensureExtraBuiltinTiles() {
    if (_extraBuiltinTilesRegistered) return;
    _extraBuiltinTilesRegistered = true;
    if (kitTileRegistry.byId('shortcuts') == null) {
      kitTileRegistry.register(
        const KitTileSpec(
          id: 'shortcuts',
          title: 'Shortcuts',
          description: 'Searchable compositor keybindings cheat-sheet',
          iconName: 'keyboard',
          category: KitTileCategory.utilities,
          supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
          defaultSize: KitTileSize.s1x1,
          hasDetailPage: true,
        ),
      );
    }
    if (kitTileRegistry.byId('vitals') == null) {
      kitTileRegistry.register(
        const KitTileSpec(
          id: 'vitals',
          title: 'System Vitals',
          description: 'CPU, GPU, RAM, network and thermal monitor',
          iconName: 'cpu',
          category: KitTileCategory.system,
          supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
          defaultSize: KitTileSize.s2x1,
          hasDetailPage: true,
        ),
      );
    }
  }

  void _onTileRegistryChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _ensureExtraBuiltinTiles();
    NightLight.sync();
    _springs.addListener(_syncFade);
    debugCommand.addListener(_debug);
    trayNames.addListener(_onTrayNames);
    kitTileRegistry.addListener(_onTileRegistryChanged);
    kitModules.addListener(_onTileRegistryChanged);
    // The keys land here first, so Tab and the arrows have somewhere to
    // start from; Escape still travels up to the layer.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _root.requestFocus();
    });
  }

  void _syncFade() {
    final layer = _layerAnim;
    final layerAlpha = layer == null
        ? 1.0
        : (layer.status == AnimationStatus.reverse
                  ? Curves.easeOut
                  : Curves.easeOutCubic)
              .transform(layer.value.clamp(0.0, 1.0));
    final homeFactor = _shown.isEmpty
        ? 1.0
        : KitMorph.floatingHomeOpacity(_grow.value);
    final detailShellFactor = _shown.isEmpty
        ? 0.0
        : KitMorph.floatingDetailShellOpacity(_grow.value);
    final detailFactor = _shown.isEmpty
        ? 0.0
        : KitMorph.floatingDetailOpacity(_grow.value);
    final rawHome = layerAlpha * homeFactor;
    final rawShell = layerAlpha * detailShellFactor;
    // Keep floating BackdropFilter subtrees pre-warmed (alpha = 0.004, zero
    // visible pixels) while a detail page is mounted so neither opening nor
    // returning stalls mid-spring inflating 12 BackdropFilters in one frame.
    final prewarm = _shown.isNotEmpty && layerAlpha > 0.008;
    _homeMorphFade.setValue(prewarm && homeFactor < 0.004 ? 0.004 : homeFactor);
    _homeFade.setValue(prewarm && rawHome < 0.004 ? 0.004 : rawHome);
    _detailShellFade.setValue(prewarm && rawShell < 0.004 ? 0.004 : rawShell);
    _detailFade.setValue(layerAlpha * detailFactor);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final layer = context.dependOnInheritedWidgetOfExactType<KitLayer>();
    if (layer?.animation != _layerAnim) {
      _layerAnim?.removeListener(_syncFade);
      _layerAnim = layer?.animation;
      _layerAnim?.addListener(_syncFade);
    }
    _syncFade();
    final hook = layer?.interceptBack;
    if (hook != _intercept) {
      _intercept?.call(null);
      _intercept = hook;
    }
    hook?.call(_back);
  }

  @override
  void dispose() {
    closeKitDialog(controlGalleryDialogKey);
    _intercept?.call(null);
    _layerAnim?.removeListener(_syncFade);
    _springs.removeListener(_syncFade);
    debugCommand.removeListener(_debug);
    trayNames.removeListener(_onTrayNames);
    kitTileRegistry.removeListener(_onTileRegistryChanged);
    kitModules.removeListener(_onTileRegistryChanged);
    _springs.dispose();
    _root.dispose();
    _detailFocus.dispose();
    super.dispose();
  }

  void _debug() {
    final words = debugWords();
    if (words.length < 2) return;
    if (words.first == 'ccpage') {
      final editing = words[1] == 'edit';
      _go(editing || words[1] == 'home' ? '' : words[1]);
      setState(() => _editing = editing);
      return;
    }
    if (words.first == 'cckey') {
      keyboardInput.value = true;
      final focus = FocusManager.instance.primaryFocus ?? _root;
      switch (words[1]) {
        case 'tab':
          focus.nextFocus();
        case 'shift-tab':
          focus.previousFocus();
        case 'right':
          focus.focusInDirection(TraversalDirection.right);
        case 'left':
          focus.focusInDirection(TraversalDirection.left);
        case 'up':
          if (!focus.focusInDirection(TraversalDirection.up)) {
            focus.previousFocus();
          }
        case 'down':
          if (!focus.focusInDirection(TraversalDirection.down)) {
            focus.nextFocus();
          }
        case 'enter':
          final ctx = FocusManager.instance.primaryFocus?.context;
          if (ctx != null) Actions.maybeInvoke(ctx, const ActivateIntent());
        case 'esc':
          _back();
      }
    }
  }

  /// Escape and a press outside come here before they close the panel: a
  /// detail page goes back to the grid first, an edit ends first, and only a
  /// panel at rest lets the layer close it.
  bool _back() {
    final step = panelBackStep(detail: _page.isNotEmpty, editing: _editing);
    switch (step) {
      case PanelBackStep.leaveDetail:
        _go('');
      case PanelBackStep.endEditing:
        setState(() => _editing = false);
      case PanelBackStep.close:
        return false;
    }
    return true;
  }

  /// Where the tile [id] sits in the panel, for its page to grow out of.
  void _measure(String id) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final tile = _tileKeys[id]?.currentContext?.findRenderObject();
    final panel = _morphKey.currentContext?.findRenderObject();
    if (tile is RenderBox && panel is RenderBox && tile.hasSize) {
      _from = tile.localToGlobal(Offset.zero, ancestor: panel) & tile.size;
      _fromRadius = (id == 'sound' || id == 'display')
          ? style.corner(_C.sliderRadius)
          : style.pill(tile.size.height);
    } else {
      _from = null;
      _fromRadius = style.outer(theme, BarTokens.popoverRadius);
    }
  }

  void _go(String page) {
    if (page == _page) return;
    final keys = keyboardInput.value;
    if (page.isNotEmpty) {
      // Measure whenever the target tile is mounted (even mid-return), falling
      // back to panel origin only when switching directly between detail pages.
      if (_tileKeys[page]?.currentContext != null || _shown.isEmpty) {
        _measure(page);
      }
      _opener = keys ? FocusManager.instance.primaryFocus : null;
    }
    setState(() {
      _page = page;
      if (page.isNotEmpty) _shown = page;
    });
    _grow
      ..tune(_growTuning(KitStyle.of(context)))
      ..target = page.isEmpty ? 0 : 1;
    _springs.kick(reduceMotion: KitMotion.reduced(context));
    _syncFade();
    // Focus follows only someone who is using the keys; a pointer leaves it
    // where it was and no ring appears.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_page.isEmpty) {
        final opener = _opener;
        _opener = null;
        if (keys && opener != null && opener.context != null) {
          opener.requestFocus();
        }
      } else if (keys) {
        _detailFocus.traversalDescendants.firstOrNull?.requestFocus();
      }
    });
  }

  void _rested() {
    if (_grow.target == 0 && _shown.isNotEmpty && mounted) {
      setState(() => _shown = '');
      _syncFade();
    }
  }

  @override
  Widget build(BuildContext context) {
    final outerTheme = context.shellTheme;
    final style = KitStyle.of(context);
    final archetype = style.archetype;
    final isTaskbarDenial =
        kitBarModeInForce == KitBarMode.hidden &&
        archetype == KitShellArchetype.denial;
    final floating =
        !isTaskbarDenial && archetype.usesFloatingControlCenter(style.panelStyle);
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final tahoeDarkInk =
        floating && _ccUsesTahoeDarkInk(context, settings.ccGlassContrast);
    final effectiveTheme = tahoeDarkInk
        ? outerTheme.copyWith(
            colors: _tahoeDarkColors,
            glass: outerTheme.glass.copyWith(
              appearance: ShellGlassAppearance.dark,
            ),
          )
        : outerTheme;
    return ShellTheme(
      data: effectiveTheme,
      child: DefaultTextStyle.merge(
        style: TextStyle(
          color: identical(effectiveTheme, outerTheme)
              ? null
              : effectiveTheme.colors.textPrimary,
          shadows: tahoeDarkInk
              ? const <Shadow>[
                  Shadow(
                    color: Color(0x3a000000),
                    blurRadius: 3.5,
                    offset: Offset(0, 0.5),
                  ),
                ]
              : null,
        ),
        child: Builder(
          builder: (context) => _buildContent(
            context,
            style: style,
            archetype: archetype,
            floating: floating,
            settings: settings,
          ),
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context, {
    required KitStyle style,
    required KitShellArchetype archetype,
    required bool floating,
    required BarSettings settings,
  }) {
    final theme = context.shellTheme;
    final useCustomShell = archetype.usesCustomControlCenter;
    final width = archetype.controlCenterWidth;
    final ink = theme.colors.textPrimary;
    void openSettingsFor([String? page]) {
      final onPage = widget.onSettingsPage;
      if (onPage != null) {
        onPage(page);
      } else {
        widget.onSettings();
      }
    }

    final Widget? rawDetail = switch (_shown) {
      'wifi' => WifiPopover(
        onBack: () => _go(''),
        onJoin: widget.onJoinNetwork,
        onSettings: () => openSettingsFor(KitSystemSettingsPages.wifi),
      ),
      'bluetooth' => BluetoothPopover(
        onBack: () => _go(''),
        onSettings: () => openSettingsFor(KitSystemSettingsPages.bluetooth),
      ),
      'display' => DisplayPopover(
        output: widget.output,
        onBack: () => _go(''),
        onSettings: () => openSettingsFor(KitSystemSettingsPages.displays),
      ),
      'sound' => SoundPopover(
        services: services,
        onBack: () => _go(''),
        onSettings: () => openSettingsFor(KitSystemSettingsPages.sound),
      ),
      'timer' => _TimerPage(onBack: () => _go('')),
      'caffeine' => CaffeinePopover(
        onBack: () => _go(''),
        onClose: widget.onClose,
      ),
      'powermode' => PowerModePopover(onBack: () => _go('')),
      'clipboard' => ClipboardRichPopover(
        maxItems: settings.clipboardLimit,
        onBack: () => _go(''),
        onClose: widget.onClose,
      ),
      'input' => _InputTouchpadPage(onBack: () => _go('')),
      'shortcuts' => ShortcutsPopover(onBack: () => _go('')),
      'vitals' => SystemVitalsPopover(
        services: services,
        onBack: () => _go(''),
        onOpenSettings: () => openSettingsFor(),
      ),
      _ => null,
    };
    // In floating mode there is no outer KitCard, so the detail card owns a
    // morphing KitGlass shell that expands cleanly from the tapped tile while
    // foreground controls fade in inside it without relayout or shadow clip.
    final double detailRadius = style.outer(theme, BarTokens.popoverRadius);
    final Widget? detail = rawDetail == null
        ? null
        : floating
        ? FadeTransition(opacity: _detailFade, child: rawDetail)
        : rawDetail;
    final Widget homeBody = useCustomShell
        ? ShellControlCenterView(
            archetype: archetype,
            services: services,
            output: widget.output,
            tileKeys: _tileKeys,
            onOpenPage: _go,
            onJoinNetwork: widget.onJoinNetwork,
            onSettings: widget.onSettings,
            onSettingsPage: widget.onSettingsPage,
            onConfirmPower: widget.onConfirmPower,
            onClose: widget.onClose,
          )
        : _grid(context);
    final home = KeyedSubtree(
      key: const ValueKey<String>('home'),
      child: ExcludeFocus(
        excluding: _page.isNotEmpty,
        // Only stagger tiles in Cascade mode; Glass Dissolve / Soft Bloom /
        // Spring / Instant materialize all modules together in sync.
        child: settings.ccOpenMotion == BarCcOpenMotion.cascade
            ? KitEntrance(fade: !floating, child: homeBody)
            : homeBody,
      ),
    );
    final page = detail == null
        ? null
        : RepaintBoundary(
            key: ValueKey<String>(_shown),
            child: Focus(
              focusNode: _detailFocus,
              skipTraversal: true,
              child: detail,
            ),
          );
    Widget content = SizedBox(
      width: width,
      child: FocusScope(
        node: _root,
        onKeyEvent: _onKey,
        child: FocusTraversalGroup(
          child: AnimatedBuilder(
            animation: _springs,
            builder: (context, _) {
              final double shellRadius = lerpDouble(
                _fromRadius,
                detailRadius,
                _grow.value.clamp(0.0, 1.0),
              )!;
              return archetype == KitShellArchetype.cutefish
                  ? KitSlidePager(
                      progress: _grow.value,
                      home: home,
                      detail: page,
                    )
                  : KitMorph(
                      key: _morphKey,
                      progress: _grow.value,
                      settled: !_springs.moving,
                      fadeChildren: !floating,
                      anchorDetailToTile: switch (settings.ccDetailLayout) {
                        BarCcDetailLayout.compactPopover => true,
                        BarCcDetailLayout.fullPanel => false,
                        BarCcDetailLayout.followLook => floating,
                      },
                      from: _from,
                      fromRadius: _fromRadius,
                      toRadius: floating
                          ? detailRadius
                          : BarTokens.popoverRadius * style.cornerScale,
                      plate: floating
                          ? const Color(0x00000000)
                          : ink.withValues(alpha: 0.07),
                      rim: floating
                          ? const Color(0x00000000)
                          : style.flat
                          ? theme.colors.hairline
                          : ink.withValues(alpha: 0.08),
                      home: home,
                      detail: page,
                      detailShell: floating && page != null
                          ? KitGlass(
                              material: _ccFloatingMaterial(
                                context,
                                settings.ccGlassContrast,
                              ),
                              tier: KitTier.popover,
                              radius: shellRadius,
                              blurScale: KitMorph.floatingDetailShellBlurScale(
                                _grow.value,
                              ),
                              grouped: false,
                              blur: _settled,
                              fade: _detailShellFade,
                            )
                          : null,
                    );
            },
          ),
        ),
      ),
    );
    final waveOpen = floating && settings.ccOpenMotion == BarCcOpenMotion.dissolve;
    return _CcGlassScope(
      floating: floating,
      blur: _settled,
      fade: floating ? _homeFade : null,
      layer: floating ? _layerAnim : null,
      homeMorphFade: floating ? _homeMorphFade : null,
      waveOpen: waveOpen,
      morphing: _shown.isNotEmpty,
      contrast: settings.ccGlassContrast,
      sliderReading: settings.ccSliderReading,
      child: content,
    );
  }

  static IconData _tileIconFor(KitTileSpec spec) =>
      barIconForName(spec.iconName, fallback: BarIcons.squareGrid);

  List<TileChoice> _allTileChoices(
    BuildContext context,
    Map<String, KitCustomTileDef> customById,
  ) {
    final seen = <String>{};
    final out = <TileChoice>[];
    for (final spec in kitTileRegistry.all) {
      if (spec.isCustom || !seen.add(spec.id)) continue;
      out.add(
        TileChoice(
          id: spec.id,
          icon: _tileIconFor(spec),
          label: context.tr(spec.title),
        ),
      );
    }
    for (final def in customById.values) {
      if (!seen.add(def.id)) continue;
      out.add(
        TileChoice(
          id: def.id,
          icon: barIconForName(
            def.iconName,
            fallback: def.kind == KitCustomTileKind.shortcut
                ? BarIcons.playFill
                : BarIcons.boltFill,
          ),
          label: def.title,
        ),
      );
    }
    return out;
  }

  void _saveControls(List<String> controls) => ref
      .read(barSettingsProvider.notifier)
      .save((s) => s.copyWith(controls: controls));

  void _saveCustomTile(KitCustomTileDef def, {required bool addToGrid}) {
    ref.read(barSettingsProvider.notifier).save((s) {
      final list = <Map<String, Object?>>[];
      var replaced = false;
      for (final raw in s.ccCustomTiles) {
        final parsed = KitCustomTileDef.fromJson(raw);
        if (parsed != null && parsed.id == def.id) {
          list.add(def.toJson());
          replaced = true;
        } else {
          list.add(raw);
        }
      }
      if (!replaced) list.add(def.toJson());
      final nextControls = addToGrid && !s.controls.contains(def.id)
          ? <String>[...s.controls, def.id]
          : s.controls;
      final sizes = parseTileSizes(s.tileSizes);
      sizes['cc.${def.id}'] = TileSize(def.defaultSize.w, def.defaultSize.h);
      return s.copyWith(
        ccCustomTiles: list,
        controls: nextControls,
        tileSizes: writeTileSizes(sizes),
      );
    });
  }

  void _deleteCustomTile(String id) {
    ref.read(barSettingsProvider.notifier).save((s) {
      final list = <Map<String, Object?>>[
        for (final raw in s.ccCustomTiles)
          if (KitCustomTileDef.fromJson(raw)?.id != id) raw,
      ];
      return s.copyWith(
        ccCustomTiles: list,
        controls: <String>[
          for (final c in s.controls)
            if (c != id) c,
        ],
      );
    });
  }

  void _openControlGallery() {
    showControlGalleryDialog(
      ref: ref,
      onAdd: (id) {
        final cur = ref.read(barSettingsProvider).value?.controls ??
            defaultControls;
        if (!cur.contains(id)) _saveControls(<String>[...cur, id]);
      },
      onRemove: (id) {
        final cur = ref.read(barSettingsProvider).value?.controls ??
            defaultControls;
        _saveControls(<String>[
          for (final other in cur)
            if (other != id) other,
        ]);
      },
      onResize: (id, size) =>
          _saveTileSize('cc.$id', TileSize(size.w, size.h)),
      onCreateCustom: () => _openCustomTileDialog(),
      onEditCustom: (def) => _openCustomTileDialog(existing: def),
      onDeleteCustom: _deleteCustomTile,
    );
  }

  void _openCustomTileDialog({KitCustomTileDef? existing}) {
    showKitDialog(
      ref: ref,
      width: 380,
      keyName: 'denial_topbar.custom_tile_editor',
      debugLabel: 'Custom control tile',
      builder: (context, close) => _CustomTileEditorDialog(
        existing: existing,
        onSave: (def) {
          _saveCustomTile(def, addToGrid: existing == null);
          close();
        },
        onDelete: existing == null
            ? null
            : () {
                _deleteCustomTile(existing.id);
                close();
              },
        onClose: close,
      ),
    );
  }

  void _saveTileSize(String key, TileSize next) => ref
      .read(barSettingsProvider.notifier)
      .save(
        (s) => s.copyWith(
          tileSizes: writeTileSizes(<String, TileSize>{
            ...parseTileSizes(s.tileSizes),
            key: next,
          }),
        ),
      );

  Tile? _tile(
    BuildContext context,
    String id, {
    required Map<String, TileSize> sizes,
    required Map<String, KitCustomTileDef> customById,
    BarSettings? settings,
    List<String> trayFolded = const <String>[],
  }) {
    final key = 'cc.$id';
    const toggleSizes = <TileSize>[TileSize(1, 1), TileSize(2, 1)];
    // A toggle is either a capsule with its name or a bare disc; the user
    // picks, and each kind knows how to draw itself as the other.
    Tile sized(
      TileSize natural,
      Widget child, {
      List<TileSize> supported = toggleSizes,
      ValueChanged<Rect>? onSecondaryTap,
    }) {
      final current = sizes[key] ?? natural;
      final clamped = supported.any((s) => s.w == current.w && s.h == current.h)
          ? current
          : natural;
      final idx = supported.indexWhere(
        (s) => s.w == clamped.w && s.h == clamped.h,
      );
      final next = supported[(idx + 1) % supported.length];
      return Tile(
        id: id,
        size: clamped,
        child: child,
        supportedSizes: supported,
        onResize: () => _saveTileSize(key, next),
        onResizeTo: (target) => _saveTileSize(key, target),
        onSecondaryTap: onSecondaryTap,
      );
    }

    final customDef = customById[id];
    final regSpec = kitTileRegistry.byId(id);
    final label = customDef != null
        ? customDef.title
        : context.tr(regSpec?.title ?? id);
    Widget fit(Widget control, TileSize natural) {
      final wide = (sizes[key] ?? natural).w > 1;
      if (control is _Capsule && !wide) {
        return _Round(
          icon: control.icon,
          on: control.on,
          colour: control.colour,
          onTap: control.onToggle,
        );
      }
      if (control is _Round && wide) {
        return _Capsule(
          icon: control.icon,
          on: control.on,
          colour: control.colour,
          title: label,
          detail: control.stateless
              ? ''
              : context.tr(control.on ? 'On' : 'Off'),
          onToggle: control.onTap,
        );
      }
      return control;
    }

    Tile capsule(Widget child) =>
        sized(const TileSize(2, 1), fit(child, const TileSize(2, 1)));
    Tile round(Widget child) =>
        sized(const TileSize(1, 1), fit(child, const TileSize(1, 1)));
    void act(VoidCallback action) {
      widget.onClose();
      action();
    }

    if (customDef != null) {
      final natural = TileSize(
        customDef.defaultSize.w,
        customDef.defaultSize.h,
      );
      final supported = <TileSize>[
        for (final s in customDef.supportedSizes)
          if (s.w <= 2 && s.h <= 1) TileSize(s.w, s.h),
      ];
      final effSupported = supported.isEmpty ? toggleSizes : supported;
      final wide = (sizes[key] ?? natural).w > 1;
      return sized(
        natural,
        _CustomControlTile(
          def: customDef,
          wide: wide,
          onClose: widget.onClose,
        ),
        supported: effSupported,
        onSecondaryTap: (_) => _openCustomTileDialog(existing: customDef),
      );
    }

    switch (id) {
      case 'wifi':
        return sized(
          const TileSize(2, 1),
          Consumer(
            builder: (context, ref, _) {
              final on = ref.watch(
                networkConnectivityProvider.select(
                  (state) => state.snapshot.wirelessEnabled,
                ),
              );
              final wifi = ref.watch(services.connectedWifi);
              return fit(
                _Capsule(
                  icon: on ? BarIcons.wifi : BarIcons.wifiSlash,
                  on: on,
                  title: 'Wi-Fi',
                  detail: !on
                      ? context.tr('Off')
                      : (wifi?.ssid ?? context.tr('Not Connected')),
                  onToggle: () => ref
                      .read(networkConnectivityProvider.notifier)
                      .setWirelessEnabled(!on),
                  onOpen: () => _go('wifi'),
                ),
                const TileSize(2, 1),
              );
            },
          ),
        );
      case 'bluetooth':
        return sized(
          const TileSize(2, 1),
          Consumer(
            builder: (context, ref, _) {
              final bt = ref.watch(
                bluetoothProvider.select((b) {
                  final names = <String>[
                    for (final device in b.devices)
                      if (device.connected) device.name,
                  ];
                  return (
                    available: b.available,
                    powered: b.powered,
                    connected: names.join(', '),
                  );
                }),
              );
              final on = bt.available && bt.powered;
              return fit(
                _Capsule(
                  icon: BarIcons.bluetooth,
                  on: on,
                  title: context.tr('Bluetooth'),
                  detail: !bt.available
                      ? context.tr('Unavailable')
                      : !on
                      ? context.tr('Off')
                      : bt.connected.isEmpty
                      ? context.tr('On')
                      : bt.connected,
                  onToggle: bt.available
                      ? () => ref.read(bluetoothProvider.notifier).togglePower()
                      : null,
                  onOpen: () => _go('bluetooth'),
                ),
                const TileSize(2, 1),
              );
            },
          ),
        );
      case 'media':
        return Tile(
          id: id,
          size: const TileSize(2, 2),
          child: _MediaTile(services: services),
        );
      case 'focus':
        return sized(
          const TileSize(2, 1),
          Consumer(
            builder: (context, ref, _) {
              final focus = ref.watch(
                desktopNotificationsProvider.select(
                  (state) => state.doNotDisturb,
                ),
              );
              return fit(
                _Capsule(
                  icon: BarIcons.moonFill,
                  on: focus,
                  colour: macPurple,
                  title: context.tr('Focus'),
                  detail: context.tr(focus ? 'On' : 'Off'),
                  onToggle: () => ref
                      .read(desktopNotificationsProvider.notifier)
                      .toggleDoNotDisturb(),
                ),
                const TileSize(2, 1),
              );
            },
          ),
        );
      case 'dark':
        return sized(
          const TileSize(1, 1),
          Consumer(
            builder: (context, ref, _) {
              final dark = ref.watch(
                shellSettingsProvider.select(kitSystemIsDark),
              );
              return fit(
                _Round(
                  icon: BarIcons.circleHalf,
                  on: dark,
                  colour: const Color(0xff636366),
                  onTap: () => setKitSystemDarkMode(ref, !dark),
                ),
                const TileSize(1, 1),
              );
            },
          ),
        );
      case 'night':
        return round(
          ValueListenableBuilder<bool>(
            valueListenable: NightLight.enabled,
            builder: (context, night, _) => fit(
              _Round(
                icon: night ? BarIcons.sunMaxFill : BarIcons.sunMax,
                on: night,
                colour: macOrange,
                onTap: NightLight.toggle,
              ),
              const TileSize(1, 1),
            ),
          ),
        );
      case 'screenshot':
        return round(
          _Round(
            icon: BarIcons.camera,
            on: false,
            stateless: true,
            onTap: () => act(
              () => ref.read(systemActionsServiceProvider).takeScreenshot(),
            ),
          ),
        );
      case 'power':
        return sized(
          const TileSize(1, 1),
          Consumer(
            builder: (context, ref, _) {
              final power = ref.watch(
                desktopPowerModesProvider.select(
                  (p) => (
                    available: p.systemAvailable,
                    profile: p.systemProfile,
                  ),
                ),
              );
              final saving = power.profile == PowerProfile.powerSave;
              final fast = power.profile == PowerProfile.performance;
              return fit(
                _Round(
                  icon: fast ? BarIcons.boltFill : BarIcons.bolt,
                  on: power.available && (saving || fast),
                  colour: saving ? macYellow : macBlue,
                  onTap: power.available
                      ? () => ref
                            .read(desktopPowerModesProvider.notifier)
                            .selectSystemProfile(
                              PowerProfile.next(power.profile),
                            )
                      : null,
                ),
                const TileSize(1, 1),
              );
            },
          ),
        );
      case 'recording':
        return sized(
          const TileSize(2, 1),
          Consumer(
            builder: (context, ref, _) {
              final rec = ref.watch(
                screenRecordingProvider.select(
                  (s) => (recording: s.recording, available: s.available),
                ),
              );
              return fit(
                _Capsule(
                  icon: BarIcons.circleFill,
                  on: rec.recording,
                  colour: macRed,
                  title: context.tr('Screen Recording'),
                  detail: context.tr(rec.recording ? 'On' : 'Off'),
                  onToggle: rec.available
                      ? () => act(
                          () => ref
                              .read(screenRecordingProvider.notifier)
                              .toggle(),
                        )
                      : null,
                ),
                const TileSize(2, 1),
              );
            },
          ),
        );
      case 'display':
        return Tile(
          id: id,
          size: const TileSize(4, 1),
          child: Consumer(
            builder: (context, ref, _) {
              final level = ref.watch(
                displayBrightnessProvider.select(
                  (state) => state.levels[widget.output.monitorId],
                ),
              );
              final brightness = ref.read(displayBrightnessProvider.notifier);
              return _SliderTile(
                label: context.tr('Display'),
                reading: level == null ? null : '${(level * 100).round()}%',
                // No level until the backlight has been read, and none at all
                // on a screen that has no backlight to set.
                value: level ?? 0,
                enabled: level != null,
                leading: BarIcons.sunMax,
                trailing: BarIcons.sunMaxFill,
                onOpen: () => _go('display'),
                onChanged: (value) => brightness.setLevel(widget.output, value),
                onChangeEnd: (value) =>
                    brightness.commitLevel(widget.output, value),
              );
            },
          ),
        );
      case 'sound':
        return Tile(
          id: id,
          size: const TileSize(4, 1),
          child: Consumer(
            builder: (context, ref, _) {
              final volume = ref.watch(services.volume);
              final audible = ref.watch(services.volumeAvailable);
              final headphones = ref.watch(
                audioDevicesProvider.select((state) {
                  final active = state.activeDevice;
                  return active != null &&
                      outputDeviceIcon(active) == BarIcons.headphones;
                }),
              );
              final style = KitStyle.of(context);
              final macHeadphonesDisc =
                  headphones &&
                  style.archetype == KitShellArchetype.macos &&
                  style.panelStyle == KitPanelStyle.floating;
              return _SliderTile(
                label: context.tr('Sound'),
                reading: audible ? '${(volume * 100).round()}%' : null,
                value: volume,
                enabled: audible,
                leading: volume <= 0.001
                    ? BarIcons.speakerSlashFill
                    : (headphones ? BarIcons.headphones : BarIcons.speaker1Fill),
                trailingWidget: Pressable(
                  onTap: () => _go('sound'),
                  scale: Pressable.small,
                  wash: true,
                  darken: true,
                  shape: style.disc(26),
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      borderRadius: style.disc(26),
                      color: macHeadphonesDisc
                          ? const Color(0xffffffff)
                          : context.shellTheme.colors.textPrimary.withValues(
                              alpha: 0.14,
                            ),
                    ),
                    child: BarGlyph(
                      BarIcons.speaker3Fill,
                      size: 13.5,
                      color: macHeadphonesDisc
                          ? style.accent(context.shellTheme)
                          : context.shellTheme.colors.textPrimary,
                    ),
                  ),
                ),
                onOpen: () => _go('sound'),
                onChangeStart: services.beginVolumeInteraction,
                onChanged: services.setVolume,
                onChangeEnd: services.commitVolume,
              );
            },
          ),
        );
      case 'battery':
        final hasBattery = ref.watch(
          services.battery.select((b) => b.capacity != null),
        );
        if (!hasBattery) return null;
        return sized(
          const TileSize(2, 1),
          Consumer(
            builder: (context, ref, _) {
              final battery = ref.watch(services.battery);
              final plugged =
                  battery.charging ||
                  ref.watch(
                    upowerProvider.select(
                      (state) => state.snapshot?.onBattery == false,
                    ),
                  );
              return fit(
                _Capsule(
                  icon: plugged ? BarIcons.boltFill : BarIcons.batteryFull,
                  on: plugged,
                  colour: macGreen,
                  title: context.tr('Battery'),
                  detail: plugged
                      ? '${battery.capacity}% · ${context.tr('Charging')}'
                      : '${battery.capacity}%',
                  onToggle: widget.onSettings,
                ),
                const TileSize(2, 1),
              );
            },
          ),
        );
      case 'timer':
        return capsule(
          _TimerWatch(
            builder: (context, now) => fit(
              _Capsule(
                icon: BarIcons.timer,
                on: islandTimer.active,
                colour: macOrange,
                title: context.tr('Timer'),
                detail: islandTimer.active
                    ? clockSpan(islandTimer.remaining(now))
                    : context.tr('Off'),
                ticking: islandTimer.active,
                onToggle: () => islandTimer.active
                    ? islandTimer.cancel()
                    : islandTimer.start(const Duration(minutes: 5), now),
                onOpen: () => _go('timer'),
              ),
              const TileSize(2, 1),
            ),
          ),
        );
      case 'lock':
        return round(
          _Round(
            icon: BarIcons.lockFill,
            on: false,
            stateless: true,
            onTap: () => act(
              () => ref
                  .read(sessionPowerProvider.notifier)
                  .request(SessionPowerAction.lock),
            ),
          ),
        );
      case 'desktop':
        final currentSize = sizes[key] ?? const TileSize(1, 1);
        final isSquare = currentSize.w == 2 && currentSize.h == 2;
        return sized(
          const TileSize(1, 1),
          Consumer(
            builder: (context, ref, _) {
              final active = ref.watch(services.desktopVisible);
              return isSquare
                  ? _LargeActionTile(
                      icon: BarIcons.desktopcomputer,
                      label: label,
                      on: active,
                      onTap: () => act(services.toggleDesktop),
                    )
                  : fit(
                      _Round(
                        icon: BarIcons.desktopcomputer,
                        on: active,
                        onTap: () => act(services.toggleDesktop),
                      ),
                      const TileSize(1, 1),
                    );
            },
          ),
          supported: const <TileSize>[
            TileSize(1, 1),
            TileSize(2, 1),
            TileSize(2, 2),
          ],
        );
      case 'session':
        final showPower =
            settings?.ccShowPowerRow ?? KitStyle.of(context).ccShowPowerRow;
        if (!showPower) return null;
        return Tile(
          id: id,
          size: const TileSize(4, 1),
          child: _PowerRow(
            onSleep: () => widget.onClose(),
            confirm: (action) {
              widget.onClose();
              widget.onConfirmPower(action);
            },
            request: (action) {
              widget.onClose();
              ref.read(sessionPowerProvider.notifier).request(action);
            },
            immediate: (action) async {
              widget.onClose();
              final p = ref.read(sessionPowerProvider.notifier);
              await p.request(action);
              await p.confirm();
            },
          ),
        );
      case 'tray':
        if (trayFolded.isEmpty || settings == null) return null;
        return Tile(
          id: id,
          size: const TileSize(4, 1),
          child: _TrayShelf(
            services: widget.services,
            settings: settings,
            itemIds: trayFolded,
          ),
        );
      case 'search':
        return round(
          _Round(
            icon: BarIcons.search,
            on: false,
            stateless: true,
            onTap: () => act(
              () => KitRequests.triggerSearch(
                fallback: services.toggleLauncher,
                monitorId: widget.output.monitorId,
              ),
            ),
          ),
        );
      case 'settings':
        return round(
          _Round(
            icon: BarIcons.gear,
            on: false,
            stateless: true,
            onTap: widget.onSettings,
          ),
        );
      case 'caffeine':
        return sized(
          const TileSize(2, 1),
          Consumer(
            builder: (context, ref, _) {
              final caf = ref.watch(caffeineProvider);
              return fit(
                _Capsule(
                  icon: BarIcons.boltFill,
                  on: caf.active,
                  colour: macOrange,
                  title: context.tr('Caffeine'),
                  detail: caf.active
                      ? (caf.isTimed
                            ? caf.formattedRemaining
                            : context.tr('Keep Awake'))
                      : context.tr('Off'),
                  ticking: caf.isTimed,
                  onToggle: caf.busy
                      ? null
                      : () => unawaited(
                          ref.read(caffeineProvider.notifier).toggle(),
                        ),
                  onOpen: () => _go('caffeine'),
                ),
                const TileSize(2, 1),
              );
            },
          ),
        );
      case 'powermode':
        return sized(
          const TileSize(2, 1),
          Consumer(
            builder: (context, ref, _) {
              final power = ref.watch(desktopPowerModesProvider);
              final profile = power.systemProfile;
              final detail = !power.systemAvailable
                  ? context.tr('Unavailable')
                  : switch (profile) {
                      PowerProfile.powerSave => context.tr('Low Power'),
                      PowerProfile.performance => context.tr('Performance'),
                      _ => context.tr('Balanced'),
                    };
              final active =
                  power.systemAvailable && profile != PowerProfile.balanced;
              return fit(
                _Capsule(
                  icon: profile == PowerProfile.performance
                      ? BarIcons.boltFill
                      : BarIcons.bolt,
                  on: active,
                  colour: profile == PowerProfile.powerSave
                      ? macGreen
                      : macOrange,
                  title: context.tr('Power Profile'),
                  detail: detail,
                  onToggle: power.systemAvailable
                      ? () => unawaited(
                          ref
                              .read(desktopPowerModesProvider.notifier)
                              .selectSystemProfile(PowerProfile.next(profile)),
                        )
                      : null,
                  onOpen: () => _go('powermode'),
                ),
                const TileSize(2, 1),
              );
            },
          ),
        );
      case 'colorpicker':
        return round(
          _Round(
            icon: BarIcons.paintbrushFill,
            on: false,
            stateless: true,
            onTap: () => act(() => unawaited(ScreenTools.pickColor())),
          ),
        );
      case 'clipboard':
        return sized(
          const TileSize(1, 1),
          Consumer(
            builder: (context, ref, _) {
              final count = ref.watch(
                barClipboardProvider.select((s) => s.entries.length),
              );
              return fit(
                _Capsule(
                  icon: BarIcons.clipboard,
                  on: false,
                  title: context.tr('Clipboard'),
                  detail: count > 0 ? '$count' : context.tr('Empty'),
                  onToggle: () => _go('clipboard'),
                  onOpen: () => _go('clipboard'),
                ),
                const TileSize(1, 1),
              );
            },
          ),
        );
      case 'wallpaper':
        return round(
          _Round(
            icon: BarIcons.rectangleStack,
            on: false,
            stateless: true,
            onTap: () => act(
              () => unawaited(
                ref.read(denialBridgeProvider).openWallpaperSelector(),
              ),
            ),
          ),
        );
      case 'rotateLock':
        return sized(
          const TileSize(1, 1),
          Consumer(
            builder: (context, ref, _) {
              final rot = ref.watch(rotationLockProvider);
              return fit(
                _Round(
                  icon: BarIcons.lockFill,
                  on: rot.locked,
                  colour: macBlue,
                  onTap: rot.supported && !rot.busy
                      ? () => unawaited(
                          ref.read(rotationLockProvider.notifier).toggle(),
                        )
                      : null,
                ),
                const TileSize(1, 1),
              );
            },
          ),
        );
      case 'input':
        return sized(
          const TileSize(2, 1),
          Consumer(
            builder: (context, ref, _) {
              final input = ref.watch(inputDeviceCapabilitiesProvider);
              final caps = input.capabilities;
              final detail = !caps.hasTouchpad
                  ? context.tr('Unavailable')
                  : '${caps.tapToClickEnabled ? context.tr('Tap') : context.tr('Click')} · ${caps.naturalScrollEnabled ? context.tr('Natural') : context.tr('Standard')}';
              return fit(
                _Capsule(
                  icon: BarIcons.sliderHorizontal3,
                  on: caps.hasTouchpad &&
                      (caps.tapToClickEnabled || caps.naturalScrollEnabled),
                  colour: macBlue,
                  title: context.tr('Touchpad'),
                  detail: detail,
                  onToggle: caps.hasTouchpad && !input.busy
                      ? () => ref
                            .read(inputDeviceCapabilitiesProvider.notifier)
                            .setTapToClick(!caps.tapToClickEnabled)
                      : null,
                  onOpen: () => _go('input'),
                ),
                const TileSize(2, 1),
              );
            },
          ),
        );
      case 'shortcuts':
        return sized(
          const TileSize(1, 1),
          fit(
            _Capsule(
              icon: BarIcons.capslock,
              on: false,
              title: context.tr('Shortcuts'),
              detail: context.tr('Cheat Sheet'),
              onToggle: () => _go('shortcuts'),
              onOpen: () => _go('shortcuts'),
            ),
            const TileSize(1, 1),
          ),
        );
      case 'vitals':
        return sized(
          const TileSize(2, 1),
          Consumer(
            builder: (context, ref, _) {
              final cpu = ref.watch(services.cpu).current;
              final detail = cpu == null
                  ? context.tr('Monitor')
                  : 'CPU ${(cpu * 100).round()}%';
              return fit(
                _Capsule(
                  icon: BarIcons.cpu,
                  on: (cpu ?? 0) > 0.8,
                  colour: (cpu ?? 0) > 0.8 ? macRed : macBlue,
                  title: context.tr('System Vitals'),
                  detail: detail,
                  onToggle: () => _go('vitals'),
                  onOpen: () => _go('vitals'),
                ),
                const TileSize(2, 1),
              );
            },
          ),
        );
    }
    final modSpec = kitModules.byId(id);
    if (modSpec != null) {
      final natural = TileSize(modSpec.tileSize.w, modSpec.tileSize.h);
      const supported = <TileSize>[
        TileSize(1, 1),
        TileSize(2, 1),
        TileSize(2, 2),
        TileSize(4, 1),
        TileSize(4, 2),
      ];
      return sized(
        natural,
        _Tile(
          radius: KitStyle.of(context).corner(22),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: KitModRenderer(
              spec: modSpec,
              host: KitModHost.controlCenter,
            ),
          ),
        ),
        supported: supported,
      );
    }
    if (regSpec != null) {
      return round(
        _Round(
          icon: _tileIconFor(regSpec),
          on: false,
          stateless: true,
          onTap: regSpec.hasDetailPage ? () => _go(regSpec.id) : null,
        ),
      );
    }
    return null;
  }

  Widget _grid(BuildContext context) {
    final theme = context.shellTheme;
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final customById = <String, KitCustomTileDef>{};
    for (final raw in settings.ccCustomTiles) {
      final def = KitCustomTileDef.fromJson(raw);
      if (def != null) customById[def.id] = def;
    }
    final order = settings.controls;
    final wantsTray =
        settings.showTray &&
        settings.trayFoldInForce == BarTrayFold.controlCenter;
    final trayVisible = wantsTray && ref.watch(widget.services.trayVisible);
    final trayIds = wantsTray && trayVisible
        ? ref.watch(widget.services.trayItemIds)
        : const <String>[];
    if (trayIds.isNotEmpty) trayNames.resolve(trayIds);
    final trayFolded = trayIds.isNotEmpty
        ? partitionTrayIds(
            trayIds,
            settings: settings,
            resolveKey: (id) => trayNames.of(id).key,
            usageCounts: trayUsage.counts,
          ).folded
        : const <String>[];
    final floating = _CcGlassScope.of(context).floating;
    final effectiveOrder = <String>[
      ...order,
      if (trayFolded.isNotEmpty && !order.contains('tray')) 'tray',
    ];
    final tileSizes = parseTileSizes(settings.tileSizes);
    final tiles = <Tile>[
      for (final id in effectiveOrder)
        if (_tile(
              context,
              id,
              sizes: tileSizes,
              customById: customById,
              settings: settings,
              trayFolded: trayFolded,
            )
            case final tile?)
          // Keyed so a detail page can find the tile it grows out of.
          Tile(
            id: tile.id,
            size: tile.size,
            onResize: tile.onResize,
            supportedSizes: tile.supportedSizes,
            onResizeTo: tile.onResizeTo,
            onSecondaryTap: tile.onSecondaryTap,
            child: KeyedSubtree(
              key: _tileKeys.putIfAbsent(id, GlobalKey.new),
              child: tile.child,
            ),
          ),
    ];
    final batteryAvailable = _editing
        ? ref.watch(services.battery).capacity != null
        : false;
    final spare = _editing
        ? <TileChoice>[
            for (final choice in _allTileChoices(context, customById))
              if (!order.contains(choice.id) &&
                  (choice.id != 'battery' || batteryAvailable))
                choice,
          ]
        : const <TileChoice>[];
    final density = KitStyle.of(context).density.clamp(0.75, 1.35);
    final basePad = floating ? 6.0 * density : _C.inset * density;
    final pad = _editing ? math.max(8.0, basePad) : basePad;
    final gap = _C.gap * density;
    final waveOpen =
        floating && settings.ccOpenMotion == BarCcOpenMotion.dissolve;
    // On a short screen, or with every control added, the sheet is taller
    // than the room above a dock: it scrolls then, and only then, so a tile
    // dragged while editing is not taken for a scroll when all of it fits.
    return SingleChildScrollView(
      padding: EdgeInsets.all(pad),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _CcWaveItem(
            row: 0,
            child: Builder(
              builder: (context) {
                final scope = _CcGlassScope.of(context);
                return DeviceUsersTile(
                  floating: floating,
                  blur: _settled,
                  fade: scope.fade,
                  condenseOpen: scope.waveOpen && !scope.morphing,
                  fadeFocusBlur: 0.0,
                  focusBlurEnabled: _shown.isEmpty,
                  materialOverride: floating
                      ? _ccFloatingMaterial(context)
                      : null,
                );
              },
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              // Compute column width from actual available width (matching
              // across desktop themes) so density > 1.0 never clips and floating
              // mode is symmetrically centered.
              final avail = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : controlCenterWidth - pad * 2;
              final cw = math.max(48.0, (avail - 3 * gap) / 4);
              return TileGrid(
                tiles: tiles,
                columns: 4,
                cell: Size(cw, _C.row),
                gap: gap,
                editing: _editing,
                onRequestEdit: () => setState(() => _editing = true),
                showEntrance: settings.ccOpenMotion == BarCcOpenMotion.cascade,
                itemWrapper: waveOpen
                    ? (context, row, col, child) =>
                          _CcWaveItem(row: row, col: col, child: child)
                    : null,
                onReorder: (next) => _saveControls(<String>[
                  for (final id in next)
                    if (id != 'tray') id,
                ]),
                onRemove: (id) {
                  if (id == 'tray') return;
                  _saveControls(<String>[
                    for (final other in order)
                      if (other != id) other,
                  ]);
                },
              );
            },
          ),
          Reveal(
            open: _editing,
            fade: !floating,
            clipSides: !floating,
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: _Tile(
                radius: KitStyle.of(context).corner(20),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(2, 0, 0, 8),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                context.tr('Add Controls'),
                                style: BarType.section.copyWith(
                                  color: theme.colors.textSecondary,
                                ),
                              ),
                            ),
                            Pressable(
                              onTap: () => _openCustomTileDialog(),
                              scale: Pressable.small,
                              wash: true,
                              shape: BorderRadius.circular(
                                KitStyle.of(context).pill(24),
                              ),
                              child: Container(
                                height: 24,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                ),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: KitStyle.of(context).accent(theme),
                                  borderRadius: BorderRadius.circular(
                                    KitStyle.of(context).pill(24),
                                  ),
                                ),
                                child: Text(
                                  context.tr('+ Custom Tile'),
                                  style: BarType.caption.copyWith(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: KitStyle.of(context).onAccent(theme),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      TileLibrary(
                        choices: spare,
                        empty: context.tr('Everything is already here.'),
                        onAdd: (id) => _saveControls(<String>[...order, id]),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _CcWaveItem(
            row: 7,
            child: KitEntranceItem(
              row: 5,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (_editing) ...<Widget>[
                    _FloatingEditPill(
                      child: TileEditButton(
                        label: context.tr('+ Controls'),
                        glassPill: floating,
                        onTap: _openControlGallery,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _FloatingEditPill(
                      child: TileEditButton(
                        label: context.tr('Reset'),
                        glassPill: floating,
                        onTap: () {
                          ref.read(barSettingsProvider.notifier).save((s) {
                            final kept = <String>[
                              for (final entry in s.tileSizes)
                                if (entry.startsWith('w.')) entry,
                            ];
                            return s.copyWith(
                              controls: defaultControls,
                              tileSizes: kept,
                            );
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  _FloatingEditPill(
                    child: TileEditButton(
                      label: context.tr(_editing ? 'Done' : 'Edit Controls'),
                      strong: _editing,
                      glassPill: floating,
                      onTap: () => setState(() => _editing = !_editing),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
