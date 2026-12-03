import 'dart:async';
import 'dart:io' show Platform;

import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show logindServiceProvider;
import 'package:denial_shell_kit/kit_layer.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:denial_shell_kit/kit_system_settings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_button.dart';
import 'package:denial_design/kit_icons.dart';
import 'bar_menu.dart';
import 'bar_preferences.dart';
import 'bar_settings.dart';
import 'bar_tokens.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_services/caffeine.dart';
import 'l10n.dart';
import 'panels/utility_widgets.dart' show ShortcutsPopover;
import 'package:denial_services/recent_items.dart';

class BarSystemMenu extends StatelessWidget {
  const BarSystemMenu({
    required this.glyph,
    required this.open,
    required this.ink,
    required this.onToggle,
    this.onOpenLauncher,
    this.horizontal = true,
    super.key,
  });

  final Widget glyph;
  final bool open;
  final Color ink;
  final VoidCallback onToggle;
  final VoidCallback? onOpenLauncher;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final arch = KitStyle.of(context).archetype;
    if (arch == KitShellArchetype.cosmic && horizontal) {
      return BarButton(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        open: open,
        ink: ink,
        onTap: onOpenLauncher ?? onToggle,
        onSecondaryTap: onOpenLauncher != null ? onToggle : null,
        child: Text(
          context.tr('Applications'),
          maxLines: 1,
          style: BarType.caption.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: ink,
          ),
        ),
      );
    }
    return BarButton(
      width: BarTokens.systemMenuWidth,
      padding: EdgeInsets.zero,
      open: open,
      ink: ink,
      onTap: onToggle,
      onSecondaryTap: onOpenLauncher,
      child: SizedBox(
        width: BarTokens.systemMenuGlyph,
        height: BarTokens.systemMenuGlyph,
        child: glyph,
      ),
    );
  }
}

String _identity(String appId) {
  final lower = appId.toLowerCase();
  return lower.endsWith('.desktop')
      ? lower.substring(0, lower.length - 8)
      : lower;
}

List<BarMenuEntry> _recentEntries(
  BuildContext context,
  WidgetRef ref,
  ShellServices services,
) {
  final settings = ref.read(barSettingsProvider).value;
  final clearedAt = settings == null || settings.recentsClearedAt == 0
      ? null
      : DateTime.fromMillisecondsSinceEpoch(settings.recentsClearedAt);
  final catalog = ref.read(services.applications);
  final byIdentity = <String, LaunchableApplication>{};
  for (final application in catalog) {
    byIdentity.putIfAbsent(_identity(application.appId), () => application);
    for (final id in application.windowAppIds) {
      byIdentity.putIfAbsent(_identity(id), () => application);
    }
  }
  final applications = <LaunchableApplication>[];
  if (clearedAt == null) {
    for (final id in readRecentApplicationIds()) {
      final application = byIdentity[_identity(id)];
      if (application == null || applications.contains(application)) continue;
      applications.add(application);
      if (applications.length == 10) break;
    }
  }
  final documents = readRecentDocuments(clearedAt: clearedAt);
  final places = (settings?.recentPlaces ?? true)
      ? readPlaces()
      : const <Place>[];
  final folders = places.where((place) => !place.remote).toList();
  final servers = places.where((place) => place.remote).toList();
  if (applications.isEmpty && documents.isEmpty && places.isEmpty) {
    return <BarMenuEntry>[
      BarMenuItem(label: context.tr('No Recent Items'), enabled: false),
    ];
  }
  return <BarMenuEntry>[
    if (applications.isNotEmpty) BarMenuHeader(context.tr('Applications')),
    for (final application in applications)
      BarMenuItem(
        label: application.name,
        leading: services.buildApplicationIcon(context, application.appId),
        onSelected: () => services.launchApplication(application.id),
      ),
    if (applications.isNotEmpty && documents.isNotEmpty)
      const BarMenuSeparator(),
    if (documents.isNotEmpty) BarMenuHeader(context.tr('Documents')),
    for (final document in documents)
      BarMenuItem(
        label: document.name,
        icon: document.directory ? BarIcons.folder : BarIcons.doc,
        onSelected: () => openPath(document.path),
      ),
    for (final (title, group, icon) in <(String, List<Place>, IconData)>[
      ('Places', folders, BarIcons.folder),
      ('Servers', servers, BarIcons.globe),
    ])
      if (group.isNotEmpty) ...<BarMenuEntry>[
        if (applications.isNotEmpty ||
            documents.isNotEmpty ||
            icon == BarIcons.globe && folders.isNotEmpty)
          const BarMenuSeparator(),
        BarMenuHeader(context.tr(title)),
        for (final place in group)
          BarMenuItem(
            label: place.label,
            icon: icon,
            onSelected: () => openPath(place.uri),
          ),
      ],
    const BarMenuSeparator(),
    BarMenuItem(
      label: context.tr('Clear Menu'),
      onSelected: () => ref
          .read(barSettingsProvider.notifier)
          .save(
            (current) => current.copyWith(
              recentsClearedAt: DateTime.now().millisecondsSinceEpoch,
            ),
          ),
    ),
  ];
}

/// A malformed history file must not take the whole menu down with it.
List<BarMenuEntry> _safeRecentEntries(
  BuildContext context,
  WidgetRef ref,
  ShellServices services,
) {
  try {
    return _recentEntries(context, ref, services);
  } on Object {
    return <BarMenuEntry>[
      BarMenuItem(label: context.tr('No Recent Items'), enabled: false),
    ];
  }
}

/// The system menu in macOS's order. Holding Alt or Shift swaps in the
/// variants a Mac shows: actions without their confirmation, and Force Quit
/// aimed at the frontmost application.
List<BarMenuEntry> systemMenuEntries(
  BuildContext context,
  WidgetRef ref, {
  required ShellServices services,
  required String? frontAppName,
  required VoidCallback onAbout,
  required VoidCallback onBarSettings,
  required VoidCallback onForceQuit,
  required VoidCallback? onForceQuitFront,
  required ValueChanged<SessionPowerAction> onConfirm,
  VoidCallback? onCaffeine,
  VoidCallback? onShortcuts,
}) {
  final settings = ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
  final session = ref.watch(sessionPowerProvider);
  final logind = ref.watch(logindServiceProvider);
  final power = ref.read(sessionPowerProvider.notifier);
  final caffeine = ref.watch(caffeineProvider);
  bool can(SessionPowerAction action) =>
      session.busyAction == null &&
      session.availabilityFor(action).enabled;
  final canSuspend = can(SessionPowerAction.suspend);
  final canReboot = can(SessionPowerAction.reboot);
  final canPowerOff = can(SessionPowerAction.powerOff);
  final canLock = can(SessionPowerAction.lock);
  final canLogOut =
      session.busyAction == null &&
      (session.availabilityFor(SessionPowerAction.logout).enabled ||
          logind.currentSnapshot.serviceAvailable);
  final userName =
      (Platform.environment['USER'] ?? Platform.environment['LOGNAME'] ?? '')
          .trim();

  Future<void> triggerImmediate(SessionPowerAction action) async {
    await power.request(action);
    await power.confirm();
  }

  return <BarMenuEntry>[
    BarMenuItem(
      label: context.tr('About This System'),
      icon: BarIcons.display,
      onSelected: onAbout,
    ),
    const BarMenuSeparator(),
    BarMenuItem(
      label: context.tr('System Settings…'),
      icon: BarIcons.gear,
      onSelected: () => ref
          .read(denialBridgeProvider)
          .launchApplication(kitSystemSettingsCommand()),
    ),
    if (settings.systemMenuShowShellSettings)
      BarMenuItem(
        label: context.tr('Shell Settings…'),
        icon: BarIcons.sliderHorizontal3,
        onSelected: onBarSettings,
      ),
    if (settings.systemMenuShowWallpaper)
      BarMenuItem(
        label: context.tr('Change Wallpaper…'),
        icon: BarIcons.paintbrushFill,
        onSelected: () =>
            unawaited(ref.read(denialBridgeProvider).openWallpaperSelector()),
      ),
    if (settings.systemMenuShowCaffeine)
      BarMenuItem(
        label: context.tr('Caffeine'),
        icon: caffeine.active ? BarIcons.boltFill : BarIcons.bolt,
        checked: caffeine.active,
        badge: caffeine.isTimed ? caffeine.formattedRemaining : null,
        onSelected: () => unawaited(ref.read(caffeineProvider.notifier).toggle()),
        alternate: onCaffeine == null
            ? null
            : BarMenuItem(
                label: context.tr('Keep Awake'),
                icon: BarIcons.boltFill,
                onSelected: onCaffeine,
              ),
      ),
    if (settings.systemMenuShowShortcuts)
      BarMenuItem(
        label: context.tr('Shortcuts Cheat Sheet'),
        icon: BarIcons.squareGrid,
        onSelected:
            onShortcuts ??
            () => showKitDialog(
              ref: ref,
              width: 380,
              builder: (_, _) => const ShortcutsPopover(),
            ),
      ),
    const BarMenuSeparator(),
    BarMenuItem(
      label: context.tr('Recent Items'),
      submenu: _safeRecentEntries(context, ref, services),
    ),
    const BarMenuSeparator(),
    BarMenuItem(
      label: context.tr('Force Quit…'),
      onSelected: onForceQuit,
      alternate: frontAppName == null
          ? null
          : BarMenuItem(
              label: context.tr('Force Quit “{}”', frontAppName),
              onSelected: onForceQuitFront,
            ),
    ),
    if (canSuspend || canReboot || canPowerOff) const BarMenuSeparator(),
    if (canSuspend)
      BarMenuItem(
        label: context.tr('Sleep'),
        onSelected: () => unawaited(power.request(SessionPowerAction.suspend)),
      ),
    if (canReboot)
      BarMenuItem(
        label: context.tr('Restart…'),
        onSelected: () => onConfirm(SessionPowerAction.reboot),
        alternate: BarMenuItem(
          label: context.tr('Restart'),
          onSelected: () =>
              unawaited(triggerImmediate(SessionPowerAction.reboot)),
        ),
      ),
    if (canPowerOff)
      BarMenuItem(
        label: context.tr('Shut Down…'),
        onSelected: () => onConfirm(SessionPowerAction.powerOff),
        alternate: BarMenuItem(
          label: context.tr('Shut Down'),
          onSelected: () =>
              unawaited(triggerImmediate(SessionPowerAction.powerOff)),
        ),
      ),
    if (canLock || canLogOut) const BarMenuSeparator(),
    if (canLock)
      BarMenuItem(
        label: context.tr('Lock Screen'),
        onSelected: () => unawaited(power.request(SessionPowerAction.lock)),
      ),
    if (canLogOut)
      BarMenuItem(
        label: userName.isEmpty
            ? context.tr('Log Out…')
            : context.tr('Log Out “{}”…', userName),
        onSelected: () => onConfirm(SessionPowerAction.logout),
        alternate: BarMenuItem(
          label: userName.isEmpty
              ? context.tr('Log Out')
              : context.tr('Log Out “{}”', userName),
          onSelected: () =>
              unawaited(triggerImmediate(SessionPowerAction.logout)),
        ),
      ),
  ];
}
