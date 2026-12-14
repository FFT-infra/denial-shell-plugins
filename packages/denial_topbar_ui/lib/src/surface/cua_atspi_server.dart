import 'dart:async';
import 'dart:io' show pid;

import 'package:dbus/dbus.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_services/cua_ui_tree_logic.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;

import 'cua_ui_bridge.dart';

/// Active accessibility transport source for Denial Shell UI.
///
/// Designed as a clean swap seam:
/// - Today: [pluginAtSpi] bridges Flutter Semantics onto `org.a11y.Bus` so
///   `cua` sees Denial Shell natively.
/// - Future: if upstream Denial ships native Flutter Linux AT-SPI2 in
///   `deniald`, [CuaAtSpiServer] detects the same-PID native registration and
///   yields automatically to [nativeCompositor] without duplicating entries.
enum CuaAtSpiSource { disabled, pluginAtSpi, nativeCompositor }

/// Active window-activation transport seam prepared for upstream Denial #354
/// (plugin-declared Wayland protocols).
///
/// - Today: [shellIpc] exposes window list/activate/close/place via
///   `KitIpcServer` (`windows` verb).
/// - Future: once #354 lands, a plugin-bundled
///   `wlr-foreign-toplevel-management-unstable-v1.xml` adapter plugs straight
///   into the same [CuaUiBridge] window operations as [waylandProtocol].
enum CuaForeignToplevelSource { shellIpc, waylandProtocol }

const String _a11yBusService = 'org.a11y.Bus';
const String _a11yBusPath = '/org/a11y/bus';
const String _registryService = 'org.a11y.atspi.Registry';
const String _rootPath = '/org/a11y/atspi/accessible/root';
const String _windowPath = '/org/a11y/atspi/accessible/window';
const String _nodePathPrefix = '/org/a11y/atspi/accessible/n/';

const String _ifaceAccessible = 'org.a11y.atspi.Accessible';
const String _ifaceApplication = 'org.a11y.atspi.Application';
const String _ifaceComponent = 'org.a11y.atspi.Component';
const String _ifaceAction = 'org.a11y.atspi.Action';
const String _ifaceSocket = 'org.a11y.atspi.Socket';

/// Bridges Denial Shell's live Flutter Semantics tree directly onto Linux's
/// `org.a11y.Bus` (AT-SPI2) so `cua` (`list_windows`,
/// `get_window_state`, `click(element_token)`) discovers and operates the Top
/// Bar, Dock, Control Center, and Popups natively without any wrapper script.
class CuaAtSpiServer {
  CuaAtSpiServer._();

  static final CuaAtSpiServer instance = CuaAtSpiServer._();

  DBusClient? _client;
  Object? _owner;
  bool _starting = false;
  String _parentBus = _registryService;
  String _parentPath = _rootPath;
  int _appId = 1;

  List<CuaUiNode> _nodes = const <CuaUiNode>[];
  DateTime _lastSyncAt = DateTime.fromMillisecondsSinceEpoch(0);
  final Map<int, _AtSpiNodeObject> _registeredNodes =
      <int, _AtSpiNodeObject>{};

  bool get isRunning => _client != null;
  CuaAtSpiSource _source = CuaAtSpiSource.disabled;
  CuaAtSpiSource get source => _source;
  CuaForeignToplevelSource get foreignToplevelSource =>
      CuaForeignToplevelSource.shellIpc;

  Future<bool> _hasNativeSamePidAtSpi(DBusClient a11yClient) async {
    try {
      final reg = DBusRemoteObject(
        a11yClient,
        name: _registryService,
        path: DBusObjectPath(_rootPath),
      );
      final childrenRes = await reg.callMethod(
        _ifaceAccessible,
        'GetChildren',
        const <DBusValue>[],
        replySignature: DBusSignature('a(so)'),
      );
      if (childrenRes.returnValues.isEmpty) return false;
      final dbusDaemon = DBusRemoteObject(
        a11yClient,
        name: 'org.freedesktop.DBus',
        path: DBusObjectPath('/org/freedesktop/DBus'),
      );
      for (final entry in childrenRes.returnValues.first.asArray()) {
        final pair = entry.asStruct();
        if (pair.isEmpty) continue;
        final busName = pair[0].asString();
        if (busName.isEmpty || busName == a11yClient.uniqueName) continue;
        try {
          final pidRes = await dbusDaemon.callMethod(
            'org.freedesktop.DBus',
            'GetConnectionUnixProcessID',
            <DBusValue>[DBusString(busName)],
            replySignature: DBusSignature('u'),
          );
          if (pidRes.returnValues.isNotEmpty &&
              pidRes.returnValues.first.asUint32() == pid) {
            return true;
          }
        } on Object {
          continue;
        }
      }
    } on Object {
      // Registry unavailable or unreachable; proceed best-effort.
    }
    return false;
  }

  Future<void> start({required Object owner}) async {
    if (_client != null || _starting) return;
    if (kitStore.read()['cuaAtSpiEnabled'] == false) {
      _source = CuaAtSpiSource.disabled;
      return;
    }
    _starting = true;
    _owner = owner;
    try {
      final session = DBusClient.session();
      String address;
      try {
        final busObj = DBusRemoteObject(
          session,
          name: _a11yBusService,
          path: DBusObjectPath(_a11yBusPath),
        );
        final res = await busObj.callMethod(
          _a11yBusService,
          'GetAddress',
          const <DBusValue>[],
          replySignature: DBusSignature('s'),
        );
        address = res.returnValues.first.asString();
      } finally {
        await session.close();
      }
      if (address.isEmpty) return;

      final client = DBusClient(DBusAddress(address));
      // Future-proof yield: if upstream deniald / Flutter embedder already
      // exposes native AT-SPI2 for this process PID, step aside cleanly.
      if (await _hasNativeSamePidAtSpi(client)) {
        await client.close();
        _source = CuaAtSpiSource.nativeCompositor;
        return;
      }
      final rootObj = _AtSpiRootObject(this);
      final windowObj = _AtSpiWindowObject(this);
      await client.registerObject(rootObj);
      await client.registerObject(windowObj);

      final reg = DBusRemoteObject(
        client,
        name: _registryService,
        path: DBusObjectPath(_rootPath),
      );
      final embedRes = await reg.callMethod(
        _ifaceSocket,
        'Embed',
        <DBusValue>[
          DBusStruct(<DBusValue>[
            DBusString(client.uniqueName),
            DBusObjectPath(_rootPath),
          ]),
        ],
        replySignature: DBusSignature('(so)'),
      );
      if (embedRes.returnValues.isNotEmpty) {
        final pair = embedRes.returnValues.first.asStruct();
        if (pair.length >= 2) {
          _parentBus = pair[0].asString();
          _parentPath = pair[1].asObjectPath().value;
        }
      }

      _client = client;
      _source = CuaAtSpiSource.pluginAtSpi;
    } on Object {
      // Accessibility bus absent or unavailable; stay silent without crashing.
      await stop(owner: owner);
    } finally {
      _starting = false;
    }
  }

  Future<void> stop({required Object owner}) async {
    if (_owner != null && _owner != owner) return;
    final client = _client;
    _client = null;
    _owner = null;
    _nodes = const <CuaUiNode>[];
    _registeredNodes.clear();
    if (client == null) return;
    try {
      final reg = DBusRemoteObject(
        client,
        name: _registryService,
        path: DBusObjectPath(_rootPath),
      );
      await reg.callMethod(
        _ifaceSocket,
        'Unembed',
        <DBusValue>[
          DBusStruct(<DBusValue>[
            DBusString(client.uniqueName),
            DBusObjectPath(_rootPath),
          ]),
        ],
      );
    } on Object {
      // Best-effort cleanup on shutdown.
    }
    try {
      await client.close();
    } on Object {
      // Ignore close errors.
    }
  }

  String get uniqueName => _client?.uniqueName ?? '';

  Future<List<CuaUiNode>> ensureFreshNodes() async {
    final client = _client;
    if (client == null) return const <CuaUiNode>[];
    final now = DateTime.now();
    if (_nodes.isNotEmpty &&
        now.difference(_lastSyncAt) < const Duration(milliseconds: 220)) {
      return _nodes;
    }
    final snap = await CuaUiBridge.collectLiveNodes();
    final filtered = <CuaUiNode>[
      for (final n in snap.nodes)
        if (n.isInteractive || n.displayLabel.isNotEmpty) n,
    ];
    _nodes = filtered;
    _lastSyncAt = DateTime.now();

    final keepIds = <int>{for (final n in filtered) n.nodeId};
    final stale = <int>[
      for (final id in _registeredNodes.keys)
        if (!keepIds.contains(id)) id,
    ];
    for (final id in stale) {
      final obj = _registeredNodes.remove(id);
      if (obj != null) {
        try {
          await client.unregisterObject(obj);
        } on Object {
          // Ignore stale object unregistration errors.
        }
      }
    }
    for (var i = 0; i < filtered.length; i++) {
      final node = filtered[i];
      final existing = _registeredNodes[node.nodeId];
      if (existing != null) {
        existing.update(node, i);
      } else {
        final created = _AtSpiNodeObject(this, node, i);
        _registeredNodes[node.nodeId] = created;
        try {
          await client.registerObject(created);
        } on Object {
          _registeredNodes.remove(node.nodeId);
        }
      }
    }
    return _nodes;
  }

  ({int x, int y, int width, int height}) screenExtents() {
    for (final rv in WidgetsBinding.instance.renderViews) {
      final dpr = rv.configuration.devicePixelRatio;
      final inv = dpr > 0 ? 1.0 / dpr : 1.0;
      final sz = rv.size;
      if (sz.width > 0 && sz.height > 0) {
        return (
          x: 0,
          y: 0,
          width: (sz.width * (dpr > 0 ? 1.0 : inv)).round(),
          height: (sz.height * (dpr > 0 ? 1.0 : inv)).round(),
        );
      }
    }
    return (x: 0, y: 0, width: 1524, height: 1016);
  }
}

DBusDict _stringDict(Map<String, String> entries) => DBusDict(
  DBusSignature('s'),
  DBusSignature('s'),
  <DBusValue, DBusValue>{
    for (final e in entries.entries) DBusString(e.key): DBusString(e.value),
  },
);

DBusStruct _ref(String bus, String path) =>
    DBusStruct(<DBusValue>[DBusString(bus), DBusObjectPath(path)]);

int _roleCode(String role) => switch (role) {
  'button' => 43, // ATSPI_ROLE_PUSH_BUTTON
  'toggle' => 62, // ATSPI_ROLE_TOGGLE_BUTTON
  'checkbox' => 7, // ATSPI_ROLE_CHECK_BOX
  'slider' => 51, // ATSPI_ROLE_SLIDER
  'textField' => 60, // ATSPI_ROLE_TEXT
  'header' => 85, // ATSPI_ROLE_HEADING
  'link' => 87, // ATSPI_ROLE_LINK
  _ => 29, // ATSPI_ROLE_LABEL
};

String _atspiActionName(String action) => switch (action) {
  'tap' => 'click',
  'longPress' => 'context',
  'increase' => 'increase',
  'decrease' => 'decrease',
  'focus' => 'focus',
  'dismiss' => 'dismiss',
  _ => action,
};

DBusArray _stateBits({
  bool active = false,
  bool enabled = true,
  bool focused = false,
  bool selected = false,
  bool checked = false,
  bool focusable = false,
}) {
  // AT-SPI2 state bit positions (word 0 = bits 0..31):
  // ACTIVE=1, CHECKED=4, ENABLED=7, FOCUSABLE=10, FOCUSED=11,
  // SELECTED=23, SENSITIVE=24, SHOWING=26, VISIBLE=30.
  var word0 = (1 << 26) | (1 << 30);
  if (active) word0 |= (1 << 1);
  if (checked) word0 |= (1 << 4);
  if (enabled) word0 |= (1 << 7) | (1 << 24);
  if (focusable) word0 |= (1 << 10);
  if (focused) word0 |= (1 << 11);
  if (selected) word0 |= (1 << 23);
  return DBusArray.uint32(<int>[word0, 0]);
}

class _AtSpiRootObject extends DBusObject {
  _AtSpiRootObject(this._server) : super(DBusObjectPath(_rootPath));

  final CuaAtSpiServer _server;

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    if (interface == _ifaceAccessible) {
      return switch (name) {
        'Name' => DBusGetPropertyResponse(const DBusString('denial-shell')),
        'Description' => DBusGetPropertyResponse(
          const DBusString('Denial Desktop Shell'),
        ),
        'Parent' => DBusGetPropertyResponse(
          _ref(_server._parentBus, _server._parentPath),
        ),
        'ChildCount' => DBusGetPropertyResponse(const DBusInt32(1)),
        'Locale' => DBusGetPropertyResponse(const DBusString('en_US.UTF-8')),
        'AccessibleId' => DBusGetPropertyResponse(
          const DBusString('denial-shell'),
        ),
        'HelpText' => DBusGetPropertyResponse(const DBusString('')),
        'version' => DBusGetPropertyResponse(const DBusUint32(1)),
        _ => DBusMethodErrorResponse.unknownProperty(),
      };
    }
    if (interface == _ifaceApplication) {
      return switch (name) {
        'ToolkitName' => DBusGetPropertyResponse(const DBusString('flutter')),
        'Version' || 'ToolkitVersion' => DBusGetPropertyResponse(
          const DBusString('0.7.1'),
        ),
        'AtspiVersion' => DBusGetPropertyResponse(const DBusString('2.1')),
        'InterfaceVersion' => DBusGetPropertyResponse(const DBusUint32(1)),
        'Id' => DBusGetPropertyResponse(DBusInt32(_server._appId)),
        _ => DBusMethodErrorResponse.unknownProperty(),
      };
    }
    return DBusMethodErrorResponse.unknownProperty();
  }

  @override
  Future<DBusMethodResponse> setProperty(
    String interface,
    String name,
    DBusValue value,
  ) async {
    if (interface == _ifaceApplication && name == 'Id') {
      _server._appId = value.asInt32();
      return DBusMethodSuccessResponse();
    }
    return DBusMethodErrorResponse.propertyReadOnly();
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async {
    if (interface == _ifaceAccessible) {
      return DBusGetAllPropertiesResponse(<String, DBusValue>{
        'Name': const DBusString('denial-shell'),
        'Description': const DBusString('Denial Desktop Shell'),
        'Parent': _ref(_server._parentBus, _server._parentPath),
        'ChildCount': const DBusInt32(1),
        'Locale': const DBusString('en_US.UTF-8'),
        'AccessibleId': const DBusString('denial-shell'),
        'HelpText': const DBusString(''),
        'version': const DBusUint32(1),
      });
    }
    if (interface == _ifaceApplication) {
      return DBusGetAllPropertiesResponse(<String, DBusValue>{
        'ToolkitName': const DBusString('flutter'),
        'Version': const DBusString('0.7.1'),
        'ToolkitVersion': const DBusString('0.7.1'),
        'AtspiVersion': const DBusString('2.1'),
        'InterfaceVersion': const DBusUint32(1),
        'Id': DBusInt32(_server._appId),
      });
    }
    return DBusGetAllPropertiesResponse(const <String, DBusValue>{});
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface == _ifaceAccessible) {
      final winRef = _ref(_server.uniqueName, _windowPath);
      return switch (call.name) {
        'GetChildren' => DBusMethodSuccessResponse(<DBusValue>[
          DBusArray(DBusSignature('(so)'), <DBusValue>[winRef]),
        ]),
        'GetChildAtIndex' => DBusMethodSuccessResponse(<DBusValue>[
          call.values.first.asInt32() == 0
              ? winRef
              : _ref('', '/org/a11y/atspi/null'),
        ]),
        'GetIndexInParent' => DBusMethodSuccessResponse(const <DBusValue>[
          DBusInt32(0),
        ]),
        'GetRelationSet' => DBusMethodSuccessResponse(<DBusValue>[
          DBusArray(DBusSignature('(ua(so))'), const <DBusValue>[]),
        ]),
        'GetRole' => DBusMethodSuccessResponse(const <DBusValue>[
          DBusUint32(75), // ATSPI_ROLE_APPLICATION
        ]),
        'GetRoleName' || 'GetLocalizedRoleName' => DBusMethodSuccessResponse(
          const <DBusValue>[DBusString('application')],
        ),
        'GetState' => DBusMethodSuccessResponse(<DBusValue>[
          _stateBits(enabled: true),
        ]),
        'GetAttributes' => DBusMethodSuccessResponse(<DBusValue>[
          _stringDict(const <String, String>{}),
        ]),
        'GetApplication' => DBusMethodSuccessResponse(<DBusValue>[
          _ref(_server.uniqueName, _rootPath),
        ]),
        'GetInterfaces' => DBusMethodSuccessResponse(<DBusValue>[
          DBusArray.string(const <String>[_ifaceAccessible, _ifaceApplication]),
        ]),
        _ => DBusMethodErrorResponse.unknownMethod(),
      };
    }
    if (call.interface == _ifaceApplication) {
      return switch (call.name) {
        'GetLocale' => DBusMethodSuccessResponse(const <DBusValue>[
          DBusString('en_US.UTF-8'),
        ]),
        'GetApplicationBusAddress' => DBusMethodSuccessResponse(
          const <DBusValue>[DBusString('')],
        ),
        _ => DBusMethodErrorResponse.unknownMethod(),
      };
    }
    return DBusMethodErrorResponse.unknownInterface();
  }
}

class _AtSpiWindowObject extends DBusObject {
  _AtSpiWindowObject(this._server) : super(DBusObjectPath(_windowPath));

  final CuaAtSpiServer _server;

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    if (interface == _ifaceAccessible) {
      final nodes = await _server.ensureFreshNodes();
      return switch (name) {
        'Name' => DBusGetPropertyResponse(const DBusString('Denial Shell')),
        'Description' => DBusGetPropertyResponse(
          const DBusString('Top Bar, Dock, and Shell Panels'),
        ),
        'Parent' => DBusGetPropertyResponse(
          _ref(_server.uniqueName, _rootPath),
        ),
        'ChildCount' => DBusGetPropertyResponse(DBusInt32(nodes.length)),
        'Locale' => DBusGetPropertyResponse(const DBusString('en_US.UTF-8')),
        'AccessibleId' => DBusGetPropertyResponse(
          const DBusString('denial-shell-frame'),
        ),
        'HelpText' => DBusGetPropertyResponse(const DBusString('')),
        'version' => DBusGetPropertyResponse(const DBusUint32(1)),
        _ => DBusMethodErrorResponse.unknownProperty(),
      };
    }
    if (interface == _ifaceComponent && name == 'version') {
      return DBusGetPropertyResponse(const DBusUint32(1));
    }
    return DBusMethodErrorResponse.unknownProperty();
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async {
    if (interface == _ifaceAccessible) {
      final nodes = await _server.ensureFreshNodes();
      return DBusGetAllPropertiesResponse(<String, DBusValue>{
        'Name': const DBusString('Denial Shell'),
        'Description': const DBusString('Top Bar, Dock, and Shell Panels'),
        'Parent': _ref(_server.uniqueName, _rootPath),
        'ChildCount': DBusInt32(nodes.length),
        'Locale': const DBusString('en_US.UTF-8'),
        'AccessibleId': const DBusString('denial-shell-frame'),
        'HelpText': const DBusString(''),
        'version': const DBusUint32(1),
      });
    }
    return DBusGetAllPropertiesResponse(const <String, DBusValue>{});
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface == _ifaceAccessible) {
      switch (call.name) {
        case 'GetChildren':
          final nodes = await _server.ensureFreshNodes();
          return DBusMethodSuccessResponse(<DBusValue>[
            DBusArray(
              DBusSignature('(so)'),
              <DBusValue>[
                for (final n in nodes)
                  _ref(_server.uniqueName, '$_nodePathPrefix${n.nodeId}'),
              ],
            ),
          ]);
        case 'GetChildAtIndex':
          final nodes = await _server.ensureFreshNodes();
          final idx = call.values.first.asInt32();
          return DBusMethodSuccessResponse(<DBusValue>[
            idx >= 0 && idx < nodes.length
                ? _ref(_server.uniqueName, '$_nodePathPrefix${nodes[idx].nodeId}')
                : _ref('', '/org/a11y/atspi/null'),
          ]);
        case 'GetIndexInParent':
          return DBusMethodSuccessResponse(const <DBusValue>[DBusInt32(0)]);
        case 'GetRelationSet':
          return DBusMethodSuccessResponse(<DBusValue>[
            DBusArray(DBusSignature('(ua(so))'), const <DBusValue>[]),
          ]);
        case 'GetRole':
          return DBusMethodSuccessResponse(const <DBusValue>[
            DBusUint32(22), // ATSPI_ROLE_FRAME
          ]);
        case 'GetRoleName' || 'GetLocalizedRoleName':
          return DBusMethodSuccessResponse(const <DBusValue>[
            DBusString('frame'),
          ]);
        case 'GetState':
          return DBusMethodSuccessResponse(<DBusValue>[
            _stateBits(active: true, enabled: true),
          ]);
        case 'GetAttributes':
          return DBusMethodSuccessResponse(<DBusValue>[
            _stringDict(const <String, String>{
              'toolkit': 'flutter',
              'shell': 'denial',
            }),
          ]);
        case 'GetApplication':
          return DBusMethodSuccessResponse(<DBusValue>[
            _ref(_server.uniqueName, _rootPath),
          ]);
        case 'GetInterfaces':
          return DBusMethodSuccessResponse(<DBusValue>[
            DBusArray.string(const <String>[_ifaceAccessible, _ifaceComponent]),
          ]);
      }
      return DBusMethodErrorResponse.unknownMethod();
    }
    if (call.interface == _ifaceComponent) {
      final ext = _server.screenExtents();
      return switch (call.name) {
        'GetExtents' => DBusMethodSuccessResponse(<DBusValue>[
          DBusStruct(<DBusValue>[
            DBusInt32(ext.x),
            DBusInt32(ext.y),
            DBusInt32(ext.width),
            DBusInt32(ext.height),
          ]),
        ]),
        'GetPosition' => DBusMethodSuccessResponse(<DBusValue>[
          DBusInt32(ext.x),
          DBusInt32(ext.y),
        ]),
        'GetSize' => DBusMethodSuccessResponse(<DBusValue>[
          DBusInt32(ext.width),
          DBusInt32(ext.height),
        ]),
        'Contains' => DBusMethodSuccessResponse(const <DBusValue>[
          DBusBoolean(true),
        ]),
        'GetLayer' => DBusMethodSuccessResponse(const <DBusValue>[
          DBusUint32(5), // LAYER_WINDOW
        ]),
        'GetMDIZOrder' => DBusMethodSuccessResponse(const <DBusValue>[
          DBusInt16(0),
        ]),
        'GrabFocus' => DBusMethodSuccessResponse(const <DBusValue>[
          DBusBoolean(true),
        ]),
        'GetAlpha' => DBusMethodSuccessResponse(const <DBusValue>[
          DBusDouble(1.0),
        ]),
        _ => DBusMethodErrorResponse.unknownMethod(),
      };
    }
    return DBusMethodErrorResponse.unknownInterface();
  }
}

class _AtSpiNodeObject extends DBusObject {
  _AtSpiNodeObject(this._server, this._node, this._index)
    : super(DBusObjectPath('$_nodePathPrefix${_node.nodeId}'));

  final CuaAtSpiServer _server;
  CuaUiNode _node;
  int _index;

  void update(CuaUiNode node, int index) {
    _node = node;
    _index = index;
  }

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    if (interface == _ifaceAccessible) {
      return switch (name) {
        'Name' => DBusGetPropertyResponse(DBusString(_node.displayLabel)),
        'Description' => DBusGetPropertyResponse(
          DBusString(_node.hint.isNotEmpty ? _node.hint : _node.value),
        ),
        'Parent' => DBusGetPropertyResponse(
          _ref(_server.uniqueName, _windowPath),
        ),
        'ChildCount' => DBusGetPropertyResponse(const DBusInt32(0)),
        'Locale' => DBusGetPropertyResponse(const DBusString('en_US.UTF-8')),
        'AccessibleId' => DBusGetPropertyResponse(
          DBusString('shell-node-${_node.nodeId}'),
        ),
        'HelpText' => DBusGetPropertyResponse(DBusString(_node.tooltip)),
        'version' => DBusGetPropertyResponse(const DBusUint32(1)),
        _ => DBusMethodErrorResponse.unknownProperty(),
      };
    }
    if (interface == _ifaceAction) {
      return switch (name) {
        'NActions' => DBusGetPropertyResponse(DBusInt32(_node.actions.length)),
        'version' => DBusGetPropertyResponse(const DBusUint32(1)),
        _ => DBusMethodErrorResponse.unknownProperty(),
      };
    }
    if (interface == _ifaceComponent && name == 'version') {
      return DBusGetPropertyResponse(const DBusUint32(1));
    }
    return DBusMethodErrorResponse.unknownProperty();
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async {
    if (interface == _ifaceAccessible) {
      return DBusGetAllPropertiesResponse(<String, DBusValue>{
        'Name': DBusString(_node.displayLabel),
        'Description': DBusString(
          _node.hint.isNotEmpty ? _node.hint : _node.value,
        ),
        'Parent': _ref(_server.uniqueName, _windowPath),
        'ChildCount': const DBusInt32(0),
        'Locale': const DBusString('en_US.UTF-8'),
        'AccessibleId': DBusString('shell-node-${_node.nodeId}'),
        'HelpText': DBusString(_node.tooltip),
        'version': const DBusUint32(1),
      });
    }
    if (interface == _ifaceAction) {
      return DBusGetAllPropertiesResponse(<String, DBusValue>{
        'NActions': DBusInt32(_node.actions.length),
        'version': const DBusUint32(1),
      });
    }
    return DBusGetAllPropertiesResponse(const <String, DBusValue>{});
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface == _ifaceAccessible) {
      return switch (call.name) {
        'GetChildren' => DBusMethodSuccessResponse(<DBusValue>[
          DBusArray(DBusSignature('(so)'), const <DBusValue>[]),
        ]),
        'GetChildAtIndex' => DBusMethodSuccessResponse(<DBusValue>[
          _ref('', '/org/a11y/atspi/null'),
        ]),
        'GetIndexInParent' => DBusMethodSuccessResponse(<DBusValue>[
          DBusInt32(_index),
        ]),
        'GetRelationSet' => DBusMethodSuccessResponse(<DBusValue>[
          DBusArray(DBusSignature('(ua(so))'), const <DBusValue>[]),
        ]),
        'GetRole' => DBusMethodSuccessResponse(<DBusValue>[
          DBusUint32(_roleCode(_node.role)),
        ]),
        'GetRoleName' || 'GetLocalizedRoleName' => DBusMethodSuccessResponse(
          <DBusValue>[DBusString(_node.role)],
        ),
        'GetState' => DBusMethodSuccessResponse(<DBusValue>[
          _stateBits(
            enabled: _node.enabled,
            focused: _node.focused,
            selected: _node.selected,
            checked: _node.toggled == true || _node.checked == true,
            focusable: _node.isInteractive,
          ),
        ]),
        'GetAttributes' => DBusMethodSuccessResponse(<DBusValue>[
          _stringDict(<String, String>{
            'token': _node.token,
            if (_node.value.isNotEmpty) 'value': _node.value,
          }),
        ]),
        'GetApplication' => DBusMethodSuccessResponse(<DBusValue>[
          _ref(_server.uniqueName, _rootPath),
        ]),
        'GetInterfaces' => DBusMethodSuccessResponse(<DBusValue>[
          DBusArray.string(<String>[
            _ifaceAccessible,
            _ifaceComponent,
            if (_node.actions.isNotEmpty) _ifaceAction,
          ]),
        ]),
        _ => DBusMethodErrorResponse.unknownMethod(),
      };
    }
    if (call.interface == _ifaceComponent) {
      final b = _node.bounds;
      final x = b.x.round();
      final y = b.y.round();
      final w = b.width.round();
      final h = b.height.round();
      return switch (call.name) {
        'GetExtents' => DBusMethodSuccessResponse(<DBusValue>[
          DBusStruct(<DBusValue>[
            DBusInt32(x),
            DBusInt32(y),
            DBusInt32(w),
            DBusInt32(h),
          ]),
        ]),
        'GetPosition' => DBusMethodSuccessResponse(<DBusValue>[
          DBusInt32(x),
          DBusInt32(y),
        ]),
        'GetSize' => DBusMethodSuccessResponse(<DBusValue>[
          DBusInt32(w),
          DBusInt32(h),
        ]),
        'Contains' => () {
          final px = call.values[0].asInt32();
          final py = call.values[1].asInt32();
          return DBusMethodSuccessResponse(<DBusValue>[
            DBusBoolean(px >= x && px <= x + w && py >= y && py <= y + h),
          ]);
        }(),
        'GetLayer' => DBusMethodSuccessResponse(const <DBusValue>[
          DBusUint32(3), // LAYER_WIDGET
        ]),
        'GetMDIZOrder' => DBusMethodSuccessResponse(const <DBusValue>[
          DBusInt16(0),
        ]),
        'GrabFocus' => DBusMethodSuccessResponse(<DBusValue>[
          DBusBoolean(
            await CuaUiBridge.performNodeAction(_node.nodeId, 'focus'),
          ),
        ]),
        'GetAlpha' => DBusMethodSuccessResponse(const <DBusValue>[
          DBusDouble(1.0),
        ]),
        _ => DBusMethodErrorResponse.unknownMethod(),
      };
    }
    if (call.interface == _ifaceAction) {
      switch (call.name) {
        case 'GetActions':
          return DBusMethodSuccessResponse(<DBusValue>[
            DBusArray(
              DBusSignature('(sss)'),
              <DBusValue>[
                for (final a in _node.actions)
                  DBusStruct(<DBusValue>[
                    DBusString(_atspiActionName(a)),
                    DBusString(_atspiActionName(a)),
                    const DBusString(''),
                  ]),
              ],
            ),
          ]);
        case 'GetName' || 'GetDescription':
          final idx = call.values.first.asInt32();
          final name = idx >= 0 && idx < _node.actions.length
              ? _atspiActionName(_node.actions[idx])
              : '';
          return DBusMethodSuccessResponse(<DBusValue>[DBusString(name)]);
        case 'GetKeyBinding':
          return DBusMethodSuccessResponse(const <DBusValue>[DBusString('')]);
        case 'DoAction':
          final idx = call.values.first.asInt32();
          if (idx < 0 || idx >= _node.actions.length) {
            return DBusMethodSuccessResponse(const <DBusValue>[
              DBusBoolean(false),
            ]);
          }
          final ok = await CuaUiBridge.performNodeAction(
            _node.nodeId,
            _node.actions[idx],
          );
          return DBusMethodSuccessResponse(<DBusValue>[DBusBoolean(ok)]);
      }
      return DBusMethodErrorResponse.unknownMethod();
    }
    return DBusMethodErrorResponse.unknownInterface();
  }
}
