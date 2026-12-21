/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var barMod = require('./bar.js');
var barEditorMod = require('./bar_editor.js');
var ccMod = require('./control_center.js');
var dashMod = require('./dash.js');
var notifMod = require('./notifications.js');
var popoutsMod = require('./popouts.js');
var osdMod = require('./osd.js');
var dockMod = require('./dock.js');
var toastMod = require('./toast.js');
var islandMod = require('./island.js');
var appDrawerMod = require('./app_drawer.js');
var desktopWidgetsMod = require('./desktop_widgets.js');
var settingsHubMod = require('./settings_hub.js');

settings.define([
  {
    key: 'themeName',
    kind: 'choice',
    label: 'Color Theme',
    description: 'Dux Material 3 stock theme or dynamic wallpaper HCT palette',
    defaultValue: 'purple',
    choices: [
      { value: 'purple', label: 'Purple (Dux Default)' },
      { value: 'dynamic', label: 'Dynamic (Wallpaper HCT)' },
      { value: 'blue', label: 'Blue' },
      { value: 'green', label: 'Green' },
      { value: 'orange', label: 'Orange' },
      { value: 'cyan', label: 'Cyan' }
    ]
  },
  {
    key: 'colorScheme',
    kind: 'choice',
    label: 'Color Scheme',
    description: 'Dux surface polarity (dark default matches upstream isLightMode=false)',
    defaultValue: 'dark',
    choices: [
      { value: 'dark', label: 'Dark (Dux Default)' },
      { value: 'light', label: 'Light' },
      { value: 'system', label: 'Follow System' }
    ]
  },
  {
    key: 'barStyle',
    kind: 'choice',
    label: 'Top Bar Style',
    description: 'Floating pill capsules or solid full-width Dux bar strip',
    defaultValue: 'pills',
    choices: [
      { value: 'pills', label: 'Floating Pills' },
      { value: 'solid', label: 'Solid Full-Width Bar' }
    ]
  },
  {
    key: 'pillGap',
    kind: 'doubleRange',
    label: 'Bar Pill Gap',
    description: 'Spacing between bar capsules (Dux BarMetrics spacing)',
    defaultValue: 6,
    min: 4,
    max: 14,
    step: 1,
    unit: 'px'
  },
  {
    key: 'showDock',
    kind: 'toggle',
    label: 'Show Bottom Dock',
    description: 'Enable floating Dux pill dock at bottom edge',
    defaultValue: false
  },
  {
    key: 'enableIsland',
    kind: 'toggle',
    label: 'Enable DIsland Dynamic Island',
    description: 'Enable live activity Dynamic Island pill at top center',
    defaultValue: false
  },
  {
    key: 'enableDesktopWidgets',
    kind: 'toggle',
    label: 'Enable Desktop Clock & Sysmon',
    description: 'Show Dux desktop clock & system monitor cards on wallpaper',
    defaultValue: false
  }
]);

bus.subscribe([
  'time.hhmmss',
  'workspaces',
  'windows',
  'telemetry',
  'media',
  'media.spectrum',
  'lyrics',
  'audio',
  'network',
  'bluetooth',
  'battery',
  'power',
  'display',
  'nightLight',
  'notifications',
  'clipboard',
  'weather',
  'wallpaper',
  'vpn',
  'osd',
  'palette'
]);

var _lastWellbeingTick = 0;

function recordWellbeingSample(ctx) {
  var now = Date.now();
  if (now - _lastWellbeingTick < 15000) return;
  _lastWellbeingTick = now;
  var focused = ctx.busData && ctx.busData.windows && ctx.busData.windows.focused;
  var app = focused && (focused.appName || focused.appId);
  if (!app) return;
  var map = storage.get('wellbeingAppSecs', {});
  if (!map || typeof map !== 'object') map = {};
  map[app] = Number(map[app] || 0) + 15;
  storage.set('wellbeingAppSecs', map);
}

module.exports = function (ctx) {
  recordWellbeingSample(ctx);

  var themeOverride = storage.get('themeNameOverride', null);
  var barStyleOverride = storage.get('barStyleOverride', null);
  var dockStored = storage.get('enableDock', null);
  var islandStored = storage.get('enableIsland', null);
  var desktopWidgetsStored = storage.get('enableDesktopWidgets', null);

  var opts = {
    themeName: String(themeOverride || settings.get('themeName', 'purple') || 'purple'),
    barStyle: String(barStyleOverride || settings.get('barStyle', 'pills') || 'pills'),
    pillGap: Number(settings.get('pillGap', 6) || 6),
    showDock: dockStored !== null ? dockStored === true : settings.get('showDock', false) === true,
    enableIsland: islandStored !== null ? islandStored === true : settings.get('enableIsland', false) === true,
    enableDesktopWidgets: desktopWidgetsStored !== null
      ? desktopWidgetsStored === true
      : settings.get('enableDesktopWidgets', false) === true
  };

  var surfaces = [
    barMod.buildTopBarSurface(ctx, opts),
    barEditorMod.buildBarEditorSurface(ctx, opts),
    ccMod.buildControlCenterSurface(ctx, opts),
    dashMod.buildDashSurface(ctx, notifMod.buildNotificationBody, opts),
    notifMod.buildNotificationsSurface(ctx, opts),
    popoutsMod.buildNotepadSurface(ctx, opts),
    popoutsMod.buildClipboardSurface(ctx, opts),
    popoutsMod.buildSysmonSurface(ctx, opts),
    popoutsMod.buildBatterySurface(ctx, opts),
    popoutsMod.buildPowerSurface(ctx, opts),
    osdMod.buildOsdSurface(ctx, opts),
    toastMod.buildToastSurface(ctx, opts),
    appDrawerMod.buildAppDrawerSurface(ctx, opts),
    settingsHubMod.buildSettingsSurface(ctx, opts),
    ui.surface({
      id: 'dux_shell.omni_launcher',
      slot: 'omniLauncher',
      role: 'panel',
      layer: 'overlay',
      outputs: { scope: 'active' },
      placement: { mode: 'anchor', anchor: 'topCenter', width: 780, maxHeight: 580, insets: { top: 24, right: 24, bottom: 24, left: 24 } },
      lifecycle: { reserveWorkArea: false, dismissOnOutsideTap: true, hideOnFullscreen: true },
      chrome: { material: 'frameless', cornerRadius: 28, padding: 0, motion: 'springPop' },
      root: ui.atom('omni.launcher')
    }),
    ui.surface({
      id: 'dux_shell.launchpad',
      slot: 'launchpad',
      role: 'panel',
      layer: 'overlay',
      outputs: { scope: 'active' },
      placement: { mode: 'anchor', anchor: 'fullScreen' },
      lifecycle: { reserveWorkArea: false, dismissOnOutsideTap: true, hideOnFullscreen: true },
      chrome: { material: 'frameless', cornerRadius: 0, padding: 0, motion: 'springPop' },
      root: ui.atom('omni.launchpad')
    })
  ];

  if (opts.enableIsland) {
    surfaces.push(islandMod.buildIslandSurface(ctx, opts));
  }
  if (opts.showDock) {
    surfaces.push(dockMod.buildDockSurface(ctx, opts));
  }
  if (opts.enableDesktopWidgets) {
    surfaces = surfaces.concat(desktopWidgetsMod.buildDesktopWidgetsSurfaces(ctx, opts));
  }

  return ui.manifest({
    name: 'Dux Shell (Pure Pack)',
    zhName: 'Dux Shell (纯桌面包)',
    look: 'dms',
    fallbackManifestId: 'mac',
    defaults: {
      paletteSource: 'wallpaperHct',
      barMode: 'shown',
      dockVisible: opts.showDock
    },
    surfaces: surfaces
  });
};
