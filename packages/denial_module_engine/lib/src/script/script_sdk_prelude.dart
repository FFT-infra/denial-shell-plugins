/// Declarative Quickshell-inspired JavaScript SDK prelude injected into each
/// isolated QuickJS-ng script context.
///
/// Outputs pure JSON matching `ShellManifest` v1, `ShellSurfaceSpec`,
/// `KitModNode`, `KitPartOption`, `ShellDataBus`, and `ShellActionEnvelope`
/// without exposing any Dart or Flutter references.
library;

const String kDenialScriptSdkPrelude = r'''
(function (global) {
  'use strict';

  var _packId = 'script';
  var _packName = 'Script';
  var _packMode = 'widget';
  var _fallbackManifestId = 'mac';
  var _busSnapshot = {};
  var _settingsValues = {};
  var _settingsSchema = [];
  var _localState = {};
  var _subscriptions = Object.create(null);
  var _includeSeconds = false;
  var _publishes = [];
  var _actions = [];
  var _logs = [];
  var _handlers = Object.create(null);
  var _handlerSeq = 0;
  var _nodeSeq = 0;
  var _stateDirty = false;
  var _renderFn = null;

  var globalConsole = {
    log: function () { _pushLog('log', arguments); },
    info: function () { _pushLog('info', arguments); },
    warn: function () { _pushLog('warn', arguments); },
    error: function () { _pushLog('error', arguments); }
  };

  function _pushLog(level, args) {
    var parts = [];
    for (var i = 0; i < args.length; i++) {
      var a = args[i];
      if (typeof a === 'string') {
        parts.push(a);
      } else {
        try { parts.push(JSON.stringify(a)); } catch (_) { parts.push(String(a)); }
      }
    }
    _logs.push(level + ': ' + parts.join(' '));
    if (_logs.length > 50) _logs.shift();
  }

  function _isPlainObject(v) {
    return v !== null && typeof v === 'object' && !Array.isArray(v);
  }

  function _cloneJson(v) {
    if (v === null || v === undefined) return v;
    if (typeof v === 'number' || typeof v === 'string' || typeof v === 'boolean') return v;
    if (Array.isArray(v)) {
      var arr = [];
      for (var i = 0; i < v.length; i++) {
        var item = _cloneJson(v[i]);
        if (item !== undefined) arr.push(item);
      }
      return arr;
    }
    if (typeof v === 'object') {
      var out = {};
      var keys = Object.keys(v);
      for (var j = 0; j < keys.length; j++) {
        var k = keys[j];
        var val = _cloneJson(v[k]);
        if (val !== undefined) out[k] = val;
      }
      return out;
    }
    return undefined;
  }

  function _nextNodeId(kind, explicitId) {
    if (typeof explicitId === 'string' && explicitId.trim().length > 0) {
      return explicitId.trim();
    }
    _nodeSeq += 1;
    return _packId + '_' + kind + '_' + _nodeSeq;
  }

  function _normalizeAction(raw) {
    if (!raw) return undefined;
    if (typeof raw === 'function') {
      _handlerSeq += 1;
      var hid = 'h_' + _handlerSeq;
      _handlers[hid] = raw;
      return {
        id: 'script.invoke',
        params: {
          scriptId: _packId,
          handlerId: hid
        }
      };
    }
    if (typeof raw === 'string') {
      var id = raw.trim();
      return id ? { id: id } : undefined;
    }
    if (_isPlainObject(raw)) {
      if (typeof raw.id === 'string' && raw.id.trim().length > 0) {
        var env = { id: raw.id.trim() };
        if (_isPlainObject(raw.params)) env.params = _cloneJson(raw.params);
        if (_isPlainObject(raw.target)) env.target = _cloneJson(raw.target);
        return env;
      }
      if (typeof raw.kind === 'string') {
        return _cloneJson(raw);
      }
    }
    return undefined;
  }

  function _normalizeNode(kind, props) {
    var p = _isPlainObject(props) ? props : {};
    var node = {
      id: _nextNodeId(kind, p.id),
      kind: kind
    };
    var strFields = [
      'keyExpr', 'text', 'zhText', 'icon', 'imageUrl', 'valueExpr',
      'seriesExpr', 'barStyle', 'orientation', 'fontWeight',
      'colorRole', 'bgRole', 'borderColorRole', 'glassProfile',
      'align', 'visibleWhen', 'atomId'
    ];
    for (var i = 0; i < strFields.length; i++) {
      var f = strFields[i];
      if (typeof p[f] === 'string' && p[f].length > 0) node[f] = p[f];
    }
    if (node.text === undefined && typeof p.label === 'string') node.text = p.label;
    if (node.zhText === undefined && typeof p.zhLabel === 'string') node.zhText = p.zhLabel;
    if (node.colorRole === undefined && typeof p.color === 'string') node.colorRole = p.color;
    if (node.bgRole === undefined && typeof p.bg === 'string') node.bgRole = p.bg;
    if (node.borderColorRole === undefined && typeof p.borderColor === 'string') {
      node.borderColorRole = p.borderColor;
    }

    var numFields = [
      'maxValue', 'quarterTurns', 'fontSize', 'customColorRgb', 'customBgRgb',
      'borderWidth', 'radius', 'padding', 'gap', 'width', 'height',
      'flex', 'columns'
    ];
    for (var j = 0; j < numFields.length; j++) {
      var nf = numFields[j];
      if (typeof p[nf] === 'number' && isFinite(p[nf])) node[nf] = p[nf];
    }
    if (Array.isArray(p.seriesExprs)) node.seriesExprs = _cloneJson(p.seriesExprs);
    if (Array.isArray(p.seriesColors)) node.seriesColors = _cloneJson(p.seriesColors);
    if (_isPlainObject(p.atomOptions)) node.atomOptions = _cloneJson(p.atomOptions);

    var actionFields = [
      'onTap', 'onSecondaryTap', 'onMiddleTap', 'onDoubleTap',
      'onLongPress', 'onChanged', 'onScrollUp', 'onScrollDown'
    ];
    for (var k = 0; k < actionFields.length; k++) {
      var af = actionFields[k];
      if (p[af] !== undefined) {
        var act = _normalizeAction(p[af]);
        if (act !== undefined) node[af] = act;
      }
    }

    if (Array.isArray(p.children)) {
      var kids = [];
      for (var c = 0; c < p.children.length; c++) {
        var child = p.children[c];
        if (child === null || child === undefined || child === false) continue;
        if (typeof child === 'string' || typeof child === 'number') {
          kids.push(_normalizeNode('text', { text: String(child) }));
        } else if (_isPlainObject(child)) {
          kids.push(_ensureNodeIds(child));
        }
      }
      if (kids.length > 0) node.children = kids;
    }
    if (_isPlainObject(p.popoverContent)) {
      node.popoverContent = _ensureNodeIds(p.popoverContent);
    }
    if (_isPlainObject(p.itemTemplate)) {
      node.itemTemplate = _ensureNodeIds(p.itemTemplate);
    }
    return node;
  }

  function _ensureNodeIds(raw) {
    if (!_isPlainObject(raw)) return raw;
    if (typeof raw.id === 'string' && raw.id.trim().length > 0 && typeof raw.kind === 'string') {
      var copy = _cloneJson(raw);
      if (Array.isArray(copy.children)) {
        for (var i = 0; i < copy.children.length; i++) {
          copy.children[i] = _ensureNodeIds(copy.children[i]);
        }
      }
      if (_isPlainObject(copy.popoverContent)) {
        copy.popoverContent = _ensureNodeIds(copy.popoverContent);
      }
      if (_isPlainObject(copy.itemTemplate)) {
        copy.itemTemplate = _ensureNodeIds(copy.itemTemplate);
      }
      return copy;
    }
    return _normalizeNode(typeof raw.kind === 'string' ? raw.kind : 'column', raw);
  }

  function _container(kind, first, second) {
    var props = {};
    if (Array.isArray(first)) {
      if (_isPlainObject(second)) props = Object.assign({}, second);
      props.children = first;
    } else if (_isPlainObject(first)) {
      props = Object.assign({}, first);
    }
    return _normalizeNode(kind, props);
  }

  function _anchorToRelative(anchor) {
    switch (anchor) {
      case 'topLeading': return { xNorm: 0.02, yNorm: 0.04, pivotX: 0.0, pivotY: 0.0 };
      case 'topCenter': return { xNorm: 0.50, yNorm: 0.04, pivotX: 0.5, pivotY: 0.0 };
      case 'topTrailing': return { xNorm: 0.98, yNorm: 0.04, pivotX: 1.0, pivotY: 0.0 };
      case 'bottomLeading': return { xNorm: 0.02, yNorm: 0.96, pivotX: 0.0, pivotY: 1.0 };
      case 'bottomCenter': return { xNorm: 0.50, yNorm: 0.96, pivotX: 0.5, pivotY: 1.0 };
      case 'bottomTrailing': return { xNorm: 0.98, yNorm: 0.96, pivotX: 1.0, pivotY: 1.0 };
      case 'leftCenter': return { xNorm: 0.02, yNorm: 0.50, pivotX: 0.0, pivotY: 0.5 };
      case 'rightCenter': return { xNorm: 0.98, yNorm: 0.50, pivotX: 1.0, pivotY: 0.5 };
      case 'center':
      default:
        return { xNorm: 0.50, yNorm: 0.50, pivotX: 0.5, pivotY: 0.5 };
    }
  }

  var ui = {
    row: function (a, b) { return _container('row', a, b); },
    column: function (a, b) { return _container('column', a, b); },
    stack: function (a, b) { return _container('stack', a, b); },
    grid: function (a, b) { return _container('grid', a, b); },
    card: function (a, b) {
      if (_isPlainObject(a) && !Array.isArray(a) && typeof a.kind === 'string') {
        return _container('card', [a], b);
      }
      return _container('card', a, b);
    },
    text: function (textOrProps, extra) {
      if (typeof textOrProps === 'string' || typeof textOrProps === 'number') {
        var props = _isPlainObject(extra) ? Object.assign({}, extra) : {};
        props.text = String(textOrProps);
        return _normalizeNode('text', props);
      }
      return _normalizeNode('text', textOrProps);
    },
    icon: function (nameOrProps, extra) {
      if (typeof nameOrProps === 'string') {
        var props = _isPlainObject(extra) ? Object.assign({}, extra) : {};
        props.icon = nameOrProps;
        return _normalizeNode('icon', props);
      }
      return _normalizeNode('icon', nameOrProps);
    },
    image: function (urlOrProps, extra) {
      if (typeof urlOrProps === 'string') {
        var props = _isPlainObject(extra) ? Object.assign({}, extra) : {};
        props.imageUrl = urlOrProps;
        return _normalizeNode('image', props);
      }
      return _normalizeNode('image', urlOrProps);
    },
    spacer: function (flexOrProps) {
      if (typeof flexOrProps === 'number') return _normalizeNode('spacer', { flex: flexOrProps });
      if (_isPlainObject(flexOrProps)) return _normalizeNode('spacer', flexOrProps);
      return _normalizeNode('spacer', { flex: 1 });
    },
    divider: function (props) { return _normalizeNode('divider', props || {}); },
    button: function (labelOrProps, extra) {
      if (typeof labelOrProps === 'string') {
        var props = _isPlainObject(extra) ? Object.assign({}, extra) : {};
        props.text = labelOrProps;
        return _normalizeNode('button', props);
      }
      return _normalizeNode('button', labelOrProps);
    },
    toggle: function (props) { return _normalizeNode('toggle', props); },
    slider: function (props) { return _normalizeNode('slider', props); },
    ring: function (props) { return _normalizeNode('ring', props); },
    bar: function (props) { return _normalizeNode('bar', props); },
    chart: function (props) { return _normalizeNode('chart', props); },
    popover: function (props) { return _normalizeNode('popover', props); },
    atom: function (atomIdOrProps, optsOrProps) {
      if (typeof atomIdOrProps === 'string') {
        var p = _isPlainObject(optsOrProps) ? Object.assign({}, optsOrProps) : {};
        if (p.atomOptions === undefined && p.id === undefined && p.width === undefined && p.height === undefined) {
          return _normalizeNode('atom', { atomId: atomIdOrProps, atomOptions: p });
        }
        p.atomId = atomIdOrProps;
        return _normalizeNode('atom', p);
      }
      return _normalizeNode('atom', atomIdOrProps);
    },
    surface: function (raw) {
      var p = _isPlainObject(raw) ? Object.assign({}, raw) : {};
      var id = typeof p.id === 'string' && p.id.trim().length > 0
        ? p.id.trim()
        : _nextNodeId('surface', null);
      var role = typeof p.role === 'string' ? p.role : 'desktopLayer';
      var placement = _isPlainObject(p.placement) ? _cloneJson(p.placement) : {};
      if (p.width !== undefined && placement.width === undefined) placement.width = p.width;
      if (p.height !== undefined && placement.height === undefined) placement.height = p.height;
      if (p.maxWidth !== undefined && placement.maxWidth === undefined) placement.maxWidth = p.maxWidth;
      if (p.maxHeight !== undefined && placement.maxHeight === undefined) placement.maxHeight = p.maxHeight;
      if (_isPlainObject(p.insets) && placement.insets === undefined) placement.insets = _cloneJson(p.insets);
      if (typeof p.anchor === 'string' && placement.anchor === undefined) placement.anchor = p.anchor;
      if (typeof p.edge === 'string' && placement.edge === undefined) placement.edge = p.edge;
      if (typeof p.thickness === 'number' && placement.thickness === undefined) placement.thickness = p.thickness;
      if (typeof p.xNorm === 'number') {
        placement.mode = 'relative';
        placement.xNorm = p.xNorm;
        if (typeof p.yNorm === 'number') placement.yNorm = p.yNorm;
        if (typeof p.pivotX === 'number') placement.pivotX = p.pivotX;
        if (typeof p.pivotY === 'number') placement.pivotY = p.pivotY;
      }
      if (role === 'desktopLayer' && !placement.mode) {
        var rel = _anchorToRelative(placement.anchor || 'topTrailing');
        placement.mode = 'relative';
        placement.xNorm = rel.xNorm;
        placement.yNorm = rel.yNorm;
        placement.pivotX = rel.pivotX;
        placement.pivotY = rel.pivotY;
        if (!placement.insets) placement.insets = { top: 24, right: 24, bottom: 24, left: 24 };
      }

      var chrome = _isPlainObject(p.chrome) ? _cloneJson(p.chrome) : {};
      if (typeof p.material === 'string' && chrome.material === undefined) chrome.material = p.material;
      if (typeof p.cornerRadius === 'number' && chrome.cornerRadius === undefined) chrome.cornerRadius = p.cornerRadius;
      if (typeof p.padding === 'number' && chrome.padding === undefined) chrome.padding = p.padding;
      if (typeof p.edgeAttachment === 'string' && chrome.edgeAttachment === undefined) chrome.edgeAttachment = p.edgeAttachment;
      if (typeof p.motion === 'string' && chrome.motion === undefined) chrome.motion = p.motion;

      var lifecycle = _isPlainObject(p.lifecycle) ? _cloneJson(p.lifecycle) : {};
      if (typeof p.reserveWorkArea === 'boolean' && lifecycle.reserveWorkArea === undefined) {
        lifecycle.reserveWorkArea = p.reserveWorkArea;
      }
      if (typeof p.clickThrough === 'boolean' && lifecycle.clickThrough === undefined) {
        lifecycle.clickThrough = p.clickThrough;
      }
      if (typeof p.dismissOnOutsideTap === 'boolean' && lifecycle.dismissOnOutsideTap === undefined) {
        lifecycle.dismissOnOutsideTap = p.dismissOnOutsideTap;
      }

      var out = {
        id: id,
        role: role,
        enabled: p.enabled !== false,
        placement: placement,
        chrome: chrome,
        lifecycle: lifecycle,
        root: _ensureNodeIds(p.root || ui.column([]))
      };
      if (typeof p.slot === 'string' && p.slot.length > 0) out.slot = p.slot;
      if (typeof p.layer === 'string' && p.layer.length > 0) {
        out.layer = p.layer;
      } else if (role === 'desktopLayer') {
        out.layer = lifecycle.clickThrough ? 'desktop' : 'desktopControls';
      }
      if (_isPlainObject(p.outputs)) out.outputs = _cloneJson(p.outputs);
      if (_isPlainObject(p.config)) out.config = _cloneJson(p.config);
      if (_isPlainObject(p.subpages)) out.subpages = _cloneJson(p.subpages);
      return out;
    },
    manifest: function (raw) {
      var p = _isPlainObject(raw) ? _cloneJson(raw) : {};
      p.schemaVersion = 1;
      p.id = p.id || _packId;
      p.name = p.name || _packName;
      p.fallbackManifestId = p.fallbackManifestId || _fallbackManifestId;
      if (Array.isArray(_settingsSchema) && _settingsSchema.length > 0 && !Array.isArray(p.settingsSchema)) {
        p.settingsSchema = _cloneJson(_settingsSchema);
      }
      return p;
    }
  };

  function _readPath(obj, dottedPath, fallback) {
    if (!dottedPath || typeof dottedPath !== 'string') return fallback;
    var parts = dottedPath.split('.');
    var cur = obj;
    for (var i = 0; i < parts.length; i++) {
      var seg = parts[i];
      if (!seg) continue;
      if (cur === null || cur === undefined || typeof cur !== 'object') return fallback;
      cur = cur[seg];
    }
    return cur === undefined ? fallback : cur;
  }

  var bus = {
    subscribe: function (topics) {
      var list = Array.isArray(topics) ? topics : [topics];
      for (var i = 0; i < list.length; i++) {
        if (typeof list[i] !== 'string') continue;
        var t = list[i].trim();
        if (!t) continue;
        if (t === 'time.second' || t === 'time.hhmmss' || t === 'time.second_tick') {
          _includeSeconds = true;
          _subscriptions['time'] = true;
          continue;
        }
        var dot = t.indexOf('.');
        var top = dot > 0 ? t.slice(0, dot) : t;
        if (top === 'system') top = 'telemetry';
        if (top === 'wifi') top = 'network';
        _subscriptions[top] = true;
        if (t === 'media.spectrum') _subscriptions['media.spectrum'] = true;
      }
    },
    get: function (path, fallback) {
      return _readPath(_busSnapshot, path, fallback);
    },
    publish: function (keyOrTopic, value) {
      if (typeof keyOrTopic !== 'string' || !keyOrTopic.trim()) return false;
      _publishes.push({
        key: keyOrTopic.trim(),
        value: _cloneJson(value)
      });
      return true;
    }
  };

  var actions = {
    envelope: function (id, params, target) {
      var out = { id: String(id || '').trim() };
      if (_isPlainObject(params)) out.params = _cloneJson(params);
      if (_isPlainObject(target)) out.target = _cloneJson(target);
      return out;
    },
    dispatch: function (raw) {
      var env = _normalizeAction(raw);
      if (!env || typeof env.id !== 'string' || !env.id) return false;
      _actions.push(env);
      return true;
    }
  };

  var settings = {
    define: function (schemaList) {
      if (!Array.isArray(schemaList)) return;
      var cleaned = [];
      for (var i = 0; i < schemaList.length; i++) {
        var item = schemaList[i];
        if (!_isPlainObject(item) || typeof item.key !== 'string' || !item.key.trim()) continue;
        cleaned.push(_cloneJson(item));
      }
      _settingsSchema = cleaned;
    },
    get: function (key, fallback) {
      if (_settingsValues && Object.prototype.hasOwnProperty.call(_settingsValues, key)) {
        return _settingsValues[key];
      }
      for (var i = 0; i < _settingsSchema.length; i++) {
        if (_settingsSchema[i].key === key && _settingsSchema[i].defaultValue !== undefined) {
          return _settingsSchema[i].defaultValue;
        }
      }
      return fallback;
    }
  };

  var state = {
    get: function (key, fallback) {
      if (Object.prototype.hasOwnProperty.call(_localState, key)) {
        return _localState[key];
      }
      return fallback;
    },
    set: function (key, value) {
      if (typeof key !== 'string' || !key) return;
      _localState[key] = _cloneJson(value);
      _stateDirty = true;
    },
    all: function () {
      return _cloneJson(_localState);
    }
  };

  var moduleObj = { exports: {} };
  global.module = moduleObj;
  global.exports = moduleObj.exports;
  global.ui = ui;
  global.bus = bus;
  global.actions = actions;
  global.settings = settings;
  global.state = state;
  global.console = globalConsole;

  function _collectOutbox() {
    var pubs = _publishes;
    var acts = _actions;
    var logs = _logs;
    _publishes = [];
    _actions = [];
    _logs = [];
    return {
      subscriptions: Object.keys(_subscriptions),
      includeSeconds: _includeSeconds,
      settingsSchema: _cloneJson(_settingsSchema),
      publishes: pubs,
      actions: acts,
      state: _cloneJson(_localState),
      logs: logs
    };
  }

  global.__denial_init_meta = function (meta) {
    if (_isPlainObject(meta)) {
      _packId = String(meta.id || 'script');
      _packName = String(meta.name || _packId);
      _packMode = String(meta.mode || 'widget');
      _fallbackManifestId = String(meta.fallbackManifestId || 'mac');
      if (_isPlainObject(meta.settings)) _settingsValues = meta.settings;
    }
  };

  global.__denial_finish_load = function () {
    var exp = global.module && global.module.exports;
    if (typeof exp === 'function') {
      _renderFn = exp;
    } else if (_isPlainObject(exp) && typeof exp.render === 'function') {
      _renderFn = exp.render;
    } else if (typeof global.render === 'function') {
      _renderFn = global.render;
    } else if (_isPlainObject(exp) && (Array.isArray(exp.surfaces) || typeof exp.id === 'string')) {
      _renderFn = function () { return exp; };
    } else {
      _renderFn = null;
    }
    var res = _collectOutbox();
    res.hasRender = typeof _renderFn === 'function';
    return res;
  };

  global.__denial_render = function (payload) {
    if (_isPlainObject(payload)) {
      if (_isPlainObject(payload.bus)) _busSnapshot = payload.bus;
      if (_isPlainObject(payload.settings)) _settingsValues = payload.settings;
    }
    _handlers = Object.create(null);
    _handlerSeq = 0;
    _nodeSeq = 0;
    _stateDirty = false;
    var output = null;
    if (typeof _renderFn === 'function') {
      output = _renderFn({
        bus: bus,
        actions: actions,
        settings: settings,
        state: state,
        ui: ui,
        pack: { id: _packId, name: _packName, mode: _packMode },
        busData: _busSnapshot,
        settingsData: _settingsValues
      });
    }
    var out = _collectOutbox();
    out.output = _cloneJson(output);
    return out;
  };

  global.__denial_invoke = function (payload) {
    _stateDirty = false;
    var hid = payload && payload.handlerId ? String(payload.handlerId) : '';
    var fn = hid ? _handlers[hid] : null;
    if (typeof fn !== 'function') {
      var miss = _collectOutbox();
      miss.handled = false;
      miss.stateChanged = false;
      return miss;
    }
    fn(payload && payload.params ? payload.params : {});
    var out = _collectOutbox();
    out.handled = true;
    out.stateChanged = _stateDirty;
    return out;
  };
})(globalThis);
''';
