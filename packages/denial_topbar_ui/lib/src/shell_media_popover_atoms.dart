import 'dart:async';

import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/widgets.dart' show VoidCallback;

import 'panels/media_atoms.dart';
import 'panels/media_popover.dart'
    show MediaPlayersLayout, MediaPlayersPopover, MediaPopoverHeader;
import 'surface/shell_notifications_stack_atom.dart';
import 'surface/shell_window_preview_atom.dart';

bool _mediaAndSurfaceAtomsRegistered = false;

VoidCallback? _resolveBackAction(KitModPanelCallbacks cb) {
  if (cb.onBack != null) return cb.onBack;
  final sid = cb.surfaceId ?? '';
  if (sid.isEmpty) return null;
  final out = cb.output?.name ?? '';
  if (shellSurfaceRuntime.activeSubpage(sid, outputName: out) == null) {
    return null;
  }
  return () => unawaited(
    shellActions.dispatch(
      ShellActionEnvelope(
        id: 'surface.pop_subpage',
        target: ShellActionTarget(
          surfaceId: sid,
          outputName: out.isEmpty ? null : out,
        ),
      ),
    ),
  );
}

VoidCallback _resolveCloseAction(KitModPanelCallbacks cb) =>
    cb.onClose ??
    () => unawaited(
      shellActions.dispatch(const ShellActionEnvelope(id: 'surface.close')),
    );

/// Registers the composable media popover atoms (`media.*`) plus the native
/// `window.preview` and `notifications.stack` (D2) atoms into [kitModAtoms].
void registerShellMediaAndSurfaceAtoms(ShellServices services) {
  if (_mediaAndSurfaceAtomsRegistered) return;
  _mediaAndSurfaceAtomsRegistered = true;

  kitModAtoms.registerAll(<KitModAtomSpec>[
    KitModAtomSpec(
      id: 'media.header',
      label: 'Now Playing Header',
      zhLabel: '正在播放顶栏',
      icon: 'play.circle.fill',
      description: 'Now Playing header title with back navigation button',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return MediaPopoverHeader(onBack: _resolveBackAction(cb));
      },
    ),
    KitModAtomSpec(
      id: 'media.players',
      label: 'Media Players List',
      zhLabel: '媒体播放器列表',
      icon: 'play.circle.fill',
      description:
          'Expandable active MPRIS players with scrubber, artwork, and controls',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'layout',
          label: 'Players Layout',
          zhLabel: '多播放器布局',
          type: KitModAtomOptionType.choice,
          defaultValue: 'accordion',
          choices: <KitModAtomChoice>[
            KitModAtomChoice(
              value: 'accordion',
              label: 'Accordion',
              zhLabel: '手风琴聚焦',
            ),
            KitModAtomChoice(
              value: 'expanded',
              label: 'All Expanded',
              zhLabel: '全部展开',
            ),
            KitModAtomChoice(
              value: 'compact',
              label: 'Compact',
              zhLabel: '紧凑条',
            ),
          ],
        ),
        KitModAtomOption(
          key: 'showProgress',
          label: 'Show Progress Bar',
          zhLabel: '显示播放进度条',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'showTimestamps',
          label: 'Show Elapsed & Remaining Time',
          zhLabel: '显示播放时间戳',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'showArtwork',
          label: 'Show Album Artwork',
          zhLabel: '显示专辑封面',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'showBadge',
          label: 'Show Source App Badge',
          zhLabel: '显示应用角标',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'maxPlayers',
          label: 'Max Visible Players',
          zhLabel: '最多显示播放器数量',
          type: KitModAtomOptionType.number,
          defaultValue: 8,
          min: 1,
          max: 12,
          step: 1,
        ),
      ],
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return MediaPlayersPopover(
          services: services,
          onClose: _resolveCloseAction(cb),
          layout: MediaPlayersLayout.parse(options['layout']),
          showProgress: options['showProgress'] is bool
              ? options['showProgress'] as bool
              : true,
          showTimestamps: options['showTimestamps'] is bool
              ? options['showTimestamps'] as bool
              : true,
          showArtwork: options['showArtwork'] is bool
              ? options['showArtwork'] as bool
              : true,
          showBadge: options['showBadge'] is bool
              ? options['showBadge'] as bool
              : true,
          maxPlayers: options['maxPlayers'] is num
              ? (options['maxPlayers'] as num).round()
              : 8,
        );
      },
    ),
    KitModAtomSpec(
      id: 'media.artwork',
      label: 'Media Artwork',
      zhLabel: '媒体封面',
      icon: 'photo',
      description:
          'Active media cover art or local video thumbnail with optional app badge',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'size',
          label: 'Artwork Size (px)',
          zhLabel: '封面尺寸',
          type: KitModAtomOptionType.number,
          defaultValue: 64,
          min: 24,
          max: 160,
          step: 4,
        ),
        KitModAtomOption(
          key: 'radius',
          label: 'Corner Radius',
          zhLabel: '圆角大小',
          type: KitModAtomOptionType.number,
          defaultValue: 12,
          min: 0,
          max: 40,
          step: 2,
        ),
        KitModAtomOption(
          key: 'badgeSize',
          label: 'App Badge Size',
          zhLabel: '应用角标尺寸',
          type: KitModAtomOptionType.number,
          defaultValue: 20,
          min: 12,
          max: 40,
          step: 2,
        ),
        KitModAtomOption(
          key: 'showBadge',
          label: 'Show App Badge',
          zhLabel: '显示应用角标',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'raiseOnTap',
          label: 'Focus Player Window on Tap',
          zhLabel: '点击封面聚焦播放窗口',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
      ],
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return MediaArtworkAtom(
          services: services,
          options: options,
          onClose: _resolveCloseAction(cb),
        );
      },
    ),
    KitModAtomSpec(
      id: 'media.meta',
      label: 'Media Title & Artist',
      zhLabel: '媒体标题与歌手',
      icon: 'textformat',
      description: 'Active media track title and artist or player label',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'showArtist',
          label: 'Show Artist / Player Subtitle',
          zhLabel: '显示歌手或播放器副标题',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'titleSize',
          label: 'Title Font Size',
          zhLabel: '标题字号',
          type: KitModAtomOptionType.number,
          defaultValue: 13.5,
          min: 10,
          max: 24,
          step: 0.5,
        ),
        KitModAtomOption(
          key: 'align',
          label: 'Text Alignment',
          zhLabel: '文字对齐方式',
          type: KitModAtomOptionType.choice,
          defaultValue: 'start',
          choices: <KitModAtomChoice>[
            KitModAtomChoice(value: 'start', label: 'Leading', zhLabel: '左对齐'),
            KitModAtomChoice(value: 'center', label: 'Center', zhLabel: '居中'),
            KitModAtomChoice(value: 'end', label: 'Trailing', zhLabel: '右对齐'),
          ],
        ),
        KitModAtomOption(
          key: 'emptyText',
          label: 'Idle Placeholder Text',
          zhLabel: '未播放占位文字',
          type: KitModAtomOptionType.text,
          defaultValue: '',
        ),
      ],
      builder: (context, {required host, required options, required compact}) =>
          MediaMetaAtom(services: services, options: options),
    ),
    KitModAtomSpec(
      id: 'media.transport',
      label: 'Media Transport',
      zhLabel: '媒体播控按钮',
      icon: 'play.fill',
      description: 'Previous, Play/Pause, and Next transport controls',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'showPrev',
          label: 'Show Previous Track',
          zhLabel: '显示上一曲按钮',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'showNext',
          label: 'Show Next Track',
          zhLabel: '显示下一曲按钮',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'iconSize',
          label: 'Skip Button Icon Size',
          zhLabel: '切歌图标尺寸',
          type: KitModAtomOptionType.number,
          defaultValue: 20,
          min: 12,
          max: 32,
          step: 1,
        ),
        KitModAtomOption(
          key: 'playSize',
          label: 'Play/Pause Icon Size',
          zhLabel: '播放暂停图标尺寸',
          type: KitModAtomOptionType.number,
          defaultValue: 26,
          min: 14,
          max: 36,
          step: 1,
        ),
      ],
      builder: (context, {required host, required options, required compact}) =>
          MediaTransportAtom(
            services: services,
            options: options,
            compact: compact,
          ),
    ),
    KitModAtomSpec(
      id: 'media.progress',
      label: 'Media Progress',
      zhLabel: '媒体进度条',
      icon: 'slider.horizontal.3',
      description:
          'Interactive seek scrubber with optional elapsed/remaining time',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'showTimestamps',
          label: 'Show Timestamps',
          zhLabel: '显示时间刻度',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'accentFill',
          label: 'Use Theme Accent Fill',
          zhLabel: '使用主题强调色填充',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'seekable',
          label: 'Allow Scrubbing Seek',
          zhLabel: '允许拖拽跳转进度',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
      ],
      builder: (context, {required host, required options, required compact}) =>
          MediaProgressAtom(services: services, options: options),
    ),
    KitModAtomSpec(
      id: 'window.preview',
      label: 'Live Window Preview',
      zhLabel: '实时窗口预览',
      icon: 'macwindow',
      description:
          'Live Wayland/compositor thumbnail with optional hover emphasize',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'width',
          label: 'Preview Width',
          zhLabel: '预览宽度',
          type: KitModAtomOptionType.number,
          defaultValue: 220,
          min: 80,
          max: 480,
          step: 10,
        ),
        KitModAtomOption(
          key: 'height',
          label: 'Preview Height',
          zhLabel: '预览高度',
          type: KitModAtomOptionType.number,
          defaultValue: 132,
          min: 48,
          max: 320,
          step: 8,
        ),
        KitModAtomOption(
          key: 'emphasizeOnHover',
          label: 'Emphasize Window on Hover',
          zhLabel: '悬停高亮目标窗口',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
      ],
      builder: (context, {required host, required options, required compact}) =>
          ShellWindowPreviewAtom(
            services: services,
            options: options,
          ),
    ),
    KitModAtomSpec(
      id: 'notifications.stack',
      label: 'Notifications Stack',
      zhLabel: '通知分组堆栈',
      icon: 'bell.badge',
      description:
          'Standalone same-app fan-stacked notifications feed with swipe-to-clear',
      options: const <KitModAtomOption>[
        KitModAtomOption(
          key: 'showHeader',
          label: 'Show Header & Actions',
          zhLabel: '显示标题与清空栏',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'showFilter',
          label: 'Show Filter Search',
          zhLabel: '显示搜索过滤框',
          type: KitModAtomOptionType.toggle,
          defaultValue: false,
        ),
        KitModAtomOption(
          key: 'groupByApp',
          label: 'Stack Same-App Notifications',
          zhLabel: '同应用通知折叠堆叠',
          type: KitModAtomOptionType.toggle,
          defaultValue: true,
        ),
        KitModAtomOption(
          key: 'maxItems',
          label: 'Max Visible Items',
          zhLabel: '最多显示条数',
          type: KitModAtomOptionType.number,
          defaultValue: 20,
          min: 5,
          max: 50,
          step: 5,
        ),
      ],
      builder: (context, {required host, required options, required compact}) =>
          ShellNotificationsStackAtom(
            services: services,
            options: options,
            compact: compact,
          ),
    ),
  ]);
}
