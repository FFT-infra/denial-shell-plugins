/// Host IO & platform JS bindings (`timers`, `proc`, `http`, `fs`, `dbus`,
/// `launcher`) injected into QuickJS-ng alongside `kDenialScriptSdkPrelude`.
library;

const String kDenialScriptHostPrelude = r'''
(function (global) {
  'use strict';

  var sdk = global.__denialSdkInternal;
  if (!sdk) return;

  var _isPlainObject = sdk.isPlainObject;
  var _cloneJson = sdk.cloneJson;
  var _nextHandle = sdk.nextHandle;
  var _registerCallback = sdk.registerCallback;
  var _pushHostRequest = sdk.pushHostRequest;
  var _makeHostPromise = sdk.makeHostPromise;

  var timers = {
    setInterval: function (ms, cb) {
      if (typeof cb !== 'function') throw new Error('timers.setInterval requires callback');
      var tid = _nextHandle('tmr');
      var cid = _registerCallback(cb);
      _pushHostRequest({
        op: 'timer.setInterval',
        id: tid,
        delayMs: Number(ms) || 100,
        callbackId: cid
      });
      return tid;
    },
    setTimeout: function (ms, cb) {
      if (typeof cb !== 'function') throw new Error('timers.setTimeout requires callback');
      var tid = _nextHandle('tmr');
      var cid = _registerCallback(cb);
      _pushHostRequest({
        op: 'timer.setTimeout',
        id: tid,
        delayMs: Number(ms) || 100,
        callbackId: cid
      });
      return tid;
    },
    clear: function (id) {
      if (typeof id !== 'string' || !id) return;
      _pushHostRequest({ op: 'timer.clear', id: id });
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
      _pushHostRequest({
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
          _pushHostRequest({ op: 'proc.kill', id: pid });
        }
      };
    },
    kill: function (idOrHandle) {
      var pid = _isPlainObject(idOrHandle)
        ? String(idOrHandle.id || '')
        : String(idOrHandle || '');
      if (!pid) return;
      _pushHostRequest({ op: 'proc.kill', id: pid });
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
    },
    stream: function (url, opts) {
      var o = _isPlainObject(opts) ? opts : {};
      var sid = _nextHandle('sse');
      _pushHostRequest({
        op: 'http.stream',
        id: sid,
        url: String(url || ''),
        method: typeof o.method === 'string' ? o.method : 'GET',
        headers: _isPlainObject(o.headers) ? _cloneJson(o.headers) : undefined,
        body: typeof o.body === 'string' ? o.body : undefined,
        onEventCallbackId: _registerCallback(o.onEvent || o.onMessage),
        onErrorCallbackId: _registerCallback(o.onError),
        onCloseCallbackId: _registerCallback(o.onClose)
      });
      return {
        id: sid,
        close: function () {
          _pushHostRequest({ op: 'http.unstream', id: sid });
        }
      };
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
    exists: function (path) {
      return _makeHostPromise({ op: 'fs.exists', path: String(path || '') });
    },
    stat: function (path) {
      return _makeHostPromise({ op: 'fs.stat', path: String(path || '') });
    },
    listDir: function (path) {
      return _makeHostPromise({ op: 'fs.listDir', path: String(path || '') });
    },
    mkdir: function (path) {
      return _makeHostPromise({ op: 'fs.mkdir', path: String(path || '') });
    },
    remove: function (path) {
      return _makeHostPromise({ op: 'fs.remove', path: String(path || '') });
    },
    watch: function (path, cb) {
      if (typeof cb !== 'function') throw new Error('fs.watch requires callback');
      var wid = _nextHandle('fsw');
      _pushHostRequest({
        op: 'fs.watch',
        id: wid,
        path: String(path || ''),
        callbackId: _registerCallback(cb)
      });
      return {
        id: wid,
        close: function () {
          _pushHostRequest({ op: 'fs.unwatch', id: wid });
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
      _pushHostRequest({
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
          _pushHostRequest({ op: 'dbus.unwatch', id: wid });
        }
      };
    }
  };

  var launcher = {
    register: function (searchFnOrObj, activateFn) {
      sdk.setLauncherHandlers(searchFnOrObj, activateFn);
    }
  };

  global.timers = timers;
  global.proc = proc;
  global.http = http;
  global.fs = fs;
  global.dbus = dbus;
  global.launcher = launcher;
})(globalThis);
''';
