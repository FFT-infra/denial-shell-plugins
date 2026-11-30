import 'dart:async';

import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_shell_kit/detached_run.dart';
import 'package:denial_shell_kit/kit_layer.dart';
import 'package:denial_shell_kit/kit_requests.dart';
import 'package:denial_shell_kit/kit_settings.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:flutter/material.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_icons.dart';
import '../bar_preferences.dart' show barSettingsProvider;
import '../bar_settings.dart';
import '../bar_status.dart';
import '../bar_type.dart';
import '../caffeine.dart';
import '../clipboard_history.dart';
import '../clipboard_watch.dart';
import '../command_palette_logic.dart';
import '../l10n.dart';
import '../night_light.dart';
import '../screen_tools.dart';
import 'mac_kit.dart';

_CommandPalettePanelState? _activeCommandPalette;

/// Closes the active Command Palette dialog if open. Returns whether one was closed.
bool closeCommandPalette() {
  final active = _activeCommandPalette;
  if (active == null || active._closing) return false;
  active._dismiss();
  return true;
}

/// Opens (or toggles closed) the unified Command Palette / Launcher centered on the active output.
void showCommandPalette({
  required WidgetRef ref,
  required ShellServices services,
  required int monitorId,
}) {
  if (closeCommandPalette()) return;
  final settings =
      ref.read(barSettingsProvider).value ?? BarSettings.defaults;
  showKitDialog(
    ref: ref,
    width: settings.paletteWidth,
    keyName: KitRequests.commandPalette,
    debugLabel: 'Command Palette',
    builder: (context, close) => CommandPalettePanel(
      services: services,
      monitorId: monitorId,
      onClose: close,
    ),
  );
}

class _PaletteEntry {
  const _PaletteEntry({
    required this.id,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onRun,
    this.leading,
    this.keywords = const <String>[],
    this.priority = 0,
  });

  final String id;
  final PaletteEntryKind kind;
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget? leading;
  final List<String> keywords;
  final int priority;
  final VoidCallback onRun;
}

/// Unified Spotlight/KRunner-style launcher, window switcher,
/// calculator, clipboard search, shell action trigger, and `>` command runner.
class CommandPalettePanel extends ConsumerStatefulWidget {
  const CommandPalettePanel({
    required this.services,
    required this.monitorId,
    required this.onClose,
    super.key,
  });

  final ShellServices services;
  final int monitorId;
  final VoidCallback onClose;

  @override
  ConsumerState<CommandPalettePanel> createState() =>
      _CommandPalettePanelState();
}

class _CommandPalettePanelState extends ConsumerState<CommandPalettePanel> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  final FocusNode _keyFocus = FocusNode(skipTraversal: true);
  int _selected = 0;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _activeCommandPalette = this;
    scheduleMicrotask(() {
      if (mounted) _inputFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    if (identical(_activeCommandPalette, this)) {
      _activeCommandPalette = null;
    }
    _controller.dispose();
    _inputFocus.dispose();
    _keyFocus.dispose();
    super.dispose();
  }

  void _dismiss() {
    if (_closing) return;
    _closing = true;
    widget.onClose();
  }

  void _runEntry(_PaletteEntry entry) {
    _dismiss();
    entry.onRun();
  }

  List<_PaletteEntry> _buildEntries(
    BuildContext context,
    BarSettings settings,
    ParsedPaletteQuery parsed,
  ) {
    final providers = settings.paletteProviders.toSet();
    final apps = ref.watch(widget.services.applications);
    final windows = ref.watch(widget.services.windows(widget.monitorId));
    final clipboard = ref.watch(barClipboardProvider);
    final caffeine = ref.watch(caffeineProvider);

    final out = <_PaletteEntry>[];
    final term = parsed.term;

    // 1. Inline calculator (when query is an expression, unless locked to another prefix).
    if (parsed.prefix == PaletteQueryPrefix.all &&
        providers.contains('calculator')) {
      final calc = paletteCalculatorResult(term);
      if (calc != null) {
        out.add(
          _PaletteEntry(
            id: 'calc:$calc',
            kind: PaletteEntryKind.calculator,
            title: '= $calc',
            subtitle: '$term  ·  ${context.tr('Copy to the clipboard')}',
            icon: BarIcons.grid,
            priority: 9000,
            onRun: () => unawaited(Clipboard.setData(ClipboardData(text: calc))),
          ),
        );
      }
    }

    // 2. Shell command runner (`> cmd` or matching `commands` provider).
    if ((parsed.prefix == PaletteQueryPrefix.command ||
            (parsed.prefix == PaletteQueryPrefix.all &&
                providers.contains('commands') &&
                term.startsWith('/'))) &&
        term.isNotEmpty) {
      final cmdText = term.startsWith('/') ? term.substring(1).trim() : term;
      if (cmdText.isNotEmpty) {
        out.add(
          _PaletteEntry(
            id: 'cmd:$cmdText',
            kind: PaletteEntryKind.command,
            title: cmdText,
            subtitle: context.tr('Run shell command'),
            icon: BarIcons.boltFill,
            priority: 8500,
            onRun: () =>
                unawaited(spawnDetachedFireAndForget('sh', <String>['-c', cmdText])),
          ),
        );
        if (parsed.prefix == PaletteQueryPrefix.command) {
          return out;
        }
      }
    }

    final candidates = <_PaletteEntry>[];

    // 3. Open windows.
    final includeWindows =
        parsed.prefix == PaletteQueryPrefix.windows ||
        (parsed.prefix == PaletteQueryPrefix.all &&
            providers.contains('windows'));
    if (includeWindows) {
      for (final w in windows) {
        candidates.add(
          _PaletteEntry(
            id: 'win:${w.id}',
            kind: PaletteEntryKind.window,
            title: w.title.isEmpty ? w.appId : w.title,
            subtitle: '${context.tr('Window')} · ${w.appId}',
            icon: BarIcons.squareGrid,
            leading: SizedBox.square(
              dimension: 20,
              child: widget.services.buildApplicationIcon(context, w.appId),
            ),
            keywords: <String>[w.appId, 'window'],
            priority: 300,
            onRun: () => widget.services.activateWindow(w.id),
          ),
        );
      }
    }

    // 4. Applications.
    final includeApps =
        parsed.prefix == PaletteQueryPrefix.all && providers.contains('apps');
    if (includeApps) {
      for (final app in apps) {
        candidates.add(
          _PaletteEntry(
            id: 'app:${app.id}',
            kind: PaletteEntryKind.app,
            title: app.name,
            subtitle: app.appId,
            icon: BarIcons.appBadgeFill,
            leading: SizedBox.square(
              dimension: 20,
              child: widget.services.buildApplicationIcon(context, app.appId),
            ),
            keywords: <String>[app.appId, 'app', 'launch'],
            priority: 220,
            onRun: () => unawaited(
              widget.services.launchApplication(
                app.id,
                monitorId: widget.monitorId,
              ),
            ),
          ),
        );
      }
    }

    // 5. Shell actions & toggles.
    final includeActions =
        parsed.prefix == PaletteQueryPrefix.actions ||
        (parsed.prefix == PaletteQueryPrefix.all &&
            providers.contains('actions'));
    if (includeActions) {
      candidates.addAll(<_PaletteEntry>[
        _PaletteEntry(
          id: 'act:overview',
          kind: PaletteEntryKind.action,
          title: context.tr('Toggle Workspace Overview'),
          subtitle: context.tr('Workspaces'),
          icon: BarIcons.squareGrid,
          keywords: const <String>['spaces', 'overview', 'workspaces'],
          priority: 180,
          onRun: () => KitRequests.send(
            BarRequests.workspaceOverview,
            monitorId: widget.monitorId,
          ),
        ),
        _PaletteEntry(
          id: 'act:caffeine',
          kind: PaletteEntryKind.action,
          title: caffeine.active
              ? '${context.tr('Caffeine')} · ${context.tr('On')}'
              : context.tr('Toggle Caffeine'),
          subtitle: context.tr('Keep Awake'),
          icon: BarIcons.boltFill,
          keywords: const <String>['caffeine', 'awake', 'inhibit', 'sleep'],
          priority: 170,
          onRun: () => unawaited(ref.read(caffeineProvider.notifier).toggle()),
        ),
        _PaletteEntry(
          id: 'act:nightlight',
          kind: PaletteEntryKind.action,
          title: context.tr('Toggle Night Light'),
          subtitle: context.tr('Display'),
          icon: BarIcons.sunMax,
          keywords: const <String>['night', 'light', 'gamma', 'warm'],
          priority: 165,
          onRun: () => unawaited(NightLight.toggle()),
        ),
        _PaletteEntry(
          id: 'act:dnd',
          kind: PaletteEntryKind.action,
          title: context.tr('Do Not Disturb'),
          subtitle: context.tr('Focus'),
          icon: BarIcons.bellSlash,
          keywords: const <String>['dnd', 'focus', 'notifications', 'mute'],
          priority: 165,
          onRun: () =>
              ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb(),
        ),
        _PaletteEntry(
          id: 'act:tray',
          kind: PaletteEntryKind.action,
          title: context.tr('Toggle Overflow Tray'),
          subtitle: context.tr('System tray'),
          icon: BarIcons.chevronLeft2,
          keywords: const <String>['tray', 'collapse', 'fold', 'icons'],
          priority: 155,
          onRun: () => KitRequests.send(
            BarRequests.toggleTrayFold,
            monitorId: widget.monitorId,
          ),
        ),
        _PaletteEntry(
          id: 'act:autohide',
          kind: PaletteEntryKind.action,
          title: context.tr('Auto-hide mode'),
          subtitle: context.tr('Menu Bar'),
          icon: BarIcons.rectangle3,
          keywords: const <String>['autohide', 'bar', 'hide'],
          priority: 150,
          onRun: () => KitRequests.send(
            BarRequests.toggleBarAutoHide,
            monitorId: widget.monitorId,
          ),
        ),
        _PaletteEntry(
          id: 'act:cc',
          kind: PaletteEntryKind.action,
          title: context.tr('Control Centre'),
          subtitle: context.tr('Menu Bar'),
          icon: BarIcons.sliderHorizontal3,
          keywords: const <String>['control', 'center', 'settings', 'quick'],
          priority: 150,
          onRun: () => KitRequests.send(
            KitRequests.controlCentre,
            monitorId: widget.monitorId,
          ),
        ),
        _PaletteEntry(
          id: 'act:nc',
          kind: PaletteEntryKind.action,
          title: context.tr('Notification Centre'),
          subtitle: context.tr('Widgets'),
          icon: BarIcons.bellFill,
          keywords: const <String>['notification', 'widgets', 'clock'],
          priority: 150,
          onRun: () => KitRequests.send(
            KitRequests.notificationCentre,
            monitorId: widget.monitorId,
          ),
        ),
        _PaletteEntry(
          id: 'act:clipboard',
          kind: PaletteEntryKind.action,
          title: context.tr('Clipboard History'),
          subtitle: context.tr('Utilities'),
          icon: BarIcons.clipboard,
          keywords: const <String>['clipboard', 'paste', 'history'],
          priority: 150,
          onRun: () => KitRequests.send(
            BarRequests.clipboard,
            monitorId: widget.monitorId,
          ),
        ),
        _PaletteEntry(
          id: 'act:widgets',
          kind: PaletteEntryKind.action,
          title: context.tr('Widget Gallery'),
          subtitle: context.tr('Widgets'),
          icon: BarIcons.plus,
          keywords: const <String>['widget', 'gallery', 'add'],
          priority: 145,
          onRun: () => KitRequests.send(
            BarRequests.widgetGallery,
            monitorId: widget.monitorId,
          ),
        ),
        _PaletteEntry(
          id: 'act:colorpicker',
          kind: PaletteEntryKind.action,
          title: context.tr('Color Picker'),
          subtitle: context.tr('Utilities'),
          icon: BarIcons.paintbrushFill,
          keywords: const <String>['color', 'picker', 'eyedropper', 'hex'],
          priority: 145,
          onRun: () => unawaited(ScreenTools.pickColor()),
        ),
        _PaletteEntry(
          id: 'act:shot:region',
          kind: PaletteEntryKind.action,
          title: context.tr('Screenshot: Region'),
          subtitle: context.tr('Utilities'),
          icon: BarIcons.camera,
          keywords: const <String>['screenshot', 'region', 'capture', 'snip'],
          priority: 144,
          onRun: () => unawaited(ScreenTools.captureRegion()),
        ),
        _PaletteEntry(
          id: 'act:shot:full',
          kind: PaletteEntryKind.action,
          title: context.tr('Screenshot: Full Screen'),
          subtitle: context.tr('Utilities'),
          icon: BarIcons.camera,
          keywords: const <String>['screenshot', 'full', 'capture', 'screen'],
          priority: 143,
          onRun: () => unawaited(ScreenTools.captureFull()),
        ),
        _PaletteEntry(
          id: 'act:shot:delay',
          kind: PaletteEntryKind.action,
          title: context.tr('Screenshot: 3s Delay'),
          subtitle: context.tr('Utilities'),
          icon: BarIcons.clock,
          keywords: const <String>['screenshot', 'delay', 'timer', 'capture'],
          priority: 142,
          onRun: () => unawaited(ScreenTools.captureDelayed(3)),
        ),
        _PaletteEntry(
          id: 'act:wallpaper',
          kind: PaletteEntryKind.action,
          title: context.tr('Change Wallpaper…'),
          subtitle: context.tr('Appearance'),
          icon: BarIcons.paintbrushFill,
          keywords: const <String>['wallpaper', 'background', 'theme'],
          priority: 140,
          onRun: () => unawaited(
            ref.read(denialBridgeProvider).openWallpaperSelector(),
          ),
        ),
        _PaletteEntry(
          id: 'act:settings',
          kind: PaletteEntryKind.action,
          title: context.tr('Shell Settings…'),
          subtitle: context.tr('Menu Bar & Dock'),
          icon: BarIcons.gear,
          keywords: const <String>['settings', 'preferences', 'shell'],
          priority: 140,
          onRun: () => showKitSettings(ref: ref),
        ),
        _PaletteEntry(
          id: 'act:arrange',
          kind: PaletteEntryKind.action,
          title: context.tr('Arrange Icons on Menu Bar'),
          subtitle: context.tr('System tray'),
          icon: BarIcons.resize,
          keywords: const <String>['arrange', 'tray', 'drag', 'icons'],
          priority: 130,
          onRun: TrayFoldBus.toggleArrangeMode,
        ),
        _PaletteEntry(
          id: 'act:lock',
          kind: PaletteEntryKind.action,
          title: context.tr('Lock Screen'),
          subtitle: context.tr('Session'),
          icon: BarIcons.lock,
          keywords: const <String>['lock', 'session', 'screen'],
          priority: 110,
          onRun: () => unawaited(
            ref
                .read(sessionPowerProvider.notifier)
                .request(SessionPowerAction.lock),
          ),
        ),
      ]);
    }

    // 6. Clipboard history.
    final includeClipboard =
        parsed.prefix == PaletteQueryPrefix.clipboard ||
        (parsed.prefix == PaletteQueryPrefix.all &&
            providers.contains('clipboard') &&
            term.isNotEmpty);
    if (includeClipboard) {
      for (final entry in clipboard.limitedEntries(settings.clipboardLimit)) {
        final preview = clipboardPreview(entry.preview);
        if (preview.isEmpty && !entry.isImage) continue;
        candidates.add(
          _PaletteEntry(
            id: 'clip:${entry.id}',
            kind: PaletteEntryKind.clipboard,
            title: entry.isImage && preview.isEmpty
                ? context.tr('Image')
                : preview,
            subtitle: entry.sourceAppId.isEmpty
                ? context.tr('Clipboard')
                : '${context.tr('Clipboard')} · ${entry.sourceAppId}',
            icon: BarIcons.clipboard,
            keywords: <String>[preview, entry.sourceAppId, 'clipboard'],
            priority: parsed.prefix == PaletteQueryPrefix.clipboard ? 240 : 90,
            onRun: () => unawaited(
              ref.read(barClipboardProvider.notifier).activate(entry.id),
            ),
          ),
        );
      }
    }

    final ranked = term.isEmpty
        ? (candidates..sort((a, b) => b.priority.compareTo(a.priority)))
        : rankPaletteItems<_PaletteEntry>(
            candidates,
            term,
            (e) => e.title,
            subtitleOf: (e) => e.subtitle,
            keywordsOf: (e) => e.keywords,
            basePriorityOf: (e) => e.priority,
          );
    out.addAll(ranked);
    if (out.length > settings.paletteMaxResults) {
      return out.sublist(0, settings.paletteMaxResults);
    }
    return out;
  }

  String _kindBadge(BuildContext context, PaletteEntryKind kind) =>
      switch (kind) {
        PaletteEntryKind.app => context.tr('App'),
        PaletteEntryKind.window => context.tr('Window'),
        PaletteEntryKind.calculator => context.tr('Calculator'),
        PaletteEntryKind.action => context.tr('Action'),
        PaletteEntryKind.clipboard => context.tr('Clipboard'),
        PaletteEntryKind.command => context.tr('Command'),
      };

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final parsed = parsePaletteQuery(_controller.text);
    final entries = _buildEntries(context, settings, parsed);
    final selected = entries.isEmpty
        ? -1
        : _selected.clamp(0, entries.length - 1);

    return KeyboardListener(
      focusNode: _keyFocus,
      onKeyEvent: (event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) return;
        if (event.logicalKey == LogicalKeyboardKey.escape) {
          _dismiss();
        } else if (event.logicalKey == LogicalKeyboardKey.arrowDown &&
            entries.isNotEmpty) {
          setState(() => _selected = (selected + 1) % entries.length);
        } else if (event.logicalKey == LogicalKeyboardKey.arrowUp &&
            entries.isNotEmpty) {
          setState(
            () => _selected = (selected - 1 + entries.length) % entries.length,
          );
        } else if ((event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
            selected >= 0 &&
            selected < entries.length) {
          _runEntry(entries[selected]);
        }
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: theme.colors.textPrimary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(style.corner(10)),
                border: Border.all(
                  color: theme.colors.textPrimary.withValues(alpha: 0.12),
                ),
              ),
              child: Row(
                children: <Widget>[
                  BarGlyph(
                    BarIcons.search,
                    size: 16,
                    color: theme.colors.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Material(
                      type: MaterialType.transparency,
                      child: TextField(
                        controller: _controller,
                        focusNode: _inputFocus,
                        style: BarType.title.copyWith(
                          color: theme.colors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          hintText: context.tr(
                            'Search apps, windows, math, > command…',
                          ),
                          hintStyle: BarType.menuRow.copyWith(
                            color: theme.colors.textSecondary,
                          ),
                        ),
                        onChanged: (_) => setState(() => _selected = 0),
                        onSubmitted: (_) {
                          if (selected >= 0 && selected < entries.length) {
                            _runEntry(entries[selected]);
                          }
                        },
                      ),
                    ),
                  ),
                  if (_controller.text.isNotEmpty)
                    Pressable(
                      onTap: () {
                        _controller.clear();
                        setState(() => _selected = 0);
                      },
                      scale: Pressable.small,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: BarGlyph(
                          BarIcons.xmark,
                          size: 13,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              context.tr(
                'Prefixes: > command · w: windows · a: actions · c: clipboard',
              ),
              style: BarType.caption.copyWith(
                color: theme.colors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text(
                    context.tr('No matching results'),
                    style: BarType.menuRow.copyWith(
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 2),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final active = index == selected;
                    return Pressable(
                      onTap: () => _runEntry(entry),
                      wash: true,
                      shape: BorderRadius.circular(style.corner(8)),
                      builder: (context, hovered, pressed) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: active
                              ? accent.withValues(alpha: 0.16)
                              : hovered
                              ? theme.colors.textPrimary.withValues(alpha: 0.06)
                              : null,
                          borderRadius: BorderRadius.circular(style.corner(8)),
                        ),
                        child: Row(
                          children: <Widget>[
                            entry.leading ??
                                BarGlyph(
                                  entry.icon,
                                  size: 17,
                                  color: active
                                      ? accent
                                      : theme.colors.textSecondary,
                                ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Text(
                                    entry.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: BarType.title.copyWith(
                                      color: theme.colors.textPrimary,
                                    ),
                                  ),
                                  if (entry.subtitle.isNotEmpty)
                                    Text(
                                      entry.subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: BarType.caption.copyWith(
                                        color: theme.colors.textSecondary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: (active ? accent : theme.colors.textPrimary)
                                    .withValues(alpha: active ? 0.20 : 0.07),
                                borderRadius: BorderRadius.circular(
                                  style.pill(16),
                                ),
                              ),
                              child: Text(
                                _kindBadge(context, entry.kind),
                                style: BarType.caption.copyWith(
                                  color: active
                                      ? accent
                                      : theme.colors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      child: const SizedBox.shrink(),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
