/// Live modular zone-layout and `ShellDataBus`-bound status atoms for
/// `shell_bar_atoms.dart` (`bar.zone_layout`, `bar.status_wifi`,
/// `bar.status_bluetooth` / `bar.status_bt`, `bar.status_volume`,
/// `bar.status_keyboard`).
library;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../bar_button.dart';
import 'bar_chrome_shell.dart';
import 'bar_zone_layout.dart';

export 'shell_bar_host_atoms.dart';

Color _atomInk(BuildContext context) =>
    BarChromeInkScope.maybeInkOf(context) ??
    context.shellTheme.colors.textPrimary;

String _atomSurfaceId(BuildContext context, [String fallback = 'primary']) =>
    ShellSurfaceHostScope.maybeOf(context)?.surface.id ??
    KitModPanelScope.of(context).surfaceId ??
    fallback;

/// Computes a short human-readable badge (e.g. `US`, `拼`, `ZH`, `EN`) from a
/// `ShellDataBus` `keyboard` topic map.
String formatKeyboardBadge(Map<String, Object?> data) {
  final imActive = data['imActive'] == true;
  final imName = (data['imName']?.toString() ?? '').trim();
  if (imActive && imName.isNotEmpty) {
    final lower = imName.toLowerCase();
    if (lower.contains('pinyin') ||
        lower.contains('rime') ||
        lower.contains('shuangpin') ||
        lower.contains('wubi')) {
      return '拼';
    }
    if (lower.contains('zh') || lower.contains('chinese')) return '中';
    if (lower.contains('mozc') || lower.contains('anthy') || lower.contains('jp')) {
      return 'あ';
    }
    if (lower.contains('hangul') || lower.contains('kr')) return '한';
    return imName.length <= 3
        ? imName.toUpperCase()
        : imName.substring(0, 2).toUpperCase();
  }
  final layout = (data['layout']?.toString() ?? '').trim();
  if (layout.isNotEmpty) {
    final seg = layout.split(RegExp(r'[-_(: ]')).first.trim();
    if (seg.isNotEmpty) {
      return seg.length <= 3
          ? seg.toUpperCase()
          : seg.substring(0, 2).toUpperCase();
    }
  }
  return 'EN';
}

/// Subscribes cleanly to [topics] on [ShellDataBus] with Zero-Idle teardown.
class ShellBusTopicView extends StatefulWidget {
  const ShellBusTopicView({
    required this.topics,
    required this.builder,
    this.bus,
    super.key,
  });

  final List<String> topics;
  final Widget Function(BuildContext context, Map<String, Object?> snapshot)
  builder;
  final ShellDataBus? bus;

  @override
  State<ShellBusTopicView> createState() => _ShellBusTopicViewState();
}

class _ShellBusTopicViewState extends State<ShellBusTopicView> {
  ShellBusSubscription? _sub;

  ShellDataBus get _bus => widget.bus ?? shellDataBus;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  @override
  void didUpdateWidget(ShellBusTopicView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bus != widget.bus ||
        oldWidget.topics.join(',') != widget.topics.join(',')) {
      _sub?.cancel();
      _subscribe();
    }
  }

  void _subscribe() {
    _sub = _bus.subscribe(widget.topics, () {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _sub = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _bus.snapshot());
}

CrossAxisAlignment _parseCrossAlignment(Object? raw) =>
    switch ((raw?.toString() ?? '').trim().toLowerCase()) {
      'start' || 'top' || 'left' => CrossAxisAlignment.start,
      'end' || 'bottom' || 'right' => CrossAxisAlignment.end,
      'stretch' => CrossAxisAlignment.stretch,
      _ => CrossAxisAlignment.center,
    };

List<Widget> _renderZoneSpecList(
  Object? raw, {
  required KitModHost host,
  required String prefix,
}) {
  if (raw == null) return const <Widget>[];
  final items = raw is List ? raw : <Object?>[raw];
  final out = <Widget>[];
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    if (item is String && item.trim().isNotEmpty) {
      final atomId = item.trim();
      out.add(
        KitModRenderer(
          spec: KitModSpec(
            id: '${prefix}_$i',
            name: atomId,
            root: KitModNode(
              id: '${prefix}_n_$i',
              kind: KitModNodeKind.atom,
              atomId: atomId,
            ),
          ),
          host: host,
        ),
      );
    } else if (item is Map) {
      final node = KitModNode.fromJson(item, fallbackId: '${prefix}_n_$i');
      out.add(
        KitModRenderer(
          spec: KitModSpec(id: '${prefix}_$i', name: node.id, root: node),
          host: host,
        ),
      );
    }
  }
  return out;
}

/// Builds a live `bar.zone_layout` honoring both declarative `node.children`
/// (via [KitModAtomChildrenScope]) and `options` (`spacing`/`gap`, `direction`/
/// `orientation`, `alignment`, `leading`/`left`, `center`, `trailing`/`right`).
Widget buildZoneLayoutAtom(
  BuildContext context, {
  required KitModHost host,
  required Map<String, Object?> options,
}) {
  final sid = _atomSurfaceId(context, 'bar');
  final ink = _atomInk(context);
  final rawDir = (options['direction'] ?? options['orientation'] ?? 'horizontal')
      .toString()
      .toLowerCase();
  final horizontal = rawDir != 'vertical';
  final gap =
      ((options['spacing'] ?? options['gap']) as num?)?.toDouble().clamp(
        0.0,
        48.0,
      ) ??
      6.0;
  final crossExtent =
      (options['crossExtent'] as num?)?.toDouble().clamp(16.0, 120.0) ?? 28.0;
  final centerReserved =
      (options['centerReserved'] as num?)?.toDouble().clamp(0.0, 480.0) ?? 0.0;
  final crossAlign = _parseCrossAlignment(
    options['alignment'] ?? options['align'],
  );

  final leading = <Widget>[];
  final trailing = <Widget>[];
  final centerItems = <Widget>[];

  final hasOptionZones =
      options.containsKey('leading') ||
      options.containsKey('left') ||
      options.containsKey('center') ||
      options.containsKey('trailing') ||
      options.containsKey('right');

  if (hasOptionZones) {
    leading.addAll(
      _renderZoneSpecList(
        options['leading'] ?? options['left'],
        host: host,
        prefix: '${sid}_lead',
      ),
    );
    centerItems.addAll(
      _renderZoneSpecList(
        options['center'],
        host: host,
        prefix: '${sid}_center',
      ),
    );
    trailing.addAll(
      _renderZoneSpecList(
        options['trailing'] ?? options['right'],
        host: host,
        prefix: '${sid}_trail',
      ),
    );
  } else {
    final childScope = KitModAtomChildrenScope.maybeOf(context);
    if (childScope != null && childScope.children.isNotEmpty) {
      final hasExplicitTags = childScope.nodes.any(
        (n) => (n.atomOptions['zone']?.toString().trim().isNotEmpty ?? false),
      );
      if (hasExplicitTags) {
        for (var i = 0; i < childScope.children.length; i++) {
          final zone = (i < childScope.nodes.length
                  ? childScope.nodes[i].atomOptions['zone']?.toString()
                  : null)
              ?.trim()
              .toLowerCase();
          if (zone == 'center' || zone == 'middle') {
            centerItems.add(childScope.children[i]);
          } else if (zone == 'right' || zone == 'trailing' || zone == 'end') {
            trailing.add(childScope.children[i]);
          } else {
            leading.add(childScope.children[i]);
          }
        }
      } else if (childScope.children.length == 1) {
        leading.add(childScope.children[0]);
      } else if (childScope.children.length == 2) {
        leading.add(childScope.children[0]);
        trailing.add(childScope.children[1]);
      } else if (childScope.children.length == 3) {
        leading.add(childScope.children[0]);
        centerItems.add(childScope.children[1]);
        trailing.add(childScope.children[2]);
      } else {
        final split = childScope.children.length ~/ 2;
        leading.addAll(childScope.children.sublist(0, split));
        trailing.addAll(childScope.children.sublist(split));
      }
    } else {
      leading.addAll(
        _renderZoneSpecList(
          const <String>['bar.workspaces'],
          host: host,
          prefix: '${sid}_def_l',
        ),
      );
      centerItems.addAll(
        _renderZoneSpecList(
          const <String>['bar.clock'],
          host: host,
          prefix: '${sid}_def_c',
        ),
      );
      trailing.addAll(
        _renderZoneSpecList(
          const <String>['bar.status_control_center'],
          host: host,
          prefix: '${sid}_def_t',
        ),
      );
    }
  }

  Widget? centerWidget;
  if (centerItems.length == 1) {
    centerWidget = centerItems.first;
  } else if (centerItems.length > 1) {
    centerWidget = Flex(
      direction: horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: crossAlign,
      children: <Widget>[
        for (var i = 0; i < centerItems.length; i++) ...<Widget>[
          if (i > 0 && gap > 0) SizedBox.square(dimension: gap),
          centerItems[i],
        ],
      ],
    );
  }

  return BarZoneLayout(
    surfaceId: sid,
    ink: ink,
    horizontal: horizontal,
    gap: gap,
    crossExtent: crossExtent,
    centerReserved: centerReserved,
    crossAxisAlignment: crossAlign,
    leading: leading,
    center: centerWidget,
    trailing: trailing,
  );
}

/// Builds live `ShellDataBus`-bound `bar.status_wifi`.
Widget buildLiveWifiStatusAtom(
  BuildContext context, {
  required Map<String, Object?> options,
  required VoidCallback onTap,
  bool open = false,
  ValueChanged<Offset>? onSecondaryTapAt,
  ShellDataBus? bus,
}) => ShellBusTopicView(
  topics: const <String>['network'],
  bus: bus,
  builder: (ctx, snap) {
    final ink = _atomInk(ctx);
    final net = snap['network'] is Map
        ? snap['network'] as Map
        : const <Object?, Object?>{};
    final wifi = net['wifi'] is Map
        ? net['wifi'] as Map
        : const <Object?, Object?>{};
    final eth = net['ethernet'] is Map
        ? net['ethernet'] as Map
        : const <Object?, Object?>{};
    final enabled = wifi['enabled'] != false;
    final connected = wifi['connected'] == true;
    final ethConnected = eth['connected'] == true;
    final ssid = (wifi['ssid']?.toString() ?? '').trim();
    final strength = (wifi['strength'] as num?)?.round().clamp(0, 100) ?? 0;
    final showLabel =
        options['showLabel'] == true && connected && ssid.isNotEmpty;
    final icon = !enabled
        ? KitIcons.wifiSlash
        : (connected || ethConnected ? KitIcons.wifi : KitIcons.wifiWarning);
    final iconColor = enabled && (connected || ethConnected)
        ? ink
        : ink.withValues(alpha: 0.48);

    return BarButton(
      ink: ink,
      open: open,
      width: showLabel ? null : 28,
      padding: showLabel
          ? const EdgeInsets.symmetric(horizontal: 6)
          : EdgeInsets.zero,
      tooltip: connected && ssid.isNotEmpty
          ? '$ssid ($strength%)'
          : (ethConnected ? 'Ethernet' : (enabled ? 'Wi-Fi' : 'Wi-Fi Off')),
      onTap: onTap,
      onSecondaryTapAt: onSecondaryTapAt,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 15, color: iconColor),
          if (showLabel) ...<Widget>[
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 96),
              child: Text(
                ssid,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BarType.caption.copyWith(fontSize: 11.5, color: ink),
              ),
            ),
          ],
        ],
      ),
    );
  },
);

/// Builds live `ShellDataBus`-bound `bar.status_bluetooth` / `bar.status_bt`.
Widget buildLiveBluetoothStatusAtom(
  BuildContext context, {
  required Map<String, Object?> options,
  required VoidCallback onTap,
  bool open = false,
  ValueChanged<Offset>? onSecondaryTapAt,
  ShellDataBus? bus,
}) => ShellBusTopicView(
  topics: const <String>['bluetooth'],
  bus: bus,
  builder: (ctx, snap) {
    final ink = _atomInk(ctx);
    final bt = snap['bluetooth'] is Map
        ? snap['bluetooth'] as Map
        : const <Object?, Object?>{};
    final powered = bt['powered'] != false;
    final connectedCount = (bt['connectedCount'] as num?)?.toInt() ?? 0;
    final summary = (bt['summary']?.toString() ?? '').trim();
    final showCount = connectedCount > 0 && options['showCount'] != false;
    final iconColor = powered ? ink : ink.withValues(alpha: 0.45);

    return BarButton(
      ink: ink,
      open: open,
      width: showCount ? null : 28,
      padding: showCount
          ? const EdgeInsets.symmetric(horizontal: 5)
          : EdgeInsets.zero,
      tooltip: summary.isNotEmpty ? 'Bluetooth: $summary' : 'Bluetooth',
      onTap: onTap,
      onSecondaryTapAt: onSecondaryTapAt,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(KitIcons.bluetooth, size: 15, color: iconColor),
          if (showCount) ...<Widget>[
            const SizedBox(width: 2),
            Text(
              '$connectedCount',
              style: BarType.caption.copyWith(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: ink,
              ),
            ),
          ],
        ],
      ),
    );
  },
);

/// Builds live `ShellDataBus`-bound `bar.status_volume` with scroll-wheel step.
Widget buildLiveVolumeStatusAtom(
  BuildContext context, {
  required Map<String, Object?> options,
  required VoidCallback onTap,
  required void Function(ShellActionEnvelope env) dispatch,
  bool open = false,
  ValueChanged<Offset>? onSecondaryTapAt,
  ShellDataBus? bus,
}) => ShellBusTopicView(
  topics: const <String>['audio'],
  bus: bus,
  builder: (ctx, snap) {
    final ink = _atomInk(ctx);
    final audio = snap['audio'] is Map
        ? snap['audio'] as Map
        : const <Object?, Object?>{};
    final muted = audio['muted'] == true;
    final vol = (audio['volume'] as num?)?.round().clamp(0, 100) ?? 50;
    final showPct =
        options['showPercent'] == true || options['showLabel'] == true;
    final icon = muted || vol == 0
        ? KitIcons.volumeMute
        : (vol < 50 ? KitIcons.volumeDown : KitIcons.volumeUp);

    return Listener(
      onPointerSignal: (event) {
        if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
          final delta = event.scrollDelta.dy < 0 ? 0.05 : -0.05;
          dispatch(
            ShellActionEnvelope(
              id: 'audio.adjust_volume',
              params: <String, Object?>{'delta': delta},
            ),
          );
        }
      },
      child: BarButton(
        ink: ink,
        open: open,
        width: showPct ? null : 28,
        padding: showPct
            ? const EdgeInsets.symmetric(horizontal: 5)
            : EdgeInsets.zero,
        tooltip: muted ? 'Muted ($vol%)' : 'Volume $vol%',
        onTap: onTap,
        onSecondaryTapAt: onSecondaryTapAt,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              icon,
              size: 15,
              color: muted ? ink.withValues(alpha: 0.5) : ink,
            ),
            if (showPct) ...<Widget>[
              const SizedBox(width: 3),
              Text(
                '$vol%',
                style: BarType.caption.copyWith(fontSize: 11, color: ink),
              ),
            ],
          ],
        ),
      ),
    );
  },
);

/// Builds live `ShellDataBus`-bound `bar.status_keyboard` showing active layout
/// or IME badge + Caps/Num LED dot, clicking to switch layout/IME (never
/// erroneously opening the Touchpad subpage).
Widget buildLiveKeyboardStatusAtom(
  BuildContext context, {
  required Map<String, Object?> options,
  required void Function(ShellActionEnvelope env) dispatch,
  ShellDataBus? bus,
}) => ShellBusTopicView(
  topics: const <String>['keyboard'],
  bus: bus,
  builder: (ctx, snap) {
    final ink = _atomInk(ctx);
    final kb = snap['keyboard'] is Map
        ? (snap['keyboard'] as Map).cast<String, Object?>()
        : const <String, Object?>{};
    final badge = formatKeyboardBadge(kb);
    final fcitxAvail = kb['fcitxAvailable'] == true;
    final ibusAvail = kb['ibusAvailable'] == true;
    final imActive = kb['imActive'] == true;
    final caps = kb['capsLock'] == true;
    final numLock = kb['numLock'] == true;
    final layoutLabel = (kb['layoutLabel']?.toString() ?? '').trim();
    final imName = (kb['imName']?.toString() ?? '').trim();

    void handleTap() {
      final actionPref = (options['action']?.toString() ?? '').trim();
      if (actionPref != 'layout' && (fcitxAvail || ibusAvail)) {
        dispatch(const ShellActionEnvelope(id: 'keyboard.toggle_im'));
      } else {
        dispatch(const ShellActionEnvelope(id: 'keyboard.next_layout'));
      }
    }

    final tipParts = <String>[
      if (imActive && imName.isNotEmpty)
        imName
      else if (layoutLabel.isNotEmpty)
        layoutLabel
      else
        badge,
      if (caps) 'CAPS',
      if (numLock) 'NUM',
    ];

    return BarButton(
      ink: ink,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      tooltip: tipParts.join(' / '),
      onTap: handleTap,
      onSecondaryTap: () =>
          dispatch(const ShellActionEnvelope(id: 'keyboard.next_layout')),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            badge,
            style: BarType.caption.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
          if (caps || numLock) ...<Widget>[
            const SizedBox(width: 3),
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: caps ? const Color(0xffff9f0a) : const Color(0xff30d158),
                shape: BoxShape.circle,
              ),
            ),
          ],
        ],
      ),
    );
  },
);
