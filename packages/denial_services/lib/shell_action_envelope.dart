/// Pure-Dart serializable action contract (`ShellActionEnvelope`) and unified
/// action dispatcher (`shellActions`) for Denial Shell.
///
/// Unifies declarative `KitModNode` interactions, native atoms, `KitIpcServer`,
/// `KitEventHookEngine`, and future QuickJS/Luau scripts over pure JSON
/// envelopes with strict script capability guardrails and backward-compatible
/// alias resolution.
library;

import 'dart:async';
import 'dart:convert';

import 'kit_action_registry.dart';
import 'kit_requests.dart';

/// Origin category of an action dispatch, used to enforce script permission
/// guardrails.
enum ShellActionCaller { ui, ipc, hook, script }

/// Execution outcome returned by [ShellActionDispatcher.dispatch].
enum ShellActionStatus { ok, unhandled, denied, error }

/// Structured result of dispatching a [ShellActionEnvelope].
class ShellActionResult {
  const ShellActionResult({
    required this.status,
    this.message = '',
    this.data,
  });

  static const ShellActionResult okResult = ShellActionResult(
    status: ShellActionStatus.ok,
  );

  static const ShellActionResult unhandledResult = ShellActionResult(
    status: ShellActionStatus.unhandled,
    message: 'Unhandled action',
  );

  factory ShellActionResult.ok([Map<String, Object?>? data]) =>
      ShellActionResult(status: ShellActionStatus.ok, data: data);

  factory ShellActionResult.denied(String reason) =>
      ShellActionResult(status: ShellActionStatus.denied, message: reason);

  factory ShellActionResult.error(String reason) =>
      ShellActionResult(status: ShellActionStatus.error, message: reason);

  final ShellActionStatus status;
  final String message;
  final Map<String, Object?>? data;

  bool get isOk => status == ShellActionStatus.ok;
}

/// Optional target surface/display coordinates carried on a [ShellActionEnvelope].
class ShellActionTarget {
  const ShellActionTarget({
    this.surfaceId,
    this.outputName,
    this.monitorId,
  });

  final String? surfaceId;
  final String? outputName;
  final int? monitorId;

  bool get isEmpty =>
      (surfaceId == null || surfaceId!.isEmpty) &&
      (outputName == null || outputName!.isEmpty) &&
      monitorId == null;

  ShellActionTarget mergeDefaults(ShellActionTarget? defaults) {
    if (defaults == null) return this;
    return ShellActionTarget(
      surfaceId: (surfaceId != null && surfaceId!.isNotEmpty)
          ? surfaceId
          : defaults.surfaceId,
      outputName: (outputName != null && outputName!.isNotEmpty)
          ? outputName
          : defaults.outputName,
      monitorId: monitorId ?? defaults.monitorId,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    if (surfaceId != null && surfaceId!.isNotEmpty) 'surfaceId': surfaceId,
    if (outputName != null && outputName!.isNotEmpty) 'outputName': outputName,
    if (monitorId != null) 'monitorId': monitorId,
  };

  static ShellActionTarget? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final sid = raw['surfaceId'] is String
        ? (raw['surfaceId'] as String).trim()
        : null;
    final out = raw['outputName'] is String
        ? (raw['outputName'] as String).trim()
        : null;
    final midRaw = raw['monitorId'];
    final mid = midRaw is num && midRaw.isFinite ? midRaw.toInt() : null;
    final target = ShellActionTarget(
      surfaceId: sid != null && sid.isNotEmpty ? sid : null,
      outputName: out != null && out.isNotEmpty ? out : null,
      monitorId: mid,
    );
    return target.isEmpty ? null : target;
  }

  @override
  bool operator ==(Object other) =>
      other is ShellActionTarget &&
      other.surfaceId == surfaceId &&
      other.outputName == outputName &&
      other.monitorId == monitorId;

  @override
  int get hashCode => Object.hash(surfaceId, outputName, monitorId);
}

/// Pure JSON-serializable action envelope shared across `KitModNode`, IPC,
/// event hooks, native atoms, and scripts.
class ShellActionEnvelope {
  const ShellActionEnvelope({
    required this.id,
    this.params = const <String, Object?>{},
    this.target,
    this.verifiedCaller,
    this.verifiedCallerPackId,
  });

  final String id;
  final Map<String, Object?> params;
  final ShellActionTarget? target;

  /// Host-stamped dispatch caller set exclusively by [ShellActionDispatcher.dispatch].
  /// Never populated from JSON and ignored by value equality.
  final ShellActionCaller? verifiedCaller;

  /// Host-stamped owning script pack ID when [verifiedCaller] is
  /// [ShellActionCaller.script]. Never populated from JSON.
  final String? verifiedCallerPackId;

  bool get isEmpty => id.trim().isEmpty;

  String get canonicalId => ShellActionDispatcher.normalizeActionId(id);

  ShellActionEnvelope copyWith({
    String? id,
    Map<String, Object?>? params,
    ShellActionTarget? target,
    bool clearTarget = false,
    ShellActionCaller? verifiedCaller,
    String? verifiedCallerPackId,
  }) => ShellActionEnvelope(
    id: id ?? this.id,
    params: params ?? this.params,
    target: clearTarget ? null : (target ?? this.target),
    verifiedCaller: verifiedCaller ?? this.verifiedCaller,
    verifiedCallerPackId: verifiedCallerPackId ?? this.verifiedCallerPackId,
  );

  /// Returns a new envelope with [defaultTarget] filling any omitted target
  /// fields.
  ShellActionEnvelope withDefaultTarget(ShellActionTarget? defaultTarget) {
    if (defaultTarget == null || defaultTarget.isEmpty) return this;
    final merged = target == null
        ? defaultTarget
        : target!.mergeDefaults(defaultTarget);
    return copyWith(target: merged);
  }

  /// Recursively interpolates `{{path}}` placeholders inside string entries of
  /// [params] using [interpolate].
  ShellActionEnvelope resolveTemplates(
    String Function(String template) interpolate,
  ) {
    if (params.isEmpty) return this;
    return copyWith(params: _resolveMap(params, interpolate));
  }

  static Map<String, Object?> _resolveMap(
    Map<String, Object?> input,
    String Function(String template) interpolate,
  ) {
    return Map<String, Object?>.unmodifiable(<String, Object?>{
      for (final e in input.entries) e.key: _resolveValue(e.value, interpolate),
    });
  }

  static Object? _resolveValue(
    Object? value,
    String Function(String template) interpolate,
  ) {
    if (value is String) {
      return value.contains('{{') ? interpolate(value) : value;
    }
    if (value is List) {
      return List<Object?>.unmodifiable(<Object?>[
        for (final item in value) _resolveValue(item, interpolate),
      ]);
    }
    if (value is Map) {
      return Map<String, Object?>.unmodifiable(<String, Object?>{
        for (final e in value.entries)
          if (e.key is String)
            e.key as String: _resolveValue(e.value, interpolate),
      });
    }
    return value;
  }

  /// Helper to read a string parameter with fallback to legacy `'arg'`.
  String? stringParam(String key, {bool fallbackToArg = false}) {
    final direct = params[key];
    if (direct is String && direct.trim().isNotEmpty) return direct.trim();
    if (direct != null && direct is! Map && direct is! List) {
      final s = '$direct'.trim();
      if (s.isNotEmpty) return s;
    }
    if (fallbackToArg) {
      final arg = params['arg'];
      if (arg is String && arg.trim().isNotEmpty) return arg.trim();
      if (arg != null && arg is! Map && arg is! List) {
        final s = '$arg'.trim();
        if (s.isNotEmpty) return s;
      }
    }
    return null;
  }

  /// Helper to read an integer parameter with optional fallback to `'arg'`.
  int? intParam(String key, {bool fallbackToArg = false}) {
    final v = params[key];
    if (v is int) return v;
    if (v is num && v.isFinite) return v.round();
    if (v is String) return int.tryParse(v.trim());
    if (fallbackToArg) {
      final arg = params['arg'];
      if (arg is int) return arg;
      if (arg is num && arg.isFinite) return arg.round();
      if (arg is String) return int.tryParse(arg.trim());
    }
    return null;
  }

  /// Helper to read a double parameter with optional fallback to `'arg'`.
  double? doubleParam(String key, {bool fallbackToArg = false}) {
    final v = params[key];
    if (v is num && v.isFinite) return v.toDouble();
    if (v is String) return double.tryParse(v.trim());
    if (fallbackToArg) {
      final arg = params['arg'];
      if (arg is num && arg.isFinite) return arg.toDouble();
      if (arg is String) return double.tryParse(arg.trim());
    }
    return null;
  }

  /// Helper to read a boolean parameter (supporting `"on"/"off"/"true"/"false"`).
  bool? boolParam(String key, {bool fallbackToArg = false}) {
    bool? parse(Object? raw) {
      if (raw is bool) return raw;
      if (raw is String) {
        return switch (raw.trim().toLowerCase()) {
          'true' || 'on' || '1' || 'yes' || 'dark' => true,
          'false' || 'off' || '0' || 'no' || 'light' => false,
          _ => null,
        };
      }
      return null;
    }

    final direct = parse(params[key]);
    if (direct != null) return direct;
    if (fallbackToArg) return parse(params['arg']);
    return null;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    if (params.isNotEmpty) 'params': params,
    if (target != null && !target!.isEmpty) 'target': target!.toJson(),
  };

  static ShellActionEnvelope? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawId = raw['id'];
    if (rawId is! String || rawId.trim().isEmpty) return null;
    final rawParams = raw['params'];
    final params = rawParams is Map
        ? Map<String, Object?>.unmodifiable(<String, Object?>{
            for (final e in rawParams.entries)
              if (e.key is String) e.key as String: e.value,
          })
        : const <String, Object?>{};
    return ShellActionEnvelope(
      id: rawId.trim(),
      params: params,
      target: ShellActionTarget.fromJson(raw['target']),
    );
  }

  /// Parses an IPC line `action <id> [arg]` (or bare `<id> [arg]`) into a
  /// [ShellActionEnvelope]. When `[arg]` starts with `{`, it is decoded as a
  /// JSON object into [params] (and optional `target` if nested); otherwise it
  /// maps to `params: {'arg': raw}`.
  static ShellActionEnvelope? parseIpcCommand(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == 'action') return null;
    if (trimmed.startsWith('action ') || trimmed.startsWith('action\t')) {
      trimmed = trimmed.substring(7).trimLeft();
    }
    if (trimmed.isEmpty) return null;
    final splitAt = trimmed.indexOf(RegExp(r'\s'));
    if (splitAt < 0) {
      return ShellActionEnvelope(id: trimmed);
    }
    final id = trimmed.substring(0, splitAt).trim();
    final rest = trimmed.substring(splitAt + 1).trim();
    if (id.isEmpty) return null;
    if (rest.isEmpty) return ShellActionEnvelope(id: id);

    if (rest.startsWith('{')) {
      try {
        final decoded = jsonDecode(rest);
        if (decoded is Map) {
          final map = <String, Object?>{
            for (final e in decoded.entries)
              if (e.key is String) e.key as String: e.value,
          };
          final target = ShellActionTarget.fromJson(map.remove('target'));
          return ShellActionEnvelope(
            id: id,
            params: Map<String, Object?>.unmodifiable(map),
            target: target,
          );
        }
      } on FormatException {
        // Fall through and treat as raw string argument.
      }
    }
    return ShellActionEnvelope(
      id: id,
      params: Map<String, Object?>.unmodifiable(<String, Object?>{'arg': rest}),
    );
  }

  @override
  bool operator ==(Object other) {
    if (other is! ShellActionEnvelope) return false;
    if (other.id != id || other.target != target) return false;
    return _mapEquals(other.params, params);
  }

  @override
  int get hashCode => Object.hash(id, target, params.length);

  static bool _mapEquals(Map<String, Object?> a, Map<String, Object?> b) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (!b.containsKey(e.key)) return false;
      final bv = b[e.key];
      if (e.value is Map && bv is Map) {
        if (!_mapEquals(
          (e.value as Map).cast<String, Object?>(),
          bv.cast<String, Object?>(),
        )) {
          return false;
        }
      } else if (e.value is List && bv is List) {
        final al = e.value as List;
        if (al.length != bv.length) return false;
        for (var i = 0; i < al.length; i++) {
          if (al[i] != bv[i]) return false;
        }
      } else if (e.value != bv) {
        return false;
      }
    }
    return true;
  }
}

/// Async handler signature for [ShellActionDispatcher].
typedef ShellActionEnvelopeHandler =
    FutureOr<ShellActionResult> Function(ShellActionEnvelope envelope);

/// Unified Layer-2 action dispatcher handling pure JSON [ShellActionEnvelope]
/// calls, alias canonicalization, script permission guardrails, and seamless
/// interop with [KitActionRegistry] / [KitRequests].
class ShellActionDispatcher {
  ShellActionDispatcher({KitActionRegistry? legacyRegistry})
    : _legacyRegistry = legacyRegistry;

  final KitActionRegistry? _legacyRegistry;
  final Map<String, ShellActionEnvelopeHandler> _handlers =
      <String, ShellActionEnvelopeHandler>{};

  /// Canonical v1 alias map translating both legacy camelCase IDs and v0
  /// `system.*` / `custom.*` IDs into §4.2 canonical `<domain>.<verb>` IDs.
  static const Map<String, String> canonicalAliases = <String, String>{
    // Legacy camelCase aliases
    'toggleDnd': 'notifications.toggle_dnd',
    'toggleWifi': 'network.wifi_toggle',
    'toggleAirplane': 'network.airplane_toggle',
    'toggleBluetooth': 'bluetooth.toggle',
    'toggleCaffeine': 'power.caffeine_toggle',
    'toggleDarkMode': 'display.toggle_dark_mode',
    'toggleNightLight': 'display.toggle_night_light',
    'adjustVolume': 'audio.adjust_volume',
    'setVolume': 'audio.set_volume',
    'adjustBrightness': 'display.adjust_brightness',
    'setBrightness': 'display.set_brightness',
    'switchWorkspace': 'workspace.switch',
    'switchPreset': 'shell.apply_manifest',
    'mediaPlayPause': 'media.play_pause',
    'mediaNext': 'media.next',
    'mediaPrevious': 'media.prev',
    'screenshotRegion': 'capture.region',
    'screenshotFull': 'capture.full',
    'pickColor': 'capture.color_picker',
    'toggleControlCenter': 'panel.control_center',
    'toggleNotificationCenter': 'panel.notifications',
    'openSettings': 'panel.settings',
    // v0 dot-separated IDs mapped to v1 canonical domains
    'system.dnd': 'notifications.toggle_dnd',
    'system.wifi_toggle': 'network.wifi_toggle',
    'system.bluetooth_toggle': 'bluetooth.toggle',
    'system.caffeine': 'power.caffeine_toggle',
    'system.power_profile': 'power.set_profile',
    'system.dark_mode': 'display.toggle_dark_mode',
    'system.night_light': 'display.toggle_night_light',
    'system.lock': 'power.lock',
    'system.volume_mute': 'audio.toggle_mute',
    'system.volume_adjust': 'audio.adjust_volume',
    'system.volume_set': 'audio.set_volume',
    'system.brightness_adjust': 'display.adjust_brightness',
    'system.brightness_set': 'display.set_brightness',
    'system.toggle_tray_fold': 'tray.toggle_fold',
    'system.edit_mode': 'shell.toggle_edit_mode',
    'shell.preset': 'shell.apply_manifest',
    'custom.command': 'system.exec',
  };

  /// Reverse lookup from canonical v1 ID back to legacy [KitActionRegistry] ID
  /// for fallback dispatch when only a legacy handler or [KitRequests] mapping
  /// exists.
  static const Map<String, String> _legacyFallbackIds = <String, String>{
    'notifications.toggle_dnd': 'system.dnd',
    'network.wifi_toggle': 'system.wifi_toggle',
    'bluetooth.toggle': 'system.bluetooth_toggle',
    'power.caffeine_toggle': 'system.caffeine',
    'power.set_profile': 'system.power_profile',
    'display.toggle_dark_mode': 'system.dark_mode',
    'display.toggle_night_light': 'system.night_light',
    'power.lock': 'system.lock',
    'audio.toggle_mute': 'system.volume_mute',
    'audio.adjust_volume': 'system.volume_adjust',
    'audio.set_volume': 'system.volume_set',
    'display.adjust_brightness': 'system.brightness_adjust',
    'display.set_brightness': 'system.brightness_set',
    'tray.toggle_fold': 'system.toggle_tray_fold',
    'shell.toggle_edit_mode': 'system.edit_mode',
    'shell.apply_manifest': 'shell.preset',
    'system.exec': 'custom.command',
  };

  /// Script-safe read-only / non-destructive UI action prefixes granted by
  /// default to QuickJS/Luau scripts (§4.3).
  static const Set<String> _defaultScriptSafePrefixes = <String>{
    'state.',
    'media.',
    'workspace.',
  };

  /// Additional individual UI/read actions granted by default to scripts.
  static const Set<String> _defaultScriptSafeActions = <String>{
    'surface.open',
    'surface.close',
    'surface.toggle',
    'surface.push_subpage',
    'surface.pop_subpage',
    'surface.set_editing',
    'surface.hide',
    'surface.show',
    'notifications.dismiss',
    'notifications.dismiss_group',
    'notifications.mark_all_read',
    'lyrics.refresh',
    'weather.refresh',
  };

  /// Structural shell/manifest mutation actions explicitly denied to untrusted
  /// scripts (even under domain wildcards like `surface.*` or `manifest.*`).
  static const Set<String> _scriptDeniedActions = <String>{
    'surface.patch',
    'manifest.patch',
    'manifest.load',
    'manifest.reset',
  };

  /// Canonicalizes [id] into its v1 `<domain>.<verb>` form.
  static String normalizeActionId(String id) {
    final trimmed = id.trim();
    if (trimmed.isEmpty) return '';
    return canonicalAliases[trimmed] ?? trimmed;
  }

  static String _readPackParam(
    Map<String, Object?> params,
    String key, {
    bool fallbackToArg = false,
  }) {
    final direct = params[key];
    if (direct is String && direct.trim().isNotEmpty) return direct.trim();
    if (direct != null && direct is! Map && direct is! List) {
      final s = '$direct'.trim();
      if (s.isNotEmpty) return s;
    }
    if (fallbackToArg) {
      final arg = params['arg'];
      if (arg is String && arg.trim().isNotEmpty) return arg.trim();
      if (arg != null && arg is! Map && arg is! List) {
        final s = '$arg'.trim();
        if (s.isNotEmpty) return s;
      }
    }
    return '';
  }

  /// Checks whether a script with [grantedPermissions] is allowed to invoke
  /// canonical action [canonicalId].
  ///
  /// Scripts may grant either the exact canonical action ID (e.g. `system.exec`),
  /// its domain wildcard (`network.*`, `power.*`), or the domain name (`network`,
  /// `power`, `exec`, `system`). Structural mutation actions (`surface.patch`,
  /// `manifest.patch`, `manifest.load`, `manifest.reset`) are always denied
  /// unless wildcard `*` is granted, and `script.*` actions enforce pack
  /// namespace ownership against [callerPackId].
  static bool isAllowedForScript(
    String canonicalId,
    Set<String> grantedPermissions, {
    String? callerPackId,
    Map<String, Object?> params = const <String, Object?>{},
  }) {
    if (_scriptDeniedActions.contains(canonicalId)) {
      return grantedPermissions.contains('*');
    }
    if (canonicalId.startsWith('script.')) {
      if (grantedPermissions.contains('*')) return true;
      final owner = callerPackId?.trim() ?? '';
      if (canonicalId == 'script.publish') {
        final target = _readPackParam(params, 'pluginId');
        return owner.isNotEmpty && target == owner;
      }
      if (canonicalId == 'script.clear') {
        final target = _readPackParam(params, 'pluginId', fallbackToArg: true);
        return owner.isNotEmpty && target == owner;
      }
      if (canonicalId == 'script.invoke') {
        final target = _readPackParam(params, 'scriptId');
        return owner.isNotEmpty && target == owner;
      }
      if (owner.isNotEmpty && canonicalId.startsWith('script.$owner.')) {
        return true;
      }
      return grantedPermissions.contains(canonicalId);
    }
    if (_defaultScriptSafeActions.contains(canonicalId)) return true;
    for (final prefix in _defaultScriptSafePrefixes) {
      if (canonicalId.startsWith(prefix)) return true;
    }
    if (grantedPermissions.isEmpty) return false;
    if (grantedPermissions.contains('*') ||
        grantedPermissions.contains(canonicalId)) {
      return true;
    }
    final dot = canonicalId.indexOf('.');
    if (dot > 0) {
      final domain = canonicalId.substring(0, dot);
      if (grantedPermissions.contains(domain) ||
          grantedPermissions.contains('$domain.*')) {
        return true;
      }
      if (canonicalId == 'system.exec' && grantedPermissions.contains('exec')) {
        return true;
      }
    }
    return false;
  }

  void registerHandler(String id, ShellActionEnvelopeHandler handler) {
    final canonical = normalizeActionId(id);
    if (canonical.isEmpty) return;
    _handlers[canonical] = handler;
  }

  void unregisterHandler(String id, [ShellActionEnvelopeHandler? handler]) {
    final canonical = normalizeActionId(id);
    if (canonical.isEmpty) return;
    if (handler == null || identical(_handlers[canonical], handler)) {
      _handlers.remove(canonical);
    }
  }

  bool hasHandler(String id) => _handlers.containsKey(normalizeActionId(id));

  List<String> get registeredIds =>
      List<String>.unmodifiable(_handlers.keys.toList()..sort());

  /// Dispatches [envelope] through canonical handler lookup, enforcing script
  /// permissions and pack namespace ownership when [caller] is
  /// [ShellActionCaller.script].
  Future<ShellActionResult> dispatch(
    ShellActionEnvelope envelope, {
    ShellActionCaller caller = ShellActionCaller.ui,
    Set<String> grantedPermissions = const <String>{},
    String? callerPackId,
    bool allowLegacyFallback = true,
  }) async {
    final canonical = envelope.canonicalId;
    if (canonical.isEmpty) {
      return ShellActionResult.error('Empty action id');
    }

    if (caller == ShellActionCaller.script &&
        !isAllowedForScript(
          canonical,
          grantedPermissions,
          callerPackId: callerPackId,
          params: envelope.params,
        )) {
      return ShellActionResult.denied(
        'Script lacks permission for action "$canonical"',
      );
    }

    final normalized = ShellActionEnvelope(
      id: canonical,
      params: envelope.params,
      target: envelope.target,
      verifiedCaller: caller,
      verifiedCallerPackId: caller == ShellActionCaller.script
          ? callerPackId?.trim()
          : null,
    );

    final handler = _handlers[canonical];
    if (handler != null) {
      try {
        return await handler(normalized);
      } on Object catch (err) {
        return ShellActionResult.error('$err');
      }
    }

    if (allowLegacyFallback) {
      final legacy = _legacyRegistry;
      if (legacy != null) {
        final legacyId = _legacyFallbackIds[canonical] ?? canonical;
        final rawArg = _extractLegacyArg(normalized.params);
        final ok = await legacy.invokeDirect(
          legacyId,
          arg: rawArg,
          monitorId: normalized.target?.monitorId,
        );
        if (ok) return ShellActionResult.okResult;
      } else {
        // Check direct KitRequests fallback for panel/dock/system actions if no
        // registry was wired.
        final req = _legacyRequestFor(canonical);
        if (req != null) {
          KitRequests.send(req, monitorId: normalized.target?.monitorId);
          return ShellActionResult.okResult;
        }
      }
    }

    return ShellActionResult.unhandledResult;
  }

  static String? _extractLegacyArg(Map<String, Object?> params) {
    if (params.isEmpty) return null;
    if (params.containsKey('arg')) return params['arg']?.toString();
    for (final key in const <String>[
      'command',
      'url',
      'manifestId',
      'profile',
      'preset',
      'volume',
      'level',
      'delta',
      'workspaceId',
      'enabled',
      'page',
      'city',
      'ssid',
      'address',
      'name',
    ]) {
      if (params.containsKey(key) && params[key] != null) {
        return '${params[key]}';
      }
    }
    return jsonEncode(params);
  }

  static String? _legacyRequestFor(String canonicalId) => switch (canonicalId) {
    'notifications.toggle_dnd' => KitRequests.dnd,
    'power.caffeine_toggle' => KitRequests.caffeine,
    'tray.toggle_fold' => KitRequests.toggleTrayFold,
    'shell.toggle_edit_mode' => KitRequests.editDesktopMode,
    'panel.control_center' => KitRequests.controlCentre,
    'panel.notifications' => KitRequests.notificationCentre,
    'panel.settings' => KitRequests.settings,
    'panel.about' => KitRequests.about,
    'panel.clipboard' => KitRequests.clipboard,
    'panel.widgets' => KitRequests.widgetGallery,
    'panel.search' => KitRequests.search,
    'workspace.overview' => KitRequests.workspaceOverview,
    'workspace.next' => KitRequests.nextWorkspace,
    'workspace.prev' => KitRequests.prevWorkspace,
    _ => null,
  };
}

/// Process-wide Layer-2 unified [ShellActionEnvelope] dispatcher bridged with
/// [kitActions].
final ShellActionDispatcher shellActions = ShellActionDispatcher(
  legacyRegistry: kitActions,
);
