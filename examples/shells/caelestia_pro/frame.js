/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

/**
 * Parses a `#RRGGBB` or `#AARRGGBB` hex string into an ARGB integer suitable
 * for `screenFrame.colorArgb` / `screenCorners.colorArgb`.
 */
function parseHexArgb(hex, fallbackArgb) {
  if (typeof hex !== 'string') return fallbackArgb;
  var clean = hex.trim().replace(/^#/, '');
  if (clean.length === 6) {
    var v6 = parseInt(clean, 16);
    return isFinite(v6) ? (0xff000000 | v6) >>> 0 : fallbackArgb;
  }
  if (clean.length === 8) {
    var v8 = parseInt(clean, 16);
    return isFinite(v8) ? v8 >>> 0 : fallbackArgb;
  }
  return fallbackArgb;
}

/**
 * Builds the continuous 4-edge HCT `screenFrame` and matching `screenCorners`
 * inspired by `caelestia_01_rice.png`.
 */
function resolveFrameColorArgb(ctx, overrideHex) {
  var fallback = 0xff101817;
  if (typeof overrideHex === 'string' && overrideHex.trim().length >= 6) {
    return parseHexArgb(overrideHex, fallback);
  }
  var palette = (ctx.busData && ctx.busData.palette) || {};
  if (palette.dark === true && palette.hct) {
    var candidate = palette.hct.surfaceContainerLowest || palette.hct.surface || palette.hct.background;
    return parseHexArgb(candidate, fallback);
  }
  return fallback;
}

function buildScreenFrame(ctx, opts) {
  var edge = Math.max(4, Math.min(24, Number(opts.frameThickness || 8)));
  var innerRadius = Math.max(8, Math.min(32, Number(opts.innerRadius || 20)));
  var colorArgb = resolveFrameColorArgb(ctx, opts.customFrameHex);

  return {
    enabled: true,
    top: edge,
    right: edge,
    bottom: edge,
    left: edge,
    innerRadius: innerRadius,
    colorArgb: colorArgb,
    opacity: 1.0,
    outputs: { scope: 'all' }
  };
}

function buildScreenCorners(ctx, opts) {
  var innerRadius = Math.max(8, Math.min(32, Number(opts.innerRadius || 20)));
  return {
    enabled: true,
    radius: innerRadius,
    colorArgb: resolveFrameColorArgb(ctx, opts.customFrameHex),
    opacity: 1.0,
    outputs: { scope: 'all' }
  };
}

exports.buildScreenFrame = buildScreenFrame;
exports.buildScreenCorners = buildScreenCorners;
