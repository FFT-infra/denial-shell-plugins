/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

/**
 * Dux Modular Shell (DMS) 1:1 Material 3 Expressive theme tokens & surface
 * builders ported directly from refs/topbar-refs/dux-shell/quickshell/Common/:
 *   - StockThemes.js  (exact DARK & LIGHT palettes; default = "purple")
 *   - Theme.qml       (spacing, radii, typography, surfaceContainer ladder,
 *                      ccTileActiveBg / ccPillInactiveBg / ccIconBoxInactiveBg)
 *   - BarMetrics.qml  (barHeight 48, widgetThickness 30, pillRadius, shapeMorph)
 *   - BatteryMeter.qml (horizontal filled battery pill with interior percentage)
 */

var STOCK_THEMES = {
  DARK: {
    purple: {
      name: 'Purple',
      primary: '#D0BCFF',
      primaryText: '#381E72',
      primaryContainer: '#4F378B',
      onPrimaryContainer: '#EADDFF',
      secondary: '#CCC2DC',
      secondaryContainer: '#4A4458',
      onSecondaryContainer: '#E8DEF8',
      tertiary: '#EFB8C8',
      surface: '#141218',
      surfaceText: '#E6E0E9',
      surfaceVariant: '#49454E',
      surfaceVariantText: '#CAC4CF',
      surfaceTint: '#D0BCFF',
      background: '#141218',
      outline: '#948F99',
      surfaceContainerLowest: '#100E14',
      surfaceContainerLow: '#1D1B20',
      surfaceContainer: '#211F24',
      surfaceContainerHigh: '#2B292F',
      surfaceContainerHighest: '#36343A',
      error: '#F2B8B5',
      onError: '#601410',
      errorContainer: '#8C1D18',
      warning: '#FFB74D',
      success: '#81C995'
    },
    blue: {
      name: 'Blue',
      primary: '#42A5F5',
      primaryText: '#000000',
      primaryContainer: '#0D47A1',
      onPrimaryContainer: '#D1E4FF',
      secondary: '#8AB4F8',
      secondaryContainer: '#283850',
      onSecondaryContainer: '#D7E3F7',
      tertiary: '#C5CAE9',
      surface: '#101418',
      surfaceText: '#E0E2E8',
      surfaceVariant: '#42474E',
      surfaceVariantText: '#C2C7CF',
      surfaceTint: '#8AB4F8',
      background: '#101418',
      outline: '#8C9199',
      surfaceContainerLowest: '#0C1014',
      surfaceContainerLow: '#191C20',
      surfaceContainer: '#1D2024',
      surfaceContainerHigh: '#272A2F',
      surfaceContainerHighest: '#32353A',
      error: '#F2B8B5',
      onError: '#601410',
      errorContainer: '#8C1D18',
      warning: '#FFB74D',
      success: '#81C995'
    },
    green: {
      name: 'Green',
      primary: '#81C995',
      primaryText: '#0A2613',
      primaryContainer: '#1B5E20',
      onPrimaryContainer: '#C8F7D2',
      secondary: '#A5D6A7',
      secondaryContainer: '#263B2B',
      onSecondaryContainer: '#D4EED8',
      tertiary: '#A0CFD0',
      surface: '#10140F',
      surfaceText: '#E0E4DB',
      surfaceVariant: '#424940',
      surfaceVariantText: '#C2C9BD',
      surfaceTint: '#81C995',
      background: '#10140F',
      outline: '#8C9388',
      surfaceContainerLowest: '#0C100B',
      surfaceContainerLow: '#191D17',
      surfaceContainer: '#1D211B',
      surfaceContainerHigh: '#272B25',
      surfaceContainerHighest: '#323630',
      error: '#F2B8B5',
      onError: '#601410',
      errorContainer: '#8C1D18',
      warning: '#FFB74D',
      success: '#81C995'
    },
    orange: {
      name: 'Orange',
      primary: '#FFB74D',
      primaryText: '#3A2100',
      primaryContainer: '#5A3614',
      onPrimaryContainer: '#FFE0B2',
      secondary: '#E6BE8A',
      secondaryContainer: '#493728',
      onSecondaryContainer: '#F5DFC9',
      tertiary: '#D5C78E',
      surface: '#1A120E',
      surfaceText: '#F0DFD8',
      surfaceVariant: '#52443D',
      surfaceVariantText: '#D7C2B9',
      surfaceTint: '#FFB74D',
      background: '#1A120E',
      outline: '#A08D85',
      surfaceContainerLowest: '#160E0A',
      surfaceContainerLow: '#231A16',
      surfaceContainer: '#271E1A',
      surfaceContainerHigh: '#322824',
      surfaceContainerHighest: '#3D332E',
      error: '#F2B8B5',
      onError: '#601410',
      errorContainer: '#8C1D18',
      warning: '#FFB74D',
      success: '#81C995'
    },
    cyan: {
      name: 'Cyan',
      primary: '#4DD0E1',
      primaryText: '#00363D',
      primaryContainer: '#004D5C',
      onPrimaryContainer: '#B2EBF2',
      secondary: '#80DEEA',
      secondaryContainer: '#223A3E',
      onSecondaryContainer: '#CBE8EC',
      tertiary: '#B3C5FF',
      surface: '#0E1416',
      surfaceText: '#DEE3E5',
      surfaceVariant: '#3F484A',
      surfaceVariantText: '#BFC8CA',
      surfaceTint: '#4DD0E1',
      background: '#0E1416',
      outline: '#899295',
      surfaceContainerLowest: '#0A1012',
      surfaceContainerLow: '#171D1E',
      surfaceContainer: '#1B2122',
      surfaceContainerHigh: '#252B2C',
      surfaceContainerHighest: '#303637',
      error: '#F2B8B5',
      onError: '#601410',
      errorContainer: '#8C1D18',
      warning: '#FFB74D',
      success: '#81C995'
    }
  },
  LIGHT: {
    purple: {
      name: 'Purple',
      primary: '#6750A4',
      primaryText: '#FFFFFF',
      primaryContainer: '#EADDFF',
      onPrimaryContainer: '#21005D',
      secondary: '#625B71',
      secondaryContainer: '#E8DEF8',
      onSecondaryContainer: '#1D192B',
      tertiary: '#7D5260',
      surface: '#FEF7FF',
      surfaceText: '#1D1B20',
      surfaceVariant: '#E7E0EC',
      surfaceVariantText: '#49454F',
      surfaceTint: '#6750A4',
      background: '#FEF7FF',
      outline: '#79747E',
      surfaceContainerLowest: '#FFFFFF',
      surfaceContainerLow: '#F7F2FA',
      surfaceContainer: '#F3EDF7',
      surfaceContainerHigh: '#ECE6F0',
      surfaceContainerHighest: '#E6E0E9',
      error: '#B3261E',
      onError: '#FFFFFF',
      errorContainer: '#F9DEDC',
      warning: '#E65100',
      success: '#2E7D32'
    }
  }
};

var METRICS = {
  spacingXXS: 2,
  spacingXS: 4,
  spacingS: 8,
  spacingM: 12,
  spacingL: 16,
  spacingXL: 24,
  cornerRadiusXS: 4,
  cornerRadiusS: 8,
  cornerRadiusM: 12,
  cornerRadiusL: 16,
  cornerRadiusXL: 24,
  cornerRadiusXXL: 28,
  barHeight: 40,
  widgetThickness: 30,
  widgetPadding: 8,
  osdHeight: 56,
  osdLevelWidth: 320
};

function withAlpha(hex, alpha) {
  var h = String(hex || '#141218').replace('#', '');
  if (h.length === 8) h = h.slice(2);
  if (h.length !== 6) h = '141218';
  var a = Math.max(0, Math.min(255, Math.round((Number(alpha) || 0) * 255)));
  var ah = (a < 16 ? '0' : '') + a.toString(16).toUpperCase();
  return '#' + ah + h.toUpperCase();
}

function blend(hexA, hexB, factor) {
  var clean = function (s) {
    var x = String(s || '#000000').replace('#', '');
    if (x.length === 8) x = x.slice(2);
    return x.length === 6 ? x : '000000';
  };
  var a = clean(hexA);
  var b = clean(hexB);
  var t = Math.max(0, Math.min(1, Number(factor) || 0));
  var ch = function (i) {
    var va = parseInt(a.slice(i, i + 2), 16);
    var vb = parseInt(b.slice(i, i + 2), 16);
    var v = Math.round(va + (vb - va) * t);
    return (v < 16 ? '0' : '') + v.toString(16).toUpperCase();
  };
  return '#' + ch(0) + ch(2) + ch(4);
}

function resolveTheme(ctx, themeName) {
  var name = String(themeName || (typeof settings !== 'undefined' ? settings.get('themeName', 'purple') : 'purple') || 'purple');
  var bus = (ctx && ctx.busData) || {};
  var pal = bus.palette || {};
  var disp = bus.display || {};
  var schemeOverride = typeof state !== 'undefined' ? state.get('duxColorScheme', null) : null;
  var schemeSetting = schemeOverride || (typeof settings !== 'undefined' ? settings.get('colorScheme', 'dark') : 'dark') || 'dark';
  var isDark = schemeSetting === 'dark'
    ? true
    : (schemeSetting === 'light'
        ? false
        : (disp.darkMode !== undefined ? disp.darkMode !== false : (pal.dark !== false)));

  var src = null;
  if (name === 'dynamic' && pal.hct && pal.hct.primary && pal.hct.surface) {
    var h = pal.hct;
    src = {
      name: 'Dynamic',
      primary: h.primary,
      primaryText: h.onPrimary || (isDark ? '#141218' : '#FFFFFF'),
      primaryContainer: h.primaryContainer || blend(h.surfaceContainerHigh || h.surface, h.primary, 0.28),
      onPrimaryContainer: h.onPrimaryContainer || h.onSurface,
      secondary: h.secondary || h.primary,
      secondaryContainer: h.secondaryContainer || blend(h.surfaceContainerHigh || h.surface, h.secondary || h.primary, 0.28),
      onSecondaryContainer: h.onSecondaryContainer || h.onSurface,
      tertiary: h.tertiary || h.secondary || h.primary,
      surface: h.surface,
      surfaceText: h.onSurface || (isDark ? '#E6E0E9' : '#1D1B20'),
      surfaceVariant: h.surfaceContainerHighest || h.surface,
      surfaceVariantText: h.onSurfaceVariant || (isDark ? '#CAC4CF' : '#49454F'),
      surfaceTint: h.primary,
      background: h.surface,
      outline: h.outline || '#948F99',
      surfaceContainerLowest: h.surfaceContainerLowest || h.surface,
      surfaceContainerLow: h.surfaceContainerLow || h.surface,
      surfaceContainer: h.surfaceContainer || h.surface,
      surfaceContainerHigh: h.surfaceContainerHigh || h.surface,
      surfaceContainerHighest: h.surfaceContainerHighest || h.surface,
      error: h.error || '#F2B8B5',
      onError: h.onError || '#601410',
      errorContainer: blend(h.surfaceContainerHigh || h.surface, h.error || '#F2B8B5', 0.35),
      warning: '#FFB74D',
      success: '#81C995'
    };
  } else {
    var bucket = isDark ? STOCK_THEMES.DARK : STOCK_THEMES.LIGHT;
    src = bucket[name] || STOCK_THEMES.DARK[name] || STOCK_THEMES.DARK.purple;
  }

  return {
    isDark: isDark,
    name: src.name,
    primary: src.primary,
    onPrimary: src.primaryText,
    primaryContainer: src.primaryContainer,
    onPrimaryContainer: src.onPrimaryContainer,
    secondary: src.secondary,
    secondaryContainer: src.secondaryContainer,
    onSecondaryContainer: src.onSecondaryContainer,
    tertiary: src.tertiary,
    surface: src.surface,
    surfaceContainerLowest: src.surfaceContainerLowest,
    surfaceContainerLow: src.surfaceContainerLow,
    surfaceContainer: src.surfaceContainer,
    surfaceContainerHigh: src.surfaceContainerHigh,
    surfaceContainerHighest: src.surfaceContainerHighest,
    text: src.surfaceText,
    textMuted: src.surfaceVariantText,
    outline: src.outline,
    // Subtle M3 layer outline — only used on outer popout shells (never on inner cards)
    outlineLight: withAlpha(src.outline, 0.14),
    outlineMedium: withAlpha(src.outline, 0.24),
    error: src.error,
    onError: src.onError,
    errorContainer: src.errorContainer,
    warning: src.warning,
    success: src.success,
    // Bar & Popout surfaces (Dux Theme.qml: pure M3 tonal container elevation)
    barBg: withAlpha(src.surfaceContainerLowest, 0.94),
    pillBg: withAlpha(src.surfaceContainer, 0.94),
    pillHoverBg: withAlpha(src.surfaceContainerHigh, 0.98),
    pillActiveBg: withAlpha(src.secondaryContainer, 0.96),
    pillBorder: 'transparent',
    popoutBg: withAlpha(src.surfaceContainerLow, 0.97),
    cardBg: src.surfaceContainer,
    cardHoverBg: src.surfaceContainerHigh,
    cardBorder: 'transparent',
    // Exact ControlCenter tokens (Theme.qml:694-721)
    ccTileActiveBg: src.primary,
    ccTileActiveText: src.primaryText,
    ccPillInactiveBg: src.surfaceContainerHigh,
    ccPillHoverBg: src.surfaceContainerHighest,
    ccIconBoxInactiveBg: src.surfaceContainerHighest,
    accent: src.primary,
    onAccent: src.primaryText,
    danger: src.error
  };
}

var DUX_PALETTE = resolveTheme(null, 'purple');

function pillStates(theme, active) {
  var t = theme || DUX_PALETTE;
  return {
    ripple: true,
    hover: {
      bg: active ? t.pillActiveBg : t.pillHoverBg
    },
    pressed: {
      radius: 8,
      scale: 0.96,
      bg: t.pillHoverBg
    }
  };
}

function tileStates(theme, active) {
  var t = theme || DUX_PALETTE;
  return {
    ripple: true,
    hover: {
      bg: active ? blend(t.ccTileActiveBg, '#FFFFFF', 0.08) : t.ccPillHoverBg
    },
    pressed: {
      radius: 14,
      scale: 0.975
    }
  };
}

/**
 * Dux BarPill (Modules/SurfaceWidgets/BarPill.qml):
 * widgetOutlineEnabled = false by default -> borderWidth = 0 (clean borderless M3 pill).
 */
function barPill(children, opts, theme) {
  var o = opts || {};
  var t = theme || o.theme || DUX_PALETTE;
  var active = o.active === true;
  var circular = o.circular === true;
  var h = typeof o.height === 'number' ? o.height : METRICS.widgetThickness;
  var r = typeof o.radius === 'number' ? o.radius : h / 2;
  var hPad = circular ? 0 : (typeof o.padding === 'number' ? o.padding : METRICS.widgetPadding);
  var innerList = Array.isArray(children) ? children : [children];
  var wrapped = circular
    ? ui.row([ui.spacer(1)].concat(innerList).concat([ui.spacer(1)]), { align: 'center' })
    : ui.row(
        [ui.spacer({ width: hPad, height: 1 })]
          .concat(innerList)
          .concat([ui.spacer({ width: hPad, height: 1 })]),
        { gap: 0, align: 'center' }
      );
  var props = {
    id: o.id,
    glassProfile: 'dock',
    bgRole: o.bgRole || (active ? t.pillActiveBg : t.pillBg),
    borderWidth: active ? 1 : 0,
    borderColorRole: active ? withAlpha(t.primary, 0.45) : t.outlineLight,
    radius: r,
    cornerRadii: [r, r, r, r],
    height: h,
    padding: 0,
    gap: 0,
    align: 'center',
    stateStyles: pillStates(t, active),
    animate: { durationMs: 180, curve: 'fastSpatial' },
    atomOptions: { exactRadius: true, ripple: true, bleed: true }
  };
  if (circular) props.width = h;
  if (o.onTap) props.onTap = o.onTap;
  if (o.onSecondaryTap) props.onSecondaryTap = o.onSecondaryTap;
  if (o.onScrollUp) props.onScrollUp = o.onScrollUp;
  if (o.onScrollDown) props.onScrollDown = o.onScrollDown;
  if (o.contextMenu) props.contextMenu = o.contextMenu;
  return ui.card([wrapped], props);
}

/**
 * Dux DPopout outer shell (surfaceContainerLow + cornerRadiusXL 24 + subtle 1px outlineLight).
 */
function popoutShell(children, opts, theme) {
  var o = opts || {};
  var t = theme || o.theme || DUX_PALETTE;
  var r = typeof o.radius === 'number' ? o.radius : METRICS.cornerRadiusXL;
  var props = {
    id: o.id,
    glassProfile: 'popover',
    bgRole: o.bgRole || t.popoutBg,
    borderWidth: o.borderWidth !== undefined ? o.borderWidth : 1,
    borderColorRole: o.borderColorRole || t.outlineLight,
    radius: r,
    cornerRadii: [r, r, r, r],
    padding: typeof o.padding === 'number' ? o.padding : METRICS.spacingM,
    gap: typeof o.gap === 'number' ? o.gap : METRICS.spacingS,
    align: 'stretch',
    atomOptions: { exactRadius: true, tier: 'popover' }
  };
  if (o.width) props.width = o.width;
  if (o.height) props.height = o.height;
  if (o.animate) props.animate = o.animate;
  if (o.shortcuts) props.shortcuts = o.shortcuts;
  return ui.card(children, props);
}

/**
 * Dux borderless M3 tonal Card (DashMetrics.cardRadius = 16, surfaceContainer fill, borderWidth = 0).
 */
function bentoCard(children, opts, theme) {
  var o = opts || {};
  var t = theme || o.theme || DUX_PALETTE;
  var r = typeof o.radius === 'number' ? o.radius : METRICS.cornerRadiusL;
  var hasExplicitBorder = o.borderColorRole !== undefined && o.borderColorRole !== 'transparent';
  var props = {
    id: o.id,
    bgRole: o.bgRole || t.cardBg,
    borderWidth: o.borderWidth !== undefined ? o.borderWidth : (hasExplicitBorder ? 1.2 : 0),
    borderColorRole: o.borderColorRole || t.outlineLight,
    radius: r,
    cornerRadii: [r, r, r, r],
    padding: typeof o.padding === 'number' ? o.padding : METRICS.spacingM,
    gap: typeof o.gap === 'number' ? o.gap : 6,
    align: o.align || 'stretch',
    atomOptions: { exactRadius: true, bleed: o.padding === 0 }
  };
  if (o.flex) props.flex = o.flex;
  if (o.width) props.width = o.width;
  if (o.height) props.height = o.height;
  if (o.onTap) {
    props.onTap = o.onTap;
    props.stateStyles = tileStates(t, false);
    props.animate = { durationMs: 180, curve: 'fastSpatial' };
    props.atomOptions.ripple = true;
  }
  return ui.card(Array.isArray(children) ? children : [children], props);
}

/**
 * Dux BatteryMeter (Widgets/BatteryMeter.qml):
 * Exact horizontal filled pill battery gauge with level number INSIDE the body
 * and a right-side terminal cap (or charging bolt).
 */
function batteryMeterPill(pct, charging, theme) {
  var P = theme || DUX_PALETTE;
  var level = Math.max(0, Math.min(100, Math.round(Number(pct) || 0)));
  var fillCol = level <= 20 && !charging ? P.error : (charging ? P.success : P.primary);
  var trackCol = withAlpha(fillCol, 0.36);
  var inkCol = P.onPrimary;
  var bodyW = level >= 100 ? 32 : 28;
  var bodyH = 16;
  var capW = 2;
  var capGap = 1.5;
  var totalW = bodyW + capGap + capW;
  var fillW = Math.max(4, Math.round((level / 100) * bodyW));

  var canvas = ui.canvas({
    width: totalW,
    height: bodyH,
    commands: [
      { kind: 'rrect', x: 0, y: 0, w: bodyW, h: bodyH, r: 4.5, fill: trackCol },
      { kind: 'rrect', x: 0, y: 0, w: fillW, h: bodyH, r: 4.5, fill: fillCol },
      { kind: 'rrect', x: bodyW + capGap, y: 4.5, w: capW, h: 7, r: 1, fill: withAlpha(fillCol, 0.85) }
    ]
  });

  var label = ui.row([
    ui.text(String(level), {
      fontSize: 10.5,
      fontWeight: 'bold',
      tabularFigures: true,
      colorRole: inkCol
    }),
    ui.spacer({ width: capW + capGap, height: 1 })
  ], { gap: 0, align: 'center' });

  return ui.row([
    ui.stack([canvas, label], { align: 'center' }),
    charging ? ui.icon('bolt.fill', { fontSize: 11, colorRole: P.success }) : null
  ], { gap: 3, align: 'center' });
}

/**
 * Dux DAnalogClock face (Modules/DDash/Overview/ClockCard.qml) rendered via pure ui.canvas.
 */
function analogClockFace(hours, minutes, size, theme) {
  var P = theme || DUX_PALETTE;
  var s = size || 66;
  var cx = s / 2;
  var cy = s / 2;
  var r = s * 0.45;
  var cmds = [
    { kind: 'circle', x: cx, y: cy, r: r, fill: P.surfaceContainerHigh }
  ];
  for (var i = 0; i < 12; i++) {
    var ang = (i * Math.PI) / 6 - Math.PI / 2;
    var inner = i % 3 === 0 ? r * 0.72 : r * 0.82;
    cmds.push({
      kind: 'line',
      x1: cx + Math.cos(ang) * inner,
      y1: cy + Math.sin(ang) * inner,
      x2: cx + Math.cos(ang) * (r * 0.90),
      y2: cy + Math.sin(ang) * (r * 0.90),
      stroke: i % 3 === 0 ? P.primary : withAlpha(P.textMuted, 0.55),
      strokeWidth: i % 3 === 0 ? 1.8 : 1.1
    });
  }
  var hAng = (((hours % 12) + minutes / 60) * Math.PI) / 6 - Math.PI / 2;
  var mAng = (minutes * Math.PI) / 30 - Math.PI / 2;
  cmds.push(
    { kind: 'line', x1: cx, y1: cy, x2: cx + Math.cos(hAng) * (r * 0.48), y2: cy + Math.sin(hAng) * (r * 0.48), stroke: P.text, strokeWidth: 2.6 },
    { kind: 'line', x1: cx, y1: cy, x2: cx + Math.cos(mAng) * (r * 0.68), y2: cy + Math.sin(mAng) * (r * 0.68), stroke: P.primary, strokeWidth: 2.0 },
    { kind: 'circle', x: cx, y: cy, r: 3.0, fill: P.primary }
  );
  return ui.canvas({ width: s, height: s, commands: cmds });
}

/**
 * Dux Media rotating vinyl / expressive cookie artwork placeholder (Media/MaterialChrome.qml).
 */
function vinylArtPlaceholder(size, theme) {
  var P = theme || DUX_PALETTE;
  var s = size || 176;
  var cx = s / 2;
  var cy = s / 2;
  var r = s * 0.46;
  return ui.canvas({
    width: s,
    height: s,
    commands: [
      { kind: 'circle', x: cx, y: cy, r: r, fill: P.primaryContainer },
      { kind: 'circle', x: cx, y: cy, r: r * 0.80, stroke: withAlpha(P.primary, 0.30), strokeWidth: 1.5 },
      { kind: 'circle', x: cx, y: cy, r: r * 0.62, stroke: withAlpha(P.primary, 0.25), strokeWidth: 1.5 },
      { kind: 'circle', x: cx, y: cy, r: r * 0.44, stroke: withAlpha(P.primary, 0.22), strokeWidth: 1.5 },
      { kind: 'circle', x: cx, y: cy, r: r * 0.28, fill: P.primary },
      { kind: 'circle', x: cx, y: cy, r: r * 0.09, fill: P.surfaceContainerLow }
    ]
  });
}

function distroEmblem(size, color) {
  var s = size || 16;
  var col = color || DUX_PALETTE.primary;
  var sw = Math.max(1.25, s * 0.11);
  return ui.canvas({
    width: s,
    height: s,
    commands: [
      { kind: 'line', x1: s * 0.50, y1: s * 0.10, x2: s * 0.16, y2: s * 0.86, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.50, y1: s * 0.10, x2: s * 0.84, y2: s * 0.86, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.30, y1: s * 0.62, x2: s * 0.70, y2: s * 0.62, stroke: col, strokeWidth: sw * 0.88 },
      { kind: 'circle', x: s * 0.50, y: s * 0.44, r: s * 0.08, fill: col }
    ]
  });
}

function notepadIcon(size, color) {
  var s = size || 14;
  var col = color || DUX_PALETTE.text;
  var sw = Math.max(1.1, s * 0.092);
  return ui.canvas({
    width: s,
    height: s,
    commands: [
      { kind: 'rrect', x: s * 0.16, y: s * 0.09, w: s * 0.68, h: s * 0.82, r: s * 0.15, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.31, y1: s * 0.34, x2: s * 0.69, y2: s * 0.34, stroke: col, strokeWidth: sw * 0.9 },
      { kind: 'line', x1: s * 0.31, y1: s * 0.53, x2: s * 0.69, y2: s * 0.53, stroke: col, strokeWidth: sw * 0.9 },
      { kind: 'line', x1: s * 0.31, y1: s * 0.72, x2: s * 0.56, y2: s * 0.72, stroke: col, strokeWidth: sw * 0.9 }
    ]
  });
}

function clipboardIcon(size, color) {
  var s = size || 14;
  var col = color || DUX_PALETTE.text;
  var sw = Math.max(1.1, s * 0.092);
  return ui.canvas({
    width: s,
    height: s,
    commands: [
      { kind: 'rrect', x: s * 0.18, y: s * 0.17, w: s * 0.64, h: s * 0.74, r: s * 0.14, stroke: col, strokeWidth: sw },
      { kind: 'rrect', x: s * 0.33, y: s * 0.07, w: s * 0.34, h: s * 0.18, r: s * 0.07, fill: col },
      { kind: 'line', x1: s * 0.33, y1: s * 0.48, x2: s * 0.67, y2: s * 0.48, stroke: col, strokeWidth: sw * 0.85 },
      { kind: 'line', x1: s * 0.33, y1: s * 0.67, x2: s * 0.60, y2: s * 0.67, stroke: col, strokeWidth: sw * 0.85 }
    ]
  });
}

function cpuIcon(size, color) {
  var s = size || 13.5;
  var col = color || DUX_PALETTE.primary;
  var sw = Math.max(1.05, s * 0.088);
  return ui.canvas({
    width: s,
    height: s,
    commands: [
      { kind: 'rrect', x: s * 0.24, y: s * 0.24, w: s * 0.52, h: s * 0.52, r: s * 0.10, stroke: col, strokeWidth: sw },
      { kind: 'rrect', x: s * 0.38, y: s * 0.38, w: s * 0.24, h: s * 0.24, r: s * 0.05, fill: col },
      { kind: 'line', x1: s * 0.38, y1: s * 0.09, x2: s * 0.38, y2: s * 0.22, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.62, y1: s * 0.09, x2: s * 0.62, y2: s * 0.22, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.38, y1: s * 0.78, x2: s * 0.38, y2: s * 0.91, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.62, y1: s * 0.78, x2: s * 0.62, y2: s * 0.91, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.09, y1: s * 0.38, x2: s * 0.22, y2: s * 0.38, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.09, y1: s * 0.62, x2: s * 0.22, y2: s * 0.62, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.78, y1: s * 0.38, x2: s * 0.91, y2: s * 0.38, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.78, y1: s * 0.62, x2: s * 0.91, y2: s * 0.62, stroke: col, strokeWidth: sw }
    ]
  });
}

function ramIcon(size, color) {
  var s = size || 14;
  var col = color || DUX_PALETTE.primary;
  var sw = Math.max(1.05, s * 0.088);
  return ui.canvas({
    width: s,
    height: s,
    commands: [
      { kind: 'rrect', x: s * 0.08, y: s * 0.24, w: s * 0.84, h: s * 0.44, r: s * 0.09, stroke: col, strokeWidth: sw },
      { kind: 'rect', x: s * 0.20, y: s * 0.36, w: s * 0.14, h: s * 0.20, fill: col },
      { kind: 'rect', x: s * 0.43, y: s * 0.36, w: s * 0.14, h: s * 0.20, fill: col },
      { kind: 'rect', x: s * 0.66, y: s * 0.36, w: s * 0.14, h: s * 0.20, fill: col },
      { kind: 'line', x1: s * 0.24, y1: s * 0.70, x2: s * 0.24, y2: s * 0.85, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.42, y1: s * 0.70, x2: s * 0.42, y2: s * 0.85, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.58, y1: s * 0.70, x2: s * 0.58, y2: s * 0.85, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.76, y1: s * 0.70, x2: s * 0.76, y2: s * 0.85, stroke: col, strokeWidth: sw }
    ]
  });
}

function diskIcon(size, color) {
  var s = size || 15;
  var col = color || DUX_PALETTE.text;
  var sw = Math.max(1.15, s * 0.09);
  return ui.canvas({
    width: s,
    height: s,
    commands: [
      { kind: 'rrect', x: s * 0.10, y: s * 0.20, w: s * 0.80, h: s * 0.60, r: s * 0.15, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.12, y1: s * 0.58, x2: s * 0.88, y2: s * 0.58, stroke: col, strokeWidth: sw * 0.85 },
      { kind: 'circle', x: s * 0.72, y: s * 0.69, r: s * 0.055, fill: col },
      { kind: 'line', x1: s * 0.24, y1: s * 0.69, x2: s * 0.48, y2: s * 0.69, stroke: col, strokeWidth: sw * 0.85 }
    ]
  });
}

function logoutIcon(size, color) {
  var s = size || 15;
  var col = color || DUX_PALETTE.error;
  var sw = Math.max(1.15, s * 0.092);
  return ui.canvas({
    width: s,
    height: s,
    commands: [
      { kind: 'line', x1: s * 0.48, y1: s * 0.15, x2: s * 0.18, y2: s * 0.15, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.18, y1: s * 0.15, x2: s * 0.18, y2: s * 0.85, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.18, y1: s * 0.85, x2: s * 0.48, y2: s * 0.85, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.42, y1: s * 0.50, x2: s * 0.86, y2: s * 0.50, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.68, y1: s * 0.31, x2: s * 0.86, y2: s * 0.50, stroke: col, strokeWidth: sw },
      { kind: 'line', x1: s * 0.68, y1: s * 0.69, x2: s * 0.86, y2: s * 0.50, stroke: col, strokeWidth: sw }
    ]
  });
}

function eqBarsIcon(size, color) {
  var s = size || 13;
  var col = color || DUX_PALETTE.primary;
  return ui.canvas({
    width: s,
    height: s,
    commands: [
      { kind: 'rrect', x: s * 0.12, y: s * 0.42, w: s * 0.18, h: s * 0.46, r: s * 0.08, fill: col },
      { kind: 'rrect', x: s * 0.41, y: s * 0.16, w: s * 0.18, h: s * 0.72, r: s * 0.08, fill: col },
      { kind: 'rrect', x: s * 0.70, y: s * 0.32, w: s * 0.18, h: s * 0.56, r: s * 0.08, fill: col }
    ]
  });
}

function fmtBytesRate(bps) {
  var kb = (Number(bps) || 0) / 1024;
  if (kb >= 1024) return (kb / 1024).toFixed(1) + ' MB/s';
  return Math.round(kb) + ' KB/s';
}

function trunc(str, max) {
  var s = String(str || '').trim();
  return s.length > max ? s.slice(0, max - 1) + '…' : s;
}

module.exports = {
  STOCK_THEMES: STOCK_THEMES,
  METRICS: METRICS,
  DUX_PALETTE: DUX_PALETTE,
  withAlpha: withAlpha,
  blend: blend,
  resolveTheme: resolveTheme,
  pillStates: pillStates,
  tileStates: tileStates,
  barPill: barPill,
  popoutShell: popoutShell,
  bentoCard: bentoCard,
  batteryMeterPill: batteryMeterPill,
  analogClockFace: analogClockFace,
  vinylArtPlaceholder: vinylArtPlaceholder,
  distroEmblem: distroEmblem,
  notepadIcon: notepadIcon,
  clipboardIcon: clipboardIcon,
  cpuIcon: cpuIcon,
  ramIcon: ramIcon,
  diskIcon: diskIcon,
  logoutIcon: logoutIcon,
  eqBarsIcon: eqBarsIcon,
  fmtBytesRate: fmtBytesRate,
  trunc: trunc
};
