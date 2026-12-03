import 'dart:async';

import 'package:denial_services/detached_run.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:flutter/widgets.dart';

import 'kit_part.dart';
import 'kit_tile_builders.dart';
import 'kit_tiles.dart';
import 'kit_widget_builders.dart';
import 'kit_widgets.dart';
import 'mod_eval.dart';
import 'mod_registry.dart';
import 'mod_renderer.dart';
import 'mod_schema.dart';

/// Executes a declarative [KitModAction].
Future<void> runKitModAction(
  BuildContext context,
  KitModSpec spec,
  KitModAction? action, {
  Map<String, Object?> evalContext = const <String, Object?>{},
  Object? newValue,
  VoidCallback? onOpenPopover,
}) async {
  if (action == null || action.kind == KitModActionKind.none) return;
  final ctx = <String, Object?>{
    ...evalContext,
    'value': ?newValue,
  };
  final target = evalKitModTemplate(action.target, ctx).trim();
  final arg = evalKitModTemplate(action.arg, ctx).trim();

  switch (action.kind) {
    case KitModActionKind.none:
      return;
    case KitModActionKind.toggleState:
      kitModules.toggleStateKey(spec, action.key);
    case KitModActionKind.incrementState:
      kitModules.incrementStateKey(spec, action.key, action.delta);
    case KitModActionKind.setStateValue:
      final val = newValue ?? (target.isNotEmpty ? target : arg);
      kitModules.setStateKey(spec.id, action.key, val);
    case KitModActionKind.openPopover:
      onOpenPopover?.call();
    case KitModActionKind.shellCommand:
      if (target.isEmpty) return;
      unawaited(
        runDetached('sh', <String>['-c', target], timeout: const Duration(seconds: 8)),
      );
    case KitModActionKind.openUrl:
      if (target.isEmpty) return;
      unawaited(
        runDetached('xdg-open', <String>[target], timeout: const Duration(seconds: 5)),
      );
    case KitModActionKind.shellAction:
      final actionId = target.isNotEmpty ? target : arg;
      if (actionId.isEmpty) return;
      final effectiveArg = arg.isNotEmpty
          ? arg
          : (newValue != null ? '$newValue' : null);
      await kitActions.invoke(actionId, arg: effectiveArg);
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

