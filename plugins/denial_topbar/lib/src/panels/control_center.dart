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
import 'package:denial_shell_kit/kit_tiles.dart';
import 'package:flutter/material.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField, Tooltip;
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
    required this.onJoinNetwork,
    required this.onConfirmPower,
    required this.onClose,
    super.key,
  });

  final ShellServices services;
  final DisplayOutput output;
  final VoidCallback onSettings;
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
    if (at.widget is EditableText ||
        at.findAncestorWidgetOfExactType<EditableText>() != null) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.tab) {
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
    focus.focusInDirection(direction);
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
    if (words.length < 2 || words.first != 'ccpage') return;
    final editing = words[1] == 'edit';
    _go(editing || words[1] == 'home' ? '' : words[1]);
    setState(() => _editing = editing);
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
    final Widget? rawDetail = switch (_shown) {
      'wifi' => WifiPopover(
        onBack: () => _go(''),
        onJoin: widget.onJoinNetwork,
        onSettings: widget.onSettings,
      ),
      'bluetooth' => BluetoothPopover(
        onBack: () => _go(''),
        onSettings: widget.onSettings,
      ),
      'display' => DisplayPopover(
        output: widget.output,
        onBack: () => _go(''),
        onSettings: widget.onSettings,
      ),
      'sound' => SoundPopover(
        services: services,
        onBack: () => _go(''),
        onSettings: widget.onSettings,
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
        onOpenSettings: widget.onSettings,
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

/// Sleep, restart, shut down and lock, in one row at the foot of the panel.
///
/// Lock and sleep go at once; the three that end the session ask first,
/// because none of them can be undone. An action the session cannot take is
/// dimmed rather than hidden, so the row does not change shape.
class _FloatingEditPill extends StatelessWidget {
  const _FloatingEditPill({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = _CcGlassScope.of(context);
    if (!scope.floating) return child;
    final style = KitStyle.of(context);
    return KitGlass(
      material: _ccFloatingMaterial(context),
      tier: KitTier.popover,
      radius: style.pill(24),
      grouped: false,
      fade: scope.fade,
      condenseOpen: scope.waveOpen && !scope.morphing,
                fadeFocusBlur: 0.0,
      focusBlurEnabled: !scope.morphing,
      blur: scope.blur,
      child: child,
    );
  }
}

/// 2×2 Stage-Manager style action card (icon top-left, label bottom-left).
class _LargeActionTile extends StatelessWidget {
  const _LargeActionTile({
    required this.icon,
    required this.label,
    required this.on,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final floating = _CcGlassScope.of(context).floating;
    final radius = style.corner(26);
    final inner = Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MacDisc(icon: icon, on: on, size: 36, onGlassCard: true),
          const Spacer(),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: BarType.title.copyWith(color: theme.colors.textPrimary),
          ),
        ],
      ),
    );
    if (floating) {
      return _FloatingPressTile(
        onTap: onTap,
        radius: radius,
        darken: on,
        shape: BorderRadius.circular(radius),
        child: inner,
      );
    }
    return _Tile(
      radius: radius,
      child: Pressable(
        onTap: onTap,
        scale: Pressable.large,
        wash: true,
        darken: on,
        shape: BorderRadius.circular(radius),
        child: inner,
      ),
    );
  }
}

class _TrayShelf extends ConsumerWidget {
  const _TrayShelf({
    required this.services,
    required this.settings,
    required this.itemIds,
  });

  final ShellServices services;
  final BarSettings settings;
  final List<String> itemIds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    return _Tile(
      radius: style.corner(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: <Widget>[
            Text(
              context.tr('System tray'),
              style: BarType.caption.copyWith(color: theme.colors.textSecondary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (var i = 0; i < itemIds.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(width: 5),
                        TrayStaggerReveal(
                          axis: Axis.horizontal,
                          index: i,
                          stepMs: 12,
                          maxDelayMs: 72,
                          slideOffset: 4.0,
                          child: GestureDetector(
                            onSecondaryTapUp: (details) => showTrayItemTierMenu(
                              context: context,
                              ref: ref,
                              key: trayNames.of(itemIds[i]).key,
                              title: trayNames.of(itemIds[i]).title,
                              settings: settings,
                              globalPosition: details.globalPosition,
                            ),
                            child: Tooltip(
                              message: trayNames.of(itemIds[i]).title,
                              child: TrayInteractiveSlot(
                                width: 28,
                                height: 28,
                                alignment: Alignment.center,
                                radius: style.corner(8),
                                baseColor: ink.withValues(alpha: 0.08),
                                hoverColor: ink.withValues(alpha: 0.15),
                                pressColor: ink.withValues(alpha: 0.21),
                                hoverScale: 1.05,
                                pressScale: 0.91,
                                child: buildTrayIcons(
                                  context,
                                  services: services,
                                  settings: settings,
                                  ink: ink,
                                  itemIds: <String>[itemIds[i]],
                                  maxExtent: 22,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PowerRow extends ConsumerWidget {
  const _PowerRow({
    required this.onSleep,
    required this.confirm,
    required this.request,
    required this.immediate,
  });

  /// Called before any action so the sheet is out of the way.
  final VoidCallback onSleep;
  final ValueChanged<SessionPowerAction> confirm;
  final ValueChanged<SessionPowerAction> request;
  final ValueChanged<SessionPowerAction> immediate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionPowerProvider);
    final logind = ref.watch(logindServiceProvider);
    final power = ref.read(sessionPowerProvider.notifier);
    bool can(SessionPowerAction action) =>
        session.busyAction == null && session.availabilityFor(action).enabled;
    final canLogOut =
        session.busyAction == null &&
        (session.availabilityFor(SessionPowerAction.logout).enabled ||
            logind.currentSnapshot.serviceAvailable);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final scope = _CcGlassScope.of(context);
    final ink = theme.colors.textPrimary;
    final radius = scope.floating
        ? style.corner(20)
        : style.radius(theme, 14);
    final shape = BorderRadius.circular(radius);

    Widget button(
      String label,
      IconData icon,
      VoidCallback? onTap, {
      VoidCallback? onLongPress,
      String? tip,
    }) {
      final Widget body = SizedBox(
        height: 56,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            BarGlyph(
              icon,
              size: 17,
              color: onTap == null
                  ? ink.withValues(alpha: 0.35)
                  : ink.withValues(alpha: 0.9),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.caption.copyWith(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: onTap == null
                    ? ink.withValues(alpha: 0.35)
                    : ink.withValues(alpha: 0.9),
              ),
            ),
          ],
        ),
      );
      Widget interactive;
      if (scope.floating) {
        interactive = _FloatingPressTile(
          onTap: onTap,
          radius: radius,
          darken: true,
          shape: shape,
          child: SizedBox(height: 56, child: body),
        );
      } else {
        interactive = Pressable(
          onTap: onTap,
          scale: Pressable.large,
          wash: true,
          darken: true,
          shape: shape,
          child: Container(
            height: 56,
            decoration: BoxDecoration(
              borderRadius: shape,
              color: ink.withValues(alpha: 0.07),
              border: style.controlLine(theme),
            ),
            child: body,
          ),
        );
      }
      if (onLongPress != null) {
        interactive = GestureDetector(
          onLongPress: onLongPress,
          child: interactive,
        );
      }
      if (tip != null) {
        interactive = Tooltip(message: tip, child: interactive);
      }
      return Expanded(child: interactive);
    }

    VoidCallback? at(SessionPowerAction action, VoidCallback run) =>
        can(action) ? run : null;
    final skipTip = context.tr('Hold or Alt-click to skip confirmation');
    final showSleep = session.availabilityFor(SessionPowerAction.suspend).enabled;

    final buttons = <Widget>[
      if (showSleep)
        button(
          context.tr('Sleep'),
          BarIcons.moonFill,
          at(SessionPowerAction.suspend, () {
            onSleep();
            power.request(SessionPowerAction.suspend);
          }),
        ),
      button(
        context.tr('Restart'),
        BarIcons.arrowClockwise,
        at(
          SessionPowerAction.reboot,
          () => HardwareKeyboard.instance.isAltPressed
              ? immediate(SessionPowerAction.reboot)
              : confirm(SessionPowerAction.reboot),
        ),
        onLongPress: at(
          SessionPowerAction.reboot,
          () => immediate(SessionPowerAction.reboot),
        ),
        tip: skipTip,
      ),
      button(
        context.tr('Shut Down'),
        BarIcons.power,
        at(
          SessionPowerAction.powerOff,
          () => HardwareKeyboard.instance.isAltPressed
              ? immediate(SessionPowerAction.powerOff)
              : confirm(SessionPowerAction.powerOff),
        ),
        onLongPress: at(
          SessionPowerAction.powerOff,
          () => immediate(SessionPowerAction.powerOff),
        ),
        tip: skipTip,
      ),
      button(
        context.tr('Lock'),
        BarIcons.lockFill,
        at(SessionPowerAction.lock, () => request(SessionPowerAction.lock)),
      ),
      button(
        context.tr('Log Out'),
        BarIcons.arrowUp,
        canLogOut
            ? () => HardwareKeyboard.instance.isAltPressed
                  ? immediate(SessionPowerAction.logout)
                  : confirm(SessionPowerAction.logout)
            : null,
        onLongPress: canLogOut
            ? () => immediate(SessionPowerAction.logout)
            : null,
        tip: skipTip,
      ),
    ];

    final gap = buttons.length > 4 ? 6.0 : 8.0;
    return Row(
      children: <Widget>[
        for (var i = 0; i < buttons.length; i++) ...<Widget>[
          if (i > 0) SizedBox(width: gap),
          buttons[i],
        ],
      ],
    );
  }
}

class _Tile extends StatefulWidget {
  const _Tile({
    required this.radius,
    required this.child,
    this.hovered = false,
    this.pressed = false,
  });

  /// The corner radius as drawn: the caller has taken it through the look.
  final double radius;
  final Widget child;

  /// A tile that can be pressed as a whole lifts a shade under the pointer
  /// and another under a press.
  final bool hovered;
  final bool pressed;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  Alignment _pressOrigin = Alignment.center;

  void _recordOrigin(PointerDownEvent event) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return;
    final local = box.globalToLocal(event.position);
    final ax = ((local.dx / box.size.width) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final ay = ((local.dy / box.size.height) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final next = Alignment(ax, ay);
    if (next == _pressOrigin) return;
    if (widget.pressed) {
      setState(() => _pressOrigin = next);
    } else {
      _pressOrigin = next;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final scope = _CcGlassScope.of(context);
    if (scope.floating) {
      final dark = theme.brightness == Brightness.dark;
      final innerHover = AnimatedContainer(
        duration: KitMotion.duration(
          context,
          widget.pressed ? KitMotion.wash : KitMotion.enter,
        ),
        color: const Color(0xffffffff).withValues(
          alpha: widget.hovered ? (dark ? 0.06 : 0.12) : 0.0,
        ),
        child: widget.child,
      );
      return Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _recordOrigin,
        child: Sprung(
          target: widget.pressed ? 1.0 : 0.0,
          tuning: Pressable.glassPressTuning,
          builder: (context, p, child) {
            final scale = 1.0 + (Pressable.glassGrow - 1.0) * p;
            return Transform.scale(
              scale: scale,
              child: KitGlass(
                material: _ccFloatingMaterial(context),
                tier: KitTier.popover,
                radius: widget.radius,
                grouped: false,
                fade: scope.fade,
                condenseOpen: scope.waveOpen && !scope.morphing,
                fadeFocusBlur: 0.0,
                focusBlurEnabled: !scope.morphing,
                press: p.clamp(0.0, 1.0).toDouble(),
                pressOrigin: _pressOrigin,
                blur: scope.blur,
                child: child,
              ),
            );
          },
          child: innerHover,
        ),
      );
    }
    return AnimatedContainer(
      duration: KitMotion.duration(
        context,
        widget.pressed ? KitMotion.wash : KitMotion.enter,
      ),
      decoration: BoxDecoration(
        color: theme.colors.textPrimary.withValues(
          alpha: widget.pressed
              ? 0.17
              : widget.hovered
              ? 0.10
              : 0.07,
        ),
        borderRadius: BorderRadius.circular(widget.radius),
        border:
            KitStyle.of(context).controlLine(theme) ??
            Border.all(color: theme.colors.textPrimary.withValues(alpha: 0.08)),
      ),
      child: widget.child,
    );
  }
}

class _FloatingPressTile extends StatefulWidget {
  const _FloatingPressTile({
    required this.onTap,
    required this.radius,
    required this.darken,
    required this.shape,
    required this.child,
  });

  final VoidCallback? onTap;
  final double radius;
  final bool darken;
  final BorderRadius shape;
  final Widget child;

  @override
  State<_FloatingPressTile> createState() => _FloatingPressTileState();
}

class _FloatingPressTileState extends State<_FloatingPressTile> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: widget.onTap,
      scale: 1.0,
      wash: false,
      darken: widget.darken,
      shape: widget.shape,
      onHighlight: (hovered, pressed) {
        if ((hovered != _hovered || pressed != _pressed) && mounted) {
          setState(() {
            _hovered = hovered;
            _pressed = pressed;
          });
        }
      },
      child: _Tile(
        radius: widget.radius,
        hovered: _hovered,
        pressed: _pressed,
        child: widget.child,
      ),
    );
  }
}

class _Capsule extends StatefulWidget {
  const _Capsule({
    required this.icon,
    required this.on,
    required this.title,
    required this.detail,
    required this.onToggle,
    this.onOpen,
    this.colour = macBlue,
    this.ticking = false,
  });

  final IconData icon;
  final bool on;
  final String title;
  final String detail;
  final VoidCallback? onToggle;
  final VoidCallback? onOpen;
  final Color colour;

  /// The detail is a running clock: it changes every second, and a fade on
  /// each change would never finish.
  final bool ticking;

  @override
  State<_Capsule> createState() => _CapsuleState();
}

class _CapsuleState extends State<_Capsule> {
  bool _hovered = false;
  bool _togglePressed = false;
  bool _bodyPressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final action = widget.onOpen ?? widget.onToggle;
    final detail = Text(
      widget.detail,
      key: widget.ticking ? null : ValueKey<String>(widget.detail),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: BarType.caption.copyWith(
        fontSize: 12,
        color: theme.colors.textSecondary,
      ),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: _Tile(
        radius: style.pill(_C.row),
        hovered: _hovered && action != null,
        pressed: _togglePressed || _bodyPressed,
        child: Row(
          children: <Widget>[
            const SizedBox(width: 11),
            Opacity(
              opacity: widget.onToggle == null ? 0.45 : 1,
              child: Pressable(
                onTap: widget.onToggle,
                scale: Pressable.small,
                wash: true,
                darken: widget.on,
                shape: style.disc(42),
                onHighlight: (_, pressed) {
                  if (pressed != _togglePressed && mounted) {
                    setState(() => _togglePressed = pressed);
                  }
                },
                child: MacDisc(
                  icon: widget.icon,
                  on: widget.on,
                  size: 42,
                  colour: widget.colour,
                  onGlassCard: true,
                ),
              ),
            ),
            Expanded(
              child: Pressable(
                onTap: action,
                scale: _CcGlassScope.of(context).floating ? 1.0 : Pressable.large,
                shape: BorderRadius.horizontal(
                  left: Radius.circular(style.corner(10)),
                  right: Radius.circular(style.pill(_C.row)),
                ),
                onHighlight: (_, pressed) {
                  if (pressed != _bodyPressed && mounted) {
                    setState(() => _bodyPressed = pressed);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(9, 0, 12, 0),
                  child: SizedBox(
                    height: _C.row,
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BarType.title.copyWith(
                                  color: theme.colors.textPrimary,
                                ),
                              ),
                              if (widget.detail.isNotEmpty)
                                AnimatedSwitcher(
                                  duration: KitMotion.duration(
                                    context,
                                    KitMotion.swap,
                                  ),
                                  switchInCurve: KitMotion.outCubic,
                                  switchOutCurve: KitMotion.inCubic,
                                  layoutBuilder: (current, previous) => Stack(
                                    alignment: Alignment.centerLeft,
                                    children: <Widget>[...previous, ?current],
                                  ),
                                  child: detail,
                                ),
                            ],
                          ),
                        ),
                        if (widget.onOpen != null) _OpenHint(hovered: _hovered),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The arrow that says a capsule opens a page. A pointer sees it slide in
/// on hover; a finger cannot hover, so for touch it is always there, dimmer.
class _OpenHint extends StatelessWidget {
  const _OpenHint({required this.hovered});

  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final colour = context.shellTheme.colors.textSecondary;
    return ValueListenableBuilder<bool>(
      valueListenable: touchInput,
      builder: (context, touch, child) {
        final duration = KitMotion.duration(context, KitMotion.fill);
        return AnimatedOpacity(
          duration: duration,
          opacity: hovered
              ? 1
              : touch
              ? 0.55
              : 0,
          child: AnimatedSlide(
            duration: duration,
            curve: KitMotion.outCubic,
            offset: hovered || touch ? Offset.zero : const Offset(-0.5, 0),
            child: child,
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.only(left: 4),
        child: BarGlyph(BarIcons.chevronRight, size: 11, color: colour),
      ),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round({
    required this.icon,
    required this.on,
    required this.onTap,
    this.colour = macBlue,
    this.stateless = false,
  });

  final IconData icon;
  final bool on;
  final VoidCallback? onTap;
  final Color colour;

  /// An action rather than a switch: it has no On or Off to report.
  final bool stateless;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final scope = _CcGlassScope.of(context);
    final radius = style.pill(_C.row);
    final shape = style.disc(_C.row);
    final macWhiteDisc =
        on && style.archetype == KitShellArchetype.macos && scope.floating;
    final macInk = colour != macBlue ? colour : style.accent(theme);
    final activeFill = macWhiteDisc
        ? const Color(0xffffffff)
        : style.plate(theme, macInk);
    final activeInk = macWhiteDisc ? macInk : style.onPlate(theme);
    Widget inner = LiquidFill(
      level: on ? 1 : 0,
      color: activeFill,
      base: scope.floating
          ? const Color(0x00000000)
          : theme.colors.textPrimary.withValues(alpha: 0.07),
      radius: shape,
      child: Center(
        child: MacGlyph(
          icon,
          size: 24,
          color: on ? activeInk : theme.colors.textPrimary,
        ),
      ),
    );
    if (onTap == null) {
      inner = Opacity(opacity: 0.45, child: inner);
    }
    if (scope.floating) {
      return _FloatingPressTile(
        onTap: onTap,
        radius: radius,
        darken: true,
        shape: shape,
        child: inner,
      );
    }
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      darken: true,
      shape: shape,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: shape,
          border:
              style.controlLine(theme) ??
              Border.all(
                color: theme.colors.textPrimary.withValues(alpha: 0.08),
              ),
        ),
        child: inner,
      ),
    );
  }
}

class _MediaTile extends ConsumerStatefulWidget {
  const _MediaTile({required this.services});

  final ShellServices services;

  @override
  ConsumerState<_MediaTile> createState() => _MediaTileState();
}

class _MediaTileState extends ConsumerState<_MediaTile> {
  static List<KitMprisPlayer> _cachedPlayers = const <KitMprisPlayer>[];

  List<KitMprisPlayer> _players = _cachedPlayers;
  String? _selectedService;
  Timer? _initTimer;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _initTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      unawaited(_refreshPlayers());
    });
    _poll = Timer.periodic(
      const Duration(seconds: 4),
      (_) => unawaited(_refreshPlayers()),
    );
  }

  @override
  void dispose() {
    _initTimer?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  static bool _samePlayers(List<KitMprisPlayer> a, List<KitMprisPlayer> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].serviceName != b[i].serviceName ||
          a[i].title != b[i].title ||
          a[i].artist != b[i].artist ||
          a[i].playing != b[i].playing ||
          a[i].length != b[i].length ||
          a[i].position.inSeconds != b[i].position.inSeconds) {
        return false;
      }
    }
    return true;
  }

  Future<void> _refreshPlayers() async {
    final list = await KitMprisControl.listPlayers();
    _cachedPlayers = list;
    if (!mounted) return;
    final clearSel = _selectedService != null &&
        !list.any((p) => p.serviceName == _selectedService);
    if (!clearSel && _samePlayers(_players, list)) return;
    setState(() {
      _players = list;
      if (clearSel) _selectedService = null;
    });
  }

  KitMprisPlayer? get _overridePlayer {
    final sel = _selectedService;
    if (sel == null) return null;
    for (final p in _players) {
      if (p.serviceName == sel) return p;
    }
    return null;
  }

  void _cyclePlayer() {
    if (_players.length < 2) return;
    final currentIdx = _selectedService == null
        ? 0
        : _players.indexWhere((p) => p.serviceName == _selectedService);
    final nextIdx = (currentIdx + 1) % _players.length;
    setState(() => _selectedService = _players[nextIdx].serviceName);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final playback = ref.watch(widget.services.media).value;
    final commands = ref.watch(widget.services.mediaCommands);
    final override = _overridePlayer;
    final title = override != null
        ? (override.title.isNotEmpty ? override.title : override.shortLabel)
        : (playback?.title ?? '');
    final artist = override != null
        ? override.artist
        : (playback?.artistLabel ?? '');
    final playing = override?.playing ?? (playback?.playing ?? false);
    final length = override?.length ?? (playback?.length ?? Duration.zero);
    final has = title.isNotEmpty;
    final canPrev = override?.canGoPrevious ?? (playback?.canGoPrevious ?? false);
    final canNext = override?.canGoNext ?? (playback?.canGoNext ?? false);
    final available = override != null || (playback?.available ?? false);
    final activeLabel = override?.shortLabel ??
        (_players.isNotEmpty ? _players.first.shortLabel : '');
    final ink = theme.colors.textPrimary;
    final style = KitStyle.of(context);

    Widget control(IconData icon, bool enabled, VoidCallback onTap, double s) =>
        Pressable(
          onTap: enabled ? onTap : null,
          scale: Pressable.small,
          wash: true,
          darken: true,
          shape: BorderRadius.circular(style.pill(32)),
          child: SizedBox(
            width: 36,
            height: 32,
            child: BarGlyph(
              icon,
              size: s,
              color: ink.withValues(alpha: enabled ? 1 : 0.3),
            ),
          ),
        );

    return _Tile(
      radius: style.corner(26),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(13, 13, 13, 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                MediaArtwork(
                  url: override == null ? (playback?.artUrl ?? '') : '',
                  size: 42,
                  radius: style.corner(10),
                  fallback: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: ink.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(style.corner(10)),
                    ),
                    child: BarGlyph(
                      BarIcons.playFill,
                      size: 18,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
                const Spacer(),
                if (_players.length > 1)
                  Pressable(
                    onTap: _cyclePlayer,
                    scale: Pressable.small,
                    wash: true,
                    shape: BorderRadius.circular(style.pill(20)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: ink.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(style.pill(20)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 66),
                            child: Text(
                              activeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BarType.caption.copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: theme.colors.textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          BarGlyph(
                            BarIcons.chevronRight,
                            size: 9,
                            color: theme.colors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              has ? title : context.tr('Not Playing'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.title.copyWith(
                color: has ? ink : theme.colors.textSecondary,
              ),
            ),
            if (has && artist.isNotEmpty)
              Text(
                artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BarType.caption.copyWith(
                  color: theme.colors.textSecondary,
                ),
              ),
            const Spacer(),
            if (has && length > Duration.zero)
              _MediaProgress(
                playing: playing,
                length: length,
                positionAt: override != null
                    ? (_) => override.position
                    : playback!.positionAt,
                onSeek: (target) {
                  final curPos = override != null
                      ? override.position
                      : playback?.positionAt(DateTime.now());
                  unawaited(
                    KitMprisControl.seekTo(
                      serviceName: override?.serviceName,
                      target: target,
                      currentPosition: curPos,
                      trackId: override?.trackId,
                    ).then((_) => _refreshPlayers()),
                  );
                },
              ),
            const SizedBox(height: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                control(
                  BarIcons.backward,
                  canPrev,
                  override != null
                      ? () => unawaited(
                          KitMprisControl.sendCommand(
                            override.serviceName,
                            'Previous',
                          ).then((_) => _refreshPlayers()),
                        )
                      : commands.previous,
                  18,
                ),
                control(
                  playing ? BarIcons.pauseFill : BarIcons.playFill,
                  available,
                  override != null
                      ? () => unawaited(
                          KitMprisControl.sendCommand(
                            override.serviceName,
                            'PlayPause',
                          ).then((_) => _refreshPlayers()),
                        )
                      : commands.playPause,
                  24,
                ),
                control(
                  BarIcons.forward,
                  canNext,
                  override != null
                      ? () => unawaited(
                          KitMprisControl.sendCommand(
                            override.serviceName,
                            'Next',
                          ).then((_) => _refreshPlayers()),
                        )
                      : commands.next,
                  18,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive progress scrubber for the active MPRIS track.
class _MediaProgress extends StatefulWidget {
  const _MediaProgress({
    required this.playing,
    required this.length,
    required this.positionAt,
    this.onSeek,
  });

  final bool playing;
  final Duration length;
  final Duration Function(DateTime now) positionAt;
  final ValueChanged<Duration>? onSeek;

  @override
  State<_MediaProgress> createState() => _MediaProgressState();
}

class _MediaProgressState extends State<_MediaProgress> {
  Timer? _tick;
  double? _scrubFraction;

  void _syncTick() {
    if (widget.playing && _tick == null) {
      _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (mounted && _scrubFraction == null) setState(() {});
      });
    } else if (!widget.playing && _tick != null) {
      _tick?.cancel();
      _tick = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _syncTick();
  }

  @override
  void didUpdateWidget(covariant _MediaProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) _syncTick();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  double _fractionFor(double dx, double width) =>
      width <= 0 ? 0.0 : (dx / width).clamp(0.0, 1.0);

  void _commitSeek(double fraction) {
    final us = (widget.length.inMicroseconds * fraction).round();
    widget.onSeek?.call(Duration(microseconds: us));
  }

  @override
  Widget build(BuildContext context) {
    final ink = context.shellTheme.colors.textPrimary;
    final ends = BorderRadius.circular(KitStyle.of(context).pill(4));
    final played =
        _scrubFraction ??
        mediaProgress(
          widget.positionAt(DateTime.now()).inMicroseconds,
          widget.length.inMicroseconds,
        );
    final bar = SizedBox(
      height: _scrubFraction != null ? 5 : 3,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ink.withValues(alpha: 0.14),
          borderRadius: ends,
        ),
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: played,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: ink.withValues(alpha: _scrubFraction != null ? 0.9 : 0.6),
              borderRadius: ends,
            ),
          ),
        ),
      ),
    );
    if (widget.onSeek == null) return bar;
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final f = _fractionFor(d.localPosition.dx, w);
            setState(() => _scrubFraction = null);
            _commitSeek(f);
          },
          onHorizontalDragUpdate: (d) =>
              setState(() => _scrubFraction = _fractionFor(d.localPosition.dx, w)),
          onHorizontalDragEnd: (_) {
            final f = _scrubFraction;
            setState(() => _scrubFraction = null);
            if (f != null) _commitSeek(f);
          },
          onHorizontalDragCancel: () => setState(() => _scrubFraction = null),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: bar,
          ),
        );
      },
    );
  }
}

class _SliderTile extends StatefulWidget {
  const _SliderTile({
    required this.label,
    required this.value,
    required this.leading,
    required this.onChanged,
    required this.onChangeEnd,
    this.trailing,
    this.trailingWidget,
    this.reading,
    this.onChangeStart,
    this.onOpen,
    this.enabled = true,
  });

  final String label;
  final String? reading;
  final double value;
  final bool enabled;
  final IconData leading;
  final IconData? trailing;
  final Widget? trailingWidget;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;
  final VoidCallback? onChangeStart;
  final VoidCallback? onOpen;

  @override
  State<_SliderTile> createState() => _SliderTileState();
}

class _SliderTileState extends State<_SliderTile> {
  bool _hovered = false;
  bool _headerPressed = false;
  bool _dragging = false;

  void _onTouchChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    watchKitInput();
    touchInput.addListener(_onTouchChanged);
  }

  @override
  void dispose() {
    touchInput.removeListener(_onTouchChanged);
    super.dispose();
  }

  void _setHovered(bool next) {
    if (_hovered == next || !mounted) return;
    setState(() => _hovered = next);
  }

  void _setDragging(bool next) {
    if (_dragging == next || !mounted) return;
    setState(() => _dragging = next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final scope = _CcGlassScope.of(context);
    final macFloating =
        style.archetype == KitShellArchetype.macos && scope.floating;
    final bool showReading = switch (scope.sliderReading) {
      BarCcSliderReading.always => true,
      BarCcSliderReading.hidden => false,
      BarCcSliderReading.whileDragging => _dragging,
      BarCcSliderReading.followLook => !macFloating || _dragging,
    };
    return MouseRegion(
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: _Tile(
        radius: style.corner(_C.sliderRadius),
        hovered: _hovered && macFloating,
        pressed: _headerPressed,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Pressable(
                onTap: widget.onOpen,
                scale: scope.floating ? 1.0 : Pressable.large,
                wash: !macFloating,
                onHighlight: (_, pressed) {
                  if (pressed != _headerPressed && mounted) {
                    setState(() => _headerPressed = pressed);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          widget.label,
                          style: BarType.section.copyWith(
                            color: theme.colors.textPrimary,
                          ),
                        ),
                      ),
                      if (widget.reading != null)
                        Padding(
                          padding: EdgeInsets.only(
                            right: widget.onOpen != null ? 5 : 0,
                          ),
                          child: AnimatedOpacity(
                            opacity: showReading ? 1.0 : 0.0,
                            duration: KitMotion.duration(
                              context,
                              KitMotion.fade,
                            ),
                            child: Text(
                              widget.reading!,
                              style: BarType.caption.copyWith(
                                fontSize: 11,
                                color: theme.colors.textSecondary,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (widget.onOpen != null)
                        _OpenHint(hovered: _hovered || _dragging),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              MacSlider(
                value: widget.value,
                enabled: widget.enabled,
                showKnob: !macFloating || _hovered || _dragging || touchInput.value,
                leading: widget.leading,
                trailing: widget.trailing,
                trailingWidget: widget.trailingWidget,
                height: 17,
                onChangeStart: () {
                  _setDragging(true);
                  widget.onChangeStart?.call();
                },
                onChanged: (value) {
                  if (!_dragging) _setDragging(true);
                  widget.onChanged(value);
                },
                onChangeEnd: (value) {
                  _setDragging(false);
                  widget.onChangeEnd(value);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rebuilds once a second while the timer runs, and whenever it changes.
class _TimerWatch extends StatefulWidget {
  const _TimerWatch({required this.builder});

  final Widget Function(BuildContext context, DateTime now) builder;

  @override
  State<_TimerWatch> createState() => _TimerWatchState();
}

class _TimerWatchState extends State<_TimerWatch> {
  Timer? _tick;

  void _syncTick() {
    final running = islandTimer.active && !islandTimer.paused;
    if (running && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!running && _tick != null) {
      _tick?.cancel();
      _tick = null;
    }
  }

  void _changed() {
    _syncTick();
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _syncTick();
    islandTimer.addListener(_changed);
  }

  @override
  void dispose() {
    _tick?.cancel();
    islandTimer.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, DateTime.now());
}

class _TimerPage extends StatelessWidget {
  const _TimerPage({required this.onBack});

  final VoidCallback onBack;

  static const List<int> _minutes = <int>[1, 3, 5, 10, 15, 20, 25, 30, 45, 60];

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final ink = theme.colors.textPrimary;
    final style = KitStyle.of(context);
    Widget chip(String label, VoidCallback onTap, {Color? fill, Color? text}) =>
        Pressable(
          onTap: onTap,
          scale: Pressable.large,
          wash: true,
          shape: BorderRadius.circular(style.pill(34)),
          child: Container(
            constraints: const BoxConstraints(minWidth: 50),
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill ?? ink.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(style.pill(34)),
              border: style.controlLine(theme),
            ),
            child: Text(
              label,
              maxLines: 1,
              style: BarType.caption.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: text ?? ink,
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.all(8),
      child: _TimerWatch(
        builder: (context, now) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            MacHeader(title: context.tr('Timer'), onBack: onBack),
            const MacDivider(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: Text(
                  islandTimer.active
                      ? clockSpan(islandTimer.remaining(now))
                      : '0:00',
                  style: BarType.display.copyWith(
                    fontSize: 40,
                    color: islandTimer.active && !islandTimer.paused
                        ? KitStyle.of(context).plate(theme, macOrange)
                        : theme.colors.textSecondary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            ),
            if (islandTimer.active)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: <Widget>[
                    chip(
                      '+1',
                      () => islandTimer.add(const Duration(minutes: 1), now),
                    ),
                    chip(
                      context.tr(islandTimer.paused ? 'Resume' : 'Pause'),
                      () => islandTimer.toggle(now),
                      fill: style.plate(theme, macOrange),
                      text: style.onPlate(theme),
                    ),
                    chip(context.tr('Cancel'), islandTimer.cancel),
                  ],
                ),
              ),
            MacSection(context.tr('Start a Timer')),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final minutes in _minutes)
                    chip(
                      context.tr('{}m', minutes),
                      () => islandTimer.start(Duration(minutes: minutes), now),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InputTouchpadPage extends ConsumerWidget {
  const _InputTouchpadPage({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final state = ref.watch(inputDeviceCapabilitiesProvider);
    final controller = ref.read(inputDeviceCapabilitiesProvider.notifier);
    final caps = state.capabilities;

    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          MacHeader(title: context.tr('Touchpad'), onBack: onBack),
          const MacDivider(),
          if (!caps.hasTouchpad)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                context.tr('No touchpad detected'),
                style: BarType.caption.copyWith(
                  color: theme.colors.textSecondary,
                ),
              ),
            )
          else ...<Widget>[
            MacRow(
              title: context.tr('Tap to Click'),
              trailing: MacSwitch(
                value: caps.tapToClickEnabled,
                busy: state.busy,
                onChanged: controller.setTapToClick,
              ),
              onTap: state.busy
                  ? null
                  : () => controller.setTapToClick(!caps.tapToClickEnabled),
            ),
            MacRow(
              title: context.tr('Natural Scrolling'),
              trailing: MacSwitch(
                value: caps.naturalScrollEnabled,
                busy: state.busy,
                onChanged: controller.setNaturalScroll,
              ),
              onTap: state.busy
                  ? null
                  : () =>
                        controller.setNaturalScroll(!caps.naturalScrollEnabled),
            ),
          ],
        ],
      ),
    );
  }
}

class _CustomControlTile extends StatefulWidget {
  const _CustomControlTile({
    required this.def,
    required this.wide,
    required this.onClose,
  });

  final KitCustomTileDef def;
  final bool wide;
  final VoidCallback onClose;

  @override
  State<_CustomControlTile> createState() => _CustomControlTileState();
}

class _CustomControlTileState extends State<_CustomControlTile> {
  bool _on = false;
  String _detail = '';
  bool _running = false;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _syncPolling();
  }

  @override
  void didUpdateWidget(covariant _CustomControlTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.def.statusCommand != widget.def.statusCommand ||
        oldWidget.def.id != widget.def.id) {
      _syncPolling();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  void _syncPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    if (widget.def.kind == KitCustomTileKind.command &&
        widget.def.statusCommand.trim().isNotEmpty) {
      unawaited(_pollStatus());
      _pollTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => unawaited(_pollStatus()),
      );
    }
  }

  Future<void> _pollStatus() async {
    final cmd = widget.def.statusCommand.trim();
    if (cmd.isEmpty) return;
    final res = await runDetached(
      'sh',
      <String>['-c', cmd],
      timeout: const Duration(seconds: 2),
      maxOutputBytes: 4096,
    );
    if (!mounted) return;
    final line = res.stdout
        .split('\n')
        .map((e) => e.trim())
        .firstWhere((e) => e.isNotEmpty, orElse: () => '');
    setState(() {
      _on = res.exitCode == 0;
      _detail = line;
    });
  }

  Future<void> _activate() async {
    if (_running) return;
    final def = widget.def;
    if (def.kind == KitCustomTileKind.shortcut) {
      if (def.command.trim().isEmpty) return;
      await spawnDetachedFireAndForget('sh', <String>['-c', def.command]);
      widget.onClose();
      return;
    }
    final cmd = def.isToggle && _on && def.offCommand.trim().isNotEmpty
        ? def.offCommand
        : def.command;
    if (cmd.trim().isEmpty) return;
    if (def.isToggle || def.statusCommand.trim().isNotEmpty) {
      setState(() => _running = true);
      await runDetached(
        'sh',
        <String>['-c', cmd],
        timeout: const Duration(seconds: 4),
        maxOutputBytes: 4096,
      );
      if (!mounted) return;
      setState(() {
        _running = false;
        if (def.statusCommand.trim().isEmpty && def.isToggle) {
          _on = !_on;
        }
      });
      if (def.statusCommand.trim().isNotEmpty) {
        await _pollStatus();
      }
    } else {
      await spawnDetachedFireAndForget('sh', <String>['-c', cmd]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final def = widget.def;
    final icon = barIconForName(
      def.iconName,
      fallback: def.kind == KitCustomTileKind.shortcut
          ? BarIcons.playFill
          : BarIcons.boltFill,
    );
    final colour = def.accentRgb != null
        ? Color(0xff000000 | def.accentRgb!)
        : macBlue;
    final isStateful = def.isToggle || def.statusCommand.trim().isNotEmpty;
    final detail = _detail.isNotEmpty
        ? _detail
        : def.subtitle.isNotEmpty
        ? def.subtitle
        : (!isStateful
              ? ''
              : context.tr(_on ? 'On' : 'Off'));

    if (!widget.wide) {
      return _Round(
        icon: icon,
        on: isStateful && _on,
        colour: colour,
        stateless: !isStateful,
        onTap: _running ? null : () => unawaited(_activate()),
      );
    }
    return _Capsule(
      icon: icon,
      on: isStateful && _on,
      colour: colour,
      title: def.title,
      detail: detail,
      onToggle: _running ? null : () => unawaited(_activate()),
    );
  }
}

class _CustomTileEditorDialog extends StatefulWidget {
  const _CustomTileEditorDialog({
    required this.onSave,
    required this.onClose,
    this.existing,
    this.onDelete,
  });

  final KitCustomTileDef? existing;
  final ValueChanged<KitCustomTileDef> onSave;
  final VoidCallback? onDelete;
  final VoidCallback onClose;

  @override
  State<_CustomTileEditorDialog> createState() =>
      _CustomTileEditorDialogState();
}

class _CustomTileEditorDialogState extends State<_CustomTileEditorDialog> {
  static const List<String?> _icons = <String?>[
    null,
    'bolt',
    'play.fill',
    'cpu',
    'network',
    'sun.max.fill',
    'moon.fill',
    'camera',
    'keyboard',
    'paintbrush',
    'gearshape',
  ];

  static const List<int?> _accents = <int?>[
    null,
    0x0a84ff,
    0x30d158,
    0xff9f0a,
    0xff453a,
    0xbf5af2,
  ];

  late KitCustomTileKind _kind =
      widget.existing?.kind ?? KitCustomTileKind.command;
  late bool _isToggle = widget.existing?.isToggle ?? false;
  late KitTileSize _size = widget.existing?.defaultSize ?? KitTileSize.s2x1;
  late String? _iconName = widget.existing?.iconName;
  late int? _accentRgb = widget.existing?.accentRgb;

  late final TextEditingController _titleCtrl = TextEditingController(
    text: widget.existing?.title ?? '',
  );
  late final TextEditingController _subtitleCtrl = TextEditingController(
    text: widget.existing?.subtitle ?? '',
  );
  late final TextEditingController _commandCtrl = TextEditingController(
    text: widget.existing?.command ?? '',
  );
  late final TextEditingController _offCommandCtrl = TextEditingController(
    text: widget.existing?.offCommand ?? '',
  );
  late final TextEditingController _statusCommandCtrl = TextEditingController(
    text: widget.existing?.statusCommand ?? '',
  );

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _commandCtrl.dispose();
    _offCommandCtrl.dispose();
    _statusCommandCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _titleCtrl.text.trim();
    final cmd = _commandCtrl.text.trim();
    if (title.isEmpty || cmd.isEmpty) return;
    final id = widget.existing?.id ?? kitTileRegistry.freshCustomId(title);
    widget.onSave(
      KitCustomTileDef(
        id: id,
        title: title,
        kind: _kind,
        subtitle: _subtitleCtrl.text.trim(),
        iconName: _iconName,
        command: cmd,
        offCommand: _kind == KitCustomTileKind.command && _isToggle
            ? _offCommandCtrl.text.trim()
            : '',
        statusCommand: _kind == KitCustomTileKind.command
            ? _statusCommandCtrl.text.trim()
            : '',
        isToggle: _kind == KitCustomTileKind.command && _isToggle,
        accentRgb: _accentRgb,
        defaultSize: _size,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    Widget chip(String label, bool selected, VoidCallback onTap) => Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: BorderRadius.circular(style.pill(24)),
      child: Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(style.pill(24)),
          color: selected ? accent : ink.withValues(alpha: 0.08),
        ),
        child: Text(
          label,
          style: BarType.caption.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: selected ? style.onAccent(theme) : ink,
          ),
        ),
      ),
    );

    Widget field(TextEditingController ctrl, String hint) => Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(style.corner(8)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: TextField(
          controller: ctrl,
          style: BarType.caption.copyWith(fontSize: 12, color: ink),
          decoration: InputDecoration(
            isDense: true,
            border: InputBorder.none,
            hintText: hint,
            hintStyle: BarType.caption.copyWith(
              fontSize: 12,
              color: theme.colors.textTertiary,
            ),
          ),
        ),
      ),
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 540),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                context.tr(
                  widget.existing == null
                      ? 'Add Custom Tile'
                      : 'Edit Custom Tile',
                ),
                style: BarType.title.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  chip(
                    context.tr('Command'),
                    _kind == KitCustomTileKind.command,
                    () => setState(() => _kind = KitCustomTileKind.command),
                  ),
                  const SizedBox(width: 6),
                  chip(
                    context.tr('Shortcut'),
                    _kind == KitCustomTileKind.shortcut,
                    () => setState(() => _kind = KitCustomTileKind.shortcut),
                  ),
                  const Spacer(),
                  if (_kind == KitCustomTileKind.command)
                    chip(
                      context.tr('Toggle'),
                      _isToggle,
                      () => setState(() => _isToggle = !_isToggle),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              field(_titleCtrl, context.tr('Tile title')),
              const SizedBox(height: 6),
              field(_subtitleCtrl, context.tr('Subtitle (optional)')),
              const SizedBox(height: 6),
              field(
                _commandCtrl,
                context.tr(
                  _kind == KitCustomTileKind.shortcut
                      ? 'Command to launch'
                      : 'Shell command',
                ),
              ),
              if (_kind == KitCustomTileKind.command) ...<Widget>[
                if (_isToggle) ...<Widget>[
                  const SizedBox(height: 6),
                  field(_offCommandCtrl, context.tr('Off command (optional)')),
                ],
                const SizedBox(height: 6),
                field(
                  _statusCommandCtrl,
                  context.tr('Status command (exit 0 = On)'),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  for (final s in const <KitTileSize>[
                    KitTileSize.s1x1,
                    KitTileSize.s2x1,
                  ]) ...<Widget>[
                    chip(
                      s.gridLabel,
                      _size == s,
                      () => setState(() => _size = s),
                    ),
                    const SizedBox(width: 4),
                  ],
                  const Spacer(),
                  for (final rgb in _accents)
                    Pressable(
                      onTap: () => setState(() => _accentRgb = rgb),
                      shape: style.disc(18),
                      child: Container(
                        width: 18,
                        height: 18,
                        margin: const EdgeInsets.only(left: 4),
                        decoration: BoxDecoration(
                          borderRadius: style.disc(18),
                          color: rgb == null
                              ? ink.withValues(alpha: 0.14)
                              : Color(0xff000000 | rgb),
                          border: Border.all(
                            color: _accentRgb == rgb
                                ? ink
                                : const Color(0x00000000),
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final iconName in _icons)
                      Pressable(
                        onTap: () => setState(() => _iconName = iconName),
                        scale: Pressable.small,
                        wash: true,
                        shape: BorderRadius.circular(style.corner(8)),
                        child: Container(
                          width: 26,
                          height: 24,
                          margin: const EdgeInsets.only(right: 4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              style.corner(8),
                            ),
                            color: _iconName == iconName
                                ? accent
                                : ink.withValues(alpha: 0.07),
                          ),
                          child: iconName == null
                              ? Text(
                                  context.tr('Auto'),
                                  style: BarType.caption.copyWith(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w600,
                                    color: _iconName == iconName
                                        ? style.onAccent(theme)
                                        : ink,
                                  ),
                                )
                              : BarGlyph(
                                  barIconForName(iconName),
                                  size: 12,
                                  color: _iconName == iconName
                                      ? style.onAccent(theme)
                                      : ink,
                                ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  if (widget.onDelete != null)
                    chip(context.tr('Delete'), false, widget.onDelete!),
                  const Spacer(),
                  chip(context.tr('Cancel'), false, widget.onClose),
                  const SizedBox(width: 8),
                  chip(
                    context.tr(widget.existing == null ? 'Create' : 'Save'),
                    true,
                    _submit,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
