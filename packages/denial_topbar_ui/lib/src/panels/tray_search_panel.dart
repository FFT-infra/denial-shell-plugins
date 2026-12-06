import 'dart:async';

import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_glyphs.dart';
import 'package:denial_design/kit_icons.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import 'package:denial_design/kit_typography.dart';
import '../island/island_parts.dart' show BatteryGlyph;
import '../l10n.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellSurfaceRuntime;
import 'package:denial_services/signal.dart';
import '../tray_fold_bar.dart';
import 'package:denial_services/tray_names.dart';
import 'tray_motion_widgets.dart';

class _SearchItem {
  const _SearchItem({
    required this.key,
    required this.instanceId,
    required this.title,
    required this.tier,
    this.sniId,
  });

  final String key;
  final String instanceId;
  final String title;
  final TrayItemTier tier;
  final String? sniId;

  bool get isStatusItem => sniId == null && key.startsWith('status.');
}

/// Spotlight-like quick search panel for all visible, hidden, and always-hidden
/// menu bar and system-tray items (mirroring Ice / Thaw `MenuBarSearchPanel`).
class TraySearchPanel extends ConsumerStatefulWidget {
  const TraySearchPanel({
    required this.services,
    required this.settings,
    required this.onClose,
    this.onActivateStatus,
    this.onOpenSettings,
    super.key,
  });

  final ShellServices services;
  final BarSettings settings;
  final VoidCallback onClose;
  final ValueChanged<String>? onActivateStatus;
  final VoidCallback? onOpenSettings;

  @override
  ConsumerState<TraySearchPanel> createState() => _TraySearchPanelState();
}

class _TraySearchPanelState extends ConsumerState<TraySearchPanel> {
  final TextEditingController _query = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  int _selectedIndex = 0;
  int? _hoveredIndex;
  bool _inputFocused = false;

  @override
  void initState() {
    super.initState();
    _inputFocus.addListener(_onInputFocusChanged);
    scheduleMicrotask(() {
      if (mounted) _inputFocus.requestFocus();
    });
  }

  void _onInputFocusChanged() {
    if (mounted && _inputFocused != _inputFocus.hasFocus) {
      setState(() => _inputFocused = _inputFocus.hasFocus);
    }
  }

  @override
  void dispose() {
    _inputFocus.removeListener(_onInputFocusChanged);
    _query.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  String _tierLabel(BuildContext context, TrayItemTier tier) => switch (tier) {
    TrayItemTier.shown => context.tr('Shown'),
    TrayItemTier.hidden => context.tr('Hidden'),
    TrayItemTier.alwaysHidden => context.tr('Always Hidden'),
    TrayItemTier.auto => context.tr('Auto'),
    TrayItemTier.never => context.tr('Never'),
  };

  void _activate(_SearchItem item, BarSettings settings) {
    trayUsage.record(item.key);
    final tempSec = settings.trayTempShowSeconds > 0
        ? settings.trayTempShowSeconds
        : 8;
    if (item.tier == TrayItemTier.hidden ||
        item.tier == TrayItemTier.alwaysHidden) {
      shellSurfaceRuntime.trayState().tempShow(
        canonicalTrayItemKey(item.key),
        tempSec,
      );
    }
    widget.onClose();
    if (item.isStatusItem) {
      widget.onActivateStatus?.call(item.key);
    }
  }

  Widget _buildGlyph(
    BuildContext context,
    _SearchItem item,
    BarSettings settings,
    Color ink,
  ) {
    if (item.sniId != null) {
      return buildTrayIcons(
        context,
        services: widget.services,
        settings: settings,
        ink: ink,
        itemIds: <String>[item.sniId!],
        maxExtent: 20,
      );
    }
    switch (canonicalTrayItemKey(item.key)) {
      case 'status.wifi':
        final wifi = ref.watch(widget.services.connectedWifi);
        return wifi == null
            ? BarGlyph(BarIcons.wifiSlash, size: 15, color: ink)
            : WifiGlyph(
                size: 15,
                color: ink,
                strength: wifiSignalArcs(wifi.strength),
              );
      case 'status.bluetooth':
        return BarGlyph(BarIcons.bluetooth, size: 15, color: ink);
      case 'status.volume':
        return BarGlyph(BarIcons.volumeUp, size: 15, color: ink);
      case 'status.battery':
        final battery = ref.watch(widget.services.battery);
        return BatteryGlyph(
          level: (battery.capacity ?? 80) / 100,
          colour: ink,
          charging: battery.charging,
        );
      case 'status.notifications':
        return BarGlyph(BarIcons.bellFill, size: 15, color: ink);
      case 'status.clipboard':
        return BarGlyph(BarIcons.clipboard, size: 15, color: ink);
      case 'status.search':
        return BarGlyph(BarIcons.search, size: 15, color: ink);
      case 'status.keyboard':
        return BarGlyph(BarIcons.globe, size: 15, color: ink);
      case 'status.settings':
        return BarGlyph(BarIcons.gear, size: 15, color: ink);
      default:
        return BarGlyph(BarIcons.appBadgeFill, size: 15, color: ink);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;
    final settings = ref.watch(barSettingsProvider).value ?? widget.settings;

    final trayIds = ref.watch(widget.services.trayItemIds);
    trayNames.resolve(trayIds);
    final sniIdsByKey = <String, List<String>>{};
    final poolKeys = <String>[];
    for (final id in trayIds) {
      final key = trayNames.of(id).key;
      final list = sniIdsByKey.putIfAbsent(key, () => <String>[]);
      if (list.isEmpty) poolKeys.add(key);
      list.add(id);
    }
    final statusKeys = collectCollapsibleStatusKeys(
      ref,
      widget.services,
      settings,
    );
    poolKeys.addAll(statusKeys);
    final part = partitionTrayAndStatusItems(
      settings,
      poolKeys,
      usageCounts: trayUsage.counts,
    );

    final items = <_SearchItem>[];
    final consumedSni = <String, int>{};
    void appendBucket(List<String> keys, TrayItemTier tier) {
      for (final rawKey in keys) {
        final key = canonicalTrayItemKey(rawKey);
        final sniList = sniIdsByKey[key];
        if (sniList != null && sniList.isNotEmpty) {
          final start = consumedSni[key] ?? 0;
          for (var i = start; i < sniList.length; i++) {
            final id = sniList[i];
            items.add(
              _SearchItem(
                key: key,
                instanceId: 'sni:$id',
                title: trayNames.of(id).title,
                sniId: id,
                tier: tier,
              ),
            );
          }
          consumedSni[key] = sniList.length;
        } else if (key.startsWith('status.') && statusKeys.contains(key)) {
          items.add(
            _SearchItem(
              key: key,
              instanceId: key,
              title: trayStatusDisplayTitle(context, key),
              tier: tier,
            ),
          );
        }
      }
    }

    appendBucket(part.hidden, TrayItemTier.hidden);
    appendBucket(part.alwaysHidden, TrayItemTier.alwaysHidden);
    appendBucket(part.shown, TrayItemTier.shown);

    final q = _query.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? items
        : items
              .where(
                (item) =>
                    item.title.toLowerCase().contains(q) ||
                    item.key.toLowerCase().contains(q),
              )
              .toList(growable: false);
    final selected = filtered.isEmpty
        ? -1
        : _selectedIndex.clamp(0, filtered.length - 1);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.arrowDown): () {
          if (filtered.isEmpty) return;
          setState(
            () => _selectedIndex = (selected + 1).clamp(0, filtered.length - 1),
          );
        },
        const SingleActivator(LogicalKeyboardKey.arrowUp): () {
          if (filtered.isEmpty) return;
          setState(
            () => _selectedIndex = (selected - 1).clamp(0, filtered.length - 1),
          );
        },
        const SingleActivator(LogicalKeyboardKey.enter): () {
          if (selected >= 0 && selected < filtered.length) {
            _activate(filtered[selected], settings);
          }
        },
      },
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AnimatedContainer(
                  duration: KitMotion.duration(
                    context,
                    const Duration(milliseconds: 140),
                  ),
                  curve: KitMotion.outCubic,
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: ink.withValues(alpha: _inputFocused ? 0.10 : 0.07),
                    borderRadius: BorderRadius.circular(style.corner(10)),
                    border: Border.all(
                      color: _inputFocused
                          ? accent.withValues(alpha: 0.55)
                          : ink.withValues(alpha: 0.12),
                      width: _inputFocused ? 1.0 : 0.75,
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      BarGlyph(
                        BarIcons.search,
                        size: 14,
                        color: _inputFocused
                            ? accent
                            : theme.colors.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _query,
                          focusNode: _inputFocus,
                          style: BarType.menuRow.copyWith(color: ink),
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            hintText: context.tr('Search menu bar items…'),
                            hintStyle: BarType.menuRow.copyWith(
                              color: theme.colors.textTertiary,
                            ),
                            contentPadding: EdgeInsets.zero,
                          ),
                          onChanged: (_) => setState(() => _selectedIndex = 0),
                          onSubmitted: (_) {
                            if (selected >= 0 && selected < filtered.length) {
                              _activate(filtered[selected], settings);
                            }
                          },
                        ),
                      ),
                      IgnorePointer(
                        ignoring: q.isEmpty,
                        child: AnimatedOpacity(
                          duration: KitMotion.duration(
                            context,
                            const Duration(milliseconds: 120),
                          ),
                          curve: KitMotion.outCubic,
                          opacity: q.isEmpty ? 0.0 : 1.0,
                          child: AnimatedScale(
                            duration: KitMotion.duration(
                              context,
                              const Duration(milliseconds: 120),
                            ),
                            curve: KitMotion.outCubic,
                            scale: q.isEmpty ? 0.75 : 1.0,
                            child: TrayActionChip(
                              onTap: () => setState(() {
                                _query.clear();
                                _selectedIndex = 0;
                              }),
                              width: 20,
                              height: 20,
                              radius: style.corner(6),
                              hoverFillColor: ink.withValues(alpha: 0.10),
                              pressFillColor: ink.withValues(alpha: 0.16),
                              child: Icon(
                                Icons.close_rounded,
                                size: 14,
                                color: theme.colors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: AnimatedSize(
                    duration: KitMotion.duration(
                      context,
                      const Duration(milliseconds: 180),
                    ),
                    curve: KitMotion.outCubic,
                    alignment: Alignment.topCenter,
                    child: filtered.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Text(
                              context.tr('No matching items'),
                              textAlign: TextAlign.center,
                              style: BarType.menuRow.copyWith(
                                color: theme.colors.textTertiary,
                              ),
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 3),
                            itemBuilder: (context, i) {
                              final item = filtered[i];
                              final isSel = i == selected;
                              final isHover = _hoveredIndex == i;
                              return TrayStaggerReveal(
                                key: ValueKey<String>(item.instanceId),
                                index: i,
                                stepMs: 10,
                                maxDelayMs: 60,
                                durationMs: 160,
                                slideOffset: 4.0,
                                child: MouseRegion(
                                  onEnter: (_) {
                                    if (_hoveredIndex != i) {
                                      setState(() => _hoveredIndex = i);
                                    }
                                  },
                                  onExit: (_) {
                                    if (_hoveredIndex == i) {
                                      setState(() => _hoveredIndex = null);
                                    }
                                  },
                                  child: GestureDetector(
                                    onSecondaryTapUp: (d) =>
                                        showTrayItemTierMenu(
                                          context: context,
                                          ref: ref,
                                          key: item.key,
                                          title: item.title,
                                          settings: settings,
                                          globalPosition: d.globalPosition,
                                        ),
                                    child: TrayInteractiveSlot(
                                      onTap: () => _activate(item, settings),
                                      radius: style.corner(8),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 6,
                                      ),
                                      baseColor: isSel
                                          ? accent.withValues(alpha: 0.16)
                                          : (isHover
                                                ? ink.withValues(alpha: 0.07)
                                                : Colors.transparent),
                                      hoverColor: isSel
                                          ? accent.withValues(alpha: 0.20)
                                          : ink.withValues(alpha: 0.08),
                                      pressColor: isSel
                                          ? accent.withValues(alpha: 0.25)
                                          : ink.withValues(alpha: 0.13),
                                      hoverScale: 1.0,
                                      pressScale: 0.985,
                                      child: Row(
                                        children: <Widget>[
                                          SizedBox(
                                            width: 24,
                                            height: 22,
                                            child: Center(
                                              child: _buildGlyph(
                                                context,
                                                item,
                                                settings,
                                                ink,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              item.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: BarType.menuRow.copyWith(
                                                color: ink,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: ink.withValues(
                                                alpha: 0.07,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    style.corner(6),
                                                  ),
                                            ),
                                            child: Text(
                                              _tierLabel(context, item.tier),
                                              style: BarType.caption.copyWith(
                                                fontSize: 10,
                                                color:
                                                    theme.colors.textSecondary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ),
              ],
            ),
        ),
        ),
      ),
    );
  }
}
