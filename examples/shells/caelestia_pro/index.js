/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var frameMod = require('./frame.js');
var railMod = require('./rail.js');
var drawerMod = require('./drawer.js');

settings.define([
  {
    key: 'frameThickness',
    kind: 'intRange',
    label: 'Screen Frame Thickness',
    description: 'Continuous 4-edge screen bezel width in logical pixels',
    defaultValue: 8,
    min: 4,
    max: 18,
    step: 1,
    unit: 'px'
  },
  {
    key: 'innerRadius',
    kind: 'intRange',
    label: 'Inner Corner Radius',
    description: 'Concave inner corner radius of the 4-edge screen frame',
    defaultValue: 20,
    min: 8,
    max: 32,
    step: 2,
    unit: 'px'
  },
  {
    key: 'customFrameHex',
    kind: 'text',
    label: 'Custom Frame Color (optional)',
    description: 'Leave blank to derive deep surface tone automatically from Wallpaper HCT',
    defaultValue: '',
    placeholder: '#101817'
  },
  {
    key: 'showDock',
    kind: 'toggle',
    label: 'Auto-Hide Bottom Dock',
    description: 'Mount smart auto-hide dock along the bottom edge',
    defaultValue: false
  }
]);

bus.subscribe([
  'time',
  'workspaces',
  'battery',
  'media',
  'lyrics',
  'calendar',
  'palette'
]);

module.exports = function (ctx) {
  var opts = {
    frameThickness: Number(settings.get('frameThickness', 8) || 8),
    innerRadius: Number(settings.get('innerRadius', 20) || 20),
    customFrameHex: String(settings.get('customFrameHex', '') || '')
  };
  var showDock = settings.get('showDock', false) === true;

  var notifSurface = ui.surface({
    id: 'caelestia_pro.notifications',
    slot: 'notificationPanel',
    role: 'drawer',
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: {
      mode: 'anchor',
      anchor: 'rightFullHeight',
      width: 392,
      insets: { top: 8, right: 8, bottom: 8, left: 16 }
    },
    lifecycle: {
      dismissOnOutsideTap: true
    },
    chrome: {
      material: 'solid',
      cornerRadius: 20,
      padding: 16,
      edgeAttachment: 'rightEdge',
      motion: 'edgeSlide'
    },
    config: {
      exclusiveGroup: 'primary'
    },
    root: ui.column(
      [
        ui.atom('nc.header'),
        ui.atom('nc.notifications_stack'),
        ui.atom('nc.footer')
      ],
      { gap: 10, align: 'stretch' }
    )
  });

  var osdSurface = ui.surface({
    id: 'caelestia_pro.osd',
    slot: 'primaryOsd',
    role: 'osd',
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: {
      mode: 'anchor',
      anchor: 'topTrailing',
      width: 240,
      maxHeight: 80,
      insets: { top: 14, right: 16, bottom: 12, left: 12 }
    },
    lifecycle: {
      clickThrough: false,
      dismissOnOutsideTap: false,
      hideOnFullscreen: false
    },
    chrome: {
      material: 'solid',
      cornerRadius: 18,
      padding: 6,
      motion: 'springPop'
    },
    root: ui.atom('osd.watcher')
  });

  var surfaces = [
    railMod.buildLeftRailSurface(ctx),
    drawerMod.buildDrawerSurface(ctx),
    notifSurface,
    osdSurface
  ];

  if (showDock) {
    surfaces.push(
      ui.surface({
        id: 'caelestia_pro.dock',
        slot: 'primaryDock',
        role: 'dock',
        enabled: true,
        layer: 'aboveWindows',
        outputs: { scope: 'all' },
        placement: {
          mode: 'edge',
          edge: 'bottom',
          order: 0,
          thickness: 62,
          lengthMode: 'content'
        },
        lifecycle: {
          reserveWorkArea: false,
          autoHide: 'smart',
          hideOnFullscreen: true,
          showInOverview: true,
          showOnDesktop: true
        },
        chrome: {
          material: 'solid',
          cornerRadius: 20,
          padding: 4,
          motion: 'springPop'
        },
        root: ui.atom('dock.surface')
      })
    );
  }

  return ui.manifest({
    name: 'Caelestia Pro',
    zhName: 'Caelestia Pro 侧轨桌面',
    look: 'caelestia',
    fallbackManifestId: 'mac',
    defaults: {
      paletteSource: 'wallpaperHct'
    },
    screenFrame: frameMod.buildScreenFrame(ctx, opts),
    screenCorners: frameMod.buildScreenCorners(ctx, opts),
    surfaces: surfaces
  });
};
