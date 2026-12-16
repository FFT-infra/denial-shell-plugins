/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var barMod = require('./bar.js');
var dashMod = require('./dashboard.js');
var notifMod = require('./notifications.js');

settings.define([
  {
    key: 'floatingBar',
    kind: 'toggle',
    label: 'Floating Top Bar',
    description: 'Use a floating rounded top bar instead of a full-bleed flush bar',
    defaultValue: true
  },
  {
    key: 'showVitalsPill',
    kind: 'toggle',
    label: 'Show Vitals Pill in Bar',
    description: 'Display live CPU, RAM, and temperature telemetry in the top bar',
    defaultValue: true
  },
  {
    key: 'accentTint',
    kind: 'color',
    label: 'Accent Tint Override',
    defaultValue: '#A78BFA'
  },
  {
    key: 'showScreenCorners',
    kind: 'toggle',
    label: 'Rounded Screen Corners',
    description: 'Add subtle dark rounded screen bezels at all four display corners',
    defaultValue: true
  }
]);

bus.subscribe([
  'time',
  'weather',
  'telemetry',
  'media',
  'vpn',
  'display',
  'calendar',
  'notifications',
  'palette'
]);

module.exports = function (ctx) {
  var opts = {
    floatingBar: settings.get('floatingBar', true) !== false,
    showVitalsPill: settings.get('showVitalsPill', true) !== false,
    accentTint: String(settings.get('accentTint', '#A78BFA') || '#A78BFA')
  };
  var showCorners = settings.get('showScreenCorners', true) !== false;

  var dockSurface = ui.surface({
    id: 'bento_dash.dock',
    slot: 'primaryDock',
    role: 'dock',
    enabled: true,
    layer: 'aboveWindows',
    outputs: { scope: 'all' },
    placement: {
      mode: 'edge',
      edge: 'bottom',
      order: 0,
      thickness: 64,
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
      material: 'blur',
      cornerRadius: 20,
      padding: 4,
      motion: 'springPop'
    },
    root: ui.atom('dock.surface')
  });

  var osdSurface = ui.surface({
    id: 'bento_dash.osd',
    slot: 'primaryOsd',
    role: 'osd',
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: {
      mode: 'anchor',
      anchor: 'topTrailing',
      width: 240,
      maxHeight: 80,
      insets: { top: 10, right: 12, bottom: 10, left: 12 }
    },
    lifecycle: {
      clickThrough: false,
      dismissOnOutsideTap: false,
      hideOnFullscreen: false
    },
    chrome: {
      material: 'blur',
      cornerRadius: 18,
      padding: 6,
      motion: 'springPop'
    },
    root: ui.atom('osd.watcher')
  });

  return ui.manifest({
    name: 'Bento Dash',
    zhName: 'Bento 仪表盘桌面',
    look: 'material',
    fallbackManifestId: 'mac',
    defaults: {
      paletteSource: 'wallpaperHct',
      accentTint: opts.accentTint
    },
    screenCorners: {
      enabled: showCorners,
      radius: 16,
      colorArgb: 0xff0d0f14,
      opacity: 0.96,
      outputs: { scope: 'all' }
    },
    surfaces: [
      barMod.buildTopBarSurface(ctx, opts),
      dashMod.buildDashboardSurface(ctx),
      notifMod.buildNotificationsSurface(),
      dockSurface,
      osdSurface
    ]
  });
};
