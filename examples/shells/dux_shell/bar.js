/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var T = require('./theme.js');
var BarEditor = require('./bar_editor.js');

var WEEKDAYS_ZH = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];

/**
 * Dux WorkspaceSwitcher supporting all 4 BarMetrics.qml indicator styles:
 *   "pills" (default), "dots", "lines", "cards" (numbered rounded tiles).
 */
function buildWorkspacesPill(ws, P) {
  var wsStyle = String(storage.get('wsIndicatorStyle', 'pills') || 'pills');
  var rawItems = Array.isArray(ws.items) && ws.items.length > 0 ? ws.items : null;
  var items = [];
  if (rawItems) {
    items = rawItems;
  } else {
    var fallbackCount = Math.max(1, Number(ws.count || 5));
    var activeId = Math.max(1, Number(ws.active || 1));
    for (var k = 1; k <= fallbackCount; k++) {
      items.push({ id: k, active: k === activeId, occupied: k === activeId, urgent: false });
    }
  }
  var activePos = 0;
  for (var a = 0; a < items.length; a++) {
    if (items[a] && (items[a].active === true || Number(items[a].id) === Number(ws.active))) {
      activePos = a;
      break;
    }
  }
  var prevId = Number(items[(activePos - 1 + items.length) % items.length].id || 1);
  var nextId = Number(items[(activePos + 1) % items.length].id || 1);
  var dots = [];
  for (var i = 0; i < items.length; i++) {
    (function (item) {
      var wsId = Number(item.id || (i + 1));
      var isAct = item.active === true || wsId === Number(ws.active);
      var isUrg = item.urgent === true;
      var isOcc = item.occupied === true;
      var dotBg = isAct
        ? P.primary
        : (isUrg ? P.error : (isOcc ? T.withAlpha(P.text, 0.56) : T.withAlpha(P.textMuted, 0.34)));

      if (wsStyle === 'cards') {
        dots.push(
          ui.card([
            ui.text(String(wsId), {
              fontSize: 10.5,
              fontWeight: isAct ? 'bold' : 'medium',
              tabularFigures: true,
              colorRole: isAct ? P.onPrimary : (isOcc ? P.text : P.textMuted)
            })
          ], {
            id: 'dux_pack_ws_' + wsId,
            width: isAct ? 22 : 19,
            height: 19,
            radius: 5,
            cornerRadii: [5, 5, 5, 5],
            padding: 0,
            align: 'center',
            bgRole: isAct ? P.primary : (isOcc ? P.surfaceContainerHighest : 'none'),
            borderWidth: 0,
            animate: { durationMs: 180, curve: 'fastSpatial' },
            atomOptions: { exactRadius: true, bleed: true },
            onTap: { id: 'workspace.switch', params: { workspaceId: wsId } }
          })
        );
        return;
      }

      var dotW, dotH;
      if (wsStyle === 'dots') {
        dotW = isAct ? 12 : 9;
        dotH = isAct ? 12 : 9;
      } else if (wsStyle === 'lines') {
        dotW = isAct ? 26 : 14;
        dotH = isAct ? 4 : 3;
      } else {
        dotW = isAct ? 26 : (isOcc ? 13 : 9);
        dotH = isAct ? 11 : 9;
      }
      var dotR = dotH / 2;
      dots.push(
        ui.card([], {
          id: 'dux_pack_ws_' + wsId,
          width: dotW,
          height: dotH,
          radius: dotR,
          cornerRadii: [dotR, dotR, dotR, dotR],
          padding: 0,
          bgRole: dotBg,
          borderWidth: 0,
          animate: { durationMs: 180, curve: 'fastSpatial' },
          atomOptions: { exactRadius: true, bleed: true },
          onTap: { id: 'workspace.switch', params: { workspaceId: wsId } }
        })
      );
    })(items[i]);
  }
  return T.barPill(
    ui.row(dots, { gap: wsStyle === 'cards' ? 3 : 5, align: 'center' }),
    {
      id: 'dux_pack_workspaces',
      padding: wsStyle === 'cards' ? 6 : 9,
      onScrollUp: { id: 'workspace.switch', params: { workspaceId: prevId } },
      onScrollDown: { id: 'workspace.switch', params: { workspaceId: nextId } }
    },
    P
  );
}

/**
 * Dynamic Dux DBar powered by BarEditor 3-zone layout (left / center / right).
 */
function buildTopBarSurface(ctx, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var bus = ctx.busData || {};
  var time = bus.time || {};
  var ws = bus.workspaces || {};
  var wins = bus.windows || {};
  var tel = bus.telemetry || {};
  var bat = bus.battery || {};
  var notif = bus.notifications || {};
  var audio = bus.audio || {};
  var net = bus.network || {};
  var bt = bus.bluetooth || {};
  var media = bus.media || {};
  var weather = bus.weather || {};

  var barMenu = [
    { label: 'Edit Bar Widgets', zhLabel: '编辑顶栏组件 (BarEditor)', icon: 'slider.horizontal.3', action: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.bar_editor' } } },
    { label: 'Dux Settings', zhLabel: 'Dux 外观与行为设置', icon: 'paintbrush.fill', action: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.settings' } } },
    { label: 'Toggle Dynamic Island', zhLabel: '开关 DIsland 灵动岛', icon: 'sparkles', action: function () { storage.set('enableIsland', !(storage.get('enableIsland', false) === true)); } },
    { label: 'Toggle Bottom Dock', zhLabel: '开关底部 Dock', icon: 'macwindow', action: function () { storage.set('enableDock', !(storage.get('enableDock', false) === true)); } },
    { divider: true },
    { label: 'Host Settings', zhLabel: '打开宿主系统设置', icon: 'gear', action: { id: 'dialog.open', params: { kind: 'settings' } } }
  ];

  var focused = wins.focused || {};
  var focusedAppId = String(focused.appId || '').trim();
  var appLabel = T.trunc(focused.appName || focused.appId || focused.title || 'Desktop', 22);
  var hhmm = String(time.hhmm || (time.hhmmss ? String(time.hhmmss).slice(0, 5) : '00:00'));
  var dayNum = Number(time.day || 1);
  var monNum = Number(time.month || 1);
  var yrNum = Number(time.year || 2026);
  var dObj = new Date(yrNum, Math.max(0, monNum - 1), dayNum);
  var wdZh = WEEKDAYS_ZH[dObj.getDay()] || '';
  var dateText = wdZh + ' ' + monNum + '月' + dayNum + '日';
  var cpuPct = tel.cpu && tel.cpu.percent !== undefined ? Math.round(Number(tel.cpu.percent)) : 0;
  var ramPct = tel.memory && tel.memory.ramPercent !== undefined ? Math.round(Number(tel.memory.ramPercent)) : 0;
  var batPct = bat.percent !== undefined ? Math.round(Number(bat.percent)) : 0;
  var unread = Number(notif.unread || 0);
  var dnd = notif.dnd === true;
  var wifiOn = net.wifi && net.wifi.enabled === true;
  var btOn = bt.available && bt.powered === true;
  var muted = audio.muted === true || Number(audio.volume || 0) <= 0.001;

  function renderWidget(id) {
    if (id === 'launcherButton') {
      return T.barPill(T.distroEmblem(15, P.primary), {
        id: 'dux_pack_launcher',
        circular: true,
        onTap: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.app_drawer' } },
        onSecondaryTap: 'window.toggle_launcher',
        contextMenu: barMenu
      }, P);
    }
    if (id === 'workspaceSwitcher') {
      return buildWorkspacesPill(ws, P);
    }
    if (id === 'focusedWindow') {
      return T.barPill(
        ui.row([
          ui.atom('app.icon', { appId: focusedAppId, size: 15 }),
          ui.text(appLabel, { fontSize: 12, fontWeight: 'medium', colorRole: P.text, maxLines: 1 })
        ], { gap: 6, align: 'center' }),
        {
          id: 'dux_pack_focused',
          padding: 10,
          onTap: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.dash' } }
        },
        P
      );
    }
    if (id === 'music') {
      if (!media.available || !media.title) return null;
      return T.barPill(
        ui.row([
          T.eqBarsIcon(13, P.primary),
          ui.text(T.trunc(media.title, 18), { fontSize: 12, fontWeight: 'medium', colorRole: P.text, maxLines: 1 }),
          ui.card([
            ui.icon(media.playing ? 'pause.fill' : 'play.fill', { fontSize: 10, colorRole: P.onPrimary })
          ], {
            width: 20, height: 20, radius: 10, cornerRadii: [10, 10, 10, 10], padding: 0, align: 'center',
            bgRole: P.primary, borderWidth: 0, atomOptions: { exactRadius: true, bleed: true }, onTap: 'media.play_pause'
          }),
          ui.icon('forward.fill', { fontSize: 10.5, colorRole: P.textMuted })
        ], { gap: 6, align: 'center' }),
        { id: 'dux_pack_media_pill', padding: 8, onTap: 'media.play_pause', onSecondaryTap: 'media.next' },
        P
      );
    }
    if (id === 'clock') {
      return T.barPill(
        ui.row([
          ui.text(hhmm, { id: 'dux_pack_clock_time', fontSize: 12.5, fontWeight: 'semibold', tabularFigures: true, colorRole: P.text }),
          ui.spacer({ width: 7, height: 1 }),
          ui.text(dateText, { id: 'dux_pack_clock_date', fontSize: 12, fontWeight: 'medium', colorRole: P.textMuted })
        ], { gap: 0, align: 'center' }),
        {
          id: 'dux_pack_clock',
          padding: 11,
          onTap: function () {
            state.set('dashTab', 'overview');
            actions.dispatch('surface.toggle', { surfaceId: 'dux_shell.dash' });
          },
          contextMenu: barMenu
        },
        P
      );
    }
    if (id === 'weather') {
      if (!weather.available) return null;
      return T.barPill(
        ui.row([
          ui.icon(weather.iconName || 'sun.max.fill', { fontSize: 13.5, colorRole: P.primary }),
          ui.text((weather.tempDisplay !== undefined ? weather.tempDisplay : weather.tempC) + (weather.unitSymbol || '°C'), {
            fontSize: 12, fontWeight: 'semibold', tabularFigures: true, colorRole: P.text
          })
        ], { gap: 5, align: 'center' }),
        {
          id: 'dux_pack_weather_pill',
          padding: 9,
          onTap: function () {
            state.set('dashTab', 'weather');
            actions.dispatch('surface.toggle', { surfaceId: 'dux_shell.dash' });
          }
        },
        P
      );
    }
    if (id === 'notepad') {
      return T.barPill(T.notepadIcon(13.5, P.text), {
        id: 'dux_pack_notepad_btn',
        circular: true,
        onTap: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.notepad' } }
      }, P);
    }
    if (id === 'systemTray') {
      return T.barPill(
        ui.atom('tray.fold_bar', { horizontal: true, color: true }),
        { id: 'dux_pack_tray', padding: 6 },
        P
      );
    }
    if (id === 'clipboard') {
      return T.barPill(T.clipboardIcon(13.5, P.text), {
        id: 'dux_pack_clipboard_btn',
        circular: true,
        onTap: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.clipboard' } }
      }, P);
    }
    if (id === 'cpuUsage') {
      return T.barPill(
        ui.row([
          T.cpuIcon(13, cpuPct >= 80 ? P.error : P.primary),
          ui.text(cpuPct + '%', { fontSize: 11.5, fontWeight: 'semibold', tabularFigures: true, colorRole: P.text })
        ], { gap: 4, align: 'center' }),
        { id: 'dux_pack_cpu_btn', padding: 8, onTap: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.sysmon' } } },
        P
      );
    }
    if (id === 'memUsage') {
      return T.barPill(
        ui.row([
          T.ramIcon(13.5, ramPct >= 80 ? P.warning : P.primary),
          ui.text(ramPct + '%', { fontSize: 11.5, fontWeight: 'semibold', tabularFigures: true, colorRole: P.text })
        ], { gap: 4, align: 'center' }),
        { id: 'dux_pack_ram_btn', padding: 8, onTap: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.sysmon' } } },
        P
      );
    }
    if (id === 'notificationButton') {
      return T.barPill(
        ui.row([
          ui.icon(dnd ? 'bell.slash' : 'bell', { fontSize: 13.5, colorRole: dnd ? P.textMuted : (unread > 0 ? P.primary : P.text) }),
          unread > 0
            ? ui.card([
                ui.text(String(unread), { fontSize: 9.5, fontWeight: 'bold', colorRole: P.onError, tabularFigures: true })
              ], {
                height: 15, width: unread >= 10 ? 20 : 15, radius: 7.5, cornerRadii: [7.5, 7.5, 7.5, 7.5],
                bgRole: P.error, padding: 0, align: 'center', borderWidth: 0,
                atomOptions: { exactRadius: true, bleed: true }
              })
            : null
        ], { gap: 4, align: 'center' }),
        {
          id: 'dux_pack_notif_btn',
          circular: unread === 0,
          padding: unread > 0 ? 7 : 0,
          onTap: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.notifications' } },
          onSecondaryTap: 'notifications.toggle_dnd'
        },
        P
      );
    }
    if (id === 'battery') {
      return T.barPill(
        T.batteryMeterPill(batPct, bat.charging === true, P),
        { id: 'dux_pack_battery_btn', padding: 8, onTap: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.battery' } } },
        P
      );
    }
    if (id === 'controlCenterButton') {
      return T.barPill(
        ui.row([
          ui.icon(wifiOn ? 'wifi' : 'wifi.slash', { fontSize: 13, colorRole: wifiOn ? P.primary : P.textMuted }),
          ui.icon('bluetooth', { fontSize: 13, colorRole: btOn ? P.primary : P.textMuted }),
          ui.icon(muted ? 'speaker.slash' : 'speaker.wave.3.fill', { fontSize: 13, colorRole: muted ? P.error : P.text })
        ], { gap: 7, align: 'center' }),
        {
          id: 'dux_pack_cc_btn',
          padding: 9,
          onTap: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.control_center' } },
          onSecondaryTap: 'audio.toggle_mute',
          onScrollUp: { id: 'audio.adjust_volume', params: { delta: 5 } },
          onScrollDown: { id: 'audio.adjust_volume', params: { delta: -5 } }
        },
        P
      );
    }
    if (id === 'powerMenuButton') {
      return T.barPill(
        ui.icon('power.circle', { fontSize: 14, colorRole: P.error }),
        { id: 'dux_pack_power_btn', circular: true, onTap: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.power' } } },
        P
      );
    }
    return null;
  }

  var layout = BarEditor.getBarLayout();
  var leftPills = layout.left.map(renderWidget).filter(Boolean);
  var centerPills = layout.center.map(renderWidget).filter(Boolean);
  var rightPills = layout.right.map(renderWidget).filter(Boolean);

  var gap = Number((opts && opts.pillGap) || 6);
  var solidBar = String(storage.get('barStyleOverride', (opts && opts.barStyle) || 'pills') || 'pills') === 'solid';

  var barStrip = ui.stack([
    ui.row([
      ui.spacer({ width: 8 }),
      ui.row(leftPills, { gap: gap, align: 'center' }),
      ui.spacer(1),
      ui.row(rightPills, { gap: gap, align: 'center' }),
      ui.spacer({ width: 8 })
    ], { gap: 0, align: 'center' }),
    ui.row(centerPills, { gap: gap, align: 'center' })
  ], { align: 'center' });

  var rootNode = solidBar
    ? ui.card([barStrip], {
        id: 'dux_pack_solid_bar',
        height: 38,
        radius: 0,
        cornerRadii: [0, 0, 0, 0],
        padding: 0,
        gap: 0,
        align: 'center',
        bgRole: P.barBg,
        borderWidth: 0,
        atomOptions: { exactRadius: true, bleed: true }
      })
    : ui.column([
        ui.spacer({ height: 6 }),
        barStrip
      ], { gap: 0, align: 'stretch' });

  return ui.surface({
    id: 'dux_shell.topbar',
    slot: 'primaryBar',
    role: 'bar',
    enabled: true,
    layer: 'aboveWindows',
    outputs: { scope: 'all' },
    placement: {
      mode: 'edge',
      edge: 'top',
      order: 0,
      thickness: solidBar ? 38 : 40,
      lengthMode: 'full',
      align: 'center'
    },
    lifecycle: {
      reserveWorkArea: true,
      autoHide: 'never',
      hideOnFullscreen: true,
      showInOverview: true,
      showOnDesktop: true
    },
    chrome: {
      material: 'frameless',
      cornerRadius: 0,
      padding: 0,
      motion: 'subtle'
    },
    root: rootNode
  });
}

module.exports = {
  buildTopBarSurface: buildTopBarSurface
};
