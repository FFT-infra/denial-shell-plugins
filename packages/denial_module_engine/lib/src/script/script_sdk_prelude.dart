/// Core runtime JS SDK prelude injected into each QuickJS-ng script context:
/// CommonJS `require('./...')`, persistent `storage`, reactive `bus`, `state`,
/// Promise-returning `actions`, `settings`, `pack.assetUrl`, and hot-reload
/// lifecycle hooks.
library;

export 'script_sdk_host_prelude.dart' show kDenialScriptHostPrelude;
export 'script_sdk_ui_prelude.dart' show kDenialScriptUiPrelude;

const String kDenialScriptSdkPrelude = r'''
(function (global) {
  'use strict';

  var _packId = 'script';
  var _packName = 'Script';
  var _packMode = 'widget';
  var _packDir = '';
  var _fallbackManifestId = 'mac';
  var _entryFile = 'index.js';
  var _moduleFiles = Object.create(null);
  var _moduleCache = Object.create(null);

  var _busSnapshot = {};
  var _settingsValues = {};
  var _settingsSchema = [];
  var _settingsBlueprint = null;
  var _localState = {};
  var _outputInfo = null;
  var _outputsInfo = {};
  var _storageData = {};
  var _storageOps = [];
  var _hostRequests = [];
  var _subscriptions = Object.create(null);
  var _includeSeconds = false;
  var _publishes = [];
  var _actions = [];
  var _logs = [];
  var _handlers = Object.create(null);
  var _callbacks = Object.create(null);
  var _pendingPromises = Object.create(null);
  var _actionHandlers = Object.create(null);
  var _initCallbacks = [];
  var _beforeReloadCallbacks = [];
  var _unloadCallbacks = [];
  var _launcherSearch = null;
  var _launcherActivate = null;
  var _launcherItemCallbacks = Object.create(null);

  var _handlerSeq = 0;
  var _nodeSeq = 0;
  var _cbSeq = 0;
  var _handleSeq = 0;
  var _stateDirty = false;
  var _renderNeeded = false;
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
    if (_logs.length > 80) _logs.shift();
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

  function _normalizeAction(raw, extraParams) {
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
      if (!id) return undefined;
      var env = { id: id };
      if (_isPlainObject(extraParams)) env.params = _cloneJson(extraParams);
      return env;
    }
    if (_isPlainObject(raw)) {
      if (typeof raw.id === 'string' && raw.id.trim().length > 0) {
        var out = { id: raw.id.trim() };
        if (_isPlainObject(raw.params)) out.params = _cloneJson(raw.params);
        if (_isPlainObject(raw.target)) out.target = _cloneJson(raw.target);
        return out;
      }
      if (typeof raw.kind === 'string') {
        return _cloneJson(raw);
      }
    }
    return undefined;
  }

  function _registerCallback(fn) {
    if (typeof fn !== 'function') return '';
    _cbSeq += 1;
    var cid = 'cb_' + _cbSeq;
    _callbacks[cid] = fn;
    return cid;
  }

  function _nextHandle(prefix) {
    _handleSeq += 1;
    return prefix + '_' + _handleSeq;
  }

  function _makeHostPromise(req) {
    _handleSeq += 1;
    var pid = 'p_' + _handleSeq;
    req.promiseId = pid;
    return new Promise(function (resolve, reject) {
      _pendingPromises[pid] = { resolve: resolve, reject: reject };
      _hostRequests.push(req);
    });
  }

  function _resolveRelativeModule(fromFile, specifier) {
    if (typeof specifier !== 'string' || !specifier.trim()) {
      throw new Error('Invalid module specifier');
    }
    var raw = specifier.trim().replace(/\\/g, '/');
    if (raw.indexOf('\0') !== -1) {
      throw new Error('Invalid NUL byte in module specifier');
    }
    if (raw.indexOf('./') !== 0 && raw.indexOf('../') !== 0) {
      throw new Error('Only relative require("./...") is permitted, got "' + specifier + '"');
    }
    var baseParts = fromFile ? fromFile.split('/').filter(Boolean) : [];
    if (baseParts.length > 0) baseParts.pop();
    var combined = baseParts.concat(raw.split('/'));
    var out = [];
    for (var i = 0; i < combined.length; i++) {
      var seg = combined[i];
      if (!seg || seg === '.') continue;
      if (seg === '..') {
        if (out.length === 0) {
          throw new Error('Module path "' + specifier + '" escapes script pack root');
        }
        out.pop();
        continue;
      }
      out.push(seg);
    }
    var candidate = out.join('/');
    if (!candidate) {
      throw new Error('Module path "' + specifier + '" resolves to pack root');
    }
    var tries = [candidate, candidate + '.js', candidate + '.json', candidate + '/index.js'];
    for (var t = 0; t < tries.length; t++) {
      if (Object.prototype.hasOwnProperty.call(_moduleFiles, tries[t])) {
        return tries[t];
      }
    }
    throw new Error('Module not found inside pack: "' + specifier + '" (from ' + fromFile + ')');
  }

  function _loadModule(relPath) {
    if (Object.prototype.hasOwnProperty.call(_moduleCache, relPath)) {
      return _moduleCache[relPath].exports;
    }
    var code = _moduleFiles[relPath];
    if (typeof code !== 'string') {
      throw new Error('Module "' + relPath + '" is missing from bundle');
    }
    var moduleObj = { exports: {}, id: relPath, filename: relPath };
    _moduleCache[relPath] = moduleObj;
    if (relPath.slice(-5).toLowerCase() === '.json') {
      moduleObj.exports = JSON.parse(code);
      return moduleObj.exports;
    }
    var slash = relPath.lastIndexOf('/');
    var dirName = slash > 0 ? relPath.slice(0, slash) : '.';
    var localRequire = function (specifier) {
      return _loadModule(_resolveRelativeModule(relPath, specifier));
    };
    try {
      var fn = new Function(
        'exports',
        'require',
        'module',
        '__filename',
        '__dirname',
        code + '\n//# sourceURL=' + relPath
      );
      fn.call(moduleObj.exports, moduleObj.exports, localRequire, moduleObj, relPath, dirName);
    } catch (err) {
      delete _moduleCache[relPath];
      throw err;
    }
    return moduleObj.exports;
  }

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
        if (/^script\.[a-z0-9_-]{1,64}(?:\.[a-zA-Z0-9_.-]+)?$/.test(t)) {
          _subscriptions[t] = true;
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
      _renderNeeded = true;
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
    dispatch: function (raw, params, target) {
      var env = _normalizeAction(raw, params);
      if (!env || typeof env.id !== 'string' || !env.id) {
        return Promise.resolve({ ok: false, error: 'Invalid action envelope' });
      }
      if (_isPlainObject(target) && !env.target) env.target = _cloneJson(target);
      _handleSeq += 1;
      var pid = 'act_' + _handleSeq;
      env.actionPromiseId = pid;
      return new Promise(function (resolve) {
        _pendingPromises[pid] = {
          resolve: resolve,
          reject: function (err) {
            resolve({ ok: false, error: String(err && err.message ? err.message : err) });
          }
        };
        _actions.push(env);
      });
    },
    register: function (verbOrId, fn) {
      if (typeof verbOrId !== 'string' || typeof fn !== 'function') return '';
      var clean = verbOrId.trim();
      if (!clean) return '';
      var fullId = clean.indexOf('.') === -1 ? ('script.' + _packId + '.' + clean) : clean;
      if (fullId.indexOf('script.' + _packId + '.') !== 0) {
        throw new Error('Action id must belong to script.' + _packId + '.*');
      }
      _actionHandlers[fullId] = fn;
      return fullId;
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
    defineLayout: function (blueprint) {
      if (!_isPlainObject(blueprint)) {
        _settingsBlueprint = null;
        return;
      }
      _settingsBlueprint = _cloneJson(blueprint);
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
      _renderNeeded = true;
    },
    all: function () {
      return _cloneJson(_localState);
    }
  };

  var storage = {
    get: function (key, fallback) {
      if (typeof key !== 'string' || !key) return fallback;
      if (Object.prototype.hasOwnProperty.call(_storageData, key)) {
        return _cloneJson(_storageData[key]);
      }
      return fallback;
    },
    set: function (key, value) {
      if (typeof key !== 'string' || !key) return false;
      var cloned = _cloneJson(value);
      _storageData[key] = cloned;
      _storageOps.push({ op: 'set', key: key, value: cloned });
      _stateDirty = true;
      _renderNeeded = true;
      return true;
    },
    delete: function (key) {
      if (typeof key !== 'string' || !key) return false;
      delete _storageData[key];
      _storageOps.push({ op: 'delete', key: key });
      _stateDirty = true;
      _renderNeeded = true;
      return true;
    },
    keys: function () {
      return Object.keys(_storageData);
    }
  };

  function _packMetaPayload() {
    return {
      id: _packId,
      name: _packName,
      mode: _packMode,
      dir: _packDir,
      fallbackManifestId: _fallbackManifestId,
      assetUrl: function (relPath) {
        var clean = String(relPath || '').replace(/^\/+/, '');
        return 'pack://' + _packId + '/' + clean;
      }
    };
  }

  global.__denialSdkInternal = {
    isPlainObject: _isPlainObject,
    cloneJson: _cloneJson,
    nextNodeId: _nextNodeId,
    normalizeAction: _normalizeAction,
    nextHandle: _nextHandle,
    registerCallback: _registerCallback,
    pushHostRequest: function (req) { _hostRequests.push(req); },
    makeHostPromise: _makeHostPromise,
    setLauncherHandlers: function (searchFnOrObj, activateFn) {
      if (typeof searchFnOrObj === 'function') {
        _launcherSearch = searchFnOrObj;
        _launcherActivate = typeof activateFn === 'function' ? activateFn : null;
      } else if (_isPlainObject(searchFnOrObj)) {
        _launcherSearch = typeof searchFnOrObj.search === 'function' ? searchFnOrObj.search : null;
        _launcherActivate = typeof searchFnOrObj.onActivate === 'function' ? searchFnOrObj.onActivate : null;
      }
    },
    getMeta: function () { return _packMetaPayload(); },
    getSettingsSchema: function () { return _settingsSchema; },
    getSettingsBlueprint: function () { return _settingsBlueprint; }
  };

  var moduleObj = { exports: {} };
  global.module = moduleObj;
  global.exports = moduleObj.exports;
  global.require = function (specifier) {
    return _loadModule(_resolveRelativeModule(_entryFile, specifier));
  };
  global.bus = bus;
  global.actions = actions;
  global.settings = settings;
  global.state = state;
  global.storage = storage;
  global.console = globalConsole;
  global.onInit = function (cb) { if (typeof cb === 'function') _initCallbacks.push(cb); };
  global.onBeforeReload = function (cb) { if (typeof cb === 'function') _beforeReloadCallbacks.push(cb); };
  global.onUnload = function (cb) { if (typeof cb === 'function') _unloadCallbacks.push(cb); };

  function _collectOutbox() {
    var pubs = _publishes;
    var acts = _actions;
    var logs = _logs;
    var stops = _storageOps;
    var reqs = _hostRequests;
    _publishes = [];
    _actions = [];
    _logs = [];
    _storageOps = [];
    _hostRequests = [];
    var needed = _renderNeeded;
    _renderNeeded = false;
    return {
      subscriptions: Object.keys(_subscriptions),
      includeSeconds: _includeSeconds,
      settingsSchema: _cloneJson(_settingsSchema),
      settingsBlueprint: _settingsBlueprint ? _cloneJson(_settingsBlueprint) : null,
      publishes: pubs,
      actions: acts,
      storageOps: stops,
      hostRequests: reqs,
      registeredActions: Object.keys(_actionHandlers),
      hasLauncher: typeof _launcherSearch === 'function',
      state: _cloneJson(_localState),
      renderNeeded: needed,
      logs: logs
    };
  }

  function _ctxPayload() {
    return {
      bus: bus,
      actions: actions,
      settings: settings,
      state: state,
      storage: storage,
      timers: global.timers,
      proc: global.proc,
      http: global.http,
      fs: global.fs,
      dbus: global.dbus,
      launcher: global.launcher,
      ui: global.ui,
      pack: _packMetaPayload(),
      busData: _busSnapshot,
      settingsData: _settingsValues,
      output: _outputInfo,
      outputs: _outputsInfo
    };
  }

  global.__denial_init_meta = function (meta) {
    if (_isPlainObject(meta)) {
      _packId = String(meta.id || 'script');
      _packName = String(meta.name || _packId);
      _packMode = String(meta.mode || 'widget');
      _packDir = String(meta.dir || '');
      _fallbackManifestId = String(meta.fallbackManifestId || 'mac');
      if (typeof meta.entryFile === 'string' && meta.entryFile.trim()) {
        _entryFile = meta.entryFile.trim();
      }
      if (_isPlainObject(meta.files)) _moduleFiles = meta.files;
      if (_isPlainObject(meta.settings)) _settingsValues = meta.settings;
      if (_isPlainObject(meta.storage)) _storageData = _cloneJson(meta.storage);
      if (_isPlainObject(meta.restoredState)) _localState = _cloneJson(meta.restoredState);
      _moduleCache = Object.create(null);
    }
  };

  global.__denial_run_bundle = function () {
    var exp;
    if (Object.prototype.hasOwnProperty.call(_moduleFiles, _entryFile)) {
      exp = _loadModule(_entryFile);
      global.module.exports = exp;
    } else {
      exp = global.module && global.module.exports;
    }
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
    if (_isPlainObject(exp)) {
      if (_isPlainObject(exp.actions)) {
        var akeys = Object.keys(exp.actions);
        for (var i = 0; i < akeys.length; i++) {
          actions.register(akeys[i], exp.actions[akeys[i]]);
        }
      }
      if (exp.launcher !== undefined) launcher.register(exp.launcher);
      if (typeof exp.onInit === 'function') _initCallbacks.push(exp.onInit);
      if (typeof exp.onBeforeReload === 'function') _beforeReloadCallbacks.push(exp.onBeforeReload);
      if (typeof exp.onUnload === 'function') _unloadCallbacks.push(exp.onUnload);
    }
    for (var ic = 0; ic < _initCallbacks.length; ic++) {
      _initCallbacks[ic](_ctxPayload());
    }
    var res = _collectOutbox();
    res.hasRender = typeof _renderFn === 'function';
    return res;
  };

  global.__denial_finish_load = global.__denial_run_bundle;

  global.__denial_before_reload = function () {
    for (var i = 0; i < _beforeReloadCallbacks.length; i++) {
      try { _beforeReloadCallbacks[i](_ctxPayload()); } catch (_) {}
    }
    return { state: _cloneJson(_localState) };
  };

  global.__denial_unload = function () {
    for (var i = 0; i < _unloadCallbacks.length; i++) {
      try { _unloadCallbacks[i](_ctxPayload()); } catch (_) {}
    }
    return { ok: true };
  };

  global.__denial_render = function (payload) {
    if (_isPlainObject(payload)) {
      if (_isPlainObject(payload.bus)) _busSnapshot = payload.bus;
      if (_isPlainObject(payload.settings)) _settingsValues = payload.settings;
      _outputInfo = _isPlainObject(payload.output) ? payload.output : null;
      _outputsInfo = _isPlainObject(payload.outputs) ? payload.outputs : {};
    }
    _handlers = Object.create(null);
    _handlerSeq = 0;
    _nodeSeq = 0;
    _stateDirty = false;
    var output = null;
    if (typeof _renderFn === 'function') {
      output = _renderFn(_ctxPayload());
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
    out.stateChanged = _stateDirty || out.renderNeeded;
    return out;
  };

  global.__denial_host_event = function (payload) {
    _stateDirty = false;
    var ev = _isPlainObject(payload) ? payload : {};
    var kind = String(ev.kind || '');
    if (kind === 'promise') {
      var pid = String(ev.promiseId || '');
      var entry = pid ? _pendingPromises[pid] : null;
      if (entry) {
        delete _pendingPromises[pid];
        if (ev.ok) {
          entry.resolve(ev.value);
        } else {
          entry.reject(new Error(String(ev.error || 'Host operation failed')));
        }
      }
    } else if (kind === 'callback') {
      var cid = String(ev.callbackId || '');
      var cb = cid ? _callbacks[cid] : null;
      if (ev.releaseCallback === true && cid) delete _callbacks[cid];
      if (typeof cb === 'function') {
        cb.apply(null, Array.isArray(ev.args) ? ev.args : []);
      }
    }
    var out = _collectOutbox();
    out.handled = true;
    out.stateChanged = _stateDirty || out.renderNeeded;
    return out;
  };

  global.__denial_invoke_action = function (payload) {
    _stateDirty = false;
    var aid = payload && payload.actionId ? String(payload.actionId) : '';
    var fn = aid ? _actionHandlers[aid] : null;
    if (typeof fn !== 'function') {
      var miss = _collectOutbox();
      miss.handled = false;
      miss.stateChanged = false;
      return miss;
    }
    fn(payload && payload.params ? payload.params : {});
    var out = _collectOutbox();
    out.handled = true;
    out.stateChanged = _stateDirty || out.renderNeeded;
    return out;
  };

  global.__denial_search_launcher = function (payload) {
    _stateDirty = false;
    _launcherItemCallbacks = Object.create(null);
    var query = payload && typeof payload.query === 'string' ? payload.query : '';
    var items = [];
    if (typeof _launcherSearch === 'function') {
      var raw = _launcherSearch(query, _ctxPayload());
      if (Array.isArray(raw)) {
        for (var i = 0; i < raw.length; i++) {
          var item = raw[i];
          if (!_isPlainObject(item)) continue;
          var copy = _cloneJson(item);
          if (typeof item.onActivate === 'function' && copy.id) {
            _launcherItemCallbacks[String(copy.id)] = item.onActivate;
          }
          items.push(copy);
        }
      }
    }
    var out = _collectOutbox();
    out.output = items;
    out.handled = typeof _launcherSearch === 'function';
    out.stateChanged = _stateDirty || out.renderNeeded;
    return out;
  };

  global.__denial_activate_launcher = function (payload) {
    _stateDirty = false;
    var itemId = payload && payload.itemId ? String(payload.itemId) : '';
    var cb = itemId ? _launcherItemCallbacks[itemId] : null;
    var handled = false;
    if (typeof cb === 'function') {
      cb(payload && payload.params ? payload.params : {});
      handled = true;
    } else if (typeof _launcherActivate === 'function') {
      _launcherActivate(payload || {});
      handled = true;
    }
    var out = _collectOutbox();
    out.handled = handled;
    out.stateChanged = _stateDirty || out.renderNeeded;
    return out;
  };
})(globalThis);
''';
