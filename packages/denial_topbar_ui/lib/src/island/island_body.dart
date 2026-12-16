import 'dart:async' show unawaited;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show systemActionsServiceProvider;
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_sdk/system.dart' show BatteryStatus;
import 'package:denial_services/kit_mpris.dart';
import 'package:denial_services/kit_requests.dart';
import 'package:denial_services/mic_watch.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/screen_tools.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_settings.dart';
import '../l10n.dart';
import '../panels/popovers.dart' show outputDeviceIcon;
import 'island_cards.dart';
import 'island_drop_shelf.dart';
import 'island_face.dart' show IslandNoticeIcon;
import 'island_hud_controller.dart';
import 'island_lyric_source.dart';
import 'island_motion.dart';
import 'island_parts.dart';
import 'island_skin.dart';
import 'island_subline.dart';
import 'island_timer.dart';

/// The size the outline opens to for [kind]'s expanded card.
Size islandCardSize(
  IslandKind kind, {
  required int progressCount,
  required bool noticeAnswers,
}) => switch (kind) {
  IslandKind.notice => Size(
    400,
    noticeAnswers ? IslandNoticeCard.answered : IslandNoticeCard.plain,
  ),
  IslandKind.charging => const Size(360, 112),
  IslandKind.timer => const Size(400, 128),
  IslandKind.recording => const Size(380, 128),
  IslandKind.progress => Size(
    400,
    32 +
        IslandProgressCard.row *
            progressCount.clamp(1, IslandMetrics.progressRows) +
        (progressCount > 1 ? 0 : 14),
  ),
  IslandKind.home => const Size(420, 188),
  _ => const Size(420, 190),
};

double islandCardRadius(IslandSkin skin, IslandKind kind, Size size) =>
    skin.corner(
      kind == IslandKind.media || kind == IslandKind.track ? 38 : 32,
      size.shortestSide,
    );

/// The answers a notification offers, apart from the default tap action.
List<DesktopNotificationAction> islandNoticeAnswers(DesktopNotification note) =>
    <DesktopNotificationAction>[
      for (final action in note.actions)
        if (action.key != 'default' && action.label.trim().isNotEmpty) action,
    ].take(3).toList();

String islandDurationSpan(BuildContext context, Duration span) {
  final hours = span.inHours;
  final minutes = span.inMinutes % 60;
  final short = context.tr('{} min', minutes);
  return hours > 0 ? '${context.tr('{} h', hours)} $short' : short;
}

/// Hosts the animated card transition and pagination dots inside the open
/// Dynamic Island outline.
class IslandCardLayer extends StatelessWidget {
  const IslandCardLayer({
    required this.card,
    required this.cardFrom,
    required this.pages,
    required this.body,
    required this.onPickPage,
    super.key,
  });

  final IslandKind card;
  final Offset cardFrom;
  final List<IslandKind> pages;
  final Widget body;
  final ValueChanged<int> onPickPage;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          IslandSwap(
            from: cardFrom,
            distance: 28,
            child: KeyedSubtree(key: ValueKey<IslandKind>(card), child: body),
          ),
          if (pages.length > 1 && pages.contains(card))
            Positioned(
              left: 0,
              right: 0,
              bottom: 2,
              child: Center(
                child: IslandPageDots(
                  count: pages.length,
                  index: pages.indexOf(card),
                  onPick: onPickPage,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Renders the expanded card content for the active [card] kind.
class IslandExpandedBody extends ConsumerWidget {
  const IslandExpandedBody({
    required this.card,
    required this.skin,
    required this.services,
    required this.monitorId,
    required this.settings,
    required this.hud,
    required this.playback,
    required this.note,
    required this.battery,
    required this.plugged,
    required this.progress,
    required this.timeLabel,
    required this.dateLabel,
    required this.dateLabelFor,
    required this.workspace,
    required this.onControlCenter,
    required this.onNotifications,
    required this.subline,
    required this.lyrics,
    required this.localLyrics,
    required this.coverRepaint,
    required this.showInlineCover,
    required this.onClose,
    required this.onDismissNotice,
    required this.onRequestState,
    super.key,
  });

  final IslandKind card;
  final IslandSkin skin;
  final ShellServices services;
  final int monitorId;
  final BarSettings settings;
  final IslandHudController hud;
  final MprisPlaybackState? playback;
  final DesktopNotification? note;
  final BatteryStatus battery;
  final bool plugged;
  final Map<String, double> progress;
  final String timeLabel;
  final String dateLabel;
  final String Function(BuildContext context, DateTime now)? dateLabelFor;
  final Widget? workspace;
  final VoidCallback? onControlCenter;
  final VoidCallback? onNotifications;
  final IslandSubline? subline;
  final IslandLyricSource lyrics;
  final IslandLyricSource localLyrics;
  final Listenable coverRepaint;
  final bool Function() showInlineCover;
  final VoidCallback onClose;
  final void Function(int noteId) onDismissNotice;
  final VoidCallback onRequestState;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    return switch (card) {
      IslandKind.timer => _buildTimerCard(context, now),
      IslandKind.recording => _buildRecordingCard(context, ref, now),
      IslandKind.progress => _buildProgressCard(context, ref),
      IslandKind.home => _buildHomeCard(context, ref, now),
      IslandKind.notice => _buildNoticeCard(context, ref),
      IslandKind.charging => _buildChargeCard(context, ref),
      _ => _buildMediaCard(context, ref),
    };
  }

  Widget _buildTimerCard(BuildContext context, DateTime now) {
    return IslandTimerCard(
      remaining: clockSpan(islandTimer.remaining(now)),
      fraction: islandTimerFraction(now),
      paused: islandTimer.paused,
      caption: context.tr(islandTimer.paused ? 'Paused' : 'Timer'),
      detail: context.tr('of {}', clockSpan(islandTimer.total)),
      onToggle: () => islandTimer.toggle(DateTime.now()),
      onAdd: () => islandTimer.add(const Duration(minutes: 1), DateTime.now()),
      onCancel: islandTimer.cancel,
    );
  }

  Widget _buildRecordingCard(
    BuildContext context,
    WidgetRef ref,
    DateTime now,
  ) {
    final speakers = micWatch.value;
    return IslandRecordingCard(
      elapsed: clockSpan(now.difference(hud.recordingSince ?? now)),
      caption: context.tr('Screen Recording'),
      detail: speakers.isEmpty
          ? ''
          : context.tr('Microphone: {}', speakers.first),
      onStop: () => ref.read(screenRecordingProvider.notifier).toggle(),
    );
  }

  Widget _buildProgressCard(BuildContext context, WidgetRef ref) {
    return IslandProgressCard(
      entries: <IslandProgressEntry>[
        for (final entry in progress.entries.take(IslandMetrics.progressRows))
          IslandProgressEntry(
            icon: services.buildApplicationIcon(context, entry.key),
            name: islandAppLabel(ref, services, entry.key),
            value: entry.value,
          ),
      ],
    );
  }

  Widget _buildHomeCard(BuildContext context, WidgetRef ref, DateTime now) {
    void startTimer(int minutes) {
      islandTimer.start(Duration(minutes: minutes), DateTime.now());
      onClose();
    }

    void go(VoidCallback? action) {
      onClose();
      action?.call();
    }

    final notices = ref.watch(desktopNotificationsProvider);
    final latest = settings.activityNotifications
        ? notices.groups.firstOrNull?.members.firstOrNull?.notification
        : null;
    final homeNow = timeLabel.isEmpty
        ? (ref.watch(services.clock).value ?? now)
        : null;
    final timeText = timeLabel.isNotEmpty
        ? timeLabel
        : services.strings(context).time(homeNow!);
    final dateText = dateLabel.isNotEmpty
        ? dateLabel
        : (dateLabelFor != null && homeNow != null
              ? dateLabelFor!(context, homeNow)
              : '');
    final archName = KitStyle.of(context).archetype.name;
    final customModuleId =
        islandHomeModuleId.value ?? 'panel.island.$archName';
    final customSpec = kitModules.byId(customModuleId);
    if (customSpec != null) {
      return Padding(
        padding: const EdgeInsets.all(10),
        child: KitModPanelScope(
          callbacks: const KitModPanelCallbacks(surfaceId: 'island.home'),
          child: KitModRenderer(
            spec: customSpec,
            host: customSpec.hosts.contains(KitModHost.island)
                ? KitModHost.island
                : KitModHost.widget,
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        islandHomeActions,
        islandDropShelf,
        NightLight.enabled,
      ]),
      builder: (context, _) => IslandHomeCard(
        time: timeText,
        date: dateText,
        workspace: workspace,
        nothing: context.tr('No Notifications'),
        shelf: islandDropShelf.isNotEmpty
            ? IslandDropShelfStrip(
                store: islandDropShelf,
                onAfterOpen: onClose,
              )
            : null,
        digest: latest == null
            ? null
            : IslandDigest(
                icon: IslandNoticeIcon(
                  services: services,
                  note: latest,
                  glyph: 16,
                  skin: skin,
                ),
                title: latest.summary.isEmpty
                    ? latest.appName
                    : latest.summary.replaceAll('\n', ' '),
                body: latest.body.replaceAll('\n', ' '),
                unread: notices.unreadCount,
              ),
        onDigest: () => go(onNotifications),
        trailing: battery.capacity == null
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    '${battery.capacity}%',
                    style: BarType.islandLabel.copyWith(color: skin.dim),
                  ),
                  const SizedBox(width: 6),
                  BatteryGlyph(
                    level: battery.capacity! / 100,
                    colour: plugged ? macGreen : skin.ink,
                    charging: plugged,
                    width: 24,
                  ),
                ],
              ),
        actions: <IslandHomeAction>[
          if (settings.activityTimer)
            for (final minutes in settings.islandTimers)
              IslandHomeAction(
                icon: BarIcons.timer,
                label: context.tr('{}m', minutes),
                onTap: () => startTimer(minutes),
              ),
          ..._buildHomeActions(ref, notices.doNotDisturb, go),
        ],
      ),
    );
  }

  List<IslandHomeAction> _buildHomeActions(
    WidgetRef ref,
    bool doNotDisturb,
    void Function(VoidCallback? action) go,
  ) {
    ensureIslandHomeActionsLoaded();
    final recording = ref.watch(
      screenRecordingProvider.select((s) => s.recording),
    );
    final isDark = ref.watch(shellSettingsProvider.select(kitSystemIsDark));
    final built = <IslandHomeAction>[];
    for (final id in islandHomeActions.value) {
      switch (id) {
        case 'dnd':
          built.add(
            IslandHomeAction(
              icon: doNotDisturb ? BarIcons.moonFill : BarIcons.moon,
              on: doNotDisturb,
              onTap: ref
                  .read(desktopNotificationsProvider.notifier)
                  .toggleDoNotDisturb,
            ),
          );
        case 'cc':
          built.add(
            IslandHomeAction(
              icon: BarIcons.sliderHorizontal3,
              onTap: () => go(onControlCenter),
            ),
          );
        case 'nc':
          built.add(
            IslandHomeAction(
              icon: BarIcons.bell,
              onTap: () => go(onNotifications),
            ),
          );
        case 'search':
          built.add(
            IslandHomeAction(
              icon: BarIcons.search,
              onTap: () => go(
                () => KitRequests.triggerSearch(
                  fallback: services.toggleLauncher,
                  monitorId: monitorId,
                ),
              ),
            ),
          );
        case 'screenshot':
          built.add(
            IslandHomeAction(
              icon: BarIcons.camera,
              onTap: () => go(() {
                ScreenTools.watchCompositorScreenshot();
                ref.read(systemActionsServiceProvider).takeScreenshot();
              }),
            ),
          );
        case 'recording':
          built.add(
            IslandHomeAction(
              icon: BarIcons.circleFill,
              on: recording,
              onTap: () =>
                  go(() => ref.read(screenRecordingProvider.notifier).toggle()),
            ),
          );
        case 'night':
          built.add(
            IslandHomeAction(
              icon: NightLight.enabled.value
                  ? BarIcons.sunMaxFill
                  : BarIcons.sunMax,
              on: NightLight.enabled.value,
              onTap: () {
                unawaited(
                  NightLight.toggle().whenComplete(onRequestState),
                );
                onRequestState();
              },
            ),
          );
        case 'dark':
          built.add(
            IslandHomeAction(
              icon: BarIcons.circleHalf,
              on: isDark,
              onTap: () => setKitSystemDarkMode(ref, !isDark),
            ),
          );
        case 'lock':
          built.add(
            IslandHomeAction(
              icon: BarIcons.lockFill,
              onTap: () => go(
                () => ref
                    .read(sessionPowerProvider.notifier)
                    .request(SessionPowerAction.lock),
              ),
            ),
          );
      }
    }
    return built;
  }

  Widget _buildNoticeCard(BuildContext context, WidgetRef ref) {
    final current = note;
    final notifications = ref.read(desktopNotificationsProvider.notifier);
    return IslandNoticeCard(
      icon: IslandNoticeIcon(
        services: services,
        note: current,
        glyph: 22,
        skin: skin,
      ),
      app: current == null
          ? ''
          : (current.appName.isEmpty ? current.sender : current.appName),
      summary: (current?.summary ?? '').replaceAll('\n', ' '),
      body: (current?.body ?? '').replaceAll('\n', ' '),
      actions: <(String, VoidCallback)>[
        if (current != null)
          for (final action in islandNoticeAnswers(current))
            (
              action.label,
              () {
                notifications.invokeAction(current.id, action.key);
                onDismissNotice(current.id);
              },
            ),
      ],
      onOpen: current == null
          ? null
          : () {
              notifications.invokeDefaultAction(current.id);
              onDismissNotice(current.id);
            },
      onDismiss: current == null
          ? null
          : () {
              notifications.hideBanner(current.id);
              onDismissNotice(current.id);
            },
    );
  }

  Widget _buildChargeCard(BuildContext context, WidgetRef ref) {
    final cell = ref.watch(
      upowerProvider.select((state) => state.snapshot?.batteries.firstOrNull),
    );
    final left = plugged ? cell?.timeToFull : cell?.timeToEmpty;
    final full = plugged && (battery.capacity ?? 0) >= 100;
    return IslandChargeCard(
      percent: battery.capacity ?? 0,
      plugged: plugged,
      label: context.tr(
        full
            ? 'Battery Full'
            : plugged
            ? 'Charging'
            : islandIsBatteryLow(plugged, battery.capacity)
            ? 'Low Battery'
            : 'On Battery',
      ),
      detail: left != null && left > Duration.zero
          ? context.tr(
              plugged ? '{} until full' : '{} remaining',
              islandDurationSpan(context, left),
            )
          : '',
    );
  }

  Widget _buildMediaCard(BuildContext context, WidgetRef ref) {
    final commands = ref.watch(services.mediaCommands);
    // Where the sound goes, when the shell lists its outputs.
    final audioState = ref.watch(audioDevicesProvider);
    final availableOutputs = audioState.devices
        .where((d) => d.available || d.active)
        .toList();
    final output = availableOutputs.where((d) => d.active).firstOrNull;
    final IslandSubline lyricSource = settings.islandOnlineLyrics
        ? lyrics
        : localLyrics;
    final currentPlayback = playback;
    return IslandMediaCard(
      playback: currentPlayback,
      onPrevious: () {
        hud.wentBack = DateTime.now();
        commands.previous();
      },
      onPlayPause: commands.playPause,
      onNext: () {
        hud.wentBack = null;
        commands.next();
      },
      onSeek: currentPlayback != null && currentPlayback.length > Duration.zero
          ? (target) => unawaited(
              KitMprisControl.seekTo(
                target: target,
                currentPosition: currentPlayback.positionAt(DateTime.now()),
              ),
            )
          : null,
      turn: hud.trackTurn,
      subline:
          subline?.line ??
          (settings.islandLyricsEnabled ? lyricSource.line : null),
      output: output == null
          ? ''
          : (output.description.isEmpty ? output.name : output.description),
      outputIcon: output == null ? null : outputDeviceIcon(output),
      onSwitchOutput: availableOutputs.length > 1
          ? () {
              final idx = availableOutputs.indexWhere((d) => d.active);
              final next =
                  availableOutputs[(idx + 1) % availableOutputs.length];
              ref.read(audioDevicesProvider.notifier).select(next.name);
            }
          : null,
      coverSlot: IslandMetrics.bigCover,
      padding: IslandMetrics.pad,
      nothing: context.tr('Not Playing'),
      coverRepaint: coverRepaint,
      showInlineCover: showInlineCover,
    );
  }
}
