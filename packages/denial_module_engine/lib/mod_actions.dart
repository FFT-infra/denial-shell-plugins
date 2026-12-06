import 'dart:async';

import 'package:denial_services/detached_run.dart';
import 'package:denial_services/shell_action_envelope.dart';
import 'package:flutter/widgets.dart';

import 'kit_part.dart';
import 'kit_tile_builders.dart';
import 'kit_tiles.dart';
import 'kit_widget_builders.dart';
import 'kit_widgets.dart';
import 'mod_atoms.dart';
import 'mod_eval.dart';
import 'mod_registry.dart';
import 'mod_renderer.dart';
import 'mod_schema.dart';
import 'shell_surface_manifest.dart';

/// Executes a declarative [KitModAction] (either v1 [ShellActionEnvelope] or
/// legacy [KitModActionKind]) with recursive `{{expr}}` template expansion and
/// automatic surface/output target propagation.
Future<void> runKitModAction(
  BuildContext context,
  KitModSpec spec,
  KitModAction? action, {
  Map<String, Object?> evalContext = const <String, Object?>{},
  Object? newValue,
  VoidCallback? onOpenPopover,
  String? surfaceId,
  String? outputName,
  int? monitorId,
}) async {
  if (action == null || !action.isActive) return;
  if (action.envelope == null && action.kind == KitModActionKind.openPopover) {
    onOpenPopover?.call();
    return;
  }

  final panelCb = KitModPanelScope.of(context);
  final resolvedSurfaceId = (surfaceId ?? panelCb.surfaceId ?? '').trim();
  final resolvedOutput = (outputName ?? panelCb.output?.name ?? '').trim();
  final resolvedMonitorId = monitorId ?? panelCb.output?.monitorId;

  final ctx = <String, Object?>{
    ...evalContext,
    'value': ?newValue,
  };
  final rawEnv = action.toEnvelope(
    resolvedTarget: action.target.isEmpty
        ? ''
        : evalKitModTemplate(action.target, ctx).trim(),
    resolvedArg: action.arg.isEmpty
        ? ''
        : evalKitModTemplate(action.arg, ctx).trim(),
    newValue: newValue,
  );
  if (rawEnv == null) return;

  final interpolated = rawEnv
      .resolveTemplates((tpl) => evalKitModTemplate(tpl, ctx))
      .withDefaultTarget(
        ShellActionTarget(
          surfaceId: resolvedSurfaceId.isNotEmpty ? resolvedSurfaceId : null,
          outputName: resolvedOutput.isNotEmpty ? resolvedOutput : null,
          monitorId: resolvedMonitorId,
        ),
      );
  final canonical = interpolated.canonicalId;

  // Engine-local pure state mutations (`state.*`).
  if (canonical == 'state.toggle' ||
      canonical == 'state.set' ||
      canonical == 'state.increment') {
    final scope = interpolated.stringParam('scope') ?? 'shared';
    final stateKey = interpolated.stringParam('key') ?? 'active';
    final useSurfaceScope =
        scope == 'surface' &&
        (interpolated.target?.surfaceId?.isNotEmpty ?? false);
    if (useSurfaceScope) {
      final sid = interpolated.target!.surfaceId!;
      final out = interpolated.target?.outputName ?? '';
      final cur = shellSurfaceRuntime.localState(out, sid)[stateKey];
      if (canonical == 'state.toggle') {
        shellSurfaceRuntime.setLocalState(out, sid, stateKey, cur != true);
      } else if (canonical == 'state.increment') {
        final delta = interpolated.doubleParam('delta') ?? 1;
        final base = cur is num ? cur : 0;
        final next = delta == delta.roundToDouble() && base is int
            ? base + delta.round()
            : base + delta;
        shellSurfaceRuntime.setLocalState(out, sid, stateKey, next);
      } else {
        shellSurfaceRuntime.setLocalState(
          out,
          sid,
          stateKey,
          interpolated.params['value'],
        );
      }
      return;
    }
    if (canonical == 'state.toggle') {
      kitModules.toggleStateKey(spec, stateKey);
    } else if (canonical == 'state.increment') {
      final delta = interpolated.doubleParam('delta') ?? 1;
      kitModules.incrementStateKey(
        spec,
        stateKey,
        delta == delta.roundToDouble() ? delta.round() : delta,
      );
    } else {
      kitModules.setStateKey(spec.id, stateKey, interpolated.params['value']);
    }
    return;
  }

  // Engine-local surface subpage / close actions.
  if (canonical == 'surface.push_subpage') {
    final subId = interpolated.stringParam('subpageId', fallbackToArg: true);
    if (subId != null && subId.isNotEmpty) {
      final targetSid =
          interpolated.stringParam('surfaceId') ??
          interpolated.target?.surfaceId ??
          '';
      if (targetSid.isNotEmpty) {
        shellSurfaceRuntime.pushSubpage(
          targetSid,
          subId,
          outputName: interpolated.target?.outputName ?? '',
        );
      } else {
        panelCb.onOpenPage?.call(subId);
      }
    }
    return;
  }
  if (canonical == 'surface.pop_subpage') {
    final targetSid =
        interpolated.stringParam('surfaceId') ??
        interpolated.target?.surfaceId ??
        '';
    if (targetSid.isNotEmpty) {
      shellSurfaceRuntime.popSubpage(
        targetSid,
        outputName: interpolated.target?.outputName ?? '',
      );
    } else {
      panelCb.onBack?.call();
    }
    return;
  }
  if (canonical == 'surface.set_editing') {
    final targetSid =
        interpolated.stringParam('surfaceId') ??
        interpolated.target?.surfaceId ??
        '';
    if (targetSid.isNotEmpty) {
      final out = interpolated.target?.outputName ?? '';
      final explicit = interpolated.boolParam('editing');
      final next =
          explicit ?? !shellSurfaceRuntime.isEditing(out, targetSid);
      shellSurfaceRuntime.setEditing(out, targetSid, next);
      return;
    }
  }
  if (canonical == 'surface.close' && !shellActions.hasHandler(canonical)) {
    panelCb.onClose?.call();
    return;
  }

  final result = await shellActions.dispatch(interpolated);
  if (!result.isOk && result.status == ShellActionStatus.unhandled) {
    // Safe fallback for standalone Module Studio previews when host action
    // handlers are not mounted.
    if (canonical == 'system.exec') {
      final cmd = interpolated.stringParam('command', fallbackToArg: true);
      if (cmd != null && cmd.isNotEmpty) {
        unawaited(
          runDetached(
            'sh',
            <String>['-c', cmd],
            timeout: const Duration(seconds: 8),
          ),
        );
      }
    } else if (canonical == 'system.open_url') {
      final url = interpolated.stringParam('url', fallbackToArg: true);
      if (url != null && url.isNotEmpty) {
        unawaited(
          runDetached(
            'xdg-open',
            <String>[url],
            timeout: const Duration(seconds: 5),
          ),
        );
      }
    }
  }
}


final Set<String> _syncedPartIds = <String>{};
final Set<String> _syncedWidgetIds = <String>{};
final Set<String> _syncedTileIds = <String>{};
bool _bridgeHooked = false;

/// Synchronizes all declarative modules in [kitModules] into [kitParts],
/// [kitWidgetRegistry] + [kitWidgetBuilders], and [kitTileRegistry].
/// Safe to call repeatedly; registers a listener on [kitModules] once.
void syncKitDeclarativeModules() {
  if (!_bridgeHooked) {
    _bridgeHooked = true;
    kitModules.addListener(syncKitDeclarativeModules);
  }

  final nextParts = <KitPart>[];
  final nextPartIds = <String>{};
  final nextWidgetIds = <String>{};
  final nextTileIds = <String>{};

  for (final spec in kitModules.all) {
    final wantsBar = spec.hosts.contains(KitModHost.bar);
    final wantsDock = spec.hosts.contains(KitModHost.dock);
    if (wantsBar || wantsDock) {
      nextPartIds.add(spec.id);
      nextParts.add(
        KitPart(
          id: spec.id,
          single: false,
          hosts: <KitHostKind>{
            if (wantsBar) KitHostKind.bar,
            if (wantsDock) KitHostKind.dock,
          },
          densities: const <KitDensity>{KitDensity.bar, KitDensity.tile},
          label: spec.name,
          iconName: spec.icon,
          description: spec.description,
          category: KitPartCategory.custom,
          build: (context, part) {
            final latest = kitModules.byId(spec.id) ?? spec;
            final targetHost = part.host == KitHostKind.dock
                ? KitModHost.dock
                : KitModHost.bar;
            return KitModRenderer(
              spec: latest,
              host: targetHost,
              ink: part.ink,
            );
          },
        ),
      );
    }

    if (spec.hosts.contains(KitModHost.widget)) {
      nextWidgetIds.add(spec.id);
      kitWidgetRegistry.register(
        KitWidgetSpec(
          id: spec.id,
          title: spec.name,
          description: spec.description,
          iconName: spec.icon,
          category: KitWidgetCategory.custom,
          supportedSizes: KitWidgetSize.values,
          defaultSize: spec.widgetSize,
        ),
      );
      kitWidgetBuilders.register(spec.id, (context, widgetCtx) {
        final latest = kitModules.byId(spec.id) ?? spec;
        return KitModRenderer(spec: latest, host: KitModHost.widget);
      });
    }

    if (spec.hosts.contains(KitModHost.controlCenter)) {
      nextTileIds.add(spec.id);
      kitTileRegistry.register(
        KitTileSpec(
          id: spec.id,
          title: spec.name,
          description: spec.description,
          iconName: spec.icon,
          category: KitTileCategory.custom,
          supportedSizes: KitTileSize.values,
          defaultSize: spec.tileSize,
        ),
      );
      kitTileBuilders.register(spec.id, (context, tileCtx) {
        final latest = kitModules.byId(spec.id) ?? spec;
        return KitModRenderer(spec: latest, host: KitModHost.controlCenter);
      });
    }
  }

  for (final stale in _syncedPartIds.difference(nextPartIds)) {
    kitParts.unregister(stale);
  }
  if (nextParts.isNotEmpty) {
    kitParts.register(nextParts);
  }
  _syncedPartIds
    ..clear()
    ..addAll(nextPartIds);

  for (final stale in _syncedWidgetIds.difference(nextWidgetIds)) {
    kitWidgetBuilders.unregister(stale);
    kitWidgetRegistry.unregister(stale);
  }
  _syncedWidgetIds
    ..clear()
    ..addAll(nextWidgetIds);

  for (final stale in _syncedTileIds.difference(nextTileIds)) {
    kitTileBuilders.unregister(stale);
    kitTileRegistry.unregister(stale);
  }
  _syncedTileIds
    ..clear()
    ..addAll(nextTileIds);
}

