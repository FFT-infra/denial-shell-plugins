import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show KitModPanelScope;
import 'package:denial_services/night_light.dart';
import 'package:flutter/widgets.dart';

import '../l10n.dart';

/// Night Light toggle plus real Kelvin (1500K-6500K), Gamma (0.50-2.00), and
/// Contrast (0.50-1.50) LUT sliders rendered inside the Control Center Display
/// subpage.
class NightLightDisplaySection extends StatefulWidget {
  const NightLightDisplaySection({super.key});

  @override
  State<NightLightDisplaySection> createState() =>
      _NightLightDisplaySectionState();
}

class _NightLightDisplaySectionState extends State<NightLightDisplaySection> {
  double? _dragKelvin;
  double? _dragGamma;
  double? _dragContrast;

  @override
  void initState() {
    super.initState();
    NightLight.ensureHydrated();
    NightLight.enabled.addListener(_changed);
    NightLight.kelvin.addListener(_changed);
    NightLight.gamma.addListener(_changed);
    NightLight.contrast.addListener(_changed);
  }

  @override
  void dispose() {
    NightLight.enabled.removeListener(_changed);
    NightLight.kelvin.removeListener(_changed);
    NightLight.gamma.removeListener(_changed);
    NightLight.contrast.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  double get _kelvin => _dragKelvin ?? NightLight.kelvin.value;
  double get _gamma => _dragGamma ?? NightLight.gamma.value;
  double get _contrast => _dragContrast ?? NightLight.contrast.value;

  static double _norm(double v, double min, double max) =>
      ((v - min) / (max - min)).clamp(0.0, 1.0).toDouble();

  static double _denorm(double t, double min, double max) =>
      (min + t.clamp(0.0, 1.0) * (max - min)).toDouble();

  bool get _isCustomized =>
      (_kelvin - 4200.0).abs() > 25 ||
      (_gamma - 1.0).abs() > 0.02 ||
      (_contrast - 1.0).abs() > 0.02;

  void _resetTuning() {
    setState(() {
      _dragKelvin = null;
      _dragGamma = null;
      _dragContrast = null;
    });
    unawaited(
      NightLight.setConfig(
        nextKelvin: 4200.0,
        nextGamma: 1.0,
        nextContrast: 1.0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final night = NightLight.enabled.value;
    final kVal = _kelvin;
    final gVal = _gamma;
    final cVal = _contrast;

    Widget sliderRow({
      required String label,
      required String valueLabel,
      required double normalized,
      required ValueChanged<double> onChanged,
      required ValueChanged<double> onChangeEnd,
    }) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(6, 3, 4, 3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    label,
                    style: BarType.caption.copyWith(
                      fontSize: 11,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
                Text(
                  valueLabel,
                  style: BarType.caption.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            MacSlider(
              height: 15,
              value: normalized,
              enabled: true,
              onChanged: onChanged,
              onChangeEnd: onChangeEnd,
            ),
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        MacRow(
          leading: MacDisc(
            icon: night ? BarIcons.sunMaxFill : BarIcons.sunMax,
            on: night,
            colour: macOrange,
            onGlassCard: KitModPanelScope.of(context).floatingGlass,
          ),
          title: context.tr('Night Light'),
          detail: night
              ? '${kVal.round()}K'
              : '${context.tr('Off')} (${kVal.round()}K)',
          trailing: ExcludeFocus(
            child: MacSwitch(
              value: night,
              onChanged: (_) => unawaited(NightLight.toggle()),
            ),
          ),
          onTap: () => unawaited(NightLight.toggle()),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 2, 2, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              sliderRow(
                label: context.tr('Color Temperature'),
                valueLabel: '${kVal.round()} K',
                normalized: _norm(kVal, 1500.0, 6500.0),
                onChanged: (t) {
                  final next = (_denorm(t, 1500.0, 6500.0) / 50.0).round() * 50.0;
                  setState(() => _dragKelvin = next);
                },
                onChangeEnd: (t) {
                  final next = (_denorm(t, 1500.0, 6500.0) / 50.0).round() * 50.0;
                  setState(() => _dragKelvin = null);
                  unawaited(NightLight.setConfig(nextKelvin: next));
                },
              ),
              sliderRow(
                label: context.tr('Gamma'),
                valueLabel: gVal.toStringAsFixed(2),
                normalized: _norm(gVal, 0.5, 2.0),
                onChanged: (t) {
                  final next =
                      (_denorm(t, 0.5, 2.0) * 20.0).roundToDouble() / 20.0;
                  setState(() => _dragGamma = next);
                },
                onChangeEnd: (t) {
                  final next =
                      (_denorm(t, 0.5, 2.0) * 20.0).roundToDouble() / 20.0;
                  setState(() => _dragGamma = null);
                  unawaited(NightLight.setConfig(nextGamma: next));
                },
              ),
              sliderRow(
                label: context.tr('Contrast'),
                valueLabel: cVal.toStringAsFixed(2),
                normalized: _norm(cVal, 0.5, 1.5),
                onChanged: (t) {
                  final next =
                      (_denorm(t, 0.5, 1.5) * 20.0).roundToDouble() / 20.0;
                  setState(() => _dragContrast = next);
                },
                onChangeEnd: (t) {
                  final next =
                      (_denorm(t, 0.5, 1.5) * 20.0).roundToDouble() / 20.0;
                  setState(() => _dragContrast = null);
                  unawaited(NightLight.setConfig(nextContrast: next));
                },
              ),
              if (_isCustomized)
                Align(
                  alignment: Alignment.centerRight,
                  child: Pressable(
                    onTap: _resetTuning,
                    wash: true,
                    shape: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      child: Text(
                        context.tr('Reset LUT'),
                        style: BarType.caption.copyWith(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: macOrange,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
