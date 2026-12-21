/// Declarative `ui.*` builder section of the Denial QuickJS-ng SDK prelude.
///
/// Kept in a dedicated file to respect the 800-line file ceiling while giving
/// scripts zero-boilerplate builders for `ShellManifest`, `ShellSurfaceSpec`,
/// `KitModNode`, `ui.canvas`, `ui.input`, `ui.scroll`, and interaction hooks.
library;

const String kDenialScriptUiPrelude = r'''
(function (global) {
  'use strict';

  var sdk = global.__denialSdkInternal;
  if (!sdk) return;

  var _isPlainObject = sdk.isPlainObject;
  var _cloneJson = sdk.cloneJson;
  var _nextNodeId = sdk.nextNodeId;
  var _normalizeAction = sdk.normalizeAction;
  var _getMeta = sdk.getMeta;
  var _getSettingsSchema = sdk.getSettingsSchema;
  var _getSettingsBlueprint = sdk.getSettingsBlueprint;

  function _normalizeContextMenu(raw) {
    if (!Array.isArray(raw)) return undefined;
    var items = [];
    for (var i = 0; i < raw.length; i++) {
      var item = raw[i];
      if (!_isPlainObject(item)) continue;
      if (item.divider === true || item.kind === 'divider') {
        items.push({ divider: true });
        continue;
      }
      var act = _normalizeAction(item.action !== undefined ? item.action : item.onTap);
      var out = {
        label: typeof item.label === 'string' ? item.label : String(item.text || '')
      };
      if (typeof item.zhLabel === 'string' && item.zhLabel.length > 0) {
        out.zhLabel = item.zhLabel;
      }
      if (typeof item.icon === 'string' && item.icon.length > 0) {
        out.icon = item.icon;
      }
      if (item.danger === true) out.danger = true;
      if (item.enabled === false) out.enabled = false;
      if (act !== undefined) out.action = act;
      if (out.label.length > 0 || out.action !== undefined) items.push(out);
    }
    return items.length > 0 ? items : undefined;
  }

  function _normalizeShortcuts(raw) {
    if (!Array.isArray(raw)) return undefined;
    var out = [];
    for (var i = 0; i < raw.length; i++) {
      var item = raw[i];
      if (!_isPlainObject(item)) continue;
      var keys = typeof item.keys === 'string'
        ? item.keys.trim()
        : (typeof item.key === 'string' ? item.key.trim() : '');
      var act = _normalizeAction(
        item.action !== undefined
          ? item.action
          : (item.onTrigger !== undefined ? item.onTrigger : item.handler)
      );
      if (!keys || act === undefined) continue;
      out.push({ keys: keys, action: act });
    }
    return out.length > 0 ? out : undefined;
  }

  function _normalizeNode(kind, props) {
    var p = _isPlainObject(props) ? props : {};
    var node = {
      id: _nextNodeId(kind, p.id),
      kind: kind
    };
    var strFields = [
      'keyExpr', 'text', 'zhText', 'icon', 'imageUrl', 'valueExpr',
      'seriesExpr', 'barStyle', 'orientation', 'fontWeight', 'fontFamily',
      'colorRole', 'bgRole', 'borderColorRole', 'glassProfile',
      'align', 'visibleWhen', 'atomId',
      'shape', 'placeholder', 'value', 'direction',
      'tooltip', 'selectedValue'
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
      'flex', 'columns', 'opacity', 'letterSpacing', 'maxLines', 'maxHeight',
      'translateX', 'translateY', 'scale', 'rotation'
    ];
    for (var j = 0; j < numFields.length; j++) {
      var nf = numFields[j];
      if (typeof p[nf] === 'number' && isFinite(p[nf])) node[nf] = p[nf];
    }

    var boolFields = [
      'tabularFigures', 'multiline', 'readOnly', 'autofocus',
      'obscureText', 'stickToBottom'
    ];
    for (var b = 0; b < boolFields.length; b++) {
      var bf = boolFields[b];
      if (typeof p[bf] === 'boolean') node[bf] = p[bf];
    }

    if (Array.isArray(p.seriesExprs)) node.seriesExprs = _cloneJson(p.seriesExprs);
    if (Array.isArray(p.seriesColors)) node.seriesColors = _cloneJson(p.seriesColors);
    if (Array.isArray(p.cornerRadii)) node.cornerRadii = _cloneJson(p.cornerRadii);
    if (Array.isArray(p.mimeTypes)) node.mimeTypes = _cloneJson(p.mimeTypes);
    if (Array.isArray(p.options)) node.options = _cloneJson(p.options);
    if (_isPlainObject(p.atomOptions)) node.atomOptions = _cloneJson(p.atomOptions);
    if (_isPlainObject(p.dragSource)) node.dragSource = _cloneJson(p.dragSource);
    if (_isPlainObject(p.animate)) node.animate = _cloneJson(p.animate);
    if (_isPlainObject(p.gradient)) node.gradient = _cloneJson(p.gradient);
    if (_isPlainObject(p.bevel)) node.bevel = _cloneJson(p.bevel);
    if (_isPlainObject(p.boxShadow)) node.boxShadow = _cloneJson(p.boxShadow);
    if (_isPlainObject(p.nineSlice)) node.nineSlice = _cloneJson(p.nineSlice);
    if (_isPlainObject(p.stateStyles)) node.stateStyles = _cloneJson(p.stateStyles);
    if (_isPlainObject(p.textShadow)) node.textShadow = _cloneJson(p.textShadow);
    if (Array.isArray(p.commands)) node.commands = _cloneJson(p.commands);

    var actionFields = [
      'onTap', 'onSecondaryTap', 'onMiddleTap', 'onDoubleTap',
      'onLongPress', 'onChanged', 'onScrollUp', 'onScrollDown',
      'onSubmit', 'onHoverEnter', 'onHoverExit',
      'onDrop', 'onPointerDown', 'onPointerMove', 'onPointerUp', 'onHover'
    ];
    for (var k = 0; k < actionFields.length; k++) {
      var af = actionFields[k];
      if (p[af] !== undefined) {
        var act = _normalizeAction(p[af]);
        if (act !== undefined) node[af] = act;
      }
    }
    if (p.onSwipeLeft !== undefined) {
      var swL = _normalizeAction(p.onSwipeLeft);
      if (swL !== undefined) {
        node.atomOptions = node.atomOptions || {};
        node.atomOptions.onSwipeLeft = swL;
      }
    }
    if (p.onSwipeRight !== undefined) {
      var swR = _normalizeAction(p.onSwipeRight);
      if (swR !== undefined) {
        node.atomOptions = node.atomOptions || {};
        node.atomOptions.onSwipeRight = swR;
      }
    }

    if (p.contextMenu !== undefined) {
      var menu = _normalizeContextMenu(p.contextMenu);
      if (menu !== undefined) node.contextMenu = menu;
    }
    if (p.shortcuts !== undefined) {
      var cuts = _normalizeShortcuts(p.shortcuts);
      if (cuts !== undefined) node.shortcuts = cuts;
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
    scroll: function (a, b) { return _container('scroll', a, b); },
    dropZone: function (a, b) { return _container('dropZone', a, b); },
    list: function (a, b) { return _container('list', a, b); },
    tabs: function (a, b) { return _container('tabs', a, b); },
    expandable: function (a, b) { return _container('expandable', a, b); },
    tileGrid: function (a, b) { return _container('tileGrid', a, b); },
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
    input: function (props) { return _normalizeNode('input', props || {}); },
    markdown: function (textOrProps, extra) {
      if (typeof textOrProps === 'string') {
        var props = _isPlainObject(extra) ? Object.assign({}, extra) : {};
        props.text = textOrProps;
        return _normalizeNode('markdown', props);
      }
      return _normalizeNode('markdown', textOrProps || {});
    },
    select: function (props) { return _normalizeNode('select', props || {}); },
    canvas: function (props) { return _normalizeNode('canvas', props || {}); },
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
      if (typeof p.concaveRadius === 'number' && chrome.concaveRadius === undefined) chrome.concaveRadius = p.concaveRadius;
      if (typeof p.scrimOpacity === 'number' && chrome.scrimOpacity === undefined) chrome.scrimOpacity = p.scrimOpacity;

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
      if (typeof p.autoHide === 'boolean' && lifecycle.autoHide === undefined) {
        lifecycle.autoHide = p.autoHide;
      }
      if (typeof p.hideOnFullscreen === 'boolean' && lifecycle.hideOnFullscreen === undefined) {
        lifecycle.hideOnFullscreen = p.hideOnFullscreen;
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
      if (_isPlainObject(p.perOutputOverrides)) out.perOutputOverrides = _cloneJson(p.perOutputOverrides);
      if (_isPlainObject(p.states)) out.states = _cloneJson(p.states);
      if (_isPlainObject(p.config)) out.config = _cloneJson(p.config);
      if (_isPlainObject(p.subpages)) out.subpages = _cloneJson(p.subpages);
      return out;
    },
    manifest: function (raw) {
      var p = _isPlainObject(raw) ? _cloneJson(raw) : {};
      var meta = _getMeta();
      var schema = _getSettingsSchema();
      p.schemaVersion = 1;
      p.id = p.id || meta.id;
      p.name = p.name || meta.name;
      p.fallbackManifestId = p.fallbackManifestId || meta.fallbackManifestId;
      if (Array.isArray(schema) && schema.length > 0 && !Array.isArray(p.settingsSchema)) {
        p.settingsSchema = _cloneJson(schema);
      }
      var bp = typeof _getSettingsBlueprint === 'function' ? _getSettingsBlueprint() : null;
      if (_isPlainObject(bp) && !_isPlainObject(p.settingsBlueprint)) {
        p.settingsBlueprint = _cloneJson(bp);
      }
      return p;
    }
  };

  global.ui = ui;
})(globalThis);
''';
