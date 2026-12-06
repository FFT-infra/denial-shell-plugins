/// Core runtime JS SDK prelude injected into each QuickJS-ng script context:
/// CommonJS `require('./...')`, persistent `storage`, `timers`, `proc`, `http`,
/// `fs`, `dbus`, `bus`, `actions`, `launcher`, `settings`, and `state`.
library;

export 'script_sdk_ui_prelude.dart' show kDenialScriptUiPrelude;

const String kDenialScriptSdkPrelude = r'''
(function (global) {
  'use strict';

  var _packId = 'script';
  var _packName = 'Script';
  var _packMode = 'widget';
  var _fallbackManifestId = 'mac';
  var _entryFile = 'index.js';
  var _moduleFiles = Object.create(null);
  var _moduleCache = Object.create(null);

  var _busSnapshot = {};
  var _settingsValues = {};
  var _settingsSchema = [];
  var _localState = {};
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
    dispatch: function (raw) {
      var env = _normalizeAction(raw);
      if (!env || typeof env.id !== 'string' || !env.id) return false;
      _actions.push(env);
      return true;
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

  var timers = {
    setInterval: function (ms, cb) {
      if (typeof cb !== 'function') throw new Error('timers.setInterval requires callback');
      var tid = _nextHandle('tmr');
      var cid = _registerCallback(cb);
      _hostRequests.push({ op: 'timer.setInterval', id: tid, delayMs: Number(ms) || 100, callbackId: cid });
      return tid;
    },
    setTimeout: function (ms, cb) {
      if (typeof cb !== 'function') throw new Error('timers.setTimeout requires callback');
      var tid = _nextHandle('tmr');
      var cid = _registerCallback(cb);
      _hostRequests.push({ op: 'timer.setTimeout', id: tid, delayMs: Number(ms) || 100, callbackId: cid });
      return tid;
    },
    clear: function (id) {
      if (typeof id !== 'string' || !id) return;
      _hostRequests.push({ op: 'timer.clear', id: id });
    }
  };

  var proc = {
    exec: function (cmd, args, opts) {
      var o = _isPlainObject(opts) ? opts : {};
      return _makeHostPromise({
        op: 'proc.exec',
        command: String(cmd || ''),
        args: Array.isArray(args) ? args.map(String) : [],
        timeoutMs: typeof o.timeoutMs === 'number' ? o.timeoutMs : 5000,
        stdin: typeof o.stdin === 'string' ? o.stdin : undefined
      });
    },
    spawn: function (cmd, args, opts) {
      var o = _isPlainObject(opts) ? opts : {};
      var pid = _nextHandle('proc');
      _hostRequests.push({
        op: 'proc.spawn',
        id: pid,
        command: String(cmd || ''),
        args: Array.isArray(args) ? args.map(String) : [],
        onLineCallbackId: _registerCallback(o.onLine),
        onStderrCallbackId: _registerCallback(o.onStderr),
        onExitCallbackId: _registerCallback(o.onExit)
      });
      return {
        id: pid,
        kill: function () {
          _hostRequests.push({ op: 'proc.kill', id: pid });
        }
      };
    },
    kill: function (idOrHandle) {
      var pid = _isPlainObject(idOrHandle) ? String(idOrHandle.id || '') : String(idOrHandle || '');
      if (!pid) return;
      _hostRequests.push({ op: 'proc.kill', id: pid });
    }
  };

  var http = {
    fetch: function (url, opts) {
      var o = _isPlainObject(opts) ? opts : {};
      return _makeHostPromise({
        op: 'http.fetch',
        url: String(url || ''),
        method: typeof o.method === 'string' ? o.method : 'GET',
        headers: _isPlainObject(o.headers) ? _cloneJson(o.headers) : undefined,
        body: typeof o.body === 'string' ? o.body : undefined,
        timeoutMs: typeof o.timeoutMs === 'number' ? o.timeoutMs : 5000
      });
    }
  };

  var fs = {
    readText: function (path) {
      return _makeHostPromise({ op: 'fs.readText', path: String(path || '') });
    },
    writeText: function (path, text) {
      return _makeHostPromise({
        op: 'fs.writeText',
        path: String(path || ''),
        text: String(text || '')
      });
    },
    watch: function (path, cb) {
      if (typeof cb !== 'function') throw new Error('fs.watch requires callback');
      var wid = _nextHandle('fsw');
      _hostRequests.push({
        op: 'fs.watch',
        id: wid,
        path: String(path || ''),
        callbackId: _registerCallback(cb)
      });
      return {
        id: wid,
        close: function () {
          _hostRequests.push({ op: 'fs.unwatch', id: wid });
        }
      };
    }
  };

  var dbus = {
    call: function (opts) {
      var o = _isPlainObject(opts) ? opts : {};
      return _makeHostPromise({
        op: 'dbus.call',
        bus: typeof o.bus === 'string' ? o.bus : 'session',
        destination: String(o.destination || o.dest || ''),
        path: String(o.path || ''),
        interface: String(o.interface || o.iface || ''),
        method: String(o.method || ''),
        signature: typeof o.signature === 'string' ? o.signature : '',
        args: Array.isArray(o.args) ? o.args.map(String) : [],
        timeoutMs: typeof o.timeoutMs === 'number' ? o.timeoutMs : 4000
      });
    },
    watchSignal: function (opts, cb) {
      var o = _isPlainObject(opts) ? opts : {};
      var fn = typeof cb === 'function' ? cb : o.onSignal;
      if (typeof fn !== 'function') throw new Error('dbus.watchSignal requires callback');
      var wid = _nextHandle('dbw');
      _hostRequests.push({
        op: 'dbus.watchSignal',
        id: wid,
        bus: typeof o.bus === 'string' ? o.bus : 'session',
        sender: typeof o.sender === 'string' ? o.sender : '',
        path: typeof o.path === 'string' ? o.path : '',
        interface: typeof o.interface === 'string' ? o.interface : '',
        member: typeof o.member === 'string' ? o.member : '',
        callbackId: _registerCallback(fn)
      });
      return {
        id: wid,
        close: function () {
          _hostRequests.push({ op: 'dbus.unwatch', id: wid });
        }
      };
    }
  };

  var launcher = {
    register: function (searchFnOrObj, activateFn) {
      if (typeof searchFnOrObj === 'function') {
        _launcherSearch = searchFnOrObj;
        _launcherActivate = typeof activateFn === 'function' ? activateFn : null;
      } else if (_isPlainObject(searchFnOrObj)) {
        _launcherSearch = typeof searchFnOrObj.search === 'function' ? searchFnOrObj.search : null;
        _launcherActivate = typeof searchFnOrObj.onActivate === 'function' ? searchFnOrObj.onActivate : null;
      }
    }
  };

  global.__denialSdkInternal = {
    isPlainObject: _isPlainObject,
    cloneJson: _cloneJson,
    nextNodeId: _nextNodeId,
    normalizeAction: _normalizeAction,
    getMeta: function () {
      return {
        id: _packId,
        name: _packName,
        mode: _packMode,
        fallbackManifestId: _fallbackManifestId
      };
    },
    getSettingsSchema: function () {
      return _settingsSchema;
    }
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
  global.timers = timers;
  global.proc = proc;
  global.http = http;
  global.fs = fs;
  global.dbus = dbus;
  global.launcher = launcher;
  global.console = globalConsole;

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

  global.__denial_init_meta = function (meta) {
    if (_isPlainObject(meta)) {
      _packId = String(meta.id || 'script');
      _packName = String(meta.name || _packId);
      _packMode = String(meta.mode || 'widget');
      _fallbackManifestId = String(meta.fallbackManifestId || 'mac');
      if (typeof meta.entryFile === 'string' && meta.entryFile.trim()) {
        _entryFile = meta.entryFile.trim();
      }
      if (_isPlainObject(meta.files)) _moduleFiles = meta.files;
      if (_isPlainObject(meta.settings)) _settingsValues = meta.settings;
      if (_isPlainObject(meta.storage)) _storageData = _cloneJson(meta.storage);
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
    if (_isPlainObject(exp) && _isPlainObject(exp.actions)) {
      var akeys = Object.keys(exp.actions);
      for (var i = 0; i < akeys.length; i++) {
        actions.register(akeys[i], exp.actions[akeys[i]]);
      }
    }
    if (_isPlainObject(exp) && _isPlainObject(exp.launcher)) {
      launcher.register(exp.launcher);
    }
    var res = _collectOutbox();
    res.hasRender = typeof _renderFn === 'function';
    return res;
  };

  global.__denial_finish_load = global.__denial_run_bundle;

  function _ctxPayload() {
    return {
      bus: bus,
      actions: actions,
      settings: settings,
      state: state,
      storage: storage,
      timers: timers,
      proc: proc,
      http: http,
      fs: fs,
      dbus: dbus,
      launcher: launcher,
      ui: global.ui,
      pack: { id: _packId, name: _packName, mode: _packMode },
      busData: _busSnapshot,
      settingsData: _settingsValues
    };
  }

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
