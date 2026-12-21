/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var T = require('./theme.js');

// Full Dux specialized OSD state tracker:
// VolumeOSD, MicVolumeOSD, BrightnessOSD, WorkspaceOSD, DoNotDisturbOSD,
// PowerProfileOSD, MediaPlaybackOSD + bottomCenter / topCenter / rightCenter vertical!
var _seeded = false;
var _prevVol = null;
var _prevMuted = null;
var _prevMicVol = null;
var _prevMicMuted = null;
var _prevBright = null;
var _prevWs = null;
var _prevDnd = null;
var _prevProfile = null;
var _prevMediaKey = null;
var _synthOsd = null;
var _hideTimerId = null;

function _scheduleHide() {
  if (typeof timers === 'undefined' || !timers.setTimeout) return;
  if (_hideTimerId) {
    try { timers.clearTimeout(_hideTimerId); } catch (_) {}
  }
  _hideTimerId = timers.setTimeout(3100, function () {
    _hideTimerId = null;
    if (_synthOsd && Date.now() >= _synthOsd.untilMs) {
      _synthOsd = null;
      state.set('osdTick', Date.now());
    }
  });
}

function _detectDelta(bus) {
  var audio = bus.audio || {};
  var mic = audio.mic || {};
  var disp = bus.display || {};
  var ws = bus.workspaces || {};
  var notif = bus.notifications || {};
  var pwr = bus.power || {};
  var media = bus.media || {};

  var vol = typeof audio.volume === 'number' && isFinite(audio.volume) ? Math.round(audio.volume) : null;
  var muted = audio.muted === true;
  var micVol = typeof mic.volume === 'number' && isFinite(mic.volume) ? Math.round(mic.volume) : null;
  var micMuted = mic.muted === true;
  var bright = typeof disp.brightness === 'number' && isFinite(disp.brightness) ? Math.round(disp.brightness) : null;
  var activeWs = ws.active !== undefined ? Number(ws.active) : null;
  var dnd = notif.dnd === true;
  var prof = pwr.profile ? String(pwr.profile) : null;
  var mediaKey = media.available ? (String(media.title || '') + '|' + String(media.playing === true)) : '';

  if (!_seeded) {
    if (vol !== null || bright !== null || activeWs !== null) {
      _prevVol = vol;
      _prevMuted = muted;
      _prevMicVol = micVol;
      _prevMicMuted = micMuted;
      _prevBright = bright;
      _prevWs = activeWs;
      _prevDnd = dnd;
      _prevProfile = prof;
      _prevMediaKey = mediaKey;
      _seeded = true;
    }
    return;
  }

  var now = Date.now();
  function fire(payload) {
    payload.untilMs = now + 3000;
    _synthOsd = payload;
    _scheduleHide();
  }

  if ((vol !== null && _prevVol !== null && vol !== _prevVol) || (_prevMuted !== null && muted !== _prevMuted)) {
    _prevVol = vol; _prevMuted = muted;
    fire({ kind: 'volume', value: vol !== null ? vol : 0, maxValue: 100, muted: muted, unit: '%' });
    return;
  }
  if ((micVol !== null && _prevMicVol !== null && micVol !== _prevMicVol) || (_prevMicMuted !== null && micMuted !== _prevMicMuted)) {
    _prevMicVol = micVol; _prevMicMuted = micMuted;
    fire({ kind: 'mic', value: micVol !== null ? micVol : 0, maxValue: 100, muted: micMuted, unit: '%', icon: micMuted ? 'speaker.slash' : 'speaker' });
    return;
  }
  if (bright !== null && _prevBright !== null && bright !== _prevBright) {
    _prevBright = bright;
    fire({ kind: 'brightness', value: bright, maxValue: 100, muted: false, unit: '%', icon: 'sun.max.fill' });
    return;
  }
  if (activeWs !== null && _prevWs !== null && activeWs !== _prevWs) {
    _prevWs = activeWs;
    fire({ kind: 'workspace', label: '工作区 ' + activeWs, activeWs: activeWs, icon: 'rectangle.stack' });
    return;
  }
  if (_prevDnd !== null && dnd !== _prevDnd) {
    _prevDnd = dnd;
    fire({ kind: 'dnd', label: dnd ? '勿扰模式已开启' : '勿扰模式已关闭', muted: dnd, icon: dnd ? 'bell.slash' : 'bell' });
    return;
  }
  if (prof !== null && _prevProfile !== null && prof !== _prevProfile) {
    _prevProfile = prof;
    var pMap = { 'power-saver': '省电模式', balanced: '平衡模式', performance: '性能模式' };
    fire({ kind: 'powerProfile', label: pMap[prof] || prof, icon: 'bolt.fill' });
    return;
  }
  if (mediaKey && _prevMediaKey !== null && mediaKey !== _prevMediaKey) {
    _prevMediaKey = mediaKey;
    fire({
      kind: 'mediaPlayback',
      label: T.trunc(media.title || '媒体', 22),
      subtitle: T.trunc(media.artist || '', 20),
      playing: media.playing === true,
      icon: media.playing ? 'pause.fill' : 'play.fill'
    });
    return;
  }

  if (vol !== null) _prevVol = vol;
  _prevMuted = muted;
  if (micVol !== null) _prevMicVol = micVol;
  _prevMicMuted = micMuted;
  if (bright !== null) _prevBright = bright;
  if (activeWs !== null) _prevWs = activeWs;
  _prevDnd = dnd;
  if (prof !== null) _prevProfile = prof;
  if (mediaKey) _prevMediaKey = mediaKey;
}

/**
 * Exact 1:1 Dux Specialized OSD Suite (LevelOSD + WorkspaceOSD + LabelOSD + MediaPlaybackOSD)
 * supporting bottomCenter, topCenter, and rightCenter vertical edge orientation!
 */
function buildOsdSurface(ctx, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var bus = ctx.busData || {};
  _detectDelta(bus);

  var hostOsd = bus.osd || {};
  var audio = bus.audio || {};
  var now = Date.now();
  var activeSynth = _synthOsd && now < _synthOsd.untilMs ? _synthOsd : null;
  var osd = hostOsd.visible === true ? hostOsd : (activeSynth || {});
  var visible = hostOsd.visible === true || activeSynth !== null;

  var pos = String(storage.get('osdPosition', 'bottomCenter') || 'bottomCenter');
  var isVertical = pos === 'rightCenter';
  var kind = String(osd.kind || 'status');
  var rawVal = typeof osd.value === 'number' && isFinite(osd.value) ? osd.value : null;
  var maxVal = typeof osd.maxValue === 'number' && osd.maxValue > 0
    ? osd.maxValue
    : (rawVal !== null && rawVal > 1 ? 100 : 1);
  var pct = rawVal !== null
    ? Math.max(0, Math.min(100, Math.round((rawVal / maxVal) * 100)))
    : null;
  var muted = osd.muted === true;
  var label = String(osd.label || '');
  var unit = String(osd.unit || '%');
  var isBright = kind === 'brightness';
  var isAudio = kind === 'volume' || kind === 'audio' || kind === 'mic';
  var hasSheet = pct !== null && !isVertical && (isBright || isAudio);
  var sheetOpen = visible && hasSheet && state.get('osdSheetOpen', false) === true;

  var iconName = String(osd.icon || (isBright
    ? 'sun.max.fill'
    : (muted ? 'speaker.slash' : 'speaker.wave.3.fill')));

  var fillColor = muted ? P.error : P.primary;
  var iconBg = muted ? P.errorContainer : P.primary;
  var iconFg = muted ? P.error : P.onPrimary;
  var sliderAction = isBright
    ? { id: 'display.set_brightness' }
    : (kind === 'mic' ? { id: 'audio.mic_set_volume' } : { id: 'audio.set_volume' });

  var detailSheet = null;
  if (sheetOpen) {
    if (isBright) {
      detailSheet = T.popoutShell([
        ui.text('亮度快捷预设', { fontSize: 12, fontWeight: 'semibold', colorRole: P.text }),
        ui.row(
          [25, 50, 75, 100].map(function (v) {
            return ui.button(v + '%', {
              flex: 1, fontSize: 11.5, padding: 6, radius: 12,
              bgRole: Math.abs((pct || 0) - v) <= 5 ? P.primary : P.surfaceContainerHigh,
              colorRole: Math.abs((pct || 0) - v) <= 5 ? P.onPrimary : P.text,
              onTap: { id: 'display.set_brightness', params: { value: v } }
            });
          }),
          { gap: 6, align: 'center' }
        )
      ], { id: 'dux_osd_sheet', radius: 20, padding: 12, width: 320, bgRole: T.withAlpha(P.surfaceContainerLow, 0.97) }, P);
    } else {
      var outs = Array.isArray(audio.outputs) ? audio.outputs.slice(0, 4) : [];
      detailSheet = T.popoutShell(
        [ui.text('音频输出设备', { fontSize: 12, fontWeight: 'semibold', colorRole: P.text })].concat(
          outs.length > 0
            ? outs.map(function (od) {
                return ui.button(T.trunc(od.description || od.name, 30), {
                  icon: od.active ? 'checkmark.circle.fill' : 'speaker.wave.3.fill',
                  fontSize: 11.5, padding: 7, radius: 12,
                  bgRole: od.active ? P.secondaryContainer : P.surfaceContainerHigh,
                  colorRole: od.active ? P.onSecondaryContainer : P.text,
                  onTap: { id: 'audio.select_output', params: { id: od.id } }
                });
              })
            : [ui.text('当前无其他可切换音频设备', { fontSize: 11.5, colorRole: P.textMuted })]
        ),
        { id: 'dux_osd_sheet', radius: 20, padding: 12, width: 320, gap: 6, bgRole: T.withAlpha(P.surfaceContainerLow, 0.97) },
        P
      );
    }
  }

  var capsule;
  if (!visible) {
    capsule = ui.spacer({ width: 1, height: 1 });
  } else if (isVertical && pct !== null) {
    // Vertical right-edge LevelOSD (60x260)
    capsule = T.popoutShell([
      ui.column([
        ui.text(pct + unit, { fontSize: 11.5, fontWeight: 'bold', tabularFigures: true, colorRole: P.text }),
        ui.slider({
          valueExpr: String(muted ? 0 : pct),
          maxValue: 100,
          orientation: 'vertical',
          barStyle: 'm3Expressive',
          atomOptions: { style: 'm3Expressive' },
          width: 34,
          height: 156,
          colorRole: fillColor,
          bgRole: P.surfaceContainerHighest,
          onChanged: sliderAction
        }),
        ui.card([
          ui.icon(iconName, { fontSize: 17, colorRole: iconFg })
        ], {
          width: 40, height: 40, radius: 20, cornerRadii: [20, 20, 20, 20],
          padding: 0, align: 'center', bgRole: iconBg, borderWidth: 0,
          atomOptions: { exactRadius: true, ripple: true, bleed: true },
          onTap: isAudio ? (kind === 'mic' ? 'audio.mic_toggle_mute' : 'audio.toggle_mute') : undefined
        })
      ], { gap: 10, align: 'center' })
    ], {
      id: 'dux_pack_osd_vertical',
      radius: 30,
      padding: 10,
      width: 60,
      height: 256,
      bgRole: T.withAlpha(P.surfaceContainer, 0.96),
      animate: { entrance: 'springPop', durationMs: 200, curve: 'fastSpatial' }
    }, P);
  } else {
    // Horizontal LevelOSD / WorkspaceOSD / MediaPlaybackOSD / LabelOSD
    var innerRow;
    if (pct !== null) {
      innerRow = ui.row([
        ui.card([
          ui.icon(iconName, { fontSize: 18, colorRole: iconFg })
        ], {
          width: 40, height: 40, radius: 20, cornerRadii: [20, 20, 20, 20],
          padding: 0, align: 'center', bgRole: iconBg, borderWidth: 0,
          atomOptions: { exactRadius: true, ripple: true, bleed: true },
          onTap: isAudio ? (kind === 'mic' ? 'audio.mic_toggle_mute' : 'audio.toggle_mute') : undefined
        }),
        ui.slider({
          valueExpr: String(muted ? 0 : pct),
          maxValue: 100,
          barStyle: 'm3Expressive',
          atomOptions: { style: 'm3Expressive' },
          height: 22,
          colorRole: fillColor,
          bgRole: P.surfaceContainerHighest,
          flex: 1,
          onChanged: sliderAction
        }),
        ui.text(pct + unit, {
          fontSize: 12.5, fontWeight: 'semibold', tabularFigures: true,
          colorRole: P.text, width: 38
        }),
        hasSheet
          ? ui.card([
              ui.icon(sheetOpen ? 'chevron.up' : 'chevron.down', { fontSize: 12, colorRole: P.primary })
            ], {
              width: 28, height: 28, radius: 14, cornerRadii: [14, 14, 14, 14],
              padding: 0, align: 'center', bgRole: sheetOpen ? P.secondaryContainer : 'none',
              borderWidth: 0, atomOptions: { exactRadius: true, ripple: true, bleed: true },
              onTap: function () { state.set('osdSheetOpen', !sheetOpen); }
            })
          : null
      ], { gap: 8, align: 'center' });
    } else {
      innerRow = ui.row([
        ui.card([
          ui.icon(iconName, { fontSize: 17, colorRole: iconFg })
        ], {
          width: 38, height: 38, radius: 19, cornerRadii: [19, 19, 19, 19],
          padding: 0, align: 'center', bgRole: iconBg, borderWidth: 0,
          atomOptions: { exactRadius: true, bleed: true }
        }),
        ui.column([
          ui.text(label || 'Status', { fontSize: 13.5, fontWeight: 'semibold', colorRole: P.text, maxLines: 1 }),
          osd.subtitle ? ui.text(String(osd.subtitle), { fontSize: 11, colorRole: P.textMuted, maxLines: 1 }) : null
        ], { gap: 1, align: 'start', flex: 1 })
      ], { gap: 10, align: 'center' });
    }

    capsule = ui.column([
      T.popoutShell([innerRow], {
        id: 'dux_pack_osd_capsule',
        radius: 28,
        padding: 8,
        width: pct !== null ? 320 : 240,
        height: 56,
        bgRole: T.withAlpha(P.surfaceContainer, 0.96),
        animate: { entrance: 'springDown', durationMs: 200, curve: 'fastSpatial' }
      }, P),
      detailSheet
    ], { gap: 6, align: 'center' });
  }

  var placement;
  if (isVertical) {
    placement = {
      mode: 'relative',
      xNorm: 1.0,
      yNorm: 0.5,
      pivotX: 1.0,
      pivotY: 0.5,
      offsetX: -18,
      width: 68,
      height: 268,
      insets: { top: 52, right: 14, bottom: 24, left: 12 }
    };
  } else if (pos === 'topCenter') {
    placement = {
      mode: 'relative',
      xNorm: 0.5,
      yNorm: 0.0,
      pivotX: 0.5,
      pivotY: 0.0,
      offsetY: 50,
      width: 340,
      height: sheetOpen ? 250 : 64,
      insets: { top: 48, right: 12, bottom: 24, left: 12 }
    };
  } else {
    placement = {
      mode: 'relative',
      xNorm: 0.5,
      yNorm: 1.0,
      pivotX: 0.5,
      pivotY: 1.0,
      offsetY: -36,
      width: 340,
      height: sheetOpen ? 250 : 64,
      insets: { top: 52, right: 12, bottom: 24, left: 12 }
    };
  }

  return ui.surface({
    id: 'dux_shell.osd',
    slot: 'primaryOsd',
    role: 'osd',
    enabled: true,
    layer: 'aboveWindows',
    outputs: { scope: 'all' },
    placement: placement,
    lifecycle: {
      reserveWorkArea: false,
      clickThrough: !visible,
      dismissOnOutsideTap: sheetOpen,
      hideOnFullscreen: false,
      showInOverview: true,
      showOnDesktop: true
    },
    chrome: {
      material: 'frameless',
      cornerRadius: 0,
      padding: 0,
      motion: 'subtle'
    },
    root: capsule
  });
}

module.exports = {
  buildOsdSurface: buildOsdSurface
};
