/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var T = require('./theme.js');
var Toast = require('./toast.js');

var ALL_TILES = [
  'wifi', 'bluetooth', 'audioOutput', 'audioInput',
  'airplaneMode', 'diskUsage', 'doNotDisturb', 'idleInhibitor',
  'nightMode', 'darkMode', 'battery', 'vpn', 'screenshot'
];

// Exact default order from Common/settings/SettingsSpec.js:697-755
var DEFAULT_TILES = [
  'wifi', 'bluetooth', 'audioOutput', 'audioInput',
  'airplaneMode', 'diskUsage', 'doNotDisturb', 'idleInhibitor',
  'nightMode', 'darkMode'
];

function getVisibleTiles() {
  var saved = storage.get('ccTiles', null);
  if (Array.isArray(saved) && saved.length >= 2) return saved;
  return DEFAULT_TILES.slice();
}

function openDetailPage(sec) {
  var cur = String(state.get('ccDetailPage', '') || '');
  state.set('ccDetailPage', cur === sec ? '' : sec);
}

function closeDetailPage() {
  state.set('ccDetailPage', '');
}

function setPage(p) {
  state.set('ccPage', p);
  state.set('ccDetailPage', '');
}

function moveTile(idx, delta) {
  var list = getVisibleTiles().slice();
  var next = idx + delta;
  if (next < 0 || next >= list.length) return;
  var item = list.splice(idx, 1)[0];
  list.splice(next, 0, item);
  storage.set('ccTiles', list);
}

function hideTile(idx) {
  var list = getVisibleTiles().slice();
  if (list.length <= 2) return;
  list.splice(idx, 1);
  storage.set('ccTiles', list);
}

function addTile(id) {
  var list = getVisibleTiles().slice();
  if (list.indexOf(id) >= 0) return;
  list.push(id);
  storage.set('ccTiles', list);
}

function clampPct(v, fallback) {
  var n = Number(v);
  return isFinite(n) ? Math.max(0, Math.min(100, Math.round(n))) : fallback;
}

/**
 * Small circular action button (w:1, small:true) matching DActionButton in ControlCenterContent.qml.
 * Pure tonal M3 surface (borderWidth: 0).
 */
function buildSmallActionBtn(id, iconName, active, onTap, P, iconColorOverride) {
  var r = active ? 15 : 23;
  return ui.card([
    ui.icon(iconName, {
      fontSize: 17,
      colorRole: iconColorOverride || (active ? P.ccTileActiveText : P.text)
    })
  ], {
    id: id,
    width: 46,
    height: 46,
    radius: r,
    cornerRadii: [r, r, r, r],
    padding: 0,
    align: 'center',
    bgRole: active ? P.ccTileActiveBg : P.ccPillInactiveBg,
    borderWidth: 0,
    stateStyles: T.tileStates(P, active),
    animate: { durationMs: 180, curve: 'fastSpatial' },
    atomOptions: { exactRadius: true, ripple: true, bleed: true },
    onTap: onTap
  });
}

/**
 * Exact 1:1 Dux CcTile (Modules/ControlCenter/Widgets/CcTile.qml):
 * - Height 64px (CcMetrics.baseTileHeight), borderWidth 0 (pure M3 tonal hierarchy).
 * - hasIconBox (wifi/bluetooth/audioOutput/audioInput/diskUsage/battery):
 *   body stays ccPillInactiveBg; left 46x46 iconBox turns primary & morphs radius 23->14.
 *   No redundant chevron arrow; tapping iconBox toggles, tapping body opens Detail Page!
 * - Pure toggle (airplaneMode/doNotDisturb/idleInhibitor/nightMode/darkMode):
 *   entire body turns primary & morphs radius 32->22 when active.
 */
function buildCcTile(cfg, P) {
  var active = cfg.active === true;
  var hasIconBox = cfg.hasIconBox === true;
  var bodyActive = active && !hasIconBox;
  var editMode = cfg.editMode === true;

  var bodyR = active ? 22 : 32;
  var boxR = active ? 14 : 23;

  var iconFg = hasIconBox
    ? (active ? P.ccTileActiveText : P.text)
    : (bodyActive ? P.ccTileActiveText : P.text);

  var iconEl = cfg.iconNode
    ? cfg.iconNode(iconFg)
    : ui.icon(cfg.icon, { fontSize: 17, colorRole: iconFg });

  var leadingIcon = hasIconBox
    ? ui.card([iconEl], {
        id: 'cc_icon_' + cfg.id,
        width: 46,
        height: 46,
        radius: boxR,
        cornerRadii: [boxR, boxR, boxR, boxR],
        padding: 0,
        align: 'center',
        bgRole: active ? P.ccTileActiveBg : P.ccIconBoxInactiveBg,
        animate: { durationMs: 180, curve: 'fastSpatial' },
        atomOptions: { exactRadius: true, ripple: true, bleed: true },
        onTap: cfg.onToggle
      })
    : ui.card([iconEl], {
        id: 'cc_icon_' + cfg.id,
        width: 38,
        height: 38,
        radius: 19,
        cornerRadii: [19, 19, 19, 19],
        padding: 0,
        align: 'center',
        bgRole: 'none',
        atomOptions: { exactRadius: true, bleed: true }
      });

  var labelCol = ui.column([
    ui.text(cfg.title, {
      fontSize: 13.5,
      fontWeight: 'semibold',
      colorRole: bodyActive ? P.ccTileActiveText : P.text,
      maxLines: 1
    }),
    ui.text(cfg.subtitle, {
      fontSize: 11.5,
      colorRole: bodyActive ? T.withAlpha(P.ccTileActiveText, 0.82) : P.textMuted,
      maxLines: 1
    })
  ], { flex: 1, gap: 1, align: 'start' });

  var editControls = editMode
    ? ui.row([
        ui.button({
          icon: 'chevron.left',
          padding: 3,
          radius: 8,
          bgRole: P.ccIconBoxInactiveBg,
          colorRole: P.text,
          onTap: cfg.onMoveLeft
        }),
        ui.button({
          icon: 'chevron.right',
          padding: 3,
          radius: 8,
          bgRole: P.ccIconBoxInactiveBg,
          colorRole: P.text,
          onTap: cfg.onMoveRight
        }),
        ui.button({
          icon: 'xmark',
          padding: 3,
          radius: 8,
          bgRole: P.errorContainer,
          colorRole: P.error,
          onTap: cfg.onHide
        })
      ], { gap: 3, align: 'center' })
    : null;

  return ui.card([
    ui.row([
      ui.spacer({ width: hasIconBox ? 9 : 12, height: 1 }),
      leadingIcon,
      ui.spacer({ width: hasIconBox ? 11 : 6, height: 1 }),
      labelCol,
      editControls,
      ui.spacer({ width: 12, height: 1 })
    ], { gap: 0, align: 'center' })
  ], {
    id: 'cc_tile_' + cfg.id,
    flex: 1,
    height: 64,
    radius: bodyR,
    cornerRadii: [bodyR, bodyR, bodyR, bodyR],
    padding: 0,
    gap: 0,
    align: 'center',
    bgRole: bodyActive ? P.ccTileActiveBg : P.ccPillInactiveBg,
    borderWidth: 0,
    stateStyles: T.tileStates(P, bodyActive),
    animate: { durationMs: 180, curve: 'fastSpatial' },
    atomOptions: { exactRadius: true, ripple: true, bleed: true },
    onTap: editMode ? undefined : (hasIconBox && cfg.onOpenDetail ? cfg.onOpenDetail : cfg.onToggle)
  });
}

/**
 * Exact 1:1 Dux CcSliderRow (Modules/ControlCenter/Widgets/CcSliderRow.qml):
 * On compact 1-row sliders, Dux shows ONLY the circular 44px DActionButton
 * directly beside the full-width 24px M3 Expressive segmented thick slider
 * (NO percent label or chevron squeezing the track).
 */
function buildSliderRow(cfg, P) {
  return ui.row([
    ui.card([
      ui.icon(cfg.icon, { fontSize: 17, colorRole: cfg.iconColor || P.text })
    ], {
      id: cfg.id + '_btn',
      width: 44,
      height: 44,
      radius: 22,
      cornerRadii: [22, 22, 22, 22],
      padding: 0,
      align: 'center',
      bgRole: cfg.alert ? P.errorContainer : P.ccPillInactiveBg,
      borderWidth: 0,
      stateStyles: T.tileStates(P, false),
      atomOptions: { exactRadius: true, ripple: true, bleed: true },
      onTap: cfg.onIconTap
    }),
    ui.slider({
      valueExpr: String(cfg.value),
      maxValue: 100,
      barStyle: 'm3Expressive',
      atomOptions: { style: 'm3Expressive' },
      height: 24,
      colorRole: cfg.alert ? P.error : P.primary,
      bgRole: P.surfaceContainerHighest,
      flex: 1,
      onChanged: cfg.onChanged
    })
  ], { flex: 1, gap: 8, align: 'center' });
}

/**
 * Exact 1:1 Dux In-Place Detail Page (Modules/ControlCenter/Components/CcDetailBand.qml):
 * Clean header with circular "<" Back button + large title + contextual action,
 * followed by full-height detail content replacing the tile grid.
 */
function buildDetailPage(section, bus, P) {
  var net = (bus.network && bus.network.wifi) || {};
  var bt = bus.bluetooth || {};
  var audio = bus.audio || {};
  var tel = bus.telemetry || {};
  var wins = bus.windows || {};
  var bat = bus.battery || {};
  var pwr = bus.power || {};
  var disp = bus.display || {};

  var title = '详情';
  var headerRight = null;
  var bodyNodes = [];

  if (section === 'wifi') {
    title = 'Wi-Fi 网络';
    headerRight = ui.button('扫描', {
      fontSize: 11.5, padding: 6, radius: 12, bgRole: P.secondaryContainer, colorRole: P.onSecondaryContainer,
      onTap: 'network.wifi_scan'
    });
    var aps = Array.isArray(net.networks) ? net.networks.slice(0, 8) : [];
    for (var i = 0; i < aps.length; i++) {
      var ap = aps[i];
      bodyNodes.push(
        T.bentoCard([
          ui.row([
            ui.icon(ap.secured ? 'lock.fill' : 'wifi', { fontSize: 15, colorRole: ap.active ? P.primary : P.textMuted }),
            ui.column([
              ui.text(T.trunc(ap.ssid || '(hidden)', 28), { fontSize: 13, fontWeight: ap.active ? 'semibold' : 'medium', colorRole: ap.active ? P.primary : P.text }),
              ui.text((ap.active ? '已连接  ' : '') + '信号 ' + String(ap.strength || 0) + '%', { fontSize: 11, colorRole: P.textMuted })
            ], { gap: 1, align: 'start', flex: 1 }),
            ui.button(ap.active ? '断开' : '连接', {
              fontSize: 11.5, padding: 6, radius: 12,
              bgRole: ap.active ? P.errorContainer : P.primaryContainer,
              colorRole: ap.active ? P.error : P.onPrimaryContainer,
              onTap: ap.active ? 'network.wifi_disconnect' : { id: 'network.wifi_connect', params: { ssid: ap.ssid } }
            })
          ], { gap: 10, align: 'center' })
        ], { radius: 16, padding: 11, bgRole: P.ccPillInactiveBg }, P)
      );
    }
    if (aps.length === 0) {
      bodyNodes.push(ui.text('暂无可连接无线网络，点击右上角扫描刷新', { fontSize: 12, colorRole: P.textMuted }));
    }
  } else if (section === 'bluetooth') {
    title = '蓝牙设备';
    headerRight = ui.button(bt.discovering ? '扫描中…' : '扫描', {
      fontSize: 11.5, padding: 6, radius: 12, bgRole: P.secondaryContainer, colorRole: P.onSecondaryContainer,
      onTap: 'bluetooth.scan'
    });
    var devs = Array.isArray(bt.devices) ? bt.devices.slice(0, 8) : [];
    for (var b = 0; b < devs.length; b++) {
      var dev = devs[b];
      bodyNodes.push(
        T.bentoCard([
          ui.row([
            ui.icon('bluetooth', { fontSize: 15, colorRole: dev.connected ? P.primary : P.textMuted }),
            ui.text(T.trunc(dev.name || dev.address, 28), { fontSize: 13, fontWeight: dev.connected ? 'semibold' : 'medium', colorRole: P.text, flex: 1 }),
            ui.button(dev.connected ? '断开' : '连接', {
              fontSize: 11.5, padding: 6, radius: 12,
              bgRole: dev.connected ? P.errorContainer : P.primaryContainer,
              colorRole: dev.connected ? P.error : P.onPrimaryContainer,
              onTap: { id: dev.connected ? 'bluetooth.disconnect' : 'bluetooth.connect', params: { address: dev.address } }
            })
          ], { gap: 10, align: 'center' })
        ], { radius: 16, padding: 11, bgRole: P.ccPillInactiveBg }, P)
      );
    }
    if (devs.length === 0) {
      bodyNodes.push(ui.text('暂未发现已配对蓝牙设备', { fontSize: 12, colorRole: P.textMuted }));
    }
  } else if (section === 'audioOutput') {
    title = '音频输出';
    var outs = Array.isArray(audio.outputs) ? audio.outputs.slice(0, 6) : [];
    for (var o = 0; o < outs.length; o++) {
      var od = outs[o];
      bodyNodes.push(
        T.bentoCard([
          ui.row([
            ui.icon(od.active ? 'checkmark.circle.fill' : 'speaker.wave.3.fill', { fontSize: 16, colorRole: od.active ? P.onSecondaryContainer : P.textMuted }),
            ui.text(T.trunc(od.description || od.name, 38), { fontSize: 13, fontWeight: od.active ? 'semibold' : 'medium', colorRole: od.active ? P.onSecondaryContainer : P.text, flex: 1 })
          ], { gap: 10, align: 'center' })
        ], {
          radius: 16, padding: 12, bgRole: od.active ? P.secondaryContainer : P.ccPillInactiveBg,
          onTap: { id: 'audio.select_output', params: { id: od.id } }
        }, P)
      );
    }
  } else if (section === 'audioInput') {
    title = '音频输入';
    var mic = audio.mic || {};
    var micVol = clampPct(mic.volume, 0);
    bodyNodes.push(
      T.bentoCard([
        ui.row([
          ui.text('麦克风增益', { fontSize: 13, fontWeight: 'semibold', colorRole: P.text, flex: 1 }),
          ui.text(micVol + '%', { fontSize: 12.5, fontWeight: 'semibold', tabularFigures: true, colorRole: P.primary })
        ], { gap: 8, align: 'center' }),
        ui.slider({
          valueExpr: String(micVol),
          maxValue: 100,
          barStyle: 'm3Expressive',
          atomOptions: { style: 'm3Expressive' },
          height: 24,
          colorRole: mic.muted ? P.error : P.primary,
          bgRole: P.surfaceContainerHighest,
          onChanged: { id: 'audio.mic_set_volume' }
        })
      ], { radius: 16, padding: 13, gap: 10, bgRole: P.ccPillInactiveBg }, P)
    );
    var ins = Array.isArray(audio.inputs) ? audio.inputs.slice(0, 5) : [];
    for (var m = 0; m < ins.length; m++) {
      var idv = ins[m];
      bodyNodes.push(
        T.bentoCard([
          ui.row([
            ui.icon(idv.active ? 'checkmark.circle.fill' : 'speaker', { fontSize: 15, colorRole: idv.active ? P.onSecondaryContainer : P.textMuted }),
            ui.text(T.trunc(idv.description || idv.name, 36), { fontSize: 13, fontWeight: idv.active ? 'semibold' : 'medium', colorRole: idv.active ? P.onSecondaryContainer : P.text, flex: 1 })
          ], { gap: 10, align: 'center' })
        ], {
          radius: 16, padding: 12, bgRole: idv.active ? P.secondaryContainer : P.ccPillInactiveBg,
          onTap: { id: 'audio.select_input', params: { id: idv.id } }
        }, P)
      );
    }
  } else if (section === 'diskUsage') {
    title = '磁盘空间';
    var disks = Array.isArray(tel.disks) ? tel.disks.slice(0, 6) : [];
    for (var d = 0; d < disks.length; d++) {
      var dk = disks[d];
      var pct = Math.round(Number(dk.usedPercent || 0));
      var col = pct >= 90 ? P.error : (pct >= 75 ? P.warning : P.primary);
      bodyNodes.push(
        T.bentoCard([
          ui.row([
            T.diskIcon(16, col),
            ui.text(String(dk.mountPoint || '/'), { fontSize: 13, fontWeight: 'semibold', colorRole: P.text, flex: 1 }),
            ui.text(pct + '%', { fontSize: 12.5, fontWeight: 'bold', tabularFigures: true, colorRole: col })
          ], { gap: 8, align: 'center' }),
          ui.bar({ valueExpr: String(pct), maxValue: 100, height: 8, colorRole: col })
        ], { radius: 16, padding: 12, gap: 7, bgRole: P.ccPillInactiveBg }, P)
      );
    }
  } else if (section === 'runningApps') {
    title = '运行中的窗口';
    var allW = Array.isArray(wins.items) ? wins.items.slice(0, 8) : (Array.isArray(wins.list) ? wins.list.slice(0, 8) : []);
    for (var w = 0; w < allW.length; w++) {
      var win = allW[w];
      bodyNodes.push(
        T.bentoCard([
          ui.row([
            ui.atom('app.icon', { appId: String(win.appId || ''), size: 20 }),
            ui.text(T.trunc(win.title || win.appName || win.appId || 'Window', 28), {
              fontSize: 13, fontWeight: win.active || win.focused ? 'semibold' : 'medium',
              colorRole: win.active || win.focused ? P.primary : P.text, flex: 1
            }),
            ui.button('聚焦', {
              fontSize: 11.5, padding: 6, radius: 11, bgRole: P.secondaryContainer, colorRole: P.onSecondaryContainer,
              onTap: { id: 'window.focus', params: { id: win.id } }
            }),
            ui.button({
              icon: 'xmark', padding: 6, radius: 11, bgRole: P.errorContainer, colorRole: P.error,
              onTap: { id: 'window.close', params: { id: win.id } }
            })
          ], { gap: 8, align: 'center' })
        ], { radius: 16, padding: 10, bgRole: P.ccPillInactiveBg }, P)
      );
    }
  } else if (section === 'brightness') {
    title = '显示器亮度';
    var bPct = clampPct(disp.brightness, 70);
    bodyNodes.push(
      T.bentoCard([
        ui.row([
          ui.text('当前亮度', { fontSize: 13, fontWeight: 'semibold', colorRole: P.text, flex: 1 }),
          ui.text(bPct + '%', { fontSize: 14, fontWeight: 'bold', tabularFigures: true, colorRole: P.primary })
        ], { gap: 8, align: 'center' }),
        ui.slider({
          valueExpr: String(bPct),
          maxValue: 100,
          barStyle: 'm3Expressive',
          atomOptions: { style: 'm3Expressive' },
          height: 26,
          colorRole: P.primary,
          bgRole: P.surfaceContainerHighest,
          onChanged: { id: 'display.set_brightness' }
        }),
        ui.row(
          [20, 40, 60, 80, 100].map(function (v) {
            var isCur = Math.abs(bPct - v) <= 5;
            return ui.button(v + '%', {
              flex: 1, fontSize: 11.5, padding: 7, radius: 12,
              bgRole: isCur ? P.primary : P.surfaceContainerHighest,
              colorRole: isCur ? P.onPrimary : P.text,
              onTap: { id: 'display.set_brightness', params: { value: v } }
            });
          }),
          { gap: 6, align: 'center' }
        )
      ], { radius: 18, padding: 14, gap: 12, bgRole: P.ccPillInactiveBg }, P)
    );
  } else if (section === 'battery') {
    title = '电源与电池';
    var profs = [
      { id: 'power-saver', zh: '省电' },
      { id: 'balanced', zh: '平衡' },
      { id: 'performance', zh: '性能' }
    ];
    bodyNodes.push(
      T.bentoCard([
        ui.row([
          ui.text('当前电量', { fontSize: 13, fontWeight: 'semibold', colorRole: P.text, flex: 1 }),
          ui.text(Math.round(Number(bat.percent || 0)) + '%', { fontSize: 14, fontWeight: 'bold', tabularFigures: true, colorRole: P.primary })
        ], { gap: 8, align: 'center' }),
        ui.bar({ valueExpr: String(Math.round(Number(bat.percent || 0))), maxValue: 100, height: 10, colorRole: P.primary }),
        ui.row(
          profs.map(function (pr) {
            var activeP = String(pwr.profile || '') === pr.id;
            return ui.button(pr.zh, {
              flex: 1, fontSize: 12, padding: 8, radius: 14,
              bgRole: activeP ? P.primary : P.surfaceContainerHighest,
              colorRole: activeP ? P.onPrimary : P.text,
              onTap: { id: 'power.set_profile', params: { profile: pr.id } }
            });
          }),
          { gap: 6, align: 'center' }
        )
      ], { radius: 18, padding: 14, gap: 12, bgRole: P.ccPillInactiveBg }, P)
    );
  }

  return ui.column([
    ui.row([
      ui.card([
        ui.icon('chevron.left', { fontSize: 15, colorRole: P.text })
      ], {
        width: 38, height: 38, radius: 19, cornerRadii: [19, 19, 19, 19], padding: 0, align: 'center',
        bgRole: P.ccPillInactiveBg, borderWidth: 0, stateStyles: T.tileStates(P, false),
        atomOptions: { exactRadius: true, ripple: true, bleed: true },
        onTap: closeDetailPage
      }),
      ui.text(title, { fontSize: 16, fontWeight: 'semibold', colorRole: P.text, flex: 1 }),
      headerRight
    ], { gap: 10, align: 'center' }),
    ui.scroll(bodyNodes, { gap: 7, maxHeight: 460, align: 'stretch' })
  ], { gap: 10, align: 'stretch' });
}

/**
 * Exact 1:1 Dux ControlCenterPopout (Common/settings/SettingsSpec.js:639-775 +
 * CcMetrics.qml sheetWidthFor(7) = 520px + CcTile.qml + CcSliderRow.qml).
 */
function buildControlCenterSurface(ctx, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var bus = ctx.busData || {};
  var net = (bus.network && bus.network.wifi) || {};
  var bt = bus.bluetooth || {};
  var audio = bus.audio || {};
  var disp = bus.display || {};
  var nl = bus.nightLight || {};
  var notif = bus.notifications || {};
  var pwr = bus.power || {};
  var bat = bus.battery || {};
  var tel = bus.telemetry || {};
  var wins = bus.windows || {};
  var media = bus.media || {};

  var pageIdx = Number(state.get('ccPage', 0) || 0) === 1 ? 1 : 0;
  var editMode = state.get('ccEdit', false) === true;
  var detailPage = String(state.get('ccDetailPage', '') || '');
  var visibleTiles = getVisibleTiles();

  var brightPct = clampPct(disp.brightness, 70);
  var volPct = clampPct(audio.volume, 50);
  var muted = audio.muted === true;
  var winList = Array.isArray(wins.items) ? wins.items : (Array.isArray(wins.list) ? wins.list : []);
  var winCount = winList.length;

  var hostInfo = tel.host || {};
  var userName = String(hostInfo.user || 'xinyang');
  var hostLine = String(hostInfo.hostname || 'sheng') + (hostInfo.uptime ? '  ' + hostInfo.uptime : '');

  // If a Detail Page is open, replace the grid cleanly (matching ControlCenterContent.qml)
  if (detailPage) {
    return ui.surface({
      id: 'dux_shell.control_center',
      slot: 'controlCenter',
      role: 'panel',
      enabled: true,
      layer: 'overlay',
      outputs: { scope: 'active' },
      placement: {
        mode: 'anchor',
        anchor: 'topTrailing',
        width: 520,
        maxHeight: 720,
        insets: { top: 6, right: 8, bottom: 14, left: 12 }
      },
      lifecycle: { reserveWorkArea: false, dismissOnOutsideTap: true, hideOnFullscreen: true },
      chrome: { material: 'frameless', cornerRadius: 24, padding: 0, motion: 'subtle' },
      config: { exclusiveGroup: 'primary' },
      root: T.popoutShell([
        buildDetailPage(detailPage, bus, P)
      ], {
        id: 'dux_pack_cc_shell',
        radius: 24,
        padding: 14,
        gap: 10,
        animate: { entrance: 'springPop', durationMs: 200, curve: 'defaultSpatial' }
      }, P)
    });
  }

  // Row 1: UserTile (w:4, background:false) + settings(1) + lock(1) + power(1)
  var headerRow = ui.row([
    ui.row([
      ui.card([
        ui.text(userName.slice(0, 1).toUpperCase(), {
          fontSize: 17, fontWeight: 'bold', colorRole: P.onPrimaryContainer
        })
      ], {
        width: 46, height: 46, radius: 23, cornerRadii: [23, 23, 23, 23], padding: 0, align: 'center',
        bgRole: P.primaryContainer, atomOptions: { exactRadius: true, bleed: true }
      }),
      ui.column([
        ui.text(userName, { fontSize: 15, fontWeight: 'semibold', colorRole: P.text, maxLines: 1 }),
        ui.text(hostLine, { fontSize: 11.5, colorRole: P.textMuted, maxLines: 1 })
      ], { gap: 2, align: 'start', flex: 1 })
    ], { flex: 1, gap: 10, align: 'center' }),
    buildSmallActionBtn('cc_btn_settings', 'gear', false, { id: 'surface.toggle', params: { surfaceId: 'dux_shell.settings' } }, P),
    buildSmallActionBtn('cc_btn_lock', 'lock', false, 'power.lock', P),
    buildSmallActionBtn('cc_btn_power', 'power.circle', false, { id: 'surface.toggle', params: { surfaceId: 'dux_shell.power' } }, P, P.error)
  ], { gap: 8, align: 'center' });

  // Row 2: Side-by-side clean CcSliderRow (brightness + volume, NO squeezed %/chevron)
  var slidersRow = ui.row([
    buildSliderRow({
      id: 'cc_bright_slider',
      icon: 'sun.max.fill',
      iconColor: P.primary,
      value: brightPct,
      onIconTap: function () { openDetailPage('brightness'); },
      onChanged: { id: 'display.set_brightness' }
    }, P),
    buildSliderRow({
      id: 'cc_vol_slider',
      icon: muted ? 'speaker.slash' : 'speaker.wave.3.fill',
      iconColor: muted ? P.error : P.primary,
      alert: muted,
      value: volPct,
      onIconTap: 'audio.toggle_mute',
      onChanged: { id: 'audio.set_volume' }
    }, P)
  ], { gap: 12, align: 'center' });

  function makeTileSpec(id, idx) {
    var common = {
      id: id,
      editMode: editMode,
      onMoveLeft: function () { moveTile(idx, -1); },
      onMoveRight: function () { moveTile(idx, 1); },
      onHide: function () { hideTile(idx); }
    };
    if (id === 'wifi') {
      return Object.assign(common, {
        icon: net.enabled ? 'wifi' : 'wifi.slash',
        title: net.enabled && net.ssid ? T.trunc(net.ssid, 16) : 'Wi-Fi',
        subtitle: net.enabled ? (net.ssid ? '已连接' : '未连接') : '已关闭',
        active: net.enabled === true,
        hasIconBox: true,
        onToggle: 'network.wifi_toggle',
        onOpenDetail: function () { openDetailPage('wifi'); }
      });
    }
    if (id === 'bluetooth') {
      return Object.assign(common, {
        icon: 'bluetooth',
        title: '蓝牙',
        subtitle: bt.powered ? (bt.summary || '已开启') : '已关闭',
        active: bt.powered === true,
        hasIconBox: true,
        onToggle: 'bluetooth.toggle',
        onOpenDetail: function () { openDetailPage('bluetooth'); }
      });
    }
    if (id === 'audioOutput') {
      var outDesc = audio.activeOutput ? (audio.activeOutput.description || audio.activeOutput.name) : (volPct + '%');
      return Object.assign(common, {
        icon: muted ? 'speaker.slash' : 'speaker.wave.3.fill',
        title: '音频输出',
        subtitle: T.trunc(outDesc, 18),
        active: !muted,
        hasIconBox: true,
        onToggle: 'audio.toggle_mute',
        onOpenDetail: function () { openDetailPage('audioOutput'); }
      });
    }
    if (id === 'audioInput') {
      var mic = audio.mic || {};
      var inDesc = mic.muted ? '已静音' : (mic.activeInput ? mic.activeInput.description : clampPct(mic.volume, 0) + '%');
      return Object.assign(common, {
        icon: mic.muted ? 'speaker.slash' : 'speaker',
        title: '音频输入',
        subtitle: T.trunc(inDesc, 18),
        active: mic.muted !== true,
        hasIconBox: true,
        onToggle: 'audio.mic_toggle_mute',
        onOpenDetail: function () { openDetailPage('audioInput'); }
      });
    }
    if (id === 'airplaneMode') {
      return Object.assign(common, {
        icon: 'airplane',
        title: '飞行模式',
        subtitle: !net.enabled && !bt.powered ? '无线已断开' : '已关闭',
        active: !net.enabled && !bt.powered,
        hasIconBox: false,
        onToggle: 'network.airplane_toggle'
      });
    }
    if (id === 'diskUsage') {
      var rPct = tel.rootDisk ? Math.round(Number(tel.rootDisk.usedPercent || 0)) : 0;
      return Object.assign(common, {
        icon: 'internaldrive',
        iconNode: function (col) { return T.diskIcon(16, col); },
        title: '磁盘空间',
        subtitle: '/  ' + rPct + '%',
        active: false,
        hasIconBox: true,
        onToggle: function () { openDetailPage('diskUsage'); },
        onOpenDetail: function () { openDetailPage('diskUsage'); }
      });
    }
    if (id === 'doNotDisturb') {
      return Object.assign(common, {
        icon: notif.dnd ? 'bell.slash' : 'bell',
        title: '勿扰模式',
        subtitle: notif.dnd ? '通知已静音' : '已关闭',
        active: notif.dnd === true,
        hasIconBox: false,
        onToggle: function () {
          actions.dispatch('notifications.toggle_dnd');
          Toast.showToast(notif.dnd ? '已关闭勿扰模式' : '已开启勿扰模式', 'info');
        }
      });
    }
    if (id === 'idleInhibitor') {
      return Object.assign(common, {
        icon: 'bolt.fill',
        title: '保持唤醒',
        subtitle: pwr.caffeineActive ? '已开启' : '已关闭',
        active: pwr.caffeineActive === true,
        hasIconBox: false,
        onToggle: 'power.caffeine_toggle'
      });
    }
    if (id === 'nightMode') {
      return Object.assign(common, {
        icon: 'moon',
        title: '夜览护眼',
        subtitle: nl.enabled ? Math.round(Number(nl.kelvin || 4000)) + 'K' : '已关闭',
        active: nl.enabled === true,
        hasIconBox: false,
        onToggle: 'display.toggle_night_light'
      });
    }
    if (id === 'battery') {
      return Object.assign(common, {
        icon: bat.charging ? 'bolt.fill' : 'battery.75',
        title: '电源模式',
        subtitle: Math.round(Number(bat.percent || 0)) + '%',
        active: false,
        hasIconBox: true,
        onToggle: function () { openDetailPage('battery'); },
        onOpenDetail: function () { openDetailPage('battery'); }
      });
    }
    if (id === 'vpn') {
      var vpn = bus.vpn || {};
      return Object.assign(common, {
        icon: 'lock.shield.fill',
        title: 'VPN',
        subtitle: vpn.connected ? (vpn.activeName || '已连接') : '未连接',
        active: vpn.connected === true,
        hasIconBox: false,
        onToggle: 'vpn.toggle'
      });
    }
    if (id === 'screenshot') {
      return Object.assign(common, {
        icon: 'camera',
        title: '区域截屏',
        subtitle: '框选复制',
        active: false,
        hasIconBox: false,
        onToggle: 'capture.region'
      });
    }
    return Object.assign(common, {
      icon: P.isDark ? 'moon' : 'sun.max.fill',
      title: '深色外观',
      subtitle: P.isDark ? '深色主题' : '浅色主题',
      active: P.isDark,
      hasIconBox: false,
      onToggle: function () {
        state.set('duxColorScheme', P.isDark ? 'light' : 'dark');
        actions.dispatch('display.toggle_dark_mode');
      }
    });
  }

  var pageContent;
  if (pageIdx === 0) {
    var tileRows = [];
    for (var i = 0; i < visibleTiles.length; i += 2) {
      var leftId = visibleTiles[i];
      var rightId = i + 1 < visibleTiles.length ? visibleTiles[i + 1] : null;
      tileRows.push(
        ui.row([
          buildCcTile(makeTileSpec(leftId, i), P),
          rightId ? buildCcTile(makeTileSpec(rightId, i + 1), P) : ui.spacer(1)
        ], { gap: 8, align: 'center' })
      );
    }
    pageContent = ui.column(tileRows, {
      id: 'cc_page_0',
      gap: 8,
      align: 'stretch',
      onSwipeLeft: function () { setPage(1); }
    });
  } else {
    var cpuP = tel.cpu ? Math.round(Number(tel.cpu.percent || 0)) : 0;
    var ramP = tel.memory ? Math.round(Number(tel.memory.ramPercent || 0)) : 0;
    var diskP = tel.rootDisk ? Math.round(Number(tel.rootDisk.usedPercent || 0)) : 0;
    pageContent = ui.column([
      T.bentoCard([
        ui.row([
          ui.card([
            ui.icon(media.playing ? 'pause.fill' : 'play.fill', { fontSize: 16, colorRole: P.onPrimaryContainer })
          ], {
            width: 42, height: 42, radius: 14, cornerRadii: [14, 14, 14, 14], padding: 0, align: 'center',
            bgRole: P.primaryContainer, atomOptions: { exactRadius: true, bleed: true }
          }),
          ui.column([
            ui.text(media.available && media.title ? T.trunc(media.title, 26) : '未在播放媒体', {
              fontSize: 13.5, fontWeight: 'semibold', colorRole: P.text, maxLines: 1
            }),
            ui.text(media.artist || 'MPRIS 播放控制', { fontSize: 11.5, colorRole: P.textMuted, maxLines: 1 })
          ], { gap: 2, align: 'start', flex: 1 }),
          ui.button({ icon: 'backward.fill', padding: 6, radius: 14, bgRole: P.ccIconBoxInactiveBg, colorRole: P.text, onTap: 'media.prev' }),
          ui.button({ icon: media.playing ? 'pause.fill' : 'play.fill', padding: 7, radius: 16, bgRole: P.primary, colorRole: P.onPrimary, onTap: 'media.play_pause' }),
          ui.button({ icon: 'forward.fill', padding: 6, radius: 14, bgRole: P.ccIconBoxInactiveBg, colorRole: P.text, onTap: 'media.next' })
        ], { gap: 8, align: 'center' })
      ], { radius: 22, padding: 13, bgRole: P.ccPillInactiveBg }, P),
      T.bentoCard([
        ui.row([
          ui.text('系统负载概览', { fontSize: 13, fontWeight: 'semibold', colorRole: P.text, flex: 1 }),
          ui.button('详情', {
            fontSize: 11, padding: 5, radius: 10, bgRole: P.secondaryContainer, colorRole: P.onSecondaryContainer,
            onTap: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.sysmon' } }
          })
        ], { gap: 6, align: 'center' }),
        ui.row([
          ui.column([
            ui.text('CPU ' + cpuP + '%', { fontSize: 11.5, fontWeight: 'semibold', colorRole: P.primary }),
            ui.bar({ valueExpr: String(cpuP), maxValue: 100, height: 6, colorRole: P.primary })
          ], { flex: 1, gap: 4 }),
          ui.column([
            ui.text('RAM ' + ramP + '%', { fontSize: 11.5, fontWeight: 'semibold', colorRole: P.secondary }),
            ui.bar({ valueExpr: String(ramP), maxValue: 100, height: 6, colorRole: P.secondary })
          ], { flex: 1, gap: 4 }),
          ui.column([
            ui.text('DISK ' + diskP + '%', { fontSize: 11.5, fontWeight: 'semibold', colorRole: P.tertiary }),
            ui.bar({ valueExpr: String(diskP), maxValue: 100, height: 6, colorRole: P.tertiary })
          ], { flex: 1, gap: 4 })
        ], { gap: 10, align: 'center' })
      ], { radius: 22, padding: 13, gap: 10, bgRole: P.ccPillInactiveBg }, P)
    ], {
      id: 'cc_page_1',
      gap: 10,
      align: 'stretch',
      onSwipeRight: function () { setPage(0); }
    });
  }

  // Row 8: runningApps (w:5, small) + colorPicker (w:1, small) + edit (w:1, small)
  var uniqueAppIds = [];
  for (var u = 0; u < winList.length; u++) {
    var aid = String((winList[u] && winList[u].appId) || '').trim();
    if (aid && uniqueAppIds.indexOf(aid) < 0) uniqueAppIds.push(aid);
    if (uniqueAppIds.length >= 4) break;
  }
  var appChips = uniqueAppIds.length > 0
    ? uniqueAppIds.map(function (aid) {
        return ui.card([
          ui.atom('app.icon', { appId: aid, size: 17 })
        ], {
          width: 30, height: 30, radius: 15, cornerRadii: [15, 15, 15, 15], padding: 0, align: 'center',
          bgRole: P.ccIconBoxInactiveBg, atomOptions: { exactRadius: true, bleed: true }
        });
      })
    : [
        ui.card([
          ui.icon('macwindow', { fontSize: 14, colorRole: P.textMuted })
        ], {
          width: 30, height: 30, radius: 15, cornerRadii: [15, 15, 15, 15], padding: 0, align: 'center',
          bgRole: P.ccIconBoxInactiveBg, atomOptions: { exactRadius: true, bleed: true }
        })
      ];

  var runningAppsPill = ui.card([
    ui.row([
      ui.spacer({ width: 9, height: 1 }),
      ui.row(appChips, { gap: 4, align: 'center' }),
      ui.spacer({ width: 9, height: 1 }),
      ui.text(winCount === 1 ? '1 个窗口' : (winCount + ' 个窗口'), {
        fontSize: 13, fontWeight: 'medium', colorRole: P.text, flex: 1
      }),
      ui.icon('chevron.right', { fontSize: 12, colorRole: P.textMuted }),
      ui.spacer({ width: 14, height: 1 })
    ], { gap: 0, align: 'center' })
  ], {
    id: 'cc_running_apps_bar',
    flex: 1,
    height: 46,
    radius: 23,
    cornerRadii: [23, 23, 23, 23],
    padding: 0,
    gap: 0,
    align: 'center',
    bgRole: P.ccPillInactiveBg,
    borderWidth: 0,
    stateStyles: T.tileStates(P, false),
    atomOptions: { exactRadius: true, ripple: true, bleed: true },
    onTap: function () { openDetailPage('runningApps'); }
  });

  var bottomRow = ui.row([
    runningAppsPill,
    buildSmallActionBtn('cc_btn_colorpicker', 'drop.fill', false, 'capture.color_picker', P),
    buildSmallActionBtn('cc_btn_edit', 'slider.horizontal.3', editMode, function () { state.set('ccEdit', !editMode); }, P)
  ], { gap: 8, align: 'center' });

  var hiddenCandidates = ALL_TILES.filter(function (id) { return visibleTiles.indexOf(id) < 0; });
  var addRow = editMode && hiddenCandidates.length > 0
    ? T.bentoCard([
        ui.text('点击添加更多瓷砖 (编辑模式)', { fontSize: 11, colorRole: P.textMuted }),
        ui.row(
          hiddenCandidates.map(function (id) {
            return ui.button('+ ' + id, {
              fontSize: 11, padding: 5, radius: 10, bgRole: P.primaryContainer, colorRole: P.onPrimaryContainer,
              onTap: function () { addTile(id); }
            });
          }),
          { gap: 6, align: 'center' }
        )
      ], { radius: 14, padding: 9, gap: 6, bgRole: P.surfaceContainer }, P)
    : null;

  var pageDots = ui.row([
    ui.spacer(1),
    ui.card([], {
      id: 'cc_dot_0',
      width: pageIdx === 0 ? 24 : 8,
      height: 8,
      radius: 4,
      cornerRadii: [4, 4, 4, 4],
      padding: 0,
      bgRole: pageIdx === 0 ? P.primary : T.withAlpha(P.textMuted, 0.38),
      animate: { durationMs: 180, curve: 'fastSpatial' },
      atomOptions: { exactRadius: true, bleed: true },
      onTap: function () { setPage(0); }
    }),
    ui.card([], {
      id: 'cc_dot_1',
      width: pageIdx === 1 ? 24 : 8,
      height: 8,
      radius: 4,
      cornerRadii: [4, 4, 4, 4],
      padding: 0,
      bgRole: pageIdx === 1 ? P.primary : T.withAlpha(P.textMuted, 0.38),
      animate: { durationMs: 180, curve: 'fastSpatial' },
      atomOptions: { exactRadius: true, bleed: true },
      onTap: function () { setPage(1); }
    }),
    ui.spacer(1)
  ], { gap: 6, align: 'center' });

  return ui.surface({
    id: 'dux_shell.control_center',
    slot: 'controlCenter',
    role: 'panel',
    enabled: true,
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: {
      mode: 'anchor',
      anchor: 'topTrailing',
      width: 520,
      maxHeight: 720,
      insets: { top: 6, right: 8, bottom: 14, left: 12 }
    },
    lifecycle: {
      reserveWorkArea: false,
      dismissOnOutsideTap: true,
      hideOnFullscreen: true
    },
    chrome: {
      material: 'frameless',
      cornerRadius: 24,
      padding: 0,
      motion: 'subtle'
    },
    config: { exclusiveGroup: 'primary' },
    root: T.popoutShell([
      headerRow,
      slidersRow,
      pageContent,
      bottomRow,
      addRow,
      pageDots
    ], {
      id: 'dux_pack_cc_shell',
      radius: 24,
      padding: 12,
      gap: 8,
      animate: { entrance: 'springPop', durationMs: 200, curve: 'defaultSpatial' }
    }, P)
  });
}

module.exports = {
  buildControlCenterSurface: buildControlCenterSurface
};
