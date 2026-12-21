import 'dart:async';

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

/// Persistent floating 15-second Try-On countdown banner mounted in
/// `ShellLayerHost` (`aboveWindows`), ensuring script shell activation can
/// always be kept or reverted even after closing the Settings window.
class ShellTryOnBanner extends StatefulWidget {
  const ShellTryOnBanner({super.key});

  @override
  State<ShellTryOnBanner> createState() => _ShellTryOnBannerState();
}

class _ShellTryOnBannerState extends State<ShellTryOnBanner> {
  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellScriptManager.tryOn.addListener(_onChanged);
  }

  @override
  void dispose() {
    shellScriptManager.tryOn.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tryOn = shellScriptManager.tryOn.state;
    if (!tryOn.active) return const SizedBox.shrink();

    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);

    return Positioned(
      left: 0,
      right: 0,
      bottom: 84,
      child: Center(
        child: ShellInputRegion(
          debugLabel: 'shell_try_on_banner',
          child: GlassCard(
            radius: style.corner(16),
            tier: KitTier.popover,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.timer_outlined, size: 16, color: accent),
                  const SizedBox(width: 8),
                  Text(
                    zh
                        ? '正在试穿「${tryOn.packName}」，${tryOn.remainingSeconds} 秒后自动回退'
                        : 'Trying "${tryOn.packName}", reverting in ${tryOn.remainingSeconds}s',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: theme.colors.textPrimary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(width: 12),
                  KitSettingsButton(
                    label: zh ? '保留此壳包' : 'Keep Shell',
                    onTap: () => shellScriptManager.tryOn.confirmKeep(),
                  ),
                  const SizedBox(width: 8),
                  KitSettingsButton(
                    label: zh ? '立即回退' : 'Revert Now',
                    danger: true,
                    onTap: () => unawaited(shellScriptManager.tryOn.revertNow()),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
