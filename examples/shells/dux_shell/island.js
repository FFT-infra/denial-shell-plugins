/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var T = require('./theme.js');

var _timerHandle = null;

function _startTimerTick() {
  if (_timerHandle || typeof timers === 'undefined' || !timers.setInterval) return;
  _timerHandle = timers.setInterval(1000, function () {
    var rem = Number(state.get('islandTimerRem', 0) || 0);
    var running = state.get('islandTimerRun', false) === true;
    if (!running || rem <= 0) {
      if (_timerHandle) {
        try { timers.clearInterval(_timerHandle); } catch (_) {}
        _timerHandle = null;
      }
      if (running && rem <= 0) {
        state.set('islandTimerRun', false);
        state.set('islandExpanded', true);
      }
      return;
    }
    state.set('islandTimerRem', rem - 1);
  });
}

function startPresetTimer(mins) {
  state.set('islandTimerTotal', mins * 60);
  state.set('islandTimerRem', mins * 60);
  state.set('islandTimerRun', true);
  state.set('islandFace', 'timer');
  _startTimerTick();
}

function toggleTimerRun() {
  var running = state.get('islandTimerRun', false) === true;
  if (running) {
    state.set('islandTimerRun', false);
    if (_timerHandle) {
      try { timers.clearInterval(_timerHandle); } catch (_) {}
      _timerHandle = null;
    }
  } else {
    var rem = Number(state.get('islandTimerRem', 0) || 0);
    if (rem <= 0) {
      state.set('islandTimerTotal', 1500);
      state.set('islandTimerRem', 1500);
    }
    state.set('islandTimerRun', true);
    _startTimerTick();
  }
}

function resetTimer() {
  state.set('islandTimerRun', false);
  state.set('islandTimerRem', 0);
  if (_timerHandle) {
    try { timers.clearInterval(_timerHandle); } catch (_) {}
    _timerHandle = null;
  }
}

function fmtMMSS(secs) {
  var s = Math.max(0, Math.floor(Number(secs) || 0));
  var m = Math.floor(s / 60);
  var r = s % 60;
  return (m < 10 ? '0' : '') + m + ':' + (r < 10 ? '0' : '') + r;
}

/**
 * Dux DIsland Dynamic Island (refs/topbar-refs/dux-shell/quickshell/Modules/DIsland/):
 * Compact floating live-activity capsule at top center that morphs on tap into
 * a 420px M3 Expressive expanded card (Media / Notifications / Timer).
 */
function buildIslandSurface(ctx, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var bus = ctx.busData || {};
  var media = bus.media || {};
  var notif = bus.notifications || {};
  var time = bus.time || {};
  var expanded = state.get('islandExpanded', false) === true;
  var face = String(state.get('islandFace', 'media') || 'media');
  var timerRem = Number(state.get('islandTimerRem', 0) || 0);
  var timerTotal = Math.max(1, Number(state.get('islandTimerTotal', 1500) || 1500));
  var timerRun = state.get('islandTimerRun', false) === true;
  var unread = Number(notif.unread || 0);
  var groups = Array.isArray(notif.groups) ? notif.groups : [];
  var latestNotif = groups.length > 0 && Array.isArray(groups[0].members) && groups[0].members.length > 0
    ? groups[0].members[0]
    : null;

  var rootNode;
  if (!expanded) {
    // Compact LiveActivityFace pill
    var compactKids;
    if (timerRun && timerRem > 0) {
      compactKids = [
        ui.icon('clock', { fontSize: 13, colorRole: P.primary }),
        ui.text(fmtMMSS(timerRem), { fontSize: 12, fontWeight: 'bold', tabularFigures: true, colorRole: P.primary }),
        ui.text('计时中', { fontSize: 11, colorRole: P.textMuted })
      ];
    } else if (media.available && media.title) {
      compactKids = [
        T.eqBarsIcon(13, P.primary),
        ui.text(T.trunc(media.title, 20), { fontSize: 12, fontWeight: 'medium', colorRole: P.text, maxLines: 1 }),
        ui.card([
          ui.icon(media.playing ? 'pause.fill' : 'play.fill', { fontSize: 9.5, colorRole: P.onPrimary })
        ], {
          width: 20, height: 20, radius: 10, cornerRadii: [10, 10, 10, 10], padding: 0, align: 'center',
          bgRole: P.primary, borderWidth: 0, atomOptions: { exactRadius: true, bleed: true }, onTap: 'media.play_pause'
        })
      ];
    } else if (unread > 0 && latestNotif) {
      compactKids = [
        ui.icon('bell', { fontSize: 13, colorRole: P.primary }),
        ui.text(T.trunc(latestNotif.summary || latestNotif.appName || '新通知', 18), { fontSize: 12, fontWeight: 'medium', colorRole: P.text, maxLines: 1 }),
        ui.card([
          ui.text(String(unread), { fontSize: 9.5, fontWeight: 'bold', colorRole: P.onError })
        ], {
          width: 16, height: 16, radius: 8, cornerRadii: [8, 8, 8, 8], padding: 0, align: 'center',
          bgRole: P.error, borderWidth: 0, atomOptions: { exactRadius: true, bleed: true }
        })
      ];
    } else {
      compactKids = [
        T.distroEmblem(13, P.primary),
        ui.text(String(time.hhmm || '00:00'), { fontSize: 12, fontWeight: 'semibold', tabularFigures: true, colorRole: P.text }),
        ui.text('灵动岛', { fontSize: 11, colorRole: P.textMuted })
      ];
    }

    rootNode = T.popoutShell([
      ui.row([
        ui.spacer({ width: 8, height: 1 })
      ].concat(compactKids).concat([
        ui.spacer({ width: 8, height: 1 })
      ]), { gap: 7, align: 'center' })
    ], {
      id: 'dux_island_compact',
      radius: 17,
      padding: 0,
      height: 34,
      bgRole: T.withAlpha(P.surfaceContainerLowest, 0.96),
      borderColorRole: T.withAlpha(P.primary, 0.25),
      animate: { durationMs: 200, curve: 'fastSpatial' }
    }, P);
    // Attach tap to expand on outer wrapper card
    rootNode = ui.card([rootNode], {
      padding: 0,
      bgRole: 'none',
      borderWidth: 0,
      atomOptions: { bleed: true },
      onTap: function () { state.set('islandExpanded', true); }
    });
  } else {
    // Expanded 420px DIsland Face (Media / Notifications / Timer)
    var faceTabs = [
      { id: 'media', label: '媒体', icon: 'media' },
      { id: 'notif', label: '通知' + (unread > 0 ? ' (' + unread + ')' : ''), icon: 'bell' },
      { id: 'timer', label: '计时器', icon: 'clock' }
    ].map(function (ft) {
      var sel = face === ft.id;
      return ui.card([
        ui.row([
          ui.spacer({ width: 10, height: 1 }),
          ui.icon(ft.icon, { fontSize: 12.5, colorRole: sel ? P.onSecondaryContainer : P.textMuted }),
          ui.spacer({ width: 5, height: 1 }),
          ui.text(ft.label, { fontSize: 11.5, fontWeight: sel ? 'semibold' : 'medium', colorRole: sel ? P.onSecondaryContainer : P.textMuted }),
          ui.spacer({ width: 10, height: 1 })
        ], { gap: 0, align: 'center' })
      ], {
        height: 28, radius: 14, cornerRadii: [14, 14, 14, 14], padding: 0, align: 'center',
        bgRole: sel ? P.secondaryContainer : P.surfaceContainerHigh, borderWidth: 0,
        atomOptions: { exactRadius: true, ripple: true, bleed: true },
        onTap: function () { state.set('islandFace', ft.id); }
      });
    });

    var faceBody;
    if (face === 'notif') {
      faceBody = latestNotif
        ? T.bentoCard([
            ui.row([
              ui.text(String(latestNotif.appName || 'System'), { fontSize: 11.5, fontWeight: 'semibold', colorRole: P.primary, flex: 1 }),
              ui.button('忽略', {
                fontSize: 11, padding: 4, radius: 8, bgRole: P.surfaceContainerHighest, colorRole: P.textMuted,
                onTap: { id: 'notifications.dismiss', params: { id: latestNotif.id } }
              })
            ], { gap: 6, align: 'center' }),
            ui.text(String(latestNotif.summary || ''), { fontSize: 13.5, fontWeight: 'semibold', colorRole: P.text, maxLines: 2 }),
            latestNotif.body ? ui.text(String(latestNotif.body), { fontSize: 12, colorRole: P.textMuted, maxLines: 2 }) : null
          ], { radius: 16, padding: 12, gap: 5, bgRole: P.surfaceContainerHigh }, P)
        : T.bentoCard([
            ui.text('当前没有未读通知', { fontSize: 12.5, colorRole: P.textMuted })
          ], { radius: 16, padding: 14, bgRole: P.surfaceContainerHigh }, P);
    } else if (face === 'timer') {
      var pctDone = timerRem > 0 ? Math.round(((timerTotal - timerRem) / timerTotal) * 100) : 0;
      faceBody = T.bentoCard([
        ui.row([
          ui.text(fmtMMSS(timerRem), { fontSize: 28, fontWeight: 'bold', tabularFigures: true, colorRole: P.primary, flex: 1 }),
          ui.button(timerRun ? '暂停' : '开始', {
            fontSize: 12, padding: 7, radius: 12, bgRole: P.primary, colorRole: P.onPrimary,
            onTap: toggleTimerRun
          }),
          ui.button('重置', {
            fontSize: 12, padding: 7, radius: 12, bgRole: P.surfaceContainerHighest, colorRole: P.textMuted,
            onTap: resetTimer
          })
        ], { gap: 8, align: 'center' }),
        ui.bar({ valueExpr: String(pctDone), maxValue: 100, height: 6, colorRole: P.primary }),
        ui.row([
          ui.button('5 分钟', { flex: 1, fontSize: 11, padding: 6, radius: 10, bgRole: P.surfaceContainerHighest, colorRole: P.text, onTap: function () { startPresetTimer(5); } }),
          ui.button('15 分钟', { flex: 1, fontSize: 11, padding: 6, radius: 10, bgRole: P.surfaceContainerHighest, colorRole: P.text, onTap: function () { startPresetTimer(15); } }),
          ui.button('25 分钟番茄', { flex: 1, fontSize: 11, padding: 6, radius: 10, bgRole: P.secondaryContainer, colorRole: P.onSecondaryContainer, onTap: function () { startPresetTimer(25); } })
        ], { gap: 6, align: 'center' })
      ], { radius: 16, padding: 12, gap: 9, bgRole: P.surfaceContainerHigh }, P);
    } else {
      faceBody = T.bentoCard([
        ui.row([
          media.artUrl
            ? ui.image(media.artUrl, { width: 54, height: 54, radius: 14 })
            : ui.card([ui.icon('media', { fontSize: 20, colorRole: P.onPrimaryContainer })], {
                width: 54, height: 54, radius: 14, cornerRadii: [14, 14, 14, 14], padding: 0, align: 'center',
                bgRole: P.primaryContainer, atomOptions: { exactRadius: true, bleed: true }
              }),
          ui.column([
            ui.text(media.title || '暂无媒体播放', { fontSize: 13.5, fontWeight: 'semibold', colorRole: P.text, maxLines: 1 }),
            ui.text(media.artist || 'MPRIS 实时活动', { fontSize: 11.5, colorRole: P.textMuted, maxLines: 1 }),
            ui.bar({ valueExpr: String(Math.round((Number(media.progress) || 0) * 100)), maxValue: 100, barStyle: 'wavy', height: 6, colorRole: P.primary })
          ], { gap: 4, align: 'stretch', flex: 1 }),
          ui.row([
            ui.card([ui.icon('backward.fill', { fontSize: 12, colorRole: P.text })], {
              width: 30, height: 30, radius: 15, cornerRadii: [15, 15, 15, 15], padding: 0, align: 'center',
              bgRole: P.surfaceContainerHighest, borderWidth: 0, atomOptions: { exactRadius: true, ripple: true, bleed: true }, onTap: 'media.prev'
            }),
            ui.card([ui.icon(media.playing ? 'pause.fill' : 'play.fill', { fontSize: 14, colorRole: P.onPrimary })], {
              width: 36, height: 36, radius: 18, cornerRadii: [18, 18, 18, 18], padding: 0, align: 'center',
              bgRole: P.primary, borderWidth: 0, atomOptions: { exactRadius: true, ripple: true, bleed: true }, onTap: 'media.play_pause'
            }),
            ui.card([ui.icon('forward.fill', { fontSize: 12, colorRole: P.text })], {
              width: 30, height: 30, radius: 15, cornerRadii: [15, 15, 15, 15], padding: 0, align: 'center',
              bgRole: P.surfaceContainerHighest, borderWidth: 0, atomOptions: { exactRadius: true, ripple: true, bleed: true }, onTap: 'media.next'
            })
          ], { gap: 5, align: 'center' })
        ], { gap: 10, align: 'center' })
      ], { radius: 16, padding: 12, bgRole: P.surfaceContainerHigh }, P);
    }

    rootNode = T.popoutShell([
      ui.row([
        ui.row(faceTabs, { gap: 6, align: 'center', flex: 1 }),
        ui.card([
          ui.icon('chevron.up', { fontSize: 12, colorRole: P.textMuted })
        ], {
          width: 28, height: 28, radius: 14, cornerRadii: [14, 14, 14, 14], padding: 0, align: 'center',
          bgRole: P.surfaceContainerHigh, borderWidth: 0,
          atomOptions: { exactRadius: true, ripple: true, bleed: true },
          onTap: function () { state.set('islandExpanded', false); }
        })
      ], { gap: 6, align: 'center' }),
      faceBody
    ], {
      id: 'dux_island_expanded',
      radius: 24,
      padding: 12,
      gap: 10,
      width: 430,
      bgRole: T.withAlpha(P.surfaceContainerLowest, 0.97),
      borderColorRole: T.withAlpha(P.primary, 0.30),
      animate: { entrance: 'springPop', durationMs: 200, curve: 'fastSpatial' }
    }, P);
  }

  return ui.surface({
    id: 'dux_shell.island',
    role: 'osd',
    enabled: true,
    layer: 'aboveWindows',
    outputs: { scope: 'all' },
    placement: {
      mode: 'relative',
      xNorm: 0.5,
      yNorm: 0.0,
      pivotX: 0.5,
      pivotY: 0.0,
      offsetY: 46,
      width: expanded ? 440 : 230,
      height: expanded ? 190 : 40,
      insets: { top: 44, right: 12, bottom: 12, left: 12 }
    },
    lifecycle: {
      reserveWorkArea: false,
      clickThrough: false,
      dismissOnOutsideTap: expanded,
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
  buildIslandSurface: buildIslandSurface
};
