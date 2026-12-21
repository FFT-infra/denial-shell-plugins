/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var T = require('./theme.js');

var WEEKDAYS_ZH = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];

/**
 * Dux DesktopWidgetLayer (Modules/DesktopWidgetLayer.qml +
 * BuiltinDesktopPlugins/DesktopClockWidget.qml + SystemMonitorWidget.qml).
 * Mounted on layer: 'desktop' so wallpaper-level expressive clock & sysmon cards
 * sit cleanly behind application windows.
 */
function buildDesktopWidgetsSurfaces(ctx, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var bus = ctx.busData || {};
  var time = bus.time || {};
  var tel = bus.telemetry || {};
  var weather = bus.weather || {};

  var hhmm = String(time.hhmm || (time.hhmmss ? String(time.hhmmss).slice(0, 5) : '00:00'));
  var yr = Number(time.year || 2026);
  var mon = Number(time.month || 12);
  var day = Number(time.day || 1);
  var dObj = new Date(yr, Math.max(0, mon - 1), day);
  var dateStr = mon + '月' + day + '日  ' + (WEEKDAYS_ZH[dObj.getDay()] || '');

  var cpuP = tel.cpu ? Math.round(Number(tel.cpu.percent || 0)) : 0;
  var ramP = tel.memory ? Math.round(Number(tel.memory.ramPercent || 0)) : 0;
  var diskP = tel.rootDisk ? Math.round(Number(tel.rootDisk.usedPercent || 0)) : 0;

  var clockSurface = ui.surface({
    id: 'dux_shell.desktop_clock',
    role: 'osd',
    enabled: true,
    layer: 'desktop',
    outputs: { scope: 'all' },
    placement: {
      mode: 'relative',
      xNorm: 0.04,
      yNorm: 0.10,
      pivotX: 0.0,
      pivotY: 0.0,
      width: 280,
      height: 140,
      insets: { top: 48, right: 16, bottom: 16, left: 24 }
    },
    lifecycle: {
      reserveWorkArea: false,
      clickThrough: true,
      hideOnFullscreen: true,
      showInOverview: true,
      showOnDesktop: true
    },
    chrome: { material: 'frameless', cornerRadius: 0, padding: 0, motion: 'subtle' },
    root: T.popoutShell([
      ui.column([
        ui.text(hhmm, { fontSize: 52, fontWeight: 'bold', tabularFigures: true, colorRole: P.primary }),
        ui.row([
          ui.text(dateStr, { fontSize: 13.5, fontWeight: 'medium', colorRole: P.text }),
          weather.available
            ? ui.text('  ' + (weather.tempDisplay !== undefined ? weather.tempDisplay : weather.tempC) + (weather.unitSymbol || '°C'), {
                fontSize: 13.5, fontWeight: 'semibold', colorRole: P.primary
              })
            : null
        ], { gap: 4, align: 'center' })
      ], { gap: 2, align: 'start' })
    ], {
      id: 'dux_desktop_clock_card',
      radius: 24,
      padding: 16,
      bgRole: T.withAlpha(P.surfaceContainerLow, 0.72),
      borderColorRole: T.withAlpha(P.outline, 0.14)
    }, P)
  });

  var sysmonSurface = ui.surface({
    id: 'dux_shell.desktop_sysmon',
    role: 'osd',
    enabled: true,
    layer: 'desktop',
    outputs: { scope: 'all' },
    placement: {
      mode: 'relative',
      xNorm: 0.04,
      yNorm: 0.30,
      pivotX: 0.0,
      pivotY: 0.0,
      width: 280,
      height: 176,
      insets: { top: 48, right: 16, bottom: 16, left: 24 }
    },
    lifecycle: {
      reserveWorkArea: false,
      clickThrough: true,
      hideOnFullscreen: true,
      showInOverview: true,
      showOnDesktop: true
    },
    chrome: { material: 'frameless', cornerRadius: 0, padding: 0, motion: 'subtle' },
    root: T.popoutShell([
      ui.row([
        T.cpuIcon(14, P.primary),
        ui.text('系统状态', { fontSize: 12.5, fontWeight: 'semibold', colorRole: P.text, flex: 1 }),
        ui.text('↓ ' + ((tel.network && tel.network.rxLabel) || '0 KB/s'), { fontSize: 11, colorRole: P.textMuted })
      ], { gap: 6, align: 'center' }),
      ui.column([
        ui.row([
          ui.text('CPU', { fontSize: 11.5, colorRole: P.textMuted, width: 42 }),
          ui.bar({ valueExpr: String(cpuP), maxValue: 100, height: 7, colorRole: cpuP >= 80 ? P.error : P.primary, flex: 1 }),
          ui.text(cpuP + '%', { fontSize: 11.5, fontWeight: 'semibold', tabularFigures: true, colorRole: P.text, width: 34 })
        ], { gap: 8, align: 'center' }),
        ui.row([
          ui.text('RAM', { fontSize: 11.5, colorRole: P.textMuted, width: 42 }),
          ui.bar({ valueExpr: String(ramP), maxValue: 100, height: 7, colorRole: ramP >= 85 ? P.warning : P.secondary, flex: 1 }),
          ui.text(ramP + '%', { fontSize: 11.5, fontWeight: 'semibold', tabularFigures: true, colorRole: P.text, width: 34 })
        ], { gap: 8, align: 'center' }),
        ui.row([
          ui.text('DISK', { fontSize: 11.5, colorRole: P.textMuted, width: 42 }),
          ui.bar({ valueExpr: String(diskP), maxValue: 100, height: 7, colorRole: diskP >= 90 ? P.error : P.tertiary, flex: 1 }),
          ui.text(diskP + '%', { fontSize: 11.5, fontWeight: 'semibold', tabularFigures: true, colorRole: P.text, width: 34 })
        ], { gap: 8, align: 'center' })
      ], { gap: 10, align: 'stretch' })
    ], {
      id: 'dux_desktop_sysmon_card',
      radius: 24,
      padding: 16,
      gap: 12,
      bgRole: T.withAlpha(P.surfaceContainerLow, 0.72),
      borderColorRole: T.withAlpha(P.outline, 0.14)
    }, P)
  });

  return [clockSurface, sysmonSurface];
}

module.exports = {
  buildDesktopWidgetsSurfaces: buildDesktopWidgetsSurfaces
};
