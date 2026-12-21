import 'dart:async';
import 'dart:convert';
import 'dart:ui' show CheckedState, Offset, PointerDeviceKind, Rect, SemanticsAction, Tristate;

import 'package:denial_design/kit_layer.dart' show kitOpenPanel;
import 'package:denial_flutter_sdk/models.dart'
    show DenialWindow, DenialWindowPlace;
import 'package:denial_flutter_sdk/shell.dart' show userAppWindowsProvider;
import 'package:denial_flutter_sdk/state.dart'
    show denialBridgeProvider, shellControllerProvider;
import 'package:denial_services/cua_ui_tree_logic.dart';
import 'package:denial_services/kit_ipc.dart';
import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerAddedEvent,
        PointerDownEvent,
        PointerHoverEvent,
        PointerUpEvent,
        kPrimaryMouseButton;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' show MatrixUtils, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cua_atspi_server.dart';
import 'declarative_panel_host.dart' show lastDeclarativeOutsideTapDiag;

/// Live Flutter Semantics & compositor window-management bridge exposed over
/// `KitIpcServer` (`ui` and `windows` verbs) for `cua` integration on
/// Denial Wayland.
///
/// Zero idle overhead: acquires Flutter's [SemanticsHandle] lazily on demand
/// and automatically disposes it after 15 seconds of inactivity.
class CuaUiBridge {
  static SemanticsHandle? _semanticsHandle;
  static Timer? _idleTimer;
  static int _snapshotSeq = 0;
  static List<CuaUiNode> _lastNodes = const <CuaUiNode>[];
  static final Map<int, SemanticsOwner> _lastOwners = <int, SemanticsOwner>{};

  static const Duration _semanticsKeepAlive = Duration(seconds: 15);

  static String _arg(KitIpcCommand cmd, int index) =>
      index >= 0 && index < cmd.args.length ? cmd.args[index] : '';

  static Future<void> _ensureSemanticsReady() async {
    _idleTimer?.cancel();
    final created = _semanticsHandle == null;
    _semanticsHandle ??= SemanticsBinding.instance.ensureSemantics();
    _idleTimer = Timer(_semanticsKeepAlive, () {
      _idleTimer = null;
      _semanticsHandle?.dispose();
      _semanticsHandle = null;
      _lastOwners.clear();
    });
    if (created) {
      SchedulerBinding.instance.scheduleFrame();
      await SchedulerBinding.instance.endOfFrame;
    }
  }

  /// Handles `ui <snapshot|act|status> [json]`.
  static Future<String> handleUiCommand(KitIpcCommand cmd) async {
    final sub = _arg(cmd, 0).toLowerCase();
    switch (sub) {
      case '' || 'snapshot' || 'tree':
        final opts = _parseJsonArg(cmd, startIndex: sub.isEmpty ? 0 : 1);
        final query =
            (opts['query'] as String?) ??
            (opts.isEmpty && cmd.args.length > 1
                ? cmd.args.sublist(1).join(' ')
                : null);
        final onlyInteractive = opts['only_interactive'] == true;
        final maxElements = (opts['max_elements'] as num?)?.toInt() ?? 120;
        final includeElements = opts['include_elements'] != false;
        return _snapshot(
          query: query,
          onlyInteractive: onlyInteractive,
          maxElements: maxElements,
          includeElements: includeElements,
        );
      case 'act' || 'click' || 'tap':
        final opts = _parseJsonArg(cmd, startIndex: 1);
        if (opts.isEmpty && cmd.args.length > 1) {
          final target = _arg(cmd, 1);
          final action = sub == 'act'
              ? (cmd.args.length > 2 ? _arg(cmd, 2) : 'tap')
              : sub;
          return _act(tokenOrQuery: target, rawAction: action);
        }
        final tokenOrQuery =
            (opts['token'] as String?) ??
            (opts['element_token'] as String?) ??
            (opts['node_id']?.toString()) ??
            (opts['query'] as String?) ??
            (opts['label'] as String?) ??
            '';
        final rawAction =
            (opts['action'] as String?) ?? (sub == 'act' ? 'tap' : sub);
        final text = opts['text'] as String? ?? opts['value'] as String?;
        return _act(
          tokenOrQuery: tokenOrQuery,
          rawAction: rawAction,
          text: text,
        );
      case 'pointer' || 'tap_at' || 'click_at':
        final opts = _parseJsonArg(cmd, startIndex: 1);
        final x =
            (opts['x'] as num?)?.toDouble() ?? double.tryParse(_arg(cmd, 1));
        final y =
            (opts['y'] as num?)?.toDouble() ?? double.tryParse(_arg(cmd, 2));
        if (x == null || y == null) {
          return jsonEncode(<String, Object?>{
            'ok': false,
            'error': 'usage: ui pointer <x> <y>',
          });
        }
        return _pointerTap(Offset(x, y));
      case 'hover' || 'move_to':
        final opts = _parseJsonArg(cmd, startIndex: 1);
        final x =
            (opts['x'] as num?)?.toDouble() ?? double.tryParse(_arg(cmd, 1));
        final y =
            (opts['y'] as num?)?.toDouble() ?? double.tryParse(_arg(cmd, 2));
        if (x == null || y == null) {
          return jsonEncode(<String, Object?>{
            'ok': false,
            'error': 'usage: ui hover <x> <y>',
          });
        }
        return _pointerHover(Offset(x, y));
      case 'touch' || 'touch_tap':
        final opts = _parseJsonArg(cmd, startIndex: 1);
        final x =
            (opts['x'] as num?)?.toDouble() ?? double.tryParse(_arg(cmd, 1));
        final y =
            (opts['y'] as num?)?.toDouble() ?? double.tryParse(_arg(cmd, 2));
        if (x == null || y == null) {
          return jsonEncode(<String, Object?>{
            'ok': false,
            'error': 'usage: ui touch <x> <y>',
          });
        }
        return _pointerTap(Offset(x, y), kind: PointerDeviceKind.touch);
      case 'status':
        return jsonEncode(<String, Object?>{
          'ok': true,
          'semantics_warm': _semanticsHandle != null,
          'last_snapshot_id': _snapshotSeq,
          'cached_elements': _lastNodes.length,
          'open_panel': kitOpenPanel.value,
          'atspi_active': CuaAtSpiServer.instance.isRunning,
          'atspi_source': CuaAtSpiServer.instance.source.name,
          'foreign_toplevel_source':
              CuaAtSpiServer.instance.foreignToplevelSource.name,
        });
      default:
        return jsonEncode(<String, Object?>{
          'ok': false,
          'error': 'usage: ui <snapshot|act|pointer|status> [json]',
        });
    }
  }

  /// Handles `windows <list|activate|close|minimize|place|maximize|fullscreen|restore> [...]`.
  static Future<String> handleWindowsCommand(
    KitIpcCommand cmd,
    WidgetRef ref,
  ) async {
    final sub = _arg(cmd, 0).toLowerCase();
    final windows = ref.read(userAppWindowsProvider);
    final shellState = ref.read(shellControllerProvider);
    final fgId = shellState.foregroundObjectId;

    switch (sub) {
      case '' || 'list':
        final query = cmd.args.length > 1
            ? cmd.args.sublist(1).join(' ').trim().toLowerCase()
            : '';
        final rows = <Map<String, Object?>>[
          for (final w in windows)
            if (query.isEmpty ||
                w.title.toLowerCase().contains(query) ||
                w.appId.toLowerCase().contains(query))
              _windowJson(w, active: w.objectId == fgId),
        ];
        return jsonEncode(<String, Object?>{
          'ok': true,
          'foreground_window_id': fgId,
          'count': rows.length,
          'windows': rows,
        });
      case 'activate' || 'focus':
        final w = _resolveWindow(windows, _arg(cmd, 1));
        if (w == null) return _windowNotFound(_arg(cmd, 1));
        ref.read(shellControllerProvider.notifier).focusWindow(w);
        return jsonEncode(<String, Object?>{
          'ok': true,
          'action': 'activate',
          'window': _windowJson(w, active: true),
        });
      case 'close':
        final w = _resolveWindow(windows, _arg(cmd, 1));
        if (w == null) return _windowNotFound(_arg(cmd, 1));
        ref.read(shellControllerProvider.notifier).closeWindow(w);
        return jsonEncode(<String, Object?>{
          'ok': true,
          'action': 'close',
          'window_id': w.objectId,
        });
      case 'minimize':
        final w = _resolveWindow(windows, _arg(cmd, 1));
        if (w == null) return _windowNotFound(_arg(cmd, 1));
        ref.read(denialBridgeProvider).minimizeWindow(w);
        return jsonEncode(<String, Object?>{
          'ok': true,
          'action': 'minimize',
          'window_id': w.objectId,
        });
      case 'place':
        final w = _resolveWindow(windows, _arg(cmd, 1));
        if (w == null) return _windowNotFound(_arg(cmd, 1));
        final x = double.tryParse(_arg(cmd, 2));
        final y = double.tryParse(_arg(cmd, 3));
        final width = double.tryParse(_arg(cmd, 4));
        final height = double.tryParse(_arg(cmd, 5));
        if (x == null || y == null || width == null || height == null) {
          return jsonEncode(<String, Object?>{
            'ok': false,
            'error': 'usage: windows place <window_id> <x> <y> <width> <height>',
          });
        }
        final res = await ref
            .read(denialBridgeProvider)
            .placeWindow(
              w,
              DenialWindowPlace.free(Rect.fromLTWH(x, y, width, height)),
            );
        return jsonEncode(<String, Object?>{
          'ok': res.status.name != 'refused',
          'status': res.status.name,
          'window_id': res.windowId,
          'frame': CuaUiRect(
            x: res.frame.left,
            y: res.frame.top,
            width: res.frame.width,
            height: res.frame.height,
          ).toJson(),
          'content_rect': CuaUiRect(
            x: res.contentRect.left,
            y: res.contentRect.top,
            width: res.contentRect.width,
            height: res.contentRect.height,
          ).toJson(),
        });
      case 'maximize' || 'fullscreen' || 'restore':
        final w = _resolveWindow(windows, _arg(cmd, 1));
        if (w == null) return _windowNotFound(_arg(cmd, 1));
        final place = switch (sub) {
          'maximize' => const DenialWindowPlace.maximized(),
          'fullscreen' => const DenialWindowPlace.fullscreen(),
          _ => const DenialWindowPlace.restore(),
        };
        final res = await ref.read(denialBridgeProvider).placeWindow(w, place);
        return jsonEncode(<String, Object?>{
          'ok': res.status.name != 'refused',
          'status': res.status.name,
          'window_id': res.windowId,
          'frame': CuaUiRect(
            x: res.frame.left,
            y: res.frame.top,
            width: res.frame.width,
            height: res.frame.height,
          ).toJson(),
        });
      default:
        return jsonEncode(<String, Object?>{
          'ok': false,
          'error':
              'usage: windows <list|activate|close|minimize|place|maximize|fullscreen|restore> [...]',
        });
    }
  }

  /// Collects a live snapshot of all visible Flutter [SemanticsNode]s across
  /// attached views. Used by both `KitIpcServer` (`ui snapshot`) and
  /// [CuaAtSpiServer] (`org.a11y.Bus`).
  static Future<({int snapshotId, List<CuaUiNode> nodes})>
  collectLiveNodes() async {
    await _ensureSemanticsReady();
    final snapId = ++_snapshotSeq;
    final all = <CuaUiNode>[];
    _lastOwners.clear();

    for (final renderView in WidgetsBinding.instance.renderViews) {
      final owner = renderView.owner?.semanticsOwner;
      final root = owner?.rootSemanticsNode;
      if (owner == null || root == null) continue;
      final dpr = renderView.configuration.devicePixelRatio;
      final invDpr = dpr > 0 ? 1.0 / dpr : 1.0;
      _walkNode(
        root,
        owner: owner,
        snapshotId: snapId,
        parentTransform: Matrix4.identity(),
        invDpr: invDpr,
        depth: 0,
        out: all,
      );
    }

    _lastNodes = all;
    return (snapshotId: snapId, nodes: all);
  }

  /// Invokes a normalized [actionName] on [nodeId] via Flutter's live
  /// [SemanticsOwner]. Returns `true` when dispatched.
  static Future<bool> performNodeAction(
    int nodeId,
    String actionName, {
    String? text,
  }) async {
    final normalized = CuaUiTreeLogic.normalizeAction(actionName);
    if (normalized == null) return false;
    await _ensureSemanticsReady();
    var owner = _lastOwners[nodeId];
    if (owner == null) {
      await collectLiveNodes();
      owner = _lastOwners[nodeId];
    }
    if (owner == null) return false;
    owner.performAction(
      nodeId,
      _toSemanticsAction(normalized),
      normalized == 'setText' ? (text ?? '') : null,
    );
    return true;
  }

  static Future<String> _snapshot({
    required String? query,
    required bool onlyInteractive,
    required int maxElements,
    required bool includeElements,
  }) async {
    final snap = await collectLiveNodes();
    final snapId = snap.snapshotId;
    final all = snap.nodes;
    final filtered = CuaUiTreeLogic.filterNodes(
      all,
      query: query,
      onlyInteractive: onlyInteractive,
      maxElements: maxElements,
    );
    return jsonEncode(<String, Object?>{
      'ok': true,
      'platform': 'denial-shell',
      'snapshot_id': 'shell_$snapId',
      'total_element_count': all.length,
      'returned_element_count': filtered.length,
      'tree_markdown': CuaUiTreeLogic.formatMarkdown(filtered),
      if (includeElements)
        'elements': <Map<String, Object?>>[
          for (final n in filtered) n.toJson(),
        ],
    });
  }

  static Future<String> _act({
    required String tokenOrQuery,
    required String rawAction,
    String? text,
  }) async {
    final actionName = CuaUiTreeLogic.normalizeAction(rawAction);
    if (actionName == null) {
      return jsonEncode(<String, Object?>{
        'ok': false,
        'error': 'unsupported action: $rawAction',
      });
    }
    await _ensureSemanticsReady();
    if (_lastNodes.isEmpty) {
      await _snapshot(
        query: null,
        onlyInteractive: false,
        maxElements: 500,
        includeElements: false,
      );
    }

    CuaUiNode? target;
    final parsed = CuaUiTreeLogic.parseToken(tokenOrQuery);
    if (parsed != null) {
      for (final n in _lastNodes) {
        if (n.nodeId == parsed.nodeId) {
          target = n;
          break;
        }
      }
    }
    if (target == null && tokenOrQuery.trim().isNotEmpty) {
      final matches = CuaUiTreeLogic.filterNodes(
        _lastNodes,
        query: tokenOrQuery,
        onlyInteractive: true,
        maxElements: 1,
      );
      if (matches.isNotEmpty) target = matches.first;
    }
    if (target == null) {
      return jsonEncode(<String, Object?>{
        'ok': false,
        'error': 'element not found: $tokenOrQuery',
      });
    }

    final owner = _lastOwners[target.nodeId];
    if (owner == null) {
      return jsonEncode(<String, Object?>{
        'ok': false,
        'error': 'stale element token; call ui snapshot first',
      });
    }

    final semAction = _toSemanticsAction(actionName);
    owner.performAction(
      target.nodeId,
      semAction,
      actionName == 'setText' ? (text ?? '') : null,
    );
    return jsonEncode(<String, Object?>{
      'ok': true,
      'route': 'denial_semantics',
      'delivery': 'background',
      'node_id': target.nodeId,
      'token': target.token,
      'label': target.displayLabel,
      'action': actionName,
    });
  }

  static int _syntheticPointerId = 9000;
  static bool _syntheticHoverAdded = false;

  static Future<String> _pointerHover(Offset position) async {
    final now = Duration(milliseconds: DateTime.now().millisecondsSinceEpoch);
    if (!_syntheticHoverAdded) {
      _syntheticHoverAdded = true;
      GestureBinding.instance.handlePointerEvent(
        PointerAddedEvent(
          timeStamp: now,
          device: 9000,
          kind: PointerDeviceKind.mouse,
          position: position,
        ),
      );
    }
    GestureBinding.instance.handlePointerEvent(
      PointerHoverEvent(
        timeStamp: now,
        device: 9000,
        kind: PointerDeviceKind.mouse,
        position: position,
      ),
    );
    SchedulerBinding.instance.scheduleFrame();
    await SchedulerBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return jsonEncode(<String, Object?>{
      'ok': true,
      'x': position.dx,
      'y': position.dy,
    });
  }

  static Future<String> _pointerTap(
    Offset position, {
    PointerDeviceKind kind = PointerDeviceKind.mouse,
  }) async {
    final beforePanel = kitOpenPanel.value;
    lastDeclarativeOutsideTapDiag = null;
    final pointer = ++_syntheticPointerId;
    final now = Duration(milliseconds: DateTime.now().millisecondsSinceEpoch);
    GestureBinding.instance.handlePointerEvent(
      PointerDownEvent(
        timeStamp: now,
        pointer: pointer,
        kind: kind,
        position: position,
        buttons: kPrimaryMouseButton,
      ),
    );
    GestureBinding.instance.handlePointerEvent(
      PointerUpEvent(
        timeStamp: now + const Duration(milliseconds: 16),
        pointer: pointer,
        kind: kind,
        position: position,
      ),
    );
    SchedulerBinding.instance.scheduleFrame();
    await SchedulerBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    return jsonEncode(<String, Object?>{
      'ok': true,
      'x': position.dx,
      'y': position.dy,
      'kind': kind.name,
      'open_panel_before': beforePanel,
      'open_panel_after': kitOpenPanel.value,
      'last_outside_tap': lastDeclarativeOutsideTapDiag,
    });
  }

  static void _walkNode(
    SemanticsNode node, {
    required SemanticsOwner owner,
    required int snapshotId,
    required Matrix4 parentTransform,
    required double invDpr,
    required int depth,
    required List<CuaUiNode> out,
  }) {
    if (node.isInvisible) return;
    final local = node.transform;
    final combined = local == null
        ? parentTransform
        : (parentTransform.clone()..multiply(local));
    final data = node.getSemanticsData();
    final actions = _extractActions(data);
    final label = data.label.trim();
    final value = data.value.trim();
    final tooltip = data.tooltip.trim();
    final hint = data.hint.trim();
    final rect = MatrixUtils.transformRect(combined, node.rect);
    final logicalRect = CuaUiRect(
      x: rect.left * invDpr,
      y: rect.top * invDpr,
      width: rect.width * invDpr,
      height: rect.height * invDpr,
    );

    final meaningful =
        actions.isNotEmpty ||
        label.isNotEmpty ||
        tooltip.isNotEmpty ||
        value.isNotEmpty;
    if (meaningful && logicalRect.width > 0.5 && logicalRect.height > 0.5) {
      final f = data.flagsCollection;
      _lastOwners[node.id] = owner;
      out.add(
        CuaUiNode(
          nodeId: node.id,
          token: CuaUiTreeLogic.formatToken(snapshotId, node.id),
          role: _inferRole(data, actions),
          label: label,
          value: value,
          tooltip: tooltip,
          hint: hint,
          bounds: logicalRect,
          actions: actions,
          depth: depth,
          toggled: f.isToggled == Tristate.none
              ? null
              : f.isToggled == Tristate.isTrue,
          checked: f.isChecked == CheckedState.none
              ? null
              : f.isChecked == CheckedState.isTrue,
          selected: f.isSelected == Tristate.isTrue,
          enabled: f.isEnabled != Tristate.isFalse,
          focused: f.isFocused == Tristate.isTrue,
        ),
      );
    }

    node.visitChildren((child) {
      _walkNode(
        child,
        owner: owner,
        snapshotId: snapshotId,
        parentTransform: combined,
        invDpr: invDpr,
        depth: meaningful ? depth + 1 : depth,
        out: out,
      );
      return true;
    });
  }

  static List<String> _extractActions(SemanticsData data) => <String>[
    if (data.hasAction(SemanticsAction.tap)) 'tap',
    if (data.hasAction(SemanticsAction.longPress)) 'longPress',
    if (data.hasAction(SemanticsAction.increase)) 'increase',
    if (data.hasAction(SemanticsAction.decrease)) 'decrease',
    if (data.hasAction(SemanticsAction.scrollUp)) 'scrollUp',
    if (data.hasAction(SemanticsAction.scrollDown)) 'scrollDown',
    if (data.hasAction(SemanticsAction.scrollLeft)) 'scrollLeft',
    if (data.hasAction(SemanticsAction.scrollRight)) 'scrollRight',
    if (data.hasAction(SemanticsAction.focus)) 'focus',
    if (data.hasAction(SemanticsAction.dismiss)) 'dismiss',
    if (data.hasAction(SemanticsAction.setText)) 'setText',
  ];

  static String _inferRole(SemanticsData data, List<String> actions) {
    final f = data.flagsCollection;
    if (f.isTextField) return 'textField';
    if (f.isSlider) return 'slider';
    if (f.isToggled != Tristate.none) return 'toggle';
    if (f.isChecked != CheckedState.none) return 'checkbox';
    if (f.isLink) return 'link';
    if (f.isHeader) return 'header';
    if (f.isButton || actions.contains('tap')) return 'button';
    return 'label';
  }

  static SemanticsAction _toSemanticsAction(String name) => switch (name) {
    'longPress' => SemanticsAction.longPress,
    'increase' => SemanticsAction.increase,
    'decrease' => SemanticsAction.decrease,
    'scrollUp' => SemanticsAction.scrollUp,
    'scrollDown' => SemanticsAction.scrollDown,
    'scrollLeft' => SemanticsAction.scrollLeft,
    'scrollRight' => SemanticsAction.scrollRight,
    'focus' => SemanticsAction.focus,
    'dismiss' => SemanticsAction.dismiss,
    'setText' => SemanticsAction.setText,
    _ => SemanticsAction.tap,
  };

  static Map<String, Object?> _parseJsonArg(
    KitIpcCommand cmd, {
    required int startIndex,
  }) {
    if (cmd.args.length <= startIndex) return const <String, Object?>{};
    final joined = cmd.args.sublist(startIndex).join(' ').trim();
    if (!joined.startsWith('{')) return const <String, Object?>{};
    try {
      final decoded = jsonDecode(joined);
      if (decoded is Map) {
        return <String, Object?>{
          for (final entry in decoded.entries) '${entry.key}': entry.value,
        };
      }
    } on FormatException {
      // Fall back to positional query parsing.
    }
    return const <String, Object?>{};
  }

  static DenialWindow? _resolveWindow(List<DenialWindow> windows, String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return null;
    final id = int.tryParse(clean);
    if (id != null) {
      for (final w in windows) {
        if (w.objectId == id || w.windowId == id) return w;
      }
    }
    final lower = clean.toLowerCase();
    for (final w in windows) {
      if (w.appId.toLowerCase().contains(lower) ||
          w.title.toLowerCase().contains(lower)) {
        return w;
      }
    }
    return null;
  }

  static String _windowNotFound(String raw) => jsonEncode(<String, Object?>{
    'ok': false,
    'error': 'window not found: $raw',
  });

  static Map<String, Object?> _windowJson(
    DenialWindow w, {
    required bool active,
  }) => <String, Object?>{
    'window_id': w.objectId,
    'app_id': w.appId,
    'title': w.title,
    'monitor_id': w.monitorId,
    'workspace_id': w.workspaceId,
    'active': active,
    'minimized': w.minimized,
    'fullscreen': w.fullscreen,
    'maximized': w.maximized,
    'bounds': CuaUiRect(
      x: w.geometryX,
      y: w.geometryY,
      width: w.geometryWidth,
      height: w.geometryHeight,
    ).toJson(),
    'surface': CuaUiRect(
      x: w.surfaceX,
      y: w.surfaceY,
      width: w.surfaceWidth,
      height: w.surfaceHeight,
    ).toJson(),
  };
}
