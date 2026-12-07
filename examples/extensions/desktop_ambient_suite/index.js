/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var clockMod = require('./clock_canvas.js');
var lyricsMod = require('./lyrics_spectrum.js');
var shelfMod = require('./drop_shelf.js');

settings.define([
  {
    key: 'showClock',
    kind: 'toggle',
    label: 'Borderless Ambient Clock',
    description: 'Show giant typography clock with day-progress canvas arc and ICS next event',
    defaultValue: true
  },
  {
    key: 'showSeconds',
    kind: 'toggle',
    label: 'Show Clock Seconds',
    description: 'Enable 1-second time updates on the desktop clock',
    defaultValue: false
  },
  {
    key: 'showLyrics',
    kind: 'toggle',
    label: 'Synced Lyrics & Spectrum',
    description: 'Show floating LRC lyrics and PipeWire audio spectrum widget',
    defaultValue: true
  },
  {
    key: 'visualizerStyle',
    kind: 'choice',
    label: 'Spectrum Visualizer Style',
    defaultValue: 'bars',
    choices: [
      { value: 'bars', label: 'Linear Equalizer Bars' },
      { value: 'radial', label: 'Radial Halo Spectrum' }
    ]
  },
  {
    key: 'showDropShelf',
    kind: 'toggle',
    label: 'Wayland Drop Shelf',
    description: 'Show floating drag-and-drop tray persisted across reloads',
    defaultValue: true
  },
  {
    key: 'accentHex',
    kind: 'color',
    label: 'Ambient Accent Color',
    defaultValue: '#38BDF8'
  }
]);

bus.subscribe(['time', 'calendar', 'media', 'lyrics', 'media.spectrum', 'palette']);

module.exports = function (ctx) {
  var showSeconds = settings.get('showSeconds', false) === true;
  if (showSeconds) {
    bus.subscribe('time.second');
  }

  var palette = (ctx.busData && ctx.busData.palette) || {};
  var fallbackAccent = (palette.hct && palette.hct.primary) || '#38BDF8';
  var accentHex = String(settings.get('accentHex', fallbackAccent) || fallbackAccent);
  var opts = {
    showSeconds: showSeconds,
    visualizerStyle: String(settings.get('visualizerStyle', 'bars') || 'bars'),
    accentHex: accentHex
  };

  var surfaces = [];
  if (settings.get('showClock', true) !== false) {
    surfaces.push(clockMod.buildClockSurface(ctx, opts));
  }
  if (settings.get('showLyrics', true) !== false) {
    surfaces.push(lyricsMod.buildLyricsSpectrumSurface(ctx, opts));
  }
  if (settings.get('showDropShelf', true) !== false) {
    surfaces.push(shelfMod.buildDropShelfSurface(ctx, opts));
  }

  return { surfaces: surfaces };
};
