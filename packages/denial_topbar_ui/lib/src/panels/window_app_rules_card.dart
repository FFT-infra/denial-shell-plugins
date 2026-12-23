import 'package:denial_design/kit_controls.dart' show KitSwitch;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/kit_window_app_rules.dart';
import 'package:denial_flutter_sdk/shell.dart' show userAppWindowsProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_window_frame_ui/denial_window_frame_ui.dart'
    show
        kitWindowAppRules,
        kitWindowSampledColors,
        lookupAppSampledColor,
        removeKitWindowAppRule,
        requestWindowAppResample,
        setKitWindowAppRule,
        setKitWindowAutoFusionEnabled;

/// Settings section for automatic macOS Unified Titlebar color fusion and
/// explicit per-application titlebar appearance rules (light / dark / custom).
class WindowAppRulesCard extends ConsumerStatefulWidget {
  const WindowAppRulesCard({super.key});

  @override
  ConsumerState<WindowAppRulesCard> createState() => _WindowAppRulesCardState();
}

class _WindowAppRulesCardState extends ConsumerState<WindowAppRulesCard> {
  final TextEditingController _addAppController = TextEditingController();
  final Map<String, TextEditingController> _hexControllers =
      <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    kitWindowAppRules.addListener(_onChanged);
    kitWindowSampledColors.addListener(_onChanged);
  }

  @override
  void dispose() {
    kitWindowAppRules.removeListener(_onChanged);
    kitWindowSampledColors.removeListener(_onChanged);
    _addAppController.dispose();
    for (final c in _hexControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  TextEditingController _hexControllerFor(String normId, int currentArgb) {
    final existing = _hexControllers[normId];
    if (existing != null) return existing;
    final ctrl = TextEditingController(text: formatHexRgb(currentArgb));
    _hexControllers[normId] = ctrl;
    return ctrl;
  }

  void _applyMode({
    required String appId,
    required KitWindowTitlebarMode mode,
    required KitWindowAppRulesState state,
    int? fallbackColorArgb,
  }) {
    final defaultMode = state.autoFusionEnabled
        ? KitWindowTitlebarMode.auto
        : KitWindowTitlebarMode.system;
    if (mode == defaultMode && mode != KitWindowTitlebarMode.custom) {
      removeKitWindowAppRule(appId);
      return;
    }
    final existing = state.ruleFor(appId);
    final customArgb = mode == KitWindowTitlebarMode.custom
        ? (existing?.customColorArgb ??
              fallbackColorArgb ??
              kKitWindowTitlebarSwatches.first)
        : existing?.customColorArgb;
    setKitWindowAppRule(
      KitWindowAppRule(
        appId: existing?.appId ?? appId,
        mode: mode,
        customColorArgb: customArgb,
      ),
    );
  }

  void _submitNewApp() {
    final raw = _addAppController.text.trim();
    if (raw.isEmpty) return;
    _addAppController.clear();
    final state = kitWindowAppRules.value;
    if (state.ruleFor(raw) != null) return;
    setKitWindowAppRule(
      KitWindowAppRule(
        appId: raw,
        mode: KitWindowTitlebarMode.dark,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final state = kitWindowAppRules.value;
    final windows = ref.watch(userAppWindowsProvider);

    // Collect running apps (deduplicated by normalized appId) plus any saved
    // rules whose app is not currently open.
    final entries = <String, _AppEntry>{};
    for (final w in windows) {
      final norm = normalizeWindowAppId(w.appId);
      if (norm.isEmpty) continue;
      final existing = entries[norm];
      if (existing != null) {
        existing.objectIds.add(w.objectId);
      } else {
        entries[norm] = _AppEntry(
          appId: w.appId.trim(),
          displayTitle: w.title.trim().isEmpty ? w.appId.trim() : w.title.trim(),
          running: true,
          ssd: w.serverSideDecorated && !w.clientTitleBar,
          objectIds: <int>[w.objectId],
        );
      }
    }
    for (final r in state.rules.values) {
      entries.putIfAbsent(
        r.normalizedAppId,
        () => _AppEntry(
          appId: r.appId,
          displayTitle: r.appId,
          running: false,
          ssd: true,
          objectIds: <int>[],
        ),
      );
    }
    final sorted = entries.values.toList()
      ..sort((a, b) {
        if (a.running != b.running) return a.running ? -1 : 1;
        return a.appId.toLowerCase().compareTo(b.appId.toLowerCase());
      });

    return KitSettingsSection(
      title: zh ? '窗口标题栏配色（按应用）' : 'Window Titlebar Appearance (Per App)',
      note: zh
          ? '默认自动融合每个窗口的顶边主色（如深色终端和深色工具栏），呈现 macOS 统一标题栏观感；也可以为单个应用锁定浅色、深色或自定义颜色。'
          : 'Automatically fuses each window titlebar with its top edge (macOS Unified Titlebar style), or lock Light, Dark, or a custom tint per app.',
      trailing: state.rules.isNotEmpty
          ? KitSettingsButton(
              label: zh ? '清空全部规则' : 'Clear Rules',
              onTap: () {
                for (final key in state.rules.keys.toList()) {
                  removeKitWindowAppRule(key);
                }
              },
            )
          : null,
      children: <Widget>[
        KitSettingsRow(
          label: zh ? '自动融合应用顶边颜色' : 'Auto-Fuse Window Titlebar Color',
          note: zh
              ? '自动采样前景 SSD 窗口顶边主色并匹配高对比度文字与失焦降噪，无需逐个软件配置。'
              : 'Samples the top edge of foreground SSD windows with automatic contrast ink and unfocused dimming.',
          trailing: KitSwitch(
            value: state.autoFusionEnabled,
            onChanged: setKitWindowAutoFusionEnabled,
          ),
        ),
        if (sorted.isEmpty)
          KitSettingsRow(
            label: zh ? '暂无运行中的桌面应用' : 'No Running Desktop Apps',
            note: zh
                ? '打开任意应用后会自动出现在这里，也可以在下方手动输入应用 ID 添加规则。'
                : 'Open an app to configure it here, or add an App ID below.',
            trailing: const SizedBox.shrink(),
          )
        else
          for (final entry in sorted)
            _buildAppRow(context, entry: entry, state: state, zh: zh),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: KitSettingsTextField(
                  controller: _addAppController,
                  hint: zh
                      ? '手动添加应用 ID（例如 kitty、dev.noctalia.luciole）'
                      : 'Add App ID (e.g. kitty, dev.noctalia.luciole)',
                  autofocus: false,
                  maxLength: 80,
                  onSubmitted: _submitNewApp,
                ),
              ),
              const SizedBox(width: 8),
              KitSettingsButton(
                label: zh ? '添加' : 'Add',
                onTap: _submitNewApp,
              ),
            ],
          ),
        ),
        if (sorted.any((e) => !e.ssd))
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Text(
              zh
                  ? '提示：标注为「自绘」的应用由应用自身绘制标题栏，标题栏配色规则仅对系统边框（SSD）窗口生效。'
                  : 'Note: Client-drawn (CSD) apps paint their own titlebars; per-app rules apply to server-decorated (SSD) windows.',
              style: KitTypography.caption.copyWith(
                color: theme.colors.textSecondary,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAppRow(
    BuildContext context, {
    required _AppEntry entry,
    required KitWindowAppRulesState state,
    required bool zh,
  }) {
    final theme = context.shellTheme;
    final norm = normalizeWindowAppId(entry.appId);
    final rule = state.ruleFor(entry.appId);
    final effectiveMode = state.effectiveModeFor(entry.appId);
    final sampledArgb = lookupAppSampledColor(entry.appId);

    final Color previewColor = switch (effectiveMode) {
      KitWindowTitlebarMode.custom => Color(
        rule?.customColorArgb ?? kKitWindowTitlebarSwatches.first,
      ),
      KitWindowTitlebarMode.light => const Color(0xFFF2F3F6),
      KitWindowTitlebarMode.dark => const Color(0xFF282B33),
      KitWindowTitlebarMode.auto => sampledArgb != null
          ? Color(sampledArgb)
          : (theme.brightness == Brightness.dark
                ? const Color(0xFF282B33)
                : const Color(0xFFF2F3F6)),
      KitWindowTitlebarMode.system => theme.brightness == Brightness.dark
          ? const Color(0xFF282B33)
          : const Color(0xFFF2F3F6),
    };

    final subtitleParts = <String>[
      entry.appId,
      if (entry.running) (zh ? '运行中' : 'Running') else (zh ? '已保存' : 'Saved'),
      if (!entry.ssd) (zh ? '自绘' : 'CSD'),
      if (effectiveMode == KitWindowTitlebarMode.auto && sampledArgb != null)
        '${zh ? '已融合' : 'Fused'} ${formatHexRgb(sampledArgb)}',
    ];

    final modes = <({KitWindowTitlebarMode mode, String zh, String en})>[
      (mode: KitWindowTitlebarMode.auto, zh: '自动', en: 'Auto'),
      (mode: KitWindowTitlebarMode.system, zh: '系统', en: 'System'),
      (mode: KitWindowTitlebarMode.light, zh: '浅色', en: 'Light'),
      (mode: KitWindowTitlebarMode.dark, zh: '深色', en: 'Dark'),
      (mode: KitWindowTitlebarMode.custom, zh: '自定义', en: 'Custom'),
    ];

    final customArgb = rule?.customColorArgb ??
        sampledArgb ??
        kKitWindowTitlebarSwatches.first;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: previewColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: theme.colors.textPrimary.withValues(alpha: 0.24),
                    width: 1.0,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      entry.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.menuRow.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colors.textPrimary,
                      ),
                    ),
                    Text(
                      subtitleParts.join(' / '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.caption.copyWith(
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (entry.running &&
                  entry.ssd &&
                  effectiveMode == KitWindowTitlebarMode.auto) ...<Widget>[
                const SizedBox(width: 8),
                KitSettingsButton(
                  label: zh ? '重新吸取' : 'Resample',
                  onTap: () => requestWindowAppResample(
                    entry.appId,
                    objectIds: entry.objectIds,
                  ),
                ),
              ],
              if (rule != null) ...<Widget>[
                const SizedBox(width: 8),
                KitSettingsButton(
                  label: zh ? '重置' : 'Reset',
                  onTap: () => removeKitWindowAppRule(entry.appId),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final item in modes)
                KitSettingsChip(
                  label: zh ? item.zh : item.en,
                  selected: effectiveMode == item.mode,
                  onTap: () => _applyMode(
                    appId: entry.appId,
                    mode: item.mode,
                    state: state,
                    fallbackColorArgb: sampledArgb,
                  ),
                ),
            ],
          ),
          if (effectiveMode == KitWindowTitlebarMode.custom) ...<Widget>[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                for (final swatch in kKitWindowTitlebarSwatches)
                  KitSettingsSwatch(
                    color: Color(swatch),
                    selected: (customArgb & 0x00FFFFFF) == (swatch & 0x00FFFFFF),
                    size: 22,
                    onTap: () {
                      _hexControllers[norm]?.text = formatHexRgb(swatch);
                      setKitWindowAppRule(
                        KitWindowAppRule(
                          appId: entry.appId,
                          mode: KitWindowTitlebarMode.custom,
                          customColorArgb: swatch,
                        ),
                      );
                    },
                  ),
                if (sampledArgb != null)
                  KitSettingsButton(
                    label: zh ? '使用顶边采样色' : 'Use Top Edge Color',
                    onTap: () {
                      _hexControllers[norm]?.text = formatHexRgb(sampledArgb);
                      setKitWindowAppRule(
                        KitWindowAppRule(
                          appId: entry.appId,
                          mode: KitWindowTitlebarMode.custom,
                          customColorArgb: sampledArgb,
                        ),
                      );
                    },
                  ),
                SizedBox(
                  width: 112,
                  child: KitSettingsTextField(
                    controller: _hexControllerFor(norm, customArgb),
                    hint: '#1A1B35',
                    autofocus: false,
                    maxLength: 9,
                    onSubmitted: () {
                      final parsed = parseHexColorArgb(
                        _hexControllerFor(norm, customArgb).text,
                      );
                      if (parsed == null) return;
                      setKitWindowAppRule(
                        KitWindowAppRule(
                          appId: entry.appId,
                          mode: KitWindowTitlebarMode.custom,
                          customColorArgb: parsed,
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _AppEntry {
  _AppEntry({
    required this.appId,
    required this.displayTitle,
    required this.running,
    required this.ssd,
    required this.objectIds,
  });

  final String appId;
  final String displayTitle;
  final bool running;
  final bool ssd;
  final List<int> objectIds;
}
